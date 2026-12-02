// node e2e/shared-tickets.mjs, after `zig build daemon cli`: a box from the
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
import { fileURLToPath } from "node:url";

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

  start({ LITON_PORT: String(homePort), LITON_DB: path.join(scratch, "home.db"), LITON_PROVIDERS: `box=http://127.0.0.1:${boxPort}`, LITON_PROVIDER_TOKENS: `box=${token}`, LITON_PROVIDERS_INTERVAL_MS: "300", LITON_TICKETS_INTERVAL_MS: String(ticketsInterval) });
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
  await step("removing the person the token belongs to cuts the subscriber off", async () => {
    assert.deepEqual(await owner.call("people.v1", { Remove: { person: person.id } }), { Ok: "Accepted" });
    assert.notEqual((await home.call("tickets.v1", { Comment: { ticket_id: fresh.id, body: "Still here?" } })).Ok, "Accepted");
    await until("the box's tickets gone", async () => !(await home.topic("tickets.v1", "list")).events[0].Tickets.tickets.length, ticketsInterval * 3);
    const box = (await home.call("hosts.v1", "ListHosts")).Ok.Hosts.find((h) => h.name === "box");
    assert.ok(box.status.Error, JSON.stringify(box.status));
  });
  console.log("PASS a box shares one ticket project with another liton");
  process.exit(0);
} catch (error) {
  fail(error);
}
