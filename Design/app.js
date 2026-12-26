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
  Moderation: ["Group chat", "Activity", "No longer in group"],
  Groups: ["New group", "Group chat", "Group access"],
  Identity: ["My profiles", "Edit profile", "Activity"],
  Connections: ["Stranger", "Activity", "Chats"],
  "App lock": ["Locked", "Unlock failed", "Set a passcode"],
  Privacy: ["App switcher", "Recording", "My profiles"],
  Bluetooth: ["Bluetooth off", "Access denied", "People"],
  Onboarding: steps,
};
const screens = [...new Set(Object.values(flows).flat().concat("Edit group"))];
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
const meetingPermissions = [true, false, true, false, true, false];
const esc = (s) =>
  String(s)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
const defaults = { permission: true, saving: true, temp: false };
const profiles = portraits
  .slice(6)
  .map((name, i) => ({ ...defaults, name, bio: esc(bios[i + 6]), photo: i + 6, permission: !i }));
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
  notices = true;
const sunset = "assets/sunset.svg";
const nearbyGroups = [
  {
    name: "Sunset Club",
    photo: sunset,
    access: "Public",
    description: "Find a spot to watch the sunset together. Bring a blanket and meet us by the water.",
  },
  { name: "Weekend Walks", photo: "assets/orbit.png", access: "Private", requests: true },
].map((g) => ({ ...g, member: true }));
const accounts = [
  {
    peers: [0, 1, 2, 3, 4, 5],
    messages: {
      0: initial,
      1: [
        [true, "Meet by the entrance?", false, "Not delivered"],
        [false, "See you on Sunday!"],
      ],
      publicWalk: [[false, "The trail opens at nine.", false, null, 1]],
      group1: [
        [false, "The prints are here ✨ https://example.com/photos", false, null, 0],
        [false, "I’ll pick them up.", false, null, 1],
      ],
      group: [
        [false, "Golden hour walk this evening?", false, null, 0],
        [true, "Count me in!"],
        [false, "Meet at the park at 6. 🌅\nhttps://sfrecpark.org/", false, null, 1],
      ],
    },
    groups: {
      group: {
        name: "Photo Walks",
        photo: sunset,
        access: "Private",
        requests: true,
        applicant: true,
        report: { person: 1, by: 0, reason: "Spam" },
      },
      publicWalk: { name: "Trail Notes", photo: sunset, access: "Public" },
      group1: { name: "City Prints", photo: "assets/orbit.png", access: "Public", member: true },
    },
    saved: new Map([
      [0, "Mission Dolores Park"],
      [4, null],
      [5, null],
    ]),
    ended: new Set(),
    connected: new Set([0, 1]),
    incoming: new Map([
      [3, "Connect"],
      [1, "Save profiles"],
    ]),
    emoji: 2,
    unread: new Set([1, "group1"]),
  },
];
function account() {
  return (accounts[current] ??= {
    peers: [],
    messages: {},
    groups: {},
    saved: new Map(),
    ended: new Set(),
    connected: new Set(),
    incoming: new Map(),
    unread: new Set(),
  });
}
const threads = () => [...account().connected, ...account().ended];
const groupFor = (d) => account().groups[d.group];
const livePeer = (i) => sharing && bluetooth && i < 5 && account().peers.includes(i);
const canSave = (i) => user().saving && i !== 1 && i !== 4;
const meetingAllowed = (i) => meetingPermissions[i] === true;
const blocked = () => (account().blocked ??= new Set());
const pending = () => (account().pending ??= new Map());
const hasActivity = () =>
  account().incoming.size ||
  (account().emoji != null && !account().seen) ||
  Object.values(account().groups).some((g) => visibleReport(g) || (g.requests && g.applicant && !g.resolved));
const badge = (n) => (n ? '<span class="badge" aria-label="' + n + ' unread">' + n + "</span>" : "");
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
    screen: screen === "Stranger" ? "Profile" : screen,
    id: screen === "Stranger" ? 2 : screen === "Activity" ? (account().emoji ?? 0) : 0,
    group:
      flow === "Moderation" && account().groups.publicWalk ? "publicWalk" : Object.keys(account().groups)[0],
    temp: user()?.temp ?? false,
    tab: 0,
    stack: [],
    positions: new Map(),
    drafts: {},
    edit: null,
    modal: "",
    query: "",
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
  `<span class="avatar style${photoStyle} ${live ? "live" : ""}" style="--sz:${size}px"><img src="${typeof i === "number" ? "assets/" + i + ".jpg" : i}" alt=""></span>`;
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
  "Edit group": "Chats",
  "No longer in group": "Chats",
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
            (i === 2 && hasActivity()
              ? '<i class="dot" aria-label="New activity"></i>'
              : i === 1
                ? badge(account().unread.size)
                : "") +
            (i === 3 ? "Profile" : s),
          screen === s ? "on" : "",
        ),
      )
      .join("") +
    "</div>"
  );
}
function peerPhoto(i, size, live = false) {
  return livePeer(i) || account().saved.has(i) ? ava(i, size, live) : icon("person.crop.circle", size);
}
function person(i, chat = false) {
  const list = account().messages[i] || [],
    msg = list.at(-1),
    live = livePeer(i) && i < 3;
  const label = chat
    ? account().ended.has(i)
      ? "Connection ended"
      : msg?.[2]
        ? "Ephemeral message"
        : esc(msg?.[1] || "Start a conversation")
    : !sharing
      ? "Sharing off"
      : live
        ? "Direct Bluetooth link"
        : livePeer(i)
          ? "Via 1 relay"
          : "Offline";
  return btn(
    (chat ? "chat:" : "person:") + i,
    peerPhoto(i, 47, live) +
      `<span class="grow"><b>${portraits[i]}</b><small>${label}</small></span>` +
      (chat
        ? badge(account().unread.has(i) ? 1 : 0)
        : (account().saved.has(i) ? "" : '<span class="newLabel">New</span>') + chevron()),
    "row",
  );
}
function people(d) {
  const opts = ["Near Me", "Proximity", "People Met"];
  const list = account().peers.filter(
    (i) =>
      (d.tab === 2 ? account().saved.has(i) : livePeer(i) && i < (d.tab ? 5 : 3)) &&
      portraits[i].toLowerCase().includes(d.query.toLowerCase()),
  );
  const coords = [
    [73, 22, 61],
    [15, 52, 50],
    [59, 87, 44],
    [86, 68, 41],
    [37, 12, 39],
  ];
  const radar =
    d.tab === 2
      ? ""
      : `<div class="radar"><div class="ring"></div><div class="ring inner"></div><div class="ring core"></div><i class="pin" style="top:16%;left:43%"></i><i class="pin" style="top:73%;left:79%"></i>${btn("network", icon("antenna.radiowaves.left.and.right", 32), "me", "Bluetooth status")}${list.map((i) => `<button class="sat" aria-label="${portraits[i]}" data-act="person:${i}" style="--x:${coords[i][0]}%;--y:${coords[i][1]}%">${ava(i, coords[i][2])}</button>`).join("")}</div>`;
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
        (!bluetooth && d.tab !== 2
          ? offline(denied)
          : !sharing && d.tab !== 2
            ? empty("eye.slash", "Sharing is off", "Turn on sharing to see nearby people.") +
              btn("sharing", "Turn on sharing", "cta full")
            : list.length
              ? (d.tab !== 2 && !d.search ? radar : "") +
                sub(
                  ["Direct Bluetooth links", "Within two hops", "People met"][d.tab],
                  list.length + " people",
                ) +
                card(list.map((i) => person(i)).join("")) +
                (d.tab === 1 ? hint("Profiles within one or two Bluetooth links.") : "")
              : empty(
                  "person.2",
                  "No people found",
                  d.query
                    ? "Try another name."
                    : d.tab === 2
                      ? "Saved profiles will appear here."
                      : "Shared profiles will appear when people are nearby.",
                )),
    )
  );
}
function saveAction(i) {
  const a = account();
  if (!livePeer(i) || a.mutual?.has(i)) return "";
  if (a.incoming.get(i) === "Save profiles") return link("Activity", "Review save request");
  if (pending().get(i) === "Save profiles") return hint("Request sent");
  return a.connected.has(i) ? btn("saveBoth", "Save profiles", "text full") : "";
}
function detail(d) {
  if (
    !account().peers.includes(d.id) ||
    (!livePeer(d.id) && !account().saved.has(d.id) && !account().connected.has(d.id))
  )
    return bar("Profile") + empty("person.2", "Profile unavailable", "Select a person from the list.");
  const i = d.id,
    live = livePeer(i),
    a = account(),
    saved = a.saved.has(i),
    connected = a.connected.has(i);
  const primary = connected
    ? btn("chat:" + i, icon("bubble.left") + "Message", "cta")
    : !live
      ? ""
      : pending().has(i)
        ? hint("Request sent")
        : a.incoming.has(i)
          ? btn("go:Activity", "Review request", "cta")
          : btn("connect", "Connect", "cta");
  return (
    '<div class="aura"></div>' +
    scroll(
      `<div class="profileHead">${bar("", round("about", "info.circle", "Profile details"))}
      <div class="hero">${peerPhoto(i, 117)}<h1>${portraits[i]}</h1><span class="success">${icon("dot.radiowaves.left.and.right", 17)}${live ? (i < 3 ? "Direct Bluetooth link" : "Via 1 relay") : "Offline"}</span></div></div>
 <div class="heroBtns">${primary}${live ? btn("emoji", icon("face.smiling") + "Send Emoji", "secondary") : ""}</div>` +
        (!saved && live
          ? canSave(i)
            ? btn("saveOne", "Save", "secondary full")
            : hint("View only · Direct saving is off.")
          : "") +
        saveAction(i) +
        (live || saved ? card(`<div class="bio"><h3>About</h3>${bios[i]}</div>`) : "") +
        (saved
          ? meetingAllowed(i)
            ? sub("Last meeting") +
              card(
                row("calendar", i === 0 && !a.removed?.has(i) ? "April 18, 2026" : "Today") +
                  (a.saved.get(i) ? row("mappin.and.ellipse", esc(a.saved.get(i))) : "") +
                  btn("place", a.saved.get(i) ? "Edit place" : "Add place", "text row"),
              )
            : hint("Meeting details are private.")
          : "") +
        card(row("number", "Profile ID", ids[i])) +
        btn("about", "Contact actions", "text full"),
    )
  );
}
function chats(d) {
  const a = account(),
    groups = Object.entries(a.groups);
  return (
    title(
      "Chats",
      round("join", "qrcode", "Join a group") + round("new", "square.and.pencil", "New conversation"),
    ) +
    scroll(
      (groups.length
        ? sub("Groups") + card(groups.map(([id, g]) => groupRow(g, "group:" + id)).join(""))
        : "") +
        sub("Messages") +
        card(
          threads()
            .map((i) => person(i, true))
            .join(""),
        ) +
        (!groups.length && !threads().length
          ? empty("bubble.left", "No chats yet", "Meet people nearby or create a group.")
          : "") +
        btn("go:New group", icon("plus", 18) + "Create group", "secondary full"),
    )
  );
}
function conversation(d, group) {
  const i = group ? d.group : d.id,
    a = account(),
    g = groupFor(d);
  if (group && !g) return bar("Group chat") + btn("go:New group", "Create a group", "secondary");
  const ended = !group && a.ended.has(i);
  if (!group && !ended && !a.connected.has(i))
    return bar("Messages") + empty("bubble.left", "No conversation", "Select someone from People.");
  const messages = a.messages[i] || [];
  const live = sharing && bluetooth && (group || livePeer(i));
  const label = group ? esc(g.name) : portraits[i],
    target = group ? "go:Group access" : "person:" + i;
  const pad = layout === "Tabletop" && ["Conversation", "Group chat"].includes(d.screen);
  const feed = messages
    .map((m, j) => {
      const author = group ? m[4] : i;
      if (!m[0] && blocked().has(author)) return "";
      if (m[2]) d.read.add(m);
      return `<div class="bubbleline ${m[0] ? "out" : ""} ${m[2] ? "temp" : ""}">${m[0] ? "" : group ? btn("author:" + author, ava(author, 32), "author", "Actions for " + portraits[author]) : peerPhoto(author, 28)}<div class="bubble">${m[2] ? icon("timer", 16) + " " : ""}${messageText(m[1])}</div></div>${m[0] && (m[3] || j === messages.length - 1) ? `<div class="receipt" data-index="${j}">${m[3] || (group ? "Sent" : "Delivered")}${m[3] === "Not delivered" && live && !ended ? btn("retry:" + j, "Retry", "text") : ""}</div>` : ""}`;
    })
    .join("");
  const history = `<div class="bar">${round("back", "chevron.left", "Back")}${btn(target, (group ? portrait(g, 39) : peerPhoto(i, 39, live)) + `<span class="grow"><b dir="auto">${label}</b><small class="success">${group ? g.access + " group" + (live ? "" : " · Offline") : live ? (i < 3 ? "Direct Bluetooth link" : "Via 1 relay") : "Offline"}</small></span>`, "contact")}${round(group ? target : "privacy", "info.circle", "Conversation info")}</div>
 <div class="scroll feed"><div class="meta">${icon(group && g.access === "Public" ? "lock.open" : "lock", 14)}${group && g.access === "Public" ? "Public group" : "End-to-end encrypted"}</div>
 ${group ? groupDescription(g) : ""}
 <div class="meta">Today, 9:32 AM</div>${feed}
 ${group ? "" : saveAction(i)}
 ${messages.some((m) => m[2]) ? '<div class="meta">' + icon("timer", 15) + "Ephemeral messages disappear when you leave.</div>" : ""}</div>
 `;
  if (ended)
    return (
      history +
      `<div class="composeArea ended"><strong>Connection ended</strong><div class="heroBtns">${pending().has(i) ? hint("Request sent") : live ? btn("connect", "Connect", "cta") : '<button class="secondary" disabled>Connect</button>'}${btn("deleteChat", "Delete chat", "secondary danger")}</div></div>`
    );
  return (
    history +
    `<div class="composeArea">${btn("mode", icon(d.temp ? "timer" : "calendar", 16) + (d.temp ? "Ephemeral" : "Standard") + icon("chevron.down", 12), "mode " + (d.temp ? "on" : ""))}
 ${d.temp ? hint("Unread messages expire 24 hours after sending. Screenshots are possible.") : ""}<div class="composer"><div class="entry">${pad ? `<textarea aria-label="Message" data-key="draft" placeholder="${live ? "Message" : "Unavailable offline"}" ${live ? "" : "disabled"}>${esc(d.drafts[i] || "")}</textarea>` : `<input aria-label="Message" data-key="draft" value="${esc(d.drafts[i] || "")}" placeholder="${live ? "Message" : "Unavailable offline"}" ${live ? "" : "disabled"}>`}<button data-act="send" aria-label="Send message" class="cta" ${live ? "" : "disabled"}>${icon("arrow.up", 20)}</button></div></div></div>`
  );
}
function visibleReport(g) {
  return !g.member && g.report && !blocked().has(g.report.by) && !blocked().has(g.report.person);
}
function reportCard(g, key) {
  const { by, person, reason } = g.report;
  return (
    sub("Group report") +
    card(
      groupRow(g, "access:" + key) +
        row("person.crop.circle", "Reported person", portraits[person]) +
        row("person.2", "Reported by", portraits[by]) +
        row("bell", "Reason", reason) +
        `<div class="heroBtns">${btn("dismiss:" + key, "Dismiss", "secondary")}${btn("reviewBan:" + key, "Ban", "secondary danger")}</div>`,
    )
  );
}
function activity() {
  const a = account();
  const items =
    Object.entries(a.groups)
      .map(([key, g]) => (visibleReport(g) ? reportCard(g, key) : ""))
      .join("") +
    (a.emoji != null
      ? card(
          btn(
            "person:" + a.emoji,
            ava(a.emoji) +
              `<span class="grow"><b>${portraits[a.emoji]} sent you 👋</b><small>${a.connected.has(a.emoji) ? "Profile interaction" : "Not connected"}</small></span>` +
              chevron(),
            "row",
          ),
        )
      : "") +
    [...a.incoming]
      .map(([i, type]) =>
        card(
          btn(
            "person:" + i,
            ava(i) +
              `<span class="grow"><b>${portraits[i]}</b><small>${type === "Connect" ? "Wants to connect" : "Wants to save both profiles"}</small></span>` +
              chevron(),
            "row",
          ) +
            hint(
              type === "Connect"
                ? "Accept to chat without saving either profile."
                : "Accept to save each other’s profiles. Your settings stay the same for everyone else.",
            ) +
            `<div class="heroBtns">${btn("decline:" + i, "Decline", "secondary")}${btn("approve:" + i, "Accept", "cta")}</div>`,
        ),
      )
      .join("") +
    [...pending()]
      .map(([i, type]) => card(row("person.2", portraits[i] + " · " + type, "Request sent")))
      .join("") +
    Object.entries(a.groups)
      .map(([id, g]) => (g.requests && g.applicant && !g.member ? requestCard(g, id) : ""))
      .join("");
  return (
    title("Activity", round("notifications", "bell", "Notification settings")) +
    scroll(
      items
        ? sub("Today") + items + hint("Alerts on your lock screen hide names, emoji and message content.")
        : empty("bell", "All caught up", "New interactions will appear here."),
    )
  );
}
function requestCard(g, id) {
  return card(
    groupRow(g, "access:" + id) +
      '<div class="row">' +
      ava(2) +
      '<span class="grow"><b>Sofia Park</b><small>' +
      (g.resolved || "Wants to join") +
      "</small></span></div>" +
      (g.resolved
        ? ""
        : `<div class="heroBtns">${btn("denyGroup:" + id, "Decline", "secondary")}${btn("approveGroup:" + id, "Approve", "cta")}</div>`),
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
            btn("network", icon("antenna.radiowaves.left.and.right") + "Bluetooth mesh", "row") +
            btn("blocked", icon("person.2") + "Blocked people", "row"),
        ),
    )
  );
}
function photoControl(p) {
  return `<div class="hero">${portrait(p, 92)}<div>${btn("photos", icon("photo", 17) + "Choose photo", "text full")}</div></div>`;
}
function editor(d, create) {
  const p = (d.edit ??= create ? { name: "", photo: 4, bio: "", ...defaults } : { ...user() });
  return (
    bar(create ? "Create profile" : "Edit profile", btn("save", "Save", "text")) +
    scroll(
      profileFields(p) +
        (!create ? btn("deleteProfile", "Delete my profile", "danger text full") : "") +
        (expanded()
          ? ""
          : sub("Public preview") +
            card(`<div class="bio" data-preview><h3>${esc(p.name)}</h3>${p.bio}</div>`)),
    )
  );
}
function profileFields(p) {
  return (
    `${photoControl(p)}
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
    card(toggle("Let others save when and where we met", "permission", p.permission)) +
    hint("Applies to future meetings. Saved details stay unchanged.") +
    card(toggle("Allow saving", "saving", p.saving)) +
    hint(
      "When off, neither of you can save the other’s profile unless you both agree after connecting. Existing copies stay unchanged.",
    ) +
    card(
      `<label class="row"><span class="grow">Default message type</span><select data-key="temp"><option>Standard</option><option ${p.temp ? "selected" : ""}>Ephemeral</option></select></label>`,
    ) +
    hint("Only you see this choice. You can change it for each message.")
  );
}
function groupDescription(g) {
  return g.access === "Public" && g.description
    ? `<span class="groupDescription" dir="auto">${esc(g.description)}</span>`
    : "";
}
function groupRow(g, action) {
  return btn(
    action,
    portrait(g) +
      `<span class="grow groupText"><b dir="auto">${esc(g.name)}</b><small>${g.access} group</small>${groupDescription(g)}</span>` +
      badge(account().unread.has(action.split(":")[1]) ? 1 : 0) +
      chevron(),
    "row",
  );
}
function groupHeader(g, role = "") {
  return `<div class="hero groupText">${portrait(g, 78)}<h2 dir="auto">${esc(g.name)}</h2>
    ${hint(g.access + " group" + role)}${groupDescription(g)}</div>`;
}
function visibility(g) {
  if (g.access === "Public") return hint("Anyone nearby can see the image, name and description.");
  return hint(
    "While requests are on, anyone nearby can see the image and name. Only admins can grant access.",
  );
}
const utf8 = new TextEncoder();
const characters = new Intl.Segmenter(undefined, { granularity: "grapheme" });
function groupText(value, limit) {
  const clean = value.replace(/[\p{Cc}\u202a-\u202e\u2066-\u2069]/gu, "");
  let bytes = 0;
  for (const { segment, index } of characters.segment(clean)) {
    bytes += utf8.encode(segment).length;
    if (bytes > limit) return clean.slice(0, index);
  }
  return clean;
}
function groupEditor(d, editing) {
  const currentGroup = groupFor(d);
  if (editing && (!currentGroup || currentGroup.member || (d.original && d.original !== currentGroup)))
    return bar("Edit group") + hint("This group is no longer available to edit.");
  if (editing) d.original = currentGroup;
  const g = (d.edit ??= editing ? { ...currentGroup } : { name: "", photo: "assets/orbit.png" });
  return (
    bar(editing ? "Edit group" : "New group") +
    scroll(
      photoControl(g) +
        `<label class="form">Group name<input class="field" dir="auto" data-key="name" placeholder="Name your group" value="${esc(g.name)}"></label>` +
        (editing
          ? hint(g.access + " group")
          : sub("Who can join?") +
            card(
              ["Public", "Private"]
                .map((v) =>
                  btn(
                    "select:" + v,
                    icon(v === "Public" ? "lock.open" : "lock") +
                      `<span class="grow"><b>${v}</b><small>${v === "Public" ? "Anyone on the mesh" : "Admin approval or QR invitation"}</small></span>` +
                      (v === g.access ? icon("checkmark") : ""),
                    "row",
                  ),
                )
                .join(""),
            )) +
        (g.access === "Public"
          ? `<label class="form">Description (optional)<small class="byteCount">${utf8.encode(g.description || "").length} / 240 bytes</small>
              <textarea dir="auto" class="field" data-key="description" placeholder="What’s this group about?">${esc(g.description || "")}</textarea></label>`
          : g.access && !editing
            ? card(toggle("Allow access requests", "requests", g.requests))
            : "") +
        (g.access ? visibility(g) : "") +
        (editing ? btn("saveGroup", "Save", "cta full") : btn("create", "Create group", "cta full")),
    )
  );
}
function access(d) {
  const g = groupFor(d);
  if (!g) return bar("Group access") + btn("go:New group", "Create a group", "secondary");
  const privacy = card(
    (g.access === "Private" ? btn("members", icon("person.2") + "Members" + chevron(), "row") : "") +
      (!g.member ? btn("banned", icon("lock") + "Banned people" + chevron(), "row") : "") +
      btn("groupPrivacy", icon("lock") + "Message privacy" + chevron(), "row"),
  );
  const leave =
    g.access === "Public"
      ? hint("Anyone nearby can read messages and see who posts.") +
        btn("leave", "Leave group", "danger text full")
      : "";
  if (g.member) return bar("Group access") + scroll(groupHeader(g, " · Member") + privacy + leave);
  return (
    bar("Group access", btn("go:Edit group", "Edit", "text")) +
    scroll(
      groupHeader(g, " · You’re an admin") +
        privacy +
        (g.access === "Public"
          ? leave
          : card(
              btn("invite", icon("qrcode") + "Invite in person", "row") +
                toggle("Allow requests", "allow", g.requests),
            ) +
            visibility(g) +
            (g.requests && g.applicant ? sub("Requests") + requestCard(g, d.group) : "")) +
        btn("go:Group chat", "Open group chat", "cta full"),
    )
  );
}
const expanded = () => !["Overview", "Folded"].includes(layout);
let demoSession;
function walkthrough() {
  demoSession ??= {
    current,
    sharing,
    bluetooth,
    notices,
    denied,
    layout,
    profiles: [...profiles],
    accounts: [...accounts],
  };
  profiles.length = accounts.length = 0;
  current = 0;
  sharing = false;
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
    const p = (d.edit ??= { name: "", photo: 4, bio: "", ...defaults });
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
let bluetooth = true,
  denied = false;
function offline(accessDenied) {
  return (
    empty(
      "antenna.radiowaves.left.and.right",
      accessDenied ? "Bluetooth access denied" : "Bluetooth is off",
      accessDenied
        ? "Allow Bluetooth for Orbit in Settings to discover people and chat."
        : "Turn on Bluetooth in Settings to discover people and chat.",
    ) + btn("settings", "Open Settings", "cta full")
  );
}
const covers = {
  Locked: ["Orbit is locked", "Use Face ID, Touch ID or your device passcode to continue."],
  "Unlock failed": ["Unlock failed", "Try again with biometrics or your device passcode."],
  "Set a passcode": ["Set a passcode", "Set a device passcode in Settings before opening Orbit."],
  "App switcher": ["Orbit", ""],
  Recording: ["Content hidden", "Stop recording, sharing or mirroring your screen to return to Orbit."],
};
function cover(s) {
  return (
    '<div class="cover">' +
    icon("lock", 46) +
    "<h2>" +
    covers[s][0] +
    "</h2>" +
    hint(covers[s][1]) +
    (s === "Locked" || s === "Unlock failed"
      ? btn("unlock", s === "Locked" ? "Unlock" : "Try again", "cta full")
      : s === "Set a passcode"
        ? btn("passcode", "Open Settings", "cta full")
        : "") +
    "</div>"
  );
}
const confirmations = {
  remove: [
    "Remove contact",
    "This erases the saved profile, meeting details, connection and chat on this device. You can’t recover them from a backup.",
  ],
  end: [
    "End connection",
    "You’ll need to connect again to chat. You can still read this chat until its messages expire. Any saved contact stays in People Met.",
  ],
  deleteChat: ["Delete chat", "This erases the chat on this device. The other person's copy stays."],
  block: [
    "Block",
    "This ends the connection and hides this person for this profile. They won’t be notified.",
  ],
  deleteProfile: [
    "Delete my profile",
    "This permanently deletes this profile, its contacts, chats, groups and keys. There’s no backup and you can’t recover it. Copies on other devices remain.",
  ],
  leave: ["Leave group", "You’ll lose access to future messages."],
  kick: ["Remove member", "This person will lose access to future messages. They can ask to join again."],
  ban: [
    "Ban",
    "This person can't post, request access or rejoin until an admin lifts the ban. They could return with a new profile.",
  ],
  deleteGroup: ["Delete group", "This permanently deletes the group. You can’t undo this."],
  promote: ["Make admin", "This person will be able to manage group settings and members."],
};
function members(g) {
  return (g.members ??= [
    { id: 0, admin: g.member },
    { id: 1, admin: false },
  ]);
}

const reportReasons = ["Spam", "Harassment", "Inappropriate content", "Other"];
const bans = (g) => (g.bans ??= new Set());
const lastAdmin = (g) => !g.member && !members(g).some((m) => m.admin);
function successors(key) {
  const group = account().groups[key];
  const posted = new Set(
    account()
      .messages[key]?.filter((m) => !m[0])
      .map((m) => m[4]),
  );
  return members(group).filter(
    (m) => !blocked().has(m.id) && (group.access === "Private" || (posted.has(m.id) && livePeer(m.id))),
  );
}
function eligibleAdmins(g, person) {
  return members(g).filter((m) => m.admin && m.id !== person && livePeer(m.id));
}
function authorActions(d, g) {
  const id = d.member,
    member = members(g).find((m) => m.id === id);
  const info = livePeer(id) || account().saved.has(id) ? btn("person:" + id, "View profile", "row text") : "";
  const actions =
    g.member || bans(g).has(id)
      ? ""
      : (member && !member.admin ? btn("promote", "Make admin", "row text") : "") +
        (member && g.access === "Private" ? btn("kick", "Remove member", "row danger") : "") +
        btn("ban", "Ban", "row danger");
  return (
    peerPhoto(id, 64) +
    "<h3>" +
    portraits[id] +
    "</h3>" +
    (member?.admin ? hint("Admin") : "") +
    card(info + btn("report", "Report", "row text") + actions)
  );
}
function photoStylePicker(candidate) {
  const styles = ["Original", "Animation", "Illustration", "Sketch"];
  return `<div class="photoStyles" role="group" aria-label="Style with Apple Intelligence">
    ${styles
      .map(
        (style) => `<button data-act="stylePhoto:${style}" aria-pressed="${style === candidate.photoStyle}">
      ${ava(candidate.photo, 48, false, style)}${style}</button>`,
      )
      .join("")}
  </div>`;
}
function sheet(d) {
  const a = d.modal;
  if (!a) return "";
  if (d.onboarding && ["bluetooth", "notices"].includes(a)) return promptSheet(d);
  let t = "",
    body = "";
  const g = groupFor(d),
    acc = account(),
    i = d.id;
  if (confirmations[a]) {
    const [label, copy] = confirmations[a];
    const who =
      a === "deleteProfile"
        ? esc(user().name)
        : ["leave", "deleteGroup"].includes(a)
          ? ""
          : portraits[d.member ?? i];
    t = label;
    body =
      (["leave", "kick", "promote", "ban", "deleteGroup"].includes(a) ? groupHeader(g) : "") +
      "<h3>" +
      who +
      "</h3>" +
      hint(copy + (a === "ban" && g.access === "Public" ? " They can still read messages." : "")) +
      btn("confirmAction:" + a, label, "secondary full " + (a === "promote" ? "" : "danger")) +
      btn("close", "Cancel", "text full");
  } else
    switch (a) {
      case "members":
        if (g.access !== "Private") return "";
        t = "Members";
        body =
          groupHeader(g) +
          card(
            row("person.crop.circle", "You", g.member ? "Member" : "Admin") +
              members(g)
                .filter((m) => !blocked().has(m.id))
                .map((m) => {
                  const info =
                    ava(m.id) +
                    `<span class="grow">${portraits[m.id]}</span><small>${m.admin ? "Admin" : "Member"}</small>`;
                  return btn("member:" + m.id, info + chevron(), "row");
                })
                .join(""),
          ) +
          btn("leave", "Leave group", "danger text full");
        break;
      case "member":
        t = d.fromMembers ? "Member actions" : "Author actions";
        body = authorActions(d, g);
        break;
      case "report":
        t = "Report";
        body =
          "<h3>" +
          portraits[d.member] +
          "</h3>" +
          hint(
            "Admins will see your name, this person and the reason. Messages aren't included. This person won't be told.",
          ) +
          (members(g).some((m) => m.id === d.member && m.admin)
            ? hint("Only other admins receive this report.")
            : "") +
          card(
            reportReasons
              .map(
                (reason) =>
                  `<label class="row"><input type="radio" name="reason-${devices.indexOf(d)}" data-key="reason" value="${reason}" ${d.reason === reason ? "checked" : ""}>${reason}</label>`,
              )
              .join(""),
          ) +
          (d.reason
            ? btn("sendReport", "Send report", "cta full")
            : '<button class="cta full" disabled>Send report</button>');
        break;
      case "sendingReport":
      case "sentReport":
      case "failedReport":
        t = "Report";
        body =
          '<div role="status">' +
          hint(
            a === "sendingReport"
              ? "Sending…"
              : a === "sentReport"
                ? "Sent"
                : "No admin is nearby. Your report wasn't sent.",
          ) +
          "</div>" +
          (a === "failedReport" ? btn("block", "Block", "secondary danger full") : "") +
          (a === "sendingReport" ? "" : btn("close", "Done", "text full"));
        break;
      case "banned":
        t = "Banned people";
        body =
          groupHeader(g) +
          hint("Lifting a ban doesn't add them back to the group.") +
          (bans(g).size
            ? card(
                [...bans(g)]
                  .map((id) =>
                    btn(
                      "lift:" + id,
                      `<span class="grow">${portraits[id]}</span><span class="text">Lift ban</span>`,
                      "row",
                    ),
                  )
                  .join(""),
              )
            : hint("No banned people."));
        break;
      case "successor": {
        t = "Choose a new admin";
        const candidates = successors(d.group);
        body =
          groupHeader(g) +
          hint(
            d.deleting
              ? "You’re the last admin. Choose someone before deleting your profile or delete anyway."
              : "You’re the last admin. Choose someone to take over before you leave.",
          ) +
          (candidates.length
            ? card(
                candidates
                  .map((m) =>
                    btn("transfer:" + m.id, peerPhoto(m.id, 40) + portraits[m.id] + chevron(), "row"),
                  )
                  .join(""),
              )
            : hint(
                g.access === "Private"
                  ? "No other members are available."
                  : "No reachable posters are available.",
              ) + btn("deleteGroup", "Delete group", "danger secondary full")) +
          (d.deleting ? btn("deleteAnyway", "Delete anyway", "danger text full") : "");
        break;
      }
      case "waiting":
        t = "Waiting for confirmation";
        body =
          groupHeader(g) +
          peerPhoto(d.member, 56) +
          "<h3>" +
          portraits[d.member] +
          "</h3>" +
          hint("You'll leave once their phone confirms.") +
          (d.deleting ? btn("deleteAnyway", "Delete anyway", "danger text full") : "") +
          btn("close", "Cancel", "text full");
        break;
      case "blocked":
        t = "Blocked people";
        body =
          hint("Only for " + esc(user().name)) +
          (blocked().size
            ? card(
                [...blocked()]
                  .map((id) =>
                    btn(
                      "unblock:" + id,
                      `<span class="grow">${portraits[id]}</span><span class="text">Unblock</span>`,
                      "row",
                    ),
                  )
                  .join(""),
              )
            : hint("No blocked people."));
        break;
      case "place":
        t = acc.saved.get(i) ? "Edit place" : "Add place";
        body =
          `<input class="field" aria-label="Meeting place" placeholder="Where did you meet?" data-key="place" value="${esc(d.place)}">` +
          btn("savePlace", "Save", "cta full");
        break;
      case "settings":
        t = "Settings";
        body =
          hint("Simulated iOS Settings") +
          btn(
            "restore",
            denied || d.screen === "Access denied" ? "Allow Bluetooth" : "Turn on Bluetooth",
            "cta full",
          );
        break;
      case "passcode":
        t = "Settings";
        body = hint("Simulated iOS Settings") + btn("lock", "Set device passcode", "cta full");
        break;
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
          ) +
          hint(
            "Unread ephemeral messages are deleted 24 hours after sending. Once viewed, they disappear when the reader leaves. Screenshots are possible.",
          );
        break;
      case "network":
        t = "Bluetooth mesh";
        body =
          card(
            (!bluetooth ? offline(denied) : row("antenna.radiowaves.left.and.right", "Bluetooth", "On")) +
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
          card(
            row("bell", "Orbit", "New interaction") +
              (Object.values(acc.groups).some(visibleReport) ? row("bell", "Orbit", "New group report") : ""),
          );
        break;
      case "groupPrivacy":
      case "privacy":
        t = "Message privacy";
        body =
          (a === "groupPrivacy"
            ? hint(
                g.access === "Public"
                  ? "Anyone on the mesh can join this public group and read messages."
                  : "Only members of this private group can read its end-to-end encrypted messages.",
              )
            : "") +
          card(row("calendar", "Standard", "Up to 90 days") + row("timer", "Ephemeral", "First viewing")) +
          hint(
            "The sender chooses for each message. Unread ephemeral messages are deleted 24 hours after they were sent. Ephemeral messages disappear when you leave after reading. Each group member reads independently. Orbit cannot prevent screenshots.",
          );
        break;
      case "new":
        t = "New conversation";
        body =
          (acc.connected.size ? "" : hint("Connect with someone in People to start a chat.")) +
          card([...acc.connected].map((i) => person(i)).join("")) +
          btn("go:New group", "Create group", "cta full");
        break;
      case "photos":
        t = "Choose photo";
        body = btn("library", "Photo Library", "text full") + btn("camera", "Take Photo", "text full");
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
          card(
            ["Enhance", "Replace background"]
              .map((label, i) =>
                btn(
                  "stylePhoto:" + (i ? "Background" : "Enhanced"),
                  label + (d.candidate.photoStyle === (i ? "Background" : "Enhanced") ? " ✓" : ""),
                  "row text",
                ),
              )
              .join(""),
          ) +
          hint("Simulated previews · Choose Original to reset.") +
          '<div class="heroBtns">' +
          (d.candidate.camera ? btn("camera", "Retake", "secondary") : "") +
          btn("usePhoto", "Use Photo", "cta") +
          "</div>";
        break;
      case "library":
        t = "Photo Library";
        body =
          '<div class="emoji">' +
          btn("photo:sunset", ava(sunset, 50), "", "Sunset") +
          portraits.map((p, i) => btn("photo:" + i, ava(i, 50), "", p)).join("") +
          "</div>";
        break;
      case "about":
        t = "Profile details";
        body =
          card(
            row("number", "Profile ID", ids[d.id]) +
              row("lock", "Meeting details", meetingAllowed(i) ? "Allowed" : "Private") +
              (acc.saved.has(i) ? btn("remove", "Remove contact", "row danger") : "") +
              (acc.connected.has(i) ? btn("end", "End connection", "row danger") : "") +
              btn("block", "Block", "row danger"),
          ) + hint(acc.saved.has(i) ? "Saved for " + esc(user().name) + "." : "Not saved.");
        break;
      case "join":
        t = "Join a group";
        body =
          card(
            nearbyGroups
              .map((g, i) =>
                Object.values(acc.groups).some((joined) => joined.source === i) ||
                (g.access === "Private" && !g.requests)
                  ? ""
                  : groupRow(g, "reviewGroup:" + i),
              )
              .join(""),
          ) + btn("scan", icon("qrcode") + "Simulate scan", "secondary full");
        break;
      case "invite":
        t = "Invite in person";
        body =
          groupHeader(g) +
          icon("qrcode", 116) +
          hint("Demo invitation · A single-use code requires both devices to be together over Bluetooth.") +
          btn("close", "Done", "cta full");
        break;
      case "confirm": {
        const g = d.joining;
        const request = g.access === "Private" && !d.scanned;
        t = d.scanned ? "Confirm invitation" : "Group details";
        body =
          groupHeader(g) +
          hint(
            g.access === "Public"
              ? "Anyone on the mesh can join and read messages."
              : "Only members can read messages. An admin must approve access.",
          ) +
          hint("Continue as " + esc(user().name)) +
          (request
            ? btn("ask", "Request access", "cta full")
            : btn("accept", "Join " + g.access.toLowerCase() + " group", "cta full"));
        break;
      }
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
    case "No longer in group":
      return (
        bar("Group chat") +
        scroll(
          empty("lock", "You no longer have access to this group.", "") +
            btn("go:Chats", "Back to Chats", "secondary full"),
        )
      );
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
    case "Edit group":
      return groupEditor(d, s === "Edit group");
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
  if (s === "Chats") detail = threads().length ? "Conversation" : groupFor(d) ? "Group chat" : "";
  if (s === "My profiles") detail = "My preview";
  const focusMode = d.expanded && expanded() && layout !== "Tabletop" && !alias.includes(s) && !edit;
  const composing = layout === "Tabletop" && ["Conversation", "Group chat"].includes(s);
  const primary =
    focusMode || composing ? "" : edit ? pane(s, d) : group ? pane("Group chat", d) : pane(section, d);
  const secondary = edit
    ? preview(d.edit)
    : detail === "My preview"
      ? preview(user())
      : detail
        ? pane(detail, d, "detail")
        : `<div class="pane">${empty("person.2", "No selection", "Select someone or a conversation.")}</div>`;
  const expandButton =
    expanded() && layout !== "Tabletop" && !edit && !alias.includes(s)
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
  const body = covers[s]
    ? cover(s)
    : ["Bluetooth off", "Access denied"].includes(s)
      ? '<div class="pane">' + title("People") + scroll(offline(s === "Access denied")) + "</div>"
      : d.onboarding
        ? introduction(d)
        : expanded()
          ? wide(d)
          : pane(s, d);
  const caption = d.onboarding
    ? ""
    : `<label class="caption"><b>0${j + 1}</b><select aria-label="Screen ${j + 1}">${screens
        .filter((v) => !["Welcome", "Permissions"].includes(v))
        .map((v) => `<option ${s === v ? "selected" : ""}>${v}</option>`)
        .join("")}</select>${icon("chevron.down", 15)}</label>`;
  return `<article class="device ${layout.toLowerCase()} ${expanded() ? "duo" : ""}" data-j="${j}"><div class="phone"><div class="display">
    <div class="status">${layout === "Mac" ? "Orbit" : "9:41"}<span>${icon("cellularbars", 17)}${icon("wifi", 17)}${icon("battery.100percent", 23)}</span></div>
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
  $("#layout").innerHTML = ["Overview", "Folded", "Unfolded", "Tabletop", "iPad", "Mac"]
    .map((x, i) =>
      btn(
        "layout:" + x,
        icon(
          [
            "rectangle.split.3x1",
            "iphone",
            "rectangle.split.2x1",
            "rectangle.split.1x2",
            "ipad",
            "macwindow",
          ][i],
          16,
        ) +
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
  const [w, h] = {
    iPad: [1208, 848],
    Mac: [1294, 846],
    Folded: [480, 692],
    Unfolded: [965, 683],
    Tabletop: [683, 965],
    Overview: [390, 823],
  }[layout];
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
  for (const [j, d] of devices.entries()) {
    if (layout !== "Overview" && focus !== j) continue;
    if (d.screen === "Conversation") account().unread.delete(d.id);
    if (["Group chat", "Group access"].includes(d.screen)) account().unread.delete(d.group);
  }
  $("#stage").innerHTML = devices
    .map((d, j) => (layout === "Overview" || focus === j ? device(d, j) : ""))
    .join("");
  size();
  $$(".device").forEach((el) => {
    const j = el.dataset.j,
      d = devices[j];
    el.orbitState = d;
    for (const receipt of el.querySelectorAll(".receipt")) {
      const id = receipt.closest(".pane").dataset.screen === "Group chat" ? d.group : d.id;
      receipt.message = account().messages[id][receipt.dataset.index];
    }
    el.querySelectorAll(".scroll").forEach((v) => {
      const name = v.closest("[data-screen]")?.dataset.screen || d.screen;
      v.dataset.position =
        name + (["Profile", "Conversation"].includes(name) ? d.id : name === "Group chat" ? d.group : "");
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
              ? "group:" + d.group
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
  if (push) d.stack.push([d.screen, d.id, d.group]);
  if (s === "Stranger") {
    s = "Profile";
    d.id = 2;
  }
  if (s === "Chats" && !threads().includes(d.id)) d.id = threads()[0] ?? 0;
  if (s === "Activity") d.id = account().emoji ?? 0;
  d.screen = s;
  d.expanded = false;
  d.modal = "";
  d.reset = true;
  d.edit = null;
  delete d.original;
  d.temp = user().temp;
  if (s === "Activity") account().seen = true;
  delete d.member;
  delete d.deleting;
}
function changeUser(index) {
  devices.forEach(consume);
  stopSharing();
  showAccount(index);
}
function showAccount(index) {
  current = index;
  devices = ["People", "My profiles", "Chats"].map(state);
  focus = 1;
}
function stopSharing() {
  sharing = false;
  pending().clear();
  for (const messages of Object.values(account().messages)) {
    for (const m of messages) if (m[3] === "Sending…") m[3] = "Not delivered";
  }
  for (const device of devices) {
    if (device.modal === "emoji") device.modal = "";
    if (device.modal === "sendingReport") device.modal = "failedReport";
    if (device.modal === "waiting") device.modal = "successor";
  }
}
let nextGroup = 2;
function openNewGroup(d, group) {
  d.group = "group" + nextGroup++;
  account().groups[d.group] = group;
  account().messages[d.group] = [];
}
function endConnection(i) {
  const a = account();
  a.connected.delete(i);
  a.incoming.delete(i);
  pending().delete(i);
  a.unread.delete(i);
  for (const m of a.messages[i] || []) if (m[3] === "Sending…") m[3] = "Not delivered";
  for (const device of devices) {
    delete device.drafts[i];
    if (device.id === i) device.modal = "";
  }
}
function deleteProfile() {
  devices.forEach(consume);
  stopSharing();
  profiles.splice(current, 1);
  accounts.splice(current, 1);
  if (profiles.length) showAccount(0);
  else walkthrough();
}
function continueDeletion(d) {
  const remaining = Object.keys(account().groups).find((key) => lastAdmin(account().groups[key]));
  if (!remaining) return deleteProfile();
  d.deleting = true;
  d.group = remaining;
  d.modal = "successor";
}
function leaveGroup(key) {
  const a = account();
  delete a.groups[key];
  delete a.messages[key];
  a.unread.delete(key);
  for (const device of devices) {
    delete device.drafts[key];
    if (device.group !== key) continue;
    device.group = Object.keys(a.groups)[0];
    if (["Group chat", "Group access", "Edit group"].includes(device.screen)) go(device, "Chats", false);
    device.modal = "";
  }
}
// A simulated reply belongs only to the visible request in this profile and group.
function afterReply(d, modal, complete) {
  const owner = account(),
    group = groupFor(d),
    request = {};
  d.request = request;
  d.modal = modal;
  setTimeout(() => {
    if (
      !devices.includes(d) ||
      account() !== owner ||
      groupFor(d) !== group ||
      d.request !== request ||
      d.modal !== modal
    )
      return;
    complete();
    render();
  }, 1400);
}
function confirmAction(d, action) {
  const i = action === "block" ? (d.member ?? d.id) : d.id,
    a = account(),
    g = groupFor(d);
  d.modal = "";
  if (action === "deleteProfile") return continueDeletion(d);
  if (action === "leave" || action === "deleteGroup") {
    if (!g) return;
    if (action === "leave" && lastAdmin(g)) {
      d.modal = "successor";
      return;
    }
    if (action === "deleteGroup" && (!lastAdmin(g) || successors(d.group).length)) return;
    leaveGroup(d.group);
    if (d.deleting) continueDeletion(d);
  } else if (["ban", "kick", "promote"].includes(action)) {
    if (!g || g.member || (action === "kick" && g.access !== "Private")) return;
    const id = d.member;
    if (action === "promote") {
      const member = members(g).find((m) => m.id === id);
      if (member) member.admin = true;
    } else {
      g.members = members(g).filter((m) => m.id !== id);
      if (action === "ban") {
        bans(g).add(id);
        if (g.report?.person === id) delete g.report;
        if (id === 2) g.applicant = false;
      }
    }
    for (const device of devices) {
      if (device.group === d.group && device.member === id) {
        device.modal = "";
        delete device.member;
      }
    }
    if (d.fromMembers && g.access === "Private") d.modal = "members";
  } else if (action === "deleteChat") {
    if (!a.ended.delete(i)) return;
    delete a.messages[i];
    a.unread.delete(i);
    go(d, "Chats", false);
  } else {
    endConnection(i);
    if (action === "end") a.ended.add(i);
    else a.ended.delete(i);
    if (action === "remove") {
      delete a.messages[i];
      a.saved.delete(i);
      a.mutual?.delete(i);
      (a.removed ??= new Set()).add(i);
    }
    if (action === "block") {
      blocked().add(i);
      a.peers = a.peers.filter((id) => id !== i);
      if (a.emoji === i) delete a.emoji;
      for (const device of devices) if (device.member === i) device.modal = "";
      for (const group of Object.values(a.groups)) {
        if (i === 2) group.applicant = false;
      }
    }
    if (action !== "end") go(d, "People", false);
  }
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
  const acc = account(),
    i = d.id,
    g = groupFor(d);
  switch (a) {
    case "lock":
      go(d, "Locked", false);
      break;
    case "unlock":
      go(d, "People", false);
      break;
    case "restore":
      bluetooth = true;
      denied = false;
      go(d, "People", false);
      break;
    case "connect":
    case "saveBoth":
      if (!livePeer(i) || acc.connected.has(i) !== (a === "saveBoth")) return;
      pending().set(i, a === "connect" ? "Connect" : "Save profiles");
      note = "Request sent";
      break;
    case "approve":
    case "decline": {
      const id = +v,
        type = acc.incoming.get(id);
      if (!type) return;
      if (a === "approve") {
        if (!livePeer(id)) return toast(j, "Unavailable offline");
        if (type === "Connect") {
          acc.ended.delete(id);
          acc.connected.add(id);
          note = "Connected · You can now chat";
        } else if (acc.connected.has(id)) {
          if (!acc.saved.has(id)) acc.saved.set(id, null);
          (acc.mutual ??= new Set()).add(id);
          note = "Both profiles saved";
        }
      } else note = "Request declined";
      acc.incoming.delete(id);
      break;
    }
    case "saveOne":
      if (!livePeer(i) || !canSave(i)) return;
      acc.saved.set(i, null);
      note = "Saved to People Met";
      break;
    case "unblock":
      blocked().delete(+v);
      acc.peers.push(+v);
      break;
    case "place":
      d.place = acc.saved.get(i) || "";
      d.modal = "place";
      break;
    case "savePlace":
      if (meetingAllowed(i) && acc.saved.has(i)) acc.saved.set(i, d.place.trim());
      d.modal = "";
      break;
    case "author":
    case "member":
      d.fromMembers = d.modal === "members";
      d.member = +v;
      d.reason = "";
      d.modal = "member";
      break;

    case "sendReport": {
      if (!reportReasons.includes(d.reason) || !g) return;
      const admins = eligibleAdmins(g, d.member);
      afterReply(d, "sendingReport", () => {
        d.modal = admins.some((m) => eligibleAdmins(g, d.member).includes(m)) ? "sentReport" : "failedReport";
        delete d.reason;
      });
      break;
    }
    case "reviewBan":
    case "dismiss": {
      const target = acc.groups[v];
      if (!target || !visibleReport(target)) return;
      if (a === "dismiss") delete target.report;
      else {
        d.group = v;
        d.member = target.report.person;
        d.fromMembers = false;
        d.modal = "ban";
      }
      break;
    }
    case "lift":
      if (g && !g.member) bans(g).delete(+v);
      break;
    case "leave":
      d.deleting = false;
      d.modal = lastAdmin(g) ? "successor" : "leave";
      break;
    case "transfer": {
      const candidate = successors(d.group).find((m) => m.id === +v);
      if (!candidate || !lastAdmin(g)) return;
      d.member = candidate.id;
      afterReply(d, "waiting", () => {
        if (!livePeer(candidate.id) || !members(g).includes(candidate)) {
          d.modal = "successor";
          return;
        }
        candidate.admin = true;
        leaveGroup(d.group);
        if (d.deleting) continueDeletion(d);
      });
      break;
    }
    case "deleteAnyway":
      if (d.deleting) deleteProfile();
      break;
    case "confirmAction":
      confirmAction(d, v);
      break;
    case "group":
    case "access":
      go(d, a === "group" ? "Group chat" : "Group access");
      d.group = v;
      break;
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
      denied = !bluetooth;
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
      const [s, i, group] = d.stack.pop() || [parent[d.screen] || "People", d.id];
      go(d, s, false);
      d.id = i;
      if (acc.groups[group]) d.group = group;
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
      delete d.deleting;
      delete d.reason;
      delete d.candidate;
      delete d.member;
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
      if (!livePeer(d.id)) note = "Unavailable offline";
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
    case "retry":
    case "send": {
      const group =
        ["Group chat", "Group access"].includes(d.screen) || (d.screen === "Chats" && !threads().length);
      const id = group ? d.group : i;
      if (!sharing || !bluetooth || !(group ? g : livePeer(i) && acc.connected.has(i))) return;
      const list = (acc.messages[id] ??= []);
      let m;
      if (a === "retry") {
        m = list[+v];
        if (m?.[3] !== "Not delivered") return;
      } else {
        const msg = d.drafts[id]?.trim();
        if (!msg) return toast(j, "Enter a message");
        m = [true, msg, d.temp];
        list.push(m);
        d.drafts[id] = "";
        d.temp = user().temp;
      }
      m[3] = "Sending…";
      d.bottom = true;
      setTimeout(() => {
        if (account() !== acc || !list.includes(m) || m[3] !== "Sending…") return;
        m[3] = sharing && bluetooth ? (group ? "Sent" : "Delivered") : "Not delivered";
        for (const receipt of document.querySelectorAll(".receipt")) {
          if (receipt.message === m) receipt.textContent = m[3];
        }
      }, 1200);
      break;
    }
    case "camera":
      delete d.candidate;
      d.modal = "camera";
      break;
    case "photo":
      d.candidate = {
        photo: v === "camera" ? 3 : v === "sunset" ? sunset : +v,
        camera: v === "camera",
        photoStyle: "Original",
      };
      d.modal = "reviewPhoto";
      break;
    case "stylePhoto":
      d.candidate.photoStyle = v;
      break;
    case "usePhoto":
      d.edit.photo = d.candidate.photo;
      d.edit.photoStyle = d.candidate.photoStyle;
      delete d.candidate;
      delete d.member;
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
      d.edit.access = v;
      break;
    case "saveGroup":
    case "create": {
      const g = d.edit;
      if (!g.name.trim() || !g.access) return toast(j, "Enter a name and choose access");
      if (g.access === "Private") delete g.description;
      if (g.access === "Public" || a === "saveGroup") delete g.requests;
      if (a === "saveGroup") {
        if (groupFor(d) !== d.original || d.original.member) return;
        Object.assign(d.original, g);
        d.stack.pop();
        go(d, "Group access", false);
      } else {
        openNewGroup(d, { ...g, members: [] });
        go(d, "Group chat", false);
      }
      break;
    }
    case "approveGroup":
    case "denyGroup": {
      const target = acc.groups[v];
      if (!target?.requests || target.member || target.resolved || bans(target).has(2)) return;
      target.resolved = a === "approveGroup" ? "Approved" : "Declined";
      if (a === "approveGroup") members(target).push({ id: 2, admin: false });
      break;
    }
    case "ask":
      note = "Access requested";
      d.modal = "";
      break;
    case "reviewGroup":
    case "scan":
      d.scanned = a === "scan";
      d.joining = nearbyGroups[d.scanned ? 1 : +v];
      d.modal = "confirm";
      break;
    case "accept": {
      if (d.joining.access === "Private" && !d.scanned) return;
      const source = nearbyGroups.indexOf(d.joining);
      d.group = Object.keys(acc.groups).find((key) => acc.groups[key].source === source);
      if (!d.group) openNewGroup(d, { ...d.joining, source });
      go(d, "Group chat");
      break;
    }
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
        d.stack.push(["Chats", d.id, d.group]);
        d.screen = el.closest(".pane").dataset.screen;
      }
      d.drafts[d.screen === "Conversation" ? d.id : d.group] = el.value;
      return;
    case "username":
    case "bio":
      if (key === "bio") d.edit.bio = bioMarkup(el);
      else d.edit.name = el.value;
      el.closest(".device").querySelector("[data-preview]").innerHTML =
        "<h2>" + (esc(d.edit.name) || "Your name") + "</h2><p>" + d.edit.bio + "</p>";
      return;
    case "name":
    case "description": {
      const value = groupText(el.value, key === "name" ? 160 : 240);
      if (value !== el.value) el.value = value;
      d.edit[key] = value;
      if (key === "description")
        el.closest("label").querySelector(".byteCount").textContent =
          utf8.encode(value).length + " / 240 bytes";
      return;
    }
    case "query":
      d.query = el.value;
      break;
    case "share":
      d.share = el.checked;
      return;
    case "reason":
      d.reason = el.value;
      break;
    case "place":
      d.place = el.value;
      return;
    case "temp":
      d.edit.temp = el.value === "Ephemeral";
      return;
    case "saving":
    case "permission":
      d.edit[key] = el.checked;
      return;
    case "requests":
      d.edit.requests = el.checked;
      return;
    case "allow":
      groupFor(d).requests = el.checked;
      break;
    case "notices":
      notices = el.checked;
      return;

    case "sharing":
      if (el.checked && bluetooth) sharing = true;
      else stopSharing();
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
    if (demoSession && !demoSession.profiles.length && profiles.length) demoSession = null;
    if (demoSession) {
      profiles.splice(0, profiles.length, ...demoSession.profiles);
      accounts.splice(0, accounts.length, ...demoSession.accounts);
      ({ current, sharing, bluetooth, notices, denied } = demoSession);
      if (!profiles.length) return walkthrough();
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
