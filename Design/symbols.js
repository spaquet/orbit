// Web-only sketches. Use Image(systemName:) with the dictionary key on iOS.
const paths = {
  ipad: "M5 2h14q2 0 2 2v16q0 2-2 2H5q-2 0-2-2V4q0-2 2-2Zm5 17h4",
  macwindow: "M3 4h18q1 0 1 1v14q0 1-1 1H3q-1 0-1-1V5q0-1 1-1Zm-1 5h20M5 6.5h.1m2.4 0h.1m2.4 0h.1",
  "arrow.up.left.and.arrow.down.right": "M4 11V4h7M4 4l6 6m10 3v7h-7m7 0-6-6",
  "rectangle.split.1x2": "M4 3h16q2 0 2 2v14q0 2-2 2H4q-2 0-2-2V5q0-2 2-2ZM2 12h20",
  bold: "M6 3h7a4.5 4.5 0 0 1 0 9H6Zm0 9h8a4.5 4.5 0 0 1 0 9H6ZM8 3v18",
  italic: "M10 3h9M5 21h9M15 3 9 21",
  "sun.max":
    "M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5 M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0",
  moon: "M20.5 15A9 9 0 0 1 9 3.5 9 9 0 1 0 20.5 15Z",
  "circle.lefthalf.filled": "M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M12 3v18M10 4v16M8 5v14M6 6v12M4 9v6",
  "rectangle.split.3x1": "M4 4h16q2 0 2 2v12q0 2-2 2H4q-2 0-2-2V6q0-2 2-2ZM9 4v16m6-16v16",
  iphone: "M8 2h8q2 0 2 2v16q0 2-2 2H8q-2 0-2-2V4q0-2 2-2Zm3 2h2m-3 16h4",
  "rectangle.split.2x1": "M4 4h16q2 0 2 2v12q0 2-2 2H4q-2 0-2-2V6q0-2 2-2ZM12 4v16",
  "chevron.down": "M5 9l7 7 7-7",
  "chevron.left": "M15 4l-8 8 8 8",
  "chevron.right": "M9 5l7 7-7 7",
  "person.2":
    "M13 8a3.5 3.5 0 1 1-7 0 3.5 3.5 0 1 1 7 0ZM2 19c0-7 15-7 15 0q0 1-1 1H3q-1 0-1-1Zm14-14c4 0 4 6 0 6m2 3q4 1 4 5h-2",
  "person.crop.circle":
    "M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0ZM15 9a3 3 0 1 1-6 0 3 3 0 1 1 6 0ZM5 19c1-6 13-6 14 0",
  "person.badge.plus": "M13 8a4 4 0 1 1-8 0 4 4 0 1 1 8 0ZM2 20q0-6 7-6 4 0 5 2M19 11v8m-4-4h8",
  "bubble.left": "M21 11c0 5-5 8-10 8l-6 3 1-5C-2 12 2 3 12 3q9 0 9 8Z",
  "bubble.left.and.bubble.right": "M16 10c0 4-4 6-8 6l-5 2 1-4C-1 9 3 4 9 4q7 0 7 6Zm3 0q6 3 1 8l1 3-5-2h-4",
  bell: "M4 17c5-6 0-12 8-13 8 1 3 7 8 13ZM10 20q2 3 4 0M12 4V2",
  "dot.radiowaves.left.and.right":
    "M5 4Q-2 12 5 20M8 7q-5 5 0 10m8-10q5 5 0 10m3-13q7 8 0 16M14 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0",
  "antenna.radiowaves.left.and.right":
    "M5 3Q-1 10 5 17M8 6q-4 4 0 8m8-8q4 4 0 8m3-11q6 7 0 14M14 10a2 2 0 1 1-4 0 2 2 0 1 1 4 0M12 12v10",
  magnifyingglass: "M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0Zm-2 5 6 6",
  "face.smiling": "M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0ZM9 9v1m6-1v1m-7 4q4 6 8 0",
  ellipsis: "M5 12h.1M12 12h.1M19 12h.1",
  checkmark: "M4 12l5 6L20 5",
  plus: "M12 4v16M4 12h16",
  pencil: "M3 21l1-5L17 3q1-1 2 0l2 2q1 1 0 2L8 20ZM14 6l4 4",
  xmark: "M5 5l14 14M5 19 19 5",
  "arrow.up": "M12 21V4M5 11l7-7 7 7",
  "arrow.right": "M3 12h17m-7-7 7 7-7 7",
  "arrow.triangle.2.circlepath": "M3 10q2-9 11-7 5 1 6 6m-5 0h6V3M21 14Q19 23 10 21q-5-1-6-6m5 0H3v6",
  lock: "M6 10h12q2 0 2 2v8q0 1-2 1H6q-2 0-2-2v-7q0-2 2-2ZM8 10V7a4 4 0 0 1 8 0v3m-4 5v2",
  "lock.open": "M5 10h13q2 0 2 2v8H3v-8q0-2 2-2ZM13 10V7a4 4 0 0 1 8 0",
  "eye.slash": "M3 3l18 18M9 6q7-3 13 6l-3 4m-4 2Q7 21 2 12l3-4m4 2q-1 6 5 5",
  timer: "M20 13a8 8 0 1 1-16 0 8 8 0 1 1 16 0ZM12 13l3-4M10 2h4m-2 0v3m6 2 2-2",
  "info.circle": "M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0ZM12 11v6m-1 0h2m-2-6h1m0-4v.25",
  "mappin.and.ellipse": "M12 16V8m3-3a3 3 0 1 1-6 0 3 3 0 1 1 6 0ZM7 13c-9 1-6 8 5 8s14-7 5-8",
  calendar:
    "M5 5h14q2 0 2 2v12q0 2-2 2H5q-2 0-2-2V7q0-2 2-2ZM3 10h18M8 3v4m8-4v4M8 14h1m3 0h1m3 0h1m-9 3h1m3 0h1",
  number: "M10 3 6 21M18 3l-4 18M4 9h17M3 15h17",
  "square.and.pencil": "M11 5H5q-2 0-2 2v12q0 2 2 2h12q2 0 2-2v-6M9 15l1-4 9-9 3 3-9 9Z",
  qrcode: "M3 3h7v7H3ZM14 3h7v7h-7ZM3 14h7v7H3Zm11 0h3v3h4m0-3v1m-7 3v3m4 0h3M6 6h1m10 0h1M6 17h1",
  photo:
    "M4 4h16q2 0 2 2v12q0 2-2 2H4q-2 0-2-2V6q0-2 2-2ZM2 17l6-6 5 5 3-3 6 6M17 9a1 1 0 1 1-2 0 1 1 0 1 1 2 0",
  cellularbars: "M3 18v-2m6 2v-6m6 6V8m6 10V4",
  "battery.100percent": "M3 6h15q2 0 2 2v8q0 2-2 2H3q-2 0-2-2V8q0-2 2-2ZM23 11v2M4 9h13v6H4ZM4 12h13",
  wifi: "M2 8Q12 0 22 8M5 12q7-6 14 0m-11 4q4-4 8 0m-4 4v-.2",
};
function icon(name, size = 21) {
  return (
    '<svg class="sf" role="img" aria-label="' +
    name +
    '" data-sf-symbol="' +
    name +
    '" width="' +
    size +
    '" height="' +
    size +
    '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="' +
    (name === "ellipsis" ? 3.5 : 1.9) +
    '"><title>' +
    name +
    '</title><path d="' +
    paths[name] +
    '"/></svg>'
  );
}
