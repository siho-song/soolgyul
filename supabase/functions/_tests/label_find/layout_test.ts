// How a photo's lines split into the labels and list entries they belong to.
import { same } from "../helpers/assert.ts";
import {
  groupLines,
  type LabelGroup,
  withoutRepeats,
} from "../../_shared/label_find/layout.ts";
import { line } from "./helpers.ts";

const at = (
  text: string,
  left: number,
  top: number,
  { width = 0.3, height = 0.02, confidence = 1 } = {},
) => line(text, { left, top, width, height, confidence });
const texts = (groups: LabelGroup[]) =>
  groups.map((group) => group.lines.map((one) => one.text));

Deno.test("layout: a neck sticker over a label is the same bottle, its name in the largest letters", () => {
  const groups = groupLines([
    at("JAMESSUCKLING.COM", 0.40, 0.10, { width: 0.2, height: 0.012 }),
    at("VIU MANENT", 0.30, 0.40, { width: 0.4, height: 0.06 }),
    at("SINGLE VINEYARD", 0.36, 0.50, { width: 0.28 }),
    at("CABERNET SAUVIGNON", 0.34, 0.54, { width: 0.32 }),
  ]);
  same(texts(groups), [[
    "JAMESSUCKLING.COM",
    "VIU MANENT",
    "SINGLE VINEYARD",
    "CABERNET SAUVIGNON",
  ]]);
  const [label] = groups;
  same(label.listEntry, false);
  same(label.nameTiers[0].map((one) => one.text), ["VIU MANENT"]);
  same(label.nameTiers.at(-1)!.length, 4);
  same(label.largestFirst[0].text, "VIU MANENT");
});

Deno.test("layout: bottles side by side are groups of their own, and small print far under a name is its label", () => {
  same(
    texts(groupLines([
      at("four seasons", 0.05, 0.40, { width: 0.35, height: 0.05 }),
      at("Cabernet Sauvignon", 0.08, 0.48),
      at("Cono Sur", 0.60, 0.38, { width: 0.35, height: 0.05 }),
      at("BICICLETA", 0.62, 0.46),
    ])),
    [["Cono Sur", "BICICLETA"], ["four seasons", "Cabernet Sauvignon"]],
  );
  same(
    texts(groupLines([
      at("Cono Sur", 0.30, 0.18, { width: 0.4, height: 0.06 }),
      at("BICICLETA", 0.35, 0.26),
      at("CABERNET SAUVIGNON", 0.33, 0.48, { width: 0.34 }),
    ])),
    [["Cono Sur", "BICICLETA", "CABERNET SAUVIGNON"]],
  );
});

Deno.test("layout: lines starting at one edge in one size are a list, one entry a line", () => {
  const names = [
    "- 덕혼 디코이 까베르네 소비뇽",
    "Duckhorn Decoy Cabernet Sauvignon, 미국)",
    "- 서브미션 까베르네 소비뇽",
    "Submission Cabernet Sauvignon, 미국)",
    "- 오이스터 베이 쇼비뇽 블랑",
    "Oyster Bay Sauvignon Blanc, 뉴질랜드)",
  ];
  const groups = groupLines([
    at("WINE LIST", 0.35, 0.10, { height: 0.04 }),
    ...names.map((name, index) =>
      at(name, index % 2 === 0 ? 0.21 : 0.23, 0.20 + index * 0.03, {
        width: 0.012 * name.length,
      })
    ),
    at("B 89.0", 0.72, 0.20, { width: 0.06 }),
  ]);
  const entries = groups.filter((group) => group.listEntry);
  same(entries.length, 7);
  same(entries.every((entry) => entry.lines.length === 1), true);
  // The price column is not part of the list of names.
  same(
    groups.filter((group) => !group.listEntry).map((group) =>
      group.lines[0].text
    ),
    ["B 89.0"],
  );
});

Deno.test("layout: centred lines, or lines of sizes of their own, that share an edge are a label", () => {
  const centred = groupLines([
    at("ROBERT MONDAVI", 0.39, 0.53, { width: 0.22, height: 0.036 }),
    at("PRIVATE SELECTION", 0.41, 0.56, { width: 0.19, height: 0.031 }),
    at("BOURBON", 0.45, 0.61, { width: 0.10 }),
    at("BARREL-AGED", 0.44, 0.62, { width: 0.13 }),
    at("CABERNET SAUVIGNON", 0.41, 0.64, { width: 0.20, height: 0.028 }),
    at("CALIFORNIA 2021", 0.45, 0.67, { width: 0.11 }),
  ]);
  same([centred.length, centred[0].listEntry, centred[0].lines.length], [
    1,
    false,
    6,
  ]);
  const sized = groupLines([
    at("CAPILLA", 0.305, 0.38, { width: 0.14, height: 0.035 }),
    at("VIU MANENT.", 0.30, 0.61, { width: 0.34, height: 0.055 }),
    at("SINGLE VINEYARD", 0.33, 0.67, { width: 0.24, height: 0.028 }),
    at("CABERNET SAUVIGNON", 0.30, 0.75, { width: 0.33, height: 0.04 }),
    at("VALLE DE COLCHAGUA", 0.305, 0.80, { width: 0.29, height: 0.05 }),
  ]);
  same([sized.length, sized[0].listEntry, sized[0].lines.length], [
    1,
    false,
    5,
  ]);
});

Deno.test("layout: two reads of one place keep the surer, and both when as sure", () => {
  same(
    withoutRepeats([
      at("ROBERT MONDAM", 0.3, 0.5),
      at("ROBERT MONDAVI", 0.3, 0.5),
      at("ROBERT MONDAVI", 0.3, 0.5),
    ]).map((one) => one.text),
    ["ROBERT MONDAM", "ROBERT MONDAVI"],
  );
  same(
    withoutRepeats([
      at("EwMark", 0.3, 0.5, { confidence: 0.3 }),
      at("Mark", 0.31, 0.5),
      at("WHISKY", 0.3, 0.6),
      at("  ", 0.3, 0.7),
    ]).map((one) => one.text),
    ["Mark", "WHISKY"],
  );
});
