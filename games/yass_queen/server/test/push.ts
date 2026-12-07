// The push function against the stand-in database and a fake Apple server: who gets told it's
// their turn, how many games the badge counts, once per move, never for under-13 accounts, and
// nothing at all until Apple's key is set.
import { register } from "node:module";
register("./loader.mjs", import.meta.url);
const env: Record<string, string> = { SUPABASE_URL: "mock", SUPABASE_SERVICE_ROLE_KEY: "mock" };
(globalThis as any).Deno = { env: { get: (k: string) => env[k] }, serve: (h: any) => { (globalThis as any).__handler = h; } };
const { tables } = await import("./mock_supabase.ts");
await import("../../../../server/functions/push/index.ts");
const handler = (globalThis as any).__handler;
let fails = 0;
const check = (ok: boolean, m: string) => { console.log((ok ? "ok   " : "FAIL ") + m); if (!ok) fails++; };

// A fake Apple: records each notification and checks the signed token.
const kp = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", kp.privateKey));
const pem = "-----BEGIN PRIVATE KEY-----\n" + btoa(String.fromCharCode(...pkcs8)).replace(/(.{64})/g, "$1\n") + "\n-----END PRIVATE KEY-----";
const sent: any[] = [];
let sandboxOnly = new Set<string>();
const realFetch = globalThis.fetch;
globalThis.fetch = (async (url: any, init: any) => {
  const u = String(url);
  if (!u.includes("push.apple.com")) return realFetch(url, init);
  const token = u.split("/device/")[1];
  const sandbox = u.includes("sandbox");
  const [h, b, sig] = String(init.headers.authorization).replace("bearer ", "").split(".");
  const raw = Uint8Array.from(atob(sig.replace(/-/g, "+").replace(/_/g, "/") + "==".slice(0, (4 - sig.length % 4) % 4)), (c) => c.charCodeAt(0));
  const good = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, kp.publicKey, raw, new TextEncoder().encode(`${h}.${b}`));
  if (!good) return new Response(JSON.stringify({ reason: "InvalidProviderToken" }), { status: 403 });
  if (token === "dead".repeat(16)) return new Response(JSON.stringify({ reason: "Unregistered" }), { status: 410 });
  if (sandboxOnly.has(token) !== sandbox) return new Response(JSON.stringify({ reason: "BadDeviceToken" }), { status: 400 });
  sent.push({ token, sandbox, topic: init.headers["apns-topic"], payload: JSON.parse(init.body) });
  return new Response("", { status: 200 });
}) as any;

const call = async (body: any, token = "") => {
  const r = await handler(new Request("http://x/functions/v1/push", { method: "POST", headers: token ? { Authorization: "Bearer " + token } : {}, body: JSON.stringify(body) }));
  return { s: r.status, d: await r.json() };
};
const user = (id: string, name: string, kid = false) => {
  tables.users.push({ id, token: "tok-" + id });
  tables.profiles.push({ id, display_name: name, kid });
};
user("ana", "Anna"); user("dan", "Dan"); user("kid", "Sneaky Fox", true);
const tokA = "a1".repeat(32), tokD = "d4".repeat(32);

// Register devices.
check((await call({ action: "register", token: tokA }, "tok-ana")).d.registered === true, "Anna's phone registers");
check((await call({ action: "register", token: tokD.toUpperCase() }, "tok-dan")).d.registered === true, "Dan's phone registers");
check((await call({ action: "register", token: "k1".repeat(32) }, "tok-kid")).d.registered === false, "an under-13 account isn't registered");
check((await call({ action: "register", token: tokA })).s === 401, "registering needs a signed-in player");
sandboxOnly = new Set([tokD]);   // Dan's phone runs an Xcode build

// Games: Gem Heist (Anna's turn), Yass Queen (Dan's turn), War and Piece (either player).
tables.games.push({ id: "g1", seat0: "ana", seat1: "dan", current_seat: 0, status: "active", move_count: 5 });
tables.yq_games.push({ id: "y1", seat0: "dan", seat1: "ana", current_seat: 0, status: "active", move_count: 3 });
tables.wp_games.push({ id: "w1", seat0: "ana", seat1: "dan", current_seat: 2, status: "active", move_count: 1 });
tables.ds_games.push({ id: "d1", seat0: "ana", seat1: "dan", current_seat: 1, status: "finished", move_count: 9 });
check((await call({ action: "badge" }, "tok-ana")).d.badge === 2, "Anna's badge: Gem Heist + War and Piece (finished games don't count)");
check((await call({ action: "badge" }, "tok-dan")).d.badge === 2, "Dan's badge: Yass Queen + War and Piece");

// No key yet: nothing is sent, nothing breaks.
let r = await call({ action: "turn", table: "games", game_id: "g1", old_seat: 1, move_count: 5 });
check(r.s === 200 && r.d.sent === 0 && sent.length === 0, "without Apple's key: nothing sent, no error");
tables.push_sent.length = 0;

env.APNS_KEY = pem; env.APNS_KEY_ID = "ABC123DEFG"; env.APNS_TEAM_ID = "TEAM123456";
// Dan moved in Gem Heist; now it's Anna's turn.
r = await call({ action: "turn", table: "games", game_id: "g1", old_seat: 1, move_count: 5 });
check(r.d.sent === 1 && sent.length === 1, "Anna is told it's her turn");
const n = sent[0];
check(n.token === tokA && n.sandbox === false && n.topic === "com.simonuptempo.youreacard", "to Anna's phone, App Store server, the app's bundle");
check(n.payload.aps.alert.title === "Your turn in Gem Heist" && n.payload.aps.alert.body === "Dan made a move.", "message: " + JSON.stringify(n.payload.aps.alert));
check(n.payload.aps.badge === 2 && n.payload.game === "gem_heist" && n.payload.game_id === "g1", "badge 2, and which game");
// Same move reported again: once only.
r = await call({ action: "turn", table: "games", game_id: "g1", old_seat: 1, move_count: 5 });
check(r.d.sent === 0 && sent.length === 1, "the same move never notifies twice");
// Anna moves in Yass Queen... it's Dan's turn there already: Dan's phone is an Xcode build.
tables.yq_games[0].move_count = 4;
r = await call({ action: "turn", table: "yq_games", game_id: "y1", old_seat: 1, move_count: 4 });
check(r.d.sent === 1 && sent[1].token === tokD && sent[1].sandbox === true, "Dan's Xcode build gets it via Apple's test server");
check(tables.push_tokens.find((t: any) => t.token === tokD).sandbox === true, "...and we remember that");
// War and Piece: was "either", still "either": nobody newly waiting.
tables.wp_games[0].move_count = 2;
r = await call({ action: "turn", table: "wp_games", game_id: "w1", old_seat: 2, move_count: 2 });
check(r.d.sent === 0, "no ping when you could already move");
// From Dan's turn to "either": Anna newly can, Dan already could.
tables.wp_games[0].move_count = 3;
r = await call({ action: "turn", table: "wp_games", game_id: "w1", old_seat: 1, move_count: 3 });
check(r.d.sent === 1 && sent[2].token === tokA && sent[2].payload.aps.alert.title === "Your turn in War and Piece", "War and Piece: only the player who couldn't move before");
// Finished games and made-up games: nothing.
r = await call({ action: "turn", table: "ds_games", game_id: "d1", old_seat: 0, move_count: 9 });
check(r.d.sent === 0, "finished game: nothing");
check((await call({ action: "turn", table: "users", game_id: "x" })).s === 400, "unknown table refused");
// A phone that's gone away is forgotten.
await call({ action: "register", token: "dead".repeat(16) }, "tok-ana");
tables.games[0].move_count = 6; tables.games[0].current_seat = 0;
r = await call({ action: "turn", table: "games", game_id: "g1", old_seat: 1, move_count: 6 });
check(!tables.push_tokens.some((t: any) => t.token === "dead".repeat(16)), "Apple says a phone is gone: its token is deleted");
check((await call({ action: "unregister", token: tokA }, "tok-ana")).s === 200 && !tables.push_tokens.some((t: any) => t.token === tokA), "signing out removes the phone");
// Invites: Dan enters Anna's code; later she lets him in.
await call({ action: "register", token: tokA }, "tok-ana");
sent.length = 0;
tables.yq_invites.push({ code: "HM8NR4", host: "ana", guest: "dan", guest_name: "Dan", status: "pending", game_id: null });
r = await call({ action: "invite", table: "yq_invites", code: "HM8NR4" });
check(r.d.sent === 1 && sent[0].token === tokA && sent[0].payload.aps.alert.title === "Dan wants to join", "Anna hears Dan entered her code: " + JSON.stringify(sent[0]?.payload.aps.alert));
check((await call({ action: "invite", table: "yq_invites", code: "HM8NR4" })).d.sent === 0, "...once");
tables.yq_invites[0].status = "accepted"; tables.yq_invites[0].game_id = "y1";
r = await call({ action: "invite", table: "yq_invites", code: "HM8NR4" });
check(r.d.sent === 1 && sent[1].token === tokD && sent[1].payload.aps.alert.body === "Anna let you into their Yass Queen game.", "Dan hears he's in: " + JSON.stringify(sent[1]?.payload.aps.alert));
check((await call({ action: "invite", table: "games", code: "x" })).s === 400, "unknown invite table refused");
console.log(fails ? `PUSH FAILED (${fails})` : "PUSH OK");
process.exit(fails ? 1 : 0);
