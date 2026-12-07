// Ben for tests/invites_ui.gd: enters Ana's code a little later, then makes his own code and
// lets Ana in a little after she's gone back to Your games.
import { readFileSync, existsSync, writeFileSync } from "node:fs";
const BASE = "http://127.0.0.1:54321";
const call = async (token: string, action: string, body: Record<string, unknown> = {}) => {
  const r = await fetch(BASE + "/functions/v1/yass-queen", { method: "POST", headers: { Authorization: "Bearer " + token }, body: JSON.stringify({ ...body, action }) });
  return { status: r.status, data: (await r.json()) as any };
};
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const tok = (await (await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ data: { display_name: "Ben" } }) })).json()).access_token;
while (!existsSync("/tmp/yqi_code.txt")) await sleep(300);
await sleep(3000);   // "later"
console.log("B joins", (await call(tok, "join_invite", { code: readFileSync("/tmp/yqi_code.txt", "utf8").trim(), name: "Ben" })).status);
const mine = (await call(tok, "create_invite")).data.code;
writeFileSync("/tmp/yqi_code2.txt", mine);
while (!existsSync("/tmp/yqi_ready.txt")) await sleep(300);
await sleep(3000);
const st = (await call(tok, "invite_status", { code: mine })).data;
console.log("B sees", st.status, st.guest_name);
console.log("B lets in", (await call(tok, "respond_invite", { code: mine, accept: true })).status);
