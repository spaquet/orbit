# Orbit

Orbit helps people meet nearby and chat over a local peer-to-peer network. Participating devices can relay messages beyond direct Bluetooth range.

Read [the app requirements](REQUIREMENTS.md) before changing user-facing behavior and [the protocol](PROTOCOL.md) before changing networking. Keep open product decisions separate from approved requirements.

## iOS

- Support iOS 26.0 and later. Keep the minimum deployment target at 26.0.
- Support iPhone, iPhone Duo and iPad natively, and Mac where possible.
- Use the latest stable Swift toolchain, the Swift 6 language mode and SwiftUI. Guard newer APIs with availability checks.
- Follow Apple's Human Interface Guidelines and use standard Apple components wherever possible.
- Support iPhone Duo folded and unfolded. Use compact navigation when folded and related panes when unfolded. Keep the iPhone tab bar at the bottom when unfolded. Respect fold regions and preserve navigation, selection, sharing state and drafts across transitions. Test actual fold changes, not just compilation.
- Keep first launch to three screens at most. Explain and request Bluetooth and notification permissions independently during setup. Support denial and preserve progress through posture changes.
- Follow the system appearance and verify both light and dark themes.

## Code documentation

- Update the requirements, protocol, design guide or README in the same commit when a change affects what they describe.
- Document types and functions with Xcode documentation comments (`///`). Start with a one-sentence summary. Add `- Parameters:`, `- Returns:` and `- Throws:` when the signature does not already explain them. Skip methods that only satisfy a system protocol unless they behave unexpectedly.
- Mark every workaround, required ordering and security check that looks removable. Use `// !!!: Workaround.` inside a function, which Xcode lists in the jump bar, or `- Important:` in a documentation comment. State the cause and what breaks without it.
- Never remove or simplify marked code without confirming that its cause is gone. Update or delete the comment together with the code.

## Profiles and privacy

- Include a standardized Bluetooth-optimized photo without metadata, username, independent profile ID, meeting details flag, saving flag and formatted bio with emoji.
- Provide Bold, Italic and Emoji controls in the bio editor with a live preview. Keep Markdown syntax optional.
- Offer Send Emoji on a reachable person’s profile. Deliver one emoji privately as a standalone interaction without creating or opening a chat. Keep the emoji and sender out of system alerts.
- Share at most one profile. Keep contacts, matches, and notifications separate for each local profile.
- Authenticate remote profiles independently. Never correlate profiles using device identifiers, keys, names, photos, or other metadata. Retire old advertisements, connections, and pending events when sharing changes.
- Require a connection approved by both people before any one-to-one message. Strangers can only send an emoji or request a connection.
- Connecting never saves a profile. A view-only profile can neither be saved nor save others unless both people approve a save request.
- Always require device authentication to open the app.
- Keep contacts encrypted on device. Store meeting time and place only when the person met permits it. Do not retain disallowed details in logs or caches.
- Treat a different profile on a familiar device as unknown. Never signal a connection through notifications or UI.
- Support exchange-provided and manually entered places only with permission from the person met.
- Scope Near Me to directly reachable shared profiles, In Proximity to shared profiles within two hops, saved or not, and People Met to saved encounters regardless of reachability.

## Bluetooth mesh and energy use

- Use Bluetooth only for discovery, profile exchange, chat, and message relaying. Do not use Wi-Fi, cellular data, internet services, or transports that can silently switch to another radio. The only feature that may use the internet is an optional photo style, which runs on Apple’s servers from iOS 27 and needs a notice before the first use.
- Use Core Bluetooth on iOS. Keep the Bluetooth Low Energy protocol interoperable with Android.
- Use a decentralized BLE peer-to-peer mesh for discovery, profile exchange and chat. Prefer direct links. Bound relay hops, packet lifetime, retries, queues and duplicate processing. Limit chat to seven Bluetooth links and proximity to two. Reduce broadcast reach in dense meshes.
- Relay automatically while participating. When sharing is off, relay only if no profile identity or presence is exposed. Bluetooth activity may still be detectable.
- Forward live traffic only. Never store messages for offline delivery, even encrypted. Limit in-flight buffering to memory and discard payloads when the live attempt ends.
- Use [Bitchat](https://github.com/permissionlesstech/bitchat) as a mesh design reference. Exclude its internet transports and persistent device identity. Keep profile credentials independent, use temporary routing IDs and isolate private messages from relays.
- Treat radio time, CPU time, wakeups and memory as battery costs. Prefer Core Bluetooth callbacks, adaptive scanning, backoff, bounded work and on-demand transfers. Avoid polling, repeated decoding and unbounded mesh-wide broadcasts.
- Measure idle, discovery, chat and relay energy use on physical devices, including dense networks and Low Power Mode. Record results and regressions against a comparable baseline.
- Verify discovery, direct messaging, and relaying on physical devices. Report any untested behavior, especially when devices are locked or the app is in the background.

## Chat and groups

- Exclude audio from all chat modes, including recordings, attachments, calls and push-to-talk. Do not request microphone access for chat.
- Let senders choose ephemeral or standard per message in direct, public group and private group chats. Start from the profile’s default. Keep local history for at most 90 days and unread ephemeral messages for at most 24 hours. Never use history for offline delivery.
- Consume ephemeral content independently per recipient on first viewing. Delete the stored copy on read, keep only the current on-screen presentation and never restore it on return. Exclude it from previews, quotes, logs, search and backups.
- Protect every screen against capture using supported APIs. Conceal content in app switcher snapshots and during detected recording or mirroring. iOS screenshot callbacks arrive after capture. Never promise screenshot prevention on iOS.
- Show Message privacy to all group members. Explain audience and retention without overriding the sender’s lifetime choice.
- Recognize HTTP and HTTPS links locally in chat. Confirm before opening the external browser. Never fetch remote previews or execute message markup.
- Give every group a name and image, and public groups a short description. Let only admins change them. Show nonmembers a private group’s name and image only while requests are enabled.
- Require an explicit public or private choice when creating a group. Scope membership and administrator privileges to the active profile.
- Admit private members through an in-person admin QR invitation or an admin-approved request when requests are enabled. Use QR only for invitation verification. Complete admission over BLE.
- Show the member list only to private group members. Public groups have none. Let anyone in a group report a participant to its admins, and let only admins ban. Bans cover one profile in one group. Never link a new profile to a banned one.
- Require the last admin to choose a successor before leaving, or delete the group if nobody else is in it.
- Encrypt private group content end to end. Enforce membership and admin authorization at the protocol level. Keep private group keys out of QR codes and away from nonmember relays.

## Notifications

- Use Apple’s UserNotifications framework for local alerts about received messages and interactions directed at the active profile. Keep delivery Bluetooth-only. Do not use remote push, servers or polling.
- Use generic notification text without message content, identities or group details. Never notify for relay traffic or passive discovery. Viewing an alert never consumes an ephemeral message.
- Respect notification permissions and Focus. Keep unread messages and pending interactions visible in the app. Clear stale alerts and badges on profile changes and verify access before opening an alert.
