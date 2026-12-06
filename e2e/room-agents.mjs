// node e2e/room-agents.mjs, after `zig build daemon cli`: agents the daemon
// answers as in a box's rooms, against a daemon on a free port with a fresh
// database that requires pairing, the mock's agents answering: an operator
// adds one into a room, where it is a member at once, and pauses, sets and
// removes it; a mention of it gets its session's answer in the thread, its
// steps shown there meanwhile; a turn that fails says why and is retried,
// one the agent service couldn't take is told again by itself, and Stop
// ends one. A reply in its thread that mentions no one else asks it too.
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
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "liton-room-agents-"));
fs.mkdirSync(path.join(scratch, "www"));
fs.writeFileSync(path.join(scratch, "www/index.html"), "<!doctype html><title>liton</title>");
const setup = {
  remotes: [], transformers: ["attention"], presets: [], default_preset: "", themes: [], default_theme: "", deck: [], owner: "",
  roles: [{ name: "staff", capabilities: ["rooms.v1", "attention.v1"], presets: [], locked: true }],
  rooms: [{ name: "Front desk", about: "", kind: "Channel", private: false, open: true }],
};
fs.writeFileSync(path.join(scratch, "liton.setup.json"), JSON.stringify(setup));
const database = path.join(scratch, "liton.db");
const daemon_process = spawn(path.join(repo, "zig-out/bin/liton-daemon"), {
  cwd: repo,
  stdio: ["ignore", "ignore", "inherit"],
  env: { ...process.env, PASEO_PASSWORD: "", LITON_HOST: "127.0.0.1", LITON_PORT: String(port), LITON_DB: database, LITON_UI: path.join(scratch, "www"), LITON_SETUP: path.join(scratch, "liton.setup.json"), LITON_MOCK: "agents", LITON_AUTH: "required" },
});
daemon_process.on("error", fail);
daemon_process.on("exit", (code) => fail(`the daemon exited with ${code}`));
process.on("exit", () => {
  if (daemon_process.exitCode === null && daemon_process.signalCode === null) daemon_process.kill("SIGKILL");
  fs.rmSync(scratch, { recursive: true, force: true });
});
const daemon = `http://127.0.0.1:${port}`;
for (const begin = Date.now(); !(await fetch(`${daemon}/ui/index.html`).then((r) => r.ok).catch(() => false)); await new Promise((r) => setTimeout(r, 100))) {
  if (Date.now() - begin > 10000) fail("no answer after 10 s");
}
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
// The latest event of each topic polled.
const polled = async (token, ...topics) => (await ask("poll", { topics: topics.map(([capability, topic]) => ({ capability, topic, after: "" })) }, token)).topics.map((t) => t.events);
const answers = { workspace: "main", agent: "claude", model: "", instructions: "You answer the front desk." };

try {
  let owner;
  let staff;
  await step("the owner pairs from the command line, and invites a staff member, who redeems it for a token", async () => {
    const pairing = await liton(["pair"]);
    const login = await liton(["login", pairing.stdout.split("\n")[0]]);
    assert.equal(login.code, 0, login.stderr);
    owner = fs.readFileSync(path.join(scratch, "config/liton/tokens"), "utf8").split("\n").find((line) => line.startsWith(`${daemon} `)).split(" ")[1];
    const invited = await liton(["invite", "--agent", "--role", "staff", "--rooms", "front-desk", "Dana"]);
    assert.equal(invited.code, 0, invited.stderr);
    staff = (await ask("invite", { secret: new URL(invited.stdout.split("\n")[0]).hash.slice("#invite=".length), token: true })).token;
    assert.ok(owner && staff);
  });
  let scout;
  await step("an operator adds an agent into a room, a member there at once, with no link to redeem; a staff member can't", async () => {
    assert.deepEqual(await people(owner, { AddAgent: { name: "Scout", rooms: ["nowhere"], answers, approver: "", role: "agent" } }), { Ok: { Rejected: "there is no room nowhere" } });
    assert.deepEqual(await people(owner, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers: { ...answers, workspace: "" }, approver: "", role: "agent" } }), { Ok: { Rejected: "an agent answers from a workspace, as a kind of agent" } });
    assert.deepEqual(await people(owner, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers, approver: "boss", role: "agent" } }), { Ok: { Rejected: "the setup declares no role boss" } });
    assert.ok((await people(staff, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers, approver: "", role: "agent" } })).Err);
    const added = await people(owner, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers, approver: "", role: "agent" } });
    scout = added.Ok.Added.person;
    const [members] = await polled(staff, ["rooms.v1", "members/front-desk"]);
    assert.deepEqual(members.at(-1).Members.find((member) => member.id === scout)?.kind, { Agent: {} });
    const [listed] = await polled(owner, ["people.v1", "people"]);
    assert.deepEqual(listed.at(-1).People.agents, [{ person: scout, answers, paused: false, approver: "", threads: [], can: [] }]);
    assert.equal(listed.at(-1).People.people.find((person) => person.id === scout).role, "agent");
  });
  await step("an operator sets what it answers with and who approves it, and pauses it", async () => {
    assert.deepEqual(await people(owner, { SetAgent: { person: scout, answers: { ...answers, agent: "codex" }, approver: "staff", role: "agent" } }), { Ok: "Accepted" });
    assert.deepEqual(await people(owner, { Pause: { person: scout, paused: true } }), { Ok: "Accepted" });
    const [listed] = await polled(owner, ["people.v1", "people"]);
    assert.deepEqual(listed.at(-1).People.agents, [{ person: scout, answers: { ...answers, agent: "codex" }, paused: true, approver: "staff", threads: [], can: [] }]);
    assert.deepEqual(await people(owner, { Pause: { person: scout, paused: false } }), { Ok: "Accepted" });
    assert.deepEqual(await people(owner, { SetAgent: { person: scout, answers, approver: "", role: "agent" } }), { Ok: "Accepted" });
  });
  const thread = async (token, root) => (await polled(token, ["rooms.v1", `thread/front-desk/${root}`]))[0].map((e) => e.RoomEntry?.event);
  // The replies the thread holds once one by the agent comes, within 20 s.
  const answered = async (root, count = 1) => {
    for (const begin = Date.now(); ; await new Promise((r) => setTimeout(r, 300))) {
      const replies = (await thread(staff, root)).flatMap((event) => (event?.Posted ? [event.Posted] : []));
      if (replies.filter((reply) => reply.author === scout).length >= count) return replies;
      if (Date.now() - begin > 20000) throw new Error(`no answer from Scout after 20 s: ${JSON.stringify(replies)}`);
    }
  };
  const mention = async (text, place = "TopLevel") => (await call(staff, "rooms.v1", { Send: { room_id: "front-desk", text, place, mentions: [scout] } })).Ok.Sent.message_id;
  let root;
  await step("mentioning the agent shows it typing in the mention's thread, then its session's answer there, its permission requests denied", async () => {
    root = await mention("@Scout where is the invoice?");
    assert.deepEqual((await thread(staff, root)).find((event) => event?.Typing)?.Typing, { member: scout, place: { Reply: { root, parent: root } } });
    const replies = await answered(root);
    assert.deepEqual(replies.map((reply) => [reply.author, reply.text]), [[scout, "Okay, I left src/Main.roc alone."]]);
    const working = (await thread(staff, root)).flatMap((event) => (event?.Working ? [event.Working] : []));
    assert.deepEqual([working[0].member, working[0].place, working.at(-1).steps], [scout, { Reply: { root, parent: root } }, ["Running rg -n TODO src"]]);
    assert.ok(working.every((shown) => shown.since === working[0].since && !Number.isNaN(Date.parse(shown.since))), JSON.stringify(working));
    const sessions = (await call(owner, "chat.v1", "ListSessions")).Ok.Sessions.filter((session) => session.title === "Scout in #Front desk");
    assert.equal(sessions.length, 1);
    const [listed] = await polled(owner, ["people.v1", "people"]);
    assert.deepEqual(listed.at(-1).People.agents[0].threads, [{ room_id: "front-desk", root, session_id: sessions[0].id }]);
    const [timeline] = await polled(owner, ["chat.v1", `timeline/${sessions[0].id}`]);
    const prompt = timeline.find((e) => e.Entry?.event.UserMessage).Entry.event.UserMessage.text;
    assert.match(prompt, /^Scout in #Front desk\n\nYou answer the front desk\.\n\n[^]*The thread so far:\nDana: @Scout where is the invoice\?$/);
  });
  await step("a mention later in the thread goes to the same session, and one while it works steers the turn rather than starting another", async () => {
    await mention("@Scout and the receipt?", { Reply: { root, parent: root } });
    await mention("@Scout the one from Monday", { Reply: { root, parent: root } });
    const replies = await answered(root, 2);
    await new Promise((r) => setTimeout(r, 6000));
    const after = (await thread(staff, root)).flatMap((event) => (event?.Posted && event.Posted.author === scout ? [event.Posted.text] : []));
    assert.equal(after.length, 2, JSON.stringify(after));
    assert.ok(replies);
    assert.equal((await call(owner, "chat.v1", "ListSessions")).Ok.Sessions.filter((session) => session.title === "Scout in #Front desk").length, 1);
  });
  // Polls the thread of `root` for `ms`, as clients do, which drives the agents' turns.
  const watched = async (root, ms) => {
    for (const begin = Date.now(); Date.now() - begin < ms; await new Promise((r) => setTimeout(r, 300))) await thread(staff, root);
  };
  await step("a turn that fails says why in plain words, marked failed, and Retry asks again in its session, which answers", async () => {
    const asked = await mention("@Scout count the stock and fail");
    const [failure] = await answered(asked);
    assert.deepEqual([failure.author, failure.text], [scout, "Scout's session stopped before it answered: the model was overloaded"]);
    assert.ok((await thread(staff, asked)).some((event) => event?.Failed?.id === failure.id));
    const sessions = (await call(owner, "chat.v1", "ListSessions")).Ok.Sessions.length;
    assert.deepEqual(await call(staff, "rooms.v1", { Retry: { room_id: "front-desk", message_id: failure.id } }), { Ok: "Accepted" });
    const replies = await answered(asked, 2);
    assert.deepEqual(replies.map((reply) => reply.text), [failure.text, "Okay, I left src/Main.roc alone."]);
    assert.equal((await call(owner, "chat.v1", "ListSessions")).Ok.Sessions.length, sessions);
    assert.deepEqual(await call(staff, "rooms.v1", { Retry: { room_id: "front-desk", message_id: failure.id } }), { Ok: { Rejected: `there is no failed reply ${failure.id} to retry` } });
  });
  await step("a mention while the agent service restarts is told again once by itself, and answered", async () => {
    const asked = await mention("@Scout the prices, while you restart");
    const replies = await answered(asked);
    assert.deepEqual(replies.map((reply) => [reply.author, reply.text]), [[scout, "Okay, I left src/Main.roc alone."]]);
  });
  await step("Stop ends the agent's turn at once, the thread saying who stopped it, and a new mention starts it again", async () => {
    const asked = await mention("@Scout count the invoices");
    assert.deepEqual(await call(staff, "rooms.v1", { Stop: { room_id: "front-desk", root: asked, member: scout } }), { Ok: "Accepted" });
    const posted = async () => (await thread(staff, asked)).flatMap((event) => (event?.Posted ? [[event.Posted.author, event.Posted.text]] : []));
    assert.deepEqual(await posted(), [[scout, "Stopped by Dana."]]);
    await watched(asked, 6000);
    assert.deepEqual(await posted(), [[scout, "Stopped by Dana."]]);
    assert.deepEqual(await call(staff, "rooms.v1", { Stop: { room_id: "front-desk", root: asked, member: scout } }), { Ok: { Rejected: "Scout isn't working in this thread" } });
    await mention("@Scout count them again", { Reply: { root: asked, parent: asked } });
    const replies = await answered(asked, 2);
    assert.deepEqual(replies.filter((reply) => reply.author === scout).map((reply) => reply.text), ["Stopped by Dana.", "Okay, I left src/Main.roc alone."]);
  });
  await step("in its thread the agent answers a reply that mentions no one, not one that mentions only someone else, and one that mentions it too; at the top level only a mention asks it", async () => {
    const [listed] = await polled(owner, ["people.v1", "people"]);
    const operator = listed.at(-1).People.people.find((person) => person.role === "operator").id;
    const reply = (text, mentions) => call(staff, "rooms.v1", { Send: { room_id: "front-desk", text, place: { Reply: { root, parent: root } }, mentions } });
    const answers = async () => (await thread(staff, root)).filter((event) => event?.Posted?.author === scout).length;
    const before = await answers();
    await reply("and the one from Tuesday?", []);
    await answered(root, before + 1);
    await reply("@Owner can you check?", [operator]);
    await call(staff, "rooms.v1", { Send: { room_id: "front-desk", text: "Nor this", place: "TopLevel", mentions: [] } });
    await watched(root, 6000);
    assert.equal(await answers(), before + 1);
    await reply("@Owner @Scout both of you, please", [operator, scout]);
    await answered(root, before + 2);
    const [messages] = await polled(staff, ["rooms.v1", "messages/front-desk"]);
    const nor = messages.map((e) => e.RoomEntry?.event.Posted).find((posted) => posted?.text === "Nor this");
    assert.deepEqual((await thread(staff, nor.id)).filter((event) => event?.Typing || event?.Posted), []);
  });
  await step("a paused agent answers no mention, and answers again once resumed", async () => {
    assert.deepEqual(await people(owner, { Pause: { person: scout, paused: true } }), { Ok: "Accepted" });
    const quiet = await mention("@Scout are you there?");
    await new Promise((r) => setTimeout(r, 7000));
    assert.deepEqual((await thread(staff, quiet)).filter((event) => event?.Typing || event?.Posted), []);
    assert.deepEqual(await people(owner, { Pause: { person: scout, paused: false } }), { Ok: "Accepted" });
    await answered(await mention("@Scout now?"));
  });
  await step("removing the agent while it works posts no answer", async () => {
    const asked = await mention("@Scout one more?");
    assert.deepEqual(await people(owner, { Remove: { person: scout } }), { Ok: "Accepted" });
    await new Promise((r) => setTimeout(r, 7000));
    await polled(staff, ["rooms.v1", "members/front-desk"]);
    assert.deepEqual((await thread(staff, asked)).filter((event) => event?.Posted), []);
  });
  await step("an agent whose replies staff approve shows nothing in the room until one approves, edited, from their Inbox, or drops it", async () => {
    const desk = (await people(owner, { AddAgent: { name: "Desk", rooms: ["front-desk"], answers, approver: "staff", role: "agent" } })).Ok.Added.person;
    const ask = async (text) => (await call(staff, "rooms.v1", { Send: { room_id: "front-desk", text, place: "TopLevel", mentions: [desk] } })).Ok.Sent.message_id;
    // The reply its session holds for approval, as the staff's Inbox shows it, within 20 s.
    const waiting = async () => {
      for (const begin = Date.now(); ; await new Promise((r) => setTimeout(r, 300))) {
        const [items] = await polled(staff, ["attention.v1", "items"]);
        const held = items.at(-1).Items.flatMap((item) => item.held ?? []);
        if (held.length) return held[0];
        if (Date.now() - begin > 20000) throw new Error("no reply held after 20 s");
      }
    };
    const asked = await ask("@Desk is the shop open on Sunday?");
    const held = await waiting();
    assert.deepEqual([held.room_id, held.root, held.asked, held.agent, held.text], ["front-desk", asked, "@Desk is the shop open on Sunday?", desk, "Okay, I left src/Main.roc alone."]);
    assert.deepEqual((await thread(staff, asked)).filter((event) => event?.Typing || event?.Posted), []);
    assert.deepEqual(await call(staff, "rooms.v1", { Approve: { held_id: held.id, text: " " } }), { Ok: { Rejected: "a reply says something" } });
    assert.deepEqual(await call(staff, "rooms.v1", { Approve: { held_id: held.id, text: "Yes, from 10 to 4." } }), { Ok: "Accepted" });
    assert.deepEqual((await thread(staff, asked)).flatMap((event) => (event?.Posted ? [[event.Posted.author, event.Posted.text]] : [])), [[desk, "Yes, from 10 to 4."]]);
    assert.deepEqual(await call(staff, "rooms.v1", { Drop: { held_id: held.id } }), { Ok: { Rejected: `there is no held reply ${held.id}` } });
    const dropped = await ask("@Desk and on Monday?");
    const again = await waiting();
    assert.deepEqual(await call(staff, "rooms.v1", { Drop: { held_id: again.id } }), { Ok: "Accepted" });
    assert.deepEqual((await thread(staff, dropped)).filter((event) => event?.Posted), []);
    const [items] = await polled(staff, ["attention.v1", "items"]);
    assert.deepEqual(items.at(-1).Items.flatMap((item) => item.held ?? []), []);
    const [audit] = await polled(owner, ["people.v1", "audit"]);
    assert.deepEqual(audit.at(-1).Audit.filter((entry) => entry.action.startsWith("reply.")).map((entry) => [entry.action, entry.person]), [["reply.approved", "Dana"], ["reply.dropped", "Dana"]]);
  });
  await step("removing the agent takes it out of its rooms and its listing", async () => {
    const [members, listed] = await polled(owner, ["rooms.v1", "members/front-desk"], ["people.v1", "people"]);
    assert.equal(members.at(-1).Members.some((member) => member.id === scout), false);
    assert.equal(listed.at(-1).People.agents.some((agent) => agent.person === scout), false);
    assert.deepEqual(await people(owner, { Pause: { person: scout, paused: true } }), { Ok: { Rejected: `there is no agent ${scout}` } });
  });
} catch (error) {
  fail(error);
}
console.log("ok: a box's room agents");
process.exit(0);
