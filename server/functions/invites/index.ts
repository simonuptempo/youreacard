// Invites across the You're a Card games: what you've sent and what you've asked to join,
// so neither player has to keep a waiting screen open. Read-mostly: letting someone in still
// goes through each game's own function (respond_invite), which deals the new game.
import { createClient } from "npm:@supabase/supabase-js@2.45.4";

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

// Each game keeps its invites in its own table.
const TABLES: Record<string, string> = {
  gem_heist: "invites",
  war_and_piece: "wp_invites",
  dire_straights: "ds_invites",
  yass_queen: "yq_invites",
};
const ACCEPTED_DAYS = 7;   // an accepted invite stays in the list this long ("Charlotte joined")

async function nameOf(id: string | null): Promise<string> {
  if (!id) return "";
  const { data } = await db.from("profiles").select("display_name").eq("id", id).maybeSingle();
  return data?.display_name ?? "Player";
}

function tableFor(game: unknown): string {
  const t = TABLES[String(game ?? "")];
  if (!t) throw new Oops("Unknown game.");
  return t;
}

type Ctx = { me: string; body: Record<string, any> };

const actions: Record<string, (c: Ctx) => Promise<unknown>> = {
  /** sent: codes you made (waiting / someone wants in / joined); asked: codes you entered. */
  async list({ me, body }) {
    const table = tableFor(body.game);
    const now = new Date();
    const recent = new Date(now.getTime() - ACCEPTED_DAYS * 86400000);
    const live = (i: any) => new Date(i.expires_at) > now;
    const { data: mine } = await db.from(table).select("*").eq("host", me);
    const sent = [];
    for (const i of mine ?? []) {
      const keep = (i.status === "open" || i.status === "pending") ? live(i)
        : i.status === "accepted" && new Date(i.created_at) > recent;
      if (!keep) continue;
      sent.push({ code: i.code, status: i.status, guest_name: i.guest_name ?? "", game_id: i.game_id, created_at: i.created_at });
    }
    const { data: theirs } = await db.from(table).select("*").eq("guest", me);
    const asked = [];
    for (const i of theirs ?? []) {
      const keep = i.status === "pending" ? live(i) : i.status === "accepted" && new Date(i.created_at) > recent;
      if (!keep) continue;
      asked.push({ code: i.code, status: i.status, host_name: await nameOf(i.host), game_id: i.game_id, created_at: i.created_at });
    }
    const newest = (a: any, b: any) => String(b.created_at).localeCompare(String(a.created_at));
    sent.sort(newest);
    asked.sort(newest);
    return { sent, asked };
  },

  /** The person who entered a code changes their mind before being let in. */
  async withdraw({ me, body }) {
    const table = tableFor(body.game);
    const code = String(body.code ?? "").toUpperCase();
    await db.from(table).update({ status: "open", guest: null, guest_name: null })
      .eq("code", code).eq("guest", me).eq("status", "pending");
    return { ok: true };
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
