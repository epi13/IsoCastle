import { expect, test } from "@playwright/test";
import { writeFile } from "node:fs/promises";

const KEY_G = 71;
const KEY_V = 86;

async function snapshot(page) {
  return page.evaluate(() => structuredClone(window.IsoCastleTest ?? {}));
}

async function waitForScreen(page, screen) {
  await expect.poll(async () => (await snapshot(page)).screen).toBe(screen);
}

async function waitForStorage(page) {
  await expect.poll(async () => {
    const state = await snapshot(page);
    return Boolean(state.storage_requested && state.storage_requested === state.storage_committed);
  }).toBe(true);
}

async function quickSaveAndFlush(page, bodyId) {
  const before = (await snapshot(page)).storage_requested || 0;
  await page.keyboard.press("F8");
  await expect.poll(async () => (await snapshot(page)).storage_requested || 0).toBe(before + 1);
  expect((await snapshot(page)).save_ok).toBe(true);
  await waitForStorage(page);
  // Assert the last write actually reached IndexedDB before the page is
  // closed; a prior successful save is not evidence of the latest write.
  const armor = await page.evaluate(() => new Promise((resolve, reject) => {
    const dbRequest = indexedDB.open("/userfs");
    dbRequest.onerror = () => reject(dbRequest.error);
    dbRequest.onsuccess = () => {
      const db = dbRequest.result;
      const tx = db.transaction("FILE_DATA", "readonly");
      const cursorRequest = tx.objectStore("FILE_DATA").openCursor();
      tx.oncomplete = () => db.close();
      cursorRequest.onerror = () => reject(cursorRequest.error);
      cursorRequest.onsuccess = () => {
        const cursor = cursorRequest.result;
        if (!cursor) { reject(new Error("No committed quick save in browser storage")); return; }
        if (!String(cursor.key).endsWith("/saves/slot_0.json")) { cursor.continue(); return; }
        try {
          const save = JSON.parse(new TextDecoder().decode(cursor.value.contents));
          resolve(save.equipment.body?.id ?? null);
        } catch (error) { reject(error); }
      };
    };
  }));
  expect(armor).toBe(bodyId);
}

async function capture(page, testInfo, name) {
  await page.screenshot({ path: testInfo.outputPath(`${name}.png`) });
}

async function openSettings(page) {
  await page.mouse.click(300, 490);
  await waitForScreen(page, "settings");
}

async function scrollSettingsToBottom(page) {
  await page.mouse.move(700, 590);
  await page.mouse.wheel(0, 1600);
  await page.waitForTimeout(150);
}

async function openInputEditor(page) {
  await scrollSettingsToBottom(page);
  await page.mouse.click(620, 579);
  await waitForScreen(page, "input_remapping");
}

async function startNewJourney(page, testInfo, scale = 1) {
  await page.mouse.click(300 * scale, 304 * scale);
  await waitForScreen(page, "intro");
  await page.mouse.click(640 * scale, 540 * scale);
  await waitForScreen(page, "character_creation");
  await capture(page, testInfo, "character-creation");
  await page.mouse.click(452 * scale, 640 * scale);
  await waitForScreen(page, "gameplay");
}

async function returnFromInputEditor(page) {
  await page.mouse.click(510, 674);
  await waitForScreen(page, "settings");
}

test("Web export supports persistence, remapping, gameplay, and inventory dragging", async ({ page, browser }, testInfo) => {
  const consoleMessages = [];
  const consoleErrors = [];
  const pageErrors = [];
  const failedRequests = [];
  const assetResponses = { wasm: null, pck: null };
  const packs = [];
  const successfulEngineAssets = new Set();

  page.on("console", (message) => {
    const record = { type: message.type(), text: message.text() };
    consoleMessages.push(record);
    if (message.type() === "error") consoleErrors.push(record);
  });
  page.on("pageerror", (error) => pageErrors.push(error.message));
  page.on("requestfailed", (request) => {
    failedRequests.push({ url: request.url(), failure: request.failure()?.errorText ?? "unknown" });
  });
  page.on("response", (response) => {
    if (response.ok() && /\/index\.(wasm|pck)$/.test(response.url())) {
      successfulEngineAssets.add(response.url());
    }
    if (response.url().endsWith(".wasm")) assetResponses.wasm = { status: response.status(), type: response.headers()["content-type"] };
    if (response.url().endsWith(".pck")) {
      assetResponses.pck = { status: response.status(), type: response.headers()["content-type"] };
      packs.push({ ...assetResponses.pck, url: response.url() });
    }
  });

  const response = await page.goto("./", { waitUntil: "domcontentloaded" });
  expect(response?.status()).toBe(200);
  await expect(page).toHaveTitle(/IsoCastle/);
  await waitForScreen(page, "title");
  expect(packs).toHaveLength(1);
  await expect(page.locator("#loader")).toHaveCount(0);
  await expect(page.locator("canvas")).toHaveCount(1);
  await expect(page.locator("canvas")).toBeVisible();
  await capture(page, testInfo, "title");
  await expect.poll(() => assetResponses.wasm?.status).toBe(200);
  await expect.poll(() => assetResponses.pck?.status).toBe(200);
  expect(assetResponses.wasm?.type).toContain("application/wasm");
  expect(assetResponses.pck?.type).toContain("application/octet-stream");

  await openSettings(page);
  await page.mouse.click(485, 143);
  await expect.poll(async () => Number((await snapshot(page)).setting_master_volume)).toBeLessThanOrEqual(0.05);
  await page.mouse.click(850, 143);
  await page.mouse.click(600, 178);
  await page.mouse.click(650, 248);
  const changedSettings = await snapshot(page);
  expect(changedSettings.setting_master_volume).toBeGreaterThan(0.7);
  expect(changedSettings.setting_music_volume).toBeGreaterThan(0.15);
  expect(changedSettings.setting_music_volume).toBeLessThan(0.4);
  expect(changedSettings.setting_effects_volume).toBeGreaterThan(0.3);
  expect(changedSettings.setting_effects_volume).toBeLessThan(0.55);

  await openInputEditor(page);
  await capture(page, testInfo, "input-remapping");
  await page.mouse.click(338, 580);
  await page.keyboard.press("g");
  await expect.poll(async () => (await snapshot(page)).bindings.search[0].physical_keycode).toBe(KEY_G);
  await returnFromInputEditor(page);
  await expect.poll(async () => Boolean((await snapshot(page)).settings_save_ok)).toBe(true);
  await waitForStorage(page);

  await page.reload({ waitUntil: "domcontentloaded" });
  await waitForScreen(page, "title");
  expect(packs).toHaveLength(2);
  const persistedSettings = await snapshot(page);
  expect(persistedSettings.bindings.search[0].physical_keycode).toBe(KEY_G);
  expect(persistedSettings.setting_music_volume).toBeCloseTo(changedSettings.setting_music_volume, 1);
  expect(persistedSettings.setting_effects_volume).toBeCloseTo(changedSettings.setting_effects_volume, 1);

  await startNewJourney(page, testInfo);
  await expect.poll(async () => Boolean((await snapshot(page)).audio_requested)).toBe(true);
  await expect.poll(async () => Boolean((await snapshot(page)).user_interaction)).toBe(true);
  await capture(page, testInfo, "gameplay");
  const turnBeforeSearch = Number((await snapshot(page)).turn);
  await page.keyboard.press("g");
  await expect.poll(async () => Number((await snapshot(page)).turn)).toBe(turnBeforeSearch + 1);

  await quickSaveAndFlush(page, null);
  await expect.poll(async () => Boolean((await snapshot(page)).storage_persistent)).toBe(true);
  await page.reload({ waitUntil: "domcontentloaded" });
  await waitForScreen(page, "title");
  expect(packs).toHaveLength(3);
  expect((await snapshot(page)).has_save).toBe(true);

  await openSettings(page);
  await openInputEditor(page);
  await page.mouse.click(552, 580);
  await expect.poll(async () => (await snapshot(page)).bindings.search[0].physical_keycode).toBe(KEY_V);
  await returnFromInputEditor(page);
  await scrollSettingsToBottom(page);
  await page.mouse.click(620, 637);
  await waitForScreen(page, "title");
  await expect.poll(async () => (await snapshot(page)).bindings.search[0].physical_keycode).toBe(KEY_V);
  await waitForStorage(page);

  await page.mouse.click(300, 366);
  await waitForScreen(page, "gameplay");
  await page.keyboard.press("i");
  await waitForScreen(page, "inventory");
  const inventoryBefore = await snapshot(page);
  const totalUnits = inventoryBefore.inventory_units + inventoryBefore.equipment_units;
  expect(inventoryBefore.inventory).toContain("armor_wool_undertunic:1");
  expect(inventoryBefore.equipment.body).toBeUndefined();

  // The compact inventory layout has a two-column equipment grid.
  // Drag from the center of carried slot 1 to the Body slot in row 3.
  await page.mouse.move(223, 216);
  await page.mouse.down();
  await page.mouse.move(682, 377, { steps: 18 });
  await capture(page, testInfo, "inventory-drag-and-drop");
  await page.mouse.up();
  await expect.poll(async () => (await snapshot(page)).equipment.body).toBe("armor_wool_undertunic");
  const inventoryAfter = await snapshot(page);
  expect(inventoryAfter.inventory_units + inventoryAfter.equipment_units).toBe(totalUnits);
  expect(inventoryAfter.inventory).not.toContain("armor_wool_undertunic:1");

  await page.keyboard.press("Escape");
  await waitForScreen(page, "gameplay");
  const scrollBefore = await page.evaluate(() => window.scrollY);
  await page.keyboard.press("ArrowUp");
  await page.keyboard.press("Space");
  expect(await page.evaluate(() => window.scrollY)).toBe(scrollBefore);
  await page.mouse.click(100, 100, { button: "right" });
  await expect.poll(async () => (await snapshot(page)).screen).toBe("gameplay");

  await quickSaveAndFlush(page, "armor_wool_undertunic");
  await page.reload({ waitUntil: "domcontentloaded" });
  await waitForScreen(page, "title");
  expect(packs).toHaveLength(4);
  await page.mouse.click(300, 366);
  await waitForScreen(page, "gameplay");
  await expect.poll(async () => (await snapshot(page)).equipment.body).toBe("armor_wool_undertunic");
  await page.evaluate(() => document.activeElement?.blur());
  await page.mouse.click(640, 360);
  await page.keyboard.press("i");
  await waitForScreen(page, "inventory");
  await page.keyboard.press("Escape");
  await waitForScreen(page, "gameplay");

  const fatalConsole = consoleErrors.filter(({ text }) => /fatal|uncaught|abort|exception|failed to start/i.test(text));
  const diagnosticPath = testInfo.outputPath("browser-diagnostics.json");
  await writeFile(diagnosticPath, JSON.stringify({
      browser: testInfo.project.name,
      version: browser.version(),
      assetResponses,
      packs,
      consoleMessages,
      consoleErrors,
      pageErrors,
      failedRequests,
    }, null, 2));
  await testInfo.attach("browser-diagnostics.json", { path: diagnosticPath, contentType: "application/json" });
  expect(pageErrors).toEqual([]);
  // Chromium can emit a duplicate cancellation for a consumed engine
  // stream while reloading. All boots above must reach game screens and
  // only exact engine URLs with a verified successful response may qualify.
  expect(packs.map(pack => pack.status)).toEqual([200, 200, 200, 200]);
  const engineAssetUrls = new Set(["./index.pck", "./index.wasm"].map(path =>
    new URL(path, page.url()).href
  ));
  const unexpected = failedRequests.filter(({ url, failure }) => !(
    testInfo.project.name === "chromium" && failure === "net::ERR_ABORTED" &&
    engineAssetUrls.has(url) && successfulEngineAssets.has(url)
  ));
  expect(unexpected).toEqual([]);
  expect(fatalConsole).toEqual([]);
});

test("New Journey and Continue are usable without scrolling at 800×450", async ({ page }, testInfo) => {
  const scale = 800 / 1280;
  await page.setViewportSize({ width: 800, height: 450 });
  await page.goto("./", { waitUntil: "domcontentloaded" });
  await waitForScreen(page, "title");
  await capture(page, testInfo, "compact-title");
  await startNewJourney(page, testInfo, scale);
  await expect.poll(async () => (await snapshot(page)).district).toBe("greywake");
  await page.keyboard.press("d");
  await expect.poll(async () => (await snapshot(page)).district_position).toEqual([15, 12]);
  await quickSaveAndFlush(page, null);
  await page.reload({ waitUntil: "domcontentloaded" });
  await waitForScreen(page, "title");
  expect((await snapshot(page)).has_save).toBe(true);
  await page.mouse.click(300 * scale, 366 * scale);
  await waitForScreen(page, "gameplay");
  expect((await snapshot(page)).district).toBe("greywake");
  expect((await snapshot(page)).district_position).toEqual([15, 12]);
  await capture(page, testInfo, "compact-continue");
});

test("the first landing has distinct named characters and optional conversations", async ({ page }, testInfo) => {
  const scriptErrors = [];
  page.on("pageerror", (error) => scriptErrors.push(error.message));
  page.on("console", (message) => {
    if (/SCRIPT ERROR|Parse Error|Failed loading resource/i.test(message.text())) scriptErrors.push(message.text());
  });
  await page.goto("./", { waitUntil: "domcontentloaded" });
  await waitForScreen(page, "title");
  await startNewJourney(page, testInfo);
  await expect.poll(async () => (await snapshot(page)).district).toBe("greywake");
  await capture(page, testInfo, "greywake-harbour");
  await page.keyboard.press("f");
  await waitForScreen(page, "resident");
  expect((await snapshot(page)).speaker).toBe("npc_edda_varn");
  await capture(page, testInfo, "greywake-inn");
  await page.keyboard.press("Escape");
  await waitForScreen(page, "gameplay");
  await page.keyboard.press("m");
  await waitForScreen(page, "chart");
  await capture(page, testInfo, "greywake-chart");
  await page.keyboard.press("Escape");
  await waitForScreen(page, "gameplay");
  for (let x = 15; x <= 18; ++x) {
    await page.keyboard.press("d");
    await expect.poll(async () => (await snapshot(page)).district_position).toEqual([x, 12]);
  }
  await page.keyboard.press("f");
  await expect.poll(async () => (await snapshot(page)).district).toBe("");
  expect((await snapshot(page)).floor).toBe(1);
  await capture(page, testInfo, "landing-cast-world");
  const turn = (await snapshot(page)).turn;
  await page.keyboard.press("f");
  await waitForScreen(page, "witness");
  expect((await snapshot(page)).speaker).toBe("npc_kerrit_bale");
  await capture(page, testInfo, "merchant-portrait");
  // Use real canvas input at the 1280×720 desktop layout.
  await page.mouse.click(620, 555);
  await waitForScreen(page, "landing_cast");
  await capture(page, testInfo, "landing-cast-menu");
  await page.mouse.click(620, 215);
  await waitForScreen(page, "visitor");
  expect((await snapshot(page)).speaker).toBe("npc_edda_varn");
  await capture(page, testInfo, "innkeeper-portrait");
  expect((await snapshot(page)).turn).toBe(turn);
  await page.keyboard.press("Escape");
  await waitForScreen(page, "gameplay");
  expect(scriptErrors).toEqual([]);
});
