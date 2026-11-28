// Dire Straights rules for online games (a port of games/dire_straights/scripts/ds_state.gd).
// The server is the only place a game's whole state lives; each player gets view(seat),
// which hides the other hand and the face-down pile, and puts the viewer at seat 0.

export type Card = { id: number; rank: number; suit: string };
export type Ev = { p: number; text: string; kind: string; card: Card | Record<string, never>; round: number };
export type Move = { t: string; p: number; from?: string; id?: number };

export const HAND = 20;
export const ROUNDS = 7;
export const SUDDEN_MAX = 10;
const POINTS: Record<number, number> = { 3: 3, 4: 6, 5: 10, 6: 15, 7: 21, 8: 28, 9: 36, 10: 45, 11: 55, 12: 66, 13: 78, 14: 91 };

export type State = {
  names: string[];
  hands: Card[][];
  stock: Card[];
  discard: Card[];
  round: number;
  turn: number;
  step: string;                 // take, pass, discard, final
  phase: string;                // play, sudden, over
  contenders: number[];
  winners: number[];
  sudden_rounds: number;
  events: Ev[];
  final: (number | null)[];     // each player's pick for the final pass, until both are in
  rs: number;                   // random state (mulberry32)
  winner: number;               // -1 playing, 0/1 a seat, 2 shared
};

export function decksFor(n: number): number {
  return Math.ceil((HAND * n + (ROUNDS + SUDDEN_MAX) * n + 1) / 52);
}

export function rankName(r: number): string {
  return ({ 11: "Jack", 12: "Queen", 13: "King", 14: "Ace" } as Record<number, string>)[r] ?? String(r);
}

/** A hand's straights and score (same as DSState.score). */
export function score(hand: Card[]) {
  const c: Record<number, number> = {};
  for (const card of hand) c[card.rank] = (c[card.rank] ?? 0) + 1;
  const have = new Set(Object.keys(c).map(Number));
  if (have.has(14)) have.add(1);
  const runs: { start: number; len: number; points: number; cancelled: boolean }[] = [];
  let v = 1;
  while (v <= 14) {
    if (have.has(v)) {
      const start = v;
      while (have.has(v)) v++;
      const n = v - start;
      if (n >= 3) runs.push({ start, len: n, points: POINTS[Math.min(n, 14)], cancelled: false });
    } else v++;
  }
  for (const r of runs) if (r.start === 1 && r.len === 14) { r.start = 2; r.len = 13; r.points = POINTS[13]; }
  let set: { rank: number; count: number; cancels?: number } | null = null;
  for (const k of Object.keys(c).map(Number)) {
    if (c[k] >= 3) {
      const n = Math.min(c[k], 4);
      if (!set || n > set.count || (n === set.count && k > set.rank)) set = { rank: k, count: n };
    }
  }
  if (set) for (const r of runs) if (r.len === set.count && !r.cancelled) { r.cancelled = true; set.cancels = r.start; break; }
  let total = 0;
  for (const r of runs) if (!r.cancelled) total += r.points;
  return { score: total, runs, set: set ?? {} };
}

export class Game {
  s: State;
  constructor(s: State) { this.s = s; }

  static create(names: string[], seed: number): Game {
    const g = new Game({
      names: [...names], hands: [], stock: [], discard: [], round: 1, turn: 0, step: "take", phase: "play",
      contenders: names.map((_, i) => i), winners: [], sudden_rounds: 0, events: [], final: names.map(() => null),
      rs: seed >>> 0, winner: -1,
    });
    let id = 1;
    for (let d = 0; d < decksFor(names.length); d++)
      for (const suit of ["S", "H", "D", "C"])
        for (let r = 2; r <= 14; r++) g.s.stock.push({ id: id++, rank: r, suit });
    g.shuffle(g.s.stock);
    for (let p = 0; p < names.length; p++) g.s.hands.push([]);
    for (let p = 0; p < names.length; p++) for (let i = 0; i < HAND; i++) g.s.hands[p].push(g.s.stock.pop()!);
    g.s.discard = [g.s.stock.pop()!];
    return g;
  }

  players() { return this.s.names.length; }
  leftOf(p: number) { return (p + 1) % this.players(); }

  private rand(): number {
    let t = (this.s.rs = (this.s.rs + 0x6d2b79f5) >>> 0);
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  }
  private shuffle(a: Card[]) {
    for (let i = a.length - 1; i > 0; i--) {
      const j = Math.floor(this.rand() * (i + 1));
      [a[i], a[j]] = [a[j], a[i]];
    }
  }
  private ev(p: number, text: string, kind: string, card: Card | Record<string, never> = {}) {
    this.s.events.push({ p, text, kind, card, round: this.s.round });
  }
  private remove(p: number, id: number): Card | null {
    const i = this.s.hands[p].findIndex((c) => c.id === id);
    return i < 0 ? null : this.s.hands[p].splice(i, 1)[0];
  }

  /** Who can move: 0/1 = that seat, 2 = both (the final pass), -1 = over. */
  turnSeat(): number {
    if (this.s.phase === "over") return -1;
    if (this.s.step === "final") {
      const waiting = this.s.final.map((x, i) => (x === null ? i : -1)).filter((i) => i >= 0);
      return waiting.length === 1 ? waiting[0] : 2;
    }
    return this.s.turn;
  }

  apply(m: Move): boolean {
    const s = this.s;
    if (s.phase === "over") return false;
    if (m.t === "final") {
      if (s.step !== "final" || s.final[m.p] !== null) return false;
      if (!s.hands[m.p].some((c) => c.id === m.id)) return false;
      s.final[m.p] = m.id!;
      if (s.final.every((x) => x !== null)) this.finalPass();
      return true;
    }
    if (m.p !== s.turn) return false;
    if (m.t === "take" && s.step === "take") {
      let c: Card | undefined;
      if (m.from === "up") c = s.discard.pop();
      else {
        if (!s.stock.length) this.refill();
        c = s.stock.pop();
      }
      if (!c) return false;
      s.hands[m.p].push(c);
      this.ev(m.p, m.from === "up" ? `took the face-up ${rankName(c.rank)}` : "took a card from the pile", "take_" + (m.from === "up" ? "up" : "down"), m.from === "up" ? c : {});
      s.step = "pass";
      return true;
    }
    if (m.t === "pass" && s.step === "pass") {
      const c = this.remove(m.p, Number(m.id));
      if (!c) return false;
      s.hands[this.leftOf(m.p)].push(c);
      this.ev(m.p, `passed a card to ${s.names[this.leftOf(m.p)]}`, "pass", c);
      s.step = "discard";
      return true;
    }
    if (m.t === "discard" && s.step === "discard") {
      const c = this.remove(m.p, Number(m.id));
      if (!c) return false;
      s.discard.push(c);
      this.ev(m.p, `discarded a ${rankName(c.rank)}`, "discard", c);
      s.step = "take";
      s.turn = this.leftOf(s.turn);
      if (s.turn === 0) {
        if (s.phase === "play" && s.round < ROUNDS) s.round++;
        else s.step = "final";
      }
      return true;
    }
    return false;
  }

  private finalPass() {
    const s = this.s;
    const out = s.final.map((id, p) => this.remove(p, id as number)!);
    for (let p = 0; p < this.players(); p++) {
      s.hands[this.leftOf(p)].push(out[p]);
      this.ev(p, `passed a card to ${s.names[this.leftOf(p)]}`, "final", out[p]);
    }
    s.final = s.names.map(() => null);
    s.step = "take";
    s.turn = 0;
    this.endRound();
  }

  private endRound() {
    const s = this.s;
    if (s.phase === "sudden") s.sudden_rounds++;
    const best = Math.min(...s.contenders.map((p) => score(s.hands[p]).score));
    const tied = s.contenders.filter((p) => score(s.hands[p]).score === best);
    if (tied.length === 1 || s.sudden_rounds >= SUDDEN_MAX) {
      s.contenders = tied;
      s.winners = tied;
      s.phase = "over";
      s.winner = tied.length === 1 ? tied[0] : 2;
      this.ev(-1, "Game over", "over");
      return;
    }
    s.contenders = tied;
    s.phase = "sudden";
    s.round++;
    this.ev(-1, `Sudden death! ${tied.map((p) => s.names[p]).join(" and ")} tied.`, "sudden");
  }

  private refill() {
    const s = this.s;
    if (s.discard.length <= 1) return;
    const top = s.discard.pop()!;
    s.stock = s.discard;
    s.discard = [top];
    this.shuffle(s.stock);
  }

  resign(seat: number) {
    this.s.phase = "over";
    this.s.winners = [1 - seat];
    this.s.contenders = [1 - seat];
    this.s.winner = 1 - seat;
    this.ev(seat, `${this.s.names[seat]} left the game`, "resign");
  }

  /** What `seat` may see, with the viewer moved to seat 0 (2 players). */
  view(seat: number) {
    const s = this.s;
    const n = this.players();
    const rot = <T>(a: T[]) => a.map((_, i) => a[(i + seat) % n]);
    const fromSeat = (p: number) => (p < 0 ? p : (p - seat + n) % n);
    const over = s.phase === "over";
    let hidden = -1;
    const hands = rot(s.hands).map((h, i) => (i === 0 || over ? h : h.map(() => ({ id: hidden--, rank: 0, suit: "" }))));
    const events = s.events.map((e) => {
      const p = fromSeat(e.p);
      // The other player's face-down take never shows its card; everything else is public
      // or passed to/from you (with two players every pass involves you).
      const card = e.kind === "take_down" && p !== 0 ? {} : e.card;
      return { ...e, p, card };
    });
    return {
      names: rot(s.names),
      hands,
      stock_count: s.stock.length,
      discard: s.discard.slice(-3),
      round: s.round,
      turn: fromSeat(s.turn),
      step: s.step,
      phase: s.phase,
      contenders: s.contenders.map(fromSeat),
      winners: s.winners.map(fromSeat),
      sudden_rounds: s.sudden_rounds,
      events,
      final_mine: s.final[seat],
      final_waiting: s.step === "final" && s.final[seat] !== null,
      winner: s.winner < 0 || s.winner === 2 ? s.winner : fromSeat(s.winner),
    };
  }
}
