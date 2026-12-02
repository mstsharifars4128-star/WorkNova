"use client";
import { useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
export default function StartConversationButton({jobId,otherUserId,label="Message"}:{jobId:string;otherUserId:string;label?:string}) {
 const [busy,setBusy]=useState(false); const [error,setError]=useState(""); const router=useRouter();
 async function start(){setBusy(true);setError("");const s=createClient();const {data,error}=await s.rpc("worknova_get_or_create_conversation",{p_job_id:jobId,p_other_user_id:otherUserId});if(error){setError(error.message);setBusy(false);return;}router.push(`/messages/${data}`);}
 return <div><button type="button" className="btn secondary" disabled={busy} onClick={start}>{busy?"Opening…":label}</button>{error&&<p className="error" role="alert">{error}</p>}</div>;
}
