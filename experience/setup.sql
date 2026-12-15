-- Run in a NEW, dedicated Supabase project. No sample participant data.
begin;
create table public.experience_campaigns (
 id uuid primary key default gen_random_uuid(), title text not null check(char_length(title) between 1 and 150),
 category text not null check(category in ('현장방문','배송후기')), quota int not null check(quota between 1 and 10000),
 location text not null default '', deadline date not null, reward text not null default '', description text not null check(char_length(description) between 1 and 10000),
 status text not null default '초안' check(status in ('초안','모집중','마감')), poster_url text not null default '',
 created_at timestamptz not null default now()
);
create table public.experience_applications (
 id uuid primary key default gen_random_uuid(), campaign_id uuid not null references public.experience_campaigns(id),
 user_id uuid not null references auth.users(id), name text not null check(char_length(name) between 1 and 80),
 phone text not null check(char_length(phone) between 1 and 30), channel text not null check(channel in ('네이버 블로그','인스타그램')),
 sns_url text not null check(sns_url ~ '^https?://'), note text not null default '' check(char_length(note)<=2000),
 consented_at timestamptz not null, status text not null default '접수' check(status in ('접수','선정','미선정')),
 proof_url text, proof_paths text[] not null default '{}', review_status text not null default '미제출' check(review_status in ('미제출','검수대기','보완요청','적합')),
 review_note text not null default '', created_at timestamptz not null default now(), unique(campaign_id,user_id)
);
alter table public.experience_campaigns enable row level security;
alter table public.experience_applications enable row level security;
revoke all on public.experience_campaigns, public.experience_applications from public,anon,authenticated;
grant select on public.experience_campaigns to anon,authenticated;
grant insert,update on public.experience_campaigns to authenticated;
grant select on public.experience_applications to authenticated;
grant insert(campaign_id,user_id,name,phone,channel,sns_url,note,consented_at), update(status,review_status,review_note) on public.experience_applications to authenticated;
create policy experience_public_campaigns on public.experience_campaigns for select to anon,authenticated using(status<>'초안');
create policy experience_admin_campaigns on public.experience_campaigns for all to authenticated using((auth.jwt()->'app_metadata'->>'experience_admin')='true') with check((auth.jwt()->'app_metadata'->>'experience_admin')='true');
create policy experience_own_app on public.experience_applications for select to authenticated using(user_id=(select auth.uid()) or (auth.jwt()->'app_metadata'->>'experience_admin')='true');
create policy experience_apply on public.experience_applications for insert to authenticated with check(user_id=(select auth.uid()) and status='접수' and review_status='미제출' and exists(select 1 from public.experience_campaigns c where c.id=campaign_id and c.status='모집중' and c.deadline >= (now() at time zone 'Asia/Seoul')::date));
create policy experience_admin_review on public.experience_applications for update to authenticated using((auth.jwt()->'app_metadata'->>'experience_admin')='true') with check((auth.jwt()->'app_metadata'->>'experience_admin')='true');
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('experience-posters','experience-posters',true,5242880,array['image/jpeg','image/png','image/webp']),
 ('experience-evidence','experience-evidence',false,5242880,array['image/jpeg','image/png','image/webp']);
create policy experience_admin_poster_insert on storage.objects for insert to authenticated with check(bucket_id='experience-posters' and (auth.jwt()->'app_metadata'->>'experience_admin')='true' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy experience_evidence_insert on storage.objects for insert to authenticated with check(bucket_id='experience-evidence' and (storage.foldername(name))[1]=(select auth.uid())::text and exists(select 1 from public.experience_applications a where a.user_id=(select auth.uid()) and a.status='선정'));
create policy experience_evidence_read on storage.objects for select to authenticated using(bucket_id='experience-evidence' and ((storage.foldername(name))[1]=(select auth.uid())::text or (auth.jwt()->'app_metadata'->>'experience_admin')='true'));
create schema if not exists experience_private;
revoke all on schema experience_private from public;
grant usage on schema experience_private to authenticated;
create function experience_private.submit_proof(p_id uuid,p_url text,p_paths text[]) returns void language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid(); v_path text;
begin
 if v_uid is null or p_url is null or p_url !~ '^https?://' or char_length(p_url)>2048 or coalesce(cardinality(p_paths),0) not between 1 and 5 then raise exception 'Invalid submission'; end if;
 if not exists(select 1 from public.experience_applications where id=p_id and user_id=v_uid and status='선정' and review_status<>'적합') then raise exception 'Not authorized or already approved'; end if;
 foreach v_path in array p_paths loop
   if v_path is null or split_part(v_path,'/',1)<>v_uid::text or not exists(select 1 from storage.objects where bucket_id='experience-evidence' and name=v_path) then raise exception 'Invalid image path'; end if;
 end loop;
 update public.experience_applications set proof_url=p_url,proof_paths=p_paths,review_status='검수대기',review_note='' where id=p_id and user_id=v_uid and status='선정' and review_status<>'적합';
 if not found then raise exception 'Not authorized'; end if;
end; $$;
revoke all on function experience_private.submit_proof(uuid,text,text[]) from public,anon,authenticated;
grant execute on function experience_private.submit_proof(uuid,text,text[]) to authenticated;
create function public.experience_submit_proof(p_id uuid,p_url text,p_paths text[]) returns void language sql security invoker set search_path='' as $$ select experience_private.submit_proof(p_id,p_url,p_paths); $$;
revoke all on function public.experience_submit_proof(uuid,text,text[]) from public,anon,authenticated;
grant execute on function public.experience_submit_proof(uuid,text,text[]) to authenticated;
commit;
-- After creating an admin in Authentication > Users, set app_metadata:
-- update auth.users set raw_app_meta_data=coalesce(raw_app_meta_data,'{}'::jsonb)||'{"experience_admin":true}'::jsonb where id='ADMIN_USER_UUID';
-- Sign out/in to refresh JWT. Never put admin credentials in config.js.
