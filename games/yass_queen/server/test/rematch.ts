// Rematch: after an online game, either player asks; the other says yes or no. A yes deals a new
// game straight away (no code) with the loser going first, and it counts in their record.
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
const YQ = "yass-queen";
const simon = await signup("Simon"), ana = await signup("Ana"), zed = await signup("Zed");
const code = (await call(simon, YQ, "create_invite")).d.code;
await call(ana, YQ, "join_invite", { code, name: "Ana" });
const g1 = (await call(simon, YQ, "respond_invite", { code, accept: true })).d.game_id;
check((await call(simon, YQ, "rematch", { game_id: g1 })).s === 400, "no rematch before the game is over");
await call(ana, YQ, "resign", { game_id: g1 });   // Simon wins, Ana loses
check((await call(zed, YQ, "rematch", { game_id: g1 })).s === 404, "someone else can't ask");
let st = await call(ana, YQ, "rematch_status", { game_id: g1 });
check(st.d.status === "none" && st.d.name === "Simon", "nothing asked yet");
// Simon (the winner) asks; Ana is told and says no.
check((await call(simon, YQ, "rematch", { game_id: g1 })).d.status === "asked_by_me", "Simon asks for a rematch");
check((await call(simon, YQ, "rematch_status", { game_id: g1 })).d.status === "asked_by_me", "Simon: waiting");
st = await call(ana, YQ, "rematch_status", { game_id: g1 });
check(st.d.status === "asked_by_them" && st.d.name === "Simon", "Ana: Simon wants a rematch");
let l = await call(ana, "invites", "list", { game: "yass_queen" });
check(l.d.sent.length === 1 && l.d.sent[0].rematch && l.d.sent[0].status === "pending" && l.d.sent[0].guest_name === "Simon", "it's in Ana's Your games too, as a rematch");
check((await call(ana, YQ, "rematch_answer", { game_id: g1, accept: false })).d.status === "declined", "Ana says no");
check((await call(simon, YQ, "rematch_status", { game_id: g1 })).d.status === "declined", "Simon sees: not now");
// Simon asks again; this time Ana says yes from Your games.
await call(simon, YQ, "rematch", { game_id: g1 });
l = await call(ana, "invites", "list", { game: "yass_queen" });
const rc = l.d.sent.find((i: any) => i.status === "pending").code;
const yes = await call(ana, YQ, "respond_invite", { code: rc, accept: true });
check(yes.s === 200 && yes.d.status === "accepted" && yes.d.game_id, "Ana says yes: a new game, no code");
st = await call(simon, YQ, "rematch_status", { game_id: g1 });
check(st.d.status === "accepted" && st.d.game_id === yes.d.game_id, "Simon is taken to the same new game");
const g2 = yes.d.game_id;
let view = await call(ana, YQ, "state", { game_id: g2 });
check(view.s === 200 && view.d.my_turn !== false && (view.d.view?.turn ?? view.d.view?.current ?? 0) === 0, "Ana (the loser) goes first " + JSON.stringify({ my_turn: view.d.my_turn, turn: view.d.view?.turn }));
check((await call(simon, YQ, "rematch", { game_id: g1 })).d.status === "accepted", "asking again just finds the game");
// Both ask at once on the next game: the second ask is a yes.
await call(simon, YQ, "resign", { game_id: g2 });   // Ana wins this one
await call(ana, YQ, "rematch", { game_id: g2 });
const both = await call(simon, YQ, "rematch", { game_id: g2 });
check(both.d.status === "accepted" && both.d.game_id, "both asked: the game starts");
const g3 = both.d.game_id;
view = await call(simon, YQ, "state", { game_id: g3 });
check((view.d.view?.turn ?? 0) === 0, "Simon (who lost game 2) goes first");
// Cancel
await call(ana, YQ, "resign", { game_id: g3 });
await call(ana, YQ, "rematch", { game_id: g3 });
await call(ana, YQ, "rematch_cancel", { game_id: g3 });
check((await call(simon, YQ, "rematch_status", { game_id: g3 })).d.status === "none", "Ana took it back");
// Records include the rematches.
const rec = await call(simon, "invites", "record", { game: "yass_queen", game_id: g3 });
check(rec.d.game.w === 2 && rec.d.game.l === 1, "Simon vs Ana: 2-1, rematches counted " + JSON.stringify(rec.d.game));
srv.kill();
console.log(fails ? `REMATCH FAILED (${fails})` : "REMATCH OK");
process.exit(fails ? 1 : 0);
