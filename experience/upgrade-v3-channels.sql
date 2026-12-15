begin;
alter table public.experience_applications drop constraint experience_applications_channel_check;
alter table public.experience_applications add constraint experience_applications_channel_check check(channel in ('네이버 블로그','인스타그램','유튜브','기타'));
alter table public.experience_campaigns drop constraint experience_campaigns_category_check;
alter table public.experience_campaigns add constraint experience_campaigns_category_check check(category in ('현장방문','배송후기','기자단','콘텐츠제작'));
commit;