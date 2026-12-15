-- Experience v2. Apply AFTER setup.sql in a dedicated project.
begin;
alter table public.experience_campaigns add column start_date date, add column selection_date date, add column visit_start date, add column visit_end date, add column publish_deadline date, add column mission text not null default '', add column detail_images text[] not null default '{}', add column category_label text not null default '', add column channel_requirement text not null default '전체';
alter table public.experience_campaigns add constraint experience_dates check ((start_date is null or start_date<=deadline) and (visit_start is null or visit_end is null or visit_start<=visit_end));
alter table public.experience_campaigns add constraint experience_detail_limit check(cardinality(detail_images)<=12);
alter table public.experience_campaigns drop constraint experience_campaigns_category_check;
alter table public.experience_campaigns add constraint experience_campaigns_category_check check(category in ('현장방문','배송후기','기자단'));
alter table public.experience_applications alter column user_id drop not null;
alter table public.experience_applications add column visit_at timestamptz, add column attendance text not null default '미확인' check(attendance in ('미확인','예약','체험완료','노쇼','취소')), add column proof_urls text[] not null default '{}', add column submitted_at timestamptz, add column reviewed_at timestamptz;
alter table public.experience_applications drop constraint experience_applications_status_check;
alter table public.experience_applications add constraint experience_applications_status_check check(status in ('접수','선정','미선정','예비선정','신청취소'));
create unique index experience_external_unique on public.experience_applications(campaign_id,phone,sns_url) where user_id is null;
create table public.experience_profiles(user_id uuid primary key references auth.users(id) on delete cascade, name text not null default '', phone text not null default '', region text not null default '', channel text not null default '네이버 블로그', sns_url text not null default '', interests text not null default '');
create table public.experience_favorites(user_id uuid references auth.users(id) on delete cascade,campaign_id uuid references public.experience_campaigns(id) on delete cascade,primary key(user_id,campaign_id));
create table public.experience_settings(id int primary key check(id=1), platform_name text not null default '체험단 모집 플랫폼', logo_url text not null default '', banner_url text not null default '', banner_title text not null default '', notice text not null default '', popup text not null default '');
insert into public.experience_settings(id) values(1);
create table public.experience_history(id uuid primary key default gen_random_uuid(),application_id uuid not null references public.experience_applications(id) on delete cascade, action text not null, status text not null, review_status text not null, note text not null default '', created_at timestamptz not null default now());
alter table public.experience_profiles enable row level security;
alter table public.experience_favorites enable row level security;
alter table public.experience_settings enable row level security;
alter table public.experience_history enable row level security;
revoke all on public.experience_profiles,public.experience_favorites,public.experience_settings,public.experience_history from public,anon,authenticated;
grant select,insert,update on public.experience_profiles to authenticated;
grant select,insert,delete on public.experience_favorites to authenticated;
grant select on public.experience_settings to anon,authenticated;
grant update on public.experience_settings to authenticated;
grant select on public.experience_history to authenticated;
create function public.experience_role() returns text language sql stable security invoker set search_path='' as $$ select case when auth.jwt()->'app_metadata'->>'experience_admin'='true' then 'admin' when auth.jwt()->'app_metadata'->>'experience_role' in ('admin','operator','reviewer') then auth.jwt()->'app_metadata'->>'experience_role' else 'member' end $$;
revoke all on function public.experience_role() from public;
grant execute on function public.experience_role() to anon,authenticated;
create policy exp_profile_self on public.experience_profiles for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy exp_profile_staff on public.experience_profiles for select to authenticated using(public.experience_role() in ('admin','operator'));
create policy exp_favorite_self on public.experience_favorites for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy exp_settings_read on public.experience_settings for select to anon,authenticated using(true);
create policy exp_settings_write on public.experience_settings for update to authenticated using(public.experience_role()='admin') with check(public.experience_role()='admin');
create policy exp_history_read on public.experience_history for select to authenticated using(exists(select 1 from public.experience_applications a where a.id=application_id and (a.user_id=(select auth.uid()) or public.experience_role() in ('admin','operator','reviewer'))));
drop policy experience_admin_campaigns on public.experience_campaigns;
create policy exp_staff_campaign_read on public.experience_campaigns for select to authenticated using(public.experience_role() in ('admin','operator','reviewer'));
create policy exp_staff_campaign_insert on public.experience_campaigns for insert to authenticated with check(public.experience_role() in ('admin','operator'));
create policy exp_staff_campaign_update on public.experience_campaigns for update to authenticated using(public.experience_role() in ('admin','operator')) with check(public.experience_role() in ('admin','operator'));
drop policy experience_own_app on public.experience_applications;
create policy exp_app_read on public.experience_applications for select to authenticated using(user_id=(select auth.uid()) or public.experience_role() in ('admin','operator','reviewer'));
drop policy experience_apply on public.experience_applications;
create policy exp_app_insert on public.experience_applications for insert to authenticated with check(status='접수' and review_status='미제출' and consented_at<=now() and ((user_id=(select auth.uid()) and exists(select 1 from public.experience_campaigns c where c.id=campaign_id and c.status='모집중' and (c.channel_requirement='전체' or c.channel_requirement=channel) and c.deadline >= (now() at time zone 'Asia/Seoul')::date and (c.start_date is null or c.start_date <= (now() at time zone 'Asia/Seoul')::date))) or (user_id is null and public.experience_role() in ('admin','operator'))));
drop policy experience_admin_review on public.experience_applications;
create policy exp_staff_update on public.experience_applications for update to authenticated using(public.experience_role() in ('admin','operator','reviewer')) with check(public.experience_role() in ('admin','operator','reviewer'));
grant update(visit_at,attendance) on public.experience_applications to authenticated;
-- Enforce separation of staff edit permissions on API updates, including bulk changes.
create function experience_private.guard_staff_update() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if current_user='authenticated' then
  if public.experience_role()='operator' and (new.review_status,new.review_note) is distinct from (old.review_status,old.review_note) then raise exception 'Review permission required'; end if;
  if public.experience_role()='reviewer' and (new.status,new.visit_at,new.attendance) is distinct from (old.status,old.visit_at,old.attendance) then raise exception 'Operation permission required'; end if;
 end if;
 if new.status='선정' and old.status<>'선정' then
  perform 1 from public.experience_campaigns where id=new.campaign_id for update;
  if (select count(*) from public.experience_applications where campaign_id=new.campaign_id and status='선정' and id<>new.id) >= (select quota from public.experience_campaigns where id=new.campaign_id) then raise exception 'Selection quota reached'; end if;
 end if;
 if new.review_status='적합' and coalesce(cardinality(new.proof_urls),0)=0 and new.proof_url is null then raise exception 'No submitted content'; end if;
 if new.review_status is distinct from old.review_status or new.review_note is distinct from old.review_note then new.reviewed_at=now(); end if;
 return new;
end $$;
create trigger exp_guard before update on public.experience_applications for each row execute function experience_private.guard_staff_update();
-- Capture actual changes only; no generated history or sample records.
create function experience_private.log_change() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_op='INSERT' then
  insert into public.experience_history(application_id,action,status,review_status) values(new.id,'신청 접수',new.status,new.review_status);
 elsif (old.status,old.review_status,old.review_note,old.visit_at,old.attendance,old.proof_urls,old.proof_paths) is distinct from (new.status,new.review_status,new.review_note,new.visit_at,new.attendance,new.proof_urls,new.proof_paths) then
  insert into public.experience_history(application_id,action,status,review_status,note) values(new.id,case when old.proof_urls is distinct from new.proof_urls or old.proof_paths is distinct from new.proof_paths then '콘텐츠 제출' when old.visit_at is distinct from new.visit_at then '방문 일정 변경' when old.attendance is distinct from new.attendance then '체험 상태 변경' else '상태 변경' end,new.status,new.review_status,new.review_note);
 end if;
 return new;
end $$;
revoke all on function experience_private.log_change() from public,anon,authenticated;
create trigger exp_log after insert or update on public.experience_applications for each row execute function experience_private.log_change();
drop policy experience_admin_poster_insert on storage.objects;
create policy exp_poster_write on storage.objects for insert to authenticated with check(bucket_id='experience-posters' and public.experience_role() in ('admin','operator') and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy experience_evidence_read on storage.objects;
create policy exp_evidence_read on storage.objects for select to authenticated using(bucket_id='experience-evidence' and ((storage.foldername(name))[1]=(select auth.uid())::text or public.experience_role() in ('admin','operator','reviewer')));
-- Member actions are narrowly scoped, checking ownership and allowed state.
create function experience_private.member_action(p_id uuid,p_action text,p_visit timestamptz default null) returns void language plpgsql security definer set search_path='' as $$
declare a public.experience_applications%rowtype; c public.experience_campaigns%rowtype;
begin
 select * into a from public.experience_applications where id=p_id and user_id=auth.uid() for update;
 if not found or auth.uid() is null then raise exception 'Not authorized'; end if;
 select * into c from public.experience_campaigns where id=a.campaign_id;
 if p_action='cancel' and a.status in ('접수','예비선정') then update public.experience_applications set status='신청취소' where id=p_id;
 elsif p_action='reserve' and a.status='선정' and a.attendance in ('미확인','예약') and c.category='현장방문' and p_visit>now() and (c.visit_start is null or (p_visit at time zone 'Asia/Seoul')::date>=c.visit_start) and (c.visit_end is null or (p_visit at time zone 'Asia/Seoul')::date<=c.visit_end) then update public.experience_applications set visit_at=p_visit,attendance='예약' where id=p_id;
 else raise exception 'Action not allowed'; end if;
end $$;
revoke all on function experience_private.member_action(uuid,text,timestamptz) from public,anon,authenticated;
grant execute on function experience_private.member_action(uuid,text,timestamptz) to authenticated;
create function public.experience_member_action(p_id uuid,p_action text,p_visit timestamptz default null) returns void language sql security invoker set search_path='' as $$ select experience_private.member_action(p_id,p_action,p_visit); $$;
revoke all on function public.experience_member_action(uuid,text,timestamptz) from public,anon,authenticated;
grant execute on function public.experience_member_action(uuid,text,timestamptz) to authenticated;
revoke execute on function public.experience_submit_proof(uuid,text,text[]) from authenticated;
revoke execute on function experience_private.submit_proof(uuid,text,text[]) from authenticated;
create function experience_private.submit_v2(p_id uuid,p_urls text[],p_paths text[]) returns void language plpgsql security definer set search_path='' as $$
declare a public.experience_applications%rowtype; v text; u uuid:=auth.uid();
begin
 if u is null or coalesce(cardinality(p_urls),0) not between 1 and 10 or coalesce(cardinality(p_paths),0) not between 1 and 5 then raise exception 'Invalid submission'; end if;
 select * into a from public.experience_applications where id=p_id and user_id=u and status='선정' and attendance='체험완료' and review_status in ('미제출','보완요청') for update;
 if not found then raise exception 'Not authorized or not ready'; end if;
 foreach v in array p_urls loop if v is null or v !~ '^https?://' or char_length(v)>2048 then raise exception 'Invalid URL'; end if; end loop;
 foreach v in array p_paths loop if v is null or split_part(v,'/',1)<>u::text or not exists(select 1 from storage.objects where bucket_id='experience-evidence' and name=v) then raise exception 'Invalid image'; end if; end loop;
 update public.experience_applications set proof_urls=p_urls,proof_url=p_urls[1],proof_paths=p_paths,review_status='검수대기',review_note='',submitted_at=now() where id=p_id;
end $$;
revoke all on function experience_private.submit_v2(uuid,text[],text[]) from public,anon,authenticated;
grant execute on function experience_private.submit_v2(uuid,text[],text[]) to authenticated;
create function public.experience_submit_v2(p_id uuid,p_urls text[],p_paths text[]) returns void language sql security invoker set search_path='' as $$ select experience_private.submit_v2(p_id,p_urls,p_paths); $$;
revoke all on function public.experience_submit_v2(uuid,text[],text[]) from public,anon,authenticated;
grant execute on function public.experience_submit_v2(uuid,text[],text[]) to authenticated;

-- Staff may submit documented evidence on behalf of externally recruited participants.
create policy exp_staff_evidence_insert on storage.objects for insert to authenticated with check(bucket_id='experience-evidence' and public.experience_role() in ('admin','reviewer') and (storage.foldername(name))[1]=(select auth.uid())::text);
create function experience_private.external_proof(p_id uuid,p_urls text[],p_paths text[]) returns void language plpgsql security definer set search_path='' as $$
declare a public.experience_applications%rowtype; v text; u uuid:=auth.uid();
begin
 if u is null or public.experience_role() not in ('admin','reviewer') or coalesce(cardinality(p_urls),0) not between 1 and 10 or coalesce(cardinality(p_paths),0) not between 1 and 5 then raise exception 'Not authorized or invalid submission'; end if;
 select * into a from public.experience_applications where id=p_id and user_id is null and status='선정' and attendance='체험완료' and review_status in ('미제출','보완요청') for update;
 if not found then raise exception 'External participant not ready'; end if;
 foreach v in array p_urls loop if v is null or v !~ '^https?://' or char_length(v)>2048 then raise exception 'Invalid URL'; end if; end loop;
 foreach v in array p_paths loop if v is null or split_part(v,'/',1)<>u::text or not exists(select 1 from storage.objects where bucket_id='experience-evidence' and name=v) then raise exception 'Invalid image'; end if; end loop;
 update public.experience_applications set proof_urls=p_urls,proof_url=p_urls[1],proof_paths=p_paths,review_status='검수대기',review_note='',submitted_at=now() where id=p_id;
end $$;
revoke all on function experience_private.external_proof(uuid,text[],text[]) from public,anon,authenticated;
grant execute on function experience_private.external_proof(uuid,text[],text[]) to authenticated;
create function public.experience_external_proof(p_id uuid,p_urls text[],p_paths text[]) returns void language sql security invoker set search_path='' as $$ select experience_private.external_proof(p_id,p_urls,p_paths); $$;
revoke all on function public.experience_external_proof(uuid,text[],text[]) from public,anon,authenticated;
grant execute on function public.experience_external_proof(uuid,text[],text[]) to authenticated;

commit;
-- Role assignment: use Authentication user UUID, from SQL Editor only.
-- update auth.users set raw_app_meta_data=coalesce(raw_app_meta_data,'{}'::jsonb)||'{"experience_role":"operator"}'::jsonb where id='USER_UUID';
-- Allowed roles: admin, operator, reviewer. Legacy experience_admin=true is full admin.
