begin;
create table public.experience_campaign_counts(campaign_id uuid primary key references public.experience_campaigns(id) on delete cascade, application_count bigint not null default 0 check(application_count>=0));
alter table public.experience_campaign_counts enable row level security;
revoke all on public.experience_campaign_counts from public,anon,authenticated;
grant select on public.experience_campaign_counts to anon,authenticated;
create policy public_campaign_counts_read on public.experience_campaign_counts for select to anon,authenticated using(exists(select 1 from public.experience_campaigns c where c.id=campaign_id and c.status<>'초안'));
lock table public.experience_applications in share row exclusive mode;
insert into public.experience_campaign_counts(campaign_id,application_count) select campaign_id,count(*) from public.experience_applications where status<>'신청취소' group by campaign_id;
create function experience_private.sync_campaign_count() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_op='UPDATE' and old.campaign_id=new.campaign_id and (old.status='신청취소')=(new.status='신청취소') then return new; end if;
 if tg_op in ('DELETE','UPDATE') then
  if old.status<>'신청취소' then update public.experience_campaign_counts set application_count=greatest(0,application_count-1) where campaign_id=old.campaign_id; end if;
 end if;
 if tg_op in ('INSERT','UPDATE') then
  if new.status<>'신청취소' then insert into public.experience_campaign_counts(campaign_id,application_count) values(new.campaign_id,1) on conflict(campaign_id) do update set application_count=experience_campaign_counts.application_count+1; end if;
 end if;
 if tg_op='DELETE' then return old; end if; return new;
end $$;
revoke all on function experience_private.sync_campaign_count() from public,anon,authenticated;
create trigger experience_campaign_count_sync after insert or update or delete on public.experience_applications for each row execute function experience_private.sync_campaign_count();
commit;