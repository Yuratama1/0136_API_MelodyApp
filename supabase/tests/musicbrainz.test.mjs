// Node 24+; load the actual Edge handlers with isolated local dependencies.
import { registerHooks } from "node:module";
import test from "node:test";
import assert from "node:assert/strict";

const id = "11111111-2222-3333-4444-555555555555";
const url = "https://example.invalid";
const secret = "fixture";
const handlers = {};
let role, job, calls, gate, queueError, cache, current;
globalThis.Deno = {
  env: { get: key => key === "SUPABASE_URL" ? url : secret },
  serve: handler => { handlers[current] = handler; },
};
globalThis.createClient = () => ({
  auth: { getUser: () => ({data:{user:{id:"admin-id"}}}) },
  schema() { return this; },
  from(table) {
    assert.ok(["users","musicbrainz_jobs","musicbrainz_cache"].includes(table));
    this.table = table;
    return this;
  },
  select() { return this; },
  eq(key,value) { calls.push([key,value]); return this; },
  gt() { return this; },
  maybeSingle() { return {data:cache}; },
  single() { return {data:this.table === "users" ? {role} : {...job}}; },
  insert(row) { job = {...row,id,attempts:0}; return this; },
  update(row) { Object.assign(job,row); return this; },
  upsert(row) { cache = row; },
  rpc(name) {
    calls.push(name);
    if (name === "read_musicbrainz_job") return {data:[{msg_id:1,message:{job_id:id}}]};
    if (name === "acquire_rate_gate") return {data:[{acquired:gate}]};
    if (name === "send_musicbrainz_job_delayed") return {error:queueError};
    return {};
  },
});
registerHooks({
  resolve(specifier,context,next) {
    if (specifier === "npm:@supabase/supabase-js@2") {
      return {shortCircuit:true,url:"data:text/javascript,export const createClient=globalThis.createClient"};
    }
    return next(specifier,context);
  },
});
for (current of ["worker","search","result"]) {
  await import("../functions/musicbrainz-" + current + "/index.ts");
}
globalThis.fetch = async (target,init) => {
  if (target === url + "/functions/v1/musicbrainz-worker") {
    return handlers.worker(new Request(target,init));
  }
  assert.equal(target,"https://musicbrainz.org/ws/2/artist/" + id + "?fmt=json");
  return Response.json({id,name:"Fixture"});
};
test.beforeEach(() => {
  role = "admin";
  gate = true;
  queueError = job = cache = null;
  calls = [];
});
const search = (body = {entity_type:"artist",external_id:id}) =>
  handlers.search(new Request(url,{method:"POST",headers:{Authorization:"Bearer fixture"},body:JSON.stringify(body)}));
const result = () => handlers.result(new Request(url+"?job_id="+id,{headers:{Authorization:"Bearer fixture"}}));

test("non-admin cannot enqueue or read",async () => {
  role = "user";
  assert.equal((await search()).status,403);
  assert.equal((await result()).status,403);
  assert.equal(job,null);
});
test("worker rejects public requests before reading queue",async () => {
  for (const headers of [{},{"X-Melody-Worker-Secret":"wrong"}]) {
    assert.equal((await handlers.worker(new Request(url,{method:"POST",headers}))).status,401);
  }
  assert.deepEqual(calls,[]);
});
test("invalid input never creates a job",async () => {
  for (const body of [null,{entity_type:["artist"],query:"x"},{entity_type:"artist",external_id:"bad"}]) {
    assert.equal((await search(body)).status,400);
  }
  assert.equal(job,null);
});
test("authenticated lookup, worker, owner filter and cache",async () => {
  assert.equal((await search()).status,202);
  assert.equal(job.request_user_id,"admin-id");
  assert.equal(job.status,"completed");
  assert.ok(calls.includes("release_rate_gate"));
  assert.ok(calls.includes("delete_musicbrainz_message"));
  assert.deepEqual((await (await result()).json()).result,{id,name:"Fixture"});
  assert.ok(calls.some(c => c[0]==="request_user_id" && c[1]==="admin-id"));
  assert.equal((await (await search()).json()).source,"cache");
  assert.equal(cache.cache_key,"artist:id:"+id);
});
test("rate gate retries before archiving",async () => {
  gate = false;
  assert.equal((await search()).status,202);
  assert.ok(calls.includes("send_musicbrainz_job_delayed"));
  assert.ok(calls.indexOf("archive_musicbrainz_message") > calls.indexOf("send_musicbrainz_job_delayed"));
});
test("failed retry preserves original message",async () => {
  gate = false;
  queueError = "offline";
  assert.equal((await search()).status,503);
  assert.ok(calls.includes("send_musicbrainz_job_delayed"));
  assert.ok(!calls.includes("archive_musicbrainz_message"));
  assert.ok(!calls.includes("delete_musicbrainz_message"));
});
