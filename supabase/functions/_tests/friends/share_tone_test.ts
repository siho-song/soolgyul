// The colour a share card is drawn on: the chosen look's swatch deepened until
// white words read on it, or the drink kind's fixed tone.
import { assert, same as equal } from "../helpers/assert.ts";
import {
  contrastWithWhite,
  deepened,
  kindTone,
  shareTone,
  shareTones,
  TONE_PALETTE,
  WHITE_CONTRAST_MIN,
} from "../../_shared/friends/share_tone.ts";
import { COLOR_CHOICES } from "../../_shared/taste_card/summary/note_words.ts";

const hueOf = (hex: string) => {
  const [r, g, b] = [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16));
  const max = Math.max(r, g, b), min = Math.min(r, g, b);
  if (max === min) return 0;
  const d = max - min;
  const h = max === r
    ? ((g - b) / d + (g < b ? 6 : 0))
    : max === g
    ? (b - r) / d + 2
    : (r - g) / d + 4;
  return h * 60;
};

Deno.test("tone: a swatch that white already reads on stays as it is", () => {
  equal(deepened("#801323"), "#801323");
  equal(deepened("#4E1D3B"), "#4e1d3b");
});

Deno.test("tone: a pale swatch ends deep, muted and of its own hue", () => {
  for (const pale of ["#E6EBB2", "#F4EFEB", "#EFDB68", "#EAD8A7"]) {
    const tone = deepened(pale)!;
    assert(
      contrastWithWhite(tone) >= WHITE_CONTRAST_MIN,
      `${pale} -> ${tone} is too light`,
    );
    // Not left black or washed out: still a colour a card can wear.
    assert(contrastWithWhite(tone) < 9, `${pale} -> ${tone} is too dark`);
  }
  // The hue is kept (within rounding of the steps).
  const lime = deepened("#E6EBB2")!;
  assert(Math.abs(hueOf(lime) - hueOf("#E6EBB2")) < 6, `hue moved: ${lime}`);
});

Deno.test("tone: every swatch of every palette reads with white", () => {
  let count = 0;
  for (const palette of Object.values(COLOR_CHOICES)) {
    for (const [, , swatch] of palette) {
      const tone = deepened(swatch)!;
      assert(contrastWithWhite(tone) >= WHITE_CONTRAST_MIN, `${swatch}`);
      count++;
    }
  }
  assert(count > 10, "palettes not read");
});

Deno.test("tone: a code that is not a colour is not deepened", () => {
  for (const bad of ["", "red", "#fff", "#12345g", "#1234567"]) {
    equal(deepened(bad), null);
  }
  equal(contrastWithWhite("nope"), 0);
});

Deno.test("tone: every kind has a fixed tone white reads on", () => {
  const kinds = [
    { category: "red_wine", category_key: "wine", style_key: "red_wine" },
    { category: "white_wine", category_key: "wine", style_key: "white_wine" },
    {
      category: "sparkling_wine",
      category_key: "wine",
      style_key: "sparkling_wine",
    },
    // A rosé is a wine of its own style.
    { category: "red_wine", category_key: "wine", style_key: "rose_wine" },
    { category: "whisky", category_key: "whisky", style_key: null },
    { category: "sake", category_key: "sake", style_key: null },
    {
      category: "korean_traditional",
      category_key: "korean_traditional",
      style_key: "takju",
    },
    { category: "other", category_key: "other", style_key: null },
  ];
  const tones = kinds.map(kindTone);
  for (const tone of tones) {
    assert(/^#[0-9a-f]{6}$/.test(tone), tone);
    assert(contrastWithWhite(tone) >= WHITE_CONTRAST_MIN, `${tone} too light`);
  }
  // Each kind has its own tone, except white and sparkling which share one.
  equal(new Set(tones).size, 7);
  equal(tones[1], tones[2]);
});

Deno.test("tone: a chosen look wins over the kind; none falls back to the kind", () => {
  const whisky = {
    category: "whisky",
    category_key: "whisky",
    style_key: null,
  };
  equal(shareTone("#801323", whisky), "#801323");
  equal(shareTone(undefined, whisky), kindTone(whisky));
  equal(shareTone("not a colour", whisky), kindTone(whisky));
});

Deno.test("tones: the palette and every card's tones read white, default first, none twice", () => {
  for (const tone of TONE_PALETTE) {
    assert(contrastWithWhite(tone) >= WHITE_CONTRAST_MIN, `${tone} too light`);
  }
  equal(
    new Set(TONE_PALETTE.map((tone) => tone.toLowerCase())).size,
    TONE_PALETTE.length,
  );
  const own = shareTones("#801323");
  equal(own[0], "#801323");
  equal(own.length, TONE_PALETTE.length + 1);
  // A default already in the palette is not listed twice, whatever its case.
  const dup = shareTones("#6B1D2E");
  equal(dup[0], "#6B1D2E");
  equal(dup.length, TONE_PALETTE.length);
  for (const tone of own) {
    assert(contrastWithWhite(tone) >= WHITE_CONTRAST_MIN, tone);
  }
});
