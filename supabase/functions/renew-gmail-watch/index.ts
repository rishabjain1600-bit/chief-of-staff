// renew-gmail-watch — called by pg_cron every 6 days
//
// Loops over all profiles with a Google refresh token and renews
// the Gmail watch() subscription for each. Safe to call multiple times.
// Must be deployed with --no-verify-jwt (called by cron, not a user).

import { createClient } from "npm:@supabase/supabase-js@2";
import { corsHeaders, handleCors } from "../_shared/cors.ts";
import { getValidAccessToken } from "../_shared/google-calendar.ts";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

Deno.serve(async (req) => {
  const cors = handleCors(req);
  if (cors) return cors;

  // Require the internal service role secret so random callers can't trigger this
  const authHeader = req.headers.get("Authorization") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  if (!authHeader.includes(serviceKey)) {
    return new Response("Forbidden", { status: 403 });
  }

  const topic = Deno.env.get("GMAIL_PUBSUB_TOPIC")!;

  // Fetch all users who have a Google refresh token
  const { data: profiles, error } = await supabase
    .from("profiles")
    .select("id, email, google_refresh_token")
    .not("google_refresh_token", "is", null);

  if (error) {
    console.error("Failed to fetch profiles:", error.message);
    return new Response(JSON.stringify({ error: error.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const results: { userId: string; ok: boolean; error?: string }[] = [];

  for (const profile of profiles ?? []) {
    try {
      const accessToken = await getValidAccessToken(supabase, profile.id);

      const watchRes = await fetch(
        "https://www.googleapis.com/gmail/v1/users/me/watch",
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${accessToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ topicName: topic, labelIds: ["INBOX"] }),
        },
      );

      if (!watchRes.ok) {
        const err = await watchRes.text();
        console.error(`watch() failed for ${profile.email}:`, err);
        results.push({ userId: profile.id, ok: false, error: err });
        continue;
      }

      const watchData = await watchRes.json();
      const historyId = watchData.historyId?.toString();

      await supabase
        .from("profiles")
        .update({ gmail_history_id: historyId })
        .eq("id", profile.id);

      console.log(`Renewed watch for ${profile.email} — historyId: ${historyId}`);
      results.push({ userId: profile.id, ok: true });
    } catch (e) {
      console.error(`Error renewing watch for ${profile.email}:`, e.message);
      results.push({ userId: profile.id, ok: false, error: e.message });
    }
  }

  return new Response(JSON.stringify({ renewed: results.length, results }), {
    status: 200,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
});
