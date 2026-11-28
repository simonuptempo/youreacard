// Tiny client for the mock server (tests only).
export const BASE = "http://127.0.0.1:54321";
export async function signup(name: string, email?: string) {
  const r = await fetch(BASE + "/auth/v1/signup", { method: "POST", body: JSON.stringify({ email, password: email ? "secret1" : undefined, data: { display_name: name } }) });
  return (await r.json()).access_token as string;
}
export async function call(token: string, action: string, body: Record<string, unknown> = {}) {
  const r = await fetch(BASE + "/functions/v1/dire-straights", { method: "POST", headers: { Authorization: "Bearer " + token, "Content-Type": "application/json" }, body: JSON.stringify({ ...body, action }) });
  return { status: r.status, data: await r.json() as any };
}
