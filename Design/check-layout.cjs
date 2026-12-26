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
    if (tabs) {
      const nav = bounds(tabs),
        content = bounds(pane),
        frame = bounds(device);
      if (
        device.closest(".ipad")
          ? nav.bottom > content.top
          : device.closest(".mac")
            ? nav.right > content.left
            : nav.top < content.bottom || nav.bottom > frame.bottom - 8
      )
        errors.push("Navigation overlaps the pane or home indicator");
    }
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
  await click("close");
  assert.equal(await action("members").count(), 0);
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
  await click(
    "tab:My profiles",
    "go:Edit profile",
    "deleteProfile",
    "confirmAction:deleteProfile",
    "deleteAnyway",
  );
  assert.equal(await action("switch:1").count(), 0);
  await click("tab:Chats");
  assert.equal(await action("group:group").count(), 0);
}

// Run the same transitions in each preview. Advance only the simulated peer replies.
async function checkModeration(page, theme, layout) {
  await page.reload();
  await page.evaluate(
    ({ theme, layout }) => {
      const check = (ok, message) => {
        if (!ok) throw Error(theme + " " + layout + " · " + message);
      };
      const find = (key, root = document) => root.querySelector('[data-act="' + key + '"]');
      const click = (...keys) => {
        for (const key of keys) {
          const button = find(key, document.querySelector(".sheet") || document);
          check(button && !button.disabled && !button.closest("[inert]"), "Unavailable " + key);
          button.click();
          for (const el of document.querySelectorAll(".display,.pane,.sheet,.feed,.composeArea")) {
            check(el.scrollWidth <= el.clientWidth + 2, key + " overflow in " + el.className);
          }
        }
      };
      const select = (selector, value) => {
        const el = document.querySelector(selector);
        el.value = value;
        el.dispatchEvent(new Event("change", { bubbles: true }));
      };
      const screen = (value) => select(".caption select", value);
      const has = (text) => document.querySelector(".display").innerText.includes(text);
      const sheet = (text) =>
        check(document.querySelector(".sheet")?.innerText.includes(text), "Missing " + text);
      click("theme:" + theme, "layout:" + layout);
      for (const option of [...document.querySelector(".caption select").options]) {
        screen(option.value);
        check(document.querySelector(".panes").innerText.length, option.value + " empty");
        for (const el of document.querySelectorAll(".pane,.display,.composeArea")) {
          check(el.scrollWidth <= el.clientWidth + 2, option.value + " overflow in " + el.className);
        }
      }
      screen("Chats");
      click("chat:1", "person:1", "about", "end");
      sheet("until its messages expire");
      click("confirmAction:end");
      screen("Chats");
      check(find("chat:1").innerText.includes("Connection ended"), "unsaved history missing");
      click("chat:1");
      check(has("See you on Sunday!") && !find("send") && !find("retry:0"), "read-only history");
      click("connect", "deleteChat");
      sheet("The other person's copy stays.");
      click("close", "deleteChat", "confirmAction:deleteChat");
      check(!find("chat:1"), "deleted thread");
      click("group:group1", "go:Group access");
      check(!find("members") && !find("banned") && find("leave"), "public member access");
      click("back", "author:0", "report");
      sheet("Only other admins");
      check(document.querySelectorAll('.sheet input[type="radio"]').length === 4, "report reasons");
      document.querySelector('.sheet input[value="Spam"]').click();
      click("sendReport");
      sheet("Sending");
    },
    { theme, layout },
  );
  const click = async (...keys) => {
    for (const key of keys) await page.locator(`[data-act="${key}"]`).first().click();
  };
  const screen = (name) => page.selectOption(".caption select", name);
  const sheet = async (text) => assert.match(await page.innerText(".sheet"), text);
  await page.clock.fastForward(1600);
  await sheet(/No admin is nearby/);
  await click("block", "close", "author:1", "report");
  await page.getByLabel("Harassment").check();
  await click("sendReport");
  await page.clock.fastForward(1600);
  await sheet(/Sent/);
  await click("close");
  await page.selectOption("#flow", "Moderation");
  await click("author:1");
  assert.equal(await page.locator('.sheet [data-act="kick"]').count(), 0);
  await click("ban");
  await sheet(/They can still read messages/);
  await click("confirmAction:ban", "go:Group access");
  assert.equal(await page.locator('[data-act="members"]').count(), 0);
  await click("banned");
  await sheet(/Theo Bennett/);
  await click("lift:1");
  await sheet(/No banned people/);
  await click("close", "leave", "deleteGroup");
  await sheet(/permanently deletes/);
  await click("close");
  await screen("Activity");
  await click("notifications");
  await sheet(/New group report/);
  await click("close", "reviewBan:group");
  assert.doesNotMatch(await page.innerText(".sheet"), /still read messages/);
  await click("close", "dismiss:group");
  assert.equal(await page.locator('[data-act="reviewBan:group"]').count(), 0);
  await screen("No longer in group");
  assert.match(await page.innerText(".display"), /You no longer have access to this group/);
  assert.equal(await page.locator(".composer").count(), 0);
  await click("go:Chats", "group:group", "go:Group access", "members", "member:1", "kick");
  await sheet(/ask to join again/);
  await click("close", "members", "leave", "transfer:1");
  await sheet(/once their phone confirms/);
  await page.clock.fastForward(1600);
  assert.equal(await page.locator('[data-act="group:group"]').count(), 0);
  await screen("Edit profile");
  await click("deleteProfile", "confirmAction:deleteProfile");
  await sheet(/Delete anyway/);
  await click("close");
}

async function checkProfileIsolation(page) {
  await page.reload();
  await page.selectOption("#flow", "Moderation");
  const click = async (index, ...keys) => {
    for (const key of keys) await page.locator(`[data-j="${index}"] [data-act="${key}"]`).first().click();
  };
  const select = (index, name) => page.locator(".caption select").nth(index).selectOption(name);
  await click(0, "author:1", "ban", "confirmAction:ban");
  await select(0, "Chats");
  await click(0, "group:group1", "author:1", "report");
  await page.getByLabel("Other", { exact: true }).check();
  await click(0, "sendReport");
  await select(2, "My profiles");
  await click(2, "switch:1");
  await page.clock.fastForward(1600);
  await select(0, "Activity");
  assert.doesNotMatch(
    await page.innerText("#stage"),
    /Photo Walks|City Prints|Trail Notes|Group report|Banned people|Sent/,
  );
  await click(1, "switch:0");
  await click(2, "group:publicWalk", "go:Group access", "banned");
  assert.match(await page.innerText(".sheet"), /Theo Bennett/);
  await select(0, "Activity");
  await click(0, "reviewBan:group", "confirmAction:ban");
  assert.equal(await page.locator('[data-act="reviewBan:group"]').count(), 0);
  await click(2, "lift:1", "close");
  await select(2, "Chats");
  await click(2, "group:group", "go:Group access", "banned");
  assert.match(await page.innerText(".sheet"), /Theo Bennett/);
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
      for (const mode of ["Overview", "Folded", "Unfolded", "Tabletop", "iPad", "Mac"]) {
        await page.click('[data-act="layout:' + mode + '"]');
        await checkProfile(page, theme + " " + mode);
      }
    }
    page.setDefaultTimeout(4000);
    for (const theme of ["Light", "Dark"]) await checkGroups(page, theme);
    for (const theme of ["Light", "Dark"]) await checkFlows(page, theme);
    await page.clock.install();
    await checkProfileIsolation(page);
    for (const theme of ["Light", "Dark"])
      for (const layout of ["Folded", "Unfolded", "Tabletop", "iPad", "Mac"])
        await checkModeration(page, theme, layout);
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
