import { NextRequest, NextResponse } from "next/server";
import { createClient } from "@/lib/supabase/server";
export async function GET(request:NextRequest){
 const s=await createClient();const {data:{user}}=await s.auth.getUser();if(!user)return NextResponse.redirect(new URL("/login",request.url));
 const job=request.nextUrl.searchParams.get("job");const other=request.nextUrl.searchParams.get("user");if(!job||!other)return NextResponse.redirect(new URL("/messages",request.url));
 const {data,error}=await s.rpc("worknova_get_or_create_conversation",{p_job_id:job,p_other_user_id:other});
 if(error)return NextResponse.redirect(new URL(`/messages?error=${encodeURIComponent(error.message)}`,request.url));
 return NextResponse.redirect(new URL(`/messages/${data}`,request.url));
}
