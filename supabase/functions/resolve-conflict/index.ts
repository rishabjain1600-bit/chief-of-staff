// resolve-conflict — called by iOS on "Skip for now" tap
// JWT-authenticated. user_id from JWT claims only.

import { createClient } from "npm:@supabase/supabase-js@2";
import { corsHeaders, handleCors } from "../_shared/cors.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  try {
    // ── Auth ─────────────────────────────────────────────────────────────
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) {
      return error("Missing authorization", 401);
    }

    const { data: { user }, error: authErr } = await createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
    ).auth.getUser(authHeader.replace("Bearer ", ""));

    if (authErr || !user) return error("Invalid token", 401);
    const userId = user.id;

    // ── Request body ─────────────────────────────────────────────────────
    const { parsed_event_id } = await req.json();
    if (!parsed_event_id) return error("parsed_event_id required", 400);

    // ── Verify ownership ─────────────────────────────────────────────────
    const { data: parsedEvent } = await supabase
      .from("parsed_events")
      .select("id, status")
      .eq("id", parsed_event_id)
      .eq("user_id", userId)
      .is("deleted_at", null)
      .single();

    if (!parsedEvent) return error("Event not found", 404);

    // ── Mark as dismissed ────────────────────────────────────────────────
    await supabase
      .from("parsed_events")
      .update({ status: "dismissed" })
      .eq("id", parsed_event_id);

    // ── Resolve any open conflict row ────────────────────────────────────
    await supabase
      .from("conflicts")
      .update({ resolution: "dismissed", resolved_at: new Date().toISOString() })
      .eq("parsed_event_id", parsed_event_id)
      .eq("resolution", "pending");

    // ── Record user action in cos_decisions ──────────────────────────────
    await supabase
      .from("cos_decisions")
      .update({ user_action: "dismissed", user_acted_at: new Date().toISOString() })
      .eq("source_entity_id", parsed_event_id)
      .eq("user_id", userId)
      .is("user_action", null);

    return new Response(
      JSON.stringify({ success: true }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (e) {
    console.error("resolve-conflict error:", e);
    return error(e.message, 500);
  }
});

function error(message: string, status: number): Response {
  return new Response(JSON.stringify({ error: message }), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
