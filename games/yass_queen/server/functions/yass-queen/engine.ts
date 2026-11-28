// Yass Queen rules for online games (a port of games/yass_queen/scripts/yq_state.gd).
// The server is the only place a game's whole state lives; each player gets view(seat),
// which hides the other hand, the draw pile and the Queen pile, and puts the viewer at seat 0.
// You can call a queen whenever you have 60+ in a suit during your turn (even mid-turn);
// a wrong queen becomes yours (any queen you had goes to the Court) and your turn carries on.
// Reaching 60 in your own queen's suit wins at once.

export type Card = { id: number; rank: number; suit: string };
export type Move = { t: string; p: number; id?: number; keep?: boolean };

export const HAND = 10;
export const TARGET = 60;
export const SUITS = ["S", "H", "D", "C"];

export type State = {
  names: string[];
  hands: Card[][];
  held: (Card | null)[];
  used: string[][];
  gifts?: Record<string, number>[];   // per player: card id -> who gave it, since their last turn (no returns)
  queens: Card[];
  court: Card[];
  stock: Card[];
  discard: Card[];
  drawn: Card[];
  pending: Card | null;
  resume?: string;        // the step a turn goes back to after a wrong queen
  turn: number;
  turns: number;
  step: string;           // start, give, discard
  phase: string;          // play, over
  winner: number;
  how: string;
  events: Record<string, any>[];
  rs: number;
};

export const color = (suit: string) => (suit === "H" || suit === "D" ? "R" : "B");
export const suitName = (s: string) => ({ S: "Spades", H: "Hearts", D: "Diamonds", C: "Clubs" } as Record<string, string>)[s] ?? s;

export function points(cards: Card[], suit: string): number {
  let t = 0;
  for (const c of cards) {
    if (c.suit === suit) t += c.rank;
    else if (color(c.suit) !== color(suit)) t -= 1;
  }
  return t;
}

export class Game {
  s: State;
  constructor(s: State) { this.s = s; }

  static create(names: string[], seed: number): Game {
    const g = new Game({
      names: [...names], hands: [], held: names.map(() => null), used: names.map(() => []), gifts: names.map(() => ({})),
      queens: [], court: [], stock: [], discard: [], drawn: [], pending: null,
      turn: 0, turns: 0, step: "start", phase: "play", winner: -1, how: "", events: [], rs: seed >>> 0,
    });
    let id = 0;
    for (const suit of SUITS) for (let r = 2; r <= 14; r++) {
      const c = { id: id++, rank: r, suit };
      (r === 12 ? g.s.queens : g.s.stock).push(c);
    }
    g.shuffle(g.s.stock);
    g.shuffle(g.s.queens);
    for (let p = 0; p < names.length; p++) g.s.hands.push([]);
    for (let i = 0; i < HAND; i++) for (let p = 0; p < names.length; p++) g.s.hands[p].push(g.s.stock.pop()!);
    return g;
  }

  players() { return this.s.names.length; }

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

  pointsOf(p: number, suit: string) { return points(this.s.hands[p], suit); }
  readySuits(p: number) { return SUITS.filter((s) => this.pointsOf(p, s) >= TARGET); }
  freshSuits(p: number) { return this.readySuits(p).filter((s) => !this.s.used[p].includes(s)); }

  /** A queen this player can claim outright: [how, suit, from] or null. */
  sureWin(p: number): [string, string, number] | null {
    const s = this.s;
    const ready = this.readySuits(p);
    const mine = s.held[p];
    if (mine && ready.includes(mine.suit)) return ["crowned", mine.suit, p];
    for (const q of s.court) if (ready.includes(q.suit)) return ["summoned", q.suit, -1];
    for (let j = 0; j < this.players(); j++) {
      const q = s.held[j];
      if (j !== p && q && ready.includes(q.suit) && this.pointsOf(p, q.suit) > this.pointsOf(j, q.suit)) return ["lured", q.suit, j];
    }
    return null;
  }

  canCall(p: number): boolean {
    const s = this.s;
    if (s.phase !== "play" || s.turn !== p || !["start", "give", "discard"].includes(s.step)) return false;
    if (this.sureWin(p)) return true;
    return s.queens.length > 0 && this.freshSuits(p).length > 0;
  }

  /** Who can move: 0/1 = that seat, -1 = over. */
  turnSeat(): number { return this.s.phase === "over" ? -1 : this.s.turn; }

  apply(m: Move): boolean {
    const s = this.s;
    if (s.phase !== "play" || m.p !== s.turn) return false;
    const p = m.p;
    if (m.t === "draw" && s.step === "start") {
      if (s.stock.length < 2) { s.stock.push(...s.discard); s.discard = []; this.shuffle(s.stock); }
      if (s.stock.length < 2) { this.endByPoints(); return true; }
      s.drawn = [s.stock.pop()!, s.stock.pop()!];
      s.hands[p].push(...s.drawn);
      s.step = "give";
      s.events.push({ t: "draw", p, cards: s.drawn });
      this.autoCrown([p]);
      return true;
    }
    if (m.t === "give" && s.step === "give") {
      const to = (p + 1) % this.players();
      if (!this.canGive(p, to, Number(m.id))) return false;     // no returns
      const c = this.take(p, Number(m.id));
      if (!c) return false;
      s.hands[to].push(c);
      this.gifts()[to][String(c.id)] = p;
      s.events.push({ t: "gift", p, to, card: c });
      if (this.autoCrown([p, to])) return true;
      this.afterChange(p);
      return true;
    }
    if (m.t === "discard" && s.step === "discard") {
      const c = this.take(p, Number(m.id));
      if (!c) return false;
      s.discard.push(c);
      s.events.push({ t: "discard", p, card: c });
      if (this.autoCrown([p])) return true;
      this.afterChange(p);
      return true;
    }
    if (m.t === "call" && this.canCall(p)) {
      this.callQueen(p);
      return true;
    }
    return false;
  }

  /** Your queen's suit reaches 60: you win that instant, no tap needed. */
  private autoCrown(order: number[]): boolean {
    const s = this.s;
    for (const p of order) {
      const q = s.held[p];
      if (s.phase === "play" && q && this.pointsOf(p, q.suit) >= TARGET) {
        this.win(p, "crowned");
        s.events.push({ t: "crowned", p, queen: q, from: p });
        return true;
      }
    }
    return false;
  }

  private callQueen(p: number) {
    const s = this.s;
    const sure = this.sureWin(p);
    if (sure) {
      const [how, suit, from] = sure;
      let q: Card;
      if (how === "crowned") q = s.held[p]!;
      else if (how === "summoned") {
        q = s.court.find((c) => c.suit === suit)!;
        s.court = s.court.filter((c) => c !== q);
      } else {
        q = s.held[from]!;
        s.held[from] = null;
      }
      if (how !== "crowned") {
        if (s.held[p]) s.court.push(s.held[p]!);
        s.held[p] = q;
      }
      this.win(p, how);
      s.events.push({ t: how, p, queen: q, from });
      return;
    }
    const q2 = s.queens.pop()!;
    for (const f of this.freshSuits(p)) s.used[p].push(f);
    if (this.readySuits(p).includes(q2.suit)) {
      if (s.held[p]) s.court.push(s.held[p]!);
      s.held[p] = q2;
      this.win(p, "drawn");
      s.events.push({ t: "drawn", p, queen: q2, from: -1 });
      return;
    }
    // Not a match: she's your queen now (any queen you had goes to the Court). Carry on.
    const old = s.held[p];
    if (old) s.court.push(old);
    s.held[p] = q2;
    s.events.push({ t: "wrong", p, queen: q2, from: -1, replaced: old ?? null });
  }

  private gifts(): Record<string, number>[] {
    if (!this.s.gifts) this.s.gifts = this.s.names.map(() => ({}));
    return this.s.gifts;
  }
  /** No returns: a card you were just given can't go back to the player who gave it. */
  canGive(p: number, to: number, id: number): boolean { return this.gifts()[p][String(id)] !== to; }

  private take(p: number, id: number): Card | null {
    const i = this.s.hands[p].findIndex((c) => c.id === id);
    return i < 0 ? null : this.s.hands[p].splice(i, 1)[0];
  }
  private afterChange(p: number) {
    if (this.s.hands[p].length > HAND) this.s.step = "discard";
    else { this.s.drawn = []; this.endTurn(); }
  }
  private endTurn() {
    this.gifts()[this.s.turn] = {};
    this.s.turns++;
    this.s.step = "start";
    this.s.turn = (this.s.turn + 1) % this.players();
  }
  private win(p: number, how: string) {
    this.s.phase = "over";
    this.s.winner = p;
    this.s.how = how;
  }
  private best(p: number) { return Math.max(...SUITS.map((x) => this.pointsOf(p, x))); }
  private endByPoints() {
    let best = 0;
    for (let p = 1; p < this.players(); p++) if (this.best(p) > this.best(best)) best = p;
    this.win(best, "most points");
  }

  resign(seat: number) {
    this.win(1 - seat, "resigned");
    this.s.events.push({ t: "resign", p: seat });
  }

  /** What `seat` may see, with the viewer moved to seat 0 (2 players). */
  view(seat: number) {
    const s = this.s;
    const n = this.players();
    const rot = <T>(a: T[]) => a.map((_, i) => a[(i + seat) % n]);
    const fromSeat = (p: number) => (p < 0 ? p : (p - seat + n) % n);
    const over = s.phase === "over";
    let hidden = -1000;
    const hands = rot(s.hands).map((h, i) => (i === 0 || over ? h : h.map(() => ({ id: hidden--, rank: 0, suit: "" }))));
    const events = s.events.map((e) => {
      const out: Record<string, any> = { ...e, p: fromSeat(e.p) };
      if (e.to !== undefined) out.to = fromSeat(e.to);
      if (e.from !== undefined) out.from = fromSeat(e.from);
      if (e.t === "draw" && fromSeat(e.p) !== 0) out.cards = [];      // their draws stay hidden
      return out;
    });
    const sure = this.sureWin(seat);
    return {
      names: rot(s.names),
      hands,
      held: rot(s.held).map((q) => q ?? {}),
      used: s.used[seat],
      no_return: Object.keys(this.gifts()[seat]).map(Number),
      queens_count: s.queens.length,
      court: s.court,
      stock_count: s.stock.length,
      drawn: fromSeat(s.turn) === 0 ? s.drawn : [],
      pending: s.pending ?? {},
      resume: s.resume ?? "start",
      turn: fromSeat(s.turn),
      turns: s.turns,
      step: s.step,
      phase: s.phase,
      winner: s.winner < 0 ? -1 : fromSeat(s.winner),
      how: s.how,
      events,
      can_call: this.canCall(seat),
      sure: sure ? [sure[0], sure[1], fromSeat(sure[2])] : [],
    };
  }
}
