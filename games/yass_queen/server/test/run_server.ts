import { register } from "node:module";
register("./loader.mjs", import.meta.url);
(globalThis as any).Deno = { env: { get: () => "mock" }, serve: (h: any) => { (globalThis as any).__handler = h; } };
const { serve } = await import("./mock_supabase.ts");
await import("../functions/yass-queen/index.ts");
const game = (globalThis as any).__handler;
await import("../../../../server/functions/invites/index.ts");   // shared: invites across the games
const invites = (globalThis as any).__handler;
await import("../../../../server/functions/push/index.ts");      // shared: turn notifications
const push = (globalThis as any).__handler;
serve(game, 54321, { "/functions/v1/invites": invites, "/functions/v1/push": push });
console.log("mock supabase on 54321");
