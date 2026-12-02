-- WorkNova Contract + Project Management
-- Run AFTER schema.sql, admin, payment, freelancer-profile and messaging migrations.

create table if not exists public.contract_milestones (
 id uuid primary key default gen_random_uuid(),
 contract_id uuid not null references public.contracts(id) on delete cascade,
 title text not null check (char_length(title) between 1 and 140),
 description text not null default '' check (char_length(description) <= 2000),
 amount numeric(12,2) not null default 0 check (amount >= 0),
 due_date date,
 status text not null default 'pending' check (status in ('pending','in_progress','submitted','approved')),
 sort_order integer not null default 0,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists contract_milestones_contract_order on public.contract_milestones(contract_id,sort_order,created_at);

create table if not exists public.contract_submissions (
 id uuid primary key default gen_random_uuid(),
 contract_id uuid not null references public.contracts(id) on delete cascade,
 freelancer_id uuid not null references public.profiles(id) on delete cascade,
 message text not null check (char_length(message) between 1 and 5000),
 delivery_url text,
 status text not null default 'pending_review' check (status in ('pending_review','approved','revision_requested')),
 client_feedback text,
 created_at timestamptz not null default now(),
 reviewed_at timestamptz
);
create index if not exists contract_submissions_contract_created on public.contract_submissions(contract_id,created_at desc);

alter table public.contracts add column if not exists contract_title text;
alter table public.contracts add column if not exists scope_of_work text not null default '';
alter table public.contracts add column if not exists delivery_days integer;
alter table public.contracts add column if not exists start_date date not null default current_date;
alter table public.contracts add column if not exists due_date date;
alter table public.contracts add column if not exists updated_at timestamptz not null default now();
alter table public.contracts drop constraint if exists contracts_status_check;
alter table public.contracts add constraint contracts_status_check check (status in ('active','submitted','completed','cancelled','disputed'));

alter table public.contract_milestones enable row level security;
alter table public.contract_submissions enable row level security;
grant select on public.contract_milestones, public.contract_submissions to authenticated;
-- Writes happen only through the security-definer RPCs below.
revoke insert, update, delete on public.contract_milestones, public.contract_submissions from anon, authenticated;

drop policy if exists "Contract parties read milestones" on public.contract_milestones;
create policy "Contract parties read milestones" on public.contract_milestones for select to authenticated using (
 exists(select 1 from public.contracts c where c.id=contract_id and auth.uid() in (c.client_id,c.freelancer_id))
);
drop policy if exists "Contract parties read submissions" on public.contract_submissions;
create policy "Contract parties read submissions" on public.contract_submissions for select to authenticated using (
 exists(select 1 from public.contracts c where c.id=contract_id and auth.uid() in (c.client_id,c.freelancer_id))
);

create or replace function public.worknova_accept_proposal(p_proposal_id uuid, p_scope text default '')
returns uuid language plpgsql security definer set search_path=public as $$
declare v_proposal public.proposals%rowtype; v_job public.jobs%rowtype; v_contract uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select * into v_proposal from public.proposals where id=p_proposal_id for update;
 if not found then raise exception 'Proposal not found'; end if;
 select * into v_job from public.jobs where id=v_proposal.job_id for update;
 if v_job.client_id <> auth.uid() then raise exception 'Only the job owner can accept a proposal'; end if;
 if v_job.status <> 'open' then raise exception 'This job is no longer open'; end if;
 if v_proposal.status <> 'pending' then raise exception 'This proposal is not pending'; end if;
 if exists(select 1 from public.contracts where job_id=v_job.id and status not in ('cancelled')) then raise exception 'A contract already exists for this job'; end if;
 insert into public.contracts(job_id,client_id,freelancer_id,agreed_amount,platform_fee_percent,status,contract_title,scope_of_work,delivery_days,due_date)
 values(v_job.id,v_job.client_id,v_proposal.freelancer_id,v_proposal.bid_amount,10,'active',v_job.title,coalesce(nullif(trim(p_scope),''),v_job.description),v_proposal.delivery_days,current_date+v_proposal.delivery_days)
 returning id into v_contract;
 update public.proposals set status='accepted' where id=v_proposal.id;
 update public.proposals set status='rejected' where job_id=v_job.id and id<>v_proposal.id and status='pending';
 update public.jobs set status='in_progress' where id=v_job.id;
 return v_contract;
end; $$;
revoke all on function public.worknova_accept_proposal(uuid,text) from public, anon;
grant execute on function public.worknova_accept_proposal(uuid,text) to authenticated;

create or replace function public.worknova_add_contract_milestone(p_contract_id uuid,p_title text,p_description text default '',p_amount numeric default 0,p_due_date date default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
 if not exists(select 1 from public.contracts where id=p_contract_id and client_id=auth.uid() and status='active') then raise exception 'Only the client can add milestones to an active contract'; end if;
 if char_length(trim(p_title)) not between 1 and 140 or p_amount < 0 then raise exception 'Invalid milestone details'; end if;
 insert into public.contract_milestones(contract_id,title,description,amount,due_date,sort_order)
 values(p_contract_id,trim(p_title),coalesce(p_description,''),coalesce(p_amount,0),p_due_date,(select coalesce(max(sort_order),0)+1 from public.contract_milestones where contract_id=p_contract_id)) returning id into v_id;
 return v_id;
end; $$;
revoke all on function public.worknova_add_contract_milestone(uuid,text,text,numeric,date) from public,anon;
grant execute on function public.worknova_add_contract_milestone(uuid,text,text,numeric,date) to authenticated;

create or replace function public.worknova_update_milestone_status(p_milestone_id uuid,p_status text)
returns void language plpgsql security definer set search_path=public as $$
declare v_m public.contract_milestones%rowtype; v_c public.contracts%rowtype;
begin
 select * into v_m from public.contract_milestones where id=p_milestone_id for update;
 if not found then raise exception 'Milestone not found'; end if;
 select * into v_c from public.contracts where id=v_m.contract_id;
 if p_status not in ('pending','in_progress','submitted','approved') then raise exception 'Invalid milestone status'; end if;
 if auth.uid()=v_c.freelancer_id and p_status in ('in_progress','submitted') and v_c.status='active' then null;
 elsif auth.uid()=v_c.client_id and p_status in ('pending','approved') and v_c.status in ('active','submitted') then null;
 else raise exception 'You cannot make this milestone update'; end if;
 update public.contract_milestones set status=p_status,updated_at=now() where id=p_milestone_id;
end; $$;
revoke all on function public.worknova_update_milestone_status(uuid,text) from public,anon;
grant execute on function public.worknova_update_milestone_status(uuid,text) to authenticated;

create or replace function public.worknova_submit_contract_work(p_contract_id uuid,p_message text,p_delivery_url text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;
begin
 if not exists(select 1 from public.contracts where id=p_contract_id and freelancer_id=auth.uid() and status='active') then raise exception 'Only the assigned freelancer can submit work for an active contract'; end if;
 if char_length(trim(p_message)) not between 1 and 5000 then raise exception 'Submission message is required'; end if;
 insert into public.contract_submissions(contract_id,freelancer_id,message,delivery_url)
 values(p_contract_id,auth.uid(),trim(p_message),nullif(trim(p_delivery_url),'')) returning id into v_id;
 update public.contracts set status='submitted',updated_at=now() where id=p_contract_id;
 update public.contract_milestones set status='submitted',updated_at=now() where contract_id=p_contract_id and status in ('pending','in_progress');
 return v_id;
end; $$;
revoke all on function public.worknova_submit_contract_work(uuid,text,text) from public,anon;
grant execute on function public.worknova_submit_contract_work(uuid,text,text) to authenticated;

create or replace function public.worknova_review_submission(p_submission_id uuid,p_decision text,p_feedback text default '')
returns void language plpgsql security definer set search_path=public as $$
declare v_s public.contract_submissions%rowtype; v_c public.contracts%rowtype;
begin
 select * into v_s from public.contract_submissions where id=p_submission_id for update;
 if not found then raise exception 'Submission not found'; end if;
 select * into v_c from public.contracts where id=v_s.contract_id for update;
 if v_c.client_id<>auth.uid() then raise exception 'Only the client can review submitted work'; end if;
 if v_s.status<>'pending_review' or v_c.status<>'submitted' then raise exception 'This submission is not awaiting review'; end if;
 if p_decision not in ('approved','revision_requested') then raise exception 'Invalid review decision'; end if;
 update public.contract_submissions set status=p_decision,client_feedback=left(coalesce(p_feedback,''),3000),reviewed_at=now() where id=p_submission_id;
 if p_decision='approved' then
   update public.contracts set status='completed',updated_at=now() where id=v_c.id;
   update public.contract_milestones set status='approved',updated_at=now() where contract_id=v_c.id;
   update public.jobs set status='completed' where id=v_c.job_id;
 else
   update public.contracts set status='active',updated_at=now() where id=v_c.id;
 end if;
end; $$;
revoke all on function public.worknova_review_submission(uuid,text,text) from public,anon;
grant execute on function public.worknova_review_submission(uuid,text,text) to authenticated;
