// node e2e/agent-tools.mjs, after `zig build daemon cli`: a room agent's
// session acting through the daemon's MCP face, as far as the agent's role
// allows, against a daemon on a free port with a fresh database that
// requires pairing, the mock's agents answering. Asked in a room to file
// something as a ticket, an agent whose role has tickets.v1 files it, and
// one whose role hasn't is refused. The face itself answers token devices
// alone, each with the tools of its role.
import { execFile, spawn } from "node:child_process";
import assert from "node:assert/strict";
import fs from "node:fs";
import net from "node:net";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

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
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "liton-agent-tools-"));
fs.mkdirSync(path.join(scratch, "www"));
fs.writeFileSync(path.join(scratch, "www/index.html"), "<!doctype html><title>liton</title>");
const database = path.join(scratch, "liton.db");
const daemon = `http://127.0.0.1:${port}`;
let daemon_process;
const started = async () => {
  const setup = {
    remotes: [], transformers: ["attention"], presets: [], default_preset: "", themes: [], default_theme: "", deck: [], owner: "",
    roles: [
      { name: "staff", capabilities: ["rooms.v1"], presets: [], locked: true },
      { name: "agent", capabilities: ["rooms.v1"], presets: [], locked: true },
      { name: "triage", capabilities: ["rooms.v1", "tickets.v1"], presets: [], locked: true },
    ],
    rooms: [{ name: "Front desk", about: "", kind: "Channel", private: false, open: true }],
  };
  fs.writeFileSync(path.join(scratch, "liton.setup.json"), JSON.stringify(setup));
  daemon_process = spawn(path.join(repo, "zig-out/bin/liton-daemon"), {
    cwd: repo,
    stdio: ["ignore", "ignore", "inherit"],
    env: { ...process.env, PASEO_PASSWORD: "", LITON_HOST: "127.0.0.1", LITON_PORT: String(port), LITON_DB: database, LITON_UI: path.join(scratch, "www"), LITON_SETUP: path.join(scratch, "liton.setup.json"), LITON_MOCK: "agents", LITON_AUTH: "required" },
  });
  daemon_process.on("error", fail);
  daemon_process.on("exit", (code) => fail(`the daemon exited with ${code}`));
  for (const begin = Date.now(); !(await fetch(`${daemon}/ui/index.html`).then((r) => r.ok).catch(() => false)); await new Promise((r) => setTimeout(r, 100))) {
    if (Date.now() - begin > 10000) fail("no answer after 10 s");
  }
};
process.on("exit", () => {
  if (daemon_process && daemon_process.exitCode === null && daemon_process.signalCode === null) daemon_process.kill("SIGKILL");
  fs.rmSync(scratch, { recursive: true, force: true });
});
const run = (program, args) =>
  new Promise((resolve) => {
    execFile(program, args, { env: { ...process.env, LITON_URL: daemon, LITON_DB: database, XDG_CONFIG_HOME: path.join(scratch, "config"), LITON_TOKEN: "" } }, (error, stdout, stderr) => resolve({ code: error?.code ?? 0, stdout, stderr }));
  });
const liton = (args) => run(path.join(repo, "zig-out/bin/liton"), args);
const step = async (name, test) => {
  check = name;
  await test();
};
const ask = (route, body, token) =>
  fetch(`${daemon}/liton/v1/${route}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: JSON.stringify(body),
  }).then(async (r) => (r.ok ? r.json() : { status: r.status, text: await r.text() }));
const call = (token, capability, request) => ask("call", { capability, request }, token);
const people = (token, request) => call(token, "people.v1", request);
const polled = async (token, ...topics) => (await ask("poll", { topics: topics.map(([capability, topic]) => ({ capability, topic, after: "" })) }, token)).topics.map((t) => t.events);
// A JSON-RPC message to the MCP face, as an MCP client sends it.
const mcp = (token, id, method, params) => ask("mcp", { jsonrpc: "2.0", id, method, ...(params ? { params } : {}) }, token);
const answers = { workspace: "main", agent: "claude", model: "", instructions: "You answer the front desk." };
const tickets = async (token) => (await call(token, "tickets.v1", { ListTickets: { sources: [], kinds: [], assignee: "Anyone", label: "", text: "" } })).Ok.Listed.tickets;

try {
  await started();
  let owner;
  let staff;
  let scout;
  let desk;
  await step("the owner pairs, invites a staff member, makes a project and adds two agents into a room, of roles with and without tickets.v1", async () => {
    const pairing = await liton(["pair"]);
    const login = await liton(["login", pairing.stdout.split("\n")[0]]);
    assert.equal(login.code, 0, login.stderr);
    owner = fs.readFileSync(path.join(scratch, "config/liton/tokens"), "utf8").split("\n").find((line) => line.startsWith(`${daemon} `)).split(" ")[1];
    const invited = await liton(["invite", "--agent", "--role", "staff", "--rooms", "front-desk", "Dana"]);
    assert.equal(invited.code, 0, invited.stderr);
    staff = (await ask("invite", { secret: new URL(invited.stdout.split("\n")[0]).hash.slice("#invite=".length), token: true })).token;
    assert.ok((await call(owner, "tickets.v1", { CreateProject: { name: "Front desk", prefix: "FD" } })).Ok.Created);
    assert.deepEqual(await people(owner, { AddAgent: { name: "Boss", rooms: ["front-desk"], answers, approver: "", role: "operator" } }), { Ok: { Rejected: "an agent holds the role agent or another the setup declares, but operator" } });
    scout = (await people(owner, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers, approver: "", role: "triage" } })).Ok.Added.person;
    desk = (await people(owner, { AddAgent: { name: "Desk", rooms: ["front-desk"], answers, approver: "staff", role: "agent" } })).Ok.Added.person;
    const [listed] = await polled(owner, ["people.v1", "people"]);
    assert.deepEqual(listed.at(-1).People.agents.map((agent) => agent.can), [["List tickets", "Read a ticket", "Create tickets", "Comment on tickets", "Move tickets", "List rooms", "Post in rooms"], ["List rooms"]]);
    assert.equal(listed.at(-1).People.people.find((person) => person.id === scout).role, "triage");
  });
  await step("the MCP face answers a token device alone, each with the tools of its role, and refuses the rest", async () => {
    assert.equal((await mcp("", 1, "tools/list")).status, 401);
    assert.equal((await fetch(`${daemon}/liton/v1/mcp`, { headers: { Authorization: `Bearer ${owner}` } })).status, 405);
    const hello = await mcp(staff, 1, "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "e2e", version: "1" } });
    assert.deepEqual([hello.result.protocolVersion, hello.result.capabilities], ["2025-06-18", { tools: { listChanged: false } }]);
    assert.equal((await fetch(`${daemon}/liton/v1/mcp`, { method: "POST", headers: { "Content-Type": "application/json", Authorization: `Bearer ${staff}` }, body: JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) })).status, 202);
    assert.deepEqual((await mcp(staff, 2, "tools/list")).result.tools.map((tool) => tool.name), ["list_rooms", "send_message"]);
    assert.ok((await mcp(owner, 2, "tools/list")).result.tools.some((tool) => tool.name === "create_ticket"));
    const refused = await mcp(staff, 3, "tools/call", { name: "create_ticket", arguments: { project: "tickets/x", title: "Sneaky" } });
    assert.equal(refused.error.code, -32602);
    assert.match(refused.error.message, /doesn't allow tickets\.v1/);
    const rooms = await mcp(staff, 4, "tools/call", { name: "list_rooms", arguments: {} });
    assert.equal(rooms.result.isError, false);
    assert.ok(JSON.parse(rooms.result.content[0].text).Ok.Rooms.some((room) => room.id === "front-desk"));
    assert.equal((await mcp(staff, 5, "nothing")).error.code, -32601);
  });
  const thread = async (root) => (await polled(staff, ["rooms.v1", `thread/front-desk/${root}`]))[0].map((e) => e.RoomEntry?.event);
  const answered = async (root) => {
    for (const begin = Date.now(); ; await new Promise((r) => setTimeout(r, 300))) {
      const replies = (await thread(root)).flatMap((event) => (event?.Posted && event.Posted.author === scout ? [event.Posted.text] : []));
      if (replies.length) return replies[0];
      if (Date.now() - begin > 20000) throw new Error("no answer from Scout after 20 s");
    }
  };
  // The reply of Desk's held for staff to approve, within 20 s.
  const held = async () => {
    for (const begin = Date.now(); ; await new Promise((r) => setTimeout(r, 300))) {
      const [items] = await polled(staff, ["rooms.v1", "held"]);
      const found = (items.at(-1)?.Held ?? []).filter((reply) => reply.agent === desk);
      if (found.length) return found[0].text;
      if (Date.now() - begin > 20000) throw new Error("no reply held from Desk after 20 s");
    }
  };
  const mention = async (text, agent = scout) => (await call(staff, "rooms.v1", { Send: { room_id: "front-desk", text, place: "TopLevel", mentions: [agent] } })).Ok.Sent.message_id;
  const audited = async (action) => (await polled(owner, ["people.v1", "audit"]))[0].at(-1).Audit.filter((entry) => entry.action === action).map((entry) => [entry.person, entry.subject]);
  await step("an agent whose role has tickets.v1, asked in a room, files a ticket as itself through its tools, noted in the audit", async () => {
    const root = await mention("@Scout the printer jams again, file that as a ticket");
    assert.equal(await answered(root), "Filed it as FD-1.");
    const filed = (await tickets(owner)).find((ticket) => ticket.key === "FD-1");
    assert.equal(filed?.title, "@Scout the printer jams again, file that as a ticket");
    assert.deepEqual(await audited("tool.called"), [["Dana", "list_rooms"], ["Scout", "list_tickets"], ["Scout", "create_ticket"]]);
    const session = (await call(owner, "chat.v1", "ListSessions")).Ok.Sessions.find((shown) => shown.title === "Scout in #Front desk");
    const [timeline] = await polled(owner, ["chat.v1", `timeline/${session.id}`]);
    assert.deepEqual(timeline.flatMap((e) => (e.Entry?.event.ToolCall ? [e.Entry.event.ToolCall.tool] : [])), ["mcp__liton__list_tickets", "mcp__liton__create_ticket"]);
    assert.match(timeline.find((e) => e.Entry?.event.UserMessage).Entry.event.UserMessage.text, /Your liton tools act as you, as far as your role allows: list tickets, read a ticket, create tickets, comment on tickets, move tickets, list rooms, post in rooms\./);
  });
  await step("an agent whose role hasn't tickets.v1, asked the same, is refused, and files nothing", async () => {
    await mention("@Desk the door sticks, file that as a ticket", desk);
    assert.match(await held(), /^I couldn't file it: list_tickets isn't yours to use: your role, agent, doesn't allow tickets\.v1/);
    assert.deepEqual((await tickets(owner)).map((ticket) => ticket.key), ["FD-1"]);
    assert.deepEqual(await audited("tool.refused"), [["Dana", "create_ticket"], ["Desk", "list_tickets"]]);
  });
  await step("an operator changes an agent's role, and with it what it can do", async () => {
    assert.deepEqual(await people(owner, { SetAgent: { person: desk, answers, approver: "staff", role: "triage" } }), { Ok: "Accepted" });
    const [listed] = await polled(owner, ["people.v1", "people"]);
    assert.deepEqual(listed.at(-1).People.agents.find((agent) => agent.person === desk).can, ["List tickets", "Read a ticket", "Create tickets", "Comment on tickets", "Move tickets", "List rooms"]);
  });
} catch (error) {
  fail(error);
}
console.log("ok: a room agent's tools");
process.exit(0);
