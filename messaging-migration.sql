-- WorkNova conversations, messages and private file sharing.
-- Run after schema.sql and the existing payment/profile/operations migrations.
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.conversation_participants (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key(conversation_id,user_id)
);
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null default '',
  attachment_path text,
  attachment_name text,
  created_at timestamptz not null default now(),
  constraint message_has_content check (length(trim(body)) > 0 or attachment_path is not null),
  constraint message_body_length check (char_length(body) <= 5000)
);
create index if not exists messages_conversation_created on public.messages(conversation_id,created_at);
create index if not exists conversation_participants_user on public.conversation_participants(user_id);

alter table public.conversations enable row level security;
alter table public.conversation_participants enable row level security;
alter table public.messages enable row level security;

create or replace function public.worknova_is_conversation_participant(p_conversation_id uuid)
returns boolean language sql stable security definer set search_path=public set row_security=off as $$
 select exists(select 1 from public.conversation_participants cp where cp.conversation_id=p_conversation_id and cp.user_id=auth.uid());
$$;
revoke all on function public.worknova_is_conversation_participant(uuid) from public, anon;
grant execute on function public.worknova_is_conversation_participant(uuid) to authenticated;

drop policy if exists "Conversation participants can read conversations" on public.conversations;
create policy "Conversation participants can read conversations" on public.conversations
 for select using (public.worknova_is_conversation_participant(conversations.id));
drop policy if exists "Users can read conversation memberships" on public.conversation_participants;
create policy "Users can read conversation memberships" on public.conversation_participants
 for select using (public.worknova_is_conversation_participant(conversation_participants.conversation_id));
drop policy if exists "Participants can read messages" on public.messages;
create policy "Participants can read messages" on public.messages for select
 using (public.worknova_is_conversation_participant(messages.conversation_id));
drop policy if exists "Participants can send messages" on public.messages;
create policy "Participants can send messages" on public.messages for insert
 with check (sender_id=auth.uid() and public.worknova_is_conversation_participant(messages.conversation_id));
-- Messages are immutable to users; no update/delete policies are intentionally provided.

-- Start a thread only when the caller has a proposal for the job and the other
-- participant is that job's client. The function reuses a thread for the same pair.
create or replace function public.worknova_start_conversation(p_job_id uuid)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_user uuid := auth.uid(); v_client uuid; v_freelancer uuid; v_conversation uuid;
begin
 if v_user is null then raise exception 'Authentication required'; end if;
 select j.client_id into v_client from public.jobs j where j.id=p_job_id;
 if v_client is null then raise exception 'Job not found'; end if;
 if v_user=v_client then
   select p.freelancer_id into v_freelancer from public.proposals p where p.job_id=p_job_id and p.status in ('pending','accepted') order by p.created_at desc limit 1;
 else
   select p.freelancer_id into v_freelancer from public.proposals p where p.job_id=p_job_id and p.freelancer_id=v_user and p.status in ('pending','accepted') limit 1;
   if v_freelancer is null then raise exception 'Only the job client or a proposing freelancer can start this conversation'; end if;
 end if;
 if v_freelancer is null then raise exception 'No eligible proposal found for this job'; end if;
 select c.id into v_conversation from public.conversations c where c.job_id=p_job_id and exists(select 1 from public.conversation_participants cp where cp.conversation_id=c.id and cp.user_id=v_client) and exists(select 1 from public.conversation_participants cp where cp.conversation_id=c.id and cp.user_id=v_freelancer) limit 1;
 if v_conversation is null then insert into public.conversations(job_id) values(p_job_id) returning id into v_conversation; end if;
 insert into public.conversation_participants(conversation_id,user_id)
 values(v_conversation,v_client),(v_conversation,v_freelancer) on conflict do nothing;
 return v_conversation;
end; $$;
revoke all on function public.worknova_start_conversation(uuid) from public, anon;
grant execute on function public.worknova_start_conversation(uuid) to authenticated;

-- Private bucket. Files are limited to 10 MB and common document/image formats.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('worknova-chat-files','worknova-chat-files',false,10485760,
 array['image/jpeg','image/png','image/webp','application/pdf','text/plain','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.ms-excel','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
on conflict(id) do update set public=false,file_size_limit=10485760,
 allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "Chat participants upload own files" on storage.objects;
create policy "Chat participants upload own files" on storage.objects for insert to authenticated
 with check (bucket_id='worknova-chat-files' and (storage.foldername(name))[2]=auth.uid()::text
 and public.worknova_is_conversation_participant((storage.foldername(name))[1]::uuid));
drop policy if exists "Chat participants read shared files" on storage.objects;
create policy "Chat participants read shared files" on storage.objects for select to authenticated
 using (bucket_id='worknova-chat-files' and public.worknova_is_conversation_participant((storage.foldername(name))[1]::uuid));
drop policy if exists "Users can delete own chat uploads" on storage.objects;
create policy "Users can delete own chat uploads" on storage.objects for delete to authenticated
 using (bucket_id='worknova-chat-files' and (storage.foldername(name))[2]=auth.uid()::text
 and public.worknova_is_conversation_participant((storage.foldername(name))[1]::uuid));
