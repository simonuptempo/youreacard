// Scripted player B (Ben) for the end-to-end test: waits for Ana's code, joins, plays a run
// with the server's rules twin, and sends it.
import { readFileSync, existsSync, writeFileSync } from "node:fs";
import { SeeSaw } from "../functions/see-saw/engine.ts";
const BASE = "http://127.0.0.1:54321";
const call = async (token: string, action: string, body: Record<string, unknown> = {}) => {
  const r = await fetch(BASE + "/functions/v1/see-saw", { method: "POST", headers: { Authorization: "Bearer " + token }, body: JSON.stringify({ ...body, action }) });
  return { status: r.status, data: (await r.json()) as any };
};
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
while (!existsSync("/tmp/ss_code.txt")) await sleep(300);
const code = readFileSync("/tmp/ss_code.txt", "utf8").trim();
const tok = (await (await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ data: { display_name: "Ben" } }) })).json()).access_token;
const j = await call(tok, "join_challenge", { code, name: "Ben" });
console.log("B joined", j.status, j.data.opponent);
const { seed } = (await call(tok, "start_run", { code })).data;
const g = new SeeSaw(seed);
const moves: (string | number)[] = [];
let n = 0;
while (g.phase !== "over" && moves.length < 60) {
  if (g.phase === "between") g.nextRound();
  if (g.phase === "ready") { g.startRound(); g.hideCards(); moves.push("S"); }
  const q = g.question()!;
  const pick = n++ % 4 === 3 ? (q.answer + 1) % q.options.length : q.answer;
  g.answer(pick); moves.push(pick);
}
const done = await call(tok, "submit_run", { code, moves });
console.log("B sent", done.status, done.data.me.points, "result", done.data.result);
writeFileSync("/tmp/ss_b_done.txt", String(done.data.me.points));
