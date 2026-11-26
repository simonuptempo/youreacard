// The server's See Saw rules must match the app's exactly. Run:
//   OUT_JSON=/tmp/ss_parity.json godot --headless --path . -s games/see_saw/tests/parity_dump.gd
//   node --experimental-strip-types games/see_saw/server/test/parity.ts /tmp/ss_parity.json
import { readFileSync } from "node:fs";
import { SSRng, makeRound, levelSpec, replay, shuffle } from "../functions/see-saw/engine.ts";

const dump = JSON.parse(readFileSync(process.argv[2] ?? "/tmp/ss_parity.json", "utf8"));
const canon = (v: unknown): string => JSON.stringify(v, (_k, x) =>
  x && typeof x === "object" && !Array.isArray(x) ? Object.fromEntries(Object.keys(x).sort().map((k) => [k, x[k]])) : x);
let fails = 0;
const fail = (msg: string) => { if (fails++ < 10) console.log("MISMATCH:", msg); };

const r = new SSRng(123456789);
dump.rng.forEach((want: number, i: number) => { const got = r.nextU32(); if (got !== want) fail(`rng #${i}: ${got} vs ${want}`); });
if (SSRng.roundSeed(4000000000, 13, 2, 1) !== dump.round_seed) fail("round seed");

for (const rd of dump.rounds) {
  const rng = new SSRng(SSRng.roundSeed(rd.seed, rd.level, rd.attempt, rd.kind));
  const deck = [];
  for (const s of ["S", "H", "D", "C"]) for (let x = 2; x < 15; x++) deck.push({ id: deck.length + 1, rank: x, suit: s });
  shuffle(deck, rng);
  const cards = deck.slice(0, levelSpec(rd.level)[0]);
  if (canon(cards) !== canon(rd.cards)) { fail(`cards seed ${rd.seed} level ${rd.level}`); continue; }
  const qs = makeRound(cards, rd.level, rng, levelSpec(rd.level)[2]);
  if (canon(qs) !== canon(rd.questions)) fail(`questions seed ${rd.seed} level ${rd.level}:\n ${canon(qs)}\n ${canon(rd.questions)}`);
}
let levels = 0;
for (const gm of dump.games) {
  const g = replay(gm.seed, gm.moves);
  if (!g) { fail(`replay rejected seed ${gm.seed}`); continue; }
  levels += g.level;
  if (g.points !== gm.points || g.level !== gm.level || g.lives !== gm.lives || g.phase !== gm.phase)
    fail(`game seed ${gm.seed}: ${g.points}/${g.level}/${g.lives}/${g.phase} vs ${gm.points}/${gm.level}/${gm.lives}/${gm.phase}`);
}
if (replay(1, [0]) || replay(1, ["S", 9]) || replay(1, ["R"]) || replay(1, ["S", "S"]) || replay(1, ["S", 0.5]) || replay(1, ["X"])) fail("bad moves accepted");
console.log(`SEE SAW PARITY ${fails === 0 ? "OK" : "FAILED"}: ${dump.rounds.length} rounds, ${dump.games.length} replayed games (avg level ${(levels / dump.games.length).toFixed(1)}), ${dump.rng.length} random numbers, ${fails} mismatches`);
process.exit(fails ? 1 : 0);
