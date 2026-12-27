# Orbit screen and control map

The pencil edits the selected profile, group or saved place. The X cancels or closes a sheet. Keep localized accessibility labels on both icons. Native alerts use the system’s localized Cancel action.

Open [the interactive design](index.html) and select a flow. **Overview** compares three sample states that share the same account. In **Folded**, use the caption below the device to jump to a screen. In **Unfolded**, select a row to work in the adjacent pane. Reload to reset the examples.

Use [the requirements](../REQUIREMENTS.md) for product rules. This map describes the interface and sample data. The flow picker, screen captions, and simulated Settings controls belong to the design viewer.

## Discovery and Connections

**Discovery** follows People → Profile → Conversation for Maya. **Connections** starts with Sofia’s stranger profile alongside Activity and Chats. Saving, reachability and permission to chat are independent.

| Screen and control | What happens |
| --- | --- |
| People → Near Me | Directly reachable shared profiles. The radar and list open the same Profile. Rings do not indicate distance. |
| People → Proximity | Includes Near Me and profiles reached through one relay. **New** means unsaved, including a connected person such as Theo. Both live lists can show strangers. Empty lists refer to nearby shared profiles. |
| People → People Met | Saved profiles only, including offline Kai. Losing a route removes live presence and leaves saved contacts intact. |
| Sofia → Send Emoji → 👋 | Sends one private interaction while reachable. No chat, message or automatic connection. Activity shows an incoming example from Sofia. Tap the row to see her profile. System alerts omit both sender and emoji. |
| Sofia → Connect | Changes to **Request sent**. Activity also shows outgoing status. There is no Message action while approval is pending. |
| Activity → Eli → Accept or Decline | Use the buttons below the request. Accept enables Message and adds Eli to Chats and New conversation. Decline leaves chat unavailable. Neither adds a contact. |
| Sofia → Save | Saves directly to People Met without an alert when both profiles allow saving. The connection state stays unchanged. |
| Maya → Save profiles | The same action appears in her chat below the messages. Sends a mutual save request. This works for connected people even if either is view only. |
| Activity → Theo → Accept or Decline | Accept saves both profiles for this pair. Decline preserves the chat and existing save state. Each person’s meeting permission still applies. While pending, Theo’s profile and chat link to **Review save request**. |
| Saved profile → Last meeting → Edit place | Maya shows a supplied place. Edit and Save, or close to discard. Zoe illustrates **Add place**. With permission denied or unknown, omit time, place and entry controls entirely. |

The sender and recipient examples are separate fixtures. Connect with Sofia to see the sender state and accept Eli to see the recipient state. The browser does not simulate a second device responding.

## Contact and profile management

| Path | Result |
| --- | --- |
| Profile → ⓘ or Contact actions → End connection | Confirm to stop sending. The chat remains readable until its messages expire, even for an unsaved connection. A saved profile remains in People Met. |
| Contact actions → Remove contact | Confirm to erase the saved contact, meeting details, connection and chat on this device. A reachable person can reappear as New. |
| Contact actions → Block | Confirm to end the connection and hide the person and their interactions silently for this local profile. |
| Profile tab → My profiles → Blocked people → Unblock | Removes this profile’s block. Chat requires a new connection. Switch profiles to check isolation. |
| My profiles → Edit profile → Delete my profile | Confirm irreversible deletion of the profile, contacts, chats, groups and keys. No backup recovery. Other people’s copies remain. Cancel preserves the draft. See [last admin](#last-admin) for groups that need a successor. |

## Onboarding and Identity

**Try onboarding** follows Welcome → Permissions → Create your profile → People. Bluetooth and notifications have separate prompts. Continue offline after denial. Sharing starts off. **My profiles → +** and **Edit profile** reuse the profile form. Switching profiles stops sharing and changes the visible contacts, groups, activity and unread counts.

| Control | Behavior |
| --- | --- |
| Choose photo → Photo Library or Take Photo → Review photo | Try Retake, Enhance, Replace background or a supported style. Original resets the sample. Use Photo changes the draft. Save or Finish setup commits it. The same tools appear on group forms. Native tools hide when unavailable. They run on device, except that styles use Apple’s servers from iOS 27, after a notice. |
| Bio → Bold, Italic, Emoji | Format selected text or new typing and check the live public preview. |
| Let others save when and where we met | On for new profiles. Gives recipients permission to retain time and place for future encounters. Existing copies stay unchanged. |
| Allow saving | On by default. Turning it off makes direct saving unavailable in both directions. Connected people can still agree to save each other. |
| Default message type | Private, initially Standard. Choose Ephemeral and save, then open any direct or group conversation. The preview excludes this preference. |

## Messaging

| Path | Behavior |
| --- | --- |
| Chats → compose icon → New conversation | Only approved connections, including unsaved Theo. Tap the conversation header to open the profile. |
| Chats → Theo → header → Contact actions → End connection | After confirmation, return to Chats. The row reads **Connection ended**. Saved Maya follows the same flow. Normal expiry still applies. |
| Ended thread → Connect | The composer and retry controls are gone. Connect requires reachability and shows Request sent. Only renewed approval restores sending, with any remaining history. |
| Ended thread → Delete chat | Confirm to erase this chat on this device. The other person’s copy and any saved contact remain. Cancel keeps the read-only thread. |
| Chats → Theo | The sample failed message shows **Not delivered → Retry → Sending… → Delivered**. Retry is explicit and requires a live route. In the app only a recipient acknowledgment establishes delivery. A group send displays Sent. No offline queue or automatic resend on reconnection. |
| Chats and Activity tabs | Counts identify unread threads. The Activity dot signals new interactions or outstanding requests. Open Theo or City Prints to clear its badge. Pending requests remain actionable even with notifications off. |
| Composer → Standard or Ephemeral | Override the profile default for one send. The next message starts from the default. Ephemeral previews hide the text. |
| My profiles → Message privacy, direct chat → ⓘ, or Group access → Message privacy | Standard history lasts up to 90 days from sending. **Delete unread ephemeral messages 24 hours after the original send time**, even if never opened. First visible read deletes the stored copy earlier. Only the current visit can display it. Each recipient reads independently. Screenshots remain possible. |
| Message → HTTP or HTTPS link | Confirm the destination before opening an external browser. Cancel stays in chat. No remote previews. |

An alert, concealed view or offscreen message never counts as a read. Leaving the conversation, backgrounding, switching profiles or ending the session clears a viewed ephemeral message. Folding during a visit preserves it.

## Groups

**Chats → Groups** keeps Photo Walks and City Prints separate. Create or join another group without replacing either thread.

| Path | Behavior |
| --- | --- |
| Chats → Create group → Public or Private | Choose a name and image. Public groups allow a short description. Private groups offer access requests. Review visibility before creating. |
| Chats → QR icon → Join a group | Review Sunset Club and join, or request Weekend Walks access. Simulate scan illustrates in-person admission. Native QR verifies the invitation and direct Bluetooth completes admission. |
| Group chat → header or ⓘ → Group access | Everyone in the group has Message privacy. Admins also have Edit and Banned people. Photo Walks admins can Invite in person, toggle Allow requests and review applicants here or in Activity. |
| Private group → Group access → Members | Tap a person for actions, or choose Leave group. Compare Photo Walks as admin with Weekend Walks after a simulated scan as a member. |
| Public group → Group access | No member list or count, even for admins. Anyone can see who posts. Leave group is here. Compare Trail Notes as admin with City Prints as a member. |

### Moderation

Open **Moderation** to see the public admin chat, Activity and a revoked-access example. Each group and its reports, bans and roles belong to the active profile. Switch to River to check separation.

| Screen and control | Behavior |
| --- | --- |
| Group chat → incoming author portrait | Anyone can Report and can View profile if reachable or saved. Admins can Make admin or Ban. Private admins can also Remove member. Public groups initiate participant actions only from a post. Private groups offer the same actions through Members. Group access alone never enables direct chat. |
| Report → reason → Send report | Select one of Spam, Harassment, Inappropriate content or Other. No free text or message content. Eligible admins see the reporter, person and reason. The person receives no notice. When reporting an admin, only other admins receive it. |
| City Prints → Theo → Report | Sending → Sent while Maya is reachable. Try reporting Maya, the only admin, to see the failed state and Block. No report is queued. Blocking applies to the local profile across Orbit. |
| Activity → Group report | The Photo Walks example names Theo, the reason and Maya as reporter. Dismiss clears it. Ban requires confirmation before resolution. The bell shows the generic **New group report** alert. Other admins clear resolved reports when reachable. |
| Admin → Remove member or Ban | Removal allows another request. Ban also revokes admin privileges and prevents posting, requests, invitations and rejoining for this profile in this group. A different profile could return. Public messages remain readable. |
| Group access → Banned people → Lift ban | Only admins see this list. Lifting a ban allows a future join without restoring membership or roles. The list shows an empty state after the last ban is lifted. |
| No longer in group | The affected person sees “You no longer have access to this group.” No composer, admin name, report details or reason. |

### Last admin

1. Start with **Leave group** in Photo Walks → Members or Trail Notes → Group access. A member or an admin with another admin present confirms leaving normally.
2. The only admin chooses a successor from private members or reachable public posters. In Trail Notes only Theo has posted. **Waiting for confirmation** keeps access until the selected phone confirms. The prototype simulates the reply for a reachable candidate.
3. With nobody to choose, **Delete group** requires separate irreversible confirmation. Create a new empty group to try this path.
4. **Edit profile → Delete my profile** presents the same succession flow for each group where this profile is the only admin. **Delete anyway** permits profile deletion without waiting for a successor. A completed handoff or confirmed group deletion takes effect immediately.

## Device states

| Viewer flow | Screens and transitions |
| --- | --- |
| App lock | Locked → Unlock. Unlock failed → Try again. Set a passcode → Open Settings → set a device passcode → Locked. Require authentication on launch and return from background. Incoming content stays encrypted and unread. |
| Privacy | App switcher shows an opaque cover. Recording shows Content hidden during recording, sharing or mirroring. Cover every pane and sheet, including QR codes. Reveal only after capture ends and authentication is valid. These previews make no guarantee about still screenshots. |
| Bluetooth | Compare Bluetooth off and Access denied. Open Settings shows the corresponding simulated remedy. Return to People and explicitly enable sharing if hidden. Declining Bluetooth during setup also reaches this recovery path. |
| Identity → My profiles → Bluetooth mesh or Notifications | Check link status and relay explanation, or review generic local alert copy. Activity and unread items remain available independently of alert permission. |

## Prototype limits

The viewer uses local sample data, simulated image effects, device states and delivery receipts. It does not perform authentication, observe capture, use Bluetooth, enforce retention clocks or implement secure deletion. Reports, successor confirmations and revoked access are simulated using separate examples. The covers are dedicated previews. Browser layout switches do not verify physical folds.
