// Edge Function entry point for my-why-recovery-key. All logic lives in
// handler.ts (tested locally). Previous deployed version:
// audit/deployed_functions/2026-11-26/my-why-recovery-key/index.ts (= git HEAD).

import { createClient } from "npm:@supabase/supabase-js@2";
import { createRecoveryHandler, type EnvelopeRow } from "./handler.ts";
import { decisionFromRpcRow } from "../_shared/rate_limit.ts";

const env = (name: string) => Deno.env.get(name);
const supabaseUrl = env("SUPABASE_URL") ?? "";
const anonKey = env("SUPABASE_ANON_KEY") ?? "";
const serviceRoleKey = env("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const clientOptions = {
  auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
};
const authClient = createClient(supabaseUrl, anonKey, clientOptions);
const admin = createClient(supabaseUrl, serviceRoleKey, clientOptions);
const ENVELOPE_COLUMNS = "wrapped_key_ciphertext, wrapped_key_nonce, wrapped_key_mac, wrapping_version";

Deno.serve(createRecoveryHandler({
  env,
  verifyToken: async (token) => {
    const { data, error } = await authClient.auth.getUser(token);
    if (error || !data?.user) return null;
    return { id: data.user.id, lastSignInAt: data.user.last_sign_in_at ?? null };
  },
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
  store: {
    getEnvelope: async (userId) => {
      const { data, error } = await admin.from("my_why_key_envelopes")
        .select(ENVELOPE_COLUMNS).eq("user_id", userId).maybeSingle();
      if (error) throw new Error("envelope_read_failed");
      return (data as EnvelopeRow | null) ?? null;
    },
    insertEnvelope: async (userId, row) => {
      const { error } = await admin.from("my_why_key_envelopes").insert({ user_id: userId, ...row });
      if (!error) return "inserted";
      if (error.code === "23505") return "conflict";
      throw new Error("envelope_insert_failed");
    },
    deleteEnvelope: async (userId) => {
      const { error } = await admin.from("my_why_key_envelopes").delete().eq("user_id", userId);
      if (error) throw new Error("envelope_delete_failed");
    },
    contentState: async (userId) => {
      const [entries, voice] = await Promise.all([
        admin.from("my_why_entries")
          .select("encryption_version, has_text, has_voice, has_video").eq("user_id", userId),
        admin.from("my_why_voice_recordings").select("encryption_version").eq("user_id", userId),
      ]);
      if (entries.error || voice.error) throw new Error("content_state_failed");
      const entryRows = (entries.data ?? []) as Array<
        { encryption_version: number; has_text: boolean; has_voice: boolean; has_video: boolean }
      >;
      const voiceRows = (voice.data ?? []) as Array<{ encryption_version: number }>;
      // An archived "start fresh" row is v2 but empty; it holds no encrypted
      // data, so it must not block creating the first recovery key.
      const entryHasPayload = (row: typeof entryRows[number]) =>
        row.has_text === true || row.has_voice === true || row.has_video === true;
      return {
        hasAnyContent: entryRows.length > 0 || voiceRows.length > 0,
        hasV2Content:
          entryRows.some((row) => Number(row.encryption_version) >= 2 && entryHasPayload(row)) ||
          voiceRows.some((row) => Number(row.encryption_version) >= 2),
      };
    },
  },
}));
