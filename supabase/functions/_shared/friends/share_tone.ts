/**
 * The colour a share card is drawn on, with white words over it: the swatch of
 * the look the member chose, deepened until white reads on it (WCAG contrast
 * of at least 4.5 to 1), or a fixed deep tone of the drink's kind.
 */

/** The least contrast white words need over the card. */
export const WHITE_CONTRAST_MIN = 4.5;

/** One step down in lightness when deepening a colour. */
const LIGHTNESS_STEP = 0.01;
/** A pale colour (clear, light straw) keeps no more than this much of its saturation, so it ends muted, not neon. */
const PALE_SATURATION_MAX = 0.5;
const PALE_LIGHTNESS = 0.6;

const KIND_TONE: Readonly<Record<string, string>> = {
  red_wine: "#6b1d2e",
  white_wine: "#6b6224",
  sparkling_wine: "#6b6224",
  rose_wine: "#8f4a5c",
  whisky: "#7a4a1c",
  sake: "#4a5a70",
  korean_traditional: "#7a5233",
};
const OTHER_TONE = "#4f4a45";

type Rgb = [number, number, number];

function parse(hex: string): Rgb | null {
  const found = /^#([0-9a-f]{6})$/i.exec(hex.trim());
  if (!found) return null;
  const n = parseInt(found[1], 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}

function hexOf([r, g, b]: Rgb): string {
  return "#" + [r, g, b].map((v) => v.toString(16).padStart(2, "0")).join("");
}

function luminance([r, g, b]: Rgb): number {
  const [lr, lg, lb] = [r, g, b].map((v) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * lr + 0.7152 * lg + 0.0722 * lb;
}

/** The contrast of white over [hex] (1 to 21); 0 for a colour code that is not one. */
export function contrastWithWhite(hex: string): number {
  const rgb = parse(hex);
  return rgb ? 1.05 / (luminance(rgb) + 0.05) : 0;
}

function toHsl([r, g, b]: Rgb): [number, number, number] {
  const [x, y, z] = [r / 255, g / 255, b / 255];
  const max = Math.max(x, y, z), min = Math.min(x, y, z);
  const l = (max + min) / 2;
  if (max === min) return [0, 0, l];
  const d = max - min;
  const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
  const h = max === x
    ? (y - z) / d + (y < z ? 6 : 0)
    : max === y
    ? (z - x) / d + 2
    : (x - y) / d + 4;
  return [h * 60, s, l];
}

function fromHsl(h: number, s: number, l: number): Rgb {
  const a = s * Math.min(l, 1 - l);
  const channel = (n: number) => {
    const k = (n + h / 30) % 12;
    return Math.round(
      255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1))),
    );
  };
  return [channel(0), channel(8), channel(4)];
}

/**
 * [swatch] with its hue kept and its lightness lowered step by step until
 * white words read on it; a colour that already does is returned as it is
 * (in lower case). A pale colour also gives up saturation, so it ends as a
 * muted tone of its hue. Null when [swatch] is not a #RRGGBB code.
 */
export function deepened(swatch: string): string | null {
  const rgb = parse(swatch);
  if (!rgb) return null;
  if (contrastWithWhite(swatch) >= WHITE_CONTRAST_MIN) return hexOf(rgb);
  const [h, s0, l0] = toHsl(rgb);
  const s = l0 > PALE_LIGHTNESS ? Math.min(s0, PALE_SATURATION_MAX) : s0;
  for (let l = l0 - LIGHTNESS_STEP; l > 0; l -= LIGHTNESS_STEP) {
    const tone = hexOf(fromHsl(h, s, l));
    if (contrastWithWhite(tone) >= WHITE_CONTRAST_MIN) return tone;
  }
  return "#000000";
}

/** The fixed tone of a drink's kind, for a card with no look chosen. */
export function kindTone(
  drink: { category: string; category_key: string; style_key: string | null },
): string {
  if (drink.style_key === "rose_wine") return KIND_TONE.rose_wine;
  return KIND_TONE[drink.category] ?? KIND_TONE[drink.category_key] ??
    OTHER_TONE;
}

/** The card's colour: the chosen look's swatch deepened, else the kind's tone. */
export function shareTone(
  swatch: string | undefined,
  drink: { category: string; category_key: string; style_key: string | null },
): string {
  return (swatch ? deepened(swatch) : null) ?? kindTone(drink);
}

/** The deep tones every card can be switched to, after its own default. */
export const TONE_PALETTE: readonly string[] = [
  "#6b1d2e", // burgundy
  "#6b6224", // olive gold
  "#8f4a5c", // dusty rose
  "#7a4a1c", // amber brown
  "#4a5a70", // slate blue
  "#7a5233", // warm brown
  "#4f4a45", // warm dark grey
  "#2f5d3a", // deep forest green
  "#1f3a5f", // deep navy
];

/** The colours a card can be switched through: its [defaultTone] first, then the palette, none twice. */
export function shareTones(defaultTone: string): string[] {
  const seen = new Set<string>();
  return [defaultTone, ...TONE_PALETTE].filter((tone) => {
    const key = tone.toLowerCase();
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}
