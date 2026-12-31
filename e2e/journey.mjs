// node e2e/journey.mjs CDP, after `zig build ui daemon cli`: headless Chrome
// drives the UI against a daemon serving the mock provider, on a free port
// with a fresh database and the setup liton's Litonfile evaluates to, with a
// preset added. CDP is roc-signals's DevTools client (its
// tests/browser/cdp.mjs), which `zig build e2e` passes. CHROME names the
// browser (default `chromium` on PATH).
import assert from "node:assert/strict";
import { execFile, spawn } from "node:child_process";
import fs from "node:fs";
import net from "node:net";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const { launch } = await import(pathToFileURL(process.argv[2]).href);

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const port = await new Promise((resolve) => {
  const probe = net.createServer().listen(0, "127.0.0.1", () => {
    const { port } = probe.address();
    probe.close(() => resolve(port));
  });
});
let check = "the daemon answers";
const fail = (error) => {
  console.log(`FAIL ${check}: ${String(error?.message ?? error).split("\n")[0]}`);
  process.exit(1);
};
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "liton-e2e-"));
process.on("exit", () => fs.rmSync(scratch, { recursive: true, force: true }));
// liton's setup as `liton setup` evaluates its Litonfile, with a preset of its own.
check = "liton setup evaluates liton's Litonfile";
await new Promise((resolve) => execFile(path.join(repo, "zig-out/bin/liton"), ["setup", path.join(repo, "Litonfile.roc")], { cwd: scratch }, (error, _, stderr) => (error ? fail(stderr) : resolve())));
const setup = JSON.parse(fs.readFileSync(path.join(scratch, "liton.setup.json"), "utf8"));
const changes_only = { name: "Changes only", snapshot: { version: 4, shell: "Tiling", collapsed: [], hidden: [], theme: "", grid: { columns: [1], rows: [1], tiles: [{ id: "tile-1", left: 0, top: 0, right: 1, bottom: 1, active: "pane-1", panes: [{ id: "pane-1", widget: "changes", pinned: "", options: [] }] }] } } };
fs.writeFileSync(path.join(scratch, "liton.setup.json"), JSON.stringify({ ...setup, presets: [...setup.presets, changes_only] }));
check = "the daemon answers";
const daemon = spawn(path.join(repo, "zig-out/bin/liton-daemon"), {
  cwd: repo,
  stdio: ["ignore", "ignore", "inherit"],
  env: { ...process.env, PASEO_PASSWORD: "", LITON_HOST: "127.0.0.1", LITON_PORT: String(port), LITON_DB: path.join(scratch, "liton.db"), LITON_UI: path.join(repo, "zig-out/www"), LITON_SETUP: path.join(scratch, "liton.setup.json") },
});
process.on("exit", () => {
  if (daemon.exitCode === null && daemon.signalCode === null) daemon.kill("SIGKILL");
});
for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(signal, () => process.exit(1));
daemon.on("error", fail);
daemon.on("exit", (code) => fail(`the daemon exited with ${code}`));
const until = async (what, test, timeout = 10000) => {
  for (const start = Date.now(); ; await new Promise((r) => setTimeout(r, 50))) {
    if (await test().catch(() => false)) return;
    if (Date.now() - start > timeout) throw new Error(`timed out after ${timeout} ms waiting for ${what}`);
  }
};

try {
  const base = `http://127.0.0.1:${port}`;
  await until("the manifest", async () => (await fetch(`${base}/liton/v1/manifest`)).ok);

  // A laptop's window, not headless Chrome's small default, in which a drawer is too short to show a file.
  const browser = await launch({ executablePath: process.env.CHROME || "chromium", args: ["--window-size=1280,800"] });
  const page = await browser.newPage();
  await page.goto(`${base}/`);
  // Whether an element matching `selector` in the pane named `pane` contains `text`.
  const has = (pane, selector, text = "") =>
    page.evaluate(
      (pane, selector, text) => [...document.querySelectorAll(`section[aria-label="${pane}"] ${selector}`)].some((e) => e.textContent.includes(text)),
      pane, selector, text,
    );
  const see = (pane, selector, text, timeout) => until(`${pane}: ${selector} "${text ?? ""}"`, () => has(pane, selector, text), timeout);
  const click = async (pane, selector, text) => {
    await see(pane, selector, text);
    const target = await page.evaluateHandle(
      (pane, selector, text) => [...document.querySelectorAll(`section[aria-label="${pane}"] ${selector}`)].find((e) => e.textContent.includes(text)),
      pane, selector, text,
    );
    await target.click();
  };
  // Whether the main area's workspace has a tab titled `title`, showing `dot` as its status if given; and a click on it.
  const tab = (title, dot = "") =>
    until(`a tab ${title} ${dot}`, () => page.evaluate((title, dot) => [...document.querySelectorAll(".workspace-tab")].some((t) => t.textContent.includes(title) && (!dot || !!t.querySelector(`.status-dot.${dot}`))), title, dot));
  const pick_tab = async (title) => {
    await tab(title);
    await (await page.evaluateHandle((title) => [...document.querySelectorAll('.workspace-tab button[role="tab"]')].find((b) => b.textContent.includes(title)), title)).click();
  };
  const step = async (name, run) => {
    check = name;
    await run();
  };

  await step("the three preset panes render, with Capabilities left to Settings", async () => {
    for (const pane of ["Workspaces", "Chat", "Changes"]) await see(pane, ".pane-header .menu-toggle");
    await until("no Capabilities pane", async () => !(await page.evaluate(() => !!document.querySelector('section[aria-label="Capabilities"]'))));
  });
  await step("the mock's workspaces appear in Workspaces by status, and their seeded sessions as tabs of the one picked", async () => {
    await see("Workspaces", ".tree-group button", "Needs input");
    // fix-auth holds one session, which stands in its place with its branch.
    await see("Workspaces", ".tree-workspace button", "main");
    await see("Workspaces", ".tree-session .second-line", "fix-auth");
    // titled by its summary's goal, from its first message.
    await see("Workspaces", ".tree-session button", "Logging in sends me back to /login.");
    await click("Workspaces", ".tree-workspace button", "main");
    for (const title of ["Find the flaky CI test", "Scratch"]) await tab(title);
  });
  await step("the flaky CI session is waiting for you", () => tab("Find the flaky CI test", "waiting"));
  await step("the Inbox preset counts it as waiting on you, the title counts it, and opening an unread item reads it", async () => {
    await page.click(".settings-toggle");
    await click("Settings", "button", "Inbox preset");
    await see("Inbox", ".inbox-counter", "waiting on you");
    await see("Inbox", ".inbox-item", "Find the flaky CI test");
    await until("the title count", () => page.evaluate(() => document.title === "(1) liton"));
    // Unread until opened, then read at once.
    await click("Settings", ".settings-close", "Back");
    await see("Inbox", ".inbox-item.unread .row-title");
    const title = await page.evaluate(() => document.querySelector(".inbox-item.unread .row-title").textContent);
    await click("Inbox", ".inbox-item.unread .row-title", title);
    const read = () => page.evaluate((title) => [...document.querySelectorAll(".inbox-item .row-title")].some((b) => b.textContent === title && !b.closest(".inbox-item").classList.contains("unread")), title);
    await until(`${title} read`, read);
    // And still, once the daemon took it and a poll or two followed.
    await new Promise((r) => setTimeout(r, 2500));
    assert.ok(await read(), `${title} read after polls`);
    // The left drawer, the rooms', is collapsed: Settings is in the main area's header.
    await page.click(".slot-main .settings-toggle");
    await click("Settings", "button", "Developer preset");
    await click("Settings", ".settings-close", "Back");
  });
  await step("the preset picker offers the setup's own preset, which loads its layout", async () => {
    await page.click(".settings-toggle");
    await click("Settings", "button", "Changes only preset");
    await until("only Changes", () => page.evaluate(() => [...document.querySelectorAll("section.pane")].map((s) => s.getAttribute("aria-label")).join() === "Changes"));
    await click("Settings", "button", "Developer preset");
    await click("Settings", ".settings-close", "Back");
  });
  await step("clicking a workspace, then its tab of the session that needs you, shows it in Chat, and the workspace's git in Changes", async () => {
    await click("Workspaces", ".tree-workspace button", "main");
    await pick_tab("Find the flaky CI test");
    await see("Chat", ".pane-header .pane-title", "Find the flaky CI test");
    await see("Changes", ".git-status", "main");
    await see("Changes", ".missing", "Working tree clean");
  });
  await step("focusing the login fix shows its summary, its reply as Markdown, its changed file in Changes, and picking it shows a hunk", async () => {
    await click("Workspaces", ".tree-session button", "Logging in sends me back to /login.");
    await see("Chat", ".session-summary .summary-line.done", "The redirect target is hard-coded to /login.");
    await see("Changes", ".git-status", "fix-auth");
    await click("Changes", '.git-file button[aria-label="src/Auth.roc"]', "Auth.roc");
    await see("Changes", ".hunk-header", "@@ -40,3 +40,3 @@");
    await see("Changes", ".code-row .added", "redirect_to = request.came_from");
    await see("Chat", ".markdown .code", "/login");
    await see("Chat", ".md-code .tok-comment", "# src/Auth.roc");
    await see("Chat", ".md-item", "Logging in now returns you where you were.");
  });
  await step("a comment on lines of the file opened from Changes is a draft until Send review sends it to the agent, which replies", async () => {
    await click("Changes", ".diff-path button", "Open in Files");
    await see("Files", ".file-path", "src/Auth.roc");
    await see("Files", ".code-row", "Session.start(redirect_to)");
    await click("Files", ".code-row .number", "2");
    await click("Files", ".code-row .number", "3");
    await see("Files", ".composer-title", "Comment on src/Auth.roc:2-3");
    await page.keyboard.type("Fall back to `/` without a page to return to?");
    await click("Files", ".comment-actions button", "Comment");
    await see("Files", '.comment [data-testid="comment-state"]', "draft");
    await see("Files", '[data-testid="review-summary"]', "1 draft");
    await click("Files", ".review-panel button", "Send review");
    await see("Files", '.comment [data-testid="comment-state"]', "sent in round 1");
    await see("Chat", ".entry.user", "src/Auth.roc:2-3");
    await see("Chat", ".entry.user", "Fall back to");
    await see("Chat", ".markdown", "Looking into it", 8000);
    await see("Files", '[data-testid="review-summary"]', "1 round sent");
  });
  await step("selecting it shows its failed tool card and the permission prompt", async () => {
    await click("Workspaces", ".tree-workspace button", "main");
    await pick_tab("Find the flaky CI test");
    await see("Chat", ".pane-header .pane-title", "Find the flaky CI test");
    await see("Chat", '.tool-card.failed [data-testid="tool-state"]', "failed");
    await see("Chat", ".tool-card.failed .tool-output", "FAIL (expected 3, got 2)");
    await see("Chat", "div.permission", "Allow edit: Sort entries by sequence in tests/timeline.roc?");
    await see("Chat", '.pane-header [data-testid="session-status"]', "waiting for you");
  });
  await step("Allow clears the prompt", async () => {
    await click("Chat", "div.permission button", "Allow");
    await until("the prompt to clear", async () => !(await has("Chat", "div.permission")));
  });
  await step("a message sent to Scratch with Enter appears, and leaves the composer empty and focused", async () => {
    await pick_tab("Scratch");
    await see("Chat", ".pane-header .pane-title", "Scratch");
    const composer = 'section[aria-label="Chat"] textarea[aria-label="Message"]';
    await (await page.$(composer)).type("Find the TODOs");
    await page.keyboard.press("Enter");
    await see("Chat", ".entry.user", "Find the TODOs");
    const typed = () => page.evaluate((composer) => document.activeElement === document.querySelector(composer) && document.querySelector(composer).value, composer);
    await until("an empty, focused composer", async () => (await typed()) === "");
    await page.keyboard.type("Next");
    await until("only the new text in the composer", async () => (await typed()) === "Next");
  });
  await step("its tool card runs, then is done", async () => {
    await see("Chat", '.tool-card.running [data-testid="tool-state"]', "running", 8000);
    await see("Chat", '.tool-card.done [data-testid="tool-state"]', "done", 8000);
    await see("Chat", ".tool-card.done .tool-output", "TODO handle the empty case");
  });
  await step("a new permission prompt asks to edit", () => see("Chat", "div.permission", "Allow edit: Edit src/Main.roc to handle the empty case?", 8000));
  await step("Stop ends the turn: the prompt goes, and the agent says it stopped", async () => {
    // The round button stops only once nothing is typed; with "Next" in the composer it sends.
    for (const _ of "Next") await page.keyboard.press("Backspace");
    await click("Chat", '.composer button[aria-label="Stop"]', "");
    await see("Chat", ".markdown", "Stopped.", 8000);
    await until("the prompt to clear", async () => !(await has("Chat", "div.permission")));
    await see("Chat", '.pane-header [data-testid="session-status"]', "idle");
  });
  await step("a reply linking a file of the workspace shows it, to open and download from liton; a link to none stays text", async () => {
    const composer = 'section[aria-label="Chat"] textarea[aria-label="Message"]';
    await (await page.$(composer)).type("Share the deck");
    await page.keyboard.press("Enter");
    await see("Chat", '[data-testid="linked-file"]', "deck.html", 8000);
    await see("Chat", ".markdown", "old one");
    assert.ok(!(await has("Chat", '[data-testid="linked-file"]', "old-deck.html")));
    const href = (name) => page.evaluate((name) => document.querySelector(`section[aria-label="Chat"] a[aria-label="${name}"]`)?.getAttribute("href"), name);
    assert.equal(await href("Open deck.html"), "/liton/v1/workspace-files/notes/assets%2Fdeck.html?open");
    const opened = await page.evaluate(async (address) => (await fetch(address)).text(), await href("Open deck.html"));
    assert.ok(opened.includes("The login redirect, fixed"));
    assert.equal(await href("Download deck.html"), "/liton/v1/workspace-files/notes/assets%2Fdeck.html");
  });
  await step("New agent in a workspace shows it starting at once as its tab, then running", async () => {
    // The row may start and run within one poll, so watch for it starting.
    await page.evaluate(() => {
      window.sawStarting = false;
      const starting = () => [...document.querySelectorAll(".workspace-tab")].some((t) => t.textContent.includes("Write the docs") && !!t.querySelector(".status-dot.starting"));
      new MutationObserver(() => { window.sawStarting ||= starting(); }).observe(document.body, { subtree: true, childList: true, characterData: true });
    });
    await page.click('section[aria-label="Workspaces"] button[aria-label="New agent beside Logging in sends me back to /login."]');
    await see("Workspaces", ".create-form", "New agent in fix-auth");
    await (await page.$('section[aria-label="Workspaces"] input[aria-label="First prompt"]')).type("Write the docs");
    await click("Workspaces", ".create-form button", "Start");
    await until("the new agent starting", () => page.evaluate(() => window.sawStarting));
    await see("Chat", ".pane-header .pane-title", "Write the docs");
    await until("the new agent running", () => page.evaluate(() =>
      [...document.querySelectorAll(".workspace-tab")].some((t) => t.textContent.includes("Write the docs") && !!t.querySelector(".status-dot.running"))), 8000);
    await see("Chat", '.pane-header [data-testid="session-status"]', "running");
  });
  await step("dragging the Files tab onto the chat moves it to the main area, and dragging it back returns it", async () => {
    const centre = (selector) => page.evaluate((selector) => {
      const box = document.querySelector(selector).getBoundingClientRect();
      return { x: box.x + box.width / 2, y: box.y + box.height / 2 };
    }, selector);
    const mouse = (type, { x, y }) => page.send("Input.dispatchMouseEvent", { type, x, y, button: "left", buttons: type === "mouseReleased" ? 0 : 1, clickCount: 1 });
    const drag = async (from, to) => {
      const start = await centre(from), end = await centre(to);
      await mouse("mouseMoved", start);
      await mouse("mousePressed", start);
      for (let step = 1; step <= 8; step++) await mouse("mouseMoved", { x: start.x + (end.x - start.x) * step / 8, y: start.y + (end.y - start.y) * step / 8 });
      await until(`a drop target over ${to}`, () => page.evaluate(() => !!document.querySelector(".tile.drop-into")));
      await mouse("mouseReleased", end);
    };
    const tabs = (slot) => page.evaluate((slot) => [...document.querySelectorAll(`[data-testid="slot-${slot}"] .tab-select`)].map((b) => b.textContent).join(), slot);
    await drag('[data-testid="slot-right"] .tab-select.widget-files', 'section[aria-label="Chat"]');
    await until("Files in the main area", async () => (await tabs("main")).endsWith("Files") && !(await tabs("right")).includes("Files"));
    await until("no drop target left", () => page.evaluate(() => !document.querySelector(".drop-into, .dragged")));
    await drag('[data-testid="slot-main"] .tab-select.widget-files', '[data-testid="slot-right"]');
    await until("Files back in the right drawer", async () => (await tabs("right")).includes("Files") && !(await tabs("main")).includes("Files"));
  });
  await step("a long thread scrolls in the Thread pane, opened at its latest reply", async () => {
    const long = Array.from({ length: 80 }, (_, line) => `Line ${line + 1} of a long answer.`).join("\n\n");
    const reply = (text) => fetch(`${base}/liton/v1/call`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ capability: "rooms.v1", request: { Send: { room_id: "general", text, place: { Reply: { root: "general-1", parent: "general-1" } }, mentions: [] } } }) }).then((r) => r.json());
    for (const text of [long, "The last reply."]) assert.ok((await reply(text)).Ok?.Sent);
    await page.click(".settings-toggle");
    await click("Settings", "button", "Rooms preset");
    await click("Settings", ".settings-close", "Back");
    await until("#general listed", () => page.evaluate(() => [...document.querySelectorAll(".room-name")].some((b) => b.textContent.includes("general"))), 10000);
    await page.evaluate(() => [...document.querySelectorAll(".room-name")].find((b) => b.textContent.includes("general")).click());
    await until("the thread's replies", () => page.evaluate(() => !!document.querySelector('[data-testid="room-replies"]')));
    await page.evaluate(() => document.querySelector('[data-testid="room-replies"]').click());
    await see("Thread", ".room-message", "The last reply.");
    // The thread's timeline fits its pane and scrolls, at its latest reply.
    const fits = () => page.evaluate(() => {
      const pane = document.querySelector('section[aria-label="Thread"]'), scroll = pane.querySelector(".timeline-scroll");
      const last = [...scroll.querySelectorAll(".room-message")].at(-1);
      return scroll.scrollHeight > scroll.clientHeight + 100 && scroll.getBoundingClientRect().bottom <= pane.getBoundingClientRect().bottom + 1 && last.getBoundingClientRect().bottom <= scroll.getBoundingClientRect().bottom + 1;
    });
    await until("the thread scrolling within its pane", fits);
    await page.click(".settings-toggle");
    await click("Settings", "button", "Developer preset");
    await click("Settings", ".settings-close", "Back");
  });
  await step("Report a problem with liton, from the connection menu, files a ticket in the Feedback project with the context the page attaches", async () => {
    const call = async (request) => (await (await fetch(`${base}/liton/v1/call`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ capability: "tickets.v1", request }) })).json()).Ok;
    await call({ CreateProject: { name: "Feedback", prefix: "FB" } });
    await page.click('[data-testid="connection"]');
    await (await page.evaluateHandle(() => [...document.querySelectorAll("button")].find((b) => b.textContent === "Report a problem with liton"))).click();
    const dialog = 'section[aria-label="Report a problem"]';
    await until("the browser attached", () => page.evaluate((dialog) => document.querySelector(dialog)?.textContent.includes("Browser"), dialog));
    await (await page.$(`${dialog} input[aria-label="What went wrong"]`)).type("Search never finishes");
    await (await page.$(`${dialog} button[type="submit"]`)).click();
    await until("the ticket filed", () => page.evaluate((dialog) => document.querySelector(dialog)?.textContent.includes("Filed as FB-1"), dialog));
    const filed = (await call({ ListTickets: { sources: [], kinds: [], assignee: "Anyone", label: "", text: "FB-1" } })).Listed.tickets[0];
    const { body } = (await call({ GetTicket: { ticket_id: filed.id } })).Ticket;
    assert.equal(filed.title, "Search never finishes");
    for (const item of ["**liton:**", "**Where:**", "**Browser:** Mozilla/"]) assert.ok(body.includes(item), `${item} in ${body}`);
    await (await page.evaluateHandle((dialog) => [...document.querySelectorAll(`${dialog} button`)].find((b) => b.textContent === "Close"), dialog)).click();
  });
  await step("on a phone, the Workbench opens on the chat, and the strip scrolls to the workspaces", async () => {
    await page.send("Emulation.setDeviceMetricsOverride", { width: 390, height: 800, deviceScaleFactor: 1, mobile: true });
    await page.goto(`${base}/`);
    const in_view = (pane) => page.evaluate((pane) => {
      const left = document.querySelector(`section[aria-label="${pane}"]`)?.getBoundingClientRect().left ?? -1;
      return left >= 0 && left < 20;
    }, pane);
    await until("the chat panel in view", () => in_view("Chat"));
    await page.click('[data-testid="show-left"]');
    await until("the workspaces panel in view", () => in_view("Workspaces"));
  });
  await step("the page threw no errors", async () => {
    if (page.errors.length) throw new Error(page.errors.join("; "));
  });
  await browser.close();
  console.log("ok   e2e journey: panes, workspaces and new agents, sessions, the inbox, a setup's preset, changes, files and a review sent to the agent, permission prompts and tool cards against the mock daemon");
  process.exit(0);
} catch (error) {
  fail(error);
}
