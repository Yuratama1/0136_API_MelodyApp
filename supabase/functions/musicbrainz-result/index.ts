import { dispatch } from "../_shared/dispatch.ts";

import { createClient } from "npm:@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "GET") {
    return Response.json({ error: "METHOD_NOT_ALLOWED" }, { status: 405 });
  }

  const authorization = req.headers.get("Authorization");

  if (!authorization) {
    return Response.json({ error: "UNAUTHORIZED" }, { status: 401 });
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
  });

  const {
    data: { user },
    error: authError,
  } = await authClient.auth.getUser();

  if (authError || !user) {
    return Response.json({ error: "UNAUTHORIZED" }, { status: 401 });
  }

  const { data: profile } = await authClient.from("users").select("role").eq("id",user.id).single();
  if (profile?.role !== "admin") return Response.json({error:"ADMIN_REQUIRED"},{status:403});

  const jobId = new URL(req.url).searchParams.get("job_id");

  if (!jobId || !/^[0-9a-f-]{36}$/i.test(jobId)) {
    return Response.json({ error: "INVALID_JOB_ID" }, { status: 400 });
  }

  const serviceClient = createClient(supabaseUrl, serviceKey);

  const { data: job, error } = await serviceClient
    .schema("melody_integration")
    .from("musicbrainz_jobs")
    .select("id, request_user_id, status, result, error_code, error_message")
    .eq("id", jobId)
    .eq("request_user_id", user.id)
    .single();

  if (error || !job) {
    return Response.json({ error: "JOB_NOT_FOUND" }, { status: 404 });
  }

  if (["queued", "processing"].includes(job.status) && !await dispatch()) {
    return Response.json({ error: "WORKER_UNAVAILABLE" }, { status: 503 });
  }
  return Response.json({
    job_id: job.id,
    status: job.status,
    result: job.result,
    error: job.error_code
      ? {
          code: job.error_code,
          message: job.error_message,
        }
      : null,
  }, {
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
    },
  });
});
