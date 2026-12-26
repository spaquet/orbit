// Run with Node and Playwright. The prototype itself needs no dependencies.
const { chromium } = require("playwright");
const { pathToFileURL } = require("node:url");
const { join } = require("node:path");
const assert = require("node:assert/strict");

async function checkProfile(page, mode) {
  const profile = page.locator('[data-screen="Profile"]').first();
  const errors = await profile.evaluate((pane) => {
    const errors = [];
    const bounds = (el) => el.getBoundingClientRect();
    const scroll = bounds(pane.querySelector(".scroll"));
    const photo = bounds(pane.querySelector(".profileHead img"));
    if (photo.top < scroll.top + 4 || photo.bottom > scroll.bottom) errors.push("Portrait clipped");
    const actions = pane.querySelectorAll(".heroBtns button");
    for (const button of actions) {
      const box = bounds(button);
      if (
        box.top < scroll.top ||
        box.bottom > scroll.bottom ||
        box.left < scroll.left ||
        box.right > scroll.right
      )
        errors.push("Action clipped: " + button.textContent);
      if (button.scrollWidth > button.clientWidth || button.offsetHeight < 44)
        errors.push("Action label or target size: " + button.textContent);
    }
    const device = pane.closest(".display");
    const tabs = device.querySelector(".workspace .dock");
    if (tabs && (bounds(tabs).top < bounds(pane).bottom || bounds(tabs).bottom > bounds(device).bottom - 8))
      errors.push("Bottom tabs overlap the pane or home indicator");
    return errors;
  });
  assert.deepEqual(errors, [], mode);
  // Test actual paint. A decorative overlay can cover a button without affecting hit tests.
  const button = profile.locator(".heroBtns .cta");
  const png = await button.screenshot();
  const filled = await button.evaluate(async (el, data) => {
    const img = new Image();
    img.src = "data:image/png;base64," + data;
    await img.decode();
    const canvas = document.createElement("canvas");
    canvas.width = img.width;
    canvas.height = img.height;
    const ctx = canvas.getContext("2d");
    ctx.drawImage(img, 0, 0);
    const rgb = getComputedStyle(el).backgroundColor.match(/\d+/g).map(Number);
    return [3, img.height - 4].every((y) => {
      const pixel = ctx.getImageData(Math.floor(img.width / 2), y, 1, 1).data;
      return rgb.every((color, i) => Math.abs(pixel[i] - color) < 4);
    });
  }, png.toString("base64"));
  assert.ok(filled, mode + " Message button lost its top or bottom edge");
}

async function run() {
  const browser = await chromium.launch({ channel: process.env.CHROME_CHANNEL });
  try {
    const page = await browser.newPage({ viewport: { width: 1440, height: 1000 }, deviceScaleFactor: 2 });
    await page.goto(pathToFileURL(join(__dirname, "index.html")).href);
    await page.locator(".caption select").first().selectOption("Profile");
    for (const theme of ["Light", "Dark"]) {
      await page.click('[data-act="theme:' + theme + '"]');
      for (const mode of ["Overview", "Folded", "Unfolded", "Tabletop"]) {
        await page.click('[data-act="layout:' + mode + '"]');
        await checkProfile(page, theme + " " + mode);
      }
    }
    console.log("Profile layouts passed in both appearances");
  } finally {
    await browser.close();
  }
}
run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
