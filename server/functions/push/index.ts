// Turn (and invite) notifications for the You're a Card games (human opponents only: games against the
// computer never touch the server). The database calls { action: "turn" } when a game's turn
// passes to a player who couldn't move before; the app calls "register" with its device token
// and "badge" for the number of games waiting on you.
// Apple's push key lives in the APNS_KEY / APNS_KEY_ID / APNS_TEAM_ID secrets; until they're set,
// "turn" quietly sends nothing.
import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});
const BUNDLE = Deno.env.get("APNS_BUNDLE_ID") ?? "com.simonuptempo.youreacard";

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

const GAMES: Record<string, string> = {
  games: "Gem Heist",
  wp_games: "War and Piece",
  ds_games: "Dire Straights",
  yq_games: "Yass Queen",
};
const GAME_IDS: Record<string, string> = { games: "gem_heist", wp_games: "war_and_piece", ds_games: "dire_straights", yq_games: "yass_queen" };

// current_seat: 0/1 = that seat, 2 = either player, -1 = over.
const canMove = (current: number | null, seat: number) => current === seat || current === 2;

/** Games waiting on this player, across all the games (the number on the app icon). */
export async function badgeFor(user: string): Promise<number> {
  let n = 0;
  for (const table of Object.keys(GAMES)) {
    const { data } = await db.from(table).select("seat0, seat1, current_seat, status").eq("status", "active").or(`seat0.eq.${user},seat1.eq.${user}`);
    for (const r of data ?? []) {
      if (r.seat0 === user && canMove(r.current_seat, 0)) n++;
      if (r.seat1 === user && canMove(r.current_seat, 1)) n++;
    }
  }
  return n;
}

async function nameOf(id: string | null): Promise<string> {
  if (!id) return "Your opponent";
  const { data } = await db.from("profiles").select("display_name").eq("id", id).maybeSingle();
  return data?.display_name ?? "Your opponent";
}

// ------------------------------------------------------------------ Apple (APNs)

let apnsJwt = { token: "", at: 0 };
// What happened on this request's sends (returned to the database caller, for checking).
let diag: string[] = [];

function b64url(bytes: Uint8Array | string): string {
  const s = typeof bytes === "string" ? btoa(bytes) : btoa(String.fromCharCode(...bytes));
  return s.replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** A signed token for Apple, reused for 50 minutes (Apple allows up to an hour). */
async function appleToken(): Promise<string | null> {
  const pem = Deno.env.get("APNS_KEY"), kid = Deno.env.get("APNS_KEY_ID"), team = Deno.env.get("APNS_TEAM_ID");
  if (!pem || !kid || !team) return null;
  const now = Math.floor(Date.now() / 1000);
  if (apnsJwt.token && now - apnsJwt.at < 3000) return apnsJwt.token;
  const der = Uint8Array.from(atob(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const head = b64url(JSON.stringify({ alg: "ES256", kid }));
  const body = b64url(JSON.stringify({ iss: team, iat: now }));
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${body}`)));
  apnsJwt = { token: `${head}.${body}.${b64url(sig)}`, at: now };
  return apnsJwt.token;
}

/** Send to one device. Tries the App Store/TestFlight server first, then the Xcode one, and
 *  remembers which worked. Forgets tokens Apple says are gone. */
async function sendTo(row: { token: string; sandbox: boolean | null }, payload: unknown): Promise<boolean> {
  const jwt = await appleToken();
  if (!jwt) {
    console.error("apns: no key (APNS_KEY / APNS_KEY_ID / APNS_TEAM_ID secrets missing)");
    diag.push("no key");
    return false;
  }
  const order = row.sandbox === true ? [true] : row.sandbox === false ? [false] : [false, true];
  for (const sandbox of order) {
    const host = sandbox ? "https://api.sandbox.push.apple.com" : "https://api.push.apple.com";
    const r = await fetch(`${host}/3/device/${row.token}`, {
      method: "POST",
      headers: { authorization: `bearer ${jwt}`, "apns-topic": BUNDLE, "apns-push-type": "alert", "apns-priority": "10" },
      body: JSON.stringify(payload),
    });
    if (r.ok) {
      diag.push(`sent (${sandbox ? "sandbox" : "production"})`);
      if (row.sandbox !== sandbox) await db.from("push_tokens").update({ sandbox }).eq("token", row.token);
      return true;
    }
    const why = (await r.json().catch(() => ({}))).reason ?? "";
    diag.push(`${sandbox ? "sandbox" : "production"} ${r.status} ${why}`);
    if (r.status === 410 || why === "Unregistered") {
      await db.from("push_tokens").delete().eq("token", row.token);
      return false;
    }
    console.error("apns", sandbox ? "sandbox" : "production", r.status, why);
    if (why !== "BadDeviceToken") return false;
  }
  return false;
}

export async function notify(user: string, title: string, body: string, extra: Record<string, unknown>) {
  const { data: tokens, error } = await db.from("push_tokens").select("token, sandbox").eq("user_id", user);
  if (error) diag.push("tokens: " + error.message);
  if (!tokens?.length) {
    diag.push(`no phone for ${user.slice(0, 8)}`);
    return 0;
  }
  const payload = { aps: { alert: { title, body }, badge: await badgeFor(user), sound: "default" }, ...extra };
  let sent = 0;
  for (const t of tokens) if (await sendTo(t, payload)) sent++;
  return sent;
}

// ------------------------------------------------------------------ actions

type Ctx = { me: string; body: Record<string, any> };

async function signedIn(req: Request): Promise<string> {
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: auth, error } = await db.auth.getUser(token);
  if (error || !auth?.user) throw new Oops("Please sign in again.", 401);
  return auth.user.id;
}

const actions: Record<string, (c: Ctx) => Promise<unknown>> = {
  /** The app's device token (hex). Under-13 accounts aren't sent notifications. */
  async register({ me, body }) {
    const token = String(body.token ?? "").toLowerCase().replace(/[^0-9a-f]/g, "");
    if (token.length < 32) throw new Oops("Bad token.");
    const { data: p } = await db.from("profiles").select("kid").eq("id", me).maybeSingle();
    if (p?.kid) {
      await db.from("push_tokens").delete().eq("token", token);
      return { ok: true, registered: false };
    }
    await db.from("push_tokens").upsert({ token, user_id: me, updated_at: new Date().toISOString() });
    return { ok: true, registered: true, badge: await badgeFor(me) };
  },

  /** The phone couldn't get a device token: log why (shows in the function's logs). */
  async failed({ me, body }) {
    console.error(`push token failed for ${me}: ${String(body.reason ?? "").slice(0, 300)}`);
    return { ok: true };
  },

  async unregister({ me, body }) {
    await db.from("push_tokens").delete().eq("token", String(body.token ?? "").toLowerCase()).eq("user_id", me);
    return { ok: true };
  },

  async badge({ me }) {
    return { badge: await badgeFor(me) };
  },
};

/** From the database: a game's turn changed. Re-reads the game, so callers can't invent turns,
 *  and sends at most one notification per move. */
async function turn(body: Record<string, any>) {
  const table = String(body.table ?? "");
  if (!GAMES[table]) throw new Oops("Unknown game.");
  const { data: g } = await db.from(table).select("id, seat0, seat1, current_seat, status, move_count").eq("id", String(body.game_id ?? "")).maybeSingle();
  if (!g || g.status !== "active") return { sent: 0 };
  const { error } = await db.from("push_sent").insert({ move_key: `${table}:${g.id}:${g.move_count}` });
  if (error) return { sent: 0, duplicate: true };
  const old = body.old_seat === null || body.old_seat === undefined ? -1 : Number(body.old_seat);
  let sent = 0;
  for (const seat of [0, 1]) {
    // Only when it just became your turn (it wasn't before this move).
    if (!canMove(g.current_seat, seat) || canMove(old, seat)) continue;
    const user = seat === 0 ? g.seat0 : g.seat1;
    if (!user) continue;
    const them = await nameOf(seat === 0 ? g.seat1 : g.seat0);
    sent += await notify(user, `Your turn in ${GAMES[table]}`, `${them} made a move.`, { game: GAME_IDS[table], game_id: g.id });
  }
  return { sent };
}

const INVITES: Record<string, string> = { invites: "games", wp_invites: "wp_games", ds_invites: "ds_games", yq_invites: "yq_games" };

/** From the database: someone entered a code (tell the host), or was let in (tell them).
 *  Re-reads the invite and sends at most once per change. */
async function invite(body: Record<string, any>) {
  const table = String(body.table ?? "");
  const gameTable = INVITES[table];
  if (!gameTable) throw new Oops("Unknown game.");
  const { data: i } = await db.from(table).select("code, host, guest, guest_name, status, game_id, rematch_of").eq("code", String(body.code ?? "")).maybeSingle();
  if (!i || !i.guest || (i.status !== "pending" && i.status !== "accepted")) return { sent: 0, skipped: i ? i.status : "no invite" };
  const { error } = await db.from("push_sent").insert({ move_key: `${table}:${i.code}:${i.status}:${i.guest}` });
  if (error) return { sent: 0, duplicate: true };
  const game = GAMES[gameTable];
  const extra = { game: GAME_IDS[gameTable], game_id: i.game_id ?? "" };
  if (i.rematch_of) {
    // Tapping opens the finished game, whose results screen has Yes / No.
    if (i.status === "pending") extra.game_id = i.rematch_of;
    if (i.status === "pending")
      return { sent: await notify(i.host, `${i.guest_name || "Your opponent"} wants a rematch`, `Play ${game} again? Say yes or no in Your games.`, extra) };
    return { sent: await notify(i.guest, `Rematch on!`, `${await nameOf(i.host)} said yes to another ${game} game.`, extra) };
  }
  if (i.status === "pending")
    return { sent: await notify(i.host, `${i.guest_name || "A friend"} wants to join`, `Let them into your ${game} game.`, extra) };
  return { sent: await notify(i.guest, `You're in!`, `${await nameOf(i.host)} let you into their ${game} game.`, extra) };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    const body = await req.json().catch(() => ({}));
    diag = [];
    if (body.action === "turn") return json({ ...(await turn(body)), diag });
    if (body.action === "invite") return json({ ...(await invite(body)), diag });
    const me = await signedIn(req);
    const fn = actions[body.action];
    if (!fn) throw new Oops("Unknown action.");
    return json(await fn({ me, body }));
  } catch (e) {
    diag.push(String(e));
    if (e instanceof Oops) return json({ error: e.message }, e.status);
    console.error(e);
    return json({ error: "Something went wrong on the server.", diag }, 500);
  }
});
