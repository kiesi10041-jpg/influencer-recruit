begin;
alter table public.experience_settings add column if not exists client_notice text not null default '';
update public.experience_settings set platform_name='로컬메이트',banner_title='',banner_subtitle='전남의 브랜드와 콘텐츠 파트너를 연결합니다' where id=1 and platform_name in ('KOC CREATOR','체험단 모집 플랫폼');
create table public.experience_client_requests(
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 company text not null check(char_length(company) between 1 and 120), contact text not null check(char_length(contact) between 1 and 80), phone text not null check(char_length(phone) between 1 and 30),
 region text not null check(region in ('목포','여수','순천','나주','광양','담양','곡성','구례','고흥','보성','화순','장흥','강진','해남','영암','무안','함평','영광','장성','완도','진도','신안','전남 전역')),
 service text not null check(service in ('체험단·리뷰','사진·영상·숏폼','SNS 홍보','기자단·행사','디자인·콘텐츠','기타')),
 description text not null check(char_length(description) between 1 and 3000), budget text not null default '' check(char_length(budget)<=120), schedule text not null default '' check(char_length(schedule)<=120),
 status text not null default '접수' check(status in ('접수','상담중','매칭 검토','진행중','완료','종료')),
 consent_notice text not null default '',consented_at timestamptz not null default now(),created_at timestamptz not null default now()
);
alter table public.experience_client_requests enable row level security;
revoke all on public.experience_client_requests from public,anon,authenticated;
grant select on public.experience_client_requests to authenticated;
grant insert(user_id,company,contact,phone,region,service,description,budget,schedule),update(status) on public.experience_client_requests to authenticated;
create policy client_request_read on public.experience_client_requests for select to authenticated using(user_id=(select auth.uid()) or public.experience_role() in ('admin','operator'));
create policy client_request_insert on public.experience_client_requests for insert to authenticated with check(user_id=(select auth.uid()) and status='접수' and exists(select 1 from public.experience_settings where id=1 and length(trim(client_notice))>0));
create policy client_request_update on public.experience_client_requests for update to authenticated using(public.experience_role() in ('admin','operator')) with check(public.experience_role() in ('admin','operator'));
create function experience_private.client_consent_stamp() returns trigger language plpgsql security invoker set search_path='' as $$
begin select client_notice into new.consent_notice from public.experience_settings where id=1;
 if length(trim(coalesce(new.consent_notice,'')))=0 then raise exception 'Consent notice not configured'; end if;
 new.consented_at=now();return new;
end $$;
revoke all on function experience_private.client_consent_stamp() from public,anon,authenticated;
create trigger client_consent_stamp before insert on public.experience_client_requests for each row execute function experience_private.client_consent_stamp();
-- Bank account information is not part of the creator directory. Admin access requires MFA and a logged, individual retrieval.
drop policy creator_account_read on public.experience_creator_accounts;
create policy creator_account_owner_read on public.experience_creator_accounts for select to authenticated using(user_id=(select auth.uid()));
create table experience_private.account_access_log(id bigint generated always as identity primary key, actor_id uuid not null,subject_id uuid not null,reason text not null,created_at timestamptz not null default now());
alter table experience_private.account_access_log enable row level security;
revoke all on experience_private.account_access_log from public,anon,authenticated;
create function experience_private.read_creator_account(p_user uuid,p_reason text) returns table(bank text,holder text,account_number text) language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or public.experience_role()<>'admin' or coalesce(auth.jwt()->>'aal','')<>'aal2' or length(trim(coalesce(p_reason,''))) not between 5 and 200 then raise exception 'Admin MFA and access reason required'; end if;
 insert into experience_private.account_access_log(actor_id,subject_id,reason) values(auth.uid(),p_user,p_reason);
 return query select a.bank,a.holder,a.account_number from public.experience_creator_accounts a where a.user_id=p_user;
end $$;
revoke all on function experience_private.read_creator_account(uuid,text) from public,anon,authenticated;
grant execute on function experience_private.read_creator_account(uuid,text) to authenticated;
create function public.experience_read_creator_account(p_user uuid,p_reason text) returns table(bank text,holder text,account_number text) language sql security invoker set search_path='' as $$ select * from experience_private.read_creator_account(p_user,p_reason); $$;
revoke all on function public.experience_read_creator_account(uuid,text) from public,anon,authenticated;
grant execute on function public.experience_read_creator_account(uuid,text) to authenticated;
commit;