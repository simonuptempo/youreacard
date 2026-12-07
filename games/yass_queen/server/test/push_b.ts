// Ben for tests/push_ui.gd: enters Ana's code and waits to be let in.
import { readFileSync, existsSync } from "node:fs";
const BASE = "http://127.0.0.1:54321";
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const tok = (await (await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ data: { display_name: "Ben" } }) })).json()).access_token;
while (!existsSync("/tmp/yqp_code.txt")) await sleep(300);
const code = readFileSync("/tmp/yqp_code.txt", "utf8").trim();
const r = await fetch(BASE + "/functions/v1/yass-queen", { method: "POST", headers: { Authorization: "Bearer " + tok }, body: JSON.stringify({ action: "join_invite", code, name: "Ben" }) });
console.log("B joins", r.status);
