// The first draft of a share's words: the user's movie lines, the slot filled
// by the drink's kind word with its particle fitted, the kind groups, and the
// card endpoint's `draft` field.
import "../dictionary_help_fixture.ts";
import "../producer_styles_fixture.ts";
import { assert, same as equal } from "../helpers/assert.ts";
import {
  DRAFT_LINES,
  draftFor,
  fillLine,
  kindWord,
} from "../../_shared/friends/share_drafts.ts";
import { bottleCard } from "../../_shared/friends/share_card.ts";
import type { Drink } from "../../_shared/contract/api.g.ts";
import { handleFriendsRequest } from "../../friends/index.ts";
import type { FriendStore } from "../../_shared/friends/store.ts";
import { QUIET_STORE } from "./fakes.ts";

const ME = "a0000000-0000-4000-8000-000000000001";
const DRINK = "b0000000-0000-4000-8000-000000000001";

const drinkOf = (
  category: string,
  category_key: string,
  style_key: string | null,
  style_label: string | null,
): Drink => ({
  id: DRINK,
  name: "x",
  name_en: null,
  category,
  category_key,
  style_key,
  style_label,
  abv: null,
  country_code: null,
  region: null,
  photo_url: null,
  // deno-lint-ignore no-explicit-any
} as any);

const WHISKY = drinkOf(
  "whisky",
  "whisky",
  "single_malt_whisky",
  "싱글 몰트 위스키",
);

/** Each line as the user wrote it, filled with its own original slot word. */
const ORIGINALS: [string, string][] = [
  ["더블 캐스크", "묻고 더블 캐스크로 가."],
  ["싱글몰트", "어이, 젊은 친구. 신사답게 싱글몰트 한 잔 하고 가."],
  ["위스키", "이거 마시면 오늘부터 위스키 입문하는 거다?"],
  ["", "어떻게 입맛이 변하니? 이거 마시면 변해."],
  ["내추럴 와인", "파란 약은 늘 마시던 술, 빨간 약은 이 내추럴 와인이야."],
  ["리슬링", "모히또 가서 리슬링 한 잔 할까?"],
  ["스파클링", "왜 그렇게 심각해? 가볍게 스파클링 한 잔 해."],
  ["사케", "좋은 술은 좀 마시고 다니냐? 오늘은 사케 한 잔 해."],
  ["포트 와인", "아직 한 잔 남았다. 오늘 마무리는 이 포트 와인으로."],
  ["샴페인", "당신 눈동자에 건배. 오늘은 이 샴페인으로."],
  ["보르도", "갈 땐 가더라도 보르도 한 잔 정도는 괜찮잖아?"],
  ["막걸리", "거, 막걸리 한 잔 딱 마시기 좋은 날씨네."],
  ["사케", "가장 완벽한 계획은 무계획이야. 오늘은 그냥 이 사케 마셔."],
  ["레드 와인", "우린 답을 찾을 거야, 늘 그랬듯이. 오늘 밤 답은 이 레드 와인."],
  ["위스키", "내일은 내일의 태양이 뜬다. 오늘은 이 위스키나 마시자."],
  ["샴페인", "카르페 디엠. 오늘을 즐겨, 이 샴페인과 함께."],
];

Deno.test("draft: all sixteen lines read exactly as written with their own slot word", () => {
  equal(DRAFT_LINES.length, 16);
  DRAFT_LINES.forEach((line, i) => {
    equal(fillLine(line, ORIGINALS[i][0]), ORIGINALS[i][1], `line ${i + 1}`);
  });
});

Deno.test("draft: the particle after the slot agrees with the kind word", () => {
  const [l1, , l3, , l5, , , , l9, , , , , , l15, l16] = DRAFT_LINES;
  equal(fillLine(l1, "싱글 몰트 위스키"), "묻고 싱글 몰트 위스키로 가.");
  equal(fillLine(l1, "레드 와인"), "묻고 레드 와인으로 가.");
  equal(fillLine(l1, "준마이"), "묻고 준마이로 가.");
  equal(fillLine(l1, "막걸리"), "묻고 막걸리로 가.");
  equal(fillLine(l9, "스파클링 와인").endsWith("스파클링 와인으로."), true);
  equal(fillLine(l5, "준마이").endsWith("이 준마이야."), true);
  equal(fillLine(l5, "레드 와인").endsWith("이 레드 와인이야."), true);
  equal(fillLine(l16, "샴페인").endsWith("샴페인과 함께."), true);
  equal(fillLine(l16, "스파클링 와인").endsWith("스파클링 와인과 함께."), true);
  equal(fillLine(l16, "사케").endsWith("사케와 함께."), true);
  equal(fillLine(l15, "위스키").endsWith("위스키나 마시자."), true);
  equal(
    fillLine(l15, "싱글 몰트 위스키").endsWith("싱글 몰트 위스키나 마시자."),
    true,
  );
  equal(fillLine(l15, "레드 와인").endsWith("레드 와인이나 마시자."), true);
  assert(!fillLine(l3, "준마이").includes("{"), "token left");
});

Deno.test("draft: every kind gets a draft, with its own kind word; no style label falls back to the kind's name", () => {
  const soju = drinkOf(
    "other",
    "korean_traditional",
    "distilled_soju",
    "증류식 소주",
  );
  equal(draftFor(soju, () => 0), "묻고 증류식 소주로 가.");
  equal(
    draftFor(drinkOf("other", "other", null, "진"), () => 0),
    "묻고 진으로 가.",
  );
  equal(
    draftFor(drinkOf("other", "other", null, null), () => 0),
    "묻고 술로 가.",
  );
  equal(
    draftFor(drinkOf("whisky", "whisky", null, null), () => 0),
    "묻고 위스키로 가.",
  );
  equal(
    draftFor(drinkOf("sake", "sake", null, null), () => 0.99),
    "카르페 디엠. 오늘을 즐겨, 이 사케와 함께.",
  );
  equal(
    draftFor(drinkOf("red_wine", "wine", "rose_wine", null), () => 0.3),
    "파란 약은 늘 마시던 술, 빨간 약은 이 로제 와인이야.",
  );
  equal(kindWord(drinkOf("red_wine", "wine", "port_wine", null)), "와인");
});

Deno.test("draft: the slot takes the name people call the style by", () => {
  equal(kindWord(WHISKY), "싱글몰트");
  equal(
    kindWord(
      drinkOf("korean_traditional", "korean_traditional", "takju", "탁주"),
    ),
    "막걸리",
  );
  equal(
    kindWord(
      drinkOf(
        "korean_traditional",
        "korean_traditional",
        "distilled_soju",
        "증류식 소주",
      ),
    ),
    "증류식 소주",
  );
  equal(
    kindWord(drinkOf("sake", "sake", "junmai_daiginjo", "준마이 다이긴죠")),
    "사케",
  );
  equal(
    kindWord(drinkOf("whisky", "whisky", "bourbon", "버번")),
    "버번",
  );
  equal(
    kindWord(drinkOf("red_wine", "wine", "red_wine", "레드 와인")),
    "레드 와인",
  );
});

Deno.test("draft: the picker is uniform and reaches each of the sixteen lines", () => {
  const seen = DRAFT_LINES.map((_, i) =>
    draftFor(WHISKY, () => (i + 0.5) / 16)
  );
  equal(new Set(seen).size, 16);
  DRAFT_LINES.forEach((line, i) => equal(seen[i], fillLine(line, "싱글몰트")));
  equal(draftFor(WHISKY, () => 0), "묻고 싱글몰트로 가.");
  // 1 is still in range.
  equal(draftFor(WHISKY, () => 1), seen[15]);
});

Deno.test("draft: the line with no slot comes back unchanged", () => {
  equal(
    draftFor(WHISKY, () => 3.5 / 16),
    "어떻게 입맛이 변하니? 이거 마시면 변해.",
  );
});

Deno.test("draft: a card of any kind has a draft, and the share's own card does not", async () => {
  const card = bottleCard(
    WHISKY,
    { words: [], levels: {}, feature: null },
    null,
  );
  assert(!("draft" in card), "a share card carries the draft");
  const call = async (drink: Drink) => {
    const store: FriendStore = {
      ...QUIET_STORE,
      of: () => Promise.resolve([]),
      end: () => Promise.resolve(),
      drinks: () => Promise.resolve([drink]),
      suggestedPrice: () => Promise.resolve(null),
    };
    const response = await handleFriendsRequest(
      new Request(
        `https://x.test/functions/v1/friends/share/card?drink_id=${DRINK}`,
      ),
      {
        store,
        fit: {
          loadProducts: () => Promise.resolve([]),
          loadReader: () =>
            Promise.resolve({ active: true, display_name: null }),
        },
        active: () => Promise.resolve(true),
      },
      () => Promise.resolve({ user_id: ME }),
    );
    // deno-lint-ignore no-explicit-any
    return await response.json() as any;
  };
  const whisky = await call(WHISKY);
  assert(
    DRAFT_LINES.some((line) => fillLine(line, "싱글몰트") === whisky.draft),
    String(whisky.draft),
  );
  const other = await call(drinkOf("other", "other", null, "진"));
  assert(
    DRAFT_LINES.some((line) => fillLine(line, "진") === other.draft),
    String(other.draft),
  );
});
