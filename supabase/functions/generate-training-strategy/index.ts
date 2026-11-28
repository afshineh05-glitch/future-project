import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function clampTrainingDays(value: unknown): number {
  const parsed = Number(value);
  return Number.isFinite(parsed) ? Math.min(6, Math.max(2, Math.round(parsed))) : 3;
}

function buildDayStrategies(days: number) {
  const templates = days <= 3
    ? [
      ["Full Body A", "Squat, push and pull", "Prioritize compound strength work, then balanced accessories."],
      ["Full Body B", "Hinge, upper body and core", "Build posterior-chain strength with complementary upper-body volume."],
      ["Full Body C", "Balanced hypertrophy", "Finish the week with controlled full-body volume and technique quality."],
    ]
    : [
      ["Upper A", "Chest, back and shoulders", "Lead with demanding upper-body compounds, then targeted accessories."],
      ["Lower A", "Quads, glutes and core", "Build lower-body strength with a squat-dominant session."],
      ["Upper B", "Back, shoulders and arms", "Use pull emphasis while maintaining balanced pressing volume."],
      ["Lower B", "Hamstrings, glutes and calves", "Use a hinge emphasis with stable unilateral assistance."],
      ["Full Body", "Balanced hypertrophy", "Add moderate full-body volume without duplicating high-fatigue work."],
      ["Conditioning", "Work capacity and core", "Develop sustainable conditioning with low-complexity movements."],
    ];
  return Array.from({ length: days }, (_, index) => {
    const template = templates[index] ?? templates[templates.length - 1];
    return {
      day_number: index + 1,
      title: template[0],
      focus: template[1],
      session_strategy: template[2],
    };
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed." }, 405);

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      return jsonResponse({ error: "Supabase environment is not configured." }, 500);
    }

    const authorization = req.headers.get("Authorization") ?? "";
    if (!authorization.startsWith("Bearer ")) return jsonResponse({ error: "Unauthorized." }, 401);

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });
    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData.user?.id) {
      return jsonResponse({ error: "Your session expired. Please sign in again." }, 401);
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    });
    const userId = userData.user.id;
    const { data: foundation, error: foundationError } = await admin
      .from("user_foundations").select("*").eq("user_id", userId).maybeSingle();
    if (foundationError) {
      console.error("Foundation lookup failed:", foundationError.message);
      return jsonResponse({ error: "Could not read My Foundation. Please try again." }, 500);
    }
    if (!foundation || foundation.is_completed !== true) {
      return jsonResponse({ error: "Complete My Foundation before generating a Training Plan." }, 400);
    }

    // Circumference measurements are optional progress metadata, never a gate.
    const trainingDays = clampTrainingDays(foundation.training_days_per_week);
    const cycleWeeks = 4;
    const goal = String(foundation.primary_goal ?? "").trim() || "Build strength and improve body composition";
    const strategy = {
      cycle_summary: `${cycleWeeks}-week plan for ${goal.toLowerCase()}.`,
      cycle_strategy: "Use repeatable sessions, progressive overload, balanced movement patterns, and recovery-aware volume.",
      muscle_priorities: [
        { muscle_group: "full_body", priority: "high", reason: "Supports the selected goal with balanced development." },
        { muscle_group: "core", priority: "medium", reason: "Supports stability and compound training quality." },
      ],
      day_strategies: buildDayStrategies(trainingDays),
    };

    const { error: draftError } = await admin.from("training_strategy_drafts").upsert({
      user_id: userId,
      strategy,
      training_days: trainingDays,
      cycle_weeks: cycleWeeks,
      status: "ready",
      updated_at: new Date().toISOString(),
    }, { onConflict: "user_id" });
    if (draftError) {
      console.error("Strategy persistence failed:", draftError.message);
      return jsonResponse({ error: "The strategy was built but could not be saved. Please retry." }, 500);
    }

    return jsonResponse({ created: true, status: "ready", trainingDays, cycleWeeks });
  } catch (error) {
    console.error("generate-training-strategy error:", error);
    return jsonResponse({ error: "Could not build the Training Strategy. Please retry." }, 500);
  }
});
