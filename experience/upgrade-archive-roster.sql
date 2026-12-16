begin;
create table public.experience_archive_roster (
 campaign_id uuid not null references public.experience_campaigns(id) on delete cascade,
 slot_no integer not null check(slot_no>0),
 participant_name text check(participant_name is null or length(trim(participant_name)) between 1 and 80),
 evidence_ref text check(evidence_ref is null or length(trim(evidence_ref)) between 1 and 250),
 updated_at timestamptz not null default now(),
 primary key(campaign_id,slot_no),
 constraint roster_name_requires_source check(participant_name is null or evidence_ref is not null)
);
alter table public.experience_archive_roster enable row level security;
revoke all on public.experience_archive_roster from public,anon,authenticated;
grant select,update(participant_name,evidence_ref) on public.experience_archive_roster to authenticated;
create policy roster_staff_read on public.experience_archive_roster for select to authenticated using((select auth.uid()) is not null and (select public.experience_role()) in ('admin','operator'));
create policy roster_staff_update on public.experience_archive_roster for update to authenticated using((select auth.uid()) is not null and (select public.experience_role()) in ('admin','operator')) with check((select auth.uid()) is not null and (select public.experience_role()) in ('admin','operator'));
create function experience_private.archive_roster_stamp() returns trigger language plpgsql security invoker set search_path='' as $$begin new.updated_at=now();return new;end$$;
revoke all on function experience_private.archive_roster_stamp() from public,anon,authenticated;
create trigger archive_roster_stamp before update on public.experience_archive_roster for each row execute function experience_private.archive_roster_stamp();
insert into public.experience_archive_roster(campaign_id,slot_no) select c.id,s.n from public.experience_campaigns c cross join lateral generate_series(1,c.actual_participants) s(n) where c.archive_key ~ '^haenam-2026-(0[1-9]|1[0-4])$' and c.status='마감';
commit;