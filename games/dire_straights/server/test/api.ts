// Two players play a whole online Dire Straights game through the real function and a
// mock database: invite, join, accept, every turn, the final pass (both pick), results.
// Checks the other hand and the face-down pile stay hidden, and out-of-turn moves fail.
// Run: node --experimental-strip-types --no-warnings api.ts
import { register } from "node:module";
register("./loader.mjs", import.meta.url);
(globalThis as any).Deno = { env: { get: () => "mock" }, serve: (h: any) => { (globalThis as any).__handler = h; } };
const { serve } = await import("./mock_supabase.ts");
await import("../functions/dire-straights/index.ts");
const srv = serve((globalThis as any).__handler, 54321);
const { signup, call } = await import("./client.ts");

let fails = 0;
const check = (ok: boolean, what: string) => { if (!ok) { fails++; console.log("FAIL:", what); } };

const ana = await signup("Ana", "ana@example.com");
const ben = await signup("Ben", "ben@example.com");
const inv = await call(ana, "create_invite");
const code = inv.data.code;
check(!!code, "invite code");
const j = await call(ben, "join_invite", { code, name: "Ben" });
check(j.data.status === "pending" && j.data.host_name === "Ana", "Ben joins");
const acc = await call(ana, "respond_invite", { code, accept: true });
const id = acc.data.game_id;
check(!!id, "game made");
const tok = [ana, ben];

let s0 = (await call(ana, "state", { game_id: id })).data;
check(s0.view.hands[0].length === 20 && s0.view.hands[1].every((c: any) => c.rank === 0), "Ana sees her 20 cards, not Ben's");
check(s0.view.stock_count > 0 && s0.view.stock === undefined, "the face-down pile stays hidden");
check(s0.my_turn === true, "Ana goes first");
const out = await call(ben, "act", { game_id: id, move: { t: "take", from: "down" } });
check(out.status === 409, "Ben can't move on Ana's turn");

// Each player: take face-down, pass and discard their highest card.
let guard = 0;
while (guard++ < 400) {
  const st = [await call(ana, "state", { game_id: id }), await call(ben, "state", { game_id: id })].map((r) => r.data);
  if (st[0].status !== "active") break;
  for (let p = 0; p < 2; p++) {
    const v = st[p].view;
    if (!st[p].my_turn) continue;
    const hi = [...v.hands[0]].sort((a: any, b: any) => b.rank - a.rank)[0].id;
    let r;
    if (v.step === "final") r = await call(tok[p], "act", { game_id: id, move: { t: "final", id: hi } });
    else if (v.step === "take") r = await call(tok[p], "act", { game_id: id, move: { t: "take", from: "down" } });
    else r = await call(tok[p], "act", { game_id: id, move: { t: v.step, id: hi } });
    check(r.status === 200, `${p ? "Ben" : "Ana"} ${v.step}: ${JSON.stringify(r.data).slice(0, 120)}`);
    if (r.status === 200 && v.step === "final") {
      const after = r.data.view;
      if (after.phase !== "over" && after.step === "final") check(after.final_waiting && !r.data.my_turn, "after picking for the final pass, you wait for the other player");
    }
    break;
  }
}
const end = (await call(ana, "state", { game_id: id })).data;
check(end.status === "finished", "game finishes");
check(end.view.hands[1].every((c: any) => c.rank > 0), "hands are revealed at the end");
check(end.view.events.some((e: any) => e.kind === "final"), "the final pass happened");
const games = (await call(ben, "my_games")).data.games;
check(games.length === 1 && games[0].opponent === "Ana" && games[0].status === "finished", "Ben's games list");
// Ben's view puts Ben at seat 0.
const bv = (await call(ben, "state", { game_id: id })).data.view;
check(bv.names[0] === "Ben" && bv.names[1] === "Ana", "each player sees themselves first");
// Resign in a new game.
const inv2 = (await call(ana, "create_invite")).data.code;
await call(ben, "join_invite", { code: inv2, name: "Ben" });
const g2 = (await call(ana, "respond_invite", { code: inv2, accept: true })).data.game_id;
await call(ben, "resign", { game_id: g2 });
const r2 = (await call(ana, "state", { game_id: g2 })).data;
check(r2.status === "finished" && r2.view.winners[0] === 0, "resigning hands the other player the win");
console.log(fails ? `DS API: ${fails} failures` : `DS API OK: whole game in ${guard} steps, final pass, hidden cards, resign`);
srv.close();
process.exit(fails ? 1 : 0);
