// node e2e/federation.mjs, after `zig build daemon example-provider`: checks
// providers outside the daemon (docs/protocol.md, Providers outside the
// daemon). A daemon's setup (LITON_SETUP) points it at the example echo
// provider, and LITON_PROVIDERS at a second daemon serving the mock provider
// and at a port nothing listens on, each on a free port with a fresh
// database.
import { spawn } from "node:child_process";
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
const [echoPort, peerPort, mainPort, downPort] = [await freePort(), await freePort(), await freePort(), await freePort()];
let check = "the daemons answer";
const fail = (error) => {
  console.log(`FAIL ${check}: ${String(error?.message ?? error).split("\n")[0]}`);
  process.exit(1);
};
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "liton-federation-"));
const started = [];
// Starts a binary of zig-out/bin with env, collecting its stderr.
const start = (binary, env) => {
  const child = spawn(path.join(repo, "zig-out/bin", binary), { cwd: repo, stdio: ["ignore", "ignore", "pipe"], env: { ...process.env, PASEO_PASSWORD: "", ...env } });
  child.stderrText = "";
  child.stderr.on("data", (chunk) => (child.stderrText += chunk));
  child.on("error", fail);
  child.on("exit", (code) => fail(`${binary} exited with ${code}`));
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

const echo = start("provider-echo", { ECHO_PORT: String(echoPort), ECHO_DB: path.join(scratch, "echo.db") });
// The peer's setup is its own, not one liton.setup.json may hold.
fs.writeFileSync(path.join(scratch, "peer.setup.json"), JSON.stringify({ remotes: [], transformers: ["attention"], presets: [], default_preset: "" }));
start("liton-daemon", { LITON_PORT: String(peerPort), LITON_DB: path.join(scratch, "peer.db"), LITON_SETUP: path.join(scratch, "peer.setup.json") });
const answering = (port) => until(`answer on ${port}`, () => fetch(`http://127.0.0.1:${port}/liton/v1/manifest`).then((r) => r.ok));
await answering(echoPort);
await answering(peerPort);
const interval = 1000;
// A setup as `liton setup` writes one, with a preset of its own.
const review = { name: "Review", snapshot: { version: 5, shell: "Tiling", collapsed: [], hidden: [], theme: "", grid: { columns: [1], rows: [1], tiles: [{ id: "tile-1", left: 0, top: 0, right: 1, bottom: 1, active: "pane-1", panes: [{ id: "pane-1", widget: "chat", pinned: "", options: [] }] }] } } };
const setup = { remotes: [{ name: "echo", url: `http://127.0.0.1:${echoPort}` }], transformers: ["attention", "needs-you"], presets: [review], default_preset: "Review", themes: [], default_theme: "", report_project: "liton" };
fs.writeFileSync(path.join(scratch, "liton.setup.json"), JSON.stringify(setup));
const main = start("liton-daemon", {
  LITON_PORT: String(mainPort),
  LITON_DB: path.join(scratch, "main.db"),
  LITON_SETUP: path.join(scratch, "liton.setup.json"),
  LITON_PROVIDERS: `peer=http://127.0.0.1:${peerPort}/,down=http://127.0.0.1:${downPort}`,
  LITON_PROVIDERS_INTERVAL_MS: String(interval),
});

const base = `http://127.0.0.1:${mainPort}/liton/v1`;
const post = async (what, body) => (await fetch(`${base}/${what}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) })).json();
const call = (capability, request, provider) => post("call", { capability, request, ...(provider && { provider }) });
const poll = async (topics) => (await post("poll", { topics: topics.map((t) => (typeof t === "string" ? { capability: "chat.v1", topic: t, after: "" } : t)) })).topics;
const upstreamPolls = () => echo.stderrText.split("\n").filter((line) => line.endsWith("POST /liton/v1/poll")).length;
const step = async (name, run) => {
  check = name;
  await run();
};

try {
  const manifest = await until("manifest", () => fetch(`${base}/manifest`).then((r) => r.json()));
  await step("the manifest adds the remotes' providers under their names, and leaves out one that is down", () => {
    assert.deepEqual(manifest.providers.map((p) => p.id), ["mock", "review", "echo/echo", "peer/mock", "peer/tickets", "rooms", "tickets", "hosts", "people"]);
    assert.deepEqual(manifest.providers[2].capabilities, [{ name: "chat", version: 1 }]);
  });
  await step("the manifest offers the setup's presets and the project it reports to", () => assert.deepEqual(manifest.setup, { default_preset: "Review", presets: [{ ...review, snapshot: { ...review.snapshot, hidden: [], frame: "Tiles" } }], themes: [], default_theme: "", deck: [], report_project: "liton" }));
  await step("ListSessions merges every provider's sessions, named under their remotes", async () => {
    const sessions = await until("remote sessions", async () => {
      const listed = (await call("chat.v1", "ListSessions")).Ok.Sessions;
      return listed.some((s) => s.id === "echo/echo") && listed.some((s) => s.id === "peer/flaky-ci") && listed;
    });
    assert.ok(sessions.some((s) => s.id === "flaky-ci" && s.provider === "mock"));
    assert.ok(sessions.some((s) => s.id === "peer/flaky-ci" && s.provider === "peer/mock" && s.workspace.id === "peer/main" && s.model === "gpt-5-codex"));
    assert.ok(sessions.some((s) => s.id === "echo/hello" && s.provider === "echo/echo"));
    assert.equal(new Set(sessions.map((s) => s.id)).size, sessions.length);
    assert.ok((await call("chat.v1", "ListSessions", "peer/mock")).Ok.Sessions.every((s) => s.provider === "peer/mock"));
  });
  await step("calls to a remote's session reach it, as it names it", async () => {
    assert.deepEqual(await call("chat.v1", { SendMessage: { session_id: "echo/echo", text: "hi" } }), { Ok: "Accepted" });
    assert.deepEqual(await call("chat.v1", { SendMessage: { session_id: "peer/notes", text: "hi peer" } }, "peer/mock"), { Ok: "Accepted" });
    assert.deepEqual(await call("chat.v1", { Cancel: { session_id: "peer/notes" } }), { Ok: "Accepted" });
    assert.equal((await call("chat.v1", { SendMessage: { session_id: "echo/hello", text: "hi" } })).Err.code, "Refused");
    assert.equal((await call("chat.v1", { SendMessage: { session_id: "echo/echo", text: "hi" } }, "mock")).Err.code, "NotFound");
    assert.equal((await call("chat.v1", { WatchSession: { session_id: "echo/echo", after: 0 } })).Ok.Entries[0].sequence, 1);
  });
  await step("a remote's timeline, workspaces and git are polled through it", async () => {
    const echoed = await until("the echo", async () => {
      const [timeline] = await poll(["timeline/echo/echo"]);
      return timeline.events.some((e) => e.Entry.event.AgentMessage?.text === "You said: hi") && timeline;
    });
    assert.equal(echoed.cursor, String(echoed.events.at(-1).Entry.sequence));
    const [again] = await poll([{ capability: "chat.v1", topic: "timeline/echo/echo", after: echoed.cursor }]);
    assert.deepEqual(again.events, []);
    const peerTopics = ["timeline/peer/flaky-ci", { capability: "workspace.git.v1", topic: "changes/peer/fix-auth/Uncommitted", after: "" }, { capability: "workspaces.v1", topic: "list", after: "" }];
    const [timeline, changes, list] = await until("the peer's topics", async () => {
      const topics = await poll(peerTopics);
      return topics[0].events.length && topics[1].events.length && topics[2].events[0].Listed.workspaces.some((w) => w.id.startsWith("peer/")) && topics;
    });
    assert.equal(timeline.events[0].Entry.sequence, 1);
    assert.equal(changes.events[0].Changes.workspace.Known.provider, "peer/mock");
    assert.ok(list.events[0].Listed.workspaces.find((w) => w.id === "peer/fix-auth").session_ids.includes("peer/fix-auth"));
    assert.equal((await poll([{ capability: "workspace.git.v1", topic: "changes/echo/echo/Uncommitted", after: "" }]))[0].error.code, "Unsupported");
    const [tree] = await until("the peer's files", async () => {
      const topics = await poll([{ capability: "files.v1", topic: "tree/workspace:peer/fix-auth/.", after: "" }]);
      return topics[0].events.length && topics;
    });
    assert.ok(tree.events[0].Tree.listing.Listed.some((e) => e.name === "README.md"));
    // A peer's workspace's file comes from the peer, as it serves it.
    const deck = await fetch(`${base}/workspace-files/peer/fix-auth/assets%2Fdeck.html?open`);
    assert.deepEqual([deck.status, deck.headers.get("content-security-policy")], [200, "sandbox allow-scripts allow-popups allow-modals"]);
    assert.ok((await deck.text()).includes("The login redirect, fixed"));
    assert.equal((await poll([{ capability: "files.v1", topic: "file/echo/echo/README.md", after: "" }]))[0].error.code, "Unsupported");
    assert.ok((await call("attention.v1", "ListItems")).Ok.Items.some((item) => item.session_id === "echo/echo"));
  });
  await step("a transformer uses another's output: needs-you.v1 from attention.v1, across remotes", async () => {
    assert.deepEqual(manifest.transformers.map((t) => [t.id, t.offers.name, t.uses.map((u) => u.name)]), [["attention", "attention", ["chat"]], ["needs-you", "needs-you", ["attention"]]]);
    assert.deepEqual(manifest.topics.find((t) => t.capability.name === "needs-you").patterns, ["items"]);
    const [needing, attention] = await poll([{ capability: "needs-you.v1", topic: "items", after: "" }, { capability: "attention.v1", topic: "items", after: "" }]);
    const ids = needing.events[0].Items.map((i) => i.session_id);
    assert.ok(ids.includes("flaky-ci") && ids.includes("peer/flaky-ci"), ids.join());
    assert.deepEqual(needing.events[0].Items, attention.events[0].Items.filter((i) => i.state === "NeedsYou"));
    assert.deepEqual((await call("needs-you.v1", "ListItems")).Ok.Items.map((i) => i.session_id), ids);
    assert.equal((await poll([{ capability: "needs-you.v1", topic: "items", after: needing.cursor }]))[0].events.length, 0);
  });
  await step("a remote that is down fails only its own topics, and is logged once", async () => {
    const [down, local] = await poll(["timeline/down/s1", "timeline/fix-auth"]);
    assert.equal(down.error.code, "Unavailable");
    assert.ok(local.events.length > 0);
    assert.equal((await call("chat.v1", { SendMessage: { session_id: "down/s1", text: "hi" } })).Err.code, "Unavailable");
    assert.equal(main.stderrText.split("\n").filter((line) => line.includes("provider down")).length, 1);
  });
  let measured;
  await step("many clients' polls cost at most one upstream poll per interval", async () => {
    const topics = ["sessions", "timeline/echo/echo", "timeline/echo/hello"];
    const before = upstreamPolls();
    const begin = Date.now();
    await Promise.all(Array.from({ length: 10 }, () => poll(topics)));
    let clientPolls = 10;
    for (; Date.now() - begin < 2500; clientPolls++) {
      await Promise.all([poll(topics), poll(topics)]);
      clientPolls++;
      await new Promise((r) => setTimeout(r, 50));
    }
    const elapsed = Date.now() - begin;
    const upstream = upstreamPolls() - before;
    measured = `${clientPolls} client polls in ${elapsed} ms cost ${upstream} upstream polls`;
    assert.ok(upstream <= Math.floor(elapsed / interval) + 1, measured);
    assert.ok(upstream >= 1, measured);
  });
  await step("hosts.v1 lists the env's and setup's hosts, never their secrets, and keeps the database readable by its user alone", async () => {
    const hosts = (await call("hosts.v1", "ListHosts")).Ok.Hosts;
    assert.deepEqual(hosts.map((h) => [h.name, h.kind, h.origin]), [["echo", "Liton", "Setup"], ["peer", "Liton", "Environment"], ["down", "Liton", "Environment"]]);
    assert.ok(hosts.every((h) => !("password" in h) && !("secret" in h)));
    assert.equal(hosts.find((h) => h.name === "peer").status, "Online");
    assert.equal(hosts.find((h) => h.name === "down").status, "Offline");
    assert.equal(fs.statSync(path.join(scratch, "main.db")).mode & 0o777, 0o600);
    assert.ok((await call("hosts.v1", { RemoveHost: { name: "peer" } })).Ok.Rejected);
  });
  await step("a liton host added at runtime federates at once, its token never shown; disabled it leaves, enabled it comes back, removed it is gone", async () => {
    const providers = async () => (await (await fetch(`${base}/manifest`)).json()).providers.map((p) => p.id);
    assert.ok((await call("hosts.v1", { AddHost: { name: "again", kind: "Liton", target: "not a url", label: "", password: "" } })).Ok.Rejected, "a bad target is refused");
    assert.deepEqual(await call("hosts.v1", { AddHost: { name: "again", kind: "Liton", target: `http://127.0.0.1:${peerPort}`, label: "Again", password: "t0ken-never-shown" } }), { Ok: "Accepted" });
    await until("the added host's providers", async () => (await providers()).includes("again/mock"));
    const [listed] = await poll([{ capability: "hosts.v1", topic: "hosts", after: "" }]);
    const again = listed.events[0].Hosts.find((h) => h.name === "again");
    assert.equal(again.origin, "Added");
    assert.ok(!JSON.stringify(listed).includes("t0ken-never-shown") && !main.stderrText.includes("t0ken-never-shown"), "the token shows nowhere");
    await until("the added host's sessions", async () => (await call("chat.v1", "ListSessions")).Ok.Sessions.some((s) => s.id === "again/flaky-ci"));
    assert.deepEqual(await call("hosts.v1", { SetEnabled: { name: "again", enabled: false } }), { Ok: "Accepted" });
    assert.ok(!(await providers()).includes("again/mock"), "disabled, its providers leave");
    assert.equal((await call("hosts.v1", "ListHosts")).Ok.Hosts.find((h) => h.name === "again").status, "Disabled");
    assert.deepEqual(await call("hosts.v1", { SetEnabled: { name: "again", enabled: true } }), { Ok: "Accepted" });
    await until("the host back", async () => (await providers()).includes("again/mock"));
    assert.deepEqual(await call("hosts.v1", { UpdateHost: { name: "again", label: "Once more" } }), { Ok: "Accepted" });
    assert.equal((await call("hosts.v1", "ListHosts")).Ok.Hosts.find((h) => h.name === "again").label, "Once more");
    assert.deepEqual(await call("hosts.v1", { RemoveHost: { name: "again" } }), { Ok: "Accepted" });
    assert.ok(!(await providers()).includes("again/mock"), "removed, its providers leave");
    assert.ok(!(await call("hosts.v1", "ListHosts")).Ok.Hosts.some((h) => h.name === "again"));
  });
  console.log(`PASS providers outside the daemon (${measured})`);
  process.exit(0);
} catch (error) {
  fail(error);
}
