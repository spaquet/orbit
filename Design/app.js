const $ = (s) => document.querySelector(s),
  $$ = (s) => [...document.querySelectorAll(s)];
const colors = {
  accent: ["Orbit blue", "284DDA", "9CB9FF", "Interactive labels, selected controls and symbols"],
  primary: ["Cobalt", "304FEC", "3454DB", "Filled actions and outgoing bubbles with white text"],
  teal: ["Live teal", "00736B", "64E5D5", "Direct connection text and status symbols"],
  mint: ["Satellite", "00C9B6", "41EBD5", "Decorative live dots paired with a text label"],
  ink: ["Midnight", "14182B", "F2F5FF", "Titles, body copy and navigation"],
  muted: ["Slate", "5E6579", "ACB3C9", "Secondary information, captions and timestamps"],
  bg: ["Mist", "F3F5FB", "101321", "Grouped screen background"],
  surface: ["Cloud", "FFFFFF", "1C2031", "Cards, message canvas and controls"],
  collect: ["Pebble", "E9ECF4", "30364B", "Incoming messages and segmented controls"],
  line: ["Separator", "DEE2EF", "33394D", "Dividers and subtle outlines"],
  alert: ["Signal", "D72A4D", "FF7189", "Unread activity and destructive actions"],
};
const media = matchMedia("(prefers-color-scheme:dark)");
let theme = "System",
  page = "Screens",
  layout = innerWidth < 760 ? "Folded" : "Overview",
  focus = 0,
  flow = "Discovery";
const steps = ["Welcome", "Permissions", "Create profile"];
const flows = {
  Discovery: ["People", "Profile", "Conversation"],
  Messaging: ["Chats", "Conversation", "Activity"],
  Groups: ["New group", "Group chat", "Group access"],
  Identity: ["My profiles", "Edit profile", "Activity"],
  Onboarding: steps,
};
const screens = [...new Set(Object.values(flows).flat())];
const portraits = [
  "Maya Ellis",
  "Theo Bennett",
  "Sofia Park",
  "Eli Ward",
  "Zoe Cole",
  "Kai Lee",
  "Alex Morgan",
  "River",
];
const bios = [
  "Collecting film cameras, finding good coffee and getting lost in new cities. ☕️",
  "Sunday cyclist. Always up for a ride. 🚲",
  "Street photography and design.",
  "Making music and exploring trails.",
  "Weekend baker and avid reader.",
  "Ask me about climbing.",
  "Designer, photographer, curious human. 🌊",
  "Here for the city walks.",
];
const places = ["Mission Dolores Park", null, "Ferry Building", null, "Golden Gate Park", null];
const esc = (s) =>
  String(s)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
const profiles = portraits
  .slice(6)
  .map((name, i) => ({ name, bio: esc(bios[i + 6]), photo: i + 6, permission: !i }));
const ids = [
  "0C93-F72B",
  "6B43-13FA",
  "2FD4-9382",
  "53B7-266E",
  "CBD0-127D",
  "DA71-031B",
  "9A81-A37C",
  "2DB5-6181",
];
const initial = [
  [false, "Hey! Are you still at the park?"],
  [true, "Yes! Just found a spot by the palm trees 🌴"],
  [false, "Perfect. I just got here."],
  [false, "Did you bring your camera?"],
  [true, "Of course! 📷\nThe light is so good right now."],
  [false, "I’ll meet you by the steps in five minutes.", true],
];
let current = 0,
  sharing = true,
  devices = [],
  notices = true,
  resolved = "",
  seen = false;
const accounts = [
  {
    peers: [0, 1, 2, 3, 4, 5],
    messages: {
      0: initial,
      1: [[false, "See you on Sunday!"]],
      2: [[false, "The prints are here ✨ https://example.com/photos"]],
      group: [
        [false, "Golden hour walk this evening?"],
        [true, "Count me in!"],
        [false, "Meet at the park at 6. 🌅\nhttps://sfrecpark.org/"],
      ],
    },
    group: { name: "Photo Walks", access: "Private", requests: true },
    activity: true,
  },
];
function account() {
  return (accounts[current] ??= { peers: [], messages: {}, activity: false });
}
const user = () => profiles[current];
// Keep only escaped text, line breaks and the two supported styles.
function bioMarkup(root) {
  return [...root.childNodes]
    .map((node) => {
      if (node.nodeType === Node.TEXT_NODE) return esc(node.data);
      if (node.nodeName === "BR") return "<br>";
      const content = bioMarkup(node);
      if (["B", "STRONG"].includes(node.nodeName)) return `<b>${content}</b>`;
      if (["I", "EM"].includes(node.nodeName)) return `<i>${content}</i>`;
      return (node.nodeName === "DIV" && node.previousSibling ? "<br>" : "") + content;
    })
    .join("");
}

function messageText(text) {
  const urls = /\bhttps?:\/\/[^\s<>"`]+/gi;
  let result = "",
    offset = 0;
  for (const match of text.matchAll(urls)) {
    const candidate = match[0]
      .replace(/[.!?,;:'’”]+$/u, "")
      .replace(/\)$/, (end) => (match[0].includes("(") ? end : ""));
    let url;
    try {
      url = new URL(candidate);
    } catch {
      continue;
    }
    if (url.username || url.password || /[\\\u202a-\u202e\u2066-\u2069]/u.test(candidate)) continue;
    result += esc(text.slice(offset, match.index));
    result += `<button class="webLink" role="link" data-url="${esc(url.href)}">${esc(candidate)}</button>`;
    offset = match.index + candidate.length;
  }
  return result + esc(text.slice(offset));
}

function state(screen) {
  return {
    screen,
    id: 0,
    tab: 0,
    stack: [],
    positions: new Map(),
    drafts: {},
    edit: null,
    modal: "",
    query: "",
    selected: "",
    name: "",
    read: new Set(),
  };
}
const chevron = () => icon("chevron.right", 15);
const btn = (a, label, cls = "", title = "") =>
  `<button class="${cls}" data-act="${a}" ${title ? `aria-label="${title}" title="${title}"` : ""}>${label}</button>`;
const round = (a, s, t) => btn(a, icon(s), "round", t);
const link = (s, t) => btn("go:" + s, t, "text");
const card = (content) => `<div class="card">${content}</div>`;
const hint = (t) => `<p class="hint">${t}</p>`;
const sub = (t, v = "") => `<div class="sub"><h2>${t}</h2><small>${v}</small></div>`;
const scroll = (body) => `<div class="scroll">${body}</div>`;
const title = (t, right = "") => `<div class="title"><h1>${t}</h1><div class="actions">${right}</div></div>`;
const bar = (t = "", r = '<span class="gap"></span>') =>
  `<div class="bar">${round("back", "chevron.left", "Back")}<strong>${t}</strong>${r}</div>`;
const ava = (i, size = 48, live = false, photoStyle = "Original") =>
  `<span class="avatar style${photoStyle} ${live ? "live" : ""} ${i === "group" ? "group" : ""}" style="--sz:${size}px">${i === "group" ? icon("person.2", size * 0.55) : `<img src="${typeof i === "number" ? "assets/" + i + ".jpg" : i}" alt="">`}</span>`;
const portrait = (p, size) => ava(p.photo, size, false, p.photoStyle);
const row = (symbol, text, value = "") =>
  `<div class="row">${icon(symbol)}<span class="grow">${text}</span><small>${value}</small></div>`;
const empty = (sym, t, p) => `<div class="empty">${icon(sym, 40)}<h2>${t}</h2><p>${p}</p></div>`;
const toggle = (label, key, checked) =>
  `<label class="row"><span class="grow">${label}</span><input type="checkbox" class="toggle" data-key="${key}" ${checked ? "checked" : ""}></label>`;
const alias = ["People", "Chats", "Activity", "My profiles"];
const navSymbols = ["person.2", "bubble.left.and.bubble.right", "bell", "person.crop.circle"];
const parent = {
  Profile: "People",
  Conversation: "Chats",
  "New group": "Chats",
  "Group chat": "Chats",
  "Group access": "Chats",
  "Edit profile": "My profiles",
  "Create profile": "My profiles",
};
function dock(screen) {
  return (
    '<div class="dock">' +
    alias
      .map((s, i) =>
        btn(
          "tab:" + s,
          icon(navSymbols[i], 24) +
            (i === 2 && account().activity && !seen ? '<i class="dot"></i>' : "") +
            (i === 3 ? "Profile" : s),
          screen === s ? "on" : "",
        ),
      )
      .join("") +
    "</div>"
  );
}
function person(i, chat = false) {
  const list = account().messages[i] || [],
    msg = list.at(-1),
    live = sharing && i < 3;
  const label = chat
    ? msg?.[2]
      ? "Ephemeral message"
      : esc(msg?.[1] || "Start a conversation")
    : !sharing
      ? "Sharing off"
      : live
        ? "Direct connection"
        : i < 5
          ? "Via 1 relay"
          : "Offline";
  return btn(
    (chat ? "chat:" : "person:") + i,
    ava(i, 47, live) +
      `<span class="grow"><b>${portraits[i]}</b><small>${label}</small></span>` +
      (chat ? "<time>9:" + (41 - i) + " AM</time>" : chevron()),
    "row",
  );
}
function people(d) {
  const opts = ["Near Me", "Proximity", "People Met"];
  const list = account().peers.filter(
    (i) =>
      (d.tab === 2 || (sharing && i < (d.tab ? 5 : 3))) &&
      portraits[i].toLowerCase().includes(d.query.toLowerCase()),
  );
  const coords = [
    [73, 22, 61],
    [15, 52, 50],
    [59, 87, 44],
    [86, 68, 41],
    [37, 12, 39],
  ];
  let radar = `<div class="radar"><div class="ring"></div><div class="ring inner"></div><div class="ring core"></div><i class="pin" style="top:16%;left:43%"></i><i class="pin" style="top:73%;left:79%"></i>${btn("network", icon("antenna.radiowaves.left.and.right", 32), "me", "Bluetooth status")}${list.map((i) => `<button class="sat" aria-label="${portraits[i]}" data-act="person:${i}" style="--x:${coords[i][0]}%;--y:${coords[i][1]}%">${ava(i, coords[i][2])}</button>`).join("")}</div>`;
  return (
    title(
      "People",
      round("search", "magnifyingglass", "Find people") +
        btn("tab:My profiles", portrait(user(), 37), "round", "My profiles"),
    ) +
    `<div class="filter">${opts.map((l, i) => btn("filter:" + i, l, d.tab === i ? "on" : "")).join("")}</div>` +
    scroll(
      (d.search
        ? `<input class="field" placeholder="Find a person" aria-label="Find a person" data-key="query" value="${esc(d.query)}">`
        : "") +
        (!sharing && d.tab !== 2
          ? empty("eye.slash", "Sharing is off", "Turn on sharing to see nearby contacts.") +
            btn("sharing", "Turn on sharing", "cta full")
          : list.length
            ? (d.tab !== 2 && !d.search ? radar : "") +
              sub(["Direct connections", "Within two hops", "People met"][d.tab], list.length + " people") +
              card(list.map((i) => person(i)).join("")) +
              (d.tab === 1 ? hint("Direct connections and contacts reachable through one relay.") : "")
            : empty(
                "person.2",
                "No contacts found",
                d.query ? "Try another name." : "Saved profiles will appear here.",
              )),
    )
  );
}
function detail(d) {
  if (!account().peers.includes(d.id))
    return (
      bar("Profile") + empty("person.2", "No saved profile", "Select a saved person to see their profile.")
    );
  const i = d.id,
    live = sharing && i < 5;
  return (
    '<div class="aura"></div>' +
    scroll(
      `<div class="profileHead">${bar("", round("about", "info.circle", "Profile details"))}
      <div class="hero">${ava(i, 117)}<h1>${portraits[i]}</h1><span class="success">${icon("dot.radiowaves.left.and.right", 17)}${live ? (i < 3 ? "Direct connection" : "Via 1 relay") : "Offline"}</span></div></div>
 <div class="heroBtns">${btn("chat:" + i, icon("bubble.left") + "Message", "cta")}${btn("emoji", icon("face.smiling") + "Send Emoji", "secondary")}</div>` +
        card(`<div class="bio"><h3>About</h3>${bios[i]}</div>`) +
        (places[i]
          ? sub("Last meeting") +
            card(row("calendar", "April 18, 2026") + row("mappin.and.ellipse", places[i]))
          : hint("Meeting details are private.")) +
        card(row("number", "Profile ID", ids[i])),
    )
  );
}
function chats(d) {
  const a = account(),
    g = a.group;
  return (
    title(
      "Chats",
      round("join", "qrcode", "Join a group") + round("new", "square.and.pencil", "New conversation"),
    ) +
    scroll(
      (g
        ? sub("Groups") +
          card(
            btn(
              "go:Group chat",
              ava("group") +
                `<span class="grow"><b>${esc(g.name)}</b><small>${g.access} group</small></span>` +
                chevron(),
              "row",
            ),
          )
        : "") +
        sub("Messages") +
        card(
          a.peers
            .filter((i) => a.messages[i])
            .map((i) => person(i, true))
            .join(""),
        ) +
        (!a.peers.length
          ? empty("bubble.left", "No chats yet", "Meet people nearby or create a group.")
          : "") +
        btn("go:New group", icon("plus", 18) + "Create group", "secondary full"),
    )
  );
}
function conversation(d, group) {
  const i = group ? "group" : d.id,
    a = account(),
    g = a.group;
  if (group && !g) return bar("Group chat") + btn("go:New group", "Create a group", "secondary");
  if (!group && !a.peers.includes(i))
    return bar("Messages") + empty("bubble.left", "No conversation", "Select someone from People.");
  const messages = a.messages[i] || [];
  const live = sharing && (group || i < 5);
  const label = group ? esc(g.name) : portraits[i],
    target = group ? "go:Group access" : "person:" + i;
  const pad = layout === "Tabletop" && ["Conversation", "Group chat"].includes(d.screen);
  const feed = messages
    .map((m, j) => {
      if (m[2]) d.read.add(m);
      return `<div class="bubbleline ${m[0] ? "out" : ""} ${m[2] ? "temp" : ""}">${m[0] ? "" : ava(group ? j % 3 : i, 28)}<div class="bubble">${m[2] ? icon("timer", 16) + " " : ""}${messageText(m[1])}</div></div>`;
    })
    .join("");
  return `<div class="bar">${round("back", "chevron.left", "Back")}${btn(target, ava(i, 39, !group && live) + `<span><b>${label}</b><small class="success">${live ? (group ? g.access + " group" : i < 3 ? "Direct connection" : "Via 1 relay") : "Offline"}</small></span>`, "contact")}${round(group ? target : "privacy", "info.circle", "Conversation info")}</div>
 <div class="scroll feed"><div class="meta">${icon(group && g.access === "Public" ? "lock.open" : "lock", 14)}${group && g.access === "Public" ? "Public group" : "End-to-end encrypted"}</div>
 <div class="meta">Today, 9:32 AM</div>${feed}
 ${messages.at(-1)?.[0] ? '<div class="receipt">Delivered</div>' : ""}
 ${messages.some((m) => m[2]) ? '<div class="meta">' + icon("timer", 15) + "Ephemeral messages disappear when you leave.</div>" : ""}</div>
 <div class="composeArea">${btn("mode", icon(d.temp ? "timer" : "calendar", 16) + (d.temp ? "Ephemeral" : "Standard") + icon("chevron.down", 12), "mode " + (d.temp ? "on" : ""))}
 <div class="composer"><div class="entry">${pad ? `<textarea aria-label="Message" data-key="draft" placeholder="${live ? "Message" : "Unavailable offline"}" ${live ? "" : "disabled"}>${esc(d.drafts[i] || "")}</textarea>` : `<input aria-label="Message" data-key="draft" value="${esc(d.drafts[i] || "")}" placeholder="${live ? "Message" : "Unavailable offline"}" ${live ? "" : "disabled"}>`}<button data-act="send" aria-label="Send message" class="cta" ${live ? "" : "disabled"}>${icon("arrow.up", 20)}</button></div></div></div>`;
}
function activity() {
  const a = account();
  return (
    title("Activity", round("notifications", "bell", "Notification settings")) +
    scroll(
      !a.activity
        ? empty("bell", "All caught up", "New interactions will appear here.")
        : sub("Today") +
            card(
              btn(
                "person:0",
                ava(0) +
                  '<span class="grow"><b>Maya sent you 👋</b><small>Profile interaction · 9:25 AM</small></span>' +
                  chevron(),
                "row",
              ),
            ) +
            (a.group?.requests ? sub("Group requests") + requestCard() : "") +
            hint("Alerts on your lock screen hide names, emoji and message content."),
    )
  );
}
function requestCard() {
  return card(
    '<div class="row">' +
      ava(2) +
      '<span class="grow"><b>Sofia Park</b><small>' +
      esc(account().group.name) +
      " · " +
      (resolved || "Wants to join") +
      "</small></span></div>" +
      (resolved
        ? ""
        : '<div class="heroBtns" style="margin:0 14px 14px">' +
          btn("resolve:Declined", "Decline", "secondary") +
          btn("resolve:Approved", "Approve", "cta") +
          "</div>"),
  );
}
function myProfiles() {
  return (
    title("My profiles", round("go:Create profile", "plus", "Add profile")) +
    scroll(
      card(
        profiles
          .map((p, j) =>
            btn(
              "switch:" + j,
              portrait(p) +
                `<span class="grow"><b>${esc(p.name)}</b><small>${current === j ? (sharing ? "Sharing now" : "Selected · Hidden") : "Inactive"}</small></span>` +
                (current === j ? icon("checkmark") : " "),
              "row",
            ),
          )
          .join(""),
      ) +
        card(
          toggle("Share this profile", "sharing", sharing) +
            btn("go:Edit profile", icon("square.and.pencil") + "Edit profile", "row"),
        ) +
        hint("Switching profiles stops sharing. Contacts, chats and interactions stay separate.") +
        sub("Preferences") +
        card(
          btn("notifications", icon("bell") + "Notifications", "row") +
            btn("privacy", icon("lock") + "Message privacy", "row") +
            btn("network", icon("antenna.radiowaves.left.and.right") + "Bluetooth mesh", "row"),
        ),
    )
  );
}
function editor(d, create) {
  const p = (d.edit ??= create ? { name: "", photo: 4, bio: "", permission: false } : { ...user() });
  return (
    bar(create ? "Create profile" : "Edit profile", btn("save", "Save", "text")) +
    scroll(
      profileFields(p) +
        (expanded()
          ? ""
          : sub("Public preview") +
            card(`<div class="bio" data-preview><h3>${esc(p.name)}</h3>${p.bio}</div>`)),
    )
  );
}
function profileFields(p) {
  return (
    `<div class="hero">${portrait(p, 92)}<div>${btn("photos", icon("photo", 17) + "Choose photo", "text full")}</div></div>
 <label class="form">Username<input class="field" data-key="username" maxlength="40" value="${esc(p.name)}" placeholder="Your display name"></label>
 <div class="form">Bio</div>
 <div class="bioBox">
 <div class="bioTools" role="group" aria-label="Bio formatting">
 ${btn("style:bold", icon("bold", 19), "", "Bold")}
 ${btn("style:italic", icon("italic", 19), "", "Italic")}
 ${btn("style:emoji", icon("face.smiling"), "", "Insert emoji")}
 </div>
 <div class="bioEmoji" hidden>${["👋", "😊", "❤️", "✨", "☕️", "📷", "🌊", "🌻", "🎨", "🔥", "🚲", "🌍"].map((e) => btn("insert:" + e, e)).join("")}</div>
 <div class="bioInput" contenteditable="true" role="textbox" aria-label="Bio" aria-multiline="true" data-key="bio">${p.bio}</div></div>` +
    card(toggle("Allow meeting details", "permission", p.permission)) +
    hint("Allow others to save when and where they met you.")
  );
}
function newGroup(d) {
  return (
    bar("New group") +
    scroll(
      `<label class="form">Group name<input class="field" maxlength="48" data-key="name" placeholder="Name your group" value="${esc(d.name)}"></label>` +
        sub("Who can join?") +
        card(
          ["Public", "Private"]
            .map((v) =>
              btn(
                "select:" + v,
                icon(v === "Public" ? "lock.open" : "lock") +
                  `<span class="grow"><b>${v}</b><small>${v === "Public" ? "Anyone on the mesh" : "Admin approval or QR invitation"}</small></span>` +
                  (v === d.selected ? icon("checkmark") : ""),
                "row",
              ),
            )
            .join(""),
        ) +
        (d.selected === "Private" ? card(toggle("Allow access requests", "requests", d.requests)) : "") +
        btn("create", "Create group", "cta full"),
    )
  );
}
function access(d) {
  const g = account().group;
  if (!g) return bar("Group access") + btn("go:New group", "Create a group", "secondary");
  const privacy = card(btn("groupPrivacy", icon("lock") + "Message privacy" + chevron(), "row"));
  if (g.member) return bar("Group access") + card(row("lock", esc(g.name), "Member")) + privacy;
  return (
    bar("Group access") +
    scroll(
      '<div class="hero">' +
        ava("group", 78) +
        "<h2>" +
        esc(g.name) +
        '</h2><p class="hint">' +
        g.access +
        " group · You’re an admin</p></div>" +
        privacy +
        (g.access === "Public"
          ? hint("Anyone on the mesh can join and read messages.")
          : card(
              btn("invite", icon("qrcode") + "Invite in person", "row") +
                toggle("Allow requests", "allow", g.requests),
            ) +
            hint(
              "Scan an invitation together over a direct Bluetooth connection. Only admins can grant access.",
            ) +
            (g.requests && account().activity ? sub("Requests") + requestCard() : "")) +
        btn("go:Group chat", "Open group chat", "cta full"),
    )
  );
}
const expanded = () => layout === "Unfolded" || layout === "Tabletop";
let demoSession;
function walkthrough() {
  demoSession ??= {
    current,
    sharing,
    bluetooth,
    notices,
    seen,
    resolved,
    layout,
    profileCount: profiles.length,
  };
  profiles.length = demoSession.profileCount;
  accounts.splice(demoSession.profileCount);
  flow = $("#flow").value = "Onboarding";
  if (layout === "Overview") layout = "Folded";
  devices = [{ ...state("Welcome"), onboarding: true, permissions: {}, share: false }];
  focus = 0;
  setup();
  render();
}

function accessChoice(d, key, name, symbol, reason) {
  const choice = d.permissions[key];
  return btn(
    "prompt:" + key,
    icon(symbol, 26) +
      `<span class="grow"><b>${name}</b><span>${reason}</span></span>
    <strong class="${choice ? "success" : "text"}">${choice === undefined ? "Review" : choice ? "Allowed" : "Off"}</strong>` +
      chevron(),
    "row permission",
  );
}
function introduction(d) {
  const step = steps.indexOf(d.screen);
  const permissions = d.permissions;
  let visual = "",
    body = "",
    action = "",
    label = "";
  if (step === 0) {
    visual = `<div class="orbitArt"><i></i><i></i><img src="assets/orbit.png" alt="">${ava(0, 56)}${ava(1, 50)}${ava(2, 46)}</div>`;
    body = `<h1>Welcome to Orbit</h1><p>Meet people nearby and chat over Bluetooth, even without internet.</p>
      <div class="introFeature">${icon("dot.radiowaves.left.and.right", 26)}<div><b>Reach beyond one connection</b><p>Nearby phones automatically pass along live messages.</p></div></div>
      <div class="introFeature">${icon("eye.slash", 26)}<div><b>Choose when to be seen</b><p>Keep your profile hidden until you’re ready to share it.</p></div></div>`;
    label = "Get started";
    action = "next";
  } else if (step === 1) {
    visual = `<div class="permissionArt">${icon("antenna.radiowaves.left.and.right", 64)}</div>`;
    body =
      `<h1>Stay connected</h1><p>Review each permission. You can change your mind later in Settings.</p>` +
      card(
        accessChoice(
          d,
          "bluetooth",
          "Bluetooth",
          "antenna.radiowaves.left.and.right",
          "Required to find people and send messages.",
        ) +
          accessChoice(
            d,
            "notices",
            "Notifications",
            "bell",
            "Optional alerts without names or message previews.",
          ),
      ) +
      hint(
        permissions.bluetooth === false
          ? "Bluetooth is off. You can finish setup, but discovery and chat will be unavailable."
          : "These prompts simulate iOS permissions in the prototype.",
      );
    label =
      permissions.bluetooth === undefined
        ? "Review Bluetooth"
        : permissions.notices === undefined
          ? "Review notifications"
          : permissions.bluetooth
            ? "Continue"
            : "Continue offline";
    action =
      permissions.bluetooth === undefined
        ? "prompt:bluetooth"
        : permissions.notices === undefined
          ? "prompt:notices"
          : "next";
  } else {
    const p = (d.edit ??= { name: "", photo: 4, bio: "", permission: false });
    visual = preview(p);
    body =
      "<h1>Create your profile</h1>" +
      profileFields(p) +
      (permissions.bluetooth
        ? card(toggle("Share this profile now", "share", d.share))
        : hint("Sharing is off until you enable Bluetooth."));
    action = "finish";
    label = "Finish setup";
  }
  const progress = steps.map((s, i) => `<span class="${i <= step ? "filled" : ""}"></span>`).join("");
  return `<div class="intro step${step}"><div class="walkVisual">${visual}</div>
    <div class="walkBody"><div class="walkHeader">${step ? round("previous", "chevron.left", "Previous step") : ""}
      <div class="progress">${progress}</div><small>${step + 1} of 3</small></div>
      ${scroll(body)}<div class="walkAction">${btn(action, label + icon("arrow.right", 18), "cta full")}</div>
    </div></div>`;
}
function promptSheet(d) {
  const bt = d.modal === "bluetooth",
    name = bt ? "Bluetooth" : "Notifications";
  const title = bt ? "Allow Orbit to use Bluetooth?" : "Allow Orbit to send notifications?";
  const why = bt
    ? "Orbit uses Bluetooth to discover people, exchange profiles and relay live messages."
    : "Receive private alerts about messages, emoji and group requests.";
  return `<div class="sheetBg permissionPrompt"><section class="sheet" role="dialog" aria-label="${name} permission">
  <small>Simulated iOS request</small><h2>${title}</h2><p>${why}</p>
  <div>${btn("decide:no", "Don’t Allow", "text")}${btn("decide:yes", "Allow", "text")}</div></section></div>`;
}
let bluetooth = true;
function photoStylePicker(candidate) {
  const styles = ["Original", "Animation", "Illustration", "Sketch"];
  return `<div class="photoStyles" role="group" aria-label="Style with Apple Intelligence">
    ${styles.map((style) => `<button data-act="stylePhoto:${style}" aria-pressed="${style === candidate.photoStyle}">
      ${ava(candidate.photo, 48, false, style)}${style}</button>`).join("")}
  </div>`;
}
function sheet(d) {
  const a = d.modal;
  if (!a) return "";
  if (d.onboarding && ["bluetooth", "notices"].includes(a)) return promptSheet(d);
  let t = "",
    body = "";
  switch (a) {
    case "emoji":
      t = "Send Emoji";
      body =
        hint("Only " + portraits[d.id] + " will see this interaction.") +
        '<div class="emoji">' +
        ["👋", "😊", "❤️", "🙌", "✨", "🔥", "👏", "☕️", "🤝", "🌻", "😎", "👋🏽"]
          .map((e) => btn("react:" + e, e))
          .join("") +
        "</div>";
      break;
    case "mode":
      t = "Message lifetime";
      body =
        card(
          btn("lifetime:0", icon("calendar") + "Standard · Up to 90 days", "row") +
            btn("lifetime:1", icon("timer") + "Ephemeral · View once", "row"),
        ) + hint("An ephemeral message disappears when the reader leaves. Screenshots are still possible.");
      break;
    case "network":
      t = "Bluetooth mesh";
      body =
        card(
          toggle("Bluetooth", "bluetooth", bluetooth) +
            row(
              "dot.radiowaves.left.and.right",
              "Direct links",
              sharing ? account().peers.filter((i) => i < 3).length : "Hidden",
            ) +
            row("arrow.triangle.2.circlepath", "Live relay", bluetooth ? "Automatic" : "Off"),
        ) +
        hint(
          "Rings show connections, not physical distance. Relays never save undelivered messages. Bluetooth activity can be detected.",
        );
      break;
    case "notifications":
      t = "Notifications";
      body =
        card(toggle("Local alerts", "notices", notices)) +
        hint("Generic alerts keep names and messages private. Unread items stay in Orbit.") +
        card(row("bell", "Orbit", "New interaction"));
      break;
    case "groupPrivacy":
    case "privacy":
      t = "Message privacy";
      body =
        (a === "groupPrivacy"
          ? hint(
              account().group.access === "Public"
                ? "Anyone on the mesh can join this public group and read messages."
                : "Only members of this private group can read its end-to-end encrypted messages.",
            )
          : "") +
        card(row("calendar", "Standard", "Up to 90 days") + row("timer", "Ephemeral", "First viewing")) +
        hint(
          "The sender chooses for each message. Ephemeral messages disappear when you leave after reading. Each group member reads independently. Orbit cannot prevent screenshots.",
        );
      break;
    case "new":
      t = "New conversation";
      body =
        card(
          account()
            .peers.slice(0, 5)
            .map((i) => person(i))
            .join(""),
        ) + btn("go:New group", "Create group", "cta full");
      break;
    case "photos":
      t = "Choose photo";
      body =
        btn("library", "Photo Library", "text full") +
        btn("camera", "Take Photo", "text full");
      break;
    case "camera":
      t = "Take Photo";
      body = ava(3, 168) + hint("Simulated camera") + btn("photo:camera", "Take Photo", "cta full");
      break;
    case "reviewPhoto":
      t = "Review photo";
      body =
        portrait(d.candidate, layout === "Tabletop" ? 82 : 120) +
        '<h3 class="styleTitle">Style with Apple Intelligence</h3>' +
        photoStylePicker(d.candidate) +
        hint("Simulated previews") +
        '<div class="heroBtns">' +
        (d.candidate.camera ? btn("camera", "Retake", "secondary") : "") +
        btn("usePhoto", "Use Photo", "cta") +
        "</div>";
      break;
    case "library":
      t = "Photo Library";
      body =
        '<div class="emoji">' +
        portraits.map((p, i) => btn("photo:" + i, ava(i, 50), "", p)).join("") +
        "</div>";
      break;
    case "about":
      t = "Profile details";
      body =
        card(
          row("number", "Profile ID", ids[d.id]) +
            row("lock", "Meeting details", places[d.id] ? "Allowed" : "Private"),
        ) + hint("This profile is saved only for " + esc(user().name) + ".");
      break;
    case "join":
    case "invite":
      t = a === "join" ? "Join a group" : "Invite in person";
      body =
        '<div class="hero">' +
        icon("qrcode", 116) +
        "</div>" +
        hint("Demo invitation · A single-use code requires both devices to be together over Bluetooth.") +
        (a === "join"
          ? btn("scan", "Simulate scan", "cta full") +
            (account().group?.requests ? btn("ask", "Request access", "secondary full") : "")
          : btn("close", "Done", "cta full"));
      break;
    case "confirm":
      t = "Confirm invitation";
      body =
        hint("Join Photo Walks as " + esc(user().name) + "?") +
        btn("accept", "Join private group", "cta full");
      break;
  }
  return `<div class="sheetBg"><section role="dialog" aria-label="${t}" class="sheet"><div class="bar"><span class="gap"></span><h2>${t}</h2>${round("close", "xmark", "Close")}</div>${body}</section></div>`;
}
function content(s, d) {
  switch (s) {
    case "People":
      return people(d);
    case "Profile":
      return detail(d);
    case "Chats":
      return chats(d);
    case "Conversation":
      return conversation(d, false);
    case "Group chat":
      return conversation(d, true);
    case "Activity":
      return activity();
    case "My profiles":
      return myProfiles();
    case "Create profile":
    case "Edit profile":
      return editor(d, s === "Create profile");
    case "New group":
      return newGroup(d);
    case "Group access":
      return access(d);
    default:
      return introduction(d);
  }
}
function pane(s, d, extra = "") {
  const root = alias.includes(s) && !expanded();
  return `<div data-screen="${s}" class="pane ${extra} ${root ? "withDock" : ""} ${["Conversation", "Group chat"].includes(s) ? "chat" : ""}">${content(s, d)}${root ? dock(s) : ""}</div>`;
}
function preview(p) {
  return `<div class="preview"><div class="aura"></div><div class="hero">${portrait(p, 112)}
  <div data-preview><h2>${esc(p.name) || "Your name"}</h2><p>${p.bio}</p></div>
  <small>Public preview</small></div></div>`;
}
function wide(d) {
  const s = d.screen;
  const section = s === "Profile" && d.stack.at(-1)?.[0] === "Activity" ? "Activity" : parent[s] || s;
  const edit = ["Edit profile", "Create profile"].includes(s);
  const group = s === "Group access";
  let detail = s;
  if (s === "People" || s === "Activity")
    detail = account().peers.length && (s === "Activity" || sharing || d.tab === 2) ? "Profile" : "";
  if (s === "Chats") detail = account().peers.length ? "Conversation" : account().group ? "Group chat" : "";
  if (s === "My profiles") detail = "My preview";
  const focusMode = d.expanded && layout === "Unfolded" && !alias.includes(s) && !edit;
  const composing = layout === "Tabletop" && ["Conversation", "Group chat"].includes(s);
  const primary =
    focusMode || composing ? "" : edit ? pane(s, d) : group ? pane("Group chat", d) : pane(section, d);
  const secondary = edit
    ? preview(d.edit)
    : detail === "My preview"
      ? preview(user())
      : detail
        ? pane(detail, d, "detail")
        : `<div class="pane">${empty("person.2", "No selection", "Saved contacts and conversations will appear here.")}</div>`;
  const expandButton =
    layout === "Unfolded" && !edit && !alias.includes(s)
      ? round(
          "expand",
          focusMode ? "rectangle.split.2x1" : "arrow.up.left.and.arrow.down.right",
          focusMode ? "Show both panes" : "Focus on detail",
        )
      : "";
  return `<div class="workspace">
    <div class="split ${composing ? "composing" : ""} ${edit ? "editing" : ""} ${group ? "groupInfo" : ""} ${focusMode ? "focused" : ""}">${primary}${secondary}</div>
    <div class="wideBar">${dock(section)}${expandButton}</div></div>`;
}
function device(d, j) {
  const s = d.screen;
  const body = d.onboarding ? introduction(d) : expanded() ? wide(d) : pane(s, d);
  const caption = d.onboarding
    ? ""
    : `<label class="caption"><b>0${j + 1}</b><select aria-label="Screen ${j + 1}">${screens
        .filter((v) => !["Welcome", "Permissions"].includes(v))
        .map((v) => `<option ${s === v ? "selected" : ""}>${v}</option>`)
        .join("")}</select>${icon("chevron.down", 15)}</label>`;
  return `<article class="device ${layout.toLowerCase()} ${expanded() ? "duo" : ""}" data-j="${j}"><div class="phone"><div class="display">
    <div class="status">9:41<span>${icon("cellularbars", 17)}${icon("wifi", 17)}${icon("battery.100percent", 23)}</span></div>
    <div class="panes" ${d.modal ? "inert" : ""}>${body}</div>${sheet(d)}</div></div>${caption}</article>`;
}
function setup() {
  const dark = theme === "Dark" || (theme === "System" && media.matches);
  document.documentElement.classList.toggle("dark", dark);
  for (const [key, value] of Object.entries(colors))
    document.documentElement.style.setProperty("--" + key, "#" + value[dark ? 2 : 1]);
  $("#pages").innerHTML = ["Screens", "Palette", "SF Symbols"]
    .map((x) => btn("page:" + x, x, page === x ? "on" : ""))
    .join("");
  $("#themes").innerHTML = ["Light", "System", "Dark"]
    .map((x, i) =>
      btn(
        "theme:" + x,
        icon(["sun.max", "circle.lefthalf.filled", "moon"][i], 17),
        theme === x ? "on" : "",
        x,
      ),
    )
    .join("");
  $("#layout").innerHTML = ["Overview", "Folded", "Unfolded", "Tabletop"]
    .map((x, i) =>
      btn(
        "layout:" + x,
        icon(["rectangle.split.3x1", "iphone", "rectangle.split.2x1", "rectangle.split.1x2"][i], 16) +
          "<span>" +
          x +
          "</span>",
        layout === x ? "on" : "",
        x,
      ),
    )
    .join("");
  $("#toolbar").hidden = page !== "Screens";
  $("#stage").hidden = page !== "Screens";
  $("#guide").hidden = page === "Screens";
  if (page === "Palette") {
    $("#guide").innerHTML =
      '<h1>Orbit palette</h1><p>Cobalt for actions, teal for live connections. Use semantic colors with native iOS materials. Switch appearance to preview each swatch.</p><div class="grid">' +
      Object.entries(colors)
        .map(
          ([k, c]) =>
            `<div class="card"><div class="swatch" style="background:var(--${k})"></div><div class="line"><b>${c[0]}</b><code>--${k}</code></div><small>${c[3]}</small><small>Light #${c[1]} · Dark #${c[2]}</small></div>`,
        )
        .join("") +
      "</div>";
  } else if (page === "SF Symbols") {
    $("#guide").innerHTML =
      '<h1>SF Symbols</h1><p>SVG sketches for the prototype. Use the exact system names below in SwiftUI. Status bar symbols are drawn by iOS.</p><input class="field" data-key="symbols" aria-label="Filter symbols" placeholder="Search by symbol name"><div class="grid">' +
      Object.keys(paths)
        .sort()
        .map((n) => `<div class="card sym">${icon(n, 26)}<code>${n}</code></div>`)
        .join("") +
      "</div>";
  }
}
function size() {
  const n = layout === "Overview" && innerWidth > 760 ? devices.length : 1;
  const [w, h] = { Folded: [480, 692], Unfolded: [965, 683], Tabletop: [683, 965], Overview: [390, 823] }[
    layout
  ];
  const z = Math.min(
    1.2,
    (innerWidth - (n === 3 ? innerWidth * 0.13 : 24)) / w / n,
    Math.max(0.58, (innerHeight - (devices[focus]?.onboarding ? 178 : 218)) / h),
  );
  $$(".device").forEach((v) => (v.style.zoom = z));
}
function render() {
  $("#walk").textContent = flow === "Onboarding" ? "Restart" : "Try onboarding";
  $('[data-act="layout:Overview"]').disabled = !!devices[focus]?.onboarding;
  $$(".device").forEach((el) => {
    const d = devices[el.dataset.j];
    if (!d || d !== el.orbitState) return;
    for (const node of el.querySelectorAll(".scroll")) {
      const atEnd = node.scrollHeight - node.clientHeight - node.scrollTop <= 2;
      // A conversation pinned to the latest message stays pinned across a fold.
      if (node.classList.contains("feed") && atEnd) d.positions.delete(node.dataset.position);
      else d.positions.set(node.dataset.position, node.scrollTop);
    }
  });
  $("#stage").innerHTML = devices
    .map((d, j) => (layout === "Overview" || focus === j ? device(d, j) : ""))
    .join("");
  size();
  $$(".device").forEach((el) => {
    const j = el.dataset.j,
      d = devices[j];
    el.orbitState = d;
    el.querySelectorAll(".scroll").forEach((v) => {
      const name = v.closest("[data-screen]")?.dataset.screen || d.screen;
      v.dataset.position = name + (["Profile", "Conversation"].includes(name) ? d.id : "");
      const saved = d.positions.get(v.dataset.position);
      if (v.classList.contains("feed")) v.scrollTop = d.bottom ? v.scrollHeight : (saved ?? v.scrollHeight);
      else v.scrollTop = d.reset && d.screen === name ? 0 : (saved ?? 0);
    });
    if (expanded() && alias.includes(d.screen)) {
      const back = el.querySelector('.detail [data-act="back"]');
      if (back) back.style.visibility = "hidden";
    }
    const active = el.querySelector(".split .pane:first-child");
    if (active) {
      const section = active.dataset.screen;
      const choice =
        section === "People" || section === "Activity"
          ? "person:" + d.id
          : section === "Chats"
            ? d.screen === "Group chat"
              ? "go:Group chat"
              : "chat:" + d.id
            : "switch:" + current;
      active.querySelector('.row[data-act="' + choice + '"]')?.setAttribute("aria-current", "true");
    }
    d.reset = d.bottom = false;
  });
}
function start() {
  if (flow === "Onboarding") return walkthrough();
  devices = flows[flow].map(state);
  focus = 0;
  render();
}
function toast(j, text) {
  const display = $('[data-j="' + j + '"] .display');
  if (!display) return;
  display.querySelector(".note")?.remove();
  const n = document.createElement("div");
  n.setAttribute("role", "status");
  n.className = "note";
  n.textContent = text;
  display.append(n);
  setTimeout(() => n.remove(), 2300);
}
function consume(d) {
  if (!d.read.size) return;
  for (const [k, ms] of Object.entries(account().messages))
    account().messages[k] = ms.filter((m) => !d.read.has(m));
  d.read.clear();
}
function go(d, s, push = true) {
  consume(d);
  if (push) d.stack.push([d.screen, d.id]);
  d.screen = s;
  d.expanded = false;
  d.modal = "";
  d.reset = true;
  d.edit = null;
  d.temp = false;
  if (s === "Activity") seen = true;
}
function changeUser(index) {
  devices.forEach(consume);
  current = index;
  sharing = false;
  seen = false;
  resolved = "";
  devices = ["People", "My profiles", "Chats"].map(state);
  focus = 1;
}
function act(action, j) {
  const [a, v] = action.split(":"),
    d = devices[j];
  if (a === "walk") {
    devices.forEach(consume);
    walkthrough();
    return;
  }
  if (a === "page") {
    page = v;
    setup();
    size();
    return;
  }
  if (a === "theme") {
    theme = v;
    setup();
    return;
  }
  if (a === "layout") {
    layout = v;
    setup();
    render();
    return;
  }
  if (!d) return;
  focus = j;
  let note = "";
  switch (a) {
    case "expand":
      d.expanded = !d.expanded;
      break;
    case "next":
    case "previous":
      d.screen = steps[steps.indexOf(d.screen) + (a === "next" ? 1 : -1)];
      break;
    case "prompt":
      d.modal = v;
      break;
    case "decide":
      d.permissions[d.modal] = v === "yes";
      if (!d.permissions.bluetooth) d.share = false;
      d.modal = "";
      break;
    case "finish":
      if (!d.edit.name.trim()) {
        toast(j, "Enter a username");
        $('[data-key="username"]').focus();
        return;
      }
      profiles.push({ ...d.edit, name: d.edit.name.trim() });
      current = profiles.length - 1;
      bluetooth = !!d.permissions.bluetooth;
      notices = !!d.permissions.notices;
      sharing = bluetooth && d.share;
      seen = false;
      resolved = "";
      devices = [state("People")];
      focus = 0;
      note = sharing ? "Your profile is visible nearby" : "Profile created · Sharing is off";
      break;
    case "go":
    case "tab":
      go(d, v);
      break;
    case "back": {
      if (expanded() && alias.includes(d.screen)) break;
      const [s, i] = d.stack.pop() || [parent[d.screen] || "People", d.id];
      go(d, s, false);
      d.id = i;
      break;
    }
    case "filter":
      d.tab = +v;
      if (expanded() && d.tab < 2 && d.id >= (d.tab === 0 ? 3 : 5)) d.id = 0;
      d.reset = true;
      break;
    case "person":
    case "chat":
      go(d, a === "chat" || d.modal === "new" ? "Conversation" : "Profile");
      d.id = +v;
      break;
    case "search":
      d.search = !d.search;
      d.query = "";
      break;
    case "close":
      delete d.candidate;
      d.modal = "";
      break;
    case "sharing":
      if (!bluetooth) {
        d.modal = "network";
        break;
      }
      sharing = true;
      break;
    case "switch":
      if (+v !== current) changeUser(+v);
      break;
    case "emoji":
      if (!sharing || d.id >= 5) note = "Unavailable offline";
      else d.modal = "emoji";
      break;
    case "react":
      d.modal = "";
      note = v + " sent to " + portraits[d.id];
      break;
    case "lifetime":
      d.temp = v === "1";
      d.modal = "";
      break;
    case "send": {
      const id =
        ["Group chat", "Group access"].includes(d.screen) || (d.screen === "Chats" && !account().peers.length)
          ? "group"
          : d.id;
      const msg = d.drafts[id]?.trim();
      if (!msg) return toast(j, "Enter a message");
      (account().messages[id] ??= []).push([true, msg, d.temp]);
      d.drafts[id] = "";
      d.bottom = true;
      break;
    }
    case "camera":
      delete d.candidate;
      d.modal = "camera";
      break;
    case "photo":
      d.candidate = { photo: v === "camera" ? 3 : +v, camera: v === "camera", photoStyle: "Original" };
      d.modal = "reviewPhoto";
      break;
    case "stylePhoto":
      d.candidate.photoStyle = v;
      break;
    case "usePhoto":
      d.edit.photo = d.candidate.photo;
      d.edit.photoStyle = d.candidate.photoStyle;
      delete d.candidate;
      d.modal = "";
      break;
    case "save":
      if (!d.edit.name.trim()) return toast(j, "Enter a username");
      if (d.screen === "Create profile") {
        profiles.push({ ...d.edit });
        changeUser(profiles.length - 1);
      } else {
        profiles[current] = { ...d.edit };
        go(d, "My profiles", false);
      }
      note = "Profile saved";
      break;
    case "select":
      d.selected = v;
      break;
    case "create":
      if (!d.name.trim() || !d.selected) return toast(j, "Enter a name and choose access");
      account().group = {
        name: d.name,
        access: d.selected,
        requests: d.selected === "Private" && !!d.requests,
      };
      account().messages.group = [];
      resolved = "";
      go(d, "Group chat");
      break;
    case "resolve":
      resolved = v;
      break;
    case "ask":
      note = "Access requested";
      d.modal = "";
      break;
    case "scan":
      d.modal = "confirm";
      break;
    case "accept":
      account().group ??= { name: "Photo Walks", access: "Private", member: true };
      go(d, "Group chat");
      break;
    default:
      d.modal = a;
  }
  render();
  if (a === "stylePhoto") $(`[data-j="${j}"] .photoStyles [aria-pressed="true"]`)?.focus();
  if (note) toast(focus, note);
  if (a === "search" || a === "send")
    $('[data-j="' + j + '"] [data-key="' + (a === "send" ? "draft" : "query") + '"]')?.focus();
}
// Keep the selection inside the editable area when using the toolbar.
document.addEventListener("pointerdown", (e) => {
  if (e.target.closest(".bioBox button")) e.preventDefault();
});
document.addEventListener("selectionchange", () => {
  const box = document.activeElement.closest(".bioBox");
  if (!box) return;
  for (const cmd of ["bold", "italic"]) {
    box
      .querySelector('[data-act="style:' + cmd + '"]')
      .setAttribute("aria-pressed", document.queryCommandState(cmd));
  }
});
document.addEventListener("paste", (e) => {
  if (!e.target.closest(".bioInput")) return;
  e.preventDefault();
  document.execCommand("insertText", false, e.clipboardData.getData("text/plain"));
});
document.addEventListener("drop", (e) => {
  if (e.target.closest(".bioInput")) e.preventDefault();
});
document.addEventListener("click", (e) => {
  const external = e.target.closest("[data-url]");
  if (external) {
    const url = new URL(external.dataset.url);
    if (
      ["http:", "https:"].includes(url.protocol) &&
      confirm("Open this link outside Orbit? Your browser may use the internet.\n\n" + url.href)
    )
      window.open(url.href, "_blank", "noopener,noreferrer");
    return;
  }
  const tool = e.target.closest(".bioBox button");
  if (tool) {
    const [type, value] = tool.dataset.act.split(":");
    const box = tool.closest(".bioBox"),
      input = box.querySelector(".bioInput"),
      picker = box.querySelector(".bioEmoji");
    input.focus();
    if (value === "emoji") {
      picker.hidden = !picker.hidden;
      tool.setAttribute("aria-expanded", !picker.hidden);
    } else if (type === "insert") {
      document.execCommand("insertText", false, value);
      picker.hidden = true;
      box.querySelector('[data-act="style:emoji"]').setAttribute("aria-expanded", "false");
    } else {
      document.execCommand(value);
      tool.setAttribute("aria-pressed", document.queryCommandState(value));
    }
    return;
  }
  const b = e.target.closest("[data-act]");
  const el = e.target.closest(".device");
  if (b) act(b.dataset.act, Number(el?.dataset.j));
  else if (e.target.classList.contains("sheetBg")) act("close", +el.dataset.j);
});
document.addEventListener("input", (e) => {
  const el = e.target,
    key = el.dataset.key;
  if (key === "symbols") {
    $$(".sym").forEach((c) => (c.hidden = !c.textContent.toLowerCase().includes(el.value.toLowerCase())));
    return;
  }
  if (!key) return;
  const j = +el.closest(".device").dataset.j,
    d = devices[j];
  focus = j;
  switch (key) {
    case "draft":
      if (d.screen === "Chats") {
        d.stack.push(["Chats", d.id]);
        d.screen = el.closest(".pane").dataset.screen;
      }
      d.drafts[d.screen === "Conversation" ? d.id : "group"] = el.value;
      return;
    case "username":
    case "bio":
      if (key === "bio") d.edit.bio = bioMarkup(el);
      else d.edit.name = el.value;
      el.closest(".device").querySelector("[data-preview]").innerHTML =
        "<h2>" + (esc(d.edit.name) || "Your name") + "</h2><p>" + d.edit.bio + "</p>";
      return;
    case "name":
      d.name = el.value;
      return;
    case "query":
      d.query = el.value;
      break;
    case "share":
      d.share = el.checked;
      return;
    case "permission":
      d.edit.permission = el.checked;
      return;
    case "requests":
      d.requests = el.checked;
      return;
    case "allow":
      account().group.requests = el.checked;
      break;
    case "notices":
      notices = el.checked;
      return;
    case "bluetooth":
      bluetooth = el.checked;
      if (!bluetooth) sharing = false;
      break;
    case "sharing":
      sharing = el.checked && bluetooth;
      if (!bluetooth) d.modal = "network";
      break;
  }
  render();
  if (key === "query") {
    const input = $('[data-j="' + j + '"] [data-key="query"]');
    input.focus();
    input.setSelectionRange(d.query.length, d.query.length);
  }
});
document.addEventListener("change", (e) => {
  if (e.target.id === "flow") {
    devices.forEach(consume);
    if (demoSession) {
      profiles.length = demoSession.profileCount;
      accounts.splice(demoSession.profileCount);
      ({ current, sharing, bluetooth, notices, seen, resolved } = demoSession);
      if (demoSession.layout === "Overview" && layout === "Folded") layout = "Overview";
      demoSession = null;
      setup();
    }
    flow = e.target.value;
    start();
  }
  if (e.target.closest(".caption")) {
    focus = +e.target.closest(".device").dataset.j;
    go(devices[focus], e.target.value);
    render();
  }
});
document.addEventListener("keydown", (e) => {
  if (e.key === "Enter" && !e.shiftKey && !e.isComposing && e.target.dataset.key === "draft")
    act("send", +e.target.closest(".device").dataset.j);
  if (e.key === "Escape" && devices[focus]?.modal) act("close", focus);
});
document.addEventListener("pointermove", (e) => {
  const svg = e.target.closest("[data-sf-symbol]"),
    tip = $("#inspect");
  tip.textContent = svg?.dataset.sfSymbol || "";
  if (svg) {
    tip.style.left = Math.max(5, Math.min(innerWidth - tip.offsetWidth - 5, e.clientX + 12)) + "px";
    tip.style.top = (e.clientY > innerHeight - 60 ? e.clientY - 42 : e.clientY + 14) + "px";
  }
});
$("#flow").innerHTML = Object.keys(flows)
  .map((f) => "<option>" + f + "</option>")
  .join("");
$(".select").insertAdjacentHTML("beforeend", icon("chevron.down", 17));
media.addEventListener("change", setup);
window.addEventListener("resize", size);
setup();
start();
