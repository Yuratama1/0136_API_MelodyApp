// Called only for an authenticated admin's own pending job.
export async function dispatch() {
  const secret = Deno.env.get("MUSICBRAINZ_WORKER_SECRET");
  const base = Deno.env.get("SUPABASE_URL");
  if (!secret || !base) return false;
  try {
    const response = await fetch(base + "/functions/v1/musicbrainz-worker", {
      method: "POST",
      redirect: "error",
      headers: { "X-Melody-Worker-Secret": secret },
    });
    await response.body?.cancel();
    return response.ok;
  } catch {
    return false;
  }
}
