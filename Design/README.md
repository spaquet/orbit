# Orbit iOS design

Open [index.html](index.html) directly in a browser. All scripts, drawings and sample portraits are local. Reload to reset the session.

See the [screen and control map](FLOWS.md) for sample people, button paths, state transitions and prototype limits.

## Run onboarding

Select **Try onboarding** for one continuous three-step walkthrough. Start at Welcome, review Bluetooth and notifications independently, then create a profile. Try declining Bluetooth and completing setup offline. Go back to change decisions or use **Restart** to repeat the test. Prompts and photo selection are simulated. Selecting another flow restores the sample accounts.

## Profile photo walkthrough

In **Try onboarding** (step 3) or **Identity → Edit profile**, select **Choose photo**. Pick a sample from **Photo Library** or use **Take Photo** and try **Retake**. Review the circular crop, then select **Use Photo** to update the draft. Closing the review discards the candidate. Save or finish setup to commit it.

The demo simulates a supported device. Under **Style with Apple Intelligence**, tap **Animation**, **Illustration** or **Sketch** to update the large preview. A ring marks the selected thumbnail. Tap **Original** to undo the effect. The demo uses local portraits and simulated filters. It never opens a real camera, reads the library or invokes a model.

## Group image and description

In **Groups → New group**, keep the Orbit image or use **Choose photo** to try the same review and styling tools. Select **Public** to add an optional plain text description. The counter measures UTF-8 bytes and stops at 240 without splitting an emoji. Select **Private** to hide the field and review what enabling requests reveals. Create the group, then tap its chat header and choose **Edit** to change the image or name as an admin.

In **Messaging → Chats**, tap the QR button to compare the public and private listings. Join Sunset Club to see the member view, or simulate a scan to review a private invitation. Creating or joining a group adds a separate thread alongside existing groups for that profile.

### Native photo controls

- Follow the [shared image specification](../PROTOCOL.md#profile-and-group-images) for profiles and groups. At save time, render fresh pixels and encode a metadata-free 352 × 352 px baseline JPEG in sRGB with 4:2:0 subsampling. Start at quality 0.8 and reduce it until the file fits 24,576 bytes. Reuse the saved bytes. The browser study uses local sample artwork and simulates photo processing.
- Present a confirmation dialog, [PhotosPicker](https://developer.apple.com/documentation/photosui/photospicker) for one image, or a still camera with a just-in-time permission prompt. If capture fails or is denied, return to the source choices with an explanation. If a library item is unavailable offline, offer another selection. Preserve form edits throughout.
- Check SwiftUI’s `supportsImagePlayground` before offering [Image Playground](https://developer.apple.com/documentation/imageplayground). Pass the selected image to `imagePlaygroundSheet` as `sourceImage`. Use the selected thumbnail as the initial `imagePlaygroundGenerationStyle` and restrict the available choices to Animation, Illustration and Sketch, excluding external providers. From iOS 27, Image Playground runs on Apple’s servers, so show a notice before the first use.
- Let the person suggest a setting such as “a garden at dusk” in the system sheet. Describe the result as a new interpretation. Return to review on completion or cancellation. Keep **Use Photo** available without styling. Apply the same [photo privacy and thumbnail rules](../REQUIREMENTS.md#profile-photos) to both versions.

## Explore the flows

Use the flow selector at the top left. Each device is interactive. Select the caption beneath a device to jump to another screen. The layout switcher uses the most recently selected device for Folded and Unfolded previews.

| Flow | Try |
| --- | --- |
| Discovery | Compare direct connections with two-hop contacts and saved people. Select an avatar, send an emoji or open a chat. The rings are illustrative and convey no physical distance. |
| Connections | Try Connect and Save on Sofia’s profile, then review Eli’s connection request and Theo’s save request in Activity. |
| App lock, Privacy, Bluetooth | Compare lock and recovery states, capture covers and Settings paths. |
| Messaging | Try a web link in a direct or group chat. Confirm the destination to open it in a browser. Change the message lifetime above the composer. Send a message, then leave the chat and return. Check interactions in Activity. |
| Moderation | Tap an author in Trail Notes, review a Photo Walks report in Activity and compare the revoked-access screen. |
| Groups | Choose public or private, toggle access requests, open Message privacy, review an applicant and inspect the in-person invitation sheet. |
| Identity | Try the Bold, Italic and Emoji buttons in a bio, choose a sample portrait, change meeting privacy and switch profiles. Switching stops sharing. |
| Onboarding | Try both permission outcomes and switch layouts while composing your bio. |

## Layout previews

- **Folded** uses a compact navigation stack and bottom tabs. The cover is modeled at 466 × 678 points.
- **Unfolded** uses the inner display in landscape at 951 × 669 points. Choose a person or thread in the list, expand a detail, edit beside a live preview or open group access alongside the conversation.
- **Tabletop** rotates the inner display to 669 × 951 points and simulates a horizontal fold. Open a conversation to read above the fold and compose below it.
- **iPad** models a 1194 × 834 point landscape display with top navigation and related panes.
- **Mac** models a 1280 × 832 point window with sidebar navigation and related panes.
- **Overview** compares three separate phone mockups. It is disabled during the walkthrough to keep setup sequential.

Keep a single floating [iOS tab bar](https://developer.apple.com/design/human-interface-guidelines/tab-bars) at the bottom of the inner display. Reserve space for the bar and home indicator below both panes. Keep the full portrait inside the profile scroll area at its initial position.

The phone proportions come from the installed Xcode Duo simulator profile. The tablet and desktop sizes are illustrative. In SwiftUI, respond to actual available space and system-reserved regions. Use NavigationSplitView for list/detail navigation and consider [ArrangementView](https://developer.apple.com/documentation/swiftui/arrangementview) for posture-dependent layouts on iOS 27.1 and later. Keep the iOS 26 fallback adaptive.

## Native handoff

- **Palette** shows the light and dark values and uses for every semantic color. The source is the colors table in [app.js](app.js). Pair status colors with text. Use system materials for the floating tab bar and navigation controls.
- **SF Symbols** lists searchable system names. Hover over a drawing or inspect its SVG title and data-sf-symbol attribute. The paths in [symbols.js](symbols.js) are original web approximations. Use the corresponding SF Symbol through SwiftUI in the app. Leave the status bar to iOS.
- Use native SwiftUI controls, system fonts, Dynamic Type and adaptive split navigation. Browser frames illustrate compact and expanded layouts. Confirm real fold transitions, accessibility and capture behavior on supported Apple hardware.

## Scope

This is an interactive design study with sample data in memory. QR artwork, Bluetooth, encryption, notifications, time limits and delivery states are illustrative. Each composer starts from the selected profile’s private default, initially Standard. The [product requirements](../REQUIREMENTS.md) track open decisions.

The Orbit mark was rendered from the [Icon Composer document](../Orbit/Orbit.icon). Portraits are Unsplash samples. The app’s Welcome screen also shows portraits 0, 1 and 2. Names and conversations are fictional.

- [Portrait 0](https://images.unsplash.com/photo-1531123897727-8f129e1688ce)
- [Portrait 1](https://images.unsplash.com/photo-1500648767791-00dcc994a43e)
- [Portrait 2](https://images.unsplash.com/photo-1534528741775-53994a69daeb)
- [Portrait 3](https://images.unsplash.com/photo-1506794778202-cad84cf45f1d)
- [Portrait 4](https://images.unsplash.com/photo-1524504388940-b1c1722653e1)
- [Portrait 5](https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d)
- [Portrait 6](https://images.unsplash.com/photo-1535713875002-d1d0cf377fde)
- [Portrait 7](https://images.unsplash.com/photo-1526510747491-58f928ec870f)

## Layout and group checks

With Node and Playwright available, run `node Design/check-layout.cjs` from the repository root. Set `CHROME_CHANNEL=chrome` to use an installed Chrome browser. The check opens the local prototype at 2× resolution in both appearances and verifies the portrait, action bounds, painted Message button edges and bottom tab placement. It also exercises connection and save requests, delivery retry, profile settings, deletion, device states, group photo review, description limits, admin edits, invitations and member access. The moderation checks cover ended chats, reports, bans, access loss and succession in all five individual layouts.
