import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const url=Deno.env.get("SUPABASE_URL")!, serviceKey=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin=createClient(url,serviceKey);
// Scheduler authentication: a dedicated high-entropy secret in x-cron-secret,
// validated against Vault by account_deletion_cron_authorized() with the
// service-role client. Never a bearer token — the previous schedule presented a
// raw shared secret as `Authorization: Bearer`, which is not a valid JWT, so
// every invocation was rejected with 401 and no deletion was ever processed.
// The secret also no longer rides in an Authorization header on the pg_net path:
// net.http_request_queue has row security disabled and grants SELECT to PUBLIC,
// so a queued Authorization header is readable by any role with net USAGE.
Deno.serve(async(req)=>{
 if(req.method!=="POST") return new Response("Method Not Allowed",{status:405});
 const supplied=req.headers.get("x-cron-secret");
 if(!supplied) return new Response("Unauthorized",{status:401});
 const {data:authorized,error:authzError}=await admin.rpc("account_deletion_cron_authorized",{p_secret:supplied});
 if(authzError||authorized!==true) return new Response("Unauthorized",{status:401});
 const {data:claims,error}=await admin.rpc("claim_account_deletion_requests",{p_limit:25});
 if(error){console.error("privacy claim failed",error);return Response.json({ok:false,error:"claim_failed"},{status:500});}
 let completed=0,deferred=0;
 for(const r of claims??[]){
  const d=await admin.auth.admin.deleteUser(r.user_id);
  if(d.error){deferred++;await admin.rpc("finalize_account_deletion",{p_request_id:r.request_id,p_success:false,p_note:`Auth deletion failed: ${d.error.message}`});continue;}
  const f=await admin.rpc("finalize_account_deletion",{p_request_id:r.request_id,p_success:true,p_note:"Personal account authentication record deleted by privacy processor."});
  if(f.error){console.error("privacy finalize failed",r.request_id,f.error);deferred++;}else completed++;
 }
 return Response.json({ok:true,claimed:claims?.length??0,completed,deferred});
});