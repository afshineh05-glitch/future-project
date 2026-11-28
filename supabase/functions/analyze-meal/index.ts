// Edge Function entry point for analyze-meal. All logic lives in handler.ts
// so it can be tested without network access or real credentials.

import { createClient } from "npm:@supabase/supabase-js@2";
import { createAnalyzeMealHandler } from "./handler.ts";
import { decisionFromRpcRow } from "../_shared/rate_limit.ts";

const env = (name: string) => Deno.env.get(name);
const supabaseUrl = env("SUPABASE_URL") ?? "";
const anonKey = env("SUPABASE_ANON_KEY") ?? "";
const serviceRoleKey = env("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const clientOptions = {
  auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
};
const authClient = createClient(supabaseUrl, anonKey, clientOptions);
const adminClient = createClient(supabaseUrl, serviceRoleKey, clientOptions);

Deno.serve(createAnalyzeMealHandler({
  env,
  fetch,
  verifyToken: async (token) => {
    const { data, error } = await authClient.auth.getUser(token);
    if (error || !data?.user) return null;
    return { id: data.user.id, lastSignInAt: data.user.last_sign_in_at ?? null };
  },
  loadProfile: async (userId) => {
    const { data, error } = await adminClient
      .from("user_foundations")
      .select("age, is_completed")
      .eq("user_id", userId)
      .maybeSingle();
    if (error) throw new Error("profile_query_failed");
    return data ? { age: data.age, isCompleted: data.is_completed === true } : null;
  },
  rateLimit: async (userId, rule) => {
    const { data, error } = await adminClient.rpc("consume_edge_rate_limit", {
      p_user_id: userId,
      p_bucket: rule.bucket,
      p_limit: rule.limit,
      p_window_seconds: rule.windowSeconds,
    });
    if (error) throw new Error("rate_limit_rpc_failed");
    return decisionFromRpcRow(data);
  },
}));
