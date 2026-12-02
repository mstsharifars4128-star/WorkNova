-- WorkNova Messaging + File Sharing migration
-- Run after schema.sql and the existing admin/payment/profile migrations.
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs(id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  freelancer_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  last_message_at timestamptz not null default now(),
  constraint conversations_distinct_participants check (client_id <> freelancer_id),
  constraint conversations_job_participants_unique unique (job_id, client_id, freelancer_id)
);
create index if not exists conversations_client_recent on public.conversations(client_id,last_message_at desc);
create index if not exists conversations_freelancer_recent on public.conversations(freelancer_id,last_message_at desc);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null default '' check (char_length(body) <= 5000),
  attachment_path text,
  attachment_name text,
  attachment_mime text,
  attachment_size bigint check (attachment_size is null or attachment_size <= 15728640),
  created_at timestamptz not null default now(),
  constraint message_has_content check (char_length(trim(body)) > 0 or attachment_path is not null),
  constraint message_attachment_metadata check (
    (attachment_path is null and attachment_name is null and attachment_mime is null and attachment_size is null)
    or (attachment_path is not null and attachment_name is not null and attachment_mime is not null and attachment_size is not null)
  )
);
create index if not exists messages_conversation_created on public.messages(conversation_id,created_at asc);

alter table public.conversations enable row level security;
alter table public.messages enable row level security;

grant select on public.conversations to authenticated;
grant select, insert on public.messages to authenticated;

grant select on public.conversations to authenticated;
grant select, insert on public.messages to authenticated;

drop policy if exists "Conversation participants can read" on public.conversations;
create policy "Conversation participants can read" on public.conversations
 for select to authenticated using (auth.uid()=client_id or auth.uid()=freelancer_id);
drop policy if exists "Conversation participants can read messages" on public.messages;
create policy "Conversation participants can read messages" on public.messages
 for select to authenticated using (exists (
   select 1 from public.conversations c where c.id=conversation_id
   and auth.uid() in (c.client_id,c.freelancer_id)
 ));
drop policy if exists "Participants can send messages" on public.messages;
create policy "Participants can send messages" on public.messages
 for insert to authenticated with check (
   auth.uid()=sender_id and exists (
     select 1 from public.conversations c where c.id=conversation_id
     and auth.uid() in (c.client_id,c.freelancer_id)
   )
 );

-- A conversation can only be opened between a job owner and a freelancer
-- who has submitted a proposal for that job, or who is on its contract.
create or replace function public.worknova_get_or_create_conversation(p_job_id uuid, p_other_user_id uuid)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_client uuid; v_freelancer uuid; v_conversation uuid; v_role text;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select client_id into v_client from public.jobs where id=p_job_id;
 if v_client is null then raise exception 'Job not found'; end if;
 if auth.uid()=v_client then
   v_client:=auth.uid(); v_freelancer:=p_other_user_id;
 else
   v_client:=v_client; v_freelancer:=auth.uid();
   if p_other_user_id <> v_client then raise exception 'Invalid conversation participant'; end if;
 end if;
 if v_client=v_freelancer then raise exception 'Cannot message yourself'; end if;
 select role into v_role from public.profiles where id=v_freelancer;
 if v_role <> 'freelancer' then raise exception 'The other participant must be a freelancer'; end if;
 if not exists(select 1 from public.proposals p where p.job_id=p_job_id and p.freelancer_id=v_freelancer)
   and not exists(select 1 from public.contracts c where c.job_id=p_job_id and c.client_id=v_client and c.freelancer_id=v_freelancer)
 then raise exception 'A proposal or contract is required before messaging'; end if;
 insert into public.conversations(job_id,client_id,freelancer_id)
 values(p_job_id,v_client,v_freelancer)
 on conflict(job_id,client_id,freelancer_id) do update set job_id=excluded.job_id
 returning id into v_conversation;
 return v_conversation;
end; $$;
revoke all on function public.worknova_get_or_create_conversation(uuid,uuid) from public, anon;
grant execute on function public.worknova_get_or_create_conversation(uuid,uuid) to authenticated;

-- Keep conversation ordering current when a message is sent.
create or replace function public.worknova_touch_conversation() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 update public.conversations set last_message_at=new.created_at where id=new.conversation_id;
 return new;
end; $$;
drop trigger if exists worknova_message_touch_conversation on public.messages;
create trigger worknova_message_touch_conversation after insert on public.messages
 for each row execute procedure public.worknova_touch_conversation();

-- Enable realtime for new messages where the standard Supabase publication exists.
do $$ begin
  if exists (select 1 from pg_publication where pubname='supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
end $$;

-- Enable realtime for new messages where the standard Supabase publication exists.
do $$ begin
  if exists (select 1 from pg_publication where pubname='supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
end $$;

-- Private bucket. Upload path must begin with the conversation UUID.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('message-attachments','message-attachments',false,15728640,
 array['image/jpeg','image/png','image/webp','application/pdf','text/plain','application/zip','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
on conflict(id) do update set public=false,file_size_limit=15728640,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists "Conversation participants upload attachments" on storage.objects;
create policy "Conversation participants upload attachments" on storage.objects
 for insert to authenticated with check (
   bucket_id='message-attachments' and exists (
     select 1 from public.conversations c
     where c.id::text=(storage.foldername(name))[1]
     and auth.uid() in (c.client_id,c.freelancer_id)
   )
 );
drop policy if exists "Conversation participants read attachments" on storage.objects;
create policy "Conversation participants read attachments" on storage.objects
 for select to authenticated using (
   bucket_id='message-attachments' and exists (
     select 1 from public.conversations c
     where c.id::text=(storage.foldername(name))[1]
     and auth.uid() in (c.client_id,c.freelancer_id)
   )
 );
