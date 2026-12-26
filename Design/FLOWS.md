# Orbit screen and control map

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
| Profile → ⓘ or Contact actions → End connection | Confirm to revoke chat access. A saved profile remains in People Met. |
| Contact actions → Remove contact | Confirm to erase the saved contact, meeting details, connection and chat on this device. A reachable person can reappear as New. |
| Contact actions → Block | Confirm to end the connection and hide the person and their interactions silently for this local profile. |
| Profile tab → My profiles → Blocked people → Unblock | Removes this profile’s block. Chat requires a new connection. Switch profiles to check isolation. |
| My profiles → Edit profile → Delete my profile | Confirm irreversible deletion of the profile, contacts, chats, groups and keys. No backup recovery. Other people’s copies remain. Cancel preserves the draft. |

## Onboarding and Identity

**Try onboarding** follows Welcome → Permissions → Create your profile → People. Bluetooth and notifications have separate prompts. Continue offline after denial. Sharing starts off. **My profiles → +** and **Edit profile** reuse the profile form. Switching profiles stops sharing and changes the visible contacts, groups, activity and unread counts.

| Control | Behavior |
| --- | --- |
| Choose photo → Photo Library or Take Photo → Review photo | Try Retake, Enhance, Replace background or a supported style. Original resets the sample. Use Photo changes the draft. Save or Finish setup commits it. The same tools appear on group forms. Native tools run on device and hide when unavailable. |
| Bio → Bold, Italic, Emoji | Format selected text or new typing and check the live public preview. |
| Let others save when and where we met | On for new profiles. Gives recipients permission to retain time and place for future encounters. Existing copies stay unchanged. |
| Allow saving | On by default. Turning it off makes direct saving unavailable in both directions. Connected people can still agree to save each other. |
| Default message type | Private, initially Standard. Choose Ephemeral and save, then open any direct or group conversation. The preview excludes this preference. |

## Messaging

| Path | Behavior |
| --- | --- |
| Chats → Messages or compose icon → New conversation | Only approved connections, including unsaved Theo. An offline conversation can be read with sending disabled. Tap the conversation header to return to the profile. |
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
| Group chat → header or ⓘ → Group access | Members and admins see Members and Message privacy. In Photo Walks, admins can Edit, Invite in person, toggle Allow requests, and approve or decline applicants here or in Activity. |
| Group access → Members → person | Admins can confirm Make admin or Remove member. Compare City Prints for the ordinary member view. Membership alone grants no direct chat access. |
| Members → Leave group | Confirm to exit this group. Other threads remain. Leaving or removal revokes future access. |

## Device states

| Viewer flow | Screens and transitions |
| --- | --- |
| App lock | Locked → Unlock. Unlock failed → Try again. Set a passcode → Open Settings → set a device passcode → Locked. Require authentication on launch and return from background. Incoming content stays encrypted and unread. |
| Privacy | App switcher shows an opaque cover. Recording shows Content hidden during recording, sharing or mirroring. Cover every pane and sheet, including QR codes. Reveal only after capture ends and authentication is valid. These previews make no guarantee about still screenshots. |
| Bluetooth | Compare Bluetooth off and Access denied. Open Settings shows the corresponding simulated remedy. Return to People and explicitly enable sharing if hidden. Declining Bluetooth during setup also reaches this recovery path. |
| Identity → My profiles → Bluetooth mesh or Notifications | Check link status and relay explanation, or review generic local alert copy. Activity and unread items remain available independently of alert permission. |

## Prototype limits and policy questions

The viewer uses local sample data, simulated image effects, device states and delivery receipts. It does not perform authentication, observe capture, use Bluetooth, enforce retention clocks or implement secure deletion. The covers are dedicated previews. Browser layout switches do not verify physical folds.

The examples do not settle the last-admin succession policy or history retention after ending a connection alone. Keep those implementation decisions separate from the explicit deletion rules for removing a contact.
