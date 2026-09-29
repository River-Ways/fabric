import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const url=Deno.env.get("SUPABASE_URL")!, serviceKey=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin=createClient(url,serviceKey);
Deno.serve(async(req)=>{
 if(req.method!=="POST") return new Response("Method Not Allowed",{status:405});
 if((req.headers.get("authorization")??"")!==`Bearer ${serviceKey}`) return new Response("Unauthorized",{status:401});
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