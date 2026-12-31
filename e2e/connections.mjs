// node e2e/connections.mjs, after `zig build daemon`: checks connections.v1
// (docs/protocol.md, Connections) against a daemon whose LITON_CLAUDE is
// e2e/fixtures/fake-claude.mjs, a stand-in for Claude Code, in a home of its
// own: the servers listed with their states and nothing secret, added,
// removed and signed out of, and a sign-in started at the daemon's page and
// finished at its callback, as a browser on another machine would.
import { spawn } from "node:child_process";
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
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "liton-connections-"));
const statePath = path.join(scratch, "claude-state.json");
const logPath = path.join(scratch, "claude-log.jsonl");
fs.writeFileSync(logPath, "");
fs.writeFileSync(statePath, JSON.stringify({ servers: [
  { name: "stripe", status: "connected", config: { type: "http", url: "https://mcp.stripe.com/?key=fake-query-secret", headers: { Authorization: "Bearer fake-header-secret" } }, scope: "user" },
  { name: "notes", status: "failed", error: "spawn notes-mcp ENOENT", config: { type: "stdio", command: "notes-mcp", args: ["--token", "fake-arg-secret"], env: { TOKEN: "fake-env-secret" } }, scope: "user" },
  { name: "repo-only", status: "connected", config: { type: "stdio", command: "x" }, scope: "project" },
] }));
const daemon = spawn(path.join(repo, "zig-out/bin/liton-daemon"), {
  cwd: repo,
  stdio: ["ignore", "ignore", "inherit"],
  env: { ...process.env, HOME: scratch, PASEO_PASSWORD: "", LITON_MOCK: "off", LITON_HOST: "127.0.0.1", LITON_PORT: String(port), LITON_DB: path.join(scratch, "liton.db"), LITON_UI: scratch, LITON_CLAUDE: path.join(repo, "e2e/fixtures/fake-claude.mjs"), FAKE_CLAUDE_STATE: statePath, FAKE_CLAUDE_LOG: logPath },
});
process.on("exit", () => {
  if (daemon.exitCode === null && daemon.signalCode === null) daemon.kill("SIGKILL");
  fs.rmSync(scratch, { recursive: true, force: true });
});
daemon.on("error", fail);
daemon.on("exit", (code) => fail(`the daemon exited with ${code}`));

const base = `http://127.0.0.1:${port}/liton/v1`;
const call = async (request) => (await fetch(`${base}/call`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ capability: "connections.v1", provider: "connections", request }) })).json();
const poll = async () => (await (await fetch(`${base}/poll`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ topics: [{ capability: "connections.v1", topic: "connections", after: "" }] }) })).text());
const until = async (what, find, ms = 30000) => {
  for (const begin = Date.now(); ; await new Promise((r) => setTimeout(r, 200))) {
    const found = await find().catch(() => null);
    if (found) return found;
    if (Date.now() - begin > ms) throw new Error(`no ${what} after ${ms / 1000} s`);
  }
};
// The servers the topic holds once it shows `ready`, polled until then.
const listed = (what, ready) =>
  until(what, async () => {
    const [topic] = JSON.parse(await poll()).topics;
    const servers = topic.events.at(-1)?.Connections;
    return servers && ready(servers) && servers;
  });
const step = async (name, run) => {
  check = name;
  await run();
};

try {
  const manifest = await until("manifest", async () => (await fetch(`${base}/manifest`)).json(), 10000);
  await step("the daemon offers connections.v1 for its machine's Claude Code", () => {
    assert.deepEqual(manifest.providers.find((p) => p.id === "connections"), { id: "connections", name: "Claude Code", capabilities: [{ name: "connections", version: 1 }] });
  });
  await step("the topic lists every folder's servers with their states, and nothing secret", async () => {
    const servers = await listed("listing", (servers) => servers.length > 0);
    assert.deepEqual(servers, [
      { provider: "connections", name: "stripe", transport: "http", target: "https://mcp.stripe.com/", scope: "user", state: "Connected" },
      { provider: "connections", name: "notes", transport: "stdio", target: "notes-mcp", scope: "user", state: { Failed: "spawn notes-mcp ENOENT" } },
    ]);
    assert.ok(!(await poll()).includes("fake-"));
  });
  await step("Add sets a server up for every folder, its client secret passed only in Claude Code's environment", async () => {
    assert.deepEqual(await call({ Add: { name: "gmail", url: "https://gmailmcp.googleapis.com/mcp/v1", client_id: "1234.apps", client_secret: "fake-client-secret" } }), { Ok: "Accepted" });
    const added = fs.readFileSync(logPath, "utf8").trim().split("\n").map((line) => JSON.parse(line)).find((run) => run.args[1] === "add");
    assert.deepEqual(added, { args: ["mcp", "add", "--scope", "user", "--transport", "http", "--client-id", "1234.apps", "--client-secret", "gmail", "https://gmailmcp.googleapis.com/mcp/v1"], secret: "fake-client-secret" });
    assert.deepEqual(await call({ Add: { name: "bad name", url: "https://x.example/" } }), { Ok: { Rejected: "a server's name is 1 to 64 letters, digits, - and _, not \"bad name\"" } });
    assert.deepEqual(await call({ Add: { name: "plain", url: "http://mcp.example/" } }), { Ok: { Rejected: "a server's URL is https://, or http:// to this machine, such as https://mcp.stripe.com/, not \"http://mcp.example/\"" } });
    const servers = await listed("gmail", (servers) => servers.some((s) => s.name === "gmail"));
    assert.equal(servers.find((s) => s.name === "gmail").state, "NeedsSignIn");
  });
  await step("a sign-in starts at the daemon's page, which sends the browser to the server's, coming back to the daemon", async () => {
    const started = await fetch(`${base}/connections/sign-in/connections/gmail`, { redirect: "manual" });
    assert.equal(started.status, 302);
    const page = new URL(started.headers.get("location"));
    assert.equal(page.origin, "https://auth.example");
    assert.equal(page.searchParams.get("redirect_uri"), `http://127.0.0.1:${port}/liton/v1/connections/callback`);
    const state = page.searchParams.get("state");
    // A state no sign-in waits for is refused, and the one waiting finishes.
    const stranger = await fetch(`${base}/connections/callback?code=c1&state=nobody`);
    assert.equal(stranger.status, 409);
    const back = await fetch(`${base}/connections/callback?code=c1&state=${state}`);
    assert.deepEqual([back.status, (await back.text()).split(".")[0]], [200, "Signed in"]);
    await listed("gmail signed in", (servers) => servers.find((s) => s.name === "gmail")?.state === "Connected");
    // Once finished, the same callback finds nothing waiting.
    assert.equal((await fetch(`${base}/connections/callback?code=c1&state=${state}`)).status, 409);
  });
  await step("SignIn and FinishSignIn work as calls too, and a refused sign-in says why", async () => {
    const answer = await call({ SignIn: { name: "stripe", redirect_uri: "https://liton.example/liton/v1/connections/callback" } });
    const page = new URL(answer.Ok.SignInAt.url);
    assert.equal(page.searchParams.get("redirect_uri"), "https://liton.example/liton/v1/connections/callback");
    assert.deepEqual(await call({ FinishSignIn: { callback_url: `https://liton.example/liton/v1/connections/callback?error=access_denied&state=${page.searchParams.get("state")}` } }), { Ok: { Rejected: "the sign-in was refused" } });
    assert.deepEqual(await call({ SignIn: { name: "nosuch", redirect_uri: "https://liton.example/cb" } }), { Ok: { Rejected: "Server not found: nosuch" } });
  });
  await step("SignOut and Remove change the servers, and say why when they can't", async () => {
    assert.deepEqual(await call({ SignOut: { name: "gmail" } }), { Ok: "Accepted" });
    await listed("gmail signed out", (servers) => servers.find((s) => s.name === "gmail")?.state === "NeedsSignIn");
    assert.deepEqual(await call({ Remove: { name: "gmail" } }), { Ok: "Accepted" });
    await listed("gmail removed", (servers) => !servers.some((s) => s.name === "gmail"));
    assert.deepEqual(await call({ Remove: { name: "nosuch" } }), { Ok: { Rejected: "No MCP server named \"nosuch\". Configured servers: stripe, notes, repo-only" } });
  });
  console.log("PASS connections.v1");
  process.exit(0);
} catch (error) {
  fail(error);
}
