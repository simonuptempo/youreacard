// See Saw's rules, for the server. A twin of the app's scripts (ss_rng.gd, ss_cards.gd,
// ss_questions.gd, see_saw.gd): the same seed deals the same cards, places and questions,
// so the server can replay a player's moves and check their score.
// Keep in step with the GDScript: games/see_saw/tests/parity_dump.gd + server/test/parity.ts.

// ------------------------------------------------------------------ random numbers (SSRng)

const M = 0xffffffff;
const imul = (a: number, b: number) => Math.imul(a, b) >>> 0;

export class SSRng {
  state: number;
  constructor(seed = 0) { this.state = seed >>> 0; }
  nextU32(): number {
    this.state = (this.state + 0x6d2b79f5) >>> 0;
    let t = this.state;
    t = imul(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + imul(t ^ (t >>> 7), t | 61)) >>> 0)) >>> 0;
    return (t ^ (t >>> 14)) >>> 0;
  }
  randf(): number { return this.nextU32() / 4294967296; }
  randiRange(lo: number, hi: number): number {
    if (hi < lo) return lo;
    return lo + (this.nextU32() % (hi - lo + 1));
  }
  static roundSeed(gameSeed: number, level: number, attempt: number, kind: number): number {
    let h = gameSeed >>> 0;
    h = imul(h ^ level, 0x9e3779b1);
    h = imul(h ^ attempt, 0x85ebca77);
    h = imul(h ^ kind, 0xc2b2ae3d);
    return (h ^ (h >>> 16)) >>> 0;
  }
}

// ------------------------------------------------------------------ cards (SSCards)

export type Card = { id: number; rank: number; suit: string };
const SUITS = ["S", "H", "D", "C"];
const SUIT_NAMES: Record<string, string> = { S: "Spades", H: "Hearts", D: "Diamonds", C: "Clubs" };
const SUIT_ONE: Record<string, string> = { S: "Spade", H: "Heart", D: "Diamond", C: "Club" };
const RED = ["H", "D"];
const FACE_RANKS = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14];
const CHARACTER_NAMES: Record<number, string> = {
  2: "Mouse", 3: "Raccoon", 4: "Fox", 5: "Owl", 6: "Magpie", 7: "Juno", 8: "Mei", 9: "Rosa",
  10: "Kodi", 11: "Pip", 12: "Nana Bea", 13: "Dev", 14: "Amara",
};

function buildDeck(): Card[] {
  const deck: Card[] = [];
  let id = 1;
  for (const s of SUITS) for (let r = 2; r < 15; r++) deck.push({ id: id++, rank: r, suit: s });
  return deck;
}
const make = (rank: number, suit: string): Card => ({ id: SUITS.indexOf(suit) * 13 + rank - 1, rank, suit });
function rankName(r: number): string {
  return r === 11 ? "Jack" : r === 12 ? "Queen" : r === 13 ? "King" : r === 14 ? "Ace" : String(r);
}
const cardName = (c: Card) => `${rankName(c.rank)} of ${SUIT_NAMES[c.suit]}`;
const isRed = (c: Card) => RED.includes(c.suit);
const isFace = (c: Card) => FACE_RANKS.includes(c.rank);
const same = (a: Card, b: Card) => a.rank === b.rank && a.suit === b.suit;
function ordinal(n: number): string {
  let suffix = "th";
  if (n % 100 < 11 || n % 100 > 13) {
    const d = n % 10;
    if (d === 1) suffix = "st"; else if (d === 2) suffix = "nd"; else if (d === 3) suffix = "rd";
  }
  return `${n}${suffix}`;
}
const clampi = (v: number, lo: number, hi: number) => Math.min(Math.max(v, lo), hi);

// ------------------------------------------------------------------ questions (SSQuestions)

// kind -> [smallest number of cards it needs, weight on easy levels (1-4), weight later]
const KINDS: Record<string, [number, number, number]> = {
  nth_card: [1, 3, 4],
  nth_suit: [1, 2, 2],
  nth_rank: [1, 2, 2],
  nth_color: [1, 1, 0],
  yes_no: [1, 2, 1],
  character: [1, 3, 2],
  which_shown: [2, 2, 2],
  not_shown: [2, 2, 3],
  extreme: [2, 1, 2],
  where: [3, 0, 3],
  count: [3, 0, 2],
};
const CHARACTER_FROM = 7;

type Prop = { type: string; v: string | number };
export type Question = Record<string, any> & { text: string; style: string; options: any[]; labels: string[]; answer: number; kind?: string };

function matches(c: Card, p: Prop): boolean {
  switch (p.type) {
    case "color": return color(c) === p.v;
    case "suit": return c.suit === p.v;
    case "face": return isFace(c);
    case "rank": return c.rank === Number(p.v);
  }
  return false;
}
const countOf = (cards: Card[], p: Prop) => cards.filter((c) => matches(c, p)).length;
const has = (cards: Card[], p: Prop) => countOf(cards, p) > 0;
function propA(p: Prop): string {
  switch (p.type) {
    case "color": return `a ${p.v} card`;
    case "suit": return `a ${SUIT_ONE[p.v as string]}`;
    case "face": return "a character card";
    case "rank": { const r = Number(p.v); return (r === 14 || r === 8 ? "an " : "a ") + rankName(r); }
  }
  return "";
}
function propPlural(p: Prop): string {
  switch (p.type) {
    case "color": return `${p.v} cards`;
    case "suit": return SUIT_NAMES[p.v as string];
    case "face": return "character cards";
    case "rank": return rankName(Number(p.v)) + "s";
  }
  return "";
}
const color = (c: Card) => (isRed(c) ? "red" : "black");
const contains = (cards: Card[], c: Card) => cards.some((x) => same(x, c));
function facePositions(cards: Card[]): number[] {
  const out: number[] = [];
  cards.forEach((c, i) => { if (isFace(c)) out.push(i); });
  return out;
}
const which = (cards: Card[], pos: number) => (cards.length === 1 ? "the card" : `the ${ordinal(pos + 1)} card`);

function q(text: string, style: string, opts: any[], answer: number, extra: Record<string, unknown>, labels: string[] = []): Question {
  if (labels.length === 0) labels = opts.map((o) => (typeof o === "object" ? cardName(o) : String(o)));
  return { text, style, options: opts, labels, answer, ...extra };
}

export function shuffle<T>(a: T[], rng: SSRng): void {
  for (let i = a.length - 1; i > 0; i--) {
    const j = rng.randiRange(0, i);
    const tmp = a[i]; a[i] = a[j]; a[j] = tmp;
  }
}

function near(t: Card, rng: SSRng): Card {
  if (rng.randf() < 0.5) {
    const s = SUITS[rng.randiRange(0, 3)];
    return make(t.rank, s);
  }
  const r = clampi(t.rank + [-2, -1, 1, 2][rng.randiRange(0, 3)], 2, 14);
  return make(r, t.suit);
}
function fillNear(opts: Card[], t: Card, n: number, exclude: Card[], rng: SSRng) {
  let tries = 0;
  while (opts.length < n && tries < 200) {
    tries++;
    const c = tries < 120 ? near(t, rng) : make(rng.randiRange(2, 14), SUITS[rng.randiRange(0, 3)]);
    if (!contains(opts, c) && !contains(exclude, c)) opts.push(c);
  }
}
function fillUnseen(opts: Card[], cards: Card[], n: number, rng: SSRng) {
  let tries = 0;
  while (opts.length < n && tries < 300) {
    tries++;
    const base = cards[rng.randiRange(0, cards.length - 1)];
    const c = tries < 200 ? near(base, rng) : make(rng.randiRange(2, 14), SUITS[rng.randiRange(0, 3)]);
    if (!contains(opts, c) && !contains(cards, c)) opts.push(c);
  }
}

function nthCard(cards: Card[], rng: SSRng): Question {
  const pos = rng.randiRange(0, cards.length - 1);
  const t = cards[pos];
  const opts: Card[] = [t];
  if (cards.length > 1 && rng.randf() < 0.6) {
    const other = cards[(pos + rng.randiRange(1, cards.length - 1)) % cards.length];
    opts.push(other);
  }
  fillNear(opts, t, 4, [], rng);
  const text = cards.length === 1 ? "What was the card?" : `What was the ${ordinal(pos + 1)} card?`;
  return q(text, "card", opts, 0, { pos });
}
function nthSuit(cards: Card[], rng: SSRng): Question {
  const pos = rng.randiRange(0, cards.length - 1);
  const opts = SUITS.slice();
  const labels = opts.map((s) => SUIT_NAMES[s]);
  return q(`What suit was ${which(cards, pos)}?`, "suit", opts, opts.indexOf(cards[pos].suit), { pos }, labels);
}
function nthRank(cards: Card[], rng: SSRng): Question {
  const pos = rng.randiRange(0, cards.length - 1);
  const r = cards[pos].rank;
  const opts = [r];
  while (opts.length < 4) {
    const d = rng.randiRange(-3, 3);
    let x = clampi(r + d, 2, 14);
    if (rng.randf() < 0.25) x = rng.randiRange(2, 14);
    if (!opts.includes(x)) opts.push(x);
  }
  const labels = opts.map(rankName);
  const allNumbers = opts.every((v) => v <= 10);
  const text = (allNumbers ? "What number was " : "What rank was ") + which(cards, pos) + "?";
  return q(text, "rank", opts, 0, { pos }, labels);
}
function nthColor(cards: Card[], rng: SSRng): Question {
  const pos = rng.randiRange(0, cards.length - 1);
  const opts = ["red", "black"];
  return q(`What color was ${which(cards, pos)}?`, "color", opts, opts.indexOf(color(cards[pos])), { pos }, ["Red", "Black"]);
}
function yesNo(cards: Card[], rng: SSRng): Question {
  let want = rng.randf() < 0.5;
  const props: Prop[] = [{ type: "color", v: "red" }, { type: "color", v: "black" }, { type: "rank", v: 14 }];
  for (const s of SUITS) props.push({ type: "suit", v: s });
  for (const c of cards) {
    props.push({ type: "rank", v: c.rank });
    props.push({ type: "rank", v: clampi(c.rank + (rng.randf() < 0.5 ? 1 : -1), 2, 14) });
  }
  let good = props.filter((p) => has(cards, p) === want);
  if (good.length === 0) {
    want = !want;
    good = props.filter((p) => has(cards, p) === want);
  }
  const prop = good[rng.randiRange(0, good.length - 1)];
  const text = (cards.length === 1 ? "Was it " : "Was there ") + propA(prop) + "?";
  const out = q(text, "yesno", [true, false], want ? 0 : 1, { prop }, ["Yes", "No"]);
  out.keep_order = true;
  return out;
}
function character(cards: Card[], rng: SSRng): Question | null {
  const faces = facePositions(cards);
  if (faces.length === 0) return null;
  const pos = faces[rng.randiRange(0, faces.length - 1)];
  const text = cards.length === 1 ? "Who was on the card?" : `Who was on the ${ordinal(pos + 1)} card?`;
  const right = cards[pos].rank;
  const opts = [right];
  let tries = 0;
  while (opts.length < 4 && tries < 100) {
    tries++;
    const r = tries < 60 ? clampi(right + rng.randiRange(-3, 3), 2, 14) : rng.randiRange(2, 14);
    if (!opts.includes(r)) opts.push(r);
  }
  opts.sort((a, b) => a - b);
  const labels = opts.map((r) => CHARACTER_NAMES[r]);
  const out = q(text, "character", opts, opts.indexOf(right), { pos }, labels);
  out.keep_order = true;
  return out;
}
function whichShown(cards: Card[], rng: SSRng): Question | null {
  const t = cards[rng.randiRange(0, cards.length - 1)];
  const opts: Card[] = [t];
  fillUnseen(opts, cards, 4, rng);
  if (opts.length < 2) return null;
  return q("Which of these cards did you see?", "card", opts, 0, {});
}
function notShown(cards: Card[], rng: SSRng): Question | null {
  const shown = cards.slice();
  shuffle(shown, rng);
  const opts: Card[] = [];
  fillUnseen(opts, cards, 1, rng);
  if (opts.length === 0) return null;
  for (const c of shown.slice(0, Math.min(3, shown.length))) opts.push(c);
  return q("Which card was NOT shown?", "card", opts, 0, {});
}
function extreme(cards: Card[], rng: SSRng): Question | null {
  const ranks = cards.map((c) => c.rank);
  const high = rng.randf() < 0.6;
  const r = high ? Math.max(...ranks) : Math.min(...ranks);
  const opts = [r];
  const others: number[] = [];
  for (const x of ranks) if (x !== r && !others.includes(x)) others.push(x);
  shuffle(others, rng);
  for (const x of others) if (opts.length < 3) opts.push(x);
  let worse: number[] = [];
  for (let x = 2; x < 15; x++) if ((high ? x < r : x > r) && !opts.includes(x)) worse.push(x);
  worse.sort((a, b) => Math.abs(a - r) - Math.abs(b - r));
  worse = worse.slice(0, 5);
  shuffle(worse, rng);
  for (const x of worse) if (opts.length < 4) opts.push(x);
  if (opts.length < 2) return null;
  const text = high ? "What was the highest card?" : "What was the lowest card?";
  return q(text, "rank", opts, 0, { high }, opts.map(rankName));
}
function where(cards: Card[], rng: SSRng): Question {
  const pos = rng.randiRange(0, cards.length - 1);
  const t = cards[pos];
  const opts = [pos];
  const rest = cards.map((_, i) => i).filter((i) => i !== pos);
  shuffle(rest, rng);
  for (const p of rest) if (opts.length < 4) opts.push(p);
  opts.sort((a, b) => a - b);
  const out = q(`Where was the ${cardName(t)}?`, "position", opts, opts.indexOf(pos), { card: t }, opts.map((p) => ordinal(p + 1)));
  out.keep_order = true;
  return out;
}
function count(cards: Card[], rng: SSRng): Question {
  const props: Prop[] = [{ type: "color", v: "red" }, { type: "color", v: "black" }];
  for (const s of SUITS) props.push({ type: "suit", v: s });
  const prop = props[rng.randiRange(0, props.length - 1)];
  const c = countOf(cards, prop);
  const n = cards.length;
  const lo = clampi(c - rng.randiRange(0, 3), 0, Math.max(0, n - 3));
  const opts: number[] = [];
  for (let v = lo; v < Math.min(lo + 4, n + 1); v++) opts.push(v);
  const out = q(`How many ${propPlural(prop)} were there?`, "number", opts, opts.indexOf(c), { prop }, opts.map(String));
  out.keep_order = true;
  return out;
}

function shuffleOptions(qq: Question, rng: SSRng) {
  if (qq.keep_order) return;
  const idx = qq.options.map((_, i) => i);
  if (qq.style === "rank") idx.sort((a, b) => qq.options[a] - qq.options[b]);
  else shuffle(idx, rng);
  qq.answer = idx.indexOf(qq.answer);
  qq.options = idx.map((i) => qq.options[i]);
  qq.labels = idx.map((i) => qq.labels[i]);
}

function makeQuestion(kind: string, cards: Card[], rng: SSRng): Question | null {
  const builders: Record<string, (c: Card[], r: SSRng) => Question | null> = {
    nth_card: nthCard, nth_suit: nthSuit, nth_rank: nthRank, nth_color: nthColor, yes_no: yesNo,
    character, which_shown: whichShown, not_shown: notShown, extreme, where, count,
  };
  const out = builders[kind](cards, rng);
  if (!out) return null;
  out.kind = kind;
  shuffleOptions(out, rng);
  return out;
}

function pickKind(cards: Card[], level: number, rng: SSRng, used: Set<string>): string {
  const n = cards.length;
  const pool: [string, number][] = [];
  let total = 0;
  for (const k of Object.keys(KINDS)) {
    const spec = KINDS[k];
    const w = level <= 4 ? spec[1] : spec[2];
    if (n < spec[0] || w <= 0 || used.has(k)) continue;
    if (k === "character" && (level < CHARACTER_FROM || facePositions(cards).length === 0)) continue;
    pool.push([k, w]);
    total += w;
  }
  if (total === 0) return "";
  let roll = rng.randiRange(1, total);
  for (const e of pool) {
    roll -= e[1];
    if (roll <= 0) return e[0];
  }
  return pool[pool.length - 1][0];
}

export function makeRound(cards: Card[], level: number, rng: SSRng, count: number): Question[] {
  const out: Question[] = [];
  const used = new Set<string>();
  let tries = 0;
  while (out.length < count && tries < 60) {
    tries++;
    const kind = pickKind(cards, level, rng, used);
    if (kind === "") { used.clear(); continue; }
    used.add(kind);
    if (kind === "character" || kind === "nth_rank") { used.add("character"); used.add("nth_rank"); }
    const qq = makeQuestion(kind, cards, rng);
    if (qq) out.push(qq);
  }
  return out;
}

// ------------------------------------------------------------------ the game (SeeSaw)

const START_LIVES = 3;
const RESTORE_COST = 250;
const LEVELS = [
  [1, 2, 1], [1, 2, 2],
  [2, 6, 1], [2, 6, 2],
  [3, 10, 2], [3, 8, 2],
  [4, 15, 2], [4, 12, 2],
  [5, 18, 3], [5, 15, 3],
  [6, 25, 3], [6, 20, 3],
];
const MAX_CARDS = 10;
const COUNTERWEIGHT_LEVELS = [5, 8];
const COUNTERWEIGHT_FROM = 10;
const BONUS_FROM = 6;

export function levelSpec(lv: number): number[] {
  if (lv <= LEVELS.length) return LEVELS[Math.max(lv, 1) - 1];
  const n = 7 + Math.floor((lv - 13) / 2);
  if (n <= MAX_CARDS) {
    const first = 5 * n - 5;
    return [n, (lv - 13) % 2 === 0 ? first : first - 5, 3];
  }
  const lastLv = 13 + (MAX_CARDS - 7) * 2 + 1;
  return [MAX_CARDS, Math.max(25, 5 * MAX_CARDS - 10 - 2 * (lv - lastLv)), 3];
}
const earnsCounterweight = (lv: number) => COUNTERWEIGHT_LEVELS.includes(lv) || lv >= COUNTERWEIGHT_FROM;

export type Move = "S" | "R" | number;

export class SeeSaw {
  points = 0;
  streak = 0;
  bestStreak = 0;
  history: Record<number, Card[]> = {};
  bonusLevel = 0;
  bonusPending = false;
  bonusActive = false;
  gameSeed = 0;
  attempts: Record<number, number> = {};
  level = 1;
  lives = START_LIVES;
  phase = "ready";
  cards: Card[] = [];
  questions: Question[] = [];
  qIndex = 0;
  roundsPlayed = 0;

  constructor(seed: number, startLevel = 1) {
    this.gameSeed = seed >>> 0;
    this.level = startLevel;
  }

  startRound() {
    this.attempts[this.level] = (this.attempts[this.level] ?? 0) + 1;
    const rng = new SSRng(SSRng.roundSeed(this.gameSeed, this.level, this.attempts[this.level], 0));
    const deck = buildDeck();
    shuffle(deck, rng);
    this.cards = deck.slice(0, levelSpec(this.level)[0]);
    this.questions = makeRound(this.cards, this.level, rng, levelSpec(this.level)[2]);
    this.qIndex = 0;
    this.roundsPlayed++;
    this.phase = "show";
  }

  hideCards() { this.phase = "ask"; }

  question(): Question | null { return this.phase === "ask" ? this.questions[this.qIndex] : null; }

  answer(i: number) {
    const qq = this.questions[this.qIndex];
    const ok = i === qq.answer;
    let earned = 0;
    if (ok) {
      this.streak++;
      this.bestStreak = Math.max(this.bestStreak, this.streak);
      earned = this.bonusActive ? 50 : this.level * 10;
      if (this.streak % 5 === 0) earned += 100;
    } else {
      this.streak = 0;
    }
    if (this.bonusActive) {
      this.points += earned;
      this.bonusActive = false;
      this.phase = "between";
      return;
    }
    if (ok) {
      this.qIndex++;
      if (this.qIndex >= this.questions.length) {
        earned += 50;
        this.history[this.level] = this.cards.slice();
        if (earnsCounterweight(this.level)) this.lives++;
        this.bonusPending = this.level >= BONUS_FROM && this.level % 2 === 0 && this.history[this.level - 1] !== undefined;
        if (this.bonusPending) this.bonusLevel = this.level - 1;
        this.level++;
        this.phase = "between";
      }
    } else {
      this.lives--;
      this.phase = this.lives <= 0 ? "over" : "between";
    }
    this.points += earned;
  }

  nextRound() {
    if (this.bonusPending) {
      this.bonusPending = false;
      this.bonusActive = true;
      this.cards = this.history[this.bonusLevel].slice();
      const rng = new SSRng(SSRng.roundSeed(this.gameSeed, this.bonusLevel, this.attempts[this.bonusLevel] ?? 1, 1));
      this.questions = makeRound(this.cards, this.bonusLevel, rng, 1);
      this.qIndex = 0;
      this.phase = "ask";
    } else {
      this.phase = "ready";
    }
  }

  canRestore() { return this.lives < START_LIVES && this.points >= RESTORE_COST && (this.phase === "ready" || this.phase === "over"); }

  restore(): boolean {
    if (!this.canRestore()) return false;
    this.points -= RESTORE_COST;
    this.lives++;
    if (this.phase === "over") this.phase = "ready";
    return true;
  }

  // Levels cleared so far.
  cleared() { return this.level - 1; }
}

// Rebuild a game from its seed and moves; null if any move isn't allowed (twin of SeeSaw.replay).
export function replay(seed: number, moves: unknown[], startLevel = 1): SeeSaw | null {
  const g = new SeeSaw(seed, startLevel);
  for (const m of moves) {
    if (m === "S") {
      if (g.phase === "between") g.nextRound();
      if (g.phase !== "ready") return null;
      g.startRound();
      g.hideCards();
    } else if (m === "R") {
      if (g.phase === "between") g.nextRound();
      if (!g.restore()) return null;
    } else if (typeof m === "number" && Number.isInteger(m)) {
      if (g.phase === "between") g.nextRound();
      if (g.phase !== "ask") return null;
      if (m < 0 || m >= g.questions[g.qIndex].options.length) return null;
      g.answer(m);
    } else {
      return null;
    }
  }
  return g;
}
