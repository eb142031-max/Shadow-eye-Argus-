-- ARGUS foundation schema
-- Security-first, invitation-only case workspace. No public data access.
create extension if not exists pgcrypto;

create table if not exists public.argus_organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null default 'ARGUS',
  slug text not null unique default 'argus',
  created_at timestamptz not null default now()
);

create table if not exists public.argus_memberships (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.argus_organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','admin','reviewer','agent')),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (organization_id, user_id)
);

create table if not exists public.argus_agent_identities (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.argus_organizations(id) on delete cascade,
  seat_number smallint not null check (seat_number between 1 and 9),
  tricell_code text not null check (tricell_code in ('TRICELL-001','TRICELL-002','RESERVE')),
  agent_code text not null,
  display_name text not null,
  role_name text not null,
  status text not null default 'inactive' check (status in ('active','inactive','suspended')),
  created_at timestamptz not null default now(),
  unique (organization_id, seat_number),
  unique (organization_id, agent_code)
);

create table if not exists public.argus_clients (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.argus_organizations(id) on delete cascade,
  client_ref text not null,
  display_name text,
  client_type text not null default 'individual' check (client_type in ('individual','organization','agency')),
  safe_contact_method text,
  contact_safety_notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique (organization_id, client_ref)
);

create table if not exists public.argus_cases (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.argus_organizations(id) on delete cascade,
  client_id uuid references public.argus_clients(id),
  case_ref text not null,
  case_type text not null check (case_type in ('general_intelligence','protective_intelligence')),
  title text not null,
  purpose text not null,
  authority_basis text not null,
  approved_scope text not null,
  exclusions text,
  status text not null default 'intake' check (status in ('intake','screening','approved','in_progress','review','delivered','closed','declined')),
  risk_level text not null default 'standard' check (risk_level in ('standard','elevated','high','urgent')),
  emergency_protocol_triggered boolean not null default false,
  created_by uuid references auth.users(id),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, case_ref)
);

create table if not exists public.argus_case_assignments (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.argus_cases(id) on delete cascade,
  member_user_id uuid references auth.users(id),
  agent_identity_id uuid references public.argus_agent_identities(id),
  assignment_role text not null,
  active boolean not null default true,
  assigned_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  check ((member_user_id is not null)::int + (agent_identity_id is not null)::int = 1)
);

create table if not exists public.argus_intake_requests (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.argus_organizations(id) on delete cascade,
  client_id uuid references public.argus_clients(id),
  requested_service text not null,
  stated_purpose text not null,
  authority_basis text not null,
  requested_scope text not null,
  risk_screen text not null default 'pending' check (risk_screen in ('pending','pass','restricted','decline','urgent_escalation')),
  decision text not null default 'pending' check (decision in ('pending','approved','declined','referred')),
  decision_reason text,
  submitted_by uuid references auth.users(id),
  reviewed_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.argus_agent_tasks (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.argus_cases(id) on delete cascade,
  agent_identity_id uuid not null references public.argus_agent_identities(id),
  task_type text not null,
  task_scope text not null,
  status text not null default 'queued' check (status in ('queued','active','blocked','submitted','reviewed','cancelled')),
  output_summary text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

create table if not exists public.argus_sources (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.argus_cases(id) on delete cascade,
  source_ref text not null,
  source_type text not null,
  source_title text,
  source_url text,
  publisher text,
  published_at timestamptz,
  accessed_at timestamptz not null default now(),
  provenance_notes text,
  reliability_assessment text,
  limitations text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique (case_id, source_ref)
);

create table if not exists public.argus_evidence_items (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.argus_cases(id) on delete cascade,
  evidence_ref text not null,
  file_name text,
  media_type text,
  storage_path text,
  sha256 text,
  received_at timestamptz not null default now(),
  source_description text,
  provenance text not null,
  handling_restrictions text,
  transformation_notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique (case_id, evidence_ref)
);

create table if not exists public.argus_findings (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.argus_cases(id) on delete cascade,
  finding_ref text not null,
  finding_type text not null check (finding_type in ('verified_fact','attributed_claim','analytic_judgment','hypothesis','unresolved')),
  statement text not null,
  confidence text not null default 'unassessed' check (confidence in ('unassessed','low','moderate','high')),
  supporting_source_ids uuid[] not null default '{}',
  supporting_evidence_ids uuid[] not null default '{}',
  alternative_explanations text,
  limitations text,
  reviewed boolean not null default false,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique (case_id, finding_ref)
);

create table if not exists public.argus_quality_reviews (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.argus_cases(id) on delete cascade,
  reviewer_user_id uuid references auth.users(id),
  review_type text not null check (review_type in ('technical','ethics_compliance','instructional','independent_referee','protective_safety')),
  status text not null check (status in ('pending','pass','revise','fail')),
  findings text,
  completed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.argus_deliverables (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.argus_cases(id) on delete cascade,
  version integer not null default 1,
  title text not null,
  deliverable_type text not null,
  storage_path text,
  sha256 text,
  status text not null default 'draft' check (status in ('draft','review','approved','delivered','superseded')),
  approved_by uuid references auth.users(id),
  delivered_at timestamptz,
  created_at timestamptz not null default now(),
  unique (case_id, version)
);

create table if not exists public.argus_referrals (
  id uuid primary key default gen_random_uuid(),
  case_id uuid not null references public.argus_cases(id) on delete cascade,
  referral_type text not null check (referral_type in ('emergency_services','victim_advocate','licensed_investigator','licensed_protective_services','official_authority','other')),
  recipient_organization text,
  client_authorized boolean not null default false,
  minimum_necessary_disclosure text,
  handoff_status text not null default 'proposed' check (handoff_status in ('proposed','authorized','sent','accepted','declined','closed')),
  notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.argus_vault_items (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.argus_organizations(id) on delete cascade,
  case_id uuid references public.argus_cases(id) on delete restrict,
  item_type text not null,
  title text not null,
  storage_path text,
  sha256 text,
  source_ref text,
  retention_until timestamptz,
  legal_hold boolean not null default false,
  access_class text not null default 'restricted' check (access_class in ('restricted','owner_only')),
  created_at timestamptz not null default now()
);

create table if not exists public.argus_feature_controls (
  organization_id uuid primary key references public.argus_organizations(id) on delete cascade,
  total_shadow_enabled boolean not null default true,
  ouroboros_hope_enabled boolean not null default false,
  field_operations_enabled boolean not null default false,
  updated_by uuid references auth.users(id),
  updated_at timestamptz not null default now()
);

create table if not exists public.argus_audit_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.argus_organizations(id) on delete cascade,
  case_id uuid references public.argus_cases(id) on delete restrict,
  actor_user_id uuid references auth.users(id),
  actor_agent_id uuid references public.argus_agent_identities(id),
  event_type text not null,
  object_type text not null,
  object_id uuid,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  check ((actor_user_id is not null)::int + (actor_agent_id is not null)::int <= 1)
);

create index if not exists argus_cases_org_status_idx on public.argus_cases(organization_id,status);
create index if not exists argus_sources_case_idx on public.argus_sources(case_id);
create index if not exists argus_evidence_case_idx on public.argus_evidence_items(case_id);
create index if not exists argus_findings_case_idx on public.argus_findings(case_id);
create index if not exists argus_audit_org_created_idx on public.argus_audit_events(organization_id,created_at desc);

create or replace function public.argus_is_member(org_id uuid)
returns boolean language sql stable security definer set search_path = public, auth
as $$
  select exists (
    select 1 from public.argus_memberships m
    where m.organization_id = org_id and m.user_id = auth.uid() and m.active
  );
$$;

create or replace function public.argus_has_role(org_id uuid, allowed_roles text[])
returns boolean language sql stable security definer set search_path = public, auth
as $$
  select exists (
    select 1 from public.argus_memberships m
    where m.organization_id = org_id and m.user_id = auth.uid()
      and m.active and m.role = any(allowed_roles)
  );
$$;

create or replace function public.argus_can_access_case(target_case_id uuid)
returns boolean language sql stable security definer set search_path = public, auth
as $$
  select exists (
    select 1
    from public.argus_cases c
    join public.argus_memberships m on m.organization_id = c.organization_id
    where c.id = target_case_id and m.user_id = auth.uid() and m.active
      and (
        m.role in ('owner','admin')
        or exists (
          select 1 from public.argus_case_assignments a
          where a.case_id = c.id and a.member_user_id = auth.uid() and a.active
        )
      )
  );
$$;

create or replace function public.argus_enforce_agent_seat_limit()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  perform 1 from public.argus_organizations where id = new.organization_id for update;
  if not exists (
    select 1 from public.argus_agent_identities
    where id = new.id and organization_id = new.organization_id
  ) and (select count(*) from public.argus_agent_identities where organization_id = new.organization_id) >= 9 then
    raise exception 'ARGUS agent identity ceiling reached: maximum nine identities across the organization';
  end if;
  return new;
end;
$$;

drop trigger if exists argus_agent_seat_limit on public.argus_agent_identities;
create trigger argus_agent_seat_limit before insert on public.argus_agent_identities
for each row execute function public.argus_enforce_agent_seat_limit();

alter table public.argus_organizations enable row level security;
alter table public.argus_memberships enable row level security;
alter table public.argus_agent_identities enable row level security;
alter table public.argus_clients enable row level security;
alter table public.argus_cases enable row level security;
alter table public.argus_case_assignments enable row level security;
alter table public.argus_intake_requests enable row level security;
alter table public.argus_agent_tasks enable row level security;
alter table public.argus_sources enable row level security;
alter table public.argus_evidence_items enable row level security;
alter table public.argus_findings enable row level security;
alter table public.argus_quality_reviews enable row level security;
alter table public.argus_deliverables enable row level security;
alter table public.argus_referrals enable row level security;
alter table public.argus_vault_items enable row level security;
alter table public.argus_feature_controls enable row level security;
alter table public.argus_audit_events enable row level security;

create policy "org members read organization" on public.argus_organizations for select to authenticated using (public.argus_is_member(id));
create policy "owners manage organization" on public.argus_organizations for update to authenticated using (public.argus_has_role(id,array['owner'])) with check (public.argus_has_role(id,array['owner']));

create policy "members read own membership" on public.argus_memberships for select to authenticated using (user_id = auth.uid() or public.argus_has_role(organization_id,array['owner','admin']));
create policy "owners manage memberships" on public.argus_memberships for all to authenticated using (public.argus_has_role(organization_id,array['owner'])) with check (public.argus_has_role(organization_id,array['owner']));

create policy "members read agent roster" on public.argus_agent_identities for select to authenticated using (public.argus_is_member(organization_id));
create policy "owners manage agent roster" on public.argus_agent_identities for all to authenticated using (public.argus_has_role(organization_id,array['owner','admin'])) with check (public.argus_has_role(organization_id,array['owner','admin']));

create policy "case teams read clients" on public.argus_clients for select to authenticated using (
  public.argus_has_role(organization_id,array['owner','admin'])
  or exists (select 1 from public.argus_cases c where c.client_id = id and public.argus_can_access_case(c.id))
);
create policy "owners create clients" on public.argus_clients for insert to authenticated with check (public.argus_has_role(organization_id,array['owner','admin']));
create policy "owners update clients" on public.argus_clients for update to authenticated using (public.argus_has_role(organization_id,array['owner','admin'])) with check (public.argus_has_role(organization_id,array['owner','admin']));

create policy "assigned teams read cases" on public.argus_cases for select to authenticated using (public.argus_can_access_case(id));
create policy "owners create cases" on public.argus_cases for insert to authenticated with check (public.argus_has_role(organization_id,array['owner','admin']));
create policy "owners update cases" on public.argus_cases for update to authenticated using (public.argus_has_role(organization_id,array['owner','admin'])) with check (public.argus_has_role(organization_id,array['owner','admin']));

create policy "case teams read assignments" on public.argus_case_assignments for select to authenticated using (public.argus_can_access_case(case_id));
create policy "owners manage assignments" on public.argus_case_assignments for all to authenticated using (
  exists (select 1 from public.argus_cases c where c.id=case_id and public.argus_has_role(c.organization_id,array['owner','admin']))
) with check (
  exists (select 1 from public.argus_cases c where c.id=case_id and public.argus_has_role(c.organization_id,array['owner','admin']))
);

create policy "members read intake" on public.argus_intake_requests for select to authenticated using (public.argus_is_member(organization_id));
create policy "members submit intake" on public.argus_intake_requests for insert to authenticated with check (public.argus_is_member(organization_id));
create policy "owners review intake" on public.argus_intake_requests for update to authenticated using (public.argus_has_role(organization_id,array['owner','admin'])) with check (public.argus_has_role(organization_id,array['owner','admin']));

create policy "case teams read agent tasks" on public.argus_agent_tasks for select to authenticated using (public.argus_can_access_case(case_id));
create policy "owners manage agent tasks" on public.argus_agent_tasks for all to authenticated using (
  exists (select 1 from public.argus_cases c where c.id=case_id and public.argus_has_role(c.organization_id,array['owner','admin']))
) with check (
  exists (select 1 from public.argus_cases c where c.id=case_id and public.argus_has_role(c.organization_id,array['owner','admin']))
);

create policy "case teams read sources" on public.argus_sources for select to authenticated using (public.argus_can_access_case(case_id));
create policy "case teams add sources" on public.argus_sources for insert to authenticated with check (public.argus_can_access_case(case_id));
create policy "case teams update sources" on public.argus_sources for update to authenticated using (public.argus_can_access_case(case_id)) with check (public.argus_can_access_case(case_id));

create policy "case teams read evidence" on public.argus_evidence_items for select to authenticated using (public.argus_can_access_case(case_id));
create policy "case teams add evidence" on public.argus_evidence_items for insert to authenticated with check (public.argus_can_access_case(case_id));
create policy "case teams update evidence" on public.argus_evidence_items for update to authenticated using (public.argus_can_access_case(case_id)) with check (public.argus_can_access_case(case_id));

create policy "case teams read findings" on public.argus_findings for select to authenticated using (public.argus_can_access_case(case_id));
create policy "case teams add findings" on public.argus_findings for insert to authenticated with check (public.argus_can_access_case(case_id));
create policy "case teams update findings" on public.argus_findings for update to authenticated using (public.argus_can_access_case(case_id)) with check (public.argus_can_access_case(case_id));

create policy "case teams read reviews" on public.argus_quality_reviews for select to authenticated using (public.argus_can_access_case(case_id));
create policy "reviewers add reviews" on public.argus_quality_reviews for insert to authenticated with check (public.argus_can_access_case(case_id));
create policy "reviewers update reviews" on public.argus_quality_reviews for update to authenticated using (public.argus_can_access_case(case_id)) with check (public.argus_can_access_case(case_id));

create policy "case teams read deliverables" on public.argus_deliverables for select to authenticated using (public.argus_can_access_case(case_id));
create policy "case teams manage deliverables" on public.argus_deliverables for all to authenticated using (public.argus_can_access_case(case_id)) with check (public.argus_can_access_case(case_id));

create policy "case teams read referrals" on public.argus_referrals for select to authenticated using (public.argus_can_access_case(case_id));
create policy "owners manage referrals" on public.argus_referrals for all to authenticated using (
  exists (select 1 from public.argus_cases c where c.id=case_id and public.argus_has_role(c.organization_id,array['owner','admin']))
) with check (
  exists (select 1 from public.argus_cases c where c.id=case_id and public.argus_has_role(c.organization_id,array['owner','admin']))
);

create policy "owners read vault" on public.argus_vault_items for select to authenticated using (public.argus_has_role(organization_id,array['owner']));
create policy "owners manage vault" on public.argus_vault_items for all to authenticated using (public.argus_has_role(organization_id,array['owner'])) with check (public.argus_has_role(organization_id,array['owner']));

create policy "members read feature controls" on public.argus_feature_controls for select to authenticated using (public.argus_is_member(organization_id));
create policy "owners manage feature controls" on public.argus_feature_controls for all to authenticated using (public.argus_has_role(organization_id,array['owner'])) with check (public.argus_has_role(organization_id,array['owner']));

create policy "owners read audit log" on public.argus_audit_events for select to authenticated using (public.argus_has_role(organization_id,array['owner']));
create policy "members append audit log" on public.argus_audit_events for insert to authenticated with check (public.argus_is_member(organization_id));
-- No update/delete policy on audit events: append-only from the application role.

insert into public.argus_organizations (name,slug)
values ('ARGUS Intelligence Services','argus')
on conflict (slug) do nothing;

insert into public.argus_feature_controls (organization_id)
select id from public.argus_organizations where slug='argus'
on conflict (organization_id) do nothing;

insert into public.argus_agent_identities (organization_id,seat_number,tricell_code,agent_code,display_name,role_name,status)
select o.id, v.seat_number, v.tricell_code, v.agent_code, v.display_name, v.role_name, 'inactive'
from public.argus_organizations o
cross join (values
  (1,'TRICELL-001','GEN-ANALYST','General Intelligence Analyst','Intelligence Analyst'),
  (2,'TRICELL-001','GEN-INVESTIGATOR','General Intelligence Investigator','Intelligence Investigator'),
  (3,'TRICELL-001','GEN-OPERATOR','General Intelligence Operator','Intelligence Operator'),
  (4,'TRICELL-002','PROT-ANALYST','Protective Intelligence Analyst','Threat Intelligence Analyst'),
  (5,'TRICELL-002','PROT-INVESTIGATOR','Protective Intelligence Investigator','Protective Intelligence Investigator'),
  (6,'TRICELL-002','PROT-OPERATOR','Protective Intelligence Operator','Protective Support Operator')
) as v(seat_number,tricell_code,agent_code,display_name,role_name)
where o.slug='argus'
on conflict (organization_id,agent_code) do nothing;

grant usage on schema public to authenticated;
grant select, insert, update on public.argus_organizations to authenticated;
grant select, insert, update on public.argus_memberships to authenticated;
grant select, insert, update on public.argus_agent_identities to authenticated;
grant select, insert, update on public.argus_clients to authenticated;
grant select, insert, update on public.argus_cases to authenticated;
grant select, insert, update on public.argus_case_assignments to authenticated;
grant select, insert, update on public.argus_intake_requests to authenticated;
grant select, insert, update on public.argus_agent_tasks to authenticated;
grant select, insert, update on public.argus_sources to authenticated;
grant select, insert, update on public.argus_evidence_items to authenticated;
grant select, insert, update on public.argus_findings to authenticated;
grant select, insert, update on public.argus_quality_reviews to authenticated;
grant select, insert, update on public.argus_deliverables to authenticated;
grant select, insert, update on public.argus_referrals to authenticated;
grant select, insert, update on public.argus_vault_items to authenticated;
grant select, insert, update on public.argus_feature_controls to authenticated;
grant select, insert on public.argus_audit_events to authenticated;
grant execute on function public.argus_is_member(uuid) to authenticated;
grant execute on function public.argus_has_role(uuid,text[]) to authenticated;
grant execute on function public.argus_can_access_case(uuid) to authenticated;
