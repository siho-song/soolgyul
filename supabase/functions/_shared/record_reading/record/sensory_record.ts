import type { Strength } from "../../catalog/product_facts.ts";
import type { WineComposition } from "../wine_composition.ts";
// One record as the 술결 카드 생성 파이프라인 takes it: the reader's gauges and
// aromas and the product they were about. record/record_builder.ts builds it
// from a request and the catalog; record_reading/read_record.ts reads the answers and looks the
// bottle up.
import type { AlcoholCategory } from "../../contract.ts";
import type { GaugeAxis } from "../facts/facts.ts";

export type SensoryScore = 1 | 2 | 3 | 4 | 5;
export type SensoryDimension =
  | "sweetness"
  | "acidity"
  | "bitterness"
  | "body"
  | "viscosity"
  | "astringency"
  | "carbonation"
  | "alcohol_presence"
  | "aroma_intensity"
  | "flavour_clarity"
  | "finish_length"
  | "finish_character";

/** One gauge the reader set: the step felt, and how it was taken. */
export type SensoryGauge = {
  axis: GaugeAxis;
  level: SensoryScore;
  reaction: "liked" | "burden";
  answerRef: string;
  /**
   * Answered under the first questionnaire, which asked no step: [level] is
   * the middle and stands for nothing, and only the bottle's own number
   * places the answer (questionnaire_v1.ts).
   */
  stepless?: true;
};

/** One aroma picked on the nose, and how it was taken. */
export type SensoryAroma = {
  key: string;
  reaction: "liked" | "burden";
  answerRef: string;
};

export type SensoryProductDescriptor = {
  key: string;
  label: string;
  section: "aroma" | "palate" | "texture" | "finish";
  family: string;
  traits: readonly string[];
  evidenceRefs: readonly string[];
};

export type SensoryProduct = {
  name: string;
  /** null when the catalog item carries no category key. */
  category: AlcoholCategory | null;
  styleKey: string | null;
  /** The catalog's region key (fr_champagne_cote_des_blancs), which every reading of the place goes by. */
  regionKey?: string | null;
  abv: number | null;
  abvRange?: Extract<Strength, { kind: "range" }>;
  ricePolishingPercent?: number;
  wine?: WineComposition;
  ingredients?: readonly string[];
  /** Catalog order is retained independently of the stated blend. */
  grapeVarietyKeys?: readonly string[];
  /** Verified label text only. Never use it as a grape profile or a blend. */
  grapeLabels?: Readonly<Record<string, string>>;
  /** Production process keys of the product, when the catalog states them. */
  processes?: readonly string[];
  /** Subset supplied by the producer's shared methods rather than this bottle. */
  producerProcesses?: readonly string[];
  /** The maker's name, the year of the harvest and the stated age, when the catalog states them. */
  producer?: string | null;
  /** The maker's dictionary key, where the catalog links one. */
  producerKey?: string | null;
  vintageYear?: number | null;
  ageStatementYears?: number | null;
  levels: Readonly<Partial<Record<SensoryDimension, SensoryScore>>>;
  levelRefs?: Readonly<Partial<Record<SensoryDimension, readonly string[]>>>;
  /**
   * Where each level came from (the catalog's level_sources grades): a value
   * read for this bottle or one copied from the kind's table.
   */
  levelSources?: Readonly<Partial<Record<SensoryDimension, number>>>;
  descriptors: readonly SensoryProductDescriptor[];
};

export type SensoryRecord = {
  recordRef: string;
  /** Only v1 asked for positive reactions explicitly. */
  explicitLikes?: true;
  product: SensoryProduct;
  revisit: {
    intent:
      | "want_again"
      | "would_accept_again"
      | "do_not_want_again"
      | "unknown"
      | null;
    answerRefs: readonly string[];
  };
  /** The answered gauges the drink is asked, in the order of the axes. */
  gauges: readonly SensoryGauge[];
  /** The picked aromas, in key order. */
  aromas: readonly SensoryAroma[];
};
