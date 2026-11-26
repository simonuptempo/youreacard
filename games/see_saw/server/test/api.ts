// See Saw challenges against the mock server: create, join, hidden scores, replay-checked
// runs, cheating refused, kid nicknames. Run: node --experimental-strip-types run_server.ts &
// then node --experimental-strip-types api.ts
import { replay, SeeSaw } from "../functions/see-saw/engine.ts";
const BASE = "http://127.0.0.1:54321";
async function signup(name: string, kid = false) {
  const r = await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ data: { display_name: name, kid } }) });
  return (await r.json()).access_token as string;
}
async function call(token: string, action: string, body: Record<string, unknown> = {}) {
  const r = await fetch(BASE + "/functions/v1/see-saw", { method: "POST", headers: { Authorization: "Bearer " + token, "Content-Type": "application/json" }, body: JSON.stringify({ ...body, action }) });
  return { status: r.status, data: (await r.json()) as any };
}
let fails = 0;
const check = (ok: boolean, what: string) => { if (!ok) { fails++; console.log("FAIL:", what); } };

// A run played by "accuracy": right answers with that chance, until landing.
function play(seed: number, accuracy: number, rnd: () => number): (string | number)[] {
  const g = new SeeSaw(seed);
  const moves: (string | number)[] = [];
  for (let k = 0; k < 400 && g.phase !== "over"; k++) {
    if (g.phase === "between") g.nextRound();
    if (g.phase === "ready") { g.startRound(); g.hideCards(); moves.push("S"); }
    const q = g.question()!;
    const pick = rnd() < accuracy ? q.answer : (q.answer + 1) % q.options.length;
    g.answer(pick); moves.push(pick);
  }
  return moves;
}
let s = 7;
const rnd = () => ((s = (s * 1103515245 + 12345) % 2147483648) / 2147483648);

const ana = await signup("Ana");
const ben = await signup("Ben");
const eve = await signup("Eve");
const kid = await signup("Kid", true);

const made = await call(ana, "create_challenge", { name: "Ana" });
check(made.status === 200 && made.data.code.length === 6 && made.data.role === "host", "create " + JSON.stringify(made.data));
const code = made.data.code;
const joined = await call(ben, "join_challenge", { code: code.toLowerCase(), name: "Ben" });
check(joined.status === 200 && joined.data.role === "guest" && joined.data.opponent === "Ana", "join " + JSON.stringify(joined.data));
check((await call(eve, "join_challenge", { code, name: "Eve" })).status === 400, "a third player can't join");
check((await call(eve, "challenge", { code })).status === 403, "strangers can't see it");
check((await call(ben, "join_challenge", { code: "ZZZZZZ", name: "Ben" })).status === 404, "bad code");

const a0 = await call(ana, "start_run", { code });
const b0 = await call(ben, "start_run", { code });
check(a0.data.seed === b0.data.seed && typeof a0.data.seed === "number", "same seed for both");
const seed = a0.data.seed;

// Cheating: an impossible run is refused; every run is checked by replaying it.
const bogus = await call(ana, "submit_run", { code, moves: [0, "S"] });
check(bogus.status === 422, "impossible run refused: " + bogus.status);

const anaMoves = play(seed, 0.9, rnd);
const benMoves = play(seed, 0.7, rnd);
const anaWant = replay(seed, anaMoves)!;
const benWant = replay(seed, benMoves)!;
const aDone = await call(ana, "submit_run", { code, moves: anaMoves });
check(aDone.status === 200 && aDone.data.me.done && aDone.data.me.points === anaWant.points, "Ana's score checked: " + JSON.stringify(aDone.data.me));
check(aDone.data.them.points === null && aDone.data.result === null, "Ana waits for Ben");
const benPeek = await call(ben, "challenge", { code });
check(benPeek.data.them.done === true && benPeek.data.them.points === null, "Ben can't see Ana's score before playing");
check((await call(ana, "start_run", { code })).status === 409, "no second run for Ana");
const bDone = await call(ben, "submit_run", { code, moves: benMoves });
const want = anaWant.points !== benWant.points ? (benWant.points > anaWant.points ? "won" : "lost") : "tie";
check(bDone.data.them.points === anaWant.points && bDone.data.me.points === benWant.points && bDone.data.result === want, "results: " + JSON.stringify(bDone.data));
const again = await call(ben, "submit_run", { code, moves: [] });
check(again.status === 200 && again.data.me.points === benWant.points, "a resend doesn't change the score");
const list = await call(ana, "my_challenges");
check(list.data.challenges.length === 1 && list.data.challenges[0].them.points === benWant.points, "Ana's list shows the result");

// Under 13: nickname from the list only.
check((await call(kid, "create_challenge", { name: "Tommy" })).status === 400, "kid typed name refused");
const kidMade = await call(kid, "create_challenge", { name: "Sneaky Fox" });
check(kidMade.status === 200, "kid nickname ok");
const kidJoin = await call(kid, "join_challenge", { code: (await call(eve, "create_challenge", { name: "Eve" })).data.code, name: "Brave Otter" });
check(kidJoin.status === 200 && kidJoin.data.opponent === "Eve", "kid joins a friend's code");

console.log(`SEE SAW API ${fails ? "FAILED" : "OK"}: Ana ${anaWant.points} (${anaWant.cleared()} levels) vs Ben ${benWant.points} (${benWant.cleared()}): Ben ${bDone.data.result}`);
process.exit(fails ? 1 : 0);
