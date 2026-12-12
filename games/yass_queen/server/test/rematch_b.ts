// Ben for tests/rematch_ui.gd: joins Ana's code, says yes to her rematch, then asks for one himself.
import { readFileSync, existsSync, writeFileSync } from "node:fs";
const BASE = "http://127.0.0.1:54321";
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const tok = (await (await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ data: { display_name: "Ben" } }) })).json()).access_token;
const call = async (action: string, body: any = {}) =>
  (await (await fetch(BASE + "/functions/v1/yass-queen", { method: "POST", headers: { Authorization: "Bearer " + tok }, body: JSON.stringify({ ...body, action }) })).json());
const waitFile = async (f: string) => { while (!existsSync(f)) await sleep(300); return readFileSync(f, "utf8").trim(); };
const code = await waitFile("/tmp/yqr_code.txt");
console.log("B joins", JSON.stringify(await call("join_invite", { code, name: "Ben" })));
const g1 = await waitFile("/tmp/yqr_game1.txt");
let st: any;
for (let i = 0; i < 200; i++) { st = await call("rematch_status", { game_id: g1 }); if (st.status === "asked_by_them") break; await sleep(300); }
console.log("B sees:", st.status, st.name);
await sleep(1500);
const yes = await call("rematch_answer", { game_id: g1, accept: true });
console.log("B says yes:", yes.status, yes.game_id);
writeFileSync("/tmp/yqr_game2.txt", yes.game_id);
// Ana resigns game 2 (in the test); Ben asks for another.
await waitFile("/tmp/yqr_over2.txt");
console.log("B asks:", (await call("rematch", { game_id: yes.game_id })).status);
for (let i = 0; i < 200; i++) { st = await call("rematch_status", { game_id: yes.game_id }); if (st.status === "declined") break; await sleep(300); }
console.log("B sees after:", st.status);
