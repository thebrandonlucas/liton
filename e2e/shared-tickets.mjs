// node e2e/shared-tickets.mjs CDP, after `zig build ui daemon cli`: a box from the
// Kai box example shares its Feedback project with another liton
// (docs/protocol.md, Federation). The owning daemon requires pairing and
// gives its role `vendor`, limited to Feedback, to an agent person, whose
// token the subscribing daemon polls it with; each on a free port with a
// fresh database.
import { execFile, spawn } from "node:child_process";
import assert from "node:assert/strict";
import fs from "node:fs";
import net from "node:net";
import os from "node:os";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

// CDP is roc-signals's DevTools client, which `zig build e2e` passes, to
// drive the subscriber's UI; CHROME names the browser.
const { launch } = await import(pathToFileURL(process.argv[2]).href);

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const freePort = () =>
  new Promise((resolve) => {
    const probe = net.createServer().listen(0, "127.0.0.1", () => {
      const { port } = probe.address();
      probe.close(() => resolve(port));
    });
  });
const [boxPort, homePort] = [await freePort(), await freePort()];
let check = "the daemons answer";
const fail = (error) => {
  console.log(`FAIL ${check}: ${String(error?.message ?? error).split("\n").slice(0, 8).join(" ")}`);
  process.exit(1);
};
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "liton-shared-tickets-"));
const started = [];
const start = (env) => {
  const child = spawn(path.join(repo, "zig-out/bin/liton-daemon"), { cwd: repo, stdio: ["ignore", "ignore", "pipe"], env: { ...process.env, PASEO_PASSWORD: "", LITON_HOST: "127.0.0.1", LITON_MOCK: "off", LITON_UI: path.join(scratch, "www"), ...env } });
  child.stderrText = "";
  child.stderr.on("data", (chunk) => (child.stderrText += chunk));
  child.on("error", fail);
  child.on("exit", (code) => fail(`a daemon exited with ${code}: ${child.stderrText}`));
  started.push(child);
  return child;
};
process.on("exit", () => {
  for (const child of started) if (child.exitCode === null && child.signalCode === null) child.kill("SIGKILL");
  fs.rmSync(scratch, { recursive: true, force: true });
});
const until = async (what, find, ms = 10000) => {
  for (const begin = Date.now(); ; await new Promise((r) => setTimeout(r, 100))) {
    const found = await find().catch(() => null);
    if (found) return found;
    if (Date.now() - begin > ms) throw new Error(`no ${what} after ${ms / 1000} s`);
  }
};
const step = async (name, run) => {
  check = name;
  await run();
};
// A client of the daemon at `port`, with `token` if given.
const client = (port, token) => {
  const post = async (what, body) => (await fetch(`http://127.0.0.1:${port}/liton/v1/${what}`, { method: "POST", headers: { "Content-Type": "application/json", ...(token && { Authorization: `Bearer ${token}` }) }, body: JSON.stringify(body) })).json();
  return {
    post,
    call: (capability, request) => post("call", { capability, request }),
    topic: async (capability, topic) => (await post("poll", { topics: [{ capability, topic, after: "" }] })).topics[0],
  };
};

// The box runs the Kai box example's setup, as `liton setup` evaluates it:
// it starts with a Feedback project and the role `vendor` limited to it.
fs.mkdirSync(path.join(scratch, "www"));
await new Promise((resolve) => execFile(path.join(repo, "zig-out/bin/liton"), ["setup", path.join(repo, "examples/litonfile-kai-box/Litonfile.roc")], { cwd: scratch }, (error, _, stderr) => (error ? fail(`liton setup: ${stderr}`) : resolve())));
fs.renameSync(path.join(scratch, "liton.setup.json"), path.join(scratch, "box.setup.json"));
const boxDatabase = path.join(scratch, "box.db");
start({ LITON_PORT: String(boxPort), LITON_DB: boxDatabase, LITON_SETUP: path.join(scratch, "box.setup.json"), LITON_AUTH: "required" });
await until("the box", () => fetch(`http://127.0.0.1:${boxPort}/ui/`).then(() => true));
const ticketsInterval = 2000;

try {
  const paired = await new Promise((resolve) => execFile(path.join(repo, "zig-out/bin/liton"), ["pair"], { env: { ...process.env, LITON_DB: boxDatabase } }, (_, stdout) => resolve(stdout.split("\n")[0])));
  const { token: ownerToken } = await (await fetch(`http://127.0.0.1:${boxPort}/liton/v1/pair`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ code: paired, name: "Owner's CLI", token: true }) })).json();
  const owner = client(boxPort, ownerToken);
  const made = async (request) => (await owner.call("tickets.v1", request)).Ok.Created;
  check = "a box from the Kai box example starts with its Feedback project and deck";
  const started = (await owner.topic("tickets.v1", "list")).events[0].Tickets.sources;
  assert.deepEqual(started.map((s) => s.name), ["Feedback"], "the box starts with the setup's Feedback project");
  const feedback = started[0];
  const office = await made({ CreateProject: { name: "Office", prefix: "OFF" } });
  const slow = await made({ CreateTicket: { source: feedback.id, title: "Search is slow", body: "", labels: [] } });
  assert.equal(slow.key, "FB-1");
  const manifest = await (await fetch(`http://127.0.0.1:${boxPort}/liton/v1/manifest`, { headers: { Authorization: `Bearer ${ownerToken}` } })).json();
  assert.ok(manifest.setup.deck.includes("Feedback"), "the box offers a Feedback deck");
  const rent = await made({ CreateTicket: { source: office.id, title: "Pay the rent", body: "", labels: [] } });
  const invited = (await owner.call("people.v1", { Invite: { name: "Builders' liton", role: "vendor", rooms: [], agent: true } })).Ok.Invited;
  const { person, token } = await (await fetch(`http://127.0.0.1:${boxPort}/liton/v1/invite`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ secret: invited.secret, token: true }) })).json();
  const vendor = client(boxPort, token);

  await step("a token whose role is limited to Feedback sees its tickets alone, and is refused the rest, noted in the audit", async () => {
    const listed = (await vendor.topic("tickets.v1", "list")).events[0].Tickets;
    assert.deepEqual(listed.sources.map((s) => s.name), ["Feedback"]);
    assert.deepEqual(listed.tickets.map((t) => t.key), ["FB-1"]);
    assert.equal((await vendor.topic("tickets.v1", `ticket/${rent.id}`)).error.code, "NotFound");
    for (const request of [{ GetTicket: { ticket_id: rent.id } }, { SetStatus: { ticket_id: rent.id, status_id: "done" } }, { CreateTicket: { source: office.id, title: "Mine now", body: "", labels: [] } }, { CreateProject: { name: "Ours", prefix: "" } }]) {
      assert.equal((await vendor.call("tickets.v1", request)).Err?.code, "Refused", JSON.stringify(request));
    }
    const audit = (await owner.topic("people.v1", "audit")).events[0].Audit;
    assert.deepEqual(audit.filter((a) => a.action === "tickets.refused").map((a) => a.subject), [rent.id, rent.id, office.id, "Ours"]);
  });

  start({ LITON_PORT: String(homePort), LITON_DB: path.join(scratch, "home.db"), LITON_PROVIDERS: `box=http://127.0.0.1:${boxPort}`, LITON_PROVIDER_TOKENS: `box=${token}`, LITON_PROVIDERS_INTERVAL_MS: "300", LITON_TICKETS_INTERVAL_MS: String(ticketsInterval), LITON_UI: path.join(repo, "zig-out/www") });
  const home = client(homePort);
  const shown = (listing) => listing.tickets.map((t) => t.key);
  await step("the subscriber shows the shared project and its tickets under the box's name", async () => {
    const listed = await until("the box's tickets", async () => {
      const got = (await home.topic("tickets.v1", "list")).events[0]?.Tickets;
      return got?.tickets.length && got;
    });
    assert.deepEqual(listed.sources.map((s) => [s.id, s.name, s.provider]), [[`box/${feedback.id}`, "Feedback", "box/tickets"]]);
    assert.deepEqual(shown(listed), ["box/FB-1"]);
    assert.equal(listed.tickets[0].id, `box/${slow.id}`);
  });
  let fresh;
  await step("creating, commenting and moving a ticket from the subscriber show on the box", async () => {
    fresh = (await home.call("tickets.v1", { CreateTicket: { source: `box/${feedback.id}`, title: "Export to CSV", body: "From the builders", labels: [] } })).Ok.Created;
    assert.equal(fresh.key, "box/FB-2");
    const theirs = fresh.id.replace(/^box\//, "");
    assert.deepEqual(await home.call("tickets.v1", { Comment: { ticket_id: fresh.id, body: "On it." } }), { Ok: "Accepted" });
    assert.deepEqual(await home.call("tickets.v1", { SetStatus: { ticket_id: fresh.id, status_id: "in_progress" } }), { Ok: "Accepted" });
    const onBox = (await owner.call("tickets.v1", { GetTicket: { ticket_id: theirs } })).Ok.Ticket;
    assert.equal(onBox.summary.key, "FB-2");
    assert.equal(onBox.summary.status.id, "in_progress");
    assert.deepEqual(onBox.comments.map((c) => [c.author.name, c.body]), [["Builders' liton", "On it."]]);
    const detail = await until("the new ticket's detail", async () => (await home.topic("tickets.v1", `ticket/${fresh.id}`)).events[0]?.Ticket);
    assert.equal(detail.comments.length, 1);
  });
  await step("the box's changes reach the subscriber within the tickets interval", async () => {
    await owner.call("tickets.v1", { EditTicket: { ticket_id: slow.id, title: "Search is slow on big boards", body: "", labels: [] } });
    const begin = Date.now();
    await until("the edit", async () => (await home.topic("tickets.v1", "list")).events[0].Tickets.tickets.some((t) => t.title === "Search is slow on big boards"), ticketsInterval * 3);
    assert.ok(Date.now() - begin <= ticketsInterval * 2 + 1000, `${Date.now() - begin} ms`);
  });
  await step("the subscriber keeps which repo a shared project is worked in itself", async () => {
    assert.deepEqual(await home.call("tickets.v1", { LinkRepo: { source: `box/${feedback.id}`, repo: "prj_local" } }), { Ok: "Accepted" });
    const listed = (await home.topic("tickets.v1", "list")).events[0].Tickets;
    assert.equal(listed.sources[0].repo, "prj_local");
    assert.ok(!("repo" in (await owner.topic("tickets.v1", "list")).events[0].Tickets.sources.find((s) => s.id === feedback.id)));
  });
  await step("calls from the subscriber on another project are refused by the box", async () => {
    assert.equal((await home.call("tickets.v1", { SetStatus: { ticket_id: `box/${rent.id}`, status_id: "done" } })).Err.code, "Refused");
    assert.equal((await owner.call("tickets.v1", { GetTicket: { ticket_id: rent.id } })).Ok.Ticket.summary.status.id, "todo");
  });
  // Real commits of this checkout, which the subscriber's git, in its
  // working directory, tells apart: the fix, a commit before it and the
  // checkout's own, which has it.
  const commit = (ref) => new Promise((resolve) => execFile("git", ["-C", repo, "rev-parse", ref], (_, stdout) => resolve(stdout.trim())));
  const [before, fix, after] = [await commit("HEAD~2"), await commit("HEAD~1"), await commit("HEAD")];
  const runs = (commit) => fs.writeFileSync(path.join(scratch, "www/version.json"), JSON.stringify({ version: "0.3.0", commit }));
  let triaged, browser, page, picked, opened;
  const onBox = async (id) => (await owner.call("tickets.v1", { GetTicket: { ticket_id: id } })).Ok.Ticket;
  // The subscriber tells the box as its clients poll it, as this does.
  const told = (id, status, said) => until(`${status} on the box, saying "${said}"`, async () => { await home.topic("tickets.v1", "triage"); const t = await onBox(id); return t.summary.status.id === status && t.comments.some((c) => c.body.includes(said)); }, ticketsInterval * 4);
  await step("File in turns a box's ticket into one of the subscriber's own, which tells it", async () => {
    runs(before);
    const lit = (await home.call("tickets.v1", { CreateProject: { name: "liton", prefix: "LIT" } })).Ok.Created;
    // Through the subscriber's UI: its Board, the box's ticket, File in.
    browser = await launch({ executablePath: process.env.CHROME || "chromium", args: ["--window-size=1280,800"] });
    page = await browser.newPage();
    await page.goto(`http://127.0.0.1:${homePort}/`);
    const shows = (selector, text) => page.evaluate((selector, text) => [...document.querySelectorAll(selector)].some((e) => e.textContent.includes(text)), selector, text);
    const clicked = async (selector, text) => {
      await until(`${selector} "${text}"`, () => shows(selector, text).then((found) => !!found));
      await (await page.evaluateHandle((selector, text) => [...document.querySelectorAll(selector)].find((e) => e.textContent.includes(text)), selector, text)).click();
    };
    picked = async (label, value) => {
      await until(`a ${label} drop-down`, () => page.evaluate((label) => !!document.querySelector(`select[aria-label="${label}"]`), label));
      await page.evaluate((label, value) => { const select = document.querySelector(`select[aria-label="${label}"]`); select.value = value; select.dispatchEvent(new Event("change", { bubbles: true })); }, label, value);
    };
    opened = clicked;
    await clicked(".settings-toggle", "");
    await clicked('section[aria-label="Settings"] button', "Board preset");
    await clicked('section[aria-label="Settings"] .settings-close', "Back");
    await clicked("button", "box/FB-1");
    await picked("File in", lit.id);
    await until("Filed as LIT-1 shown", () => shows('[data-testid="ticket-triaged"]', "Filed as LIT-1").then((found) => !!found));
    triaged = (await home.call("tickets.v1", { ListTickets: { sources: [lit.id], kinds: [], assignee: "Anyone", label: "", text: "" } })).Ok.Listed.tickets[0];
    assert.equal(triaged.key, "LIT-1");
    const mine = (await home.call("tickets.v1", { GetTicket: { ticket_id: triaged.id } })).Ok.Ticket;
    assert.equal(mine.summary.title, "Search is slow on big boards");
    assert.ok(mine.body.includes("Reported as box/FB-1"), mine.body);
    assert.deepEqual(await home.call("tickets.v1", { LinkTicket: { ticket_id: fresh.id, linked_id: triaged.id } }), { Ok: "Accepted" });
    const triage = (await home.topic("tickets.v1", "triage")).events[0].Triage;
    assert.deepEqual(triage.links, [{ ticket_id: `box/${slow.id}`, linked_id: triaged.id }, { ticket_id: fresh.id, linked_id: triaged.id }].sort((a, b) => a.ticket_id.localeCompare(b.ticket_id)));
  });
  await step("the box's tickets say at once which ticket tracks them, their status as it was", async () => {
    for (const id of [slow.id, fresh.id.replace(/^box\//, "")]) {
      const was = (await onBox(id)).summary.status.id;
      await until(`"Tracked as LIT-1." on the box`, async () => { await home.topic("tickets.v1", "triage"); return (await onBox(id)).comments.some((c) => c.body === "Tracked as LIT-1. What becomes of it shows here."); }, ticketsInterval * 4);
      assert.equal((await onBox(id)).summary.status.id, was);
    }
  });
  await step("the box's ticket shows it being worked on, then fixed in its commit, then Done once the box runs a liton with it", async () => {
    await home.call("tickets.v1", { SetStatus: { ticket_id: triaged.id, status_id: "in_progress" } });
    await told(slow.id, "in_progress", "Being worked on, as LIT-1.");
    assert.equal((await home.call("tickets.v1", { SetFixed: { ticket_id: triaged.id, commit: "HEAD" } })).Err.code, "BadRequest");
    // Through the UI: the ticket of its own, Fixed in.
    // Back from the ticket opened in place of the list.
    await page.keyboard.press("Escape");
    await opened("button", "LIT-1");
    await until("a Fixed in field", () => page.evaluate(() => !!document.querySelector('input[aria-label="Fixed in commit"]')));
    await (await page.$('input[aria-label="Fixed in commit"]')).type(fix);
    await page.keyboard.press("Enter");
    await until("the fix kept", async () => (await home.topic("tickets.v1", "triage")).events[0].Triage.fixed.some((f) => f.commit === fix));
    await home.call("tickets.v1", { SetStatus: { ticket_id: triaged.id, status_id: "done" } });
    await told(slow.id, "in_review", `Fixed in ${fix}`);
    runs(after);
    await told(slow.id, "done", "Available now");
    await told(fresh.id.replace(/^box\//, ""), "done", "Available now");
  });
  await step("removing the person the token belongs to cuts the subscriber off", async () => {
    assert.deepEqual(await owner.call("people.v1", { Remove: { person: person.id } }), { Ok: "Accepted" });
    assert.notEqual((await home.call("tickets.v1", { Comment: { ticket_id: fresh.id, body: "Still here?" } })).Ok, "Accepted");
    await until("the box's tickets gone", async () => !(await home.topic("tickets.v1", "list")).events[0].Tickets.tickets.some((t) => t.id.startsWith("box/")), ticketsInterval * 3);
    const box = (await home.call("hosts.v1", "ListHosts")).Ok.Hosts.find((h) => h.name === "box");
    assert.ok(box.status.Error, JSON.stringify(box.status));
  });
  await browser.close();
  console.log("PASS a box shares one ticket project with another liton, which files its tickets in its own and tells the box how they go");
  process.exit(0);
} catch (error) {
  fail(error);
}
