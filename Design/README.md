# Orbit iOS design

Open [index.html](index.html) directly in a browser. All scripts, drawings and sample portraits are local. Reload to reset the session.

## Explore the flows

Use the flow selector at the top left. Each device is interactive. Select the caption beneath a device to jump to another screen. The layout switcher uses the most recently selected device for Folded and Unfolded previews.

| Flow | Try |
| --- | --- |
| Discovery | Compare direct connections with two-hop contacts and saved people. Select an avatar, send an emoji or open a chat. The rings are illustrative and convey no physical distance. |
| Messaging | Change the message lifetime above the composer. Send a message, then leave the chat and return. Check interactions in Activity. |
| Groups | Choose public or private, toggle access requests, review an applicant and inspect the in-person invitation sheet. |
| Identity | Edit a bio, choose a sample portrait, change meeting privacy and switch profiles. Switching stops sharing. |
| Onboarding | Preview the first launch, profile setup and Bluetooth and notification permissions. |

## Native handoff

- **Palette** shows the light and dark values and uses for every semantic color. The source is the colors table in [app.js](app.js). Pair status colors with text. Use system materials for the floating tab bar and navigation controls.
- **SF Symbols** lists searchable system names. Hover over a drawing or inspect its SVG title and data-sf-symbol attribute. The paths in [symbols.js](symbols.js) are original web approximations. Use the corresponding SF Symbol through SwiftUI in the app. Leave the status bar to iOS.
- Use native SwiftUI controls, system fonts, Dynamic Type and adaptive split navigation. Browser frames illustrate compact and expanded layouts. Confirm real fold transitions, accessibility and capture behavior on supported Apple hardware.

## Scope

This is an interactive design study with sample data in memory. It simulates a single active group per profile. QR artwork, Bluetooth, encryption, notifications, time limits and delivery states are illustrative. Standard is preselected to demonstrate the composer. The [product requirements](../REQUIREMENTS.md) track open decisions.

The Orbit mark was rendered from the [Icon Composer document](../Orbit/Orbit.icon). Portraits are Unsplash samples used only for this prototype. Names and conversations are fictional.

- [Portrait 0](https://images.unsplash.com/photo-1531123897727-8f129e1688ce)
- [Portrait 1](https://images.unsplash.com/photo-1500648767791-00dcc994a43e)
- [Portrait 2](https://images.unsplash.com/photo-1534528741775-53994a69daeb)
- [Portrait 3](https://images.unsplash.com/photo-1506794778202-cad84cf45f1d)
- [Portrait 4](https://images.unsplash.com/photo-1524504388940-b1c1722653e1)
- [Portrait 5](https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d)
- [Portrait 6](https://images.unsplash.com/photo-1535713875002-d1d0cf377fde)
- [Portrait 7](https://images.unsplash.com/photo-1526510747491-58f928ec870f)
