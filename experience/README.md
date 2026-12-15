# 체험단 모집·운영 플랫폼 v2
기존 influencer-recruit 메인 사이트와 분리된 /experience/ 경로입니다. 지원금·정산 기능은 포함하지 않습니다.

## 로컬 미리보기
index.html을 HTTP 서버 또는 GitHub Pages에서 엽니다. DB 미연결 시 공고 등록/수정/복제, 상세 이미지 편집, 관심 공고, 플랫폼명/로고/배너/공지/팝업 설정을 브라우저 저장소에서 확인할 수 있습니다. 로그인·실제 신청·예약·검수·공동 파일 저장은 비활성화됩니다. 실제 개인정보를 미리보기에 입력하지 마세요. 로컬 저장 용량은 브라우저마다 제한됩니다.

## 실제 운영 설정 (새 전용 Supabase 프로젝트 권장)
1. SQL Editor에서 setup.sql 실행 후 upgrade-v2.sql을 1회 실행합니다. v1을 이미 설치한 프로젝트는 upgrade-v2.sql만 실행합니다. 기존 업무용 DB에 확인 없이 적용하지 마세요.
2. Authentication > Users에서 관리자 계정을 생성하고 migration 하단의 예시처럼 실제 UUID에 app_metadata.experience_role을 지정합니다. admin(총괄), operator(운영), reviewer(검수) 권한은 SQL에서 관리합니다. 기존 experience_admin=true는 총괄 권한이므로 하위 역할 전환 시 해당 값을 제거해야 합니다. 권한 변경 후 세션 갱신 필요.
3. config.js에 전용 프로젝트 URL, publishable/anon 키, 승인된 개인정보 수집·이용 안내(수집 항목, 목적, 보존 기간, 동의 거부권 등)를 입력합니다. 공개 저장소에 비밀번호, service_role 또는 secret 키를 넣지 않습니다.
4. Authentication URL configuration에 실제 접속 주소와 재설정 리디렉션 주소를 등록합니다. 이메일 인증, CAPTCHA, 가입/메일 전송 제한도 설정합니다.
5. GitHub Pages가 main 브랜치 루트를 서비스하도록 설정했다면 /experience/로 접근합니다. 기존 메인 사이트는 그대로 유지합니다.
6. 실제 운영 전 비로그인/일반 회원/운영자/검수자/총괄 권한 테스트, 회원 2명 간 신청·프로필·이미지 접근 차단 테스트, 선정 정원·예약·보완·재제출·CSV 테스트를 실행합니다. SQL과 실제 서비스 통합 동작은 아직 검증되지 않았습니다.

## 기능
- 회원 이메일 가입/로그인/비밀번호 재설정, 프로필, 관심 공고, 신청 및 선정 전 취소, 활동/검수 이력
- 공고 등록/수정/복제, 체험/기자단 유형, 지역·카테고리·채널 검색, 제공 혜택/콘텐츠 미션, 모집/체험/발행 일정, 날짜 기반 자동 마감 표시 및 접수 차단
- 구조화된 텍스트 상세 편집(소제목/목록/링크/미리보기), 대표 이미지 및 상세 이미지 최대 12장, 정렬/삭제, 대표 이미지 중앙 정사각형 크롭, 리사이징·압축
- 신청자 검색, 필터, 일괄 선정·예비선정·미선정, 방문 일정 및 체험 완료/노쇼 처리, 동일 회원 참여 이력
- Excel에서 열 수 있는 CSV 일괄 등록·내보내기(UTF-8; XLSX 직접 import/export 미구현). 외부 참여자 등록 시 실제 동의 날짜 필수, 회원 계정과 자동 연결되지 않음.
- 선정 및 체험 완료 후 복수 URL(10개)·증빙 이미지(5장, 각 5MB) 제출, 외부 참여자 관리자 대리 등록, 검수/보완/재제출, 미제출 기한 초과 필터, 상태 변경 이력
- 플랫폼명/로고/배너/공지/팝업, 역할별 권한, 관리자 JSON 데이터 내보내기, 내 활동 화면의 선정·방문·마감 안내
- 비공개 증빙 버킷/서명 URL, RLS, 입력 검증. 외부 공개 포스터 버킷에는 개인정보/참가자 증빙을 올리지 않습니다.

## 남은 운영 과제 및 제한
- 전용 Supabase 프로젝트 활성화 및 실제 연동, SQL 실행/권한 검증, GitHub Pages 설정 확인 필요.
- 방문 예약은 희망 일시 기록 방식입니다. 시간대별 수용 인원/휴무일 슬롯 관리 및 자동 예약 충돌 방지 미구현.
- 편집기는 구조화된 텍스트 방식이며 자유형 WYSIWYG/이미지 드래그 크롭 기능은 아닙니다.
- 알림은 사이트 내 일정 및 상태 안내입니다. 자동 SMS/카카오/메일/푸시 및 예약 발송은 미구현.
- JSON 백업은 DB 레코드 내보내기이며 이미지 원본 전체 백업/복원이나 자동 보존기한 관리가 아닙니다. Supabase 백업, 파일 정리·삭제 요청 절차를 운영자가 별도로 마련해야 합니다.
- 관리자 계정 생성 및 역할 변경은 Supabase 관리자에서 수행합니다. 개인정보 최소수집·보존기한·삭제 절차 및 운영자 접근 통제 필요.
- 자동 SNS 게시물 검수, 정산/지원금 기능 없음.

## V3 — KOC CREATOR
- V3 UI: index.html loads v3.css and v3.js. Campaign posters populate the banner and 6/4/2-column grids; no fabricated campaign data or public applicant counts. Banner pagination is manual.
- Existing installation: upgrade-v3.sql then upgrade-v3-channels.sql. These have been applied to the dedicated experience-recruit project. Public browser config points to that project.
- Creator directory: separate opt-in registration, multiple SNS channels, region, portfolio, filming areas, creator search and CSV. Optional bank/holder/account number stored in separate RLS-protected table; only owner and admin read. Not included in directory CSV. No resident registration numbers. No payment/settlement workflow.
- Before collection: admin sets three real consent notices in platform settings. Blank notices block registration/application on server. Admin must be provisioned and role set in Supabase; operational retention/deletion and account encryption/access auditing require separate review. Existing application records follow separate retention policy.
- If server config or CDN unavailable, V3 locks admin/data collection rather than silently using preview data. No real browser/device integration test yet; verify 360/390/768/1280px, authenticated flows, image upload, and cross-user RLS before launch.
