# Orbit protocol, version 1 proposal

**Status:** proposal. Nothing here is implemented. Numbers marked † are starting points to confirm on physical devices.

This is the shared contract for iPhone, iPad, Mac and Android. The [requirements](REQUIREMENTS.md) take precedence. It draws on a review of [Bitchat for iOS](https://github.com/permissionlesstech/bitchat/tree/18cfe41e06418dd5aec1818c29a17c765a8dd5de) and [Bitchat for Android](https://github.com/permissionlesstech/bitchat-android/tree/4ea25fe74aebc911212b902de5c2ea0844f34bd2), two separate codebases that share one wire format.

## What to take from Bitchat

| Topic | Bitchat | Orbit |
| --- | --- | --- |
| Bluetooth roles | Every phone is a GATT central and peripheral, with one service and one characteristic | Same structure, with Orbit’s own UUIDs |
| Packet | Big-endian binary header, TTL 7, 8-byte IDs, 469-byte fragments | Same approach, with a smaller type set and fixed header |
| Private chat | `Noise_XX_25519_ChaChaPoly_SHA256` | Same |
| Presence | Broadcasts the nickname, permanent public keys and neighbor IDs in clear | Broadcasts only a random temporary ID |
| Peer ID | Derived from the permanent key and never changes | Random and rotating |
| Groups | Shared key replaced on each membership change, with signed messages, up to 64 members | Same approach, with a rotating group tag |
| Photos | JPEG, 448 px and a 45 KB target on iOS, 512 px on Android | JPEG with one exact size and byte limit |
| Offline delivery, internet, audio | Couriers, message sync, Nostr, voice | Excluded |

Orbit cannot join the Bitchat network. Bitchat’s presence messages would expose a permanent identity and link profiles. Its [rotation design](https://github.com/permissionlesstech/bitchat/blob/18cfe41e06418dd5aec1818c29a17c765a8dd5de/docs/PEER-ID-ROTATION.md) addresses this but is not in use.

Bitchat for iOS is released into the public domain and Bitchat for Android under the MIT license. Keep the MIT notice with any Android code reused.

## Bluetooth link

- Service UUID `B632F23D-2D86-4262-917A-95569942C673`. Characteristic UUID `99022C2A-A347-4D62-BA22-F383C315EFC5`, supporting write without response and notify.
- Advertise the service UUID only. Never include a device name, profile data or a routing ID. iOS allows apps to advertise only a name and service UUIDs, so Android must not depend on manufacturer or service data.
- Android requests an MTU of 517 before sending data. iOS negotiates automatically, so read the actual write and notification limits for each link.
- A mesh packet is at most 512 bytes. When a link carries less, split the packet into link segments and rejoin them at the next phone. Each segment starts with one byte holding a last-segment flag (bit 7) and an index (bits 0–6). Other limits never depend on the MTU of a single link.
- Keep at most 6 outgoing links†. If two phones connect in both directions, keep one link.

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
| `0x03` | Group notice | 7 | Requestable private group or public group name and temporary tag |
| `0x10` | Handshake | 7 | Noise handshake message |
| `0x11` | Encrypted | 7 | 8-byte counter and Noise ciphertext |
| `0x12` | Group message | 7 | Group tag, nonce and ciphertext |
| `0x20` | Fragment | As original | 8-byte set ID, 2-byte index, 2-byte count and up to 466 bytes |

- Drop packets with an unknown version, inconsistent length, more than 7 links remaining or a creation time more than 120 seconds away† from the local clock.
- Remember the source and packet ID of recent packets, up to 1,000 entries for 5 minutes†. Process and relay each packet once.
- Decrement links remaining before relaying. With 6 or more neighbors, cap broadcasts at 5 before decrementing. Wait a random 10–220 ms† and cancel the relay when a neighbor has already sent it. Never return a packet to the link it came from.
- Reassemble at the destination only. Relays forward fragments without joining them. Allow at most 32 fragments per set, 64 sets in progress and 30 seconds† per set.
- Do not compress. Text is short, photos are already compressed, and this avoids decompression attacks.
- The header is not authenticated. Treat hop counts and presence as hints. Only a completed handshake proves who is there.

## Identity

- Each profile generates its own X25519 key for Noise and Ed25519 key for signatures. Store them in the Keychain or Android Keystore-protected storage, available after first unlock and only on this device. This allows reception while the app is locked and prevents transfer to a new phone.
- The profile ID is the SHA-256 hash of `"orbit-profile-v1"`, the X25519 public key and the Ed25519 public key. The short form in the design, such as `0C93-F72B`, is for display only. Compare the full ID in code.
- The routing ID is 8 random bytes, replaced every 15 minutes† and never derived from a key. Send the next one to active chat partners inside their encrypted sessions.
- On profile switch or sharing stop, drop all links and sessions, stop advertising, clear pending work and wait a short random time before starting again with new IDs. iOS does not let an app force a new Bluetooth address, so a nearby observer may still link the two by address or timing.
- A hidden phone may relay but never sends presence, starts or answers a handshake.

## Discovery and private messages

1. A shared profile broadcasts presence every 4 seconds while isolated and every 15–30 seconds once connected†.
2. A phone that also shares a profile starts a Noise `XX` handshake with a new routing ID. The profile keys travel encrypted. Limit concurrent handshakes in crowded places and handshake direct neighbors first.
3. Inside the session, each side sends its profile ID, public keys, username, bio, both flags and photo hash, with a signature over the handshake hash. The receiver checks that the X25519 key matches the session.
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
| Text, with lifetime and original send time | Connected profiles only. Drop otherwise |
| Delivery acknowledgment | Sent after validation. Never means read |
| Group invitation, request, decision, state | As authorized below |

Include the packet counter as the Noise nonce and reject repeats with a sliding window of 1,024. Start a new session at least every hour†. Text is limited to 4,096 bytes and the bio to 512 bytes, both in UTF-8.

## Groups

- A group has a random 16-byte ID, a name, a member list, an admin list, a 32-byte key and an epoch number. The limit is 64 members†.
- Admins sign each group state and send it to members over private sessions. Accept it only from an admin listed in the state already held.
- Every private group membership change creates a new random key and raises the epoch. Removed members cannot read later messages. New members cannot read earlier ones.
- If two admins make changes at once, both states have the same epoch. All members keep the state with the lower key value, and the losing admin reapplies the change. A removal must be reapplied automatically.
- Encrypt messages with ChaCha20-Poly1305 and a random nonce. The author signs the group ID, epoch, message ID, time, lifetime and text inside the ciphertext, because any member could otherwise write as someone else.
- Messages carry an 8-byte tag derived from the group key and the current hour instead of the group ID, so relays cannot follow a group over time.
- Members who were away receive the current state when they next reach an admin. They never receive missed messages.
- Public groups use the same format, and the key is given to anyone who asks. This encryption offers no confidentiality from people nearby.
- QR invitations contain a random single-use secret, the admin’s temporary routing ID and an expiry of 2 minutes†. The admin accepts it once, over a direct link.

The group design is custom, as in Bitchat. Messaging Layer Security (RFC 9420) is a reviewed standard, but it needs members to agree on the order of changes, which a mesh that splits and merges cannot guarantee. Obtain an independent security review before release.

## Profile photos

- 352 × 352 px square, baseline JPEG, sRGB, 4:2:0, at most 24 KB (24,576 bytes). This covers the design’s 117-point portrait at 3× scale.
- Start at quality 0.8 and reduce it until the photo fits. Create a new image from the pixels so that no metadata survives. Encode once when the profile is saved.
- JPEG is the one format that both platforms can encode and decode on every supported version. HEIC and AVIF support varies across Android devices.
- Identify a photo by its SHA-256 hash and send it in 4 KB parts that can be retried separately. A full photo takes about 55 packets, or roughly 1.5 seconds per link at Bitchat’s pacing of 25 ms per fragment.
- Before decoding, check the byte count, hash, JPEG header and exact dimensions.

## Implementation and proof

- Use CryptoKit for the primitives on Apple platforms. On Android, Bitchat relies on Bouncy Castle and Tink. Never write custom primitives.
- Check both Noise implementations against published test vectors. Keep a shared file of Orbit packets, valid and malformed, that both apps must parse identically.
- Build and test the packet format and encryption first, without Bluetooth. Add the radio after that.

Verify these on physical devices before fixing the format:

1. Android finding an iPhone whose app is in the background. iOS moves the service UUID into an Apple-specific format there, so ordinary Android scan filters may miss it.
2. Real write and notification sizes between iPhone, Mac and several Android brands.
3. The time and battery cost of handshakes in a room with 30 or more phones.
4. Whether a new Bluetooth address appears after a profile switch.
