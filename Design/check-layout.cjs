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

async function checkGroups(page, theme) {
  await page.reload();
  await page.selectOption("#flow", "Groups");
  const click = async (...actions) => {
    for (const action of actions) await page.locator(`[data-act="${action}"]`).first().click();
  };
  await click("theme:" + theme, "layout:Folded");
  const name = page.locator('[data-key="name"]');
  const description = page.locator('[data-key="description"]');
  const image = (selector) =>
    page
      .locator(selector + " img")
      .first()
      .getAttribute("src");
  assert.equal(await image(".hero"), "assets/orbit.png");
  await name.fill("Night skies");
  await click("select:Public");
  await description.fill("a".repeat(237) + "🌙");
  assert.equal(await description.inputValue(), "a".repeat(237));
  await description.fill("Watch the stars 🌙");
  await click("photos", "library", "photo:sunset", "layout:Unfolded", "usePhoto");
  assert.equal(await description.inputValue(), "Watch the stars 🌙");
  await click("create");
  assert.equal(await image(".contact"), "assets/sunset.svg");
  assert.equal(await page.locator(".feed .groupDescription").innerText(), "Watch the stars 🌙");
  await click("go:Group access", "go:Edit group", "photos", "camera", "photo:camera", "usePhoto", "back");
  assert.equal(await image(".groupText.hero"), "assets/sunset.svg");
  await click("go:Edit group", "photos", "library", "photo:0", "usePhoto", "saveGroup", "layout:Tabletop");
  assert.equal(await image(".groupText.hero"), "assets/0.jpg");
  await click("layout:Folded");
  await page.locator(".caption select").selectOption("New group");
  await name.fill("Friends");
  await click("select:Public");
  await description.fill("Only public");
  await click("select:Private", "create", "go:Group access", "invite");
  assert.equal(await image(".sheet .hero"), "assets/orbit.png");
  assert.equal(await page.locator(".groupDescription").count(), 0);
  await click("close");
  await page.locator(".caption select").selectOption("Chats");
  await click("join");
  assert.equal(await page.locator(".sheet .groupDescription").count(), 1);
  await click("reviewGroup:0", "accept", "go:Group access");
  assert.equal(await page.locator('[data-act="go:Edit group"]').count(), 0);
  assert.match(await page.locator(".hero .groupDescription").innerText(), /sunset/);
}

async function checkFlows(page, theme) {
  await page.reload();
  const action = (key) => page.locator(`[data-act="${key}"]`).first();
  const click = async (...keys) => {
    for (const key of keys) await action(key).click();
  };
  const screen = (name) => page.selectOption(".caption select", name);
  const flow = (name) => page.selectOption("#flow", name);
  const field = (key) => page.locator(`[data-key="${key}"]`).first();
  await click("theme:" + theme, "layout:Folded");
  assert.equal(await page.locator(".newLabel").count(), 2);
  await click("filter:1", "filter:2");
  assert.equal(await action("person:2").count(), 0);
  await flow("Connections");
  assert.equal(await action("chat:2").count(), 0);
  await click("emoji", "react:👋", "connect");
  assert.match(await page.innerText(".pane"), /Request sent/);
  await click("saveOne", "back", "filter:2", "person:2", "place");
  await field("place").fill("Café");
  await click("layout:Unfolded", "layout:Folded", "savePlace");
  assert.match(await page.innerText(".pane"), /Café/);
  assert.equal(await action("chat:2").count(), 0);
  await screen("Activity");
  assert.match(await page.innerText(".pane"), /Sofia Park sent you/);
  await click("approve:3", "decline:1", "tab:People", "filter:2");
  assert.equal(await action("person:3").count(), 0);
  await click("tab:Chats");
  assert.equal(await page.locator(".row .badge").count(), 2);
  await click("new");
  assert.equal(await page.locator('.sheet [data-act="person:2"]').count(), 0);
  await click("person:1", "retry:0");
  assert.match(await page.innerText(".feed"), /Sending/);
  await page.getByText("Delivered", { exact: true }).first().waitFor();
  await click("saveBoth", "person:1");
  assert.match(await page.innerText(".pane"), /Request sent/);
  await click(
    "about",
    "block",
    "confirmAction:block",
    "tab:My profiles",
    "blocked",
    "unblock:1",
    "close",
    "go:Edit profile",
  );
  await field("temp").selectOption("Ephemeral");
  await click(
    "photos",
    "library",
    "photo:1",
    "stylePhoto:Enhanced",
    "stylePhoto:Background",
    "usePhoto",
    "save",
    "tab:Chats",
    "group:group1",
  );
  assert.match(await action("mode").innerText(), /Ephemeral/);
  await click("go:Group access", "groupPrivacy");
  assert.match(await page.innerText(".sheet"), /24 hours after they were sent/);
  await click("close", "members");
  assert.equal(await action("kick").count(), 0);
  await click(
    "leave",
    "confirmAction:leave",
    "group:group",
    "go:Group access",
    "members",
    "member:0",
    "promote",
    "confirmAction:promote",
    "member:0",
    "kick",
    "confirmAction:kick",
  );
  assert.equal(await action("member:0").count(), 0);
  await flow("App lock");
  await screen("Set a passcode");
  await click("passcode", "lock", "unlock");
  await flow("Privacy");
  assert.equal(await page.locator(".pane,.dock").count(), 0);
  await screen("Recording");
  assert.match(await page.innerText(".cover"), /Content hidden/);
  await flow("Bluetooth");
  await click("settings", "restore");
  await flow("Onboarding");
  await click("next", "prompt:bluetooth", "decide:no", "prompt:notices", "decide:no", "next");
  assert.ok(await field("permission").isChecked());
  assert.ok(await field("saving").isChecked());
  assert.equal(await field("temp").inputValue(), "Standard");
  await field("username").fill("Hello");
  await click("finish", "settings", "restore");
  await page.reload();
  await click(
    "theme:" + theme,
    "layout:Folded",
    "tab:Activity",
    "approve:1",
    "decline:3",
    "tab:People",
    "filter:2",
    "person:1",
  );
  assert.equal(await action("place").count(), 0);
  await click("about", "end", "confirmAction:end");
  assert.equal(await action("chat:1").count(), 0);
  await click("about", "remove", "confirmAction:remove");
  assert.equal(await action("person:1").count(), 0);
  await click("tab:My profiles", "go:Edit profile", "deleteProfile", "confirmAction:deleteProfile");
  assert.equal(await action("switch:1").count(), 0);
  await click("tab:Chats");
  assert.equal(await action("group:group").count(), 0);
}

async function run() {
  const browser = await chromium.launch({ channel: process.env.CHROME_CHANNEL });
  try {
    const page = await browser.newPage({ viewport: { width: 1440, height: 1000 }, deviceScaleFactor: 2 });
    const errors = [];
    page.on("pageerror", (error) => errors.push(error.message));
    await page.goto(pathToFileURL(join(__dirname, "index.html")).href);
    await page.locator(".caption select").first().selectOption("Profile");
    for (const theme of ["Light", "Dark"]) {
      await page.click('[data-act="theme:' + theme + '"]');
      for (const mode of ["Overview", "Folded", "Unfolded", "Tabletop"]) {
        await page.click('[data-act="layout:' + mode + '"]');
        await checkProfile(page, theme + " " + mode);
      }
    }
    page.setDefaultTimeout(4000);
    for (const theme of ["Light", "Dark"]) await checkGroups(page, theme);
    for (const theme of ["Light", "Dark"]) await checkFlows(page, theme);
    assert.deepEqual(errors, []);
    console.log("Profile layouts, group and interaction flows passed in both appearances");
  } finally {
    await browser.close();
  }
}
run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
