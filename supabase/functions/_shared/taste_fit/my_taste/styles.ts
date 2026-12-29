import { mainGrape } from "../../record_reading/wine_composition.ts";
/**
 * 나랑 닮은 술: the style a bottle is of, as a drinker would name it (셰리
 * 캐스크 싱글 몰트, 피노 누아, 다이긴조). A member's nickname ends in the
 * style they took best, so a style is never a bottle and is always one they
 * have a record of.
 *
 * The style is read from the catalog's facts alone: a whisky by its smoke and
 * casks (its sheet), a wine by its kind, place and main grape, a sake by its
 * grade, a Korean drink by its kind. A cask only lent to a bottle (whisky
 * sheet) names no style. A bottle no row here speaks of is named by its grape
 * or its kind in the dictionary's words, without a line of its own.
 */
import type { BottleFacts } from "../../record_reading/bottle.ts";
import {
  drinkName,
  grapeByKey,
  kindByKey,
  plainName,
  regionsUpFrom,
} from "../../record_reading/dictionary/dictionary.ts";
import { josa } from "../../korean.ts";
import { kindOfStyle } from "../../record_reading/facts/kind_of_style.ts";
import { SURE } from "../likeness/numbers.ts";
import {
  AMERICAN,
  SMOKE_CARRIED,
  whiskySheet,
} from "../likeness/whisky_sheet.ts";

export type TasteStyle = {
  /** The end of a nickname: 셰리파. */
  name: string;
  /** The style in full: 셰리 캐스크에서 익힌 싱글 몰트. */
  like: string;
  /** What it is usually like, in one line; null where nothing is written. */
  note: string | null;
};

const style = (
  name: string,
  like: string,
  note: string | null = null,
): TasteStyle => ({ name, like, note });

const WHISKY = {
  islay: style(
    "아일라파",
    "연기와 바다 향이 나는 아일라 위스키",
    "모닥불처럼 스모키하고, 짭짤하게 남아요.",
  ),
  peated: style(
    "피트파",
    "피트로 연기 향을 입힌 몰트 위스키",
    "모닥불 연기처럼 진하고, 오래 남아요.",
  ),
  sherry: style(
    "셰리파",
    "셰리 캐스크에서 익힌 싱글 몰트",
    "건포도와 꿀처럼 달고, 오래 남아요.",
  ),
  wine_cask: style(
    "와인캐스크파",
    "와인 캐스크에서 익힌 싱글 몰트",
    "붉은 과일처럼 달큰하고, 부드럽게 감겨요.",
  ),
  both_casks: style(
    "싱글몰트파",
    "버번과 셰리 캐스크를 함께 쓴 싱글 몰트",
    "바닐라처럼 달고, 건과일이 은은하게 받쳐요.",
  ),
  bourbon_cask: style(
    "싱글몰트파",
    "버번 캐스크에서 익힌 싱글 몰트",
    "바닐라와 꿀처럼 달고, 산뜻하게 넘어가요.",
  ),
  single_malt: style(
    "싱글몰트파",
    "한 증류소에서 만든 싱글 몰트",
    "보리의 고소함에 증류소마다 다른 개성이 있어요.",
  ),
} as const;

/** The kinds that say their style by themselves. */
const BY_KIND: Readonly<Record<string, TasteStyle>> = {
  bourbon: style(
    "버번파",
    "새 오크통에서 익힌 버번",
    "바닐라와 캐러멜처럼 달고, 묵직하게 남아요.",
  ),
  rye_whisky: style(
    "라이파",
    "호밀로 만든 라이 위스키",
    "후추처럼 알싸하고, 드라이하게 떨어져요.",
  ),
  tennessee_whisky: style(
    "테네시파",
    "숯으로 거른 테네시 위스키",
    "캐러멜처럼 달고, 부드럽게 넘어가요.",
  ),
  blended_whisky: style(
    "블렌디드파",
    "몰트와 그레인을 섞은 블렌디드 위스키",
    "모난 데 없이 부드럽고, 편하게 넘어가요.",
  ),
  blended_malt_whisky: style(
    "블렌디드몰트파",
    "여러 증류소의 몰트를 섞은 위스키",
    "몰트의 고소함이 겹겹이 어우러져요.",
  ),
  single_pot_still_whisky: style(
    "아이리시파",
    "단식 증류기로 내린 아이리시 위스키",
    "크림처럼 부드럽고, 은은하게 알싸해요.",
  ),
  rose_wine: style(
    "로제파",
    "붉은 과일 향이 산뜻한 로제 와인",
    "딸기처럼 상큼하고, 가볍게 넘어가요.",
  ),
  orange_wine: style(
    "오렌지와인파",
    "껍질째 발효한 오렌지 와인",
    "말린 과일처럼 구수하고, 살짝 떫어요.",
  ),
  sparkling_wine: style(
    "스파클링파",
    "기포가 살아 있는 스파클링 와인",
    "사과처럼 상큼하고, 시원하게 톡 쏴요.",
  ),
  port_wine: style(
    "포트파",
    "달콤하고 진한 포트 와인",
    "졸인 베리처럼 달고, 묵직하게 남아요.",
  ),
  sherry_wine: style(
    "셰리와인파",
    "견과 향이 나는 셰리 와인",
    "아몬드처럼 고소하고, 짭짤하게 남아요.",
  ),
  madeira_wine: style(
    "마데이라파",
    "열을 더해 익힌 마데이라 와인",
    "캐러멜과 견과처럼 진하고, 오래 남아요.",
  ),
  sweet_white_wine: style(
    "디저트와인파",
    "꿀처럼 진한 스위트 화이트",
    "꿀과 살구처럼 달고, 오래 남아요.",
  ),
  sweet_red_wine: style(
    "디저트와인파",
    "잼처럼 달콤한 스위트 레드",
    "베리 잼처럼 달고, 부드럽게 감겨요.",
  ),
  junmai_daiginjo: style(
    "다이긴조파",
    "쌀을 많이 깎은 준마이 다이긴조",
    "멜론처럼 향긋하고, 끝이 깔끔하게 떨어져요.",
  ),
  daiginjo: style(
    "다이긴조파",
    "쌀을 많이 깎은 다이긴조",
    "멜론처럼 향긋하고, 가볍게 떨어져요.",
  ),
  junmai_ginjo: style(
    "긴조파",
    "쌀로만 빚은 준마이 긴조",
    "사과처럼 향긋하고, 부드럽게 넘어가요.",
  ),
  ginjo: style(
    "긴조파",
    "낮은 온도에서 천천히 빚은 긴조",
    "배처럼 향긋하고, 산뜻하게 넘어가요.",
  ),
  junmai: style(
    "준마이파",
    "쌀과 누룩만으로 빚은 준마이",
    "갓 지은 밥처럼 구수하고, 감칠맛이 남아요.",
  ),
  honjozo: style(
    "혼조조파",
    "깔끔하게 떨어지는 혼조조",
    "담백하고, 데워도 가볍게 넘어가요.",
  ),
  futsushu: style(
    "후쓰슈파",
    "편하게 마시는 일상 사케 후쓰슈",
    "담백하고, 음식 옆에서 편안해요.",
  ),
  yakju: style(
    "약주파",
    "맑게 걸러 낸 약주",
    "곡물처럼 은은하게 달고, 부드럽게 남아요.",
  ),
  korean_cheongju: style(
    "청주파",
    "맑고 단정한 우리 청주",
    "쌀처럼 은은하고, 깔끔하게 떨어져요.",
  ),
  gwahaju: style(
    "과하주파",
    "발효 중에 소주를 더한 과하주",
    "조청처럼 달고, 든든하게 남아요.",
  ),
  korean_fruit_wine: style(
    "과실주파",
    "우리 과일로 빚은 과실주",
    "과일처럼 새콤달콤하고, 가볍게 넘어가요.",
  ),
  distilled_soju: style(
    "증류소주파",
    "곡물을 증류해 내린 증류식 소주",
    "곡물처럼 구수하고, 뜨끈하게 넘어가요.",
  ),
};

const TAKJU = {
  fresh: style(
    "생막걸리파",
    "살균하지 않은 생막걸리",
    "요거트처럼 새콤하고, 시원하게 넘어가요.",
  ),
  fizzy: style(
    "막걸리파",
    "탄산이 살아 있는 막걸리",
    "사과처럼 새콤하고, 시원하게 톡 쏴요.",
  ),
  strong: style(
    "진한탁주파",
    "물을 적게 타 진한 탁주",
    "쌀처럼 달고, 크림처럼 진하게 감겨요.",
  ),
  plain: style(
    "막걸리파",
    "쌀의 구수함이 살아 있는 막걸리",
    "쌀처럼 구수하고, 부드럽게 넘어가요.",
  ),
} as const;
/** A takju from this strength on is one little water was put in; most are 6. */
const STRONG_TAKJU = 9;
const FIZZY = 4;

/** Sparkling wines a drinker asks for by name. */
const SPARKLING = {
  champagne: style(
    "샴페인파",
    "병에서 한 번 더 발효한 샴페인",
    "갓 구운 빵처럼 고소하고, 기포가 섬세해요.",
  ),
  cava: style(
    "카바파",
    "병에서 한 번 더 발효한 스페인 카바",
    "레몬처럼 상큼하고, 드라이하게 떨어져요.",
  ),
  prosecco: style(
    "프로세코파",
    "과일 향이 산뜻한 프로세코",
    "배처럼 상큼하고, 가볍게 톡 쏴요.",
  ),
  moscato: style(
    "모스카토파",
    "꽃과 복숭아 향의 모스카토",
    "복숭아처럼 달콤하고, 가볍게 넘어가요.",
  ),
} as const;
const CHAMPAGNE = "fr_champagne";
const CAVA: ReadonlySet<string> = new Set([
  "cava_sparkling",
  "cataluna_sparkling",
]);

/** The grapes whose glass is easy to say in a line, for a red and for a white. */
const RED_GRAPES: Readonly<Record<string, TasteStyle>> = {
  pinot_noir: style(
    "피노파",
    "서늘한 곳에서 자란 피노 누아",
    "체리처럼 상큼하고, 가볍게 넘어가요.",
  ),
  cabernet_sauvignon: style(
    "까베르네파",
    "단단하고 진한 까베르네 소비뇽",
    "블랙커런트처럼 진하고, 탄탄하게 남아요.",
  ),
  merlot: style(
    "메를로파",
    "둥글고 부드러운 메를로",
    "자두처럼 익은 맛이 부드럽게 감겨요.",
  ),
  syrah: style(
    "시라파",
    "검은 과일과 후추 향의 시라",
    "블랙베리처럼 진하고, 알싸하게 남아요.",
  ),
  malbec: style(
    "말벡파",
    "검은 자두처럼 진한 말벡",
    "잘 익은 자두처럼 진하고, 부드럽게 남아요.",
  ),
  sangiovese: style(
    "산지오베제파",
    "새콤한 체리 맛의 산지오베제",
    "체리처럼 새콤하고, 적당히 떫어요.",
  ),
  tempranillo: style(
    "템프라니요파",
    "오크 향이 어우러진 템프라니요",
    "말린 자두처럼 익고, 바닐라가 은은해요.",
  ),
  nebbiolo: style(
    "네비올로파",
    "장미 향에 탄닌이 단단한 네비올로",
    "장미처럼 향긋하고, 힘 있게 떫어요.",
  ),
  grenache: style(
    "그르나슈파",
    "햇볕에 잘 익은 그르나슈",
    "딸기처럼 달큰하고, 따뜻하게 퍼져요.",
  ),
};
const WHITE_GRAPES: Readonly<Record<string, TasteStyle>> = {
  sauvignon_blanc: style(
    "소비뇽파",
    "풀 향과 자몽 향의 소비뇽 블랑",
    "자몽처럼 상큼하고, 산뜻하게 넘어가요.",
  ),
  chardonnay: style(
    "샤르도네파",
    "사과부터 버터까지 폭넓은 샤르도네",
    "사과처럼 상큼하고, 둥글게 감겨요.",
  ),
  riesling: style(
    "리슬링파",
    "산미가 또렷한 리슬링",
    "라임처럼 상큼하고, 꽃처럼 향긋해요.",
  ),
  pinot_grigio: style(
    "피노그리파",
    "담백하고 산뜻한 피노 그리",
    "배처럼 산뜻하고, 가볍게 떨어져요.",
  ),
  moscato: SPARKLING.moscato,
};

function whiskyStyle(bottle: BottleFacts): TasteStyle | null {
  const kind = kindOfStyle(bottle.style_key);
  const { frame, items } = whiskySheet(bottle);
  if (frame !== AMERICAN && kind !== "blended_whisky") {
    const { smoke } = items;
    if (smoke && "scale" in smoke && smoke.scale >= SMOKE_CARRIED) {
      return bottle.region_key === "gb_islay" ? WHISKY.islay : WHISKY.peated;
    }
  }
  if (kind !== "single_malt_whisky") return null;
  const { cask } = items;
  const casks = cask && "set" in cask && cask.sure > SURE.lent
    ? new Set(cask.set)
    : new Set<string>();
  if (casks.has("sherry")) {
    return casks.has("bourbon") ? WHISKY.both_casks : WHISKY.sherry;
  }
  if (casks.has("wine")) return WHISKY.wine_cask;
  return casks.has("bourbon") ? WHISKY.bourbon_cask : WHISKY.single_malt;
}

/** A wine of a grape nothing is written of: the grape's own name. */
function grapeStyle(
  grape: string,
  written: Readonly<Record<string, TasteStyle>>,
  colour: string,
): TasteStyle | null {
  const found = written[grape];
  if (found) return found;
  const names = grapeByKey(grape)?.names.ko;
  // The dictionary lists a grape's names together (시라·쉬라즈); the first is said.
  const name = names ? plainName(names).split("·")[0] : null;
  return name
    ? style(
      `${name.replaceAll(" ", "")}파`,
      josa(`${name}{으로} 만든 ${colour} 와인`),
    )
    : null;
}

function sparklingStyle(bottle: BottleFacts): TasteStyle | null {
  if (regionsUpFrom(bottle.region_key).some((r) => r.key === CHAMPAGNE)) {
    return SPARKLING.champagne;
  }
  if (CAVA.has(bottle.region_entry ?? "")) return SPARKLING.cava;
  switch (mainGrape(bottle)) {
    case "glera":
      return SPARKLING.prosecco;
    case "moscato":
      return SPARKLING.moscato;
    default:
      return null;
  }
}

function wineStyle(bottle: BottleFacts): TasteStyle | null {
  const kind = kindOfStyle(bottle.style_key ?? bottle.region_entry);
  const grape = mainGrape(bottle);
  switch (kind) {
    case "red_wine":
      return grape
        ? grapeStyle(grape, RED_GRAPES, "레드")
        : style("레드와인파", "과일 맛이 진한 레드 와인");
    case "white_wine":
      return grape
        ? grapeStyle(grape, WHITE_GRAPES, "화이트")
        : style("화이트와인파", "산뜻한 화이트 와인");
    case "sparkling_wine":
      return sparklingStyle(bottle);
    default:
      return null;
  }
}

function takjuStyle(bottle: BottleFacts): TasteStyle {
  if (bottle.abv?.of === "bottle" && bottle.abv.percent >= STRONG_TAKJU) {
    return TAKJU.strong;
  }
  if (bottle.processes.includes("unpasteurised")) return TAKJU.fresh;
  const fizz = bottle.levels.carbonation;
  return fizz?.of === "bottle" && fizz.level >= FIZZY
    ? TAKJU.fizzy
    : TAKJU.plain;
}

/** The style of [bottle]; one of no known kind is its 주종 (와인파). */
export function styleOf(bottle: BottleFacts): TasteStyle {
  const kind = kindOfStyle(bottle.style_key ?? bottle.region_entry);
  const found = bottle.category === "whisky"
    ? whiskyStyle(bottle)
    : bottle.category === "wine"
    ? wineStyle(bottle)
    : kind === "takju"
    ? takjuStyle(bottle)
    : null;
  if (found) return found;
  const written = kind ? BY_KIND[kind] : undefined;
  if (written) return written;
  const name = kindByKey(kind)?.names.ko ??
    drinkName(bottle.category ?? "") ?? "술";
  return style(`${name.replaceAll(" ", "")}파`, name);
}
