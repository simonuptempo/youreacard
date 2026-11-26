// See Saw server: online challenges. A challenge is a code and a seed; the host and one
// friend each play the same run (same cards, places and questions) whenever they like.
// Every run's moves are replayed here (engine.ts, the twin of the app's rules) to check
// the score, and you only see your friend's score once you've played yourself.
// Players under 13 use a nickname from our list; there's no matchmaking and no chat.
import { createClient } from "npm:@supabase/supabase-js@2.45.4";
import { replay } from "./engine.ts";
import { validNickname } from "./kid.ts";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });
class Oops extends Error {
  status: number;
  constructor(msg: string, status = 400) { super(msg); this.status = status; }
}

// Codes avoid look-alike characters (0/O, 1/I/L) so they're easy to read aloud.
const CODE_CHARS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
const newCode = () => Array.from(crypto.getRandomValues(new Uint8Array(6)), (b) => CODE_CHARS[b % CODE_CHARS.length]).join("");
const MAX_MOVES = 20000;

function cleanName(raw: unknown): string {
  const s = String(raw ?? "").replace(/[^\p{L}' -]/gu, "").replace(/\s+/g, " ").trim().slice(0, 16);
  if (!s) throw new Oops("Please enter a first name.");
  return s;
}

async function profile(id: string) {
  const { data } = await db.from("profiles").select("id, display_name, is_guest, kid").eq("id", id).maybeSingle();
  return data ?? { id, display_name: "Player", is_guest: false, kid: false };
}

// Players under 13 (kid accounts) can only use a nickname from our list, never typed text.
async function nameFor(me: string, raw: unknown): Promise<string> {
  const p = await profile(me);
  if (!p.kid) return cleanName(raw ?? p.display_name);
  if (!validNickname(raw)) throw new Oops("Please pick a nickname from the list.");
  return String(raw);
}

const normCode = (raw: unknown) => String(raw ?? "").toUpperCase().replace(/[^A-Z0-9]/g, "");

async function loadChallenge(code: unknown, me: string) {
  const { data: ch } = await db.from("ss_challenges").select("*").eq("code", normCode(code)).maybeSingle();
  if (!ch) throw new Oops("That challenge wasn't found. Check the code and try again.", 404);
  const role = ch.host === me ? "host" : ch.guest === me ? "guest" : "";
  if (!role) throw new Oops("That's not your challenge.", 403);
  return { ch, role };
}

type Run = { player: string; finished_at: string | null; points: number | null; cleared: number | null; started_at: string };

async function view(ch: Record<string, any>, me: string) {
  const { data } = await db.from("ss_runs").select("player, started_at, finished_at, points, cleared").eq("code", ch.code);
  const runs = (data ?? []) as Run[];
  const mine = runs.find((r) => r.player === me);
  const otherId = ch.host === me ? ch.guest : ch.host;
  const theirs = otherId ? runs.find((r) => r.player === otherId) : undefined;
  const myDone = !!mine?.finished_at;
  const theirDone = !!theirs?.finished_at;
  let result: string | null = null;
  if (myDone && theirDone) {
    const a = [mine!.points ?? 0, mine!.cleared ?? 0];
    const b = [theirs!.points ?? 0, theirs!.cleared ?? 0];
    result = a[0] !== b[0] ? (a[0] > b[0] ? "won" : "lost") : a[1] !== b[1] ? (a[1] > b[1] ? "won" : "lost") : "tie";
  }
  return {
    code: ch.code,
    role: ch.host === me ? "host" : "guest",
    opponent: ch.host === me ? ch.guest_name : ch.host_name,
    me: { started: !!mine, done: myDone, points: mine?.points ?? null, cleared: mine?.cleared ?? null },
    // Your friend's score stays hidden until you've played yourself.
    them: { done: theirDone, points: myDone && theirDone ? theirs!.points : null, cleared: myDone && theirDone ? theirs!.cleared : null },
    result,
    expires_at: ch.expires_at,
    created_at: ch.created_at,
  };
}

type Ctx = { me: string; body: Record<string, any> };

const actions: Record<string, (c: Ctx) => Promise<unknown>> = {
  async me({ me }) {
    return { profile: await profile(me) };
  },

  async create_challenge({ me, body }) {
    const name = await nameFor(me, body.name);
    const seed = crypto.getRandomValues(new Uint32Array(1))[0];
    for (let i = 0; i < 5; i++) {
      const code = newCode();
      const { data, error } = await db.from("ss_challenges").insert({ code, seed, host: me, host_name: name }).select("*").single();
      if (!error) return view(data, me);
    }
    throw new Oops("Couldn't make a code. Try again.", 500);
  },

  async join_challenge({ me, body }) {
    const code = normCode(body.code);
    if (code.length < 6) throw new Oops("Codes are 6 letters and numbers.");
    const { data: ch } = await db.from("ss_challenges").select("*").eq("code", code).maybeSingle();
    if (!ch || new Date(ch.expires_at) < new Date()) throw new Oops("That code doesn't work. Check it and try again.", 404);
    if (ch.host === me) return view(ch, me);
    if (ch.guest && ch.guest !== me) throw new Oops("Someone already took this challenge. Ask your friend for a new code.");
    if (!ch.guest) {
      const name = await nameFor(me, body.name);
      const { data: taken } = await db.from("ss_challenges").update({ guest: me, guest_name: name })
        .eq("code", code).is("guest", null).select("*");
      if (!taken?.length) throw new Oops("Someone already took this challenge. Ask your friend for a new code.");
      return view(taken[0], me);
    }
    return view(ch, me);
  },

  async challenge({ me, body }) {
    const { ch } = await loadChallenge(body.code, me);
    return view(ch, me);
  },

  // The seed is handed out once your run starts; a started run can only be finished, not restarted.
  async start_run({ me, body }) {
    const { ch } = await loadChallenge(body.code, me);
    const { data: run } = await db.from("ss_runs").select("finished_at").eq("code", ch.code).eq("player", me).maybeSingle();
    if (run?.finished_at) throw new Oops("You've already played this challenge.", 409);
    if (!run) {
      if (new Date(ch.expires_at) < new Date()) throw new Oops("This challenge has expired.", 410);
      await db.from("ss_runs").insert({ code: ch.code, player: me });
    }
    return { code: ch.code, seed: Number(ch.seed), resumed: !!run };
  },

  async submit_run({ me, body }) {
    const { ch } = await loadChallenge(body.code, me);
    const { data: run } = await db.from("ss_runs").select("finished_at").eq("code", ch.code).eq("player", me).maybeSingle();
    if (!run) throw new Oops("Start the challenge first.", 409);
    if (run.finished_at) return view(ch, me);   // already sent (a retry after a dropped connection)
    const moves = body.moves;
    if (!Array.isArray(moves) || moves.length > MAX_MOVES) throw new Oops("That run couldn't be read.");
    const g = replay(Number(ch.seed), moves);
    if (!g) throw new Oops("That run didn't add up, so it wasn't counted.", 422);
    const { data: saved } = await db.from("ss_runs")
      .update({ moves, points: g.points, cleared: g.cleared(), finished_at: new Date().toISOString() })
      .eq("code", ch.code).eq("player", me).is("finished_at", null).select("code");
    if (!saved?.length) return view(ch, me);
    return view(ch, me);
  },

  async my_challenges({ me }) {
    const { data } = await db.from("ss_challenges").select("*").or(`host.eq.${me},guest.eq.${me}`)
      .order("created_at", { ascending: false }).limit(30);
    return { challenges: await Promise.all((data ?? []).map((ch) => view(ch, me))) };
  },
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: auth, error } = await db.auth.getUser(token);
    if (error || !auth?.user) throw new Oops("Please sign in again.", 401);
    const body = await req.json().catch(() => ({}));
    const fn = actions[body.action];
    if (!fn) throw new Oops("Unknown action.");
    return json(await fn({ me: auth.user.id, body }));
  } catch (e) {
    if (e instanceof Oops) return json({ error: e.message }, e.status);
    console.error(e);
    return json({ error: "Something went wrong on the server." }, 500);
  }
});
