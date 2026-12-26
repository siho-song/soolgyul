# Soolgyul Architecture

## 목적과 경계

술결의 제품 정의는 **마신 술의 느낌에서 내 취향을 발견하고, 다음 한 잔을 더 잘 고르게 돕는 술 취향 가이드**다. 이 문서는 그 제품을 Flutter와 Supabase로 구현한 현재 구조를 설명한다. 제품 범위는 `PRD.md`, 결정은 `ADR.md`, 테이블과 migration 규칙은 `DATABASE.md`가 소유한다.

술결 카드의 사용자 공개 문안과 품질 검수 기준은 [`TASTE_CARD_RECORD_SCENARIOS`](specs/TASTE_CARD_RECORD_SCENARIOS.md)다. 카드 생성 엔진의 실행 계약은 versioned code와 fixture가 소유한다.

술결 저장소가 제품 문서, 코드, DB 자산, 테스트를 모두 소유한다. 에이전트 작업 규칙은 루트 `AGENTS.md`가, 강제되는 git·비밀 파일 규칙은 `tools/hooks/`가 맡는다.

## 시스템 구성

```text
Flutter (mobile / mobile-width web)
  -> screen routes, flow coordinators, local draft states
  -> gateways (Supabase client, Edge Function invoke)
  -> Supabase Auth / Edge Functions / Postgres RPC and RLS / Storage
```

### 웹 표면

소개 사이트, 사용자 앱, 관리자 도구는 하나의 route tree로 섞지 않고 build와 deploy를 분리한다.

```text
soolgyul.com        -> site/        정적 소개 사이트
app.soolgyul.com    -> lib/main.dart        온보딩 체험용 Flutter Web
admin.soolgyul.com  -> lib/admin_main.dart  별도 관리자 Flutter Web
                              |
                              v
                  shared Supabase project
                  Auth + RLS + Postgres + Storage
```

`tools/deploy_web.sh site|app|admin`이 세 표면을 Vercel에 배포한다. 관리자 웹 주소를 아는 것만으로 권한을 얻을 수 없다. backend가 소유한 role과 그 role을 검사하는 RPC가 정보글 작성·수정·media 업로드·발행·철회를 허용한다. 관리자 웹은 테이블과 Storage에 직접 닿지 않고 계약의 관리자 operation만 부른다. 관리자 웹의 데이터 화면은 admin role에게 서버가 센 숫자만 보여 주고, 회원 한 명 단위의 행은 내보내지 않는다.

소개 사이트의 `site/share/`는 한 병 공유 링크(`soolgyul.com/share/#s=표`)가 여는 페이지다. 휴대폰에서는 로고와 한 줄, 앱으로 보내는 버튼 하나만 보이고(링크가 없어졌는지만 `friends` 함수의 읽기로 확인한다) 컴퓨터에서는 휴대폰에서 열라는 한 줄만 보인다. 앱이 깔렸는지 페이지는 알 수 없어서 버튼은 하나다. 두 플랫폼 모두 버튼을 눌러야 시작한다. 안드로이드는 intent 주소가 앱을 열거나 Play로 보내고, 아이폰은 링크를 클립보드에 복사한 뒤 앱의 주소 `soolgyul://`를 열어 보고 잠시 뒤에도 페이지가 보이면 앱스토어로 보낸다. 경로 `/share/*`는 Universal Links(`site/.well-known/apple-app-site-association`)와 App Links(`assetlinks.json`)로 앱이 깔려 있으면 페이지 없이 앱으로 바로 열리기도 한다. 앱에서는 `SocialCoordinator`가 이 링크, Play 설치 리퍼러, 아이폰 첫 실행 때의 클립보드(앱 설치 직후 한 번, 내용이 웹 주소일 때만 읽는다. 읽는 곳은 `ClaimCoordinator`이고 웹 카드 링크(`/claim`)가 아니면 넘겨준다)를 받아 로그인해 들어온 뒤 그 술을 열어 보여 주며(공유 읽기는 로그인한 회원에게 이미 친구인지·내 링크인지도 알린다), 친구가 아니면 화면의 버튼을 눌러야 친구를 맺는다. 새로 친구가 되면 링크 주인의 알림함에 한 건이 쌓이고 알림(푸시)도 간다.

### Flutter (`lib/`)

- `main.dart`, `admin_main.dart`: 실행 진입점만 소유한다.
- `src/app/`: `app.dart`는 `MaterialApp.router`와 초기 route를 소유한다. `app_flow.dart`는 route stack과 back 처리의 얇은 shell이고, route별 화면 생성은 `app_flow_pages.dart`, debug 진입은 `app_flow_debug.dart`가 맡는다. `app_header_policy.dart`는 route별 공통 헤더를 정한다.
- `src/app/flows/`: 흐름별 coordinator가 상태와 gateway 호출을 소유한다. 온보딩, 반복 기록, 술결 카드, 로그인·프로필이 분리되어 있고 `app_gateways.dart`가 gateway 주입 경계를 한곳에서 묶는다.
- 여러 화면이 함께 보는 서버 데이터는 Riverpod(`flutter_riverpod`) provider가 들고 있다. `App`이 `ProviderScope`를 열고, 생성자로 받은 gateway를 provider 값으로 넣는다(테스트와 디자인 검토도 같은 길로 가짜 gateway를 넣는다). 마이페이지 숫자, 취향 달력의 기록이 여기 있다. 한 번 불러오면 세션 동안 들고 있다가, 카드가 저장·전환·삭제될 때(취향 달력은 메모나 구입 가격을 고칠 때도) `AppFlow`가 다시 불러오게 하고, 새 값이 올 때까지 옛 화면을 그대로 둔다. 로그아웃하면 다음 계정에게 보이지 않게 비운다. 취향 달력, 탐색 글 목록, 열어본 카드, 프로필, 홈의 인기 라인업, 내 프로필 사진 주소는 서버가 준 답을 휴대폰에도 계정별로 남긴다(`core/saved_views.dart`). 다음 실행에서는 그 사본을 먼저 보여주고 서버 답이 오면 바꾸며, 한 번 들어온 적 있는 계정은 사본으로 홈을 먼저 열고 계정 상태를 뒤에서 확인한다. 로그아웃하면 사본도 모두 지우고, 웹은 사본을 남기지 않는다. 계정이 확인되고 홈을 열기 전, 로딩 화면 동안 첫 화면들이 그릴 것을 한꺼번에 묻는다(`AppFlow._warmFirstScreens`). 홈은 자기 칸(인기 라인업, 최근 스캔한 술)과 그 사진이 올 때까지 최대 1.5초 기다렸다 열리고, 내 프로필 사진, 피드의 친구 목록과 노트, 알림 수, 맞는 술 찾기의 자주 찾는 술은 홈 뒤에서 이어 받는다. 이 답들은 gateway가 세션 동안 기억해 화면이 열리자마자 그리고, 로그아웃하면 잊는다. 홈이 열리면 취향 달력의 최근 달과 탐색 글 목록을 미리 불러온다. 나머지는 화면 상태(`setState`)와 coordinator가 맡는다.
- `src/app/state/`: 온보딩, 반복 기록, 술결 카드 흐름의 local draft 상태 객체다. 온보딩과 반복 기록은 입력 화면을 공유하지만 draft는 공유하지 않는다.
- `src/navigation/`: 이름이 있는 `AppRoute`, URL 해석과 page stack을 소유한다. 하단 탭은 root route를 교체하고 상세 화면은 stack에 쌓이며, Android back과 web browser history가 같은 흐름을 쓴다.
- `src/core/catalog/`: 분류·원료·공정 키의 공통 계약에서 생성한 `CatalogAssignment`를 소유한다.
- `src/core/sensory/`: 온보딩·반복 기록이 묻고 술결 카드가 제출하는 감각 질문의 규칙과 답의 의미(질문 순서, 주종별로 묻는 항목, 맛 반응, 마무리 선지, 다시 마실 마음)다.
- `src/core/errors/`: 예상하지 못한 오류가 모이는 한 곳(`reportError`). 잡히지 않은 오류, 화면 데이터 로드 실패, 서버의 5xx 응답이 여기로 오고, 수집 주소가 설정돼 있으면 Sentry로 나간다. 앱 시작은 `src/app/app_start.dart`가 감싸서 실패하면 다시 시도할 수 있다.
- `src/core/analytics.dart`: 열린 화면과 주요 단계(카드 생성, 웹 카드를 앱으로 가져오기, 로그인, 가입 완료, 기록 저장)를 이름으로만 세는 곳이다. 출시된 운영 빌드에서만 Google Analytics(`google_analytics.dart`)로 나가고, 계정·고른 술·답변은 보내지 않으며 광고 식별자를 쓰지 않는다. 웹은 `web/index.html`이 주소에서 유입 정보(`utm_*`)만 남겨 보내게 한다. 소개 사이트는 `site/assets/analytics.js`가 같은 속성으로 센다.
- `src/core/` 나머지: 여러 기능이 쓰는 작은 공용 코드. `ids.dart`(UUID), `format/dates.dart`(`2026.06.18` 날짜 표기), `supabase/signed_in.dart`(로그인한 계정 확인)다. 상품 대표 사진은 `features/catalog/data/catalog_photos.dart`가 한곳에서 읽는다.
- `src/design/`, `src/widgets/`, `src/config/`: 디자인 토큰, 공통 위젯, 앱 환경 설정이다.
- `src/features/`: 기능 단위 화면과 gateway다. 기능마다 `data/`(gateway, 응답 해석, 모델)와 `presentation/`(화면과 `widgets/`)로 나눈다. 다른 기능은 그 기능의 `data/`와 `presentation/widgets/`만 쓰고 화면이나 내부 파일은 쓰지 않는다. `core/`, `design/`, `widgets/`는 기능을 가져다 쓰지 않는다. `test/architecture/import_rules_test.dart`가 이 규칙을 검사한다.
  - `ad_measurement/`: 광고 성과 측정. Meta는 모든 폰에서 앱을 열 때 켜져, 앱 실행(설치)과 기록 저장(`record_saved`)을 Meta에 보낸다. 광고 식별자는 Android는 늘, 아이폰은 시스템의 추적 허용 창에서 허용한 경우만 함께 간다(가입을 마친 아이폰에서만 홈에서 한 번 묻고, 그 전에 가입한 회원은 묻지 않는다). 빌드에 Meta 앱 id가 없으면 아무것도 하지 않는다. 운영 웹 앱은 동의 없이 Meta 픽셀을 켜서(`core/meta_web_pixel.dart`) 페이지 열기, 카드 완성(`CompleteRegistration`), 앱으로 가는 버튼(`Lead`)을 보낸다. 아이폰은 계정이 들어올 때마다 Apple Ads 토큰을 `apple-ads-attribution`에 보내며, 서버가 답을 남겼다고 하면 그 계정으로는 더 보내지 않는다.
  - `app_gate/`: 서버가 정한 최소 버전과 점검 안내를 앱 시작과 복귀 때 읽어, 해당하면 업데이트·점검 화면으로 앱을 가린다. 읽지 못하면 막지 않는다.
  - `auth/`: Kakao, Apple, Google 소셜 로그인 서비스와 플랫폼 adapter.
  - `catalog/`: 술 검색 gateway와 검색 결과 모델.
  - `editorial/`: 공개 정보글 domain, 조회·저장 gateway, media renderer. `explore`와 `profile`은 이 feature의 ID를 공유한다.
  - `explore/`: 탐색 탭의 정보글 목록과 상세 화면.
  - `home/`: 홈 탭. 취향 맞춤 검색 진입과 기록이 없을 때의 첫 기록 안내.
  - `notifications/`: 알림을 켜고 끄는 곳이다. 궁합 화면에서 돌아오거나 첫 번째가 아닌 술결 카드를 보고 나올 때 켤지 묻고, 설정에서 바꾼다. 폰의 허용 창과 알림 주소는 Firebase Cloud Messaging이 맡고, 주소는 `user_push_devices`에 둔다. 로그아웃하면 서버가 그 기기를 잊고 다시 로그인하면 이어진다. 웹에는 없다.
  - `glossary/`: 나의 용어 사전. 풀이 말풍선의 저장 하트와 마이페이지의 목록 화면이며 `saved-terms` gateway로 읽고 쓴다.
  - `my_taste/`: 홈의 「어느새 파악당한 내 술 취향」 뒤에 있는 화면. 주종마다 별명, 나랑 닮은 술, 좋아한 맛의 범위와 바뀐 순간을 `taste-fit`의 `/taste`에서 받아 그대로 보여 준다.
  - `home_tour/`: 앱에서 첫 기록을 남기고 새로 가입한 회원에게 홈을 처음 열 때 보여 주는 안내. 단계와 문구, 화면마다 밝힐 곳을 등록하는 `TourSpot`, 화면 위에 덮는 층이다. 시작과 화면 이동은 `AppFlow`가 맡는다.
  - `onboarding/`: 첫 경험, 향 고르기(`adaptive/`)와 질문 화면(`presentation/sensory/`), 질문지와 사전 보기 데이터, 소셜 로그인 뒤 첫 기록 복원.
  - `preferences/`: 취향 탭의 달력과 월별 기록 화면. `PreferenceHistoryGateway`로 읽고, 계약의 `getMyDrinkHistory`·`getMyRecordSummary`를 쓴다.
  - `profile/`: 표시 이름·관심 주종, 가입 확인, 좋아요한 카드, 마케팅 동의, 문의, 탈퇴 gateway와 마이페이지 화면.
  - `recording/`: 온보딩과 반복 기록이 함께 쓰는 술 이름 검색과 사진 입력 화면. draft와 라우팅은 소유하지 않는다.
  - `records/`: 기록에 한 줄 메모와 구입 가격을 붙이는 gateway, 그리고 카드의 가격 줄과 더보기가 함께 쓰는 가격 시트.
  - `taste_fit/`: 홈의 매대 검색과 판정 화면. 라벨 사진은 앱 안의 카메라 화면(`camera` 플러그인, 어두움 감지)에서 받는다. 판정 검색에서 연 카메라는 다섯 장까지 이어 찍고, 사진마다 한 병을 찍는 대로 기기에서 읽어 둔다. 목록을 청하면 그때 남아 있는 사진마다 한 번, 읽은 줄과 병 사진을 `label-find`에 보내고, 서버가 답한 판정 목록을 그대로 보여 준다. 답이 늦는 사진은 기다리지 않고 목록을 먼저 연 뒤 더 새 목록이 오면 바꾸며(`label_scan_flow.dart`), 기록 검색에서 연 카메라는 한 장을 찍어 그 화면에 넘긴다. 사진은 기기 안에서만 글자로 읽는다(iOS Apple Vision, Android ML Kit 한국어·일본어 모델, 채널 `soolgyul/label-ocr`). 병이 여럿 찍힌 사진에서는 가운데에 가장 가까우면서 글자가 읽히는 한 병만 잘라 읽는다. 앱은 읽은 줄(글자, 위치, 크기, 확신도)과 잘라 읽었는지를 `label-find`에 보내고, 답한 상품과 그 확실함을 그대로 보여 준다(`label_photo_finder.dart`). 병을 잘라 낸 작은 사진(긴 변 640px)도 함께 보내 서버의 확인을 받는다. 앱에 든 사진 모델이 그 사진을 읽은 값도 함께 보낸다(iOS `ios/Runner/PhotoVector.swift`, Android `PictureModel.kt`, 같은 가중치). 미등록 술의 라벨은 상품 추가용으로 보관할 수 있다. 사진 모델이 읽은 값은 보관하지 않는다. 술병·메뉴판·앨범 모두 이번에 확정한 사진의 보관에 동의한 경우에만 기기에서 사진 전체를 긴 변 최대 1280px JPEG로 다시 만들어 인식 요청에 함께 보낸다. 검색한 상품이 내 술결과 맞는지 보여주는 뱃지와 상세 판정은 `taste-fit` gateway가 가져온다. 상세 화면의 하트는 그 상품을 저장한 술에 담고, 그때 보인 뱃지를 함께 남긴다. 저장한 술 목록은 마이페이지에서 연다. 홈의 「메뉴판 찍어서 찾기」는 라벨 카메라 화면으로 메뉴판을 다섯 장까지 이어 찍어 한꺼번에 읽고, 「사진으로 찾기」는 앨범에서 장바구니·특가 목록 캡처를 고른다. 어느 쪽이든 사진마다 긴 변 3000px까지 기기에서 읽어 그 줄과 사진 종류(메뉴판, 장바구니)를 `photo-drinks`에 보내고, 서버가 답한 판정 목록을 라벨 카메라와 같은 목록 화면에 보여 준다(`photo_drinks_flow.dart`). 어느 목록이든 판정 하나의 id로 서버가 쥐고, 무엇을 넣을지와 순서, 뱃지는 서버가 정한다.
  - `taste_card/`: 술결 카드 결과 모델, 렌더링, 공유·좋아요 액션, 카드 생성·전환·조회 gateway.
- `src/admin/`: 관리자 Flutter Web의 Auth gate, role-aware editorial gateway, 목록·편집·실시간 미리보기와 사진 관리, 그리고 소개 사이트의 공지사항·자주 묻는 질문(`site_posts`) 작성이다. 소개 사이트의 두 페이지는 발행된 글을 publishable key로 읽는다. 정보글 `editor`는 미발행 초안만 저장하고 `admin`만 발행·철회·초안 삭제를 수행한다.

Flutter는 repository 원천 자료나 Supabase table을 임의로 읽지 않고 gateway를 통해서만 backend에 접근한다. gateway는 주입 가능하므로 화면은 fixture gateway로도 실행된다.

### Supabase (`supabase/`)

- Auth: Kakao, Apple, Google만 사용한다. `auth.users` insert trigger가 같은 UUID의 제품 계정(`users`)과 빈 profile을 만든다. 받지 않은 약관·개인정보·만 19세 확인 시각은 만들지 않으며 해당 동의는 `complete-profile` 흐름이 저장한다.
- Postgres: 계정·동의 이력, 관심 주종, 즐겨찾기, 정보글과 사용자 bookmark, 술 catalog serving 자료, 기록과 답변, 술결 카드 결과, 탈퇴 상태를 저장한다. 테이블 목록과 접근 규칙은 `DATABASE.md`, 논리 계약은 `specs/ALCOHOL_CATALOG_DATA_CONTRACT.md`가 정본이다.
- Storage: `soolgyul-private`(문의 첨부 사진, 미등록 술 라벨, 보관에 동의한 스캔 사진), `alcohol-product-images`(공개 상품 이미지), `soolgyul-editorial`(정보글 이미지), `soolgyul-catalog-snapshots`(카탈로그 수집 원문과 수집 메타데이터의 유일한 보관본, `catalog-archive/latest/`, service role로만 읽는다)이다. 보존 기간 처리는 bucket이 아니라 pg_cron job `soolgyul-account-retention`·`soolgyul-anonymous-retention`이 맡는다.
- Edge Functions (`functions/`): 서버 판정이 필요한 application boundary다. `tools/deploy_functions.sh`가 커밋된 tree의 사본에서 함수가 import하는 JSON(사전 등)을 gzip 모듈로 묶고 Deno test를 거친 뒤 배포한다.
  - `taste-card-generations`: 술결 카드 생성(익명 첫 기록과 인증 반복 기록).
  - `taste-card-conversions`: 익명 첫 결과를 계정으로 한 번만 전환.
  - `taste-card-results`: 웹 카드 조회와 앱 연결 집계, 저장된 결과의 owner 조회, 고친 답으로 다시 쓰기와 그 전에 보여 줄 노트 미리보기, 삭제.
  - `questionnaires`: 한 술의 질문판. 술의 주종과 종류로 향 메뉴, 맛·여운 눈금, 외관 선지를 골라 방문자와 회원에게 똑같이 준다. `/facts`는 기록하기 전에 병을 알아볼 생산자와 품종을 준다.
  - `taste-fit`: 함께 보이는 상품들이 사용자의 저장된 술결과 맞는지 판정(뱃지·태그·한 문장·맛 수치, 목록에서의 순서와 보일지). `/search`(이름 검색 한 쪽), `/suggested`(자주 찾는 술), `/saved`(저장한 술 한 쪽)는 모두 주종 하나 또는 전부를 받고, 그 목록을 읽어 상품마다 판정을 붙여 목록의 순서대로 답한다. 앱은 받은 줄과 얼굴을 그대로 보여 준다. `/taste`는 회원의 기록을 처음부터 다시 읽어 주종별 취향(별명, 닮은 술, 맛의 범위, 바뀐 순간)을 답하며, 따로 저장하지 않는다(`_shared/taste_fit/my_taste/`).
  - `save-drink`: 회원이 상품을 저장한 술에 넣는다. 그때 보이는 판정을 서버가 다시 내려 함께 저장한다.
  - `label-find`와 `photo-drinks`는 동의한 회원의 전체 스캔 사진을 인식 모델에 넘기지 않고 비공개 저장소에 따로 보관한다. 글자가 안 읽힌 사진은 `label-find`에서 검색 없이 받는다. 보관 기록에는 계정이나 판정 목록을 연결하지 않는다. 저장 실패는 인식 결과에 영향을 주지 않는다. `account-retention-purge`가 90일 지난 기록과 파일, 업로드에 실패한 임시 기록을 정리한다.
  - `label-find`: 회원이 찍은 병에서 앱이 읽은 줄로 어느 상품인지 답한다(`_shared/label_find/`). 줄을 사진 속 위치와 글자 크기로 병 하나의 라벨이나 목록의 한 줄로 묶어 catalog 줄 검색에 넣고, 찾은 상품을 라벨이 보여 주는 것(이름의 낱말, 산지, 품종, 생산자, 도수)으로 점수를 매긴다. 병 하나는 읽은 낱말과 비슷한 이름 낱말을 가진 상품을 낱말 검색으로 더 받아, 학습한 순위 모델과 확실 판단으로 다시 고르고 확실·브랜드만 확실·애매로 나눈다(모델과 낱말표는 `catalog/label_find/`, `tools/label_bench/match`가 만든다). 병 사진이 함께 오면 후보의 이름·생산자·상품 사진을 catalog에서 읽어 Claude Haiku가 라벨을 직접 읽어 고르게 하고(`_shared/label_pick/`), 모델이 확신한 상품, 확신하지 못했지만 catalog 상품 사진과 같은 상품, 모델이 반박하지 않은 확실 판단만 답한다. 모델이 답하지 않으면 점수로 고른 답이 선다. 앱이 병 사진을 사진 모델로 읽은 값도 보내면, catalog 상품 사진이 그 병과 가장 닮은 상품을 찾아 라벨로 찾은 상품과 한 순서로 묶어 그 확인에 넣는다(`photo_alike.ts`). 라벨의 이름을 읽지 못한 병은 닮은 상품만으로 확인한다. `/list`로 오면 확실한 상품만 그 회원의 카메라 판정 목록에 넣고 목록 전체를 답하며, 찾았는지 못 찾았는지를 발견 기록에 남긴다. 그 결과는 `tools/label_bench`의 사진 세트로 잰다. 회원인지는 Auth에 묻지 않고 세션 토큰의 서명과 만료만으로 확인한다: 답이 catalog 상품뿐이고 사진마다 그 확인을 기다리기 때문이다.
  - `fit-list`: 카메라·앨범 판정의 목록(최근 스캔한 술에 남는 것)을 다룬다. 이름으로 고른 술을 넣고, 다시 연 판정을 지금 기록 기준으로 판정해 답한다(`_shared/fit_list/`). 목록은 판정이 보이는 술만 맞는 순서로 담고, 보이지 않는 술을 찾았는지와 몇 번째 답인지를 함께 준다. 사진으로 넣는 것은 `label-find`의 `/list`와 `photo-drinks`가 같은 코드로 한다.
  - `photo-drinks`: 회원이 찍거나 고른 술 목록 사진(메뉴판, 쇼핑 앱 장바구니·특가 목록)이 어느 catalog 상품들인지 답한다. 앱이 읽은 줄과 그 위치, 사진 종류를 받는다. 앨범에서 고른 사진은 술병 사진일 수도 있어서, 앱이 그 사진을 `label-find`에 보내듯 읽은 것(읽은 줄과 병 사진)을 함께 보낸다. 읽힌 줄이 적은 사진은 술병으로 보고 `label-find`와 같은 코드로 찾고, 줄이 많은 사진은 목록으로 읽되 술 이름을 하나 이하로만 말하고 catalog 술을 찾지 못하면 술병으로 다시 찾는다(`_shared/photo_drinks/album.ts`). 병 확인용 작은 사진은 모델에만 보낸다. 장바구니는 쇼핑 앱이 두 줄로 자른 상품 이름을 먼저 다시 잇는다. 어느 줄도 catalog 술 이름의 낱말 둘 이상을 이름 앞에서부터 말하지 않는 사진은 모델에 묻지 않고 빈 답을 준다. 나머지는 Claude Haiku가 사진 종류에 맞는 지시로 줄에서 술 이름을 뽑고, 이름마다 이름 검색과 낱말 검색으로 후보를 모은다. 장바구니에서는 이름 검색이 그 이름 그대로 하나만 답한 술을 그대로 정하고, 나머지와 메뉴판의 술은 모두 Haiku가 후보 가운데 같은 상품을 고른다. 찾은 상품은 그 회원의 판정 목록에 넣고 목록 전체를 답한다. 회원인지는 `label-find`처럼 세션 토큰의 서명으로 확인한다.
  - `saved-terms`: 회원이 저장한 용어의 조회·저장·해제. 사전에 있는 키만 받고, 목록에 이름·종류·주종은 지금 사전에서, 풀이는 `dictionary_help`에서 붙여 답한다.
  - `complete-profile`: 가입 확인(만 19세, 약관·개인정보·마케팅 동의)과 profile 상태 조회, 닉네임이 비었는지 입력 중 확인(`GET /nickname`).
  - `account-deletion`, `account-retention-purge`: 탈퇴 요청과 만료 후 영구 삭제.
  - `admin-article-photos`, `admin-inquiry-photos`: 관리자 웹의 사진. 게시글 사진은 DB가 준 key로 서명된 업로드 주소를 주고, 삭제는 행을 지운 뒤 파일을 지운다. 문의 사진은 admin에게만 10분짜리 서명 링크를 준다. 권한은 호출자 세션으로 부른 RPC가 판단한다.
  - `friends`: 친구. 회원의 친구 목록, 닉네임 검색(대소문자·바깥 공백을 무시한 전체 일치, 찾으면 나·친구·요청함·요청 받음·없음 중 어떤 사이인지도), 친구 요청(서로 먼저 요청했으면 곧바로 친구; 받는 이에게 알림)과 받은 요청 읽기·받기(요청한 이에게 알림)·거절·취소, 알림함(친구 요청·새 친구 알림은 푸시와 함께 `user_notices`에도 쌓여 푸시를 꺼 둔 회원도 앱에서 본다: 한 쪽 30건 새것부터, 안 읽은 수, 모두 읽음, 알림 하나 지우기. 요청 알림은 답하면(받기·거절·취소, 맞요청이나 공유 링크로 친구가 됨) 사라진다. 푸시는 `open: notices`와 종류를 담고 알림 번호(`notice_id`)와 친구를 가리킨다. 앱이 종류별로 열 곳을 정한다: 읽음은 알림 하나 또는 전체), 한 병 공유(술이나 내 기록 하나를 끝나지 않는 링크로 만들기, 링크가 보여 줄 것: 읽기만으로는 친구가 되지 않고, 로그인한 회원에게는 이미 친구인지도 알린다, 친구 맺기: 앱이 버튼으로 부를 때만 받는 순간 친구가 된다), 끊기. 친구 노트: 친구가 보여 주기로 한 기록을 한 쪽 20개씩 새것부터(병, 한 줄 메모, 다시 마실 마음, 카드의 이름·해시태그, 맛 답변, 느낀 향, 메모, 색·질감, 마신 방식, 빈티지, 짧은 사실을 서버가 만든 글로; 누구와·어디서·가격·산 곳은 읽지도 않는다), 각 술이 보는 회원에게 맞는 정도와 함께. 가벼운 반응: 노트마다 건배·맛있겠다·나도 마셔봤어·같이 마시자 네 가지를 한 번씩 켜고 끄며(여러 개 가능, 내 노트에는 못 누르고, 알림은 가지 않는다), 노트와 공유 링크가 네 가지 수와 내가 눌렀는지를 정해진 순서로 준다. 다시 마실 마음은 질문지의 답 문구 그대로도 준다. 기록 하나를 친구에게 보여 줄지 정하기(보임은 기록마다의 선택 하나뿐이다). 프로필 사진: 올릴 자리를 알려 주고(앱이 찍은 곳·폰 같은 사진 정보를 뺀 그림만 PNG로 다시 그려 회원으로 직접 올린다), 올린 사진을 프로필에 걸거나 내리고, 친구 목록과 노트에 친구의 사진을 싣는다.
  - `marketing-push`: 관리자 웹의 마케팅 알림 발송. 마케팅 수신에 동의하고 알림을 켠 활성 회원의 기기에만 보내며, 관리자가 쓴 제목과 내용을 그대로 보내고 21시~8시(한국 시각)에는 거절한다.
  - `apple-ads-attribution`: 아이폰이 보낸 Apple Ads 토큰을 Apple에 확인해, 어느 캠페인·광고 그룹·키워드·광고가 설치를 데려왔는지(광고가 아니면 아니라는 것)를 회원마다 한 번 `apple_ads_attributions`에 남긴다. 토큰은 남기지 않는다. 비밀값 `APPLE_ADS_ATTRIBUTION`이 `on`이 아니면 Apple에 묻지도 남기지도 않는다.
  - `admin-ga-insights`: 관리자 웹 데이터 화면의 GA 칸. admin에게만, 보기 권한만 가진 서비스 계정으로 Google Analytics가 센 플랫폼별 사용자·설치·이벤트·유입·화면 숫자를 데이터 화면과 같은 표로 준다. 권한은 호출자 세션으로 부른 RPC가 판단한다.
  - `_shared/`: 공통 HTTP·인증·오류·계약(`http.ts`, `auth.ts`, `errors.ts`, `supabase.ts`, `contract.ts`), `database/`(service role로 DB를 부르는 한 가지 방법 `service_rest.ts`와, 여러 기능이 함께 읽는 표의 읽기: 계정 `accounts.ts`, 공개된 병과 그 감각 프로필 `bottles.ts`. 이 표들은 여기서만 읽는다), `profile/`(프로필 완성과 저장소), `catalog/`(분류 키 계약과 `assignment.ts`), `record_reading/`(기록 읽기와 사전), `taste_card/`(카드 엔진), `glossary/`(나의 용어 사전: 저장한 용어의 목록과 그 주종), `taste_fit/`(맞는 술 찾기: 기록에서 읽은 취향과 병마다의 판정).
- Postgres RPC: 마이페이지 표시 이름·관심 주종은 active owner 검증, 사용자별 lock, 1~5개 제한을 가진 `soolgyul_*_my_*` 함수가 유일한 변경 경로다. 로그인 직후 profile setup도 같은 RPC를 쓴다. 카탈로그 검색은 `soolgyul_search_catalog`가 맡고, 정보글 저장은 admin 전용 RPC가 본문과 관련 주종을 한 transaction으로 처리한다.
- RLS: 활성 계정의 소유자만 개인 데이터와 private asset에 접근한다. 탈퇴 대기 계정은 즉시 일반 접근을 잃는다. 공개 시각이 지난 정보글과 사진 주소는 RPC로만 받고, 정보글 table은 관리자 웹이 읽는다. 좋아요한 술결 카드는 본인의 카드만 추가·조회할 수 있고 공개 반응 수나 타인 관계를 제공하지 않는다.
- `migrations/`: timestamped migration이 물리 schema 이력을 소유한다. 질문지는 table이 아니라 코드(`_shared/record_reading/record/questionnaire.ts`)다.
- Flutter Web OAuth redirect 직전에는 필수 술 식별만 tab-scoped `sessionStorage`에 두고 callback에서 한 번 복원한 뒤 삭제한다. 질문 답변과 메모는 이 값에 포함하지 않는다.

### Catalog 데이터 구조

```text
catalog/dictionary/{wine,whisky,sake,korean_traditional}.json (사전의 주종 파일. 맛 축, 종류와 그 아래 스타일, 품종(와인), 생산자, 라벨 용어, 그 주종의 산지(나라 아래 지방과 마을, 기후), 원료·제법·숙성(이름, 맛 효과))
catalog/dictionary/senses.json (맛 축의 이름과 뜻, 향·질감·여운 표현의 트리, 앱이 고르게 하는 대표 표현)
catalog/dictionary/evidence.json (사전 값의 출처: 참고 문헌, 인용문, 주소, 수집일. 도구만 읽는다)
catalog/dictionary/kind_spreads.json (주종별 분포: 수치마다 몇 병인지, 도수 분포, 향 계열 비율, 캐스크·제법·원료·품종·산지 스타일마다 몇 병인지와 그 병들이 수치마다 몇 병이고 어떤 향을 가졌는지. 카드가 어떤 이름이 어떤 맛을 가졌다고 말하거나 권해도 되는지는 `facts/name_counts.ts` 한 곳이 이 값으로 답하고, 그 판단에 쓰는 기준 숫자도 거기에 있다. 한 칸에 이유를 몇 개, 태그를 몇 개까지 쓰는지는 `limits.ts`에 있다. 함수가 시작할 때 쓰는 사본이고, 함수는 밤마다 다시 센 값을 `catalog_kind_spreads`에서 읽어 바꿔 쓴다. 세는 일은 .github/workflows/kind-spreads.yml이 tools/catalog/refresh_kind_spreads.ts로 한다)
catalog/fit/whisky_reference.json (위스키 맞는 술 판정이 견주는 기준 병: 공개된 위스키마다 판정이 읽는 사실만 담은 목록. 좋아한 술 하나와 가까운 병이 위스키 중에 얼마나 많은지를 여기서 세어 그 술의 딱 맞음 선을 긋는다. 숙성 통이 적히지 않은 스카치식 병에는 같은 생산자, 없으면 같은 종류·산지의 병들이 가장 많이 적은 통을 여기서 세어 판정에만 빌려 쓴다. 카탈로그가 많이 바뀌면 tools/catalog/build_fit_reference.ts로 다시 만든다)
catalog/sensory/ (답 선지 정의, 향 빈도, 수집 도구가 세부 향을 사전의 향으로 바꾸는 변환표)
config/catalog/enrichment_taxonomy_v2.json (DB 용어표 계약: 상품에 배정할 수 있는 키와 이름, 정의, 순서)
manual-import/fill-work/rows.sqlite3 (수집·정규화 작업 DB)
  -> tools/catalog (수집 connector, 이름·상품 정규화, 중복 판정, 감각 채움, 검증)
  -> 검증된 변경분 sync (manual-import/fill-work/sync)
  -> Supabase catalog serving
       alcohol_categories -> alcohol_items <- producers
       alcohol_items -> catalog_media_assets (상품당 이미지 하나)
       alcohol_items -> alcohol_tasting_profiles (note, 태그, 1~5 수치, 수치별 출처)
       catalog_taxonomy (검색·검증이 쓰는 분류 뼈대)
  -> soolgyul_search_catalog RPC (alcohol_items.search_fold_text 검색, catalog_search_signals 순서) / 카드 엔진 -> Flutter, Edge Function

auth.users
  -> users (제품 계정, profile) -> user_consents, user_drink_interests

drink_records -> drink_record_answers (질문 key, 고른 선지 key, 원문)
              -> taste_cards (기록당 하나의 결과 snapshot)
```

- Supabase가 앱이 읽는 catalog의 현재 상태를 소유한다. 수집 원본과 처리 코드는 repository가 소유하고, 대용량 작업 산출물은 Git에 두지 않는다. 로컬 작업 DB는 `tools/catalog/backup_local_db.sh`로만 백업한다.
- 한 `alcohol_items` row는 판매 SKU나 병 용량이 아니라 하나의 상품 단위다. 빈티지, 도수, 숙성 연수가 다른 상품은 별도 row로 둔다. 기록, 이미지, 감각 프로필은 상품 ID 하나에 연결한다.
- 주종은 `alcohol_categories`가 정본이고, 사용자 관심 주종 표현은 `alcohol_categories.interest_key`로 연결한다.
- 생산자는 `producers` 표가 소유하고 상품이 `producer_id`로 가리킨다. 검색은 상품명과 생산자명을 모두 본다.
- 분류·원료·공정 키는 상품의 배열 column에 저장하고 `catalog_taxonomy`로 검증한다. 공통 계약(`supabase/functions/_shared/catalog/assignment_contract.json`)에서 Python(`tools/catalog/enrichment/`), Dart(`lib/src/core/catalog/`), 서버(`_shared/catalog/`)의 키와 규칙을 생성하고, DB migration의 trigger가 같은 규칙으로 검증한다.
- `alcohol_tasting_profiles`는 상품당 하나이며 구간별 태그, 1~5 수치와 수치마다 병에서 읽었는지 종류에서 가져왔는지(`level_sources`, 1 또는 4)를 가진다. 병에서 읽은 값만 저장하고, 비어 있는 수치는 카드가 사전 주종 파일의 종류 값을 읽어 말한다. 도수는 같은 파일의 주종·종류에 적힌 구간으로 읽는다. 병끼리 견줄 때(궁합 판정) 수치는 `kind_place.ts`가 `catalog/dictionary/kind_spreads.json`의 주종별 분포에 놓아 그 주종 안의 자리로 읽고, 스틸 와인의 단맛은 저장된 값에 향·떫은맛·산미를 더한 체감 단맛(`felt_sweetness.ts`)으로 읽는다. 저장된 값은 바꾸지 않는다.
- 사전 트리(`catalog/dictionary`)가 독자가 만나는 모든 용어의 단일 정의다. 주종 파일은 그 주종의 종류·스타일·품종·라벨 용어·산지·원료·제법·숙성을, 공용 파일은 감각 표현을 갖는다. 화면에 보이는 도움말 글은 파일이 아니라 DB `dictionary_help`에 (주종, 종류, 키)마다 있다. 항목은 값과 다른 항목의 키만 가지며, 비어 있는 칸은 `null`, `[]`, `{}`로 적는다. 서버 함수는 `_shared/record_reading/dictionary/` 폴더의 함수로만 읽는다: 품종·산지·생산자·제법 같은 항목과 그에 대한 물음은 `dictionary.ts`, 향·질감 낱말과 앱이 고르게 하는 낱말은 `aromas.ts`, 용어 도움말(풍선에 보이는 이름·종류·설명과 저장할 수 있는지)은 `term_help.ts`(설명 글은 `help_live.ts`가 DB에서 읽어 두고 `help_texts.ts`가 주종과 키로 답한다), 와인의 이름과 산지에서 산지 스타일과 품종을 읽는 규칙은 `wine_label.ts`가 답하고, 파일 자체는 `files.ts`만 연다. 앱은 `dictionary_views.dart`(감각 표현만), 도구는 `tools/catalog/dictionary/project.py`로 읽는다. `catalog_taxonomy`의 감각어와 산지 행은 이 트리에서, 나머지 행은 DB 용어표 계약(`config/catalog/enrichment_taxonomy_v2.json`)에서 만든다.
- 판매처, 재고, 구매 링크는 저장하지 않는다. 술의 가격은 가격대를 가르는 참고 값만 둔다. 모든 기록은 catalog 상품 하나를 가리킨다. Flutter는 published projection과 RPC만 사용한다.

### 수집·정규화 파이프라인 (`tools/catalog`, `manual-import/fill-work`)

수집기 → 출처가 연결된 작업 DB → 정규화·채움·검증 → 검수한 변경분 → Supabase 순서다. 수집기는 재시작 가능한 checkpoint를 쓰고 DB 반영과 분리한다.

- `dictionary/`: 사전 보기와 `catalog_taxonomy` 투영. `enrichment/`: 분류·원료·공정 배정과 `catalog_taxonomy` 생성. `sensory/`: 감각 note 추출, 수치 채움, 스타일 표 계산. `field_rules/`: 상품 필드 규칙 검사와 표기 정리. `normalization/`: 감각 사전 도구. `backup_local_db.sh`: 작업 DB 백업.
- 수집값은 확인된 기존 값을 덮어쓰지 않고 빈 값만 보완한다. 배열은 근거 있는 합집합을 쓰며 충돌은 따로 남긴다. 추정 보완은 출처와 낮은 확신을 남긴다.
- 수집한 자료와 그 근거는 보존한다. 한 작업은 `manual-import/fill-work/collect/YYYY-MM-DD_slug` 폴더 하나에 둔다.
- 로컬 작업 완료는 Supabase 반영을 뜻하지 않는다. 원격 반영은 별도 요청으로만 한다.

### 기록 읽기와 그 위의 세 기능 (`supabase/functions/_shared`)

기록 하나를 읽는 일(`record_reading/`)과 그것을 쓰는 두 기능(카드 글 `taste_card/`, 맞는 술 찾기 `taste_fit/`)은 폴더가 나뉘어 있다. 기록 읽기는 둘을 모르고, 카드와 맞는 술 찾기는 서로 가져다 쓰지 않는다(`_tests/folder_boundaries_test.ts`가 막는다). 맞는 술 찾기는 저장된 카드를 읽지 않고 답과 지금의 카탈로그에서 매번 다시 읽는다. 위스키 기록이 있는 회원의 위스키는 맛 수치가 아니라 병의 사실(종류, 연기 향, 숙성한 통, 도수, 숙성 연수, 증류소, 버번의 곡물 배합)이 그 회원이 기록한 병들과 얼마나 닮았는지로 판정한다(`taste_fit/likeness/`, 조정하는 숫자는 `numbers.ts` 한 곳). 다른 주종과 위스키 기록이 없는 회원의 위스키는 맛 수치와 향으로 판정한다(`badge_for_bottle.ts`).

카드는 기록 하나를 받아 술결 카드 한 장을 내놓는다. 단계는 기록 읽기, 근거 찾기, 결과 선정, 글쓰기 넷이다. 기록 읽기(`record_reading/read_record.ts`)는 답을 읽어 해석 결과를 만들고(`record_reading/answers.ts`) 술을 조회해 술의 사실을 만들며(`record_reading/bottle.ts`), 판단은 하지 않는다. 해석은 술을 보지 않고 조회는 답을 보지 않는다. 근거 찾기(`evidence/`)는 술의 정체를 주종 사전의 원인 요인(품종, 산지 스타일, 라벨 단어, 제법·캐스크, 생산자, 세부 주종)과 도수로 세우되 그 주종의 병이 다 가진 제법은 원인으로 치지 않고(`identity.ts`), 답마다 그렇게 느낀 이유가 될 근거를 내놓으며 원인끼리 엇갈리면 양쪽을 함께 남기고, 사전의 관계(캐스크 조합, 블렌드 품종 등) 가운데 이 병이 해당하는 것을 근거에 붙인다(`evidence.ts`). 감각끼리 표(`perception.ts`)는 다르게 느낀 이유를 찾고, 본인의 다른 답이나 도수가 받쳐 줄 때는 설명에도 붙는다. 고르지도 쓰지도 않는다. 결과 선정과 글쓰기는 아직 예전 낱말(반응, 상품 사실 목록)로 쓰여 있어 `facts/old_vocabulary.ts`가 준비 결과를 그 낱말로 건네고, 카드는 아직 근거 찾기의 결과를 읽지 않는다.

익명 첫 기록과 인증 반복 기록은 같은 서버 orchestration(`orchestrator.ts`)과 순수 결정론 엔진을 쓴다. 전환과 owner 조회는 저장된 snapshot을 재계산하지 않는다.

```text
anonymous completion ─┐
                      ├─> service/orchestrator.ts (questionnaire 검증, catalog 한 번 읽기)
authenticated record ─┘
                              v
                   record_reading/record/record_builder.ts -> SensoryRecord (정규화한 답변 + 상품)
                              v
                   record_reading/read_record.ts (해석 결과 + 술의 사실)
                   -> evidence/evidence.ts (답마다 사전에서 찾은 원인)
                   -> selection/selection.ts (답 하나에 원인 하나)
                              v
                   writing/reasons · tags (두 이유 칸 · 태그와 한 줄 요약)
                   nickname/ (별명, 답에서 바로 고름)
                   -> writing/card_text.ts (한 장으로 모음)
                              v
                   service/repository.ts -> taste_cards (idempotent) / 익명 전환
                              v
                   Flutter TasteCard renderer
```

- 입력은 설문 답변과 상품 하나뿐이다. 과거 기록과 메모는 카드에 쓰지 않는다. 엔진은 Supabase, Flutter, HTTP, clock, random, filesystem을 모르는 순수 함수다. Dart와 TypeScript에 규칙을 중복 구현하지 않는다. runtime에서 LLM을 호출하지 않으며 제품명별 분기도 두지 않는다.
- 카탈로그가 더 이상 내주지 않는 상품(검색 뒤 비공개된 경우)은 카드를 쓰지 않고 거절한다. timeout과 read failure는 근거가 아니며, 카탈로그가 이 상태이면 final 대신 재시도 가능한 상태로 남긴다.
- 카드의 두 이유 칸은 기록 읽기 → `evidence` → `selection`이 고른 이유를 `writing/reasons.ts`가 쓰고(맛·향·잔 안의 관계·원인 이름·낱말·밑줄은 `writing/reason_*.ts`로 나뉜다), 태그와 한 줄 요약은 `writing/tags.ts`가 쓴다. 감각·종류·향을 부르는 낱말은 `writing/words.ts`가 소유하고 조사는 `_shared/korean.ts`가 붙인다. 별명은 답에서 `nickname/`이 고른다. `card_text.ts`가 이들을 한 장으로 모은다.
- 공개 카드는 계약(`contracts/openapi.yaml`)의 `TasteCard` 하나이며, 서버는 생성된 타입을 `service/types.ts`에서 이름 붙여 쓰고 저장된 카드는 `service/serialization.ts`가 검증한다. Flutter는 생성된 `fromJson`으로 읽고 `taste_card_wire.dart`가 화면의 view data로 옮긴다. 기록(private snapshot)은 Flutter에 노출하지 않는다.
- 기록 완료 시 당시 카드를 다시 쓸 수 있는 snapshot(그날의 답과 술의 값)을 기록에 연결한다. 이후 기록·catalog·rule이 바뀌어도 과거 카드를 자동 재계산해 덮어쓰지 않는다.

## 핵심 흐름

### 공통 술결 완료와 술결 카드

1. 비로그인 첫 사용자와 로그인 이후 반복 사용자는 각각의 local draft에서 하나의 `술결 남기기` 흐름을 시작한다.
2. 같은 흐름 안에서 catalog 검색으로 술을 필수 확정한다.
3. 이름 검색은 검수된 published catalog projection을 사용한다. 결과가 없으면 다른 이름으로 다시 찾는다.
4. 카드와 기록은 catalog 대표 이미지를, 없으면 주종별 기본 이미지를 쓴다.
5. 질문 답변(질문 key와 고른 선지 key)을 draft에 보존한다. 자동 상세 질문은 최대 한 개다.
6. 선택 개인 메모는 분석에 쓰일 수 있음을 입력 전에 고지한다. versioned deterministic rule이 하나의 의미로 명확하게 해석한 내용만 근거로 쓰고, 모호한 내용은 원문으로만 보존한다. 메모 원문이나 해석 결과를 다음 기록 입력 화면에 다시 보이지 않는다.
7. 서버가 답변을 정규화하고 catalog 상품과 함께 카드 사실을 읽은 뒤, 공개 view `product -> bite(별명·핵심 요약·가이드) -> positive -> burden -> balanced`를 쓴다. Flutter는 고정 chrome인 bridge와 actions를 더해 `product -> 좋았던 맛의 정체 -> 아쉬웠던 맛의 정체 -> 편안하게 다가왔던 이유 -> actions` 순서로 표시한다(빈 섹션은 생략).
8. 근거가 부족하면 일반 문구로 채우지 않고 해당 섹션을 비운다. 잘 맞은 답이 없으면 왜 잘 맞았을까요 섹션은 없다.
9. 카드는 이번 기록의 답변과 그 술의 확인된 정보만 사용한다. 기록 수 자체는 깊이나 확신도를 올리지 않는다.

### 술결 카드 조회 경계

과거 카드 조회는 최신 rule로 재생성하지 않고 `taste_cards`에 저장된 rendered content를 읽는다. 카드 생성 시도는 `taste_card_generation_attempts`가 기록하고, 익명 결과는 30일 뒤 삭제된다.

### 저장 전환

1. 결과의 `내 술결 저장하기`가 save intent를 만든다.
2. Kakao, Apple, Google 중 하나로 인증한다.
3. 미완료 profile은 `닉네임 -> 생년월일 -> 성별`을 한 화면에 하나씩 답하고 `약관 동의` 창에 동의해, 마지막에 한 번에 저장한다(`가입 확인`).
4. `가입 확인`은 생년월일로 연령 기준을 검증해 비공개 저장하고, 만 19세 자가 확인과 문서 버전별 약관·개인정보·선택 마케팅 동의를 `complete-profile`에 멱등적으로 저장한다.
5. 검증된 Auth provider와 계정 상태는 서버가 판별하고 client 선언을 신뢰하지 않는다. 현재 문서 버전의 동의를 이미 완료한 계정은 status 조회 후 가입 확인을 건너뛴다.
6. 임시 `anonymousSessionId`, `resultId`, `conversionToken`으로 첫 결과를 계정에 한 번만 전환한다.
7. 결과 화면으로 돌아와 저장 완료 상태를 보여주고 내 술결과 내 취향으로 연결한다.

### 탈퇴와 삭제

탈퇴 요청 즉시 계정, 기록과 개인화 데이터의 일반 접근을 차단한다. 7일 안에는 복구할 수 있고, 만료 후 service-role purge(`account-retention-purge`)가 계정, 소셜 연결, 기록, 사진, 답변, 자유 입력, 결과와 snapshot을 영구 삭제한다. 클라이언트는 purge 권한을 갖지 않는다.

## 계약 우선순위

1. `docs/PRD.md`와 `docs/ADR.md`: 제품 정의, 범위와 결정
2. `docs/specs/TASTE_CARD_RECORD_SCENARIOS.md`: 술결 카드 공개 문안과 인사이트 품질 기준
3. `docs/specs/FRONTEND_DATA_CONTRACT.md`: 화면 상태 계약
4. `docs/specs/SHARED_API_DTO_CONTRACT.md`와 Flutter/TypeScript DTO: 공유 request/response wire
5. `docs/specs/ALCOHOL_CATALOG_DATA_CONTRACT.md`, `docs/DATABASE.md`와 migration SQL: repository/serving 경계, 물리 schema, RLS와 보존 정책
6. 코드와 test fixture: 실행 가능한 계약

계층 사이에 충돌이 있으면 한쪽을 임의 정본으로 선언하지 않고 차이를 기록해 해당 결정을 다시 확인한다.

## 검증 계층

- Flutter model/widget tests (`test/`): entry, onboarding, profile setup, navigation, record draft, 공통 frontend 상태와 공통 컴포넌트
- Responsive widget matrix: 모든 `AppRoute`를 320px 휴대폰, Galaxy S26, iPhone 17과 1440px web viewport에서 렌더링하고 큰 글자·keyboard inset을 검증한다.
- Security tests: auth/profile gate, anonymous conversion redaction, RLS·Storage 접근 거부, retention purge, shared DTO 계약
- Deno tests (`supabase/functions/_tests`): Edge Function 계약, endpoint 동작, 카드 엔진, observability redaction
- Python tests (`tools/catalog/tests`, 공통 fixture는 `tests/fixtures/`): 수집·정규화·감각 사전·검증 도구
- Integration tests: Flutter와 backend 계약을 연결한 첫 경험, 저장 전환, 공유, 탈퇴 핵심 흐름
