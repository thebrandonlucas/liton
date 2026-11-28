// node e2e/room-agents.mjs, after `zig build daemon cli`: agents the daemon
// answers as in a box's rooms, against a daemon on a free port with a fresh
// database that requires pairing, the mock's agents answering: an operator
// adds one into a room, where it is a member at once, and pauses, sets and
// removes it.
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
    assert.deepEqual(await people(owner, { AddAgent: { name: "Scout", rooms: ["nowhere"], answers, approver: "" } }), { Ok: { Rejected: "there is no room nowhere" } });
    assert.deepEqual(await people(owner, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers: { ...answers, workspace: "" }, approver: "" } }), { Ok: { Rejected: "an agent answers from a workspace, as a kind of agent" } });
    assert.deepEqual(await people(owner, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers, approver: "boss" } }), { Ok: { Rejected: "the setup declares no role boss" } });
    assert.ok((await people(staff, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers, approver: "" } })).Err);
    const added = await people(owner, { AddAgent: { name: "Scout", rooms: ["front-desk"], answers, approver: "" } });
    scout = added.Ok.Added.person;
    const [members] = await polled(staff, ["rooms.v1", "members/front-desk"]);
    assert.deepEqual(members.at(-1).Members.find((member) => member.id === scout)?.kind, { Agent: {} });
    const [listed] = await polled(owner, ["people.v1", "people"]);
    assert.deepEqual(listed.at(-1).People.agents, [{ person: scout, answers, paused: false, approver: "" }]);
    assert.equal(listed.at(-1).People.people.find((person) => person.id === scout).role, "agent");
  });
  await step("an operator sets what it answers with and who approves it, and pauses it", async () => {
    assert.deepEqual(await people(owner, { SetAgent: { person: scout, answers: { ...answers, agent: "codex" }, approver: "staff" } }), { Ok: "Accepted" });
    assert.deepEqual(await people(owner, { Pause: { person: scout, paused: true } }), { Ok: "Accepted" });
    const [listed] = await polled(owner, ["people.v1", "people"]);
    assert.deepEqual(listed.at(-1).People.agents, [{ person: scout, answers: { ...answers, agent: "codex" }, paused: true, approver: "staff" }]);
    assert.deepEqual(await people(owner, { Pause: { person: scout, paused: false } }), { Ok: "Accepted" });
    assert.deepEqual(await people(owner, { SetAgent: { person: scout, answers, approver: "" } }), { Ok: "Accepted" });
  });
  await step("removing the agent takes it out of its rooms and its listing", async () => {
    assert.deepEqual(await people(owner, { Remove: { person: scout } }), { Ok: "Accepted" });
    const [members, listed] = await polled(owner, ["rooms.v1", "members/front-desk"], ["people.v1", "people"]);
    assert.equal(members.at(-1).Members.some((member) => member.id === scout), false);
    assert.deepEqual(listed.at(-1).People.agents, []);
    assert.deepEqual(await people(owner, { Pause: { person: scout, paused: true } }), { Ok: { Rejected: `there is no agent ${scout}` } });
  });
} catch (error) {
  fail(error);
}
console.log("ok: a box's room agents");
process.exit(0);
