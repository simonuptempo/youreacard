// Two players play whole online Yass Queen games through the real function and a mock
// database: invite, join, accept, draw / give / discard, calling queens (a wrong one is yours automatically),
// results. Checks the other hand and the piles stay hidden, and out-of-turn moves fail.
// Run: node --experimental-strip-types --no-warnings api.ts
import { register } from "node:module";
register("./loader.mjs", import.meta.url);
(globalThis as any).Deno = { env: { get: () => "mock" }, serve: (h: any) => { (globalThis as any).__handler = h; } };
const { serve } = await import("./mock_supabase.ts");
await import("../functions/yass-queen/index.ts");
const srv = serve((globalThis as any).__handler, 54321);
const { signup, call } = await import("./client.ts");
const { points, SUITS } = await import("../functions/yass-queen/engine.ts");

let fails = 0;
const check = (ok: boolean, what: string) => { if (!ok) { fails++; console.log("FAIL:", what); } };

const ana = await signup("Ana", "ana@example.com");
const ben = await signup("Ben", "ben@example.com");
const tok = [ana, ben];
const hows: Record<string, number> = {};
let wrongs = 0;
let noReturns = 0;
for (let k = 0; k < 6; k++) {
  const code = (await call(ana, "create_invite")).data.code;
  await call(ben, "join_invite", { code, name: "Ben" });
  const id = (await call(ana, "respond_invite", { code, accept: true })).data.game_id;
  if (k === 0) {
    const s0 = (await call(ana, "state", { game_id: id })).data;
    check(s0.view.hands[0].length === 10 && s0.view.hands[1].every((c: any) => c.rank === 0), "Ana sees her 10 cards, not Ben's");
    check(s0.view.queens_count === 4 && s0.view.queens === undefined && s0.view.stock === undefined, "the piles stay hidden");
    const o = await call(ben, "act", { game_id: id, move: { t: "draw" } });
    check(o.status === 409, "Ben can't move on Ana's turn");
  }
  let guard = 0;
  while (guard++ < 4000) {
    const st = [(await call(ana, "state", { game_id: id })).data, (await call(ben, "state", { game_id: id })).data];
    if (st[0].status !== "active") break;
    const p = st[0].my_turn ? 0 : 1;
    const v = st[p].view;
    const hand = v.hands[0];
    // Build my queen's suit, or my best suit that hasn't used its draw yet (like the computer players).
    const fresh = SUITS.filter((s: string) => !v.used.includes(s));
    const pool = fresh.length ? fresh : SUITS;
    const ranked = [...pool].sort((a: string, b: string) => points(hand, b) - points(hand, a));
    // After a long stalemate over one suit, switch to the next best, as a person would.
    const best = v.held[0].suit ?? ranked[v.turns > 80 ? Math.floor(v.turns / 40) % ranked.length : 0];
    let move: Record<string, unknown>;
    if (v.can_call) move = { t: "call" };                     // any time in the turn
    else if (v.step === "start") move = { t: "draw" };
    else {
      // Give or discard the card that hurts my best suit least.
      const worst = [...hand].filter((c: any) => v.step !== "give" || !(v.no_return ?? []).includes(c.id)).sort((a: any, b: any) => (a.suit === best ? 100 + a.rank : -a.rank) - (b.suit === best ? 100 + b.rank : -b.rank))[0];
      move = { t: v.step, id: worst.id };
    }
    if (v.step === "give" && (v.no_return ?? []).length) {
      const back = await call(tok[p], "act", { game_id: id, move: { t: "give", id: v.no_return[0] } });
      check(back.status !== 200, "no returns: the card you were just given can't go back");
      noReturns++;
    }
    const r = await call(tok[p], "act", { game_id: id, move });
    check(r.status === 200, `${p ? "Ben" : "Ana"} ${JSON.stringify(move)}: ${JSON.stringify(r.data).slice(0, 140)}`);
    if (r.status !== 200) break;
    if (r.data.view.events.at(-1)?.t === "wrong") wrongs++;
    const other = (await call(tok[1 - p], "state", { game_id: id })).data.view;
    const lastDraw = other.events.filter((e: any) => e.t === "draw").at(-1);
    if (lastDraw && lastDraw.p === 1) check(lastDraw.cards.length === 0, "the other player's draws stay hidden");
  }
  const end = (await call(ana, "state", { game_id: id })).data;
  check(end.status === "finished", `game ${k + 1} finishes (${guard} steps, turn ${end.view.turns}, step ${end.view.step}, stock ${end.view.stock_count}, queens ${end.view.queens_count}, court ${end.view.court.length}, can_call ${end.view.can_call})`);
  check(end.view.hands[1].every((c: any) => c.rank > 0), "hands are revealed at the end");
  hows[end.view.how] = (hows[end.view.how] ?? 0) + 1;
}
const games = (await call(ben, "my_games")).data.games;
check(games.length === 6 && games[0].opponent === "Ana", "Ben's games list");
console.log(fails ? `YQ API: ${fails} failures` : `YQ API OK: 6 whole games (${JSON.stringify(hows)}, ${wrongs} wrong queens, ${noReturns} returns refused), hidden cards`);
srv.close();
process.exit(fails ? 1 : 0);
