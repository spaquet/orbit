# Orbit protocol, version 1

**Status:** implemented in the iOS app and covered by its unit tests, including a published Noise test vector and simulated relays. Nothing is verified over Bluetooth on physical devices yet. Numbers marked † are starting points to confirm there.

This is the shared contract for iPhone, iPad, Mac and Android. The [requirements](REQUIREMENTS.md) take precedence.

## Bluetooth link

- Service UUID `B632F23D-2D86-4262-917A-95569942C673`. Characteristic UUID `99022C2A-A347-4D62-BA22-F383C315EFC5`, supporting write without response and notify.
- Advertise the service UUID only. Stop advertising while no more incoming links are accepted (8†), because a peripheral cannot refuse one. Never include a device name, profile data or a routing ID. iOS allows apps to advertise only a name and service UUIDs, so Android must not depend on manufacturer or service data.
- Android requests an MTU of 517 before sending data. iOS negotiates automatically, so read the actual write and notification limits for each link.
- A mesh packet is at most 512 bytes. When a link carries less, split the packet into link segments and rejoin them at the next phone. Every write and notification, even a packet that fits in one, starts with one byte holding a last-segment flag (bit 7) and an index (bits 0–6). Other limits never depend on the MTU of a single link.
- Keep at most 6 outgoing links†. If two phones connect in both directions, keep the link opened by the phone with the lower routing ID. The phone that closes its own link waits 15 minutes† before connecting to that neighbor again, or until the remaining link is lost.

The service UUID reveals that a phone runs Orbit. This cannot be hidden while strangers can discover each other.

## Mesh packet

All integers are big-endian. The header is 34 bytes, leaving up to 478 bytes of payload.

| Offset | Size | Field |
| --- | --- | --- |
| 0 | 1 | Version, `1` |
| 1 | 1 | Type |
| 2 | 1 | Links remaining, 1 to 7 |
| 3 | 1 | Flags, `0` in version 1 |
| 4 | 8 | Packet ID, random |
| 12 | 8 | Source routing ID |
| 20 | 8 | Destination routing ID, or zero for broadcast |
| 28 | 4 | Creation time, Unix seconds |
| 32 | 2 | Payload length |

| Type | Name | Links | Payload |
| --- | --- | --- | --- |
| `0x01` | Presence | 2 | Supported protocol versions. No identity |
| `0x02` | Contact lookup | 7 | Recognition tags for a connected contact |
| `0x03` | Group notice | 7 | Access type, temporary tag, name, image hash and, for public groups, description |
| `0x04` | Group image request | 7 | Image hash and part number |
| `0x05` | Group image part | 7 | Image hash, part number and bytes |
| `0x10` | Handshake | 7 | Noise handshake message |
| `0x11` | Encrypted | 7 | 8-byte counter and Noise ciphertext |
| `0x12` | Group message | 7 | Group tag, nonce and ciphertext |
| `0x20` | Fragment | As original | 8-byte set ID, 2-byte index, 2-byte count and up to 466 bytes of the complete original packet, header included |

- Drop packets with an unknown version, inconsistent length, more than 7 links remaining or a creation time more than 120 seconds away† from the local clock.
- Remember the source and packet ID of recent packets, up to 1,000 entries for 5 minutes†. Process and relay each packet once.
- Decrement links remaining before relaying. With 6 or more neighbors, cap broadcasts at 5 before decrementing. Wait a random 10–220 ms† and skip each neighbor that sent the same packet meanwhile. Other neighbors still receive it, because a Bluetooth link reaches only one phone. Send a directed packet over the freshest shortest known route, and flood it only when no route is known. Never return a packet to the link it came from.
- Reassemble at the destination only. Relays forward fragments without joining them. Allow at most 32 fragments per set, 64 sets in progress and 30 seconds† per set.
- Do not compress packets. Encrypted content cannot shrink, so [text is compressed](#text-and-compression) before encryption.
- The header is not authenticated. Treat hop counts and presence as hints. Only a completed handshake proves who is there. Never let a handshake with another key replace the session of an authenticated profile, even under the same routing ID.

## Identity

- Each profile generates its own X25519 key for Noise and Ed25519 key for signatures. Store them in the Keychain or Android Keystore-protected storage, available after first unlock and only on this device. This allows reception while the app is locked and prevents transfer to a new phone.
- The profile ID is the SHA-256 hash of `"orbit-profile-v1"`, the X25519 public key and the Ed25519 public key. The short form in the design, such as `0C93-F72B`, is for display only. Compare the full ID in code.
- The routing ID is 8 random bytes, replaced every 15 minutes† and never derived from a key. Send the next one to active chat partners inside their encrypted sessions.
- On profile switch or sharing stop, drop all links and sessions, stop advertising, clear pending work and wait a short random time before starting again with new IDs. iOS does not let an app force a new Bluetooth address, so a nearby observer may still link the two by address or timing.
- A hidden phone may relay but never sends presence, starts or answers a handshake.

## Discovery and private messages

1. A shared profile sends presence on each new link and repeats it every 15–30 seconds while a neighbor is connected†. An isolated phone has no link to send it on and only advertises and scans.
2. A phone that also shares a profile starts a Noise `XX` handshake with a new routing ID. The profile keys travel encrypted. Limit concurrent handshakes in crowded places and handshake direct neighbors first.
3. Inside the session, each side sends its profile ID, public keys, username, bio, both flags and photo hash, with a signature over the handshake hash and the profile. The receiver checks that the X25519 key matches the session.
4. A known profile ID is recognized as a saved contact. Any other profile is shown as new.
5. The photo is requested only when its hash is not already held.

This reveals a shared profile to anyone who completes a handshake, which is what sharing means. A passive listener learns neither the keys nor the name.

To find a connected contact beyond two links, broadcast a contact lookup when their chat is opened. Its 8-byte tag is an HMAC-SHA256 keyed from the X25519 secret shared by the two profiles. It covers the hour, both public keys in sender-to-recipient order and the sender’s routing ID. Only the contact can recognize it, and they respond by starting a handshake.

Encrypted payloads carry an inner type, a random 16-byte message ID and the content. Pad them to hide the exact length.

| Inner type | Rule |
| --- | --- |
| Profile, photo request, photo part | Any authenticated shared profile |
| Emoji, connection request | Any authenticated shared profile, rate limited |
| Connection response, connection ended | The two profiles involved |
| Save request, save response | Connected profiles only, rate limited |
| Text, with lifetime and original send time | Connected profiles only. Drop otherwise |
| Delivery acknowledgment | Sent after validation. Never means read |
| Group invitation, request, decision, state, report | As authorized below |

The [content encoding](#content-encoding) lists the exact fields.

Include the packet counter as the Noise nonce and reject repeats with a sliding window of 1,024. Start a new session at least every hour†.

### Text and compression

- All text is UTF-8: messages, usernames, bios, group names and descriptions. This covers accented letters, symbols, emoji and every writing system, including right to left.
- Limits count bytes, not characters: 4,096 for a message, 512 for a bio, 160 for a username or group name, 240 for a public group description. An unaccented Latin letter takes 1 byte, most accented Latin letters 2, most Chinese or Japanese characters 3 and an emoji 4 or more. Stop input at the limit without splitting a character.
- Reject invalid UTF-8. Send and store message text exactly as typed. Remove control and direction-override characters from usernames, group names and descriptions, since they can disguise a name.
- Compress message text with raw DEFLATE (RFC 1951) before padding and encryption, only when that lowers the number of packets. A flag inside the encrypted content marks it. Short messages already fit in one packet and usually do not shrink.
- Stop decompressing at 4,096 bytes and reject the message if more remains.
- The same rules apply to group messages. Never compress photos, which JPEG already compresses.

## Groups

- A group has a random 16-byte ID, a name, an image hash, an admin list of up to 16 profiles, a ban list, a 32-byte key and an epoch number. Private groups also have a member list, limited to 64 members†. Public groups have a description and no member list. The ban list holds up to 128 profile IDs†.
- Admins sign each group state and send it over private sessions. The signature covers a hash of the key, so an old state can prove a change of admins without revealing its key. Accept a state only when signed by an admin listed in the state already held. A new member accepts the first state from the admin who admitted them. Keep the signed states that changed the admin list, so that a phone that was away can check each change in order.
- In a public group, any participant can pass on the current signed state. A phone that gave the state to someone keeps their profile ID in memory while sharing, and sends them later changes while they are reachable. Never show or store that list. A phone that can no longer read the group asks the source of the group’s notice for it.
- Every private group membership change creates a new random key and raises the epoch. In any group, so does a change to the admins, ban list, name, image or description. Removed members cannot read later messages. New members cannot read earlier ones.
- If two admins make changes at once, both states have the same epoch. All members keep the state with the lower key value, and the losing admin reapplies the change. Each state holds the key hash of the state it was made from, which also reveals a conflict when the other admin is one epoch ahead. A removal or ban must be reapplied automatically.
- Encrypt messages with ChaCha20-Poly1305 and a random nonce. The author signs the group ID, epoch, message ID, time, lifetime and text inside the ciphertext, because any member could otherwise write as someone else.
- Messages carry an 8-byte tag derived from the group key and the current hour instead of the group ID, so relays cannot follow a group over time.
- Members who were away receive the current state when they next reach an admin. They never receive missed messages.
- Every phone in the group drops messages from a profile on the ban list. Admins refuse its requests and invitations, and participants refuse to give it a public group’s key. This is not secrecy: a banned person can get a public group’s key with a new profile.
- A report holds the group ID, reported profile ID and a reason code. Send it over private sessions to reachable admins other than the reported profile. Accept it only from a private group member or, in a public group, any profile that is not banned. Limit reports per sender.
- The last admin leaves only after the new admin acknowledges the state that promotes them. Deleting a group sends a final signed state that closes it. Former members erase the key and pass that state on without it, but only to other former members of a private group.
- Before erasing a profile, send `25` to the reachable admins of its groups. Without one in reach, its name stays in the member list until an admin removes it.
- Public groups use the same format, and the key is given to anyone who asks and is not banned. This encryption offers no confidentiality from people nearby.
- A reachable admin broadcasts the group notice for a private group only while requests are enabled. Any reachable member can broadcast it for a public group. Stay silent when the same notice was heard recently.
- Notices carry the image hash, never the image. A phone requests the image from the notice’s source only when the group is shown on screen and the hash is not already held. Limit requests per source.
- Notices and their images are sent in clear because they are meant for nonmembers. They are not proof of a group’s identity, so anyone could copy a name and image. The sender’s profile is not revealed. Members of a private group with requests disabled exchange the image over private sessions only.
- QR invitations contain a random single-use secret, the admin’s temporary routing ID and an expiry of 2 minutes†. The admin accepts it once, over a direct link. Never send the secret itself, because someone else could answer at the scanned routing ID. Send a proof: the first 16 bytes of the SHA-256 hash of `"orbit-invitation-v1"`, the secret, the admin’s X25519 key and the guest’s X25519 key.

The group design is custom. Messaging Layer Security (RFC 9420) is a reviewed standard, but it needs members to agree on the order of changes, which a mesh that splits and merges cannot guarantee. Obtain an independent security review before release.

## Content encoding

Integers are big-endian. A *field* is a 2-byte length followed by that many bytes. A *hash field* is empty or 32 bytes. Dates are 8-byte Unix seconds. Reject unknown flags, wrong lengths and trailing bytes.

An encrypted payload decrypts to a 1-byte type, a 16-byte message ID, a content field and zero padding. Pad to 96, 192 or 454 bytes, then to a multiple of 256. The Noise prologue is `orbit-mesh-v1` and handshake payloads are empty.

| Type | Content |
| --- | --- |
| `00` Alive | None. Refreshes a route |
| `01` Profile | Profile ID, X25519 key, Ed25519 key, name field, bio field, flags (bit 0 meeting details, bit 1 saving), photo hash field, signature. Sign `orbit-card-v1`, the handshake hash and the preceding content |
| `02` Photo request | Hash, 1-byte part index |
| `03` Photo part | Hash, 1-byte index, 1-byte count, bytes field |
| `04` Next routing ID | 8 bytes |
| `05` Acknowledgment | Message ID |
| `10` Emoji | Text field with exactly one emoji |
| `11`, `13`, `14` Connection request, connection ended, save request | None |
| `12`, `15` Connection response, save response | 1 byte, 1 for accepted |
| `16` Text | Flags (bit 0 ephemeral, bit 1 compressed), send date, text field |
| `20` Group sync | Group ID, 4-byte epoch held |
| `21` Group state | Key field, empty for an older state, then the state |
| `22` Access request | Group tag |
| `23` Request declined | Group name field |
| `24`, `25` Access removed, member left | Group ID |
| `26` Report | Group ID, reported profile ID, reason (1 spam, 2 harassment, 3 inappropriate, 4 other) |
| `27` Report resolved | Group ID, reported profile ID, reporter profile ID |
| `28`, `2A` Invitation opened, invitation accepted | 16-byte proof |
| `29` Invitation details | Group summary |

- Acknowledge types `10` and above after accepting them. Retries reuse the message ID in a new encrypted packet. Answer a repeat with the same acknowledgment and process it once.
- Answer a text from a profile that is not connected with `13`, so that both phones agree again.
- Discard an unfinished handshake when the other phone appears on a new direct link, then start again. Its messages may have been lost with the old route.
- A **group summary** is a private flag, name field, image hash field and description field. A **member** is an X25519 key, an Ed25519 key and a name field of up to 40 bytes.
- A **group state** is the group ID, 4-byte epoch, summary, requests flag, closed flag, admins, members, banned profile IDs, key hash, previous key hash, signer profile ID and signature. Lists start with a 1-byte count. Sign `orbit-group-v1` and the preceding content.
- A **group notice** is the tag followed by the summary.
- A **group message** is the tag followed by a ChaCha20-Poly1305 nonce, ciphertext and authentication tag, with the group tag as associated data. The plaintext is the group ID, epoch, message ID, author, text content as in type `16`, and a signature over `orbit-group-text-v1` and the preceding content.
- Derive keys with HKDF-SHA256, no salt and these labels: `orbit-group-tag-v1` and `orbit-group-text-v1` from the group key, `orbit-lookup-v1` from the X25519 secret of two contacts. A group tag is the first 8 bytes of the HMAC of the 4-byte hour number.
- A **QR invitation** is `ORBIT1:` and the Base64 of the secret, routing ID and expiry date.

### Bio formatting

A bio is text where `**` turns bold on or off and `*` turns italic on or off. A backslash before `*` or another backslash makes it literal. Read three asterisks as bold, then italic. Show everything else as plain text, including links.

## Profile and group images

Both use the same format.

- 352 × 352 px square, baseline JPEG, sRGB, 4:2:0, at most 24 KB (24,576 bytes). This covers the design’s 117-point portrait at 3× scale.
- Start at quality 0.8 and reduce it until the photo fits. Create a new image from the pixels so that no metadata survives. Encode once when the profile or group is saved.
- JPEG is the one format that both platforms can encode and decode on every supported version. HEIC and AVIF support varies across Android devices.
- Identify an image by its SHA-256 hash and send it in 4 KB parts that can be retried separately. A full photo takes about 55 packets, or roughly 1.5 seconds per link at 25 ms per packet†.
- Before decoding, check the byte count, hash, JPEG header and exact dimensions.

## Implementation and proof

- Use CryptoKit for the primitives on Apple platforms. On Android, use an established library such as Bouncy Castle or Tink. Never write custom primitives.
- Check both Noise implementations against published test vectors. Both apps must also parse the valid and malformed packets in [SamplePackets.json](OrbitTests/SamplePackets.json) identically. A sample without `content` must be rejected. Add samples when the format gains something, and never change existing ones for the same protocol version.
- Build and test the packet format and encryption first, without Bluetooth. Add the radio after that.

### Background behavior on iOS

- Orbit declares both Bluetooth background modes and sets restore identifiers, so iOS can relaunch it for a Bluetooth event after ending it to free memory. iOS does not relaunch an app the person closed from the app switcher.
- After a relaunch, close every connection iOS restored. Its session ended with the old process, so both phones connect and handshake again.
- In the background, iOS reports each neighbor once per scan. Start the scan over after a link is lost or a backoff ends, or a returning neighbor stays unnoticed.
- iOS decides when background scans run. Delays and missed neighbors are expected and still need measuring on devices.

Verify these on physical devices before fixing the format:

1. Android finding an iPhone whose app is in the background. iOS moves the service UUID into an Apple-specific format there, so ordinary Android scan filters may miss it.
2. Real write and notification sizes between iPhone, Mac and several Android brands.
3. The time and battery cost of handshakes in a room with 30 or more phones.
4. Whether a new Bluetooth address appears after a profile switch.

## Prior art

[Bitchat](https://github.com/permissionlesstech/bitchat) solves a similar problem, with separate iPhone and Android apps that share one format. Orbit learns from its experience with Bluetooth roles, packet sizes, relay timing, Noise encryption and group keys. Compatibility is not a goal. Orbit differs mainly by never broadcasting names or permanent keys, and by excluding internet transports, stored delivery and audio.

The review covered [Bitchat for iOS](https://github.com/permissionlesstech/bitchat/tree/18cfe41e06418dd5aec1818c29a17c765a8dd5de) and [Bitchat for Android](https://github.com/permissionlesstech/bitchat-android/tree/4ea25fe74aebc911212b902de5c2ea0844f34bd2). If any Android code is reused, keep its MIT license notice.
