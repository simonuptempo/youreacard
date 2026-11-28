// Scripted player B (Ben) for the end-to-end test: waits for Ana's invite code, joins,
// and plays every turn (call when it can, keep a close queen, give and discard the card
// that helps its suit least) to the end.
import { readFileSync, existsSync, writeFileSync } from "node:fs";
import { points, SUITS } from "../functions/yass-queen/engine.ts";
const BASE = "http://127.0.0.1:54321";
const call = async (token: string, action: string, body: Record<string, unknown> = {}) => {
  const r = await fetch(BASE + "/functions/v1/yass-queen", { method: "POST", headers: { Authorization: "Bearer " + token }, body: JSON.stringify({ ...body, action }) });
  return { status: r.status, data: (await r.json()) as any };
};
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
while (!existsSync("/tmp/yq_code.txt")) await sleep(300);
const code = readFileSync("/tmp/yq_code.txt", "utf8").trim();
const tok = (await (await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ data: { display_name: "Ben" } }) })).json()).access_token;
const j = await call(tok, "join_invite", { code, name: "Ben" });
console.log("B joined", j.status, j.data.host_name);
let id = "";
while (!id) { await sleep(500); id = (await call(tok, "invite_status", { code })).data.game_id ?? ""; }
console.log("B game", id);
let moves = 0;
for (let i = 0; i < 4000; i++) {
  const st = (await call(tok, "state", { game_id: id })).data;
  if (st.status !== "active") { console.log("B over", st.view.how, st.view.winner); break; }
  if (!st.my_turn) { await sleep(400); continue; }
  const v = st.view;
  const hand = v.hands[0];
  const fresh = SUITS.filter((s: string) => !v.used.includes(s));
  const ranked = [...(fresh.length ? fresh : SUITS)].sort((a: string, b: string) => points(hand, b) - points(hand, a));
  const best = v.held[0].suit ?? ranked[v.turns > 80 ? Math.floor(v.turns / 40) % ranked.length : 0];
  let move: Record<string, unknown>;
  if (v.can_call) move = { t: "call" };
  else if (v.step === "start") move = { t: "draw" };
  else if (v.step === "queen") move = { t: "queen", keep: points(hand, v.pending.suit) >= points(hand, best) - 6 };
  else {
    const worst = [...hand].sort((a: any, b: any) => (a.suit === best ? 100 + a.rank : -a.rank) - (b.suit === best ? 100 + b.rank : -b.rank))[0];
    move = { t: v.step, id: worst.id };
  }
  const r = await call(tok, "act", { game_id: id, move });
  if (r.status !== 200) console.log("B refused", JSON.stringify(move), JSON.stringify(r.data));
  moves++;
  await sleep(150);
}
console.log("B moves", moves);
writeFileSync("/tmp/yq_b_done.txt", String(moves));
