// Edge Function entry point for todays-coach. Logic lives in handler.ts
// (recovered from the deployed source and hardened; see
// docs/BACKEND_AUDIT_2026-11-26.md §6d).

import { createClient } from "npm:@supabase/supabase-js@2";
import { createTodaysCoachHandler } from "./handler.ts";
import { decisionFromRpcRow } from "../_shared/rate_limit.ts";

const env = (name: string) => Deno.env.get(name);
const admin = createClient(env("SUPABASE_URL") ?? "", env("SUPABASE_SERVICE_ROLE_KEY") ?? "", {
  auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
});

Deno.serve(createTodaysCoachHandler({
  env,
  createClient,
  fetch,
  rateLimit: async (userId, rule) => {
    const { data, error } = await admin.rpc("consume_edge_rate_limit", {
      p_user_id: userId,
      p_bucket: rule.bucket,
      p_limit: rule.limit,
      p_window_seconds: rule.windowSeconds,
    });
    if (error) throw new Error("rate_limit_rpc_failed");
    return decisionFromRpcRow(data);
  },
}));
