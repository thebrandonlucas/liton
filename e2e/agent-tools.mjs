// node e2e/agent-tools.mjs, after `zig build daemon cli`: a room agent's
// session acting through the daemon's MCP face, as far as the agent's role
// allows, against a daemon on a free port with a fresh database that
// requires pairing, the mock's agents answering. Asked in a room to file
// something as a ticket, an agent whose role has tickets.v1 files it, and
// one whose role hasn't is refused. The face itself answers token devices
// alone, each with the tools of its role. A spreadsheet attached to a
// mention is named to the agent, which reads it as CSV with read_file, and
// an agent asked for a quote attaches a PDF it makes to its reply. A chat
// message takes a PDF as itself and a spreadsheet or an archive as its
// text. What is decided in one thread an agent saves as a note of the room,
// which it is given in the room's next threads, and search_messages
// searches the room.
import { execFile, spawn } from "node:child_process";
import assert from "node:assert/strict";
import fs from "node:fs";
import net from "node:net";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import zlib from "node:zlib";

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
// A ZIP archive of `files`, each compressed with DEFLATE, as Excel writes one.
const zipped = (files) => {
  const half = (n) => Buffer.from([n & 255, (n >> 8) & 255]);
  const word = (n) => { const b = Buffer.alloc(4); b.writeUInt32LE(n >>> 0); return b; };
  const locals = [], central = [];
  let offset = 0;
  for (const [name, text] of Object.entries(files)) {
    const bytes = Buffer.from(text), packed = zlib.deflateRawSync(bytes), named = Buffer.from(name);
    const common = Buffer.concat([half(20), half(0), half(8), half(0), half(0x21), word(zlib.crc32(bytes)), word(packed.length), word(bytes.length), half(named.length), half(0)]);
    const local = Buffer.concat([word(0x04034b50), common, named, packed]);
    central.push(Buffer.concat([word(0x02014b50), half(20), common, half(0), half(0), half(0), word(0), word(offset), named]));
    locals.push(local);
    offset += local.length;
  }
  const directory = Buffer.concat(central);
  return Buffer.concat([...locals, directory, word(0x06054b50), half(0), half(0), half(central.length), half(central.length), word(directory.length), word(offset), half(0)]);
};
const spreadsheet = zipped({
  "xl/workbook.xml": '<workbook><sheets><sheet name="Prices" sheetId="1" r:id="rId1"/></sheets></workbook>',
  "xl/_rels/workbook.xml.rels": '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>',
  "xl/sharedStrings.xml": "<sst><si><t>Item</t></si><si><t>Price</t></si><si><t>Bolt</t></si></sst>",
  "xl/worksheets/sheet1.xml": '<worksheet><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row><row r="2"><c r="A2" t="s"><v>2</v></c><c r="B2"><v>0.25</v></c></row></sheetData></worksheet>',
});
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
    assert.deepEqual(listed.at(-1).People.agents.map((agent) => agent.can), [["List tickets", "Read a ticket", "Create tickets", "Comment on tickets", "Move tickets", "List rooms", "Read files in rooms", "Attach files to replies", "Read room notes", "Save room notes", "Search rooms", "Post in rooms"], ["List rooms", "Read files in rooms", "Attach files to replies", "Read room notes", "Save room notes", "Search rooms"]]);
    assert.equal(listed.at(-1).People.people.find((person) => person.id === scout).role, "triage");
  });
  await step("the MCP face answers a token device alone, each with the tools of its role, and refuses the rest", async () => {
    assert.equal((await mcp("", 1, "tools/list")).status, 401);
    assert.equal((await fetch(`${daemon}/liton/v1/mcp`, { headers: { Authorization: `Bearer ${owner}` } })).status, 405);
    const hello = await mcp(staff, 1, "initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "e2e", version: "1" } });
    assert.deepEqual([hello.result.protocolVersion, hello.result.capabilities], ["2025-06-18", { tools: { listChanged: false } }]);
    assert.equal((await fetch(`${daemon}/liton/v1/mcp`, { method: "POST", headers: { "Content-Type": "application/json", Authorization: `Bearer ${staff}` }, body: JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) })).status, 202);
    assert.deepEqual((await mcp(staff, 2, "tools/list")).result.tools.map((tool) => tool.name), ["list_rooms", "read_file", "attach_file", "read_notes", "save_note", "search_messages", "send_message"]);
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
    assert.match(timeline.find((e) => e.Entry?.event.UserMessage).Entry.event.UserMessage.text, /Your liton tools act as you, as far as your role allows: list tickets, read a ticket, create tickets, comment on tickets, move tickets, list rooms, read files in rooms, attach files to replies, read room notes, save room notes, search rooms, post in rooms\./);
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
    assert.deepEqual(listed.at(-1).People.agents.find((agent) => agent.person === desk).can, ["List tickets", "Read a ticket", "Create tickets", "Comment on tickets", "Move tickets", "List rooms", "Read files in rooms", "Attach files to replies", "Read room notes", "Save room notes", "Search rooms"]);
  });
  await step("a spreadsheet attached to a mention is named to the agent by its id, which reads it as CSV, and downloads by its name", async () => {
    const sent = await call(staff, "rooms.v1", { Send: { room_id: "front-desk", text: "@Scout update the prices", place: "TopLevel", mentions: [scout], files: [{ File: { name: "prices.xlsx", mime_type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", data: spreadsheet.toString("base64") } }] } });
    const root = sent.Ok.Sent.message_id;
    const [messages] = await polled(staff, ["rooms.v1", "messages/front-desk"]);
    const [file] = messages.map((e) => e.RoomEntry?.event.Posted).find((posted) => posted?.id === root).files;
    assert.deepEqual([file.name, file.size], ["prices.xlsx", spreadsheet.length]);
    const prompts = [];
    for (const shown of (await call(owner, "chat.v1", "ListSessions")).Ok.Sessions.filter((shown) => shown.title === "Scout in #Front desk")) {
      const [timeline] = await polled(owner, ["chat.v1", `timeline/${shown.id}`]);
      prompts.push(...timeline.flatMap((e) => (e.Entry?.event.UserMessage ? [e.Entry.event.UserMessage.text] : [])));
    }
    assert.ok(prompts.some((prompt) => prompt.endsWith(`Dana: @Scout update the prices\n[Dana attached prices.xlsx, file_id ${file.id}]`)), prompts.join("\n---\n"));
    const read = await mcp(staff, 6, "tools/call", { name: "read_file", arguments: { file_id: file.id } });
    assert.deepEqual([read.result.isError, read.result.content[0].text], [false, `prices.xlsx, ${spreadsheet.length} bytes:\n\n## Sheet Prices\nItem,Price\nBolt,0.25`]);
    assert.equal((await mcp(staff, 7, "tools/call", { name: "read_file", arguments: { file_id: "nothing" } })).result.isError, true);
    const download = await fetch(`${daemon}/liton/v1/room-files/${file.id}`, { headers: { Authorization: `Bearer ${staff}` } });
    assert.deepEqual([download.status, download.headers.get("content-disposition"), Buffer.from(await download.arrayBuffer()).equals(spreadsheet)], [200, 'attachment; filename="prices.xlsx"', true]);
    const preview = await fetch(`${daemon}/liton/v1/room-files/${file.id}/preview`, { headers: { Authorization: `Bearer ${staff}` } });
    const page = await preview.text();
    assert.deepEqual([preview.status, preview.headers.get("content-type"), preview.headers.get("content-disposition"), preview.headers.get("content-security-policy")], [200, "text/html; charset=utf-8", "inline", "default-src 'none'; style-src 'unsafe-inline'; sandbox"]);
    assert.ok(page.endsWith("<table><caption>Prices</caption><tr><th>Item</th><th>Price</th></tr><tr><td>Bolt</td><td>0.25</td></tr></table>"), page);
  });
  await step("a chat message takes a PDF, a spreadsheet and a ZIP archive: the session gets the spreadsheet and the archive as their text, named for them, and the PDF as itself, which downloads by its name; another file is refused", async () => {
    const session_id = (await call(owner, "chat.v1", { Create: { place: { Workspace: "main" }, agent: "claude", prompt: "" } })).Ok.Started.session_id;
    const pdf = Buffer.from("%PDF-1.4\n%%EOF\n");
    const archive = zipped({ "prices.xlsx": spreadsheet, "logo.png": Buffer.from([0x89, 0x50, 0x4e, 0x47]) });
    const attachments = [{ File: { name: "brief.pdf", mime_type: "application/pdf", data: pdf.toString("base64") } }, { File: { name: "prices.xlsx", mime_type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", data: spreadsheet.toString("base64") } }, { File: { name: "files.zip", mime_type: "application/zip", data: archive.toString("base64") } }];
    assert.deepEqual(await call(owner, "chat.v1", { SendMessage: { session_id, text: "Check the prices", attachments } }), { Ok: "Accepted" });
    let sent;
    for (const begin = Date.now(); !(sent = (await call(owner, "chat.v1", { WatchSession: { session_id, after: 0 } })).Ok.Entries.map((e) => e.event.UserMessage).find((m) => m?.text === "Check the prices")); await new Promise((r) => setTimeout(r, 200))) {
      if (Date.now() - begin > 5000) throw new Error("no message Check the prices");
    }
    assert.deepEqual(sent.attachments.map((a) => Object.keys(a)[0] + " " + (a.File ?? a.Text).name), ["File brief.pdf", "Text prices.xlsx", "Text files.zip"]);
    const fetched = (id) => fetch(`${daemon}/liton/v1/attachments/${id}`, { headers: { Authorization: `Bearer ${owner}` } });
    const text = await fetched(sent.attachments[1].Text.id);
    assert.deepEqual([text.headers.get("content-type"), await text.text()], ["text/plain; charset=utf-8", "## Sheet Prices\nItem,Price\nBolt,0.25"]);
    assert.equal(await (await fetched(sent.attachments[2].Text.id)).text(), "Files:\n- prices.xlsx\n- logo.png (an image, not unpacked)\n\n==> prices.xlsx <==\n## Sheet Prices\nItem,Price\nBolt,0.25");
    const download = await fetched(sent.attachments[0].File.id);
    assert.deepEqual([download.status, download.headers.get("content-type"), download.headers.get("content-disposition"), Buffer.from(await download.arrayBuffer()).equals(pdf)], [200, "application/pdf", 'attachment; filename="brief.pdf"', true]);
    const refused = await call(owner, "chat.v1", { SendMessage: { session_id, text: "Run it", attachments: [{ File: { name: "setup.exe", mime_type: "application/x-msdownload", data: "TVo=" } }] } });
    assert.deepEqual(refused.Err, { code: "BadRequest", message: "a chat message takes images, text files, PDFs, Word (.docx), Excel (.xlsx) and PowerPoint (.pptx) files and ZIP archives, and setup.exe is none of these" });
  });
  await step("an agent asked for a quote makes a PDF and attaches it to its reply, which downloads from the thread; outside a session's thread attach_file says why", async () => {
    const root = await mention("@Scout send me a quote for 4 bolts");
    assert.equal(await answered(root), "Here is the quote.");
    const reply = (await thread(root)).map((event) => event?.Posted).find((posted) => posted?.author === scout);
    assert.deepEqual(reply.files.map((file) => [file.name, file.mime_type]), [["quote.pdf", "application/pdf"]]);
    const download = await fetch(`${daemon}/liton/v1/room-files/${reply.files[0].id}`, { headers: { Authorization: `Bearer ${staff}` } });
    const pdf = Buffer.from(await download.arrayBuffer());
    assert.deepEqual([download.status, download.headers.get("content-disposition"), pdf.subarray(0, 8).toString(), pdf.length], [200, 'attachment; filename="quote.pdf"', "%PDF-1.4", reply.files[0].size]);
    assert.ok(pdf.toString("latin1").includes("(Quote) Tj"));
    // Shown in place, in the browser's viewer, which a sandbox would block.
    const preview = await fetch(`${daemon}/liton/v1/room-files/${reply.files[0].id}/preview`, { headers: { Authorization: `Bearer ${staff}` } });
    assert.deepEqual([preview.status, preview.headers.get("content-type"), preview.headers.get("content-disposition"), preview.headers.get("content-security-policy"), Buffer.from(await preview.arrayBuffer()).equals(pdf)], [200, "application/pdf", "inline", "frame-ancestors 'self'", true]);
    const outside = await mcp(staff, 8, "tools/call", { name: "attach_file", arguments: { name: "notes.md", content: "# Notes" } });
    assert.deepEqual([outside.result.isError, outside.result.content[0].text], [true, "attach_file attaches a file to your reply in a room's thread, so it works in a room agent's session alone"]);
    // A spreadsheet's rows run past 64 KB; the face reads the message whole.
    const rows = Array.from({ length: 3000 }, (_, i) => [`Company ${i}`, "Flagler", String(1985 + (i % 40))]);
    const big = await mcp(staff, 9, "tools/call", { name: "attach_file", arguments: { name: "leads.xlsx", sheets: [{ name: "Leads", rows }] } });
    assert.ok(JSON.stringify(rows).length > 64 * 1024);
    assert.equal(big.result.content[0].text, outside.result.content[0].text);
  });
  await step("an agent saves what was decided in one thread as a note of the room, and asked in a new thread for what was already set, lists it and where it came from", async () => {
    const decided = await mention("@Scout remember: bolts are 0.25 each, prices in euros");
    assert.equal(await answered(decided), "Noted.");
    const [[notes]] = (await polled(staff, ["rooms.v1", "notes/front-desk"])).map((events) => events.map((e) => e.Notes));
    assert.deepEqual(notes.map((note) => [note.text, note.by, note.root]), [["bolts are 0.25 each, prices in euros", scout, decided]]);
    const asked = await mention("@Scout list the bolts with the parameters we have already set");
    assert.match(await answered(asked), new RegExp(`^From the room's notes, saved in its other threads:\\nThe notes kept in #Front desk, each with its note_id:\\n- bolts are 0\\.25 each, prices in euros \\[note_id ${notes[0].id}\\] \\(Scout, \\d{4}-\\d\\d-\\d\\d, in the thread "@Scout remember: bolts are 0\\.25 each, prices in euros"\\)$`));
    const prompts = [];
    for (const shown of (await call(owner, "chat.v1", "ListSessions")).Ok.Sessions.filter((shown) => shown.title === "Scout in #Front desk")) {
      const [timeline] = await polled(owner, ["chat.v1", `timeline/${shown.id}`]);
      prompts.push(...timeline.flatMap((e) => (e.Entry?.event.UserMessage ? [e.Entry.event.UserMessage.text] : [])));
    }
    const opening = prompts.find((prompt) => prompt.endsWith("Dana: @Scout list the bolts with the parameters we have already set"));
    assert.match(opening, /save each decision, parameter and standing instruction agreed here as a note of the room with save_note/);
    assert.match(opening, /\n\nThe notes kept in #Front desk:\n- bolts are 0\.25 each, prices in euros \(Scout, [-\d]+, in the thread "@Scout remember: bolts are 0\.25 each, prices in euros"\)\n\nYour latest other threads in #Front desk, the latest first:\n- Asked: @Scout remember: bolts are 0\.25 each, prices in euros\n  You answered: Noted\.\n/);
  });
  await step("the room's members see and keep its notes too, and search_messages finds what was said and the files carried", async () => {
    assert.deepEqual(await call(staff, "rooms.v1", { SaveNote: { room_id: "front-desk", note_id: "", text: "Closed on Sundays" } }), { Ok: "Accepted" });
    const notes = async () => (await polled(staff, ["rooms.v1", "notes/front-desk"]))[0].at(-1).Notes;
    const added = (await notes()).find((note) => note.text === "Closed on Sundays");
    assert.equal(added.root, "");
    assert.deepEqual(await call(staff, "rooms.v1", { SaveNote: { room_id: "front-desk", note_id: added.id, text: "Closed on Sundays and Mondays" } }), { Ok: "Accepted" });
    assert.deepEqual((await notes()).map((note) => note.text), ["bolts are 0.25 each, prices in euros", "Closed on Sundays and Mondays"]);
    assert.deepEqual(await call(staff, "rooms.v1", { SaveNote: { room_id: "front-desk", note_id: added.id, text: "" } }), { Ok: "Accepted" });
    assert.deepEqual(await call(staff, "rooms.v1", { SaveNote: { room_id: "front-desk", note_id: added.id, text: "" } }), { Ok: { Rejected: `there is no note ${added.id} in this room` } });
    assert.deepEqual((await notes()).map((note) => note.text), ["bolts are 0.25 each, prices in euros"]);
    const searched = async (id, args) => (await mcp(staff, id, "tools/call", { name: "search_messages", arguments: args })).result;
    const bolts = await searched(10, { query: "Bolts EUROS", room_id: "front-desk" });
    assert.deepEqual([bolts.isError, bolts.content[0].text.split("\n")[0]], [false, "In #Front desk, the latest first:"]);
    assert.match(bolts.content[0].text, /, at the top level, Dana at [-\dT:.Z]+: @Scout remember: bolts are 0\.25 each, prices in euros$/m);
    assert.match((await searched(11, { query: "prices.xlsx", room_id: "front-desk" })).content[0].text, /@Scout update the prices \[files: prices\.xlsx, file_id \w+\]$/m);
    assert.deepEqual((await searched(12, { query: "nothing like this" , room_id: "front-desk" })).content[0].text, "Nothing in #Front desk says that.");
    assert.deepEqual([(await searched(13, { query: "bolts" })).isError, (await searched(14, { query: "bolts", room_id: "nowhere" })).content[0].text], [true, "there is no room nowhere"]);
    assert.equal((await mcp(staff, 15, "tools/call", { name: "read_notes", arguments: {} })).result.isError, true);
  });
  await step("an agent's reply in a thread you started reaches your inbox and counts for you in its room and its thread until you open the thread", async () => {
    const root = await mention("@Scout send me a quote for 4 bolts");
    // The owner watches for the reply, which leaves the staff member's unseen.
    for (const begin = Date.now(); ; await new Promise((r) => setTimeout(r, 300))) {
      const [entries] = await polled(owner, ["rooms.v1", `thread/front-desk/${root}`]);
      if (entries.some((e) => e.RoomEntry?.event.Posted?.author === scout)) break;
      if (Date.now() - begin > 20000) throw new Error("no answer from Scout after 20 s");
    }
    const front_desk = (events) => events.at(-1).Rooms.find((room) => room.id === "front-desk");
    const [inbox, listed] = await polled(staff, ["rooms.v1", "inbox"], ["rooms.v1", "rooms"]);
    assert.ok(inbox.some((e) => e.RoomEntry.event.Posted.author === scout && e.RoomEntry.event.Posted.place.Reply?.root === root));
    assert.deepEqual(front_desk(listed).unread_threads.find((unread) => unread.root === root), { root, mentions: 1 });
    assert.ok(front_desk(listed).unread.Counted.mentions >= 1);
    assert.equal(front_desk((await polled(owner, ["rooms.v1", "rooms"]))[0]).unread_threads?.find((unread) => unread.root === root), undefined);
    await thread(root);
    assert.equal(front_desk((await polled(staff, ["rooms.v1", "rooms"]))[0]).unread_threads.find((unread) => unread.root === root), undefined);
  });
} catch (error) {
  fail(error);
}
console.log("ok: a room agent's tools");
process.exit(0);
