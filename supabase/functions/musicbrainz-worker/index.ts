
import { createClient } from "npm:@supabase/supabase-js@2";

const INTERVAL_MS = 1100;
const CACHE_TTL_HOURS = 24;
const MAX_ATTEMPTS = 5;

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const workerSecret = Deno.env.get("MUSICBRAINZ_WORKER_SECRET");

async function secretMatches(provided: string | null): Promise<boolean> {
  if (!workerSecret || !provided) return false;
  const [expectedHash, providedHash] = await Promise.all([
    crypto.subtle.digest("SHA-256", new TextEncoder().encode(workerSecret)),
    crypto.subtle.digest("SHA-256", new TextEncoder().encode(provided)),
  ]);
  const expected = new Uint8Array(expectedHash);
  const actual = new Uint8Array(providedHash);
  let difference = expected.length ^ actual.length;
  for (let i = 0; i < Math.max(expected.length, actual.length); i++) {
    difference |= (expected[i] ?? 0) ^ (actual[i] ?? 0);
  }
  return difference === 0;
}

const db = createClient(supabaseUrl, serviceKey);

function retryDelay(attempt: number): number {
  const base = Math.min(60_000, 2 ** attempt * 1000);
  const jitter = Math.floor(Math.random() * 1000);
  return base + jitter;
}

// Keep the original message recoverable if scheduling a retry fails.
async function reschedule(jobId: string, messageId: number, delay: number) {
  const { error } = await db.rpc("send_musicbrainz_job_delayed", {
    p_job_id: jobId,
    p_delay_seconds: delay,
  });
  if (error) return Response.json({ error: "QUEUE_ERROR" }, { status: 503 });
  await db.rpc("archive_musicbrainz_message", { p_message_id: messageId });
  return Response.json({ status: "retry_scheduled" }, { status: 202 });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return Response.json({ error: "METHOD_NOT_ALLOWED" }, { status: 405 });
  }

  if (!await secretMatches(req.headers.get("X-Melody-Worker-Secret"))) {
    return Response.json({ error: "UNAUTHORIZED" }, { status: 401 });
  }

  const workerId = crypto.randomUUID();

  const { data: messages, error: readError } = await db.rpc(
    "read_musicbrainz_job",
    { p_visibility_seconds: 120 },
  );

  if (readError) {
    return Response.json({ error: "QUEUE_READ_FAILED" }, { status: 500 });
  }

  if (!messages?.length) {
    return Response.json({ status: "idle" });
  }

  const message = messages[0];
  const jobId = message.message.job_id;

  const { data: job, error: jobError } = await db
    .schema("melody_integration")
    .from("musicbrainz_jobs")
    .select("*")
    .eq("id", jobId)
    .single();

  if (jobError) return Response.json({error:"JOB_READ_FAILED"},{status:503});
  if (!job || ["completed","failed","rate_gate"].includes(job.status)) {
    await db.rpc("delete_musicbrainz_message", {
      p_message_id: message.msg_id,
    });

    return Response.json({ error: "JOB_NOT_FOUND" }, { status: 404 });
  }

  let acquired = false;

  try {
    const { data: gate, error: gateError } = await db
      .schema("melody_integration")
      .rpc("acquire_rate_gate", {
        p_owner: workerId,
        p_lease_seconds: 120,
      });

    if (gateError) throw gateError;

    acquired = Boolean(gate?.[0]?.acquired);

    if (!acquired) {
      return await reschedule(jobId, message.msg_id, 2);
    }

    const { error: startError } = await db
      .schema("melody_integration")
      .from("musicbrainz_jobs")
      .update({
        status: "processing",
        attempts: job.attempts + 1,
        updated_at: new Date().toISOString(),
      })
      .eq("id", jobId);

    if (startError) return Response.json({ error: "JOB_UPDATE_FAILED" }, { status: 503 });
    const entity = job.entity_type;

    const searchValue = job.external_id || job.search_query;

    const endpoint = job.external_id
      ? `https://musicbrainz.org/ws/2/${entity}/${encodeURIComponent(searchValue)}`
      : `https://musicbrainz.org/ws/2/${entity}/?query=${encodeURIComponent(searchValue)}`;

    const url = job.external_id
      ? `${endpoint}?fmt=json`
      : `${endpoint}&fmt=json`;

    const response = await fetch(url, {
      signal: AbortSignal.timeout(15000),
      headers: {
        "Accept": "application/json",
        "User-Agent": "Melody/1.0 (development)",
      },
    });

    if (response.status === 503) {
      throw new Error("MUSICBRAINZ_503");
    }

    if (!response.ok) {
      throw new Error(`MUSICBRAINZ_HTTP_${response.status}`);
    }

    const result = await response.json();

    await db
      .schema("melody_integration")
      .from("musicbrainz_cache")
      .upsert({
        cache_key: `${entity}:${job.external_id ? "id:" + job.external_id.toLowerCase() : "query:" + job.search_query.toLowerCase()}`,
        entity_type: entity,
        response: result,
        created_at: new Date().toISOString(),
        expires_at: new Date(
          Date.now() + CACHE_TTL_HOURS * 60 * 60 * 1000,
        ).toISOString(),
      });

    const { error: completionError } = await db
      .schema("melody_integration")
      .from("musicbrainz_jobs")
      .update({
        status: "completed",
        error_code: null,
        error_message: null,
        result,
        completed_at: new Date().toISOString(),
        updated_at: new Date().toISOString(),
      })
      .eq("id", jobId);

    if (completionError) throw completionError;
    await db.rpc("delete_musicbrainz_message", {
      p_message_id: message.msg_id,
    });

    return Response.json({ status: "completed", job_id: jobId });
  } catch (error) {
    const attempt = job.attempts + 1;
    const messageText = error instanceof Error ? error.message : "UNKNOWN_ERROR";

    if (attempt < MAX_ATTEMPTS) {
      const delay = retryDelay(attempt);

      await db
        .schema("melody_integration")
        .from("musicbrainz_jobs")
        .update({
          status: "queued",
          error_code: "UPSTREAM_RETRY",
          error_message: messageText,
          updated_at: new Date().toISOString(),
        })
        .eq("id", jobId);

      return await reschedule(jobId, message.msg_id, Math.ceil(delay / 1000));
    }

    const { error: failureError } = await db
      .schema("melody_integration")
      .from("musicbrainz_jobs")
      .update({
        status: "failed",
        error_code: "UPSTREAM_FAILURE",
        error_message: messageText,
        updated_at: new Date().toISOString(),
      })
      .eq("id", jobId);

    if (failureError) return Response.json({ error: "JOB_UPDATE_FAILED" }, { status: 503 });
    await db.rpc("delete_musicbrainz_message", { p_message_id: message.msg_id });
    return Response.json({ status: "failed" });
  } finally {
    if (acquired) {
      await db
        .schema("melody_integration")
        .rpc("release_rate_gate", {
          p_owner: workerId,
          p_interval_ms: INTERVAL_MS,
        });
    }
  }
});
