import { dispatch } from "../_shared/dispatch.ts";

import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const jsonResponse = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "METHOD_NOT_ALLOWED" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return jsonResponse({ error: "SERVER_CONFIGURATION_ERROR" }, 500);
  }

  const authorization = req.headers.get("Authorization");

  if (!authorization) {
    return jsonResponse({ error: "UNAUTHORIZED" }, 401);
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    global: {
      headers: { Authorization: authorization },
    },
  });

  const {
    data: { user },
    error: authError,
  } = await authClient.auth.getUser();

  if (authError || !user) {
    return jsonResponse({ error: "UNAUTHORIZED" }, 401);
  }

  const { data: profile, error: profileError } = await authClient
    .from("users")
    .select("role")
    .eq("id", user.id)
    .single();

  if (profileError || profile?.role !== "admin") {
    return jsonResponse({ error: "ADMIN_REQUIRED" }, 403);
  }

  let body: Record<string, unknown>;

  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "INVALID_JSON" }, 400);
  }

  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return jsonResponse({ error: "INVALID_SEARCH_INPUT" }, 400);
  }
  const entityType = body.entity_type;
  const query = typeof body.query === "string"
    ? body.query.trim()
    : "";
  const externalId = typeof body.external_id === "string"
    ? body.external_id.trim()
    : "";

  if (typeof entityType !== "string" || !["artist", "release", "recording"].includes(entityType)) {
    return jsonResponse({ error: "INVALID_ENTITY_TYPE" }, 400);
  }

  if (Boolean(query) === Boolean(externalId) || query.length > 200 ||
      (externalId && !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(externalId))) {
    return jsonResponse({ error: "INVALID_SEARCH_INPUT" }, 400);
  }

  const serviceClient = createClient(supabaseUrl, serviceRoleKey);

  const normalizedInput = externalId ? "id:" + externalId.toLowerCase() : "query:" + query.toLowerCase();
  const cacheKey = `${entityType}:${normalizedInput}`;

  const { data: cached } = await serviceClient
    .schema("melody_integration")
    .from("musicbrainz_cache")
    .select("response, expires_at")
    .eq("cache_key", cacheKey)
    .gt("expires_at", new Date().toISOString())
    .maybeSingle();

  if (cached) {
    return jsonResponse({
      status: "completed",
      source: "cache",
      result: cached.response,
    });
  }

  const { data: job, error: jobError } = await serviceClient
    .schema("melody_integration")
    .from("musicbrainz_jobs")
    .insert({
      request_user_id: user.id,
      entity_type: entityType,
      search_query: query || null,
      external_id: externalId || null,
      status: "queued",
    })
    .select("id")
    .single();

  if (jobError || !job) {
    return jsonResponse({ error: "JOB_CREATION_FAILED" }, 500);
  }

  const { error: queueError } = await serviceClient.rpc(
    "send_musicbrainz_job",
    { p_job_id: job.id },
  );

  if (queueError) {
    await serviceClient
      .schema("melody_integration")
      .from("musicbrainz_jobs")
      .update({
        status: "failed",
        error_code: "QUEUE_ERROR",
        error_message: "Unable to enqueue search request",
      })
      .eq("id", job.id);

    return jsonResponse({ error: "QUEUE_ERROR" }, 500);
  }

  if (!await dispatch()) return jsonResponse({ error: "WORKER_UNAVAILABLE" }, 503);
  return jsonResponse({
    status: "queued",
    job_id: job.id,
  }, 202);
});
