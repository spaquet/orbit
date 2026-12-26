# Orbit

Orbit is an iOS app in development for meeting people nearby and chatting without internet access. The design uses Bluetooth Low Energy (BLE) for discovery, profile exchange and messaging. Nearby phones can relay live messages beyond a single Bluetooth connection.

**Current status** — The [interactive prototype](Design/index.html) runs locally with sample data. The native SwiftUI project contains the starter screen and a Liquid Glass app icon. Bluetooth networking, encryption, storage and notifications are still planned.

![Orbit prototype showing nearby people, a profile with Message and Send Emoji actions, and a conversation](Design/assets/discovery.png)

## Try the prototype

Clone the repository and open the prototype in a browser. On macOS, run

```sh
git clone https://github.com/spaquet/orbit.git
cd orbit
open Design/index.html
```

No server or package installation is required. Start in **Discovery**, select a person and try **Send Emoji**. Then open **Message**, change **Standard** to **Ephemeral**, send a message and leave the conversation. Reopen it to see how the history changes.

Use **Folded** and **Unfolded** to explore the iPhone Duo layouts. Switch between light, system and dark appearances. The **Palette** and **SF Symbols** tabs document the colors and native icon names. Reload the page to reset the demo.

## How Orbit is designed to work

| Feature | Intended behavior |
| --- | --- |
| Profiles | Share one profile at a time. Each profile has separate contacts, chats and notifications. |
| People | **Near Me** shows direct connections. **In Proximity** includes saved contacts up to two Bluetooth links away. **People Met** includes saved contacts even when offline. |
| Meeting privacy | The person you meet controls whether you can save when and where you met. |
| Chat | Send text in direct conversations or public and private groups. Private groups require an in-person admin invitation or an approved access request. |
| History | Standard messages stay on participants’ devices for up to 90 days by default. Each recipient can read an ephemeral message during one visit. Screenshots remain possible on iOS. |
| Mesh | Phones automatically relay live traffic over up to seven Bluetooth links. Relays never hold messages for offline delivery. |

## Native development

Open [Orbit.xcodeproj](Orbit.xcodeproj) in Xcode, select the **Orbit** scheme and run it on a compatible iOS simulator. The project currently targets iOS 27.3. The product minimum is iOS 26.0, so the deployment settings still need alignment.

The browser prototype simulates device behavior. Discovery, direct messaging, relaying and energy use will need physical-device testing, including locked and background operation.

## Project guides

- [Product requirements](REQUIREMENTS.md) cover privacy, mesh behavior, acceptance checks and open decisions.
- [Design guide](Design/README.md) describes the five prototype flows, sample assets and SwiftUI handoff.
- [Development guidelines](AGENTS.md) define platform, connectivity and testing constraints.
- [Icon Composer document](Orbit/Orbit.icon) contains the editable app icon.
