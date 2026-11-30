import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const COOLDOWNS: Record<string, { window: string; max: number }> = {
  prep: { window: "1 hour", max: 1 },
  accelerate: { window: "1 day", max: 3 },
  serve: { window: "1 day", max: 5 },
  bonus: { window: "1 day", max: 1 },
};

function json(obj: any) {
  return new Response(JSON.stringify(obj), { headers: { "Content-Type": "application/json" } });
}

serve(async (req) => {
  const { helper_id, host_id, action_type } = await req.json();
  if (!helper_id || !host_id || !action_type) {
    return json({ allowed: false, error: "missing params" });
  }
  const cd = COOLDOWNS[action_type];
  if (!cd) return json({ allowed: false, error: "invalid action" });

  const supabase = createClient(SUPABASE_URL, SERVICE_ROLE);
  const windowStart = new Date();
  if (cd.window === "1 hour") windowStart.setHours(windowStart.getHours() - 1);
  else windowStart.setDate(windowStart.getDate() - 1);

  const { count, error } = await supabase
    .from("help_actions")
    .select("*", { count: "exact", head: true })
    .eq("helper_id", helper_id)
    .eq("host_id", host_id)
    .eq("action_type", action_type)
    .gte("created_at", windowStart.toISOString());

  if (error) return json({ allowed: false, error: error.message });

  const used = count || 0;
  if (used >= cd.max) {
    const { data: last } = await supabase
      .from("help_actions")
      .select("created_at")
      .eq("helper_id", helper_id)
      .eq("host_id", host_id)
      .eq("action_type", action_type)
      .order("created_at", { ascending: false })
      .limit(1);
    const lastTime = last?.[0]?.created_at ? new Date(last[0].created_at) : null;
    let remaining = 0;
    if (lastTime) {
      const windowEnd = new Date(lastTime);
      if (cd.window === "1 hour") windowEnd.setHours(windowEnd.getHours() + 1);
      else windowEnd.setDate(windowEnd.getDate() + 1);
      remaining = Math.max(0, Math.ceil((windowEnd.getTime() - Date.now()) / 1000));
    }
    return json({ allowed: false, cooldown_remaining_sec: remaining, effect: {} });
  }

  const { error: insErr } = await supabase
    .from("help_actions")
    .insert({ helper_id, host_id, action_type });
  if (insErr) return json({ allowed: false, error: insErr.message });

  let effect: any = {};
  switch (action_type) {
    case "prep": effect = { prep_done: true }; break;
    case "accelerate": effect = { speed_multiplier: 2.0, duration_sec: 300 }; break;
    case "serve": effect = { served: true, bonus_coins: 10 }; break;
    case "bonus": effect = { speed_multiplier: 1.2, duration_sec: 600 }; break;
  }
  return json({ allowed: true, cooldown_remaining_sec: 0, effect });
});
