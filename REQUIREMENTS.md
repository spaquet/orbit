# Orbit app requirements

Orbit lets people meet nearby and chat over Bluetooth. These requirements cover the user experience, profiles, privacy, chat, Bluetooth mesh and energy use. Packet formats and protocol parameters are defined separately in [PROTOCOL.md](PROTOCOL.md).

## Apple platforms and appearance

- Support iOS 26.0 and later. Follow Apple’s Human Interface Guidelines and use standard Apple controls, navigation, typography, symbols and materials wherever possible.
- Support iPhone, iPhone Duo and iPad natively. Support Mac where the platform allows, starting with the iPad app on Apple silicon. Adapt to the available space rather than the device model.
- Support light and dark appearances and follow changes to the system setting while the app is open. Keep text, photos, selection, sharing and proximity states legible in both. Support Dynamic Type and VoiceOver. Never convey status through color alone.
- Design for iPhone Duo in both folded and unfolded configurations. On the outer display, keep every action accessible in a compact navigation flow. Keep the tab bar at the bottom in both configurations. On the inner display, use the extra space for related tasks together, such as a people list with the selected profile, or editing with a live preview.
- Respect system safe areas and fold regions. Where a partially open posture divides the display, keep controls reachable and meaningful content clear of the fold. Use Apple’s adaptive layout APIs where available.
- Folding, unfolding, rotating or resizing must preserve the active profile, sharing state, current view, selection, scroll position and unsaved edits. A transition must never expose another profile’s private data.

## First launch

Keep onboarding to at most three app screens. Preserve progress and draft details when navigating back or changing the Duo posture.

1. **Welcome** explains local Bluetooth chat, automatic relaying and control over profile visibility.
2. **Permissions** explains Bluetooth and optional local notifications before their independent system prompts. Allow setup to finish offline if Bluetooth is denied. Explain how to enable access later. Declining notifications must preserve in-app activity.
3. **Profile** offers a username, a [profile photo](#profile-photos), a formatted bio, meeting privacy and an explicit sharing choice. Finish in People.

On the unfolded display, pair the profile form with a live public preview, conversations with their list or group details, and nearby people with the selected profile. In tabletop chat, place the conversation above the fold and composition controls below it.

## My profiles

A person can create and manage multiple independent profiles. At most one may be shared at a time. Make the currently shared profile obvious and allow sharing to stop. Browsing or editing a profile must not silently share it. Sharing stays off until the person turns it on, including in the onboarding choice. After any restart, return to the same selected profile and sharing state.

| Public field | Requirement |
| --- | --- |
| Photo | Use a standardized, compressed thumbnail suitable for Bluetooth. Remove embedded metadata, including location. Agree on dimensions, encoding and byte limit with the exchange specification. |
| Username | User-facing name. Never use it as proof of identity. |
| Profile ID | Unique to this profile and stable across encounters. Never derive it from a visible device or account identifier. |
| Meeting details flag | One switch controls whether recipients may retain meeting time and place. On by default. |
| Saving flag | Controls whether others can save the profile or only view it while reachable. A view-only profile also cannot save others directly. Saving is allowed by default. |
| Bio | Provide Bold, Italic and Emoji controls with live formatting. Support selected text and new typing without requiring Markdown. Preserve formatting across supported platforms without loading remote content. |

Each profile also holds a private setting for the message lifetime its composer selects by default. It starts as Standard. It is never shared with others.

Changes to either flag apply to future meetings only. Copies already saved stay as they were. Orbit apps enforce the flags on the receiving device. They cannot stop someone from copying what they can see, so never describe view only as copy protection.

### Profile photos

- Offer **Choose photo** on the Profile step of onboarding and when creating or editing a profile. Present both sources in a sheet within the form. Keep setup at three screens.
- **Photo Library** uses the system picker for a single image without requesting broad library access. **Take Photo** opens the camera for a still image with a retake option. Request camera access only when someone chooses to take a photo or scan an invitation. If access is denied or the camera is unavailable, explain why and keep Photo Library available.
- Preview the circular portrait before applying it. On supported devices, offer **Style with Apple Intelligence** as an optional action using Image Playground. It works on the device on iOS 26 and on Apple’s servers (Private Cloud Compute) from iOS 27. There, before the first use, explain that the photo and description are sent to Apple and that internet access is needed, and let the person cancel. Show a labeled thumbnail picker with **Original** selected by default and supported styles such as **Animation**, **Illustration** and **Sketch**. Mark the selection, update the preview and let people return to Original before accepting. Allow a description of the desired setting when supported. Never send photos or prompts to anyone else, including external providers. Hide the action when unavailable. If generation fails or is canceled, keep the original usable.
- Offer automatic enhancement and precise background replacement when supported on device. Keep Original available, never run these two tools off the device and hide unavailable tools.
- **Use Photo** updates only the current draft and its public preview. Commit the photo on Save or Finish setup. Cancellation or a failed import preserves the previous portrait and other edits. Leave the library original untouched. Retain and exchange only the standardized, metadata-free thumbnail after saving. Discard temporary images when finished.

## Identity and storage

- Keep a separate contact list, meeting history and proximity matches for each local profile. Switching must remove the previous profile’s matches and prevent late events from appearing under the new one.
- Recognize only the same authenticated remote profile. If a known person presents another profile, treat it as unknown. Never show a known-person badge, suggestion, notification or other link between the profiles.
- Do not expose shared identifiers, keys or device metadata that link profiles. Never match on photos, names, bios or Bluetooth device identity. Account for transport-level correlation in the separate protocol design. Reused public content may still let people recognize each other.
- Let users securely save another person’s public profile. Encrypt saved profiles, photos and permitted meeting details at rest. Protect keys with the iOS Keychain. Prevent disclosure through logs, caches, backups and app switcher previews.
- When stored data can’t be read, say so and try again later. Never replace it with an empty profile or restart setup.

### App lock

Always require Face ID, Touch ID or the device passcode to open Orbit and when returning to it from the background. Relaying, message reception and generic notifications continue while the app is locked. Received content stays encrypted and unread. On a device with no passcode, keep Orbit locked and ask the person to set one in Settings.

### Blocking, deletion and recovery

- Blocking is silent and applies only to the local profile that blocks. Hide the person from every view and drop their messages, emoji and requests. Never suggest that another local or remote profile is related. A blocked person can return under a new profile. Opaque traffic may still be relayed for them.
- Removing a contact erases their saved profile, meeting details, connection and chat from this device. Deleting a local profile erases its contacts, chats, groups and keys after confirmation. Copies on other people’s devices remain.
- Profiles and contacts cannot be recovered on another device in version 1. Exclude them and their keys from backups and explain this before deletion.

## People views

Each view is scoped to the selected local profile. Hop counts measure Bluetooth links from this device. One hop is direct and two hops use one relay. Reachability does not establish physical distance.

| View | Who appears |
| --- | --- |
| Near Me | Shared profiles currently reachable by a direct Bluetooth connection, saved or not. |
| In Proximity | Shared profiles currently reachable in one or two hops, including Near Me, saved or not. |
| People Met | All profiles saved through encounters, including those currently offline. |

Distinguish people not yet saved with a text label. Allow viewing their profile, saving it when both profiles allow saving, sending an emoji and requesting a connection. Direct saving needs no approval and does not notify the other person.

Remove expired reachability from both live views. Show a profile only once even when multiple routes exist. Losing reachability must not erase a saved contact. Discard unsaved profiles when they are no longer reachable.

## Profile interactions

Offer **Send Emoji** on a reachable person’s profile so someone can wave 👋 or send a smile 😊 without starting a conversation.

- Let the sender choose and send exactly one emoji. Accept a single combined emoji such as 👋🏽 or 👩‍🚀. Reject text, multiple emoji and attachments.
- Deliver it privately from the currently shared profile to the selected recipient over the live Bluetooth mesh. Apply the same authentication, encryption and duplicate suppression as direct messages. If unreachable, indicate that sending is unavailable. Never queue it for later.
- Show the emoji and sender to the recipient in Orbit’s interactions for the receiving profile. Let them view it without opening a chat. Sending or viewing an emoji must never create a conversation, add a chat history entry or publish a reaction on the person’s profile.

### Connections

A one-to-one chat requires a connection approved by both people. A stranger can send an emoji to get attention, but never a message.

- Offer **Connect** on a reachable profile. The recipient sees the request in Activity and explicitly accepts or declines. The request carries no free text. An emoji never creates or implies a connection.
- Bind the connection to the two profiles involved. Reject one-to-one messages from anyone else at the protocol level. Rate limit emoji and requests from strangers.
- Accepting a connection allows chat but never saves either profile. For an unsaved connection, keep only what the chat needs: the username, the profile’s ID and keys, and the local history. Show it in Chats, not in People Met.
- Either person can end the connection. Blocking or removing the contact ends it. Group membership does not create one.
- Ending a connection alone keeps the chat on each phone as read-only until its messages expire under the normal [lifetime rules](#message-lifetime-and-local-history). Offer **Delete chat** to erase the local copy sooner. If the two people connect again, the chat continues with whatever history remains.

### Saving each other’s profile

- When both profiles allow saving, either person can save the other without approval.
- View only works both ways. If either profile is view only, neither person can save the other directly. Explain this beside the setting.
- Once connected, either person can choose **Save profiles** in the chat or on the profile. Offer it until both have agreed, even to someone who already saved the other directly. The other person sees the request in Activity and accepts or declines. Accepting saves each profile on the other person’s device and leaves the view only setting unchanged for everyone else. Declining changes nothing and the chat continues.
- Meeting details still follow each profile’s own flag.

## Meeting privacy

The person being met sets the permission on their shared profile. Apply it independently in each direction.

- When permitted, support meeting time and an optional place supplied by the exchange or entered or edited by the recipient.
- When denied or unavailable, omit both time and place from storage and display. Disable manual place entry and discard supplied details. Do not reconstruct them from logs or show a chronological ordering that reveals the hidden information.
- A private meeting can still appear in People Met without time or place.

## Chat and group access

Support one-to-one text chat and public and private group chat. Exclude audio in every chat mode to avoid leaving a voice recording that could identify a person. Do not offer voice messages, audio attachments, audio calls or push-to-talk. Chat must work without microphone access.

Render valid HTTP and HTTPS URLs as accessible, tappable links in direct and group messages, including ephemeral messages. Display the destination for confirmation before handing the link to the external browser. Explain that opening it may use the internet and leave browser history. Orbit must never automatically fetch previews, resolve destinations, or run embedded markup. Keep other schemes and invalid links as plain text.

The creator must choose **Public** or **Private** before opening a group. Show the access policy before joining and in the conversation. Membership and administrator authority belong to the participating profile. Switching profiles must never transfer access or reveal another profile’s groups.

| Group type | Who can join | Who can read and post |
| --- | --- | --- |
| Public | Anyone on the reachable mesh without prior approval | Participants should assume anyone nearby on the mesh can join and read what they share. |
| Private | Only profiles admitted by a current group administrator | Authenticated members only, with end-to-end encryption. |

### Group image and description

- Every group has a name and an image. Admins choose the image when creating the group or later, with the same sources, tools, review and privacy rules as [profile photos](#profile-photos). Until then, show a default Orbit group image.
- Public groups can also have a short plain text description of up to 240 bytes. Private groups have none.
- Show the image wherever the group’s name appears in the app: group lists, chat headers, group details, join screens and invitations.
- In lists of groups to join, show the image, name and access type. For public groups, also show the description.
- Only admins can change the name, image or description. Members receive changes when they can next reach an admin.
- Before saving, explain that anyone nearby can see a public group’s image, name and description. For private groups, explain that people nearby can see the image and name while access requests are enabled.

### Message lifetime and local history

Start each composer with the active profile’s default message lifetime.

Provide **Message privacy** in the profile and in every group’s details for members and admins. Explain who can read messages in that group, the standard history limit, independent ephemeral viewing and screenshot limitations. Keep membership rules separate from each sender’s message lifetime choice.

For every message, the sender can choose **Standard** or **Ephemeral** before sending. Show the selected mode in the composer and identify ephemeral messages to recipients. Apply the same rules in one-to-one, public group and private group chats. Preserve the sender’s choice across the mesh. Recipients and group admins cannot convert an ephemeral message to standard history.

- **Standard.** Each participant may keep encrypted local history for up to 90 days, measured from the original send time. Reading, reopening or reconnecting never restarts the clock. Hide expired content immediately and purge it at the first opportunity, before displaying history after suspension or restart.
- **Ephemeral.** Treat a message as read when its content is first presented to the recipient in the active, visible conversation, including through VoiceOver. Delivery, a notification, a chat list preview or opening a conversation with the message offscreen or below a sheet does not count. Keep unread content encrypted locally for at most 24 hours from the original send time, then delete it.
- **On first read**, consume the message and delete its stored content. Keep only the in-memory presentation needed to finish reading it during that visit. Clear it when the recipient leaves the conversation, switches profiles, backgrounds the app or ends the session. Returning to the chat, restoring a window or receiving a duplicate must never reveal it again. Folding or unfolding the Duo while continuing to read is the same visit.
- **In groups**, each participant consumes their own copy independently. One person reading a message must never remove another person’s unread copy. Deletion requires no network connection, public read receipt or group-wide acknowledgment.
- Keep ephemeral content out of the sender’s persistent history, notification previews, chat list snippets, search indexes, quoted replies, forwarding, logs and backups. Delete derived copies of expired standard messages under Orbit’s control. Local history must never supply missed messages to offline participants.

### Screen capture privacy

The goal is to keep all Orbit content out of screenshots and recordings, including profiles, chats, group invitations and QR codes. Apply protection to every window, sheet and pane, in both Duo configurations.

- Use supported platform capture prevention wherever available. Obscure Orbit before app switcher snapshots and while the system reports recording, mirroring or screen sharing. Concealed messages must not count as read.
- **iOS limitation.** Apple’s [screenshot notification](https://developer.apple.com/documentation/uikit/uiapplication/userdidtakescreenshotnotification) arrives after capture. The current iOS SDK has no supported general-purpose way to block a still screenshot of arbitrary app content. [Scene capture state](https://developer.apple.com/documentation/uikit/uitraitcollection/scenecapturestate) covers ongoing capture. Do not rely on private APIs or secure text field workarounds.
- Explain the limitation before users rely on ephemeral messaging. Orbit cannot guarantee that a recipient has not captured or photographed the screen. Deletion applies to copies under Orbit’s control.

### Private group admission

1. **In-person invitation.** A current administrator displays a short-lived, single-use QR invitation. The joining person scans it in the administrator’s presence, reviews the group and confirms the profile to use. Bind redemption to that profile and the administrator’s live, direct BLE session. Reject expired, replayed or forwarded invitations without the in-person exchange. The QR code carries invitation verification data only. Keep chat content, persistent credentials and group keys out of it.
2. **Access request.** An administrator can enable or disable requests for the group. When enabled, a reachable nonmember can request access using the selected profile. A current administrator must explicitly approve or decline. A pending or declined request grants no access. When requests are disabled, only in-person invitations can admit new members.

When requests are enabled, list the group to people within seven Bluetooth links while one of its admins is reachable. Show only its image, name and that it is private. Omit the member list, member count and admin identity. Explain this visibility beside the setting.

Verify admin authority when granting access. Ordinary members and forwarding devices cannot admit others. Expose only the group information needed to request access. Protect group content and the member list from applicants and nonmember relays. When a member leaves or is removed, revoke their ability to send or decrypt future messages. Admission must not trigger a backlog download.

### Members, reports and bans

- **Member list.** Only members of a private group can see its member list. Public groups show no list or count to anyone, including admins. Explain that people in a public group can still see who posts.
- **Group actions.** In a private group, start from the member list or a message’s author. In a public group, start from a message’s author. Admins can make someone an admin, remove a private group member, or ban someone.
- **Report to admins.** Anyone in a group can report another participant, choosing Spam, Harassment, Inappropriate content or Other. The group’s reachable admins are notified and see the reported person, the reason and who reported. Explain this before sending. Never attach messages or tell the reported person. A report about an admin goes only to the other admins.
- Reports travel live like any message. If no eligible admin is reachable, say so, offer to block the person and never queue the report.
- **Decision.** Admins can ban the person or dismiss the report. A report never bans anyone automatically. Resolving it clears it for the other admins when they are reachable.
- **Ban.** Only an admin can ban, after confirmation. A ban ends membership and any admin role. The profile cannot post, request access, use an invitation or rejoin until an admin lifts the ban from **Banned people**, which only admins can see. Lifting a ban does not restore membership. Removing a member without a ban lets them ask to return.
- Tell a removed or banned person that they no longer have access, without naming the admin or a reporter. Other people learn of the change when they next receive the group’s current state.
- **Limits.** A ban applies to one profile in one group. The person can return with a new profile, and can still read a public group because anyone nearby can. Explain this to admins. Never try to link the new profile to the banned one.
- **Last admin.** The last admin must choose another admin before leaving and can leave once that person’s phone confirms. In a public group, offer reachable people who have posted. If nobody else is in the group, or nobody has posted in a public one, offer to delete the group instead. Before deleting a profile that is a group’s last admin, offer the same choice but never prevent the deletion.

## On-device notifications

Let people know when they receive a message or someone initiates or responds to an interaction involving their active profile. Use Apple’s UserNotifications framework to create local notifications after Orbit receives and validates the event over BLE. No remote push service, internet connection or background polling is allowed.

| Received event | Who receives the alert | Example notification |
| --- | --- | --- |
| Standalone profile emoji | Recipient | New interaction |
| Standard or ephemeral direct message | Recipient | New message |
| Public or private group message | Participating group member | New group message |
| Group invitation or response to an access request | Invited person or requester | New group activity |
| Request to join a private group | Authorized group admins | New access request |
| Report about someone in a group | Eligible group admins | New group report |

- Notify only for actionable events or updates addressed to the active profile. Never alert for forwarded packets, passive discovery, proximity changes, another profile’s activity or the user’s own messages. Suppress duplicate alerts across mesh routes and group bursts by conversation.
- Ask for permission in context and respect iOS notification settings and Focus. Show unread messages and pending interactions in the app even if permission is denied. When the relevant conversation or interaction is already visible, update it in place without a redundant banner.
- Keep alerts generic across the lock screen, banners and Notification Center. Omit message text, standalone emoji, names, photos, profile IDs, group names, locations and invitation credentials. Never include ephemeral content in notification payloads. Receiving, previewing or dismissing an alert never marks a message as read or resolves a request.
- Tapping an alert opens the relevant conversation or interaction only after confirming the active profile, authorization and event validity. Never switch profiles automatically. Remove pending and delivered alerts when read, resolved or expired. Clear the previous profile’s alerts and badges on switch.
- Locked and background alerts depend on iOS allowing Bluetooth reception and app execution. Never imply that Orbit can notify about an event it did not receive.

## Bluetooth peer-to-peer mesh

Orbit must work with Wi-Fi and cellular disabled and Bluetooth enabled. Discovery, profile exchange, messaging, acknowledgments and relaying use Bluetooth Low Energy (BLE) exclusively. No server, internet connection, central coordinator or fallback radio is required or permitted for these operations.

### Automatic live relaying

- Relay eligible traffic automatically whenever participating in the mesh, subject to resource limits. No per-message approval is needed.
- When profile sharing is off, relay only if peers cannot identify the user through Orbit. Use fresh temporary routing state. Never publish a profile, answer profile recognition requests, trigger known-contact alerts or appear in people views while hidden. If the platform cannot maintain this separation, suspend relaying. Explain that nearby radios may still detect Bluetooth activity.
- Never retain messages for later delivery to offline recipients, even as ciphertext. This applies to senders, relays and groups. Allow bounded in-memory buffering only for an active transfer, including fragmentation and immediate retries. Release payloads on completion, route loss, failure or expiry. Never write relay payloads to disk, logs or backups. Duplicate suppression may retain short-lived opaque IDs without content.
- Report unsuccessful live delivery. Reconnection must never automatically resend an old message or synchronize missed group history. Participant copies follow [message lifetime and local history](#message-lifetime-and-local-history).

### Discovery and delivery

- Use Core Bluetooth on iOS. Participating devices can advertise, discover, connect and relay. Define a versioned application protocol that Android BLE peers can implement, including framing, size limits, fragmentation, error handling and compatibility tests.
- Prefer a direct connection. When the destination is out of range, participating peers can forward messages across multiple Bluetooth links. Adapt to peers joining, leaving and moving. No single device must remain present for the mesh to operate.
- Keep discovery lightweight. Advertise service availability and exchange only the information needed to establish a session. Transfer profile details and thumbnails on demand. Avoid resending unchanged content or distributing entire profiles throughout the mesh.
- Track fresh reachability using the shortest valid known path. A direct connection establishes one hop. A route through one relay establishes two. Expire stale routes and never infer live presence from delayed messages. The two-hop limit applies to In Proximity. Chat may traverse at most seven Bluetooth links from sender to recipient, including the first link (six intermediate relays).
- Give each logical message an opaque ID independent of device identity. Preserve it across retries and routes. Deliver a message to the conversation once, even when several peers forward it.
- Enforce a maximum hop count and finite lifetime. Decrement the remaining hop allowance at every relay. Following Bitchat’s approach, a relay with six or more connected neighbors caps the remaining broadcast allowance at five before decrementing. Never increase a lower allowance. Directed chat retains the seven-link ceiling. Suppress loops, duplicates and expired packets. Prefer known routes. When broadcasting is needed, limit forwarding in dense networks and stagger transmissions so peers can cancel redundant work.
- Distinguish local submission, relay acceptance and recipient-confirmed delivery. Only an authenticated acknowledgment from the intended recipient establishes delivery. Bound retries and surface failures without switching transports.
- Handle denied Bluetooth permission, Bluetooth being off, disconnection and operating-system suspension. Show when availability is unknown. Resume and refresh stale state when possible. Continuous locked or background operation cannot be assumed.

### Identity and private chat

| Identifier | Purpose and lifetime |
| --- | --- |
| Profile ID | Stable for one profile across encounters. Authenticate it with credentials unique to that profile. |
| Routing ID | Temporary address for mesh traffic. Rotate during use and replace on profile switches. Keep it independent of any permanent device identifier. |
| Message ID | Identifies one logical message for duplicate suppression and acknowledgment. Never reuse it for unrelated messages. |

- Keep stable profile IDs, long-lived public keys and contact lists out of public discovery broadcasts. Recognize saved contacts through authenticated, profile-specific exchanges. A routing ID alone proves neither identity nor proximity.
- On profile switch or sharing stop, retire the old advertisements, sessions, routes and recognition state. Prevent queued traffic, delayed acknowledgments or callbacks from being attributed to another profile. Never announce an association between old and new identities.
- Protect private chat end to end using established, reviewed protocols with peer authentication, integrity and replay protection. Relays forward opaque content without access to plaintext or endpoint secrets. Minimize visible routing metadata and document residual risks such as timing and radio correlation.

### Battery and processing requirements

| Situation | Required behavior |
| --- | --- |
| Idle or isolated | Use filtered discovery and system callbacks. Back off unsuccessful scans and connections. Avoid busy loops, frequent timers and repeated full peer-list scans. |
| Active chat | Prioritize small interactive messages. Respect BLE flow control, batch nonurgent updates and avoid unnecessary acknowledgments or retransmissions. |
| Crowded room | Cap concurrent connections, pending work, relay traffic and caches. Coalesce redundant events. Keep one noisy peer from consuming the whole processing budget. |
| Incoming data | Enforce size, fragment count, rate and reassembly limits before expensive processing. Drop malformed traffic early. Avoid repeated cryptography, decompression, decoding, storage writes and UI refreshes for duplicates. Preserve authentication checks. |
| Photos and profiles | Prepare a bounded thumbnail once per change. Reuse it within the profile and avoid recompressing images on every exchange. Relays must not decode images. |
| Low battery, thermal pressure or background operation | Reduce discretionary scanning, advertising updates, synchronization and relay work within platform limits. Preserve security and accurately report reduced availability. |

Use Bitchat’s [transport configuration](https://github.com/permissionlesstech/bitchat/blob/18cfe41e06418dd5aec1818c29a17c765a8dd5de/bitchat/Services/TransportConfig.swift) and [scan policy tests](https://github.com/permissionlesstech/bitchat/blob/18cfe41e06418dd5aec1818c29a17c765a8dd5de/bitchatTests/Services/BLEScanDutyPolicyTests.swift) as starting points for foreground idle scanning. These are requested scan schedules, not measurements of battery drain.

| Idle condition | Scan | Pause | Approximate scan duty |
| --- | --- | --- | --- |
| 1–5 connected peers | 5 s | 10 s | 33% |
| 6 or more connected peers | 3 s | 15 s | 17% |
| Low Power Mode, 0–5 peers | 3 s | 15 s | 17% |
| Low Power Mode, 6 or more peers | 2 s | 20 s | 9% |

Bitchat also requests continuous scans in some states, including recent traffic. Orbit should test brief increases during active discovery and back off when isolated. Avoid keeping the radio busy indefinitely on the strength of incoming traffic alone. iOS controls actual background scheduling.

Measure energy efficiency on physical devices with Instruments or equivalent tools. Compare equal-duration runs on the same hardware and OS with controlled screen state, peer count and traffic. Record CPU time, wakeups, memory, BLE activity, bytes forwarded and energy impact alongside discovery latency and delivery success. Compare with networking disabled and with the previous build. Target no more incremental energy use than Bitchat’s BLE mesh under matched loads at comparable delivery success and latency. Isolate internet and unrelated services in the comparison. Report incremental battery percentage points per hour over the networking-disabled baseline. The reviewed sources provide no verified hourly drain figure. Set absolute release thresholds after measurement.

### Design references

[Bitchat](https://bitchat.free/) demonstrates offline BLE mesh chat. Its [whitepaper](https://github.com/permissionlesstech/bitchat/blob/18cfe41e06418dd5aec1818c29a17c765a8dd5de/WHITEPAPER.md) and [relay controller](https://github.com/permissionlesstech/bitchat/blob/18cfe41e06418dd5aec1818c29a17c765a8dd5de/bitchat/Services/RelayController.swift) illustrate hop limits, staggered forwarding and density-aware relay decisions. Orbit excludes Bitchat’s internet fallback and persistent device identity. Its [peer ID rotation work](https://github.com/permissionlesstech/bitchat/blob/18cfe41e06418dd5aec1818c29a17c765a8dd5de/localPackages/BitFoundation/Sources/BitFoundation/PeerIDRotation.swift) is a design reference marked as unused by the shipping mesh at the reviewed revision.

## Acceptance checks

1. Save profile A, then encounter profile B on the same remote phone. B produces no match or notification for A, even with an identical name and photo.
2. Switch local profiles during a pending encounter. Verify only one is shared and no contacts, matches or delayed notifications cross profiles.
3. Verify direct, two-hop, three-hop and expired routes against the table above. Test Bluetooth behavior on physical devices, including locked and background operation.
4. Test both place sources with permission enabled and denied. Reopen the app and verify only permitted details persist.
5. On iPhone Duo, fold and unfold during profile editing and while viewing a selected contact. Verify the full portrait is visible on opening a profile, bottom navigation clears the home indicator, and the composer leaves the latest message visible in both appearances. Check that changing posture preserves drafts and scroll positions.
6. With internet radios disabled, verify direct chat, then place A and C out of direct range with B between them. Verify delivery through B, confidentiality at B and loss of reachability when B leaves. Repeat with mixed iOS and Android peers.
7. Introduce alternate routes, duplicate fragments, loops, expired packets and interrupted transfers. Verify one visible message, bounded work and no false delivery confirmations.
8. Inspect discovery traffic before and after a profile switch. Verify no stable device identifier or cross-profile link is exposed. Confirm a known contact remains recognizable after routine routing ID rotation.
9. Compare idle, isolated discovery, active chat and sustained relay workloads in sparse and crowded networks. Repeat in Low Power Mode, locked and background states. Record battery costs and delivery tradeoffs, including any untested scenarios.
10. Verify automatic forwarding with the relay profile hidden. Check that no contact recognizes the relay. Disconnect the recipient mid-transfer, reconnect and verify no queued delivery, persisted payload or group catch-up.
11. Test seven-link delivery and rejection of an eighth hop under controlled conditions. Verify dense broadcast limits independently of the two-hop proximity rule.
12. Verify public joining, both private admission paths, requests disabled, denial, QR expiry and reuse, unauthorized approvals, profile switching and member removal. Verify nonmembers cannot read private content and former members cannot decrypt new messages.
13. Verify that all chat modes work without microphone permission and reject audio content.
14. In each chat type, send both modes. Verify that offscreen, concealed and merely delivered messages remain unread. Read an ephemeral message, leave and reopen offline, then relaunch and replay a duplicate. Verify the content never returns, including in previews, search or quotes.
15. In a group, have one recipient read while another waits. Verify independent deletion and continued access for the unread recipient. Check that folding the Duo mid-read preserves the current visit.
16. Test the 90-day boundary for standard history and the 24-hour boundary for unread ephemeral messages, including expiry during suspension. Verify that reopening the conversation cannot extend retention.
17. Test screenshots, recording, mirroring and app switcher snapshots on supported physical devices, including QR invitations and both Duo displays. Record any exposed content and document platform limits separately from successful protections.
18. Verify direct and group message alerts, admin requests, invitations and responses with notifications enabled and denied. Test foreground, locked, background and Focus behavior on physical devices with Wi-Fi and cellular disabled.
19. Verify generic previews, duplicate suppression and profile switching. Dismiss an ephemeral alert and confirm its message remains unread. Confirm stale alerts cannot reveal expired content or open another profile. Check that relay-only devices receive no alerts.
20. Send 👋🏽 from a profile with no existing chat. Verify one private interaction, a generic alert and no conversation on either device. Repeat with an existing chat and verify its history is unchanged. Reject two emoji or accompanying text.
21. Format selected and newly typed bio text, insert an emoji, save and reopen. Verify the editor and public preview agree.
22. Check group privacy as a member and admin in both group types. Test direct and group links with punctuation, queries, unsupported schemes and embedded markup. Confirm that rendering or canceling a link makes no network request.
23. Complete onboarding with each combination of Bluetooth and notification decisions. Confirm denial does not block setup, returning to a previous step keeps edits, and a hidden profile stays hidden through layout changes.
24. In onboarding and Edit profile, try both photo sources, retake, cancel, deny camera access and fail a library import. Change posture during review. Verify draft isolation, preview, save and metadata removal.
25. Test with Apple Intelligence enabled, disabled and unsupported. Try a style, revert, cancel and accept a result, on iOS 26 with internet access off. On iOS 27, verify the notice before the first use, that canceling it sends nothing, and that a style fails without internet access. Verify no external provider is offered and the original remains usable after failure.
26. As a stranger one and two hops away, view a profile, send an emoji and request a connection. Verify messages are rejected until the request is accepted and again after the connection ends. Verify a view-only profile offers no direct save action in either direction, that an accepted save request saves both profiles, that declining saves neither and disappears when unreachable.
27. Block a person and verify nothing from them appears, they receive no signal and other local profiles are unaffected. Delete a contact and a profile and verify nothing remains, including in backups.
28. Verify app lock on launch and return from background, with biometrics unavailable, with no passcode set, and while messages arrive. Repeat the main flows on iPad and Mac.
29. Exchange messages, usernames and bios with accents, symbols, emoji and right-to-left text between iPhone and Android. Verify identical text on both, correct limits and rejection of oversized compressed content.
30. Create public and private groups with and without an image. Verify what a nonmember sees before joining, including the public description, and that a private group with requests disabled exposes nothing. Change the image as an admin and verify members receive it and nonadmins cannot change it.
31. Report someone in each group type with an admin reachable and unreachable, and report an admin. Verify who is notified and that the reported person learns nothing. Ban and unban a profile, and verify its messages, requests and invitations are rejected while banned. Verify that public groups expose no member list.
32. Leave a group as the last admin, with and without other people, and verify that members who were away accept the new admin’s changes.
33. End a connection without removing the contact. Verify the chat is read-only, expires on schedule, can be deleted early and continues after reconnecting.

## Open decisions

- Confirm the protocol values marked † in [PROTOCOL.md](PROTOCOL.md) on physical devices.
