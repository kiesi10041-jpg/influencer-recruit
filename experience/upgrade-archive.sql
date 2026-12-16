begin;
alter table public.experience_campaigns add column if not exists archive_key text unique, add column if not exists actual_participants integer check(actual_participants>=0), add column if not exists archive_group text not null default '';
alter table public.experience_campaigns alter column deadline drop not null, alter column quota drop not null;
alter table public.experience_campaigns add constraint exp_archive_or_recruitment_check check((archive_key is null and quota is not null and deadline is not null) or (archive_key is not null and status='마감' and actual_participants is not null and visit_start is not null));
commit;