// supabase/functions/help_friend/index.ts
// Edge function stub: validates cooldown and inserts help_action.
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

serve(async (req) => {
  const { helper_id, host_id, action_type } = await req.json();
  // TODO: validate cooldown server-side
  return new Response(JSON.stringify({ allowed: true, cooldown_remaining_sec: 0, effect: {} }), {
    headers: { "Content-Type": "application/json" },
  });
});
