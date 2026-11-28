// Scripted player B (Ben) for the end-to-end test: waits for Ana's invite code, joins,
// and plays every turn (take face-down, pass and discard the highest card) to the end.
import { readFileSync, existsSync, writeFileSync } from "node:fs";
const BASE = "http://127.0.0.1:54321";
const call = async (token: string, action: string, body: Record<string, unknown> = {}) => {
  const r = await fetch(BASE + "/functions/v1/dire-straights", { method: "POST", headers: { Authorization: "Bearer " + token }, body: JSON.stringify({ ...body, action }) });
  return { status: r.status, data: (await r.json()) as any };
};
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
while (!existsSync("/tmp/ds_code.txt")) await sleep(300);
const code = readFileSync("/tmp/ds_code.txt", "utf8").trim();
const tok = (await (await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ data: { display_name: "Ben" } }) })).json()).access_token;
const j = await call(tok, "join_invite", { code, name: "Ben" });
console.log("B joined", j.status, j.data.host_name);
let id = "";
while (!id) { await sleep(500); id = (await call(tok, "invite_status", { code })).data.game_id ?? ""; }
console.log("B game", id);
let moves = 0;
for (let i = 0; i < 2000; i++) {
  const st = (await call(tok, "state", { game_id: id })).data;
  if (st.status !== "active") { console.log("B over", JSON.stringify(st.view.winners)); break; }
  if (!st.my_turn) { await sleep(400); continue; }
  const v = st.view;
  const hi = [...v.hands[0]].sort((a: any, b: any) => b.rank - a.rank)[0].id;
  const move = v.step === "take" ? { t: "take", from: "down" } : { t: v.step, id: hi };
  const r = await call(tok, "act", { game_id: id, move });
  if (r.status !== 200) console.log("B refused", JSON.stringify(move), JSON.stringify(r.data));
  moves++;
  await sleep(150);
}
console.log("B moves", moves);
writeFileSync("/tmp/ds_b_done.txt", String(moves));
