const { test } = require("node:test");
const assert = require("node:assert/strict");
const { fixture } = require("./activities-browser-helper.cjs");
async function raw(page, key) { return page.evaluate(key => JSON.parse(localStorage.getItem(key)), key); }
async function manager(page, nav) {
  await nav("Lịch"); await page.getByRole("button", { name: "Điều chỉnh lịch", exact: true }).click();
  return page.getByRole("region", { name: "Điều chỉnh lịch" });
}

test("paused redo, early finish and stopped session link Today, chooser, history and day logs", async t => {
  const { page, nav, start, advance, key } = await fixture(t);
  await start("QA Reading"); await advance(40);
  await page.getByRole("button", { name: "Tạm dừng", exact: true }).click();
  await nav("Hôm nay");
  const reading = page.locator(".timeline-item").filter({ hasText: "QA Reading" });
  await reading.getByText("Tạm dừng", { exact: true }).waitFor();
  await start("QA Reading");
  page.once("dialog", d => d.accept());
  await page.getByRole("button", { name: "Xong sớm", exact: true }).click();
  await page.getByRole("heading", { name: "Đã hoàn thành", exact: true }).waitFor();
  let records = await raw(page, key);
  assert.equal(Object.values(records.docs.sessions).length, 1);
  let logs = Object.values(records.docs.dayLogs).filter(row => !row.deleted);
  assert.equal(logs.length, 1); assert.equal(logs[0].source, "TIMER_DONE"); assert.equal(logs[0].task_id, 101);
  await nav("Hôm nay"); await reading.getByText("✓ Đã hoàn thành", { exact: true }).waitFor();
  await nav("Tập trung");
  assert.match(await page.getByLabel("Hoạt động", { exact: true }).innerText(), /QA Reading · ✓ Đã hoàn thành/);
  await nav("Hôm nay"); await start("QA Reading"); await advance(20);
  await page.getByRole("button", { name: "Dừng sớm", exact: true }).click();
  await page.getByRole("dialog").getByRole("button", { name: "Lưu và kết thúc phiên" }).click();
  await page.getByRole("heading", { name: "Đã hoàn thành", exact: true }).waitFor();
  records = await raw(page, key);
  logs = Object.values(records.docs.dayLogs).filter(row => !row.deleted);
  assert.equal(logs.length, 2); assert(logs.some(row => row.source === "TIMER" && row.end_minute != null));
  await page.getByRole("button", { name: "☰ Thêm", exact: true }).click(); await page.locator(".more-menu").getByRole("button", { name: /Nhật ký ngày/ }).click(); await page.getByRole("heading", { name: "Thực tế của con", exact: true }).waitFor();
  assert((await page.locator("main").innerText()).includes("QA Reading"));
});

test("today-only focus records actual time and result without adding a weekly item", async t => {
  const { page, nav, advance, key } = await fixture(t);
  await nav("Lịch"); await page.getByRole("button", { name: "+ Thêm hoạt động", exact: true }).click();
  const dialog = page.getByRole("dialog", { name: "Hoạt động", exact: true });
  await dialog.getByLabel("Áp dụng cho").selectOption("today");
  await dialog.getByLabel("Tên hoạt động", { exact: true }).fill("QA Build spaceship today");
  await dialog.getByRole("button", { name: "Bắt đầu hôm nay", exact: true }).click();
  await page.getByRole("heading", { name: "QA Build spaceship today", exact: true }).waitFor();
  await advance(32);
  await page.getByRole("button", { name: "Dừng sớm", exact: true }).click();
  await page.getByRole("dialog").getByRole("button", { name: "Lưu và kết thúc phiên" }).click();
  await page.getByRole("heading", { name: "Đã hoàn thành", exact: true }).waitFor();
  const records = await raw(page, key);
  const log = Object.values(records.docs.dayLogs).find(row => row.name === "QA Build spaceship today");
  assert(log); assert.equal(log.task_id, null); assert.equal(log.source, "TIMER"); assert.notEqual(log.end_minute, null);
  assert.equal(Object.values(records.docs.tasks).length, 2); assert.equal(Object.values(records.docs.routines).length, 0);
  assert.equal(Object.values(records.docs.sessions)[0].taskTitle, log.name);
  await page.getByRole("button", { name: "☰ Thêm", exact: true }).click(); await page.locator(".more-menu").getByRole("button", { name: /Nhật ký ngày/ }).click(); await page.getByRole("heading", { name: "Thực tế của con", exact: true }).waitFor();
  assert((await page.locator("main").innerText()).includes(log.name));
});

test("delete asks scope, cancellation keeps item, storage failure retains editor and Undo restores ID", async t => {
  const { page, nav, key } = await fixture(t);
  const region = await manager(page, nav);
  await region.getByRole("button", { name: /QA Reading/ }).first().click();
  const dialog = page.getByRole("dialog", { name: "Hoạt động", exact: true });
  await dialog.getByRole("button", { name: "Xoá hoạt động", exact: true }).click();
  assert.equal((await raw(page, key)).docs.tasks[101].deleted, false);
  await dialog.getByRole("button", { name: "Huỷ", exact: true }).click();
  await region.getByRole("button", { name: /QA Reading/ }).first().click();
  await dialog.getByRole("button", { name: "Xoá hoạt động", exact: true }).click();
  await page.evaluate(key => {
    const original = Storage.prototype.setItem;
    window.__failDelete = true;
    Storage.prototype.setItem = function (name, value) {
      if (name === key && window.__failDelete) throw Error("QA disk full");
      return original.call(this, name, value);
    };
  }, key);
  const confirm = dialog.getByRole("button", { name: /Xác nhận xoá.*khỏi lịch mọi tuần/ });
  await confirm.click();
  await dialog.getByRole("alert").waitFor();
  assert.equal(await dialog.getByLabel("Tên hoạt động", { exact: true }).inputValue(), "QA Reading");
  assert.equal((await raw(page, key)).docs.tasks[101].deleted, false);
  await page.evaluate(() => { window.__failDelete = false; });
  await dialog.getByLabel("Tên hoạt động", { exact: true }).fill("Unsaved draft name");
  await confirm.click(); await dialog.waitFor({ state: "detached" });
  assert.equal((await raw(page, key)).docs.tasks[101].deleted, true);
  await page.getByRole("button", { name: "Hoàn tác xoá", exact: true }).click();
  await page.waitForFunction(key => JSON.parse(localStorage.getItem(key)).docs.tasks[101].deleted === false, key);
  assert.equal((await raw(page, key)).docs.tasks[101].id, 101);
  assert.equal((await raw(page, key)).docs.tasks[101].name, "QA Reading", "Undo restores the saved record, not unsaved edits");
});
