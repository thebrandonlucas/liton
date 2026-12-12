#!/usr/bin/env node
// A stand-in for Claude Code's command, for e2e/connections.mjs: its `mcp
// add`, `remove` and `logout`, and the control requests the daemon sends on
// stdin as JSON lines (initialize, mcp_status, mcp_authenticate,
// mcp_oauth_callback_url), over servers kept in FAKE_CLAUDE_STATE, a JSON
// file. Each command line run is appended to FAKE_CLAUDE_LOG, with whether
// MCP_CLIENT_SECRET was set.
import fs from "node:fs";
import readline from "node:readline";

const statePath = process.env.FAKE_CLAUDE_STATE;
const load = () => JSON.parse(fs.readFileSync(statePath, "utf8"));
const save = (state) => fs.writeFileSync(statePath, JSON.stringify(state));
const args = process.argv.slice(2);
fs.appendFileSync(process.env.FAKE_CLAUDE_LOG, JSON.stringify({ args, secret: process.env.MCP_CLIENT_SECRET ?? null }) + "\n");

if (args[0] === "mcp") {
  const state = load();
  const name = args.at(-1);
  if (args[1] === "add") {
    const [server, url] = args.slice(-2);
    state.servers.push({ name: server, status: "needs-auth", config: { type: "http", url, headers: { "X-Key": "fake-header-secret" } }, scope: "user" });
  } else if (!state.servers.some((s) => s.name === name)) {
    console.error(`No MCP server named "${name}". Configured servers: ${state.servers.map((s) => s.name).join(", ")}`);
    process.exit(1);
  } else if (args[1] === "remove") {
    state.servers = state.servers.filter((s) => s.name !== name);
  } else if (args[1] === "logout") {
    state.servers.find((s) => s.name === name).status = "needs-auth";
  }
  save(state);
  console.log("done");
  process.exit(0);
}

const answer = (request_id, response) => console.log(JSON.stringify({ type: "control_response", response: { subtype: "success", request_id, response } }));
const refuse = (request_id, error) => console.log(JSON.stringify({ type: "control_response", response: { subtype: "error", request_id, error } }));
const flows = new Map();
for await (const line of readline.createInterface({ input: process.stdin })) {
  const { request_id, request } = JSON.parse(line);
  const state = load();
  const server = state.servers.find((s) => s.name === request.serverName);
  if (request.subtype === "initialize") answer(request_id, { commands: [] });
  else if (request.subtype === "mcp_status") answer(request_id, { mcpServers: state.servers });
  else if (request.subtype === "mcp_authenticate") {
    if (!server) refuse(request_id, `Server not found: ${request.serverName}`);
    else {
      const flow = `state-${request.serverName}-${Date.now()}`;
      flows.set(request.serverName, { flow, redirect: request.redirectUri });
      answer(request_id, { authUrl: `https://auth.example/authorize?redirect_uri=${encodeURIComponent(request.redirectUri)}&state=${flow}`, requiresUserAction: true, state: flow });
    }
  } else if (request.subtype === "mcp_oauth_callback_url") {
    const started = flows.get(request.serverName);
    const url = new URL(request.callbackUrl);
    if (!started || url.searchParams.get("state") !== started.flow || !request.callbackUrl.startsWith(started.redirect)) refuse(request_id, "Callback URL not accepted: OAuth state mismatch");
    else if (!url.searchParams.get("code")) refuse(request_id, "the sign-in was refused");
    else {
      server.status = "connected";
      save(state);
      answer(request_id);
    }
  }
}
