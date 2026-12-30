# Soolgyul Database

이 문서는 현재 schema의 역할만 적는다. 이력은 `supabase/migrations/`가, 원격 적용 여부는 Supabase migration list가 답한다.

## 정본

- 물리 schema와 그 이력은 `supabase/migrations/`의 timestamped migration이 소유한다.
- 앱이 읽는 catalog는 Supabase serving table이 소유한다.
- 카탈로그 편집·검수의 정본은 `manual-import/fill-work/rows.sqlite3`다. 구조는 `tools/catalog/manage`와 `tools/catalog/evidence_store.py`가 정의한다. 로컬 작업 DB에는 회원 정보를 넣지 않는다.
- Supabase는 production 프로젝트와 그 안의 persistent branch `develop` 두 환경이다. migration과 함수는 `develop`에서 먼저 검증한 뒤 production에 적용한다.
- Alcohol Catalog의 repository/serving 경계와 최소 serving 논리 계약은 [`specs/ALCOHOL_CATALOG_DATA_CONTRACT.md`](specs/ALCOHOL_CATALOG_DATA_CONTRACT.md)가 소유한다.
- 술결 카드의 의미와 lifecycle은 versioned engine code가 소유한다. [`TASTE_CARD_RECORD_SCENARIOS`](specs/TASTE_CARD_RECORD_SCENARIOS.md)는 카드 문안과 품질을 검수할 뿐 migration을 승인하지 않는다.
- 이 문서를 고쳐도 migration, import, table drop, 원격 적용은 일어나지 않는다.

## 로컬 카탈로그

| 테이블·뷰 | 역할 |
|---|---|
| `item`, `producer`, `tasting`, `products`, `components` | 상품과 출시분, 생산자, 병별 감각. 기존 조회 형식과 배합·원료·공정은 읽기 전용 뷰로 제공한다. |
| `dictionary`, `dictionary_terms`, `reference` | 검증에 쓰는 사전 판본과 용어, 개발 환경의 분류·도움말·사진 경로·식별 정보 |
| `document`, `record`, `processing` | 허용된 조사 근거와 관찰, 재해석 결과 |
| `archive_source`, `archive_content`, `archive_position` | 과거 자료의 출처별 경로, 중복을 제거한 내용, 명시된 상품 ID로 찾는 행 위치. 현행 상품이나 반영 승인의 근거로 자동 채택하지 않는다. |
| `catalog_meta`, `imported` | 이관 기준과 원자료 식별 |
| `inspection`, `field_work`, `assignment`, `claim`, `blocked`, `available` | 상품별 조사 범위·보류 사유와 항목별 상태, 중복 배정 방지와 조사 가능 항목 조회 |
| `finding`, `review`, `term_review`, `event` | 판독 후보, 상품 및 사전 검수와 판단 이력 |
| `delivery`, `incoming` | 승인된 변경분과 개발 반영 결과, 개발 환경에서 달라진 상품 |

## 테이블 역할

| Table | 책임 | 보존·접근 핵심 |
|---|---|---|
| `users` | `auth.users`와 1:1인 제품 계정·프로필 | 닉네임(마지막으로 바꾼 때 포함, 가입 때 이름은 바꾼 것으로 치지 않는다)·성인 확인·생년월일·계정 상태·프로필 사진의 자리(`photo_path`, 없으면 비어 있다). 활성 owner 조회와 RPC-only 수정 |
| `user_consents` | 약관·개인정보·마케팅 정책 version별 동의/철회 이력 | 기존 동의를 덮어쓰지 않는 append-only 이력 |
| `user_drink_interests` | 사용자와 관심 주종(`alcohol_categories.interest_key`)의 다대다 관계 | FK, 사용자당 1~5개, owner read와 RPC-only mutation |
| `user_saved_drinks` | 회원이 궁합 화면에서 저장한 상품과 그때 보인 판정 뱃지 | `(user_id, alcohol_item_id)` PK, 앱은 테이블을 읽지 않고 저장 여부는 `soolgyul_is_my_drink_saved`, 저장은 `save-drink` 함수가 그때의 판정을 붙여 `soolgyul_save_drink_for`(service-only)로, 해제는 `soolgyul_unsave_my_drink`, 목록은 `taste-fit` 함수가 service role로 부르는 `soolgyul_get_saved_drinks_for`(주종 하나 또는 전부), 계정·상품 삭제 cascade |
| `user_fit_judgments` | 회원이 카메라·앨범 사진으로 판정할 때 찾은 상품 목록(술병·메뉴판·앨범), 최근 50개 | `id` PK(앱이 판정을 시작할 때 만든 id), client 직접 읽기·쓰기 없음. 넣기는 `label-find`·`photo-drinks`·`fit-list` 함수가 service role로 부르는 `soolgyul_add_to_fit_list_for`(보이는 술만 넣고, 보이지 않는 술을 찾았는지 `left_out`, 바뀔 때마다 `revision`을 올린다), 판정 하나 읽기는 `soolgyul_get_fit_list_for`, 목록은 `soolgyul_get_my_fit_judgments`(보이는 술이 없는 판정은 빼고), 지우기는 `soolgyul_delete_my_fit_judgments`(고른 것)·`soolgyul_clear_my_fit_judgments`, 계정 삭제 cascade |
| `user_saved_terms` | 회원이 풀이 말풍선에서 저장한 용어의 사전 키(`aroma:cherry`) | `(user_id, term_key)` PK, table은 service-only이고 `saved-terms` 함수가 사전에 있는 키만 쓴다. 이름·주종은 사전에서, 풀이는 `dictionary_help`에서 읽고 저장하지 않는다. 계정 삭제 cascade |
| `web_signup_records` | 가입 전 만든 웹 카드를 계정에 저장한 유입 근거 | `drink_record_id` PK와 메타 웹 분류 여부만 보관. 기록 삭제 시 cascade, client 접근 없음 |
| `apple_ads_attributions` | 회원의 아이폰 설치를 어느 Apple Ads 광고가 데려왔는지 Apple이 답한 것 | `user_id` PK(회원마다 한 줄), 광고가 데려왔는지 `attributed`와 Apple의 캠페인·광고 그룹·키워드·광고 id, 클릭·조회 구분, 나라, 노출 자리. 광고가 아닌 설치도 `attributed = false`로 남는다. 토큰은 남기지 않는다. `apple-ads-attribution` 함수만 service role로 쓰고 client 읽기·쓰기 없음, 계정 삭제 cascade |
| `user_push_devices` | 알림을 켠 기기의 알림 주소(FCM token)와 기기 종류 | token PK, 기기 하나는 한 계정에만 속하고 회원당 최근 10대, client는 등록·삭제 RPC만 쓰고 table은 service-only, 계정 삭제 cascade |
| `catalog_search_signals` | 검색에서 같은 급의 결과 중 앞에 올 상품 | `known`은 손으로 고른 알려진 상품, `staple`은 그중 브랜드의 기본 병, `picks`는 최근 90일에 그 상품을 고르거나 궁합을 열거나 기록한 회원 수(밤마다 `soolgyul_refresh_catalog_search_picks`가 다시 센다). service-only, 상품 삭제 cascade |
| `home_lineups` | 홈의 인기 술 카드(주종마다 하나, 그 주종의 가격대별 인기 술) | `lineup_key` PK, 주종, 카드에 쓰는 한 줄 `note`, 순서, 노출 여부 `is_shown`. 카드의 술은 그 주종의 `price_band_drinks`다. service-only이고 카드는 로그인한 회원이 `soolgyul_get_home_lineups`로 받고(공개 상품이 있는 노출 목록만, 병 수와 앞쪽 사진 세 장), `taste-fit` 함수가 `soolgyul_get_home_lineup_for`로 술과 각 술의 가격대를 읽어 회원별 판정을 붙인다 |
| `price_band_drinks` | 주종·가격대별 인기 술 목록(웹 방문자 결과 화면의 순위와 홈 인기 술 카드가 쓴다) | `alcohol_item_id` PK(한 병은 한 가격대에만), 가격대 키 `band_key`, 목록 안 순서. 가격대 이름과 묶음은 `taste-fit` 함수가 정한다. service-only이고 `taste-fit` 함수가 `soolgyul_get_price_band_drinks`로 주종의 공개 상품만 읽어 방문자의 기록 하나로 판정한다. 상품 삭제 시 cascade |
| `user_friends` | 친구인 두 회원 | 한 쌍에 한 줄(작은 id가 앞). 친구 요청을 받아들이거나 한 병 공유 링크를 열면 `soolgyul_befriend`가 만든다(둘 사이의 요청은 함께 지운다). 목록은 `friends` 함수가 `soolgyul_friends_of`로 읽는다(활성 계정만). service-only, 계정 삭제 cascade |
| `user_friend_requests` | 친구 요청: 보낸 이가 받는 이에게 | 방향마다 한 줄. 받는 쪽이 받으면 친구가 되고 줄이 지워진다. 거절·취소·친구 끊기도 줄을 지운다. 서로 먼저 요청했으면 두 번째 요청이 곧바로 친구를 만든다. service-only, 계정 삭제 cascade |
| `user_notices` | 회원의 알림함: 친구 요청·새 친구 알림 한 건이 한 줄 | 받는 회원, 종류(`friend_request`·`friend_made`), 상대 회원, 읽은 때. 요청은 보낸 이마다 한 줄. 요청 줄은 거절·취소하거나 둘이 친구가 되면(받기, 맞요청, 공유 링크) 지워진다. 회원은 알림 한 줄을 직접 지울 수 있다. 친구 끊기는 아무것도 지우지 않는다. 상대나 받는 회원이 지워지면 cascade. service-only |
| `bottle_shares` | 회원이 링크로 보낸 술 한 병: 짧은 표, 병, (있으면) 보낸 이의 기록, 한 줄 | 표는 끝나지 않고 보낸 이에게 매인다. 같은 병·기록·한 줄은 같은 링크다. `soolgyul_create_bottle_share`가 만들고 `soolgyul_bottle_share_of`가 읽으며 `soolgyul_accept_bottle_share`가 받는 순간 친구를 맺는다. service-only, 계정 삭제 cascade |
| `drink_record_reactions` | 쓰지 않는다(찜을 없앴다). 나중에 지울 수 있다 | `(기록, 회원)` PK. 기록·계정 삭제 cascade, service-only |
| `note_reactions` | 회원이 친구 노트에 누른 가벼운 반응(건배·맛있겠다·나도 마셔봤어·같이 마시자) | `(기록, 회원, 종류)` PK, 같은 종류를 다시 누르면 지운다. 한 회원이 여러 종류를 누를 수 있다. 기록·계정 삭제 cascade, service-only |
| `user_favorite_records` | 회원의 아끼는 술: 본인 기록 가운데 골라 올린 목록 | `(회원, 기록)` PK, 한 기록에 한 줄. 본인 기록이 아니면 함수가 거절한다. 기록·회원 삭제 cascade, service-only |
| `catalog_unlisted_terms` | 카탈로그가 다루지 않는 술을 가리키는 낱말과 그 종류 | 공백·부호 없는 소문자 낱말 PK. 종류 `mass_market`은 일부러 다루지 않는 대중 막걸리·청주·매실주, `not_listed`는 다루는 주종인데 아직 카탈로그에 없는 알려진 술이다. service-only |
| `catalog_search_other_names` | 카탈로그 이름에 없는, 사람들이 부르는 이름과 그 뜻 | 별명("와턱"), 달리 읽은 이름("겟케이칸"), 시장 표기("빌라엠"). 검색은 질의 전체나 낱말이 이 이름이면 뜻으로 바꿔 찾는다. service-only |
| `catalog_label_words` | 라벨 사진이 읽은 낱말로 상품을 찾는 이름 낱말 색인(materialized view) | 공개 상품의 한글·영문 이름 낱말과 붙여 쓴 두 낱말마다 그 낱말을 가진 상품 id와 드문 정도. 밤마다 `soolgyul_refresh_label_words`가 다시 만든다. client 읽기 없음, `soolgyul_search_alcohol_catalog_by_label_words`만 읽는다(`label-find` 함수가 service role로 `soolgyul_find_label_word_drinks`를 부른다) |
| `catalog_label_name_rarity` | 상품마다 그 이름 낱말들의 드문 정도를 미리 적어 둔 것(materialized view) | 공개 상품 id와 `{낱말: 드문 정도}`. 낱말 검색이 답할 때마다 다시 세지 않도록 `catalog_label_words`와 함께 밤마다 `soolgyul_refresh_label_words`가 다시 만든다. client 읽기 없음, `soolgyul_search_alcohol_catalog_by_label_words`만 읽는다 |
| `catalog_kind_spreads` | 카드 엔진이 읽는 주종별 집계 한 줄 | 공개 상품을 주종별로 센 값(수치 분포, 도수 분포, 품종·산지·제법마다 몇 병인지와 그 병들의 수치·향 분포)을 통째로 담는다. 밤마다 저장소의 집계 작업이 `soolgyul_kind_spreads_bottles`로 상품을 읽고 `soolgyul_store_kind_spreads`로 바꿔 넣는다. 두 함수는 작업 전용 비밀값이 있어야 열리고, 병 수가 절반 아래로 준 집계는 받지 않는다. table은 service-only이고 카드·궁합 함수가 읽는다 |
| `admin_user_roles` | 별도 관리자 웹의 backend-owned 권한 grant | 계정당 `editor` 또는 `admin` 하나, client는 `soolgyul_admin_get_my_role`로 본인 role만 받고 테이블을 읽거나 바꾸지 않는다 |
| `editorial_articles` | 탐색·보관함에서 쓰는 게시글(사진 갤러리 + 줄바꿈 있는 일반 글) | 본문, `instagram_url`(있으면 글 머리글의 인스타그램 버튼이 여는 주소), draft/published/withdrawn 상태. 피드는 공개 시각 최신순. client는 테이블을 읽지 않고 `soolgyul_get_published_posts`와 관리자 RPC로만 다룬다 |
| `editorial_article_media_assets` | 게시글 소유 사진 | `sort_order`가 갤러리 순서이고 맨 앞 사진이 표지, Storage 경로 |
| `editorial_article_interests` | 게시글이 다루는 관심 주종 | `(article_id, interest_key)` PK, `alcohol_categories.interest_key` FK. 줄이 없는 글은 특정 주종과 무관한 글 |
| `site_posts` | soolgyul.com 공지사항·자주 묻는 질문 글(관리자 웹에서 작성) | `kind` notice/faq, 제목·줄바꿈 있는 본문, FAQ 순서 `sort_order`, draft/published/withdrawn. 발행본은 소개 사이트가 publishable key로 읽는다. 관리자 웹은 `soolgyul_admin_*_site_post*` RPC로만 쓰며 editor는 초안만 쓰고 admin이 발행·삭제 |
| `app_gates` | 플랫폼별(ios·android·web) 앱 출입 조건 | 이 버전 미만이면 업데이트 안내(`minimum_version`), 값이 있으면 점검 안내(`maintenance_message`). 지금 앱은 판정 RPC의 답만 받고, 스토어의 1.0 앱만 table을 직접 읽는다. ios·android의 `minimum_version`은 매시간 작업이 스토어에 나가 있는 버전으로 올린다(내리지 않음). 그 밖에 바꾸는 것은 SQL로만 |
| `alcohol_categories` | primary 주종 정본 | 활성 row는 public read, service-managed write. `interest_key`는 그 주종을 사용자 관심 주종으로 내보이는 unique 키이며 모든 주종이 가진다 |
| `producers` | 생산자(와이너리·증류소·양조장·브랜드) | `producer_key` unique, 한글·영문 이름, 라벨에 찍힌 원어 이름 `name_native`(사케는 일본어), 다른 브랜드 이름 `other_names`, 이름들을 접은 검색 generated column |
| `producer_styles` | 생산자의 하우스 스타일(주종별 한 줄) | 카드에 쓰는 이름, 맛 단계·향·소개 등 사전 생산자 항목을 `style`에 담고, 조사한 날 `researched_at`(못 찾은 것과 안 본 것을 가른다). `making`은 생산자가 그 주종의 모든 병(`all`) 또는 한 종류의 모든 병을 만드는 방식(사전 양조 키와 비율·기간)이며, 병이 같은 묶음(숙성 용기, 오크 종류 등)의 양조를 밝히지 않았으면 병을 읽을 때 물려받는다. 생산자 행은 스타일이 있으면 지워지지 않는다. service-only이고 카드·궁합 함수가 병과 함께 읽는다. `producer_style_spreads` view는 주종·축마다 높음·낮음 생산자 수를 센다 |
| `dictionary_help` | 사전 용어의 도움말 글(주종별 하나) | `(drink, term_type, term_key)` PK. `drink`는 주종 또는 모든 술의 감각 표현인 `all`이고, 같은 용어면 주종 행을 먼저 쓴다. `shown`을 끄면 그 글은 보이지 않는다. service-only이고 말풍선·병 정보·나의 용어 사전을 답하는 함수가 `dictionary_help_shown` view로 보이는 글을 한 번에 읽어 몇 분씩 둔다. 카드 문장은 이 글을 읽지 않는다 |
| `catalog_taxonomy` | 검색·검증이 쓰는 분류 뼈대(산지 트리, 종류·원료·공정·숙성 키, 감각 태그 키) | `(term_type, term_key)` 정본. 아래 "분류 어휘" 절 참조 |
| `alcohol_items` | 기록·검색의 단일 상품 단위. 도수나 연산이 제품 라인을 구분할 때만 별도 상품으로 둔다. 와인은 빈티지 없는 와인 줄이 단위이고, 빈티지 줄은 `wine_item_id`로 와인 줄을 가리키며 `publish_status = vintage`라 공개 읽기에서 빠진다 | 이름, category FK, `producer_id`, style, 재료·공정 key 배열, 와인 품종 배열(`grape_variety_keys`), 국가 코드, 산지 `region_key`, 도수 단일값 또는 범위(`abv_percent` 또는 `abv_min_percent`·`abv_max_percent`), 확인 전 판정에서 제외할 도수(`abv_needs_review`)와 그 밖의 항목(`fit_review_fields`), vintage_year, age_statement_years, 공개 여부 `publish_status`, 라벨에 찍힌 다른 이름 `other_names`, 양조 키별 비율·기간 `making_amounts`, 품종 비율 `grape_shares`, 사케 정미율 `rice_polishing_percent`, 적정 온도 범위, 가격대용 참고 가격과 연도(기존 추정 가격과 연도는 `legacy_price_estimate`에 보존하고 실제 가격 조회에서 제외한다), 국내 판매 확인 여부 `korea_sale_seen`, 검색 접기 generated column |
| `catalog_data.products`, `catalog_data.releases` | 비공개 상품·빈티지 조회 뷰 | 기존 상품 ID를 유지하고 부모·연도·생산자·스타일의 비교 가능 여부를 분리한다 |
| `catalog_data.components`, `catalog_data.observed_levels` | 품종·원료·공정과 병별 감각 수치 조회 뷰 | 원래 순서와 미연결 비율을 보존한다. 감각 수치는 직접 확인한 값만 사용한다 |
| `catalog_data.grape_names`, `catalog_data.grape_uses`, `catalog_data.visible_grapes` | 품종 이름과 병별 표시 근거 | 로컬에서 확인한 이름을 조회한다. 상품과 범위가 일치하는 연결만 검색·상세에 쓰고 배합과 풍미 계산에서는 제외한다 |
| `catalog_data.receipts` | 개발용 적재 도구가 실제로 반영한 항목과 수정 시각 | 근거와 변경분의 해시 및 상품 ID로 대조한다. 앱에서 접근할 수 없다 |
| `wine_vintage_links` | 생산자 표기가 달라도 같은 와인으로 확인한 개별 빈티지와 대표 상품 | 양쪽 상품 식별값·연도·생산자·스타일·이름이 검수 때와 같을 때만 유효하다. 서비스에서만 읽는다 |
| `catalog_media_assets` | 상품당 하나의 이미지 | `alcohol_item_id` unique, `media_path`로 Storage 파일 연결 |
| `catalog_photo_vectors` | 상품 사진을 사진 모델이 읽은 값(상품당 한 줄) | `alcohol_item_id` PK, 값을 만든 사진의 `media_path`, 읽은 모델 `model_key`, 숫자 768개 `photo_vector`(색인 없이 전부 비교). 라벨 카메라가 보낸 병 사진의 값과 가장 가까운 공개 상품을 `soolgyul_find_alike_photo_drinks`가 `Drink`로 준다(`label-find`가 service role로 부른다). client 읽기·쓰기 없음 |
| `scan_photos` | 보관에 동의한 술병·메뉴판·앨범 스캔의 압축 사진 경로, 출처, 시각, 동의 문구 버전, 읽은 글자, 인식 결과와 모델 | 계정·판정 연결 없음. 서버가 활성 회원과 동의를 확인하고 사진별로 한 번만 저장한다. 클라이언트 접근 없이 90일 후 사진과 함께 삭제한다. |
| `label_reads` | 라벨 검색이 찾지 못한 병을 모델이 읽은 것: 읽은 답, 폰이 읽은 글자, 비공개 버킷 `label-reads/`의 사진 경로, 상태(`temporary`·`matched`·`preparing`·`done`·`dismissed`), 임시 상품이면 그 `alcohol_item_id` | 계정 연결 없음. 쓰기는 `label-find`가 service role로 부르는 `soolgyul_keep_label_read`만: 모델이 확실하게 읽은 네 주종의 술은 같은 이름의 공개 상품이 없으면 공개 상품으로 바로 만들고(임시 상품 = `temporary` 행이 가리키는 상품), 아니면 `preparing`으로 둔다. 사진은 정리(`done`·`dismissed`)되거나 90일이 지나면 `account-retention-purge`가 지운다. client 읽기·쓰기 없음 |
| `alcohol_tasting_profiles` | 상품별 하나의 선택적 운영 감각 프로필 | 아래 "감각 프로필" 절 참조 |
| `drink_records` | 비로그인/회원 술 기록. 답한 질문지 버전 이름, 카탈로그 상품 ID, 친구에게 보이는지(`is_public`, 기본은 보임) | 앱은 테이블을 읽지 않고 `soolgyul_get_my_record_summary`·`soolgyul_get_my_drink_history`로 받는다. 쓰기는 service RPC. 회원이 지우면 익명 보존 후 원본 삭제, 계정 purge 대상. 새 기록은 친구에게 보이게 시작하고, 회원이 저장 뒤 기록마다 나만 보기로 바꿀 수 있다. |
| `tasting_notes` | 회원이 기록에 직접 적는 것: 한 줄 메모, 와인의 빈티지(없으면 NV), 구입 가격과 구매처, 외관(색, 점성·탁도), 음용 방식, 별점, 함께 마신 음식, 맛과 여운에서 느낀 향(질문지의 향 키, 고른 순서). 맛·여운의 향은 카드 생성 요청과 함께 와서 첫 노트에 들어가고 카드·맞는 술 판정은 읽지 않는다 | 기록당 하나, 적은 것이 있을 때만 행이 있다. 앱은 테이블을 읽지 않는다: 읽기는 RPC 하나, 쓰기는 준 칸만 바꾸고 저장된 노트를 돌려주는 RPC 하나. 기록 삭제 시 cascade, 익명 보존에는 가격만 옮긴다 |
| `drink_record_answers` | 질문(`sensory_<구간>`)별로 고른 선지 key | client 읽기 없음, 주인에게는 service 함수가 돌려준다. 회원이 답을 고치면 통째로 바뀌고 카드도 같은 자리에서 다시 쓰인다. parent 삭제 시 cascade |
| `taste_cards` | 술결 카드 결과와 내부 해석 근거 | 기록당 하나. 공개 rendered snapshot과 private semantic snapshot을 한 행에 둔다 |
| `taste_card_generation_attempts` | 카드 생성 시도와 재시도 | principal별 idempotency key. 비회원 시도는 trigger가 세션당 24시간 10회, 주소당 24시간 5회, 전체 시간당 1000회로 막는다. 비회원 카드에는 기기별로 웹에서 처음 앱 열기 버튼을 누른 시각과 앱이 링크를 처음 받은 시각, 전체 카드를 처음 표시한 시각을 남긴다. 비회원 시도에는 웹 요청 여부와 방문 시 전달된 광고 출처·매체·캠페인·소재를 남긴다. 웹 순위 실험은 첫 노출과 검색 제공 여부, 검색 열기, 한 병의 분석 결과, 재검색과 안내 버튼 클릭을 카드별로 남긴다. 30일 뒤 삭제 |
| `support_inquiries` | 비공개 문의 내용·이메일·첨부 경로·답변 완료 시각 | 접수 UUID로 재시도 처리. 관리자 웹은 `admin` role만 `soolgyul_admin_*_support_inquir*` RPC로 읽고 답변 완료를 표시한다. 답변 6개월 뒤 `account-retention-purge`가 첨부 파일을 지우고 행을 `closed_support_inquiries`로 옮기며, 어느 문의에도 없는 첨부 파일은 올린 지 24시간 뒤 지운다 |
| `closed_support_inquiries` | 답변 6개월이 지난 문의의 유형과 내용 | 주인·이메일·첨부·날짜 없이 보존하는 익명 기록. client 읽기 없음 |
| `admin_access_logs` | 관리자가 문의를 읽거나 답변 상태를 바꾼 기록 (누가·언제·어디서·어느 문의) | 문의 RPC만 쓰고 client 읽기 없음. 2년 보관 뒤 삭제 |
| `marketing_pushes` | 관리자가 보낸 마케팅 알림 기록 (누가·언제·제목과 내용·보낸 기기 수와 전달된 수) | 관리자 웹이 정한 id가 PK라 같은 발송은 한 번만 시작됨. 시작·조회는 admin RPC, 대상 기기 조회와 마감은 service 전용, client 읽기 없음 |
| `sign_in_records` | 로그인한 시각·IP 주소·기기 정보 | `auth.sessions` trigger만 쓰고 client 읽기 없음. 3개월 뒤 삭제하며 탈퇴 계정의 행도 그 기간 동안 남는다 |
| `retained_drink_records` | 회원이 지운 카드와 탈퇴 회원의 카드를 주인 없이 보존하는 익명 기록 | 아래 "탈퇴와 7일 보존" 절 참조 |
| `drink_discovery_events` | 검색 선택·빈 검색·라벨 일치/불일치/선택(읽은 글자와 함께)·취향 핏 열람 이벤트 | 쓰기는 `soolgyul_record_discovery_event` RPC만, client 읽기 없음. 회원 행은 13개월 뒤나 계정 purge 때 계정 연결을 끊고 KST 날짜·출생연도 5년 구간·동의한 성별만 남긴다. 비회원 행은 처음부터 계정이 없다 |

### 감각 프로필

`alcohol_tasting_profiles`는 `alcohol_item_id` unique다.

- 세 구간 태그(`aroma_tags`, `palate_tags`, `finish_tags`)를 가진다. 향·맛을 설명한 글은 두지 않는다.
- 1~5 수치 아홉 개는 `sweetness`, `acidity`, `bitterness`, `astringency`, `body`, `carbonation`, `aroma_intensity`, `finish_length`, `finish_character`다.
- 감각 수치에는 해당 병에서 읽은 값만 넣고 `level_sources`에 1을 적는다. 미수집 항목은 NULL이다. `display_level_estimates`에는 상세 화면에만 쓰는 기존 추정값을 보관하며 같은 항목에 수집값이 들어오면 제거한다.
- 알코올감은 별도로 저장하지 않고 `abv_percent`에서 계산한다.
- 공개 여부는 상품의 `publish_status` 하나로 본다.

### 상품 모델

- 주종은 `alcohol_category_id`, 세부 분류는 `style_key`, 생산자는 `producer_id`로 가리킨다. 표시명은 `name_ko`/`name_en`이다.
- 서비스 공개 판정은 상품의 `publish_status` 하나다.
- 릴리스 table은 없다. 연산·edition·batch는 개별 `alcohol_items` 행이다. 와인 빈티지는 와인 줄 아래의 빈티지 줄이다.
- 중복 상품은 참조를 canonical 상품으로 옮기고 행을 삭제하므로 redirect table은 없다.
- 용량·판촉 포장 차이는 같은 상품으로 정리하고 용량은 저장하지 않는다.
- 도수가 실제 판매 라인을 구분하면 도수별 상품을 유지하고 표시명에도 도수 숫자를 남긴다(`화요 17`).
- 생산자 이름 검색은 `producer_id` 연결을 통해 한다.

## 감각 사전과 연결

- [감각 계약](specs/SENSORY_CATALOG.md): 향·향미·질감·피니시의 의미와 상품 경계.
- `catalog/dictionary/senses.json`: 향·질감·여운 용어의 트리, 별칭, 앱에 보이는 대표 표현과 특성. 한 줄 설명은 `dictionary_help`에 있다.
- DB `catalog_taxonomy`: 활성 어휘와 적용 영역. 사용자 표시에는 `metadata.user_visible=true`도 확인한다.
- 해석 특성은 사전 파일에만 있고, 카드 함수는 함께 배포된 사전 사본을 읽는다.
- 상품 연결은 `alcohol_tasting_profiles`의 구간별 태그가 담당한다. 연결이 없는 값은 감각 부재나 0이 아니다.
- 감각 프로필 통합은 같은 상품 안에서만 한다. 구간 없는 태그를 aroma·finish 양쪽에 복제하지 않는다.
- 별도 감각 관리자 table은 만들지 않는다.

## 분류 어휘와 스토리 계약

`catalog_taxonomy`는 DB가 검색과 검증에 쓰는 분류 뼈대만 투영한다. 용어의 정의는 사전 트리(`catalog/dictionary`)가, 도움말 글은 `dictionary_help`가, 배정할 수 있는 키·주종 적용 범위·배타 규칙은 DB 용어표 계약(`config/catalog/enrichment_taxonomy_v2.json`)이, 검수 evidence는 `catalog/dictionary/evidence.json`이 소유한다.

| Column | 계약 |
|---|---|
| `term_type`, `term_key` | composite primary key. type은 `sensory_descriptor`, `ingredient`, `process`, `maturation`, `style`, `region` |
| `label_ko`, `label_en` | 한국어 필수 표시명과 nullable 영문 표시명 |
| `synonyms` | null·빈 값·중복 없는 최대 64개 text 배열 |
| `parent_term_key` | nullable same-type parent. self-parent와 orphan 금지 |
| `applicable_sections` | 해당 term이 허용되는 비어 있지 않은 최대 9개 section 집합 |
| `metadata` | 서비스 표시에 필요한 제한된 확장. raw evidence 저장 금지 |
| `taxonomy_version`, `sort_order`, `is_active` | seed version, 정렬, lifecycle |
| `created_at`, `updated_at` | 생성·수정 시각 |

- `term_key`는 snake_case다.
- table은 RLS를 켜고 anon/authenticated 직접 권한을 주지 않는다.
- trigger가 key 변경을 거부한다. rename은 새 key를 추가하고 기존 key를 지운다. 사전에서 빠진 term은 seed가 지운다. 상품이나 감각 프로필이 아직 쓰는 term은 지울 수 없다(transaction 끝에 확인).
- 감각 태그 배열은 구간별 최대 64개이고 활성 `sensory_descriptor`이면서 해당 `applicable_sections`에 허용된 값만 받는다. 검색용 태그는 이 배열들을 합쳐 조회하며 `flavor_tags`는 없다.
- `ingredient_keys`는 `ingredient`, `production_process_keys`는 `process|maturation`, style key는 `style`, `region_key`는 `region` term을 검증한다.
- `region`은 산지 표다. 나라 행(ISO 두 글자 소문자 key)이 뿌리이고 `parent_term_key`로 위 산지를 잇는다. 단계 수는 주종마다 다르다(와인 나라>광역>세부, 위스키 나라>스코틀랜드>지역, 사케 일본>도도부현, 전통주 한국>시도>시군구). 주종별 사전에 실린 산지만 해당 주종의 상품에 연결한다. 상품은 확인된 가장 세부 행 하나를 가리키고, 카드 서버는 사전에서 같은 트리를 읽어 산지 줄을 만든다. `style` 행은 규정이 다른 종류 안에 두는 종류만 그 종류를 잇는다(포트·셰리·마데이라 → 주정강화 와인, 테네시 위스키 → 버번). 배열은 최대 원소 수와 중복 금지를 DB constraint로 강제한다.
- term 검증 trigger는 신규 row나 해당 배열이 바뀌는 update만 활성 term에 대조한다.
- seed 전체를 운영 DB에 재실행하지 않는다. 최신 상태를 대조한 변경분만 반영한다.
- 상품 이야기 table·view·함수와 `story_topic`은 없다.
- 향·맛·피니시·질감·원료·공정별 table과 generic term-link table은 만들지 않는다. assignment별 강도·순서·출처가 서비스 요구로 승인될 때만 관계 모델을 다시 정한다.

## 모델링 불변조건

- 안정적인 ID, FK, 소유권, 상태, 생성/변경 시각은 typed column이다.
- 질문과 선지, 결과·취향의 변경 가능한 구조는 질문지 버전 이름(`questionnaire_version`)과 `canonical_schema_version`이 붙은 snapshot으로 보존한다. JSON snapshot은 owner ID, FK, 상태, timestamp를 대신하지 않는다.
- 술 정본 단위는 판매 SKU나 병 용량이 아니라 `alcohol_items` 상품이다.
- 병·캔·페트와 용량·판촉 포장만 다른 중복 행은 media·tasting과 사용자 FK를 canonical 상품으로 옮긴 뒤 삭제한다.
- legacy category text는 두지 않고 `alcohol_category_id` FK만 쓴다.
- "어떻게 만들었나"는 `production_process_keys` 한 칸이다. 정규화한 style/ingredient/process table이나 generic link table은 만들지 않고 생산자만 `producers` table로 둔다. 산지는 `catalog_taxonomy`의 `region` 행이 부모 연결로 맡는다.
- 사용자 관심 주종은 `alcohol_categories.interest_key`를 참조하고 선택은 최대 5개다.
- Kakao·Apple·Google `auth.users` insert는 security-definer trigger가 같은 UUID의 `users` row 하나를 provision한다. `display_name`과 `age_confirmed_at`은 완료 전 null이며 확인·동의 시각을 꾸며 넣지 않는다. client는 계정·프로필 row를 직접 insert/update할 수 없다.
- 마이페이지는 `soolgyul_get_my_profile_preferences`, `soolgyul_update_my_display_name`, `soolgyul_replace_my_drink_interests` RPC만 쓴다. mutation RPC는 UUID idempotency key, 활성 계정, owner lock, 입력 검증을 강제한다. 표시 이름은 2~12자이고 대소문자·바깥 공백을 무시하고 회원마다 하나뿐이다(탈퇴 정리된 계정 제외, `users_display_name_unique_idx`). 가입·이름 바꾸기가 쓰인 이름을 `display_name_taken`으로 거절하고, 이름 바꾸기는 30일에 한 번이라 그 안에는 `display_name_change_too_soon`으로 거절하며(같은 이름은 그대로 통과), 입력 중 확인은 `soolgyul_display_name_available`이 한다. 관심 주종은 활성 key 1~5개다.
- 가입은 `soolgyul_complete_my_profile` 하나다. 표시 이름, 연령 확인, 생년월일, 성별, 문서 버전별 필수 동의와 선택 마케팅 동의를 한 transaction에 저장하고, 수락 이력은 `user_consents`에 남긴다. 생년월일은 공개 응답에 넣지 않는다. RPC는 `users.auth_provider`가 Kakao·Apple·Google인지 확인한다.
- 완료 상태는 `soolgyul_get_my_profile_status`이 현재 문서 버전 기준으로 조회한다. 현재 약관·개인정보 버전과 바뀐 내용 문구는 `soolgyul_policy_versions` 한 곳에 있다. 예전 버전으로 가입을 마친 회원은 상태에 `policy_update_required`로 표시되고, `soolgyul_accept_policy_update`가 새 버전 동의만 `user_consents`에 더한다.
- 성인 프로필 완료 판정은 `soolgyul_adult_profile_complete` 하나가 정의한다. 연령 확인 시각과 현재 버전의 성인·약관·개인정보 동의가 모두 유효해야 하며 상태 RPC, 비회원 카드 귀속, 카드 생성 확정, Edge 프로필 게이트가 이 함수를 쓴다.
- 구간별 태그 배열은 구간 위치를 보존한다.
- 15번째 축 `tannin` column은 없다. `astringency`를 tannin 근거로 쓰지 않는다.
- 개인 table은 owner RLS를 적용한다. 검수된 published catalog projection만 anon/authenticated read-only로 공개한다.
- 가격, 판매처, 재고, 구매 링크는 catalog 범위에서 제외한다. 이미지는 `catalog_media_assets`로 관리하며 권리·검수 상태 필드는 없다.

## 질문지와 답변 재현

질문과 선지는 DB에 두지 않는다. 서버 코드의 버전 붙은 질문지(`record/questionnaire.ts`)가 정본이고, 기록은 답한 질문지의 버전 이름(`drink_records.questionnaire_version`)을 글자로 남긴다. 답변은 구간별 `question_key`와 `selected_option_keys`만 저장하고 문구는 그 버전의 질문지에서 찾는다. 직접 쓴 글은 답변으로 받지 않는다. 선지 수 제한은 질문지 코드가 검증한다.

질문지가 바뀐 뒤에도 사용자가 실제로 본 질문과 선택을 복원할 수 있다. 한 줄 메모는 답변이 아니라 `tasting_notes.one_line_note`에 둔다.

## 술 식별

`drink_records`는 항상 `alcohol_item_id`를 갖는다. 이름을 직접 적은 기록은 없으며, 상품 이름과 주종은 카탈로그에서 읽는다.

이름 검색은 화면이 부르는 `soolgyul_search_catalog(text, integer, text)`, 그 안의 `soolgyul_catalog_name_search(text, integer, integer, text)`(서버 전용, `photo-drinks`도 쓴다)와 `soolgyul_search_alcohol_catalog(text, integer, integer, text)`만 쓴다. 마지막 인자(주종 키)를 주면 답과 다음 쪽이 그 주종 안에서만 나오고, 비우면 모든 주종에서 찾는다. `soolgyul_catalog_name_search`는 결과(`results`)와, 낱말이 카탈로그가 다루지 않는 술을 가리킬 때 그 종류(`not_carried`)를 함께 준다. 화면이 부르는 것은 한 쪽 20개의 술(계약의 `Drink`), 화면에 보일 안내 문장, 비슷한 술뿐인지, 다음 쪽이 있는지를 준다.

- active·published 상품을 한글명, 영문명, 생산자 이름으로 찾고 최대 20개를 반환한다.
- 질의와 이름을 `soolgyul_fold_korean_sound`로 접어서 비교한다. 된소리→예사소리, ㅐ=ㅔ, ㅛ=ㅗ 같은 모음 짝, 끼어든 르·이 제거, 공백·부호 제거, 라틴 악센트 접기가 포함된다. 일본어 가나·한자는 그대로 남긴다.
- 질의는 낱말 단위로 나뉘며 모든 낱말이 상품 이름이나 생산자 이름에 있으면 찾는다. 낱말이 이름에 있다는 것은 이름의 한 낱말 안에 들어 있거나, 이름의 어느 낱말 첫머리부터 붙여 쓴 대로 이어진다는 뜻이다. 앞 낱말의 끝과 뒤 낱말의 처음을 이어 붙인 것은 치지 않는다. 한두 글자 낱말과 혼자 친 한 음절은 이름 낱말의 첫머리여야 한다. 맨 앞의 "더"·"the"는 찾지 않는다.
- 숙성 연수를 메뉴판이나 라벨처럼 적은 말("12y", "12yo", "12 years old", "21년산")은 먼저 숫자("12", "21년")로 바꿔 찾고, 그렇게 찾은 상품이 없을 때만 친 그대로 찾는다. "single malt"는 한 낱말로 본다.
- 그런 상품이 없으면 같은 말을 달리 적어 다시 찾는다. 숫자 뒤의 "도"·"년산"을 떼고, 글자와 숫자를 띄우고, 한글로 읽은 알파벳("엠")을 글자로 바꾼다.
- 그래도 없을 때만 비슷한 상품을 돌려준다. 비슷하다는 것은 질의의 낱말마다 첫 글자가 같고, trigram 유사도가 0.45 이상이거나 한 글자만 다른 이름·생산자 낱말이 있다는 뜻이다. 비슷한 상품도 없고 질의가 붙여 쓴 한글 한 낱말이면, 둘로 갈라 각 토막이 이름 낱말의 첫머리인 상품("조니블랙")을 준다.
- `soolgyul_catalog_name_search`는 그래도 아무것도 없고 다루지 않는 술도 아닐 때, `soolgyul_catalog_partial_matches`가 고른 상품을 `near`로 한 쪽만 준다. 이름 낱말 하나하나를 `catalog_label_words`의 드문 정도로 세어, 친 말이 이름의 절반 이상을 말한 상품만, 많이 말한 것부터 주고, 같으면 친 숫자가 이름에 든 것을 앞에 둔다("돔 페리뇽 2012"). 숫자는 앞자리 수가 같으면 같은 말이고("12"와 "12년"), 붙여 친 말은 그 이름에 이웃한 두 낱말이면 둘로 읽는다("조니워커블루"). 친 말 가운데 숫자도 아니고 수천 개 이름에 든 낱말("샤또")도 아닌 첫 낱말은 이름에 있어야 한다. 이 첫 낱말 조건은 끌 수 있다(`first_word_held` false): 메뉴판 한 줄처럼 품종이나 산지로 시작하는 글을 찾을 때 쓴다.
- 주종을 가리키는 낱말(위스키, 와인, 사케, 전통주)과 나라 이름은 이름에서 찾지 않고 그 주종·나라로 좁힌다. 좁힌 결과가 없거나 질의 전체가 어떤 상품의 이름이면 모든 낱말을 이름에서 찾는다. 주종·나라 낱말만 있으면 그 안의 알려진 상품을 기본 병부터, 생산자마다 한 병씩 돌아가며 준다.
- style을 가리키는 낱말(막걸리, 싱글몰트, 레드, single malt, bourbon, blended 등)을 다른 낱말과 함께 치면, 나머지 낱말이 이름 낱말의 첫머리이거나 영문 이름 안에 든 라틴 낱말인 그 style 상품도 찾는다.
- 각 행의 `match_kind`는 `exact`(친 그대로의 철자가 이름에 있음), `sound`(소리만 같음), `near`(비슷함)이다.
- 접은 글은 `alcohol_items.search_fold_text`와 `producers.search_fold_text` generated column에 두고 trigram index로 찾는다.
- 같은 접기 규칙이 `tools/catalog/field_rules/check.py`의 `search_fold`에 있고 fixture `korean_sound_fold.json`이 둘을 맞춘다.
- 정렬은 친 그대로의 철자(친 대로 시작하는 이름이 없으면, 소리대로 시작하는 알려진 상품도 같은 자리에 선다), 전체 이름 일치, 이름에서 찾은 것(생산자에서만 찾은 것보다 먼저), `catalog_search_signals`의 무게(알려진 상품 3 + ln(1 + 고른 회원 수)), 낱말이 이름에 놓인 자리(이름의 시작, 온전한 낱말, 낱말의 시작, 일부), 기본 병, 연도를 뗀 이름의 길이, 최근 빈티지 순이다.
- 친 철자는 `alcohol_items.search_typed_text` generated column(두 이름에서 공백·부호·악센트를 빼고 소문자로)에 둔다.
- `catalog_unlisted_terms`의 낱말이 질의 전체이거나 첫 낱말이고, 그 낱말로 시작하는 상품 이름이 카탈로그에 없으면 다루지 않는 술로 본다. 이때는 `exact` 행만 주고, 그 낱말이 질의 전체이면 행을 주지 않는다.
- Flutter는 이 RPC가 돌려주는 공개 column만 기록 선택 계약으로 받는다.
- 라벨 사진에서 읽은 줄은 `soolgyul_search_alcohol_catalog_by_label(text[], integer)`로 찾는다(`label-find` 함수가 service role로, 그 행을 `Drink`로 주는 `soolgyul_find_label_line_drinks`를 부른다). 모든 낱말이 들어 있는 상품이 없을 때, 접은 이름이 줄 전체를 한 덩어리로 거의 담고 있는(trigram 낱말 유사도 0.55 이상) 상품을 먼저, 낱말별 유사 상품을 그 뒤에 돌려준다. 한두 글자 틀리게 읽힌 이름과 띄어쓰기가 다른 이름을 찾기 위한 것이고, 손으로 친 이름 검색에는 쓰지 않는다. 각 행은 목록에 그리는 값과 함께 `label_facts`를 준다: 라벨에 적히는 사실(빈티지, 숙성 연수, 품종 key, 산지와 그 위 산지들의 이름, 생산자 이름, 알려진 상품과 기본 병 여부)이고, `label-find`가 라벨에서 읽은 글자와 맞춰 후보를 가린다.

## 술결 카드 저장 구조

- 카드는 `taste_cards` 한 행에 공개 rendered snapshot과 private semantic snapshot을 함께 둔다.
- 카드 lifecycle은 `final` 하나다. 카드는 한 번에 통째로 쓰이고 trigger가 이후 내용 변경을 막는다.
- 일시 실패와 재시도는 `taste_card_generation_attempts`가 principal별 idempotency key로 관리한다.
- client는 연결에 필요한 카드 ID만 직접 조회한다. 카드 내용은 owner를 검증하는 Edge 경로가 service-role RPC로 읽는다.
- 첫 기록과 반복 기록 모두 기록에 묶인 snapshot을 만들고, 히스토리는 해당 snapshot을 열어 당시 카드를 재현한다. 이후 기록, catalog, rule이 바뀌어도 과거 snapshot을 덮어쓰지 않는다.
- 카드의 `clues`, `combination`, 선택 방향, rendered copy마다 별도 table을 만들지 않는다. ID, owner, 상태, 시각은 typed column이고 함께 versioning되는 semantic·presentation은 bounded JSON envelope다.
- 기록 수나 최근 목록처럼 원본에서 손실 없이 구할 수 있는 값은 조회 시 계산한다. 시점별로 다시 보여줘야 하는 해석은 snapshot row로 보존한다.

## RLS와 Storage

- 모든 개인 table은 RLS를 쓴다. `soolgyul_account_active(user_id)`가 활성 계정인지 확인한다.
- 권한은 명시적 grant만 쓴다. `postgres`의 기본 권한에서 `anon`·`authenticated`를 제거했고, client가 호출하는 RPC와 정책·제약에서 실행되는 검증 함수만 허용한다. 새 함수와 table은 필요한 역할에 직접 grant해야 노출된다.
- 회원 record, answer, 공개 result는 활성 owner만 읽는다. private semantic snapshot은 client가 직접 읽지 않는다.
- 검수된 published catalog projection만 비로그인 공개 읽기를 허용한다. 미공개 상품·media·tasting은 service-only다.
- 검색 RPC `soolgyul_search_catalog`와 `soolgyul_search_alcohol_catalog`는 `search_path`를 고정한 `SECURITY DEFINER` 함수다. active·published 상품만 고정 SQL로 골라 공개 값(ID, 이름, 주종, style과 그 한글 이름, ABV, 사진, 국가, 산지 한글 이름)만 반환한다. 앱이 받는 상품은 모두 `soolgyul_drink_json`이 만든 계약의 `Drink`이고, 기록 질문이 쓰는 분류(`category`)와 서버 주소 기준 사진 URL을 서버가 정한다. `PUBLIC` execute는 회수한다.
- 서비스 이미지는 공개 버킷 `alcohol-product-images`의 `{category_key}/{상품ID}.webp`에 둔다. 버킷은 서버 코드(`soolgyul_catalog_photo_url`)에 고정하고 `catalog_media_assets.media_path`가 파일 경로를 연결한다. 상품당 하나이며 원본·썸네일을 따로 만들지 않는다. 전용 이미지가 없는 상품은 앱의 주종 기본 이미지를 쓴다.
- `soolgyul-private`은 비공개 버킷이다. 문의 첨부 사진은 소유자 UUID 아래에 둔다. 미등록 라벨 사진은 `label-reads/`, 동의한 스캔 사진은 `scan-photos/`에 두고 서버만 접근한다.
- `soolgyul-profile` Storage bucket은 공개이며 프로필 사진을 둔다. path는 `<owner UUID>/<내용 SHA-256>.<형식>`이고, 가입을 마친 owner가 자기 폴더에만 하루 20장까지 올린다. 프로필이 가리키는 사진은 `friends` 함수만 바꾸며, 바꿀 때 전 사진을 지운다. 탈퇴 정리 때 폴더째 지운다.
- 게시글 사진은 공개 버킷 `soolgyul-editorial`에 두고, client policy 없이 `admin-article-photos`가 관리자 role(admin·editor)이 고칠 수 있는 글에만 서명된 업로드를 준다.
- 비공개 버킷 `soolgyul-catalog-snapshots`에는 과거 카탈로그 백업이 있다. service role로만 읽으며, 로컬 이관 시 회원 정보와 인증값은 제외한다. 앱은 로컬 조사 자료에 접근하지 않는다.
- service-role 작업은 client policy와 분리하며 service key를 앱이나 evidence에 넣지 않는다.
- Security Advisor의 공개 view `security_definer_view` ERROR와 함수 mutable `search_path` WARN은 허용하지 않는다. service-only table의 `RLS enabled, no policy` WARN은 의도된 deny-by-default이므로 없애려고 client read policy나 raw column grant를 추가하지 않는다.

## 비회원 보관

- 첫 접수 후 30일이 지난 미귀속 비회원 기록·답변·카드·시도 행은 매시간 도는 pg_cron 작업 `soolgyul-anonymous-retention`이 삭제한다. 그 안에 앱에서 로그인한 계정이 전환 티켓으로 가져가면 회원 기록이 된다.
- 기록은 Storage object를 갖지 않으므로 Storage 정리는 없다. 집계 table은 만들지 않는다.

## 탈퇴와 7일 보존

1. 탈퇴 요청·복구는 소유자 RPC로 `users`의 현재 상태만 갱신하며 별도 탈퇴 이력 table은 없다.
2. 요청 즉시 앱 로그인/조회, 추천·개인화·분석 사용을 차단한다.
3. 7일 동안 삭제 대기 상태로 보관하고 그 안에 복구할 수 있다.
4. 기간이 끝나면 `retained_drink_records`에 출생연도 5년 구간·동의한 성별·제품·고른 답·카드 해석·구입 가격만 별도 보존한다. 원본 회원/기록 ID, 세션 증명, 메모와 자유문장은 옮기지 않고 구조적인 이름·사진 연결도 제거한 익명정보다. 같은 단계에서 그 계정의 `drink_discovery_events`도 계정 연결을 끊는다. 회원이 카드를 직접 지울 때도 같은 방식으로 그 기록 하나를 바로 옮기고 원본을 삭제한다.
5. Storage 삭제 확인 후 보존과 서비스 기록 제거를 원자적으로 수행하고 계정을 `purged`로 잠근다. 이후 Auth Admin 삭제가 계정·연락처·관계를 최종 제거한다. 외부 삭제가 실패하면 재시도하며 보존 자료를 중복 생성하지 않는다.
6. `account-deletion`은 Auth 서버로 요청자를 확인하고 신선한 소셜 증명의 소유자를 검증한 뒤 연결을 해제한다. 토큰은 저장하지 않고 재로그인 시 해제 표시를 무효화한다. `account-retention-purge`는 전용 예약 비밀값으로만 호출되며, 기한이 지난 계정은 대기 중 재로그인으로 해제 표시가 무효화됐더라도 모두 처리한다.
7. 탈퇴 요청 전에 보존 범위와 복구 불가를 고지한다.

## 변경 규칙

- schema 변경은 새 timestamped migration으로 추가한다. 변경 이유는 migration 맨 위 짧은 주석에 쓴다.
- 테이블·인덱스·정책·함수를 바꾸는 migration은 주석 다음 줄에 `set local lock_timeout = '5s';`를 둔다. 긴 조회 뒤에서 잠금을 기다리는 동안 뒤따르는 요청이 모두 막히는 일을 없애고, 실패하면 다시 적용한다.
- RLS/Storage/권한/retention 변경은 `supabase/functions/_tests/db/schema_privileges_test.ts`에 마이그레이션 적용 후 동작 검증을 먼저 보강한다.
- API 필드 변경은 `docs/specs/SHARED_API_DTO_CONTRACT.md`, Dart contract, TypeScript contract, QA fixture를 한 변경으로 맞춘다.
- catalog seed와 projection은 가격, 판매처, 재고, 구매 링크, 병 용량, 판매 SKU를 추가하지 않는다.
- catalog 규칙 변경은 repository config와 도구를 고치고, 실제 데이터는 검증된 migration/import로 Supabase에 반영한다. 대용량 작업 파일은 Git에 넣지 않는다.
- MFDS `PRDUCT_KOREAN_NM`과 `PRDUCT_NM`은 source evidence에 원문으로 두고 `alcohol_items` 표시명이나 검색 projection으로 자동 승격하지 않는다.
- 서비스 제외 상품은 관계·전용 이미지까지 승인된 절차로 삭제하되 사용자 기록이 참조하면 자동 삭제를 중단한다.
- 공개 조건은 승인·게시된 상품이다. 사진은 게시 조건이 아니다.
