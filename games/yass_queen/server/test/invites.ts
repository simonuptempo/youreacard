// Invites without waiting screens: the host makes a code and leaves, the guest enters it and
// leaves, later the host sees the request and lets them in, and the guest finds the game.
import { spawn } from "node:child_process";
const srv = spawn("node", ["--experimental-strip-types", "--no-warnings", "run_server.ts"], { stdio: ["ignore", "pipe", "inherit"] });
await new Promise((r) => srv.stdout!.once("data", r));
const BASE = "http://127.0.0.1:54321";
let fails = 0;
const check = (ok: boolean, m: string) => { console.log((ok ? "ok   " : "FAIL ") + m); if (!ok) fails++; };
const signup = async (name: string) => (await (await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ data: { display_name: name } }) })).json()).access_token;
const call = async (tok: string, fn: string, action: string, body: any = {}) => {
  const r = await fetch(`${BASE}/functions/v1/${fn}`, { method: "POST", headers: { Authorization: "Bearer " + tok }, body: JSON.stringify({ ...body, action }) });
  return { s: r.status, d: await r.json() };
};
const host = await signup("Simon"), guest = await signup("Charlotte"), other = await signup("Zed");
const G = { game: "yass_queen" };
const code = (await call(host, "yass-queen", "create_invite")).d.code;
let l = await call(host, "invites", "list", G);
check(l.s === 200 && l.d.sent.length === 1 && l.d.sent[0].status === "open", "host sees the code they sent, waiting");
// guest joins, then closes the app
check((await call(guest, "yass-queen", "join_invite", { code, name: "Charlotte" })).s === 200, "guest enters the code");
l = await call(guest, "invites", "list", G);
check(l.d.asked.length === 1 && l.d.asked[0].status === "pending" && l.d.asked[0].host_name === "Simon", "guest sees: waiting for Simon");
l = await call(host, "invites", "list", G);
check(l.d.sent[0].status === "pending" && l.d.sent[0].guest_name === "Charlotte", "host (back later) sees: Charlotte wants to join");
check((await call(other, "invites", "list", G)).d.sent.length === 0, "someone else sees nothing");
// withdraw and re-join
await call(guest, "invites", "withdraw", { ...G, code });
check((await call(host, "invites", "list", G)).d.sent[0].status === "open", "guest withdrew: the code is open again");
await call(guest, "yass-queen", "join_invite", { code, name: "Charlotte" });
const acc = await call(host, "yass-queen", "respond_invite", { code, accept: true });
check(acc.s === 200 && acc.d.game_id, "host lets them in from the list");
l = await call(guest, "invites", "list", G);
check(l.d.asked[0].status === "accepted" && l.d.asked[0].game_id === acc.d.game_id, "guest sees: you're in");
const mg = await call(guest, "yass-queen", "my_games");
check(mg.d.games.some((g: any) => g.game_id === acc.d.game_id), "the game is in the guest's Your games");
check((await call(host, "invites", "list", { game: "nope" })).s === 400, "unknown game refused");
srv.kill();
console.log(fails ? `INVITES FAILED (${fails})` : "INVITES OK");
process.exit(fails ? 1 : 0);
