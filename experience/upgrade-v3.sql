begin;
alter table public.experience_settings add column if not exists creator_notice text not null default '', add column if not exists account_notice text not null default '', add column if not exists application_notice text not null default '', add column if not exists banner_subtitle text not null default '';
update public.experience_settings set platform_name='KOC CREATOR',banner_title='',banner_subtitle='인플루언서 · 체험단 · 브랜드 캠페인' where id=1 and platform_name='체험단 모집 플랫폼';
create table public.experience_creators(
 user_id uuid primary key references auth.users(id) on delete cascade,
 name text not null check(char_length(name) between 1 and 80),
 phone text not null check(char_length(phone) between 1 and 30),
 region text not null default '' check(char_length(region)<=100),
 shoot_regions text not null default '' check(char_length(shoot_regions)<=500),
 channels jsonb not null default '[]'::jsonb check(jsonb_typeof(channels)='array' and jsonb_array_length(channels)<=10 and octet_length(channels::text)<=25000),
 interests text not null default '' check(char_length(interests)<=500),
 formats text not null default '' check(char_length(formats)<=500),
 portfolio_url text not null default '' check(portfolio_url='' or (portfolio_url ~ '^https?://' and char_length(portfolio_url)<=2048)),
 available text not null default '' check(char_length(available)<=300),
 consented_at timestamptz not null default now(), consent_notice text not null default '',
 updated_at timestamptz not null default now()
);
create table public.experience_creator_accounts(
 user_id uuid primary key references auth.users(id) on delete cascade,
 bank text not null check(char_length(bank) between 1 and 80),
 holder text not null check(char_length(holder) between 1 and 80),
 account_number text not null check(account_number ~ '^[0-9 -]{5,40}$'),
 consented_at timestamptz not null default now(), consent_notice text not null default '',updated_at timestamptz not null default now()
);
alter table public.experience_creators enable row level security;
alter table public.experience_creator_accounts enable row level security;
revoke all on public.experience_creators,public.experience_creator_accounts from public,anon,authenticated;
grant select,delete on public.experience_creators,public.experience_creator_accounts to authenticated;
grant insert(user_id,name,phone,region,shoot_regions,channels,interests,formats,portfolio_url,available),update(name,phone,region,shoot_regions,channels,interests,formats,portfolio_url,available) on public.experience_creators to authenticated;
grant insert(user_id,bank,holder,account_number),update(bank,holder,account_number) on public.experience_creator_accounts to authenticated;
create policy creator_own_read on public.experience_creators for select to authenticated using(user_id=(select auth.uid()) or public.experience_role() in ('admin','operator'));
create policy creator_own_insert on public.experience_creators for insert to authenticated with check(user_id=(select auth.uid()) and exists(select 1 from public.experience_settings where id=1 and length(trim(creator_notice))>0));
create policy creator_own_update on public.experience_creators for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()) and exists(select 1 from public.experience_settings where id=1 and length(trim(creator_notice))>0));
create policy creator_own_delete on public.experience_creators for delete to authenticated using(user_id=(select auth.uid()));
create policy creator_account_read on public.experience_creator_accounts for select to authenticated using(user_id=(select auth.uid()) or public.experience_role()='admin');
create policy creator_account_insert on public.experience_creator_accounts for insert to authenticated with check(user_id=(select auth.uid()) and exists(select 1 from public.experience_creators c where c.user_id=(select auth.uid())) and exists(select 1 from public.experience_settings where id=1 and length(trim(account_notice))>0));
create policy creator_account_update on public.experience_creator_accounts for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()) and exists(select 1 from public.experience_settings where id=1 and length(trim(account_notice))>0));
create policy creator_account_delete on public.experience_creator_accounts for delete to authenticated using(user_id=(select auth.uid()));
-- Snapshot exact approved notice and server time on each user consent/save.
create function experience_private.creator_consent_stamp() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if tg_table_name='experience_creators' then select creator_notice into new.consent_notice from public.experience_settings where id=1;
 else select account_notice into new.consent_notice from public.experience_settings where id=1; end if;
 if length(trim(coalesce(new.consent_notice,'')))=0 then raise exception 'Consent notice not configured'; end if;
 new.consented_at=now(); new.updated_at=now(); return new;
end $$;
revoke all on function experience_private.creator_consent_stamp() from public,anon,authenticated;
create trigger creator_consent_stamp before insert or update on public.experience_creators for each row execute function experience_private.creator_consent_stamp();
create trigger account_consent_stamp before insert or update on public.experience_creator_accounts for each row execute function experience_private.creator_consent_stamp();
-- Account rows cannot outlive a creator profile.
alter table public.experience_creator_accounts add constraint creator_account_creator_fk foreign key(user_id) references public.experience_creators(user_id) on delete cascade;
-- Server-side collection gate for campaign applications, not merely browser UI.
alter table public.experience_applications add column if not exists consent_notice text not null default '';
create function experience_private.application_consent_stamp() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 select application_notice into new.consent_notice from public.experience_settings where id=1;
 if length(trim(coalesce(new.consent_notice,'')))=0 then raise exception 'Application consent notice not configured'; end if;
 if new.user_id is not null then new.consented_at=now(); end if;
 return new;
end $$;
revoke all on function experience_private.application_consent_stamp() from public,anon,authenticated;
create trigger application_consent_stamp before insert on public.experience_applications for each row execute function experience_private.application_consent_stamp();
commit;
