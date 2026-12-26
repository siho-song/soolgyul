import type { TasteCardAuthContext } from "../../auth.ts";
import { canonicalJson, sha256Hex, stableId } from "../../canonical.ts";
import {
  buildSensoryRecord,
  categoryLabel,
} from "../../record_reading/record/record_builder.ts";
import { withCardTerms } from "../writing/help_balloons.ts";
import { withAromaKeys, withNoteWords } from "../summary/note_redraw.ts";
import { CARD_ENGINE_VERSION, writeCard } from "../writing/card_text.ts";
import { lookOffered, withLookChosen, writeNote } from "../summary/note.ts";
import type { SensoryRecord } from "../../record_reading/record/sensory_record.ts";
import {
  anonymousSessionDigest,
  assertVisitorTicket,
  type ConversionTokenSigner,
} from "./conversion_token.ts";
import {
  attemptRefFor,
  type CatalogMatch,
  type TasteCardAttempt,
  type TasteCardPrincipal,
  type TasteCardRepository,
  type TasteCardSnapshot,
} from "./repository.ts";
import {
  SENSORY_QUESTIONNAIRE_VERSION,
  sensoryOption,
  SensoryQuestionnaireError,
  validateSensoryAnswers,
  validateStageAromas,
  verifySensoryRegistry,
} from "../../record_reading/record/questionnaire.ts";
import {
  ConversionTokenError,
  TasteCardOrchestrationError,
  TasteCardRepositoryError,
} from "./errors.ts";
import {
  type AnonymousTasteCardConversionRequest,
  type CreateTasteCardResultRequest,
  type CreateTasteCardResultResponse,
  type QuestionnaireAnswerInput,
  type RecordLook,
  type RetryableErrorCode,
  TASTE_CARD_WIRE_SCHEMA_VERSION,
  type TasteCardNote,
  type TasteCardResultEnvelope,
  type TasteCardView,
} from "./types.ts";

export type TasteCardOrchestratorDependencies = {
  repository: TasteCardRepository;
  token_signer: ConversionTokenSigner;
  now?: () => Date;
  random_uuid?: () => string;
};

/** Anonymous results live 30 days from the first server receipt. */
const ANONYMOUS_RESULT_RETENTION_MS = 30 * 24 * 60 * 60 * 1000;

/** What the store answers a claim of a card it will not hand over. */
const CLAIM_REFUSALS = new Set([
  "anonymous_result_claimed",
  "anonymous_result_expired",
]);

/** How long a caller waits before retrying after a transient catalog failure. */
const RETRY_AFTER_MS = 30_000;

/** The stored view with the dictionary's explanations of its words attached. */
function explained(stored: TasteCardResultEnvelope): TasteCardResultEnvelope {
  return {
    ...stored,
    view: withAromaKeys(withNoteWords(withCardTerms(stored.view))),
  };
}

export async function createTasteCardResult(
  dependencies: TasteCardOrchestratorDependencies,
  request: CreateTasteCardResultRequest,
  auth: TasteCardAuthContext | null,
  clientAddressDigest: string | null = null,
  adCampaign: string | null = null,
  webOrigin = false,
): Promise<CreateTasteCardResultResponse> {
  const now = dependencies.now ?? (() => new Date());
  const randomUuid = dependencies.random_uuid ?? (() => crypto.randomUUID());
  const principal = await principalFor(
    request,
    auth,
    clientAddressDigest,
    adCampaign,
    webOrigin,
  );
  const userName = await assertPrincipalReady(dependencies, principal);
  const requestDigest = await sha256Hex(canonicalJson(request));
  let attempt = await dependencies.repository.findAttempt(
    principal,
    request.idempotency_key,
  );
  if (attempt && attempt.request_digest !== requestDigest) {
    throw new TasteCardOrchestrationError("idempotency_conflict");
  }
  if (attempt?.state === "final") {
    return await replayFinal(dependencies, request, principal, attempt, now);
  }
  if (
    attempt?.state === "retryable" && attempt.retry_after !== null &&
    Date.parse(attempt.retry_after) > now().getTime()
  ) {
    return retryableResponse(attempt, now());
  }

  let createdHere = false;
  if (!attempt) {
    // Checked before the attempt exists, so a request that can never make a
    // card leaves no row and uses up none of the caller's attempts.
    await assertQuestionnaire(request);
    const input = {
      attempt_ref: await attemptRefFor(principal, request.idempotency_key),
      principal,
      idempotency_key: request.idempotency_key,
      request_digest: requestDigest,
      reserved_record_id: randomUuid(),
      reserved_result_summary_id: randomUuid(),
    };
    attempt = await dependencies.repository.beginAttempt(input);
    if (attempt.request_digest !== requestDigest) {
      throw new TasteCardOrchestrationError("idempotency_conflict");
    }
    createdHere = attempt.reserved_record_id === input.reserved_record_id;
  }
  if (attempt.state === "final") {
    return await replayFinal(dependencies, request, principal, attempt, now);
  }
  if (
    attempt.state === "processing" && !createdHere &&
    now().getTime() - Date.parse(attempt.updated_at) < 60_000
  ) {
    return {
      state: "retryable",
      idempotency_key: request.idempotency_key,
      attempt_ref: attempt.attempt_ref,
      error_code: "engine_temporarily_unavailable",
      retry_after_ms: 1000,
    };
  }

  return await generateCard(
    dependencies,
    request,
    principal,
    attempt,
    { userName, requestDigest },
    now,
  );
}

/** The card an attempt already finished, as the first answer gave it. */
async function replayFinal(
  dependencies: TasteCardOrchestratorDependencies,
  request: CreateTasteCardResultRequest,
  principal: TasteCardPrincipal,
  attempt: TasteCardAttempt,
  now: () => Date,
): Promise<CreateTasteCardResultResponse> {
  const stored = await dependencies.repository.getResultForAttempt(
    attempt.attempt_ref,
  );
  // The reader deleted the card since; the attempt has nothing to give back.
  if (stored === null) {
    throw new TasteCardOrchestrationError("result_not_found");
  }
  return {
    state: "final",
    result: await restoreConversionForReplay(
      dependencies,
      request,
      principal,
      attempt,
      stored,
      now(),
    ),
  };
}

/** Writes the card for an open attempt and stores it as the final result. */
async function generateCard(
  dependencies: TasteCardOrchestratorDependencies,
  request: CreateTasteCardResultRequest,
  principal: TasteCardPrincipal,
  attempt: TasteCardAttempt,
  { userName, requestDigest }: {
    userName: string | null;
    requestDigest: string;
  },
  now: () => Date,
): Promise<CreateTasteCardResultResponse> {
  // An attempt opened under the questionnaire before, tried again after it
  // was retired: no card can be written from its answers, so it ends here.
  await assertQuestionnaire(request);
  const requested = request.alcohol_identification;
  const catalog: CatalogMatch = await dependencies.repository.loadCatalog(
    requested.alcohol_item_id,
    requested.vintage_year ?? null,
  );
  if (catalog.status === "unavailable_transient") {
    return await markRetryable(
      dependencies,
      attempt,
      "catalog_unavailable",
      now(),
    );
  }
  // An item the catalog cannot serve (unpublished since the search) has no
  // product to write a card from; the reader searches again.
  if (catalog.status === "unidentified") {
    throw new TasteCardOrchestrationError("catalog_item_not_found");
  }
  const product = catalog.product;
  // The name comes from the catalog; the caller's copy of it is not kept.
  const identification = { ...requested, alcohol_name_snapshot: catalog.name };
  const record = buildSensoryRecord(
    attempt.reserved_record_id,
    request.answers,
    product,
  );
  const card = writeCard(record);
  const snapshot: TasteCardSnapshot = {
    engine_version: CARD_ENGINE_VERSION,
    record,
  };
  const snapshotRef = await stableId("taste-card-snapshot-v3", snapshot);
  const generatedAt = now().toISOString();
  const view = renderView({
    record,
    card,
    catalog,
    name: identification.alcohol_name_snapshot,
    userName,
    image: request.photo_asset_id !== null
      ? { source: "user_photo", reference: request.photo_asset_id }
      : catalogImage(catalog),
    snapshotRef,
    generatedAt,
  });
  const issued = principal.kind === "anonymous"
    ? await issueConversion(
      dependencies,
      attempt,
      principal.anonymous_session_digest,
      {
        result_id: attempt.reserved_result_summary_id,
        snapshot_ref: snapshotRef,
      },
      now(),
    )
    : null;
  const stored = await dependencies.repository.finalizeGeneration({
    wire_schema_version: TASTE_CARD_WIRE_SCHEMA_VERSION,
    attempt_ref: attempt.attempt_ref,
    principal,
    request_digest: requestDigest,
    request,
    alcohol_identification: { ...identification },
    snapshot_ref: snapshotRef,
    engine_version: CARD_ENGINE_VERSION,
    semantic_snapshot: snapshot,
    rendered_view: view,
    look: view.note ? lookOffered(view.note, request.look) : {},
    generated_at: generatedAt,
    conversion_key_version: issued
      ? dependencies.token_signer.key_version
      : null,
    conversion_expires_at: issued?.expires_at ?? null,
  });
  if (
    stored.result_id !== attempt.reserved_result_summary_id ||
    stored.snapshot_ref !== snapshotRef ||
    stored.view.metadata.snapshot_ref !== snapshotRef
  ) {
    throw new TasteCardOrchestrationError("persisted_identity_mismatch");
  }
  return {
    state: "final",
    result: issued === null
      ? { ...explained(stored), ownership_state: "saved", conversion: null }
      : {
        ...explained(stored),
        ownership_state: "anonymous",
        conversion: {
          anonymous_session_id: request.anonymous_session_id!,
          conversion_token: issued.token,
        },
      },
  };
}

type ReadyCatalog = Extract<CatalogMatch, { status: "ready" }>;

function catalogImage(
  catalog: ReadyCatalog,
): TasteCardView["product"]["image_reference"] {
  return catalog.image_reference !== null
    ? { source: "catalog", reference: catalog.image_reference }
    : null;
}

/** The card as it is stored and shown: the drink's head, the written parts and the note. */
function renderView(input: {
  record: SensoryRecord;
  card: ReturnType<typeof writeCard>;
  catalog: ReadyCatalog;
  name: string;
  userName: string | null;
  image: TasteCardView["product"]["image_reference"];
  snapshotRef: string;
  generatedAt: string;
}): TasteCardView {
  const { record, card, catalog } = input;
  return {
    product: {
      drink_name_snapshot: input.name,
      user_name: input.userName,
      image_reference: input.image,
      category_label: categoryLabel(catalog.product.category),
      style_label: catalog.style_label,
      abv_percent: catalog.abv_percent,
    },
    bite: {
      nickname: card.nickname,
      tags: card.tags.map((t) => ({ ...t })),
      summary: card.summary,
      brief: card.brief,
      guide: null,
    },
    positive: card.positive,
    burden: card.burden,
    balanced: [],
    note: writeNote(record, card.reading, catalog.bottle),
    metadata: {
      snapshot_ref: input.snapshotRef,
      schema_version: 3,
      engine_version: CARD_ENGINE_VERSION,
      generated_at: input.generatedAt,
      generated_from_record_ref: record.recordRef,
    },
  };
}

/**
 * Writes one of the account's saved cards again from answers the member
 * corrected. [answers] are the
 * questions that changed; the record's other answers stay as they were.
 * Answers that say what the record already holds change nothing.
 */
export async function reviseOwnedTasteCard(
  dependencies: Pick<TasteCardOrchestratorDependencies, "repository" | "now">,
  resultId: string,
  answers: readonly QuestionnaireAnswerInput[],
  auth: TasteCardAuthContext,
): Promise<TasteCardResultEnvelope> {
  const { repository } = dependencies;
  const profile = await repository.getProfileGate(auth.user_id);
  if (!profile.active) {
    throw new TasteCardOrchestrationError("active_account_required");
  }
  const stored = await repository.getOwnedResult(resultId, auth.user_id);
  const recordId = stored?.record_id ?? null;
  const held = recordId && await repository.loadRecordAnswers(recordId);
  if (!stored || !recordId || !held) {
    throw new TasteCardOrchestrationError("result_not_found");
  }
  const saved = (card: TasteCardResultEnvelope): TasteCardResultEnvelope => ({
    ...explained(card),
    ownership_state: "saved",
    conversion: null,
  });
  const merged = mergedAnswers(held.answers, answers);
  // A record answered under another questionnaire cannot be re-answered
  // question by question under this one: it keeps the card it has.
  await assertQuestionnaire({
    questionnaire_version: held.questionnaire_version,
    answers: merged,
  });
  if (sameAnswers(held.answers, merged)) return saved(stored);

  const catalog = await catalogToRewrite(repository, stored);
  const record = buildSensoryRecord(recordId, merged, catalog.product);
  const card = writeCard(record);
  const snapshot: TasteCardSnapshot = {
    engine_version: CARD_ENGINE_VERSION,
    record,
  };
  const snapshotRef = await stableId("taste-card-snapshot-v3", snapshot);
  const held_image = stored.view.product.image_reference;
  let revised: TasteCardResultEnvelope;
  try {
    revised = await repository.reviseCard({
      wire_schema_version: TASTE_CARD_WIRE_SCHEMA_VERSION,
      result_id: resultId,
      user_id: auth.user_id,
      base_snapshot_ref: stored.snapshot_ref,
      answers: merged,
      snapshot_ref: snapshotRef,
      engine_version: CARD_ENGINE_VERSION,
      semantic_snapshot: snapshot,
      rendered_view: renderView({
        record,
        card,
        catalog,
        name: catalog.name,
        userName: stored.view.product.user_name,
        // The reader's own photo stays; a catalog photo is the current one.
        image: held_image?.source === "user_photo"
          ? held_image
          : catalogImage(catalog),
        snapshotRef,
        generatedAt: (dependencies.now ?? (() => new Date()))().toISOString(),
      }),
    });
  } catch (error) {
    if (
      error instanceof TasteCardRepositoryError &&
      error.message === "revision_conflict"
    ) {
      throw new TasteCardOrchestrationError("revision_conflict");
    }
    throw error;
  }
  return saved(revised);
}

/** The catalog's bottle a saved card is written again from. */
async function catalogToRewrite(
  repository: TasteCardRepository,
  stored: TasteCardResultEnvelope,
): Promise<ReadyCatalog> {
  const catalog = await repository.loadCatalog(
    stored.alcohol_identification.alcohol_item_id,
    stored.alcohol_identification.vintage_year ?? null,
  );
  if (catalog.status === "unavailable_transient") {
    throw new TasteCardOrchestrationError("catalog_unavailable");
  }
  // An item the catalog no longer serves has no product to write from.
  if (catalog.status === "unidentified") {
    throw new TasteCardOrchestrationError("catalog_item_not_found");
  }
  return catalog;
}

/**
 * The note one of the account's saved cards would have once written again
 * from the answers the member corrected ([answers], the questions that
 * changed), as the card's note is served: what the note shows while the
 * corrections wait to be sent. Nothing is stored.
 */
export async function previewOwnedTasteCardNote(
  dependencies: Pick<TasteCardOrchestratorDependencies, "repository">,
  resultId: string,
  answers: readonly QuestionnaireAnswerInput[],
  auth: TasteCardAuthContext,
): Promise<{ note: TasteCardNote | null }> {
  const { repository } = dependencies;
  const profile = await repository.getProfileGate(auth.user_id);
  if (!profile.active) {
    throw new TasteCardOrchestrationError("active_account_required");
  }
  const stored = await repository.getOwnedResult(resultId, auth.user_id);
  const recordId = stored?.record_id ?? null;
  const held = recordId && await repository.loadRecordAnswers(recordId);
  if (!stored || !recordId || !held) {
    throw new TasteCardOrchestrationError("result_not_found");
  }
  const merged = mergedAnswers(held.answers, answers);
  await assertQuestionnaire({
    questionnaire_version: held.questionnaire_version,
    answers: merged,
  });
  if (sameAnswers(held.answers, merged) || !stored.view.note) {
    return { note: explained(stored).view.note ?? null };
  }
  const catalog = await catalogToRewrite(repository, stored);
  const record = buildSensoryRecord(recordId, merged, catalog.product);
  const note = withLookChosen(
    writeNote(record, writeCard(record).reading, catalog.bottle),
    lookChosen(stored.view.note),
  );
  return {
    note: explained({ ...stored, view: { ...stored.view, note } }).view.note ??
      null,
  };
}

/** The look [note] has marked on its groups. */
function lookChosen(note: TasteCardNote): RecordLook {
  const look: RecordLook = {};
  for (const group of note.appearance?.groups ?? []) {
    if (group.chosen !== undefined) look[group.key] = group.chosen;
  }
  return look;
}

/** The record's answers with the questions in [changed] answered anew. */
function mergedAnswers(
  held: readonly QuestionnaireAnswerInput[],
  changed: readonly QuestionnaireAnswerInput[],
): QuestionnaireAnswerInput[] {
  const merged = new Map(held.map((answer) => [answer.question_key, answer]));
  for (const answer of changed) {
    // A question answered with nothing is one left unanswered.
    if (answer.selected_option_keys.length === 0) {
      merged.delete(answer.question_key);
    } else merged.set(answer.question_key, answer);
  }
  return [...merged.values()];
}

/** Whether two answer sets choose the same options of the same questions. */
function sameAnswers(
  a: readonly QuestionnaireAnswerInput[],
  b: readonly QuestionnaireAnswerInput[],
): boolean {
  const canonical = (answers: readonly QuestionnaireAnswerInput[]) =>
    JSON.stringify(
      answers
        .map((answer) =>
          [
            answer.question_key,
            [...answer.selected_option_keys].sort(),
          ] as const
        )
        .sort(([x], [y]) => x < y ? -1 : x > y ? 1 : 0),
    );
  return canonical(a) === canonical(b);
}

export async function convertAnonymousTasteCard(
  dependencies: TasteCardOrchestratorDependencies,
  request: AnonymousTasteCardConversionRequest,
  auth: TasteCardAuthContext,
): Promise<TasteCardResultEnvelope> {
  const profile = await dependencies.repository.getProfileGate(auth.user_id);
  if (!profile.active) {
    throw new TasteCardOrchestrationError("active_account_required");
  }
  if (!profile.complete_adult_profile) {
    throw new TasteCardOrchestrationError("complete_profile_required");
  }
  const sessionDigest = await anonymousSessionDigest(
    request.anonymous_session_id,
  );
  const claims = await dependencies.token_signer.verify(
    request.conversion_token,
  ).catch((error) => {
    // A week past the card the ticket no longer opens: the member is told
    // so, not that something failed.
    if (
      error instanceof ConversionTokenError &&
      error.code === "conversion_token_expired"
    ) {
      throw new TasteCardOrchestrationError("anonymous_result_expired");
    }
    throw error;
  });
  if (
    claims.result_id !== request.result_id ||
    claims.anonymous_session_digest !== sessionDigest
  ) {
    throw new TasteCardOrchestrationError("conversion_token_claim_mismatch");
  }
  const result = await dependencies.repository.convertAnonymousTasteCard({
    user_id: auth.user_id,
    result_id: request.result_id,
    snapshot_ref: claims.snapshot_ref,
    anonymous_session_digest: sessionDigest,
    idempotency_key: request.idempotency_key,
  }).catch((error) => {
    // The store's two refusals the member is told apart: another account
    // took the card already, or its week to be taken has passed.
    if (
      error instanceof TasteCardRepositoryError &&
      CLAIM_REFUSALS.has(error.message)
    ) {
      throw new TasteCardOrchestrationError(error.message);
    }
    throw error;
  });
  if (result.snapshot_ref !== claims.snapshot_ref) {
    throw new TasteCardOrchestrationError("converted_snapshot_mismatch");
  }
  return { ...explained(result), ownership_state: "saved", conversion: null };
}

/**
 * A visitor's card read again by its ticket, on another screen than the one
 * it was made on (the phone that scanned the computer's code): the same card
 * and ticket the visitor had, so it goes on to the app from there. A card a
 * member has taken is not shown to the ticket any more.
 */
export async function openVisitorTasteCard(
  dependencies: Pick<
    TasteCardOrchestratorDependencies,
    "repository" | "token_signer"
  >,
  ticket: {
    result_id: string;
    anonymous_session_id: string;
    conversion_token: string;
  },
): Promise<TasteCardResultEnvelope> {
  await assertVisitorTicket(dependencies.token_signer, {
    resultId: ticket.result_id,
    sessionId: ticket.anonymous_session_id,
    ticket: ticket.conversion_token,
  });
  const attempt = await dependencies.repository.findVisitorAttempt(
    await anonymousSessionDigest(ticket.anonymous_session_id),
    ticket.result_id,
  );
  const stored = attempt
    ? await dependencies.repository.getResultForAttempt(attempt.attempt_ref)
    : null;
  if (!stored) throw new TasteCardOrchestrationError("result_not_found");
  if (stored.ownership_state === "saved") {
    throw new TasteCardOrchestrationError("anonymous_result_claimed");
  }
  return {
    ...explained(stored),
    ownership_state: "anonymous",
    conversion: {
      anonymous_session_id: ticket.anonymous_session_id,
      conversion_token: ticket.conversion_token,
    },
  };
}

/** Deletes the record behind one of the account's saved cards. */
export async function deleteOwnedTasteCardRecord(
  dependencies: Pick<TasteCardOrchestratorDependencies, "repository">,
  resultId: string,
  auth: TasteCardAuthContext,
): Promise<{ deleted: true }> {
  const profile = await dependencies.repository.getProfileGate(auth.user_id);
  if (!profile.active) {
    throw new TasteCardOrchestrationError("active_account_required");
  }
  const deleted = await dependencies.repository.deleteOwnedRecord(
    resultId,
    auth.user_id,
  );
  if (!deleted) throw new TasteCardOrchestrationError("result_not_found");
  return { deleted: true };
}

export async function getOwnedTasteCardResult(
  dependencies: Pick<TasteCardOrchestratorDependencies, "repository">,
  resultId: string,
  auth: TasteCardAuthContext,
): Promise<TasteCardResultEnvelope> {
  const profile = await dependencies.repository.getProfileGate(auth.user_id);
  if (!profile.active) {
    throw new TasteCardOrchestrationError("active_account_required");
  }
  const result = await dependencies.repository.getOwnedResult(
    resultId,
    auth.user_id,
  );
  if (!result) throw new TasteCardOrchestrationError("result_not_found");
  return { ...explained(result), ownership_state: "saved", conversion: null };
}

/**
 * What one of the account's saved records was answered with, for the member
 * to correct. `revisable` is false for a record answered under another
 * questionnaire: its answers cannot be re-answered under this one, so none
 * are given.
 */
export async function getOwnedTasteCardAnswers(
  dependencies: Pick<TasteCardOrchestratorDependencies, "repository">,
  resultId: string,
  auth: TasteCardAuthContext,
): Promise<{
  revisable: boolean;
  answers: Pick<
    QuestionnaireAnswerInput,
    "question_key" | "selected_option_keys"
  >[];
}> {
  const { repository } = dependencies;
  const profile = await repository.getProfileGate(auth.user_id);
  if (!profile.active) {
    throw new TasteCardOrchestrationError("active_account_required");
  }
  const stored = await repository.getOwnedResult(resultId, auth.user_id);
  const held = stored?.record_id
    ? await repository.loadRecordAnswers(stored.record_id)
    : null;
  if (!held) throw new TasteCardOrchestrationError("result_not_found");
  const revisable =
    held.questionnaire_version === SENSORY_QUESTIONNAIRE_VERSION;
  return {
    revisable,
    answers: revisable
      ? held.answers.map(({ question_key, selected_option_keys }) => ({
        question_key,
        // An aroma stored under a word since folded into another is given
        // as the one it is shown as, once.
        selected_option_keys: [
          ...new Set(
            selected_option_keys.map((key) =>
              sensoryOption(key)?.option_key ?? key
            ),
          ),
        ],
      }))
      : [],
  };
}

/** The questionnaire the request answered must be the one the server writes cards from. */
async function assertQuestionnaire(
  request: Pick<
    CreateTasteCardResultRequest,
    "questionnaire_version" | "answers" | "palate_aromas" | "finish_aromas"
  >,
): Promise<void> {
  if (request.questionnaire_version !== SENSORY_QUESTIONNAIRE_VERSION) {
    throw new TasteCardOrchestrationError("questionnaire_contract_invalid");
  }
  // A registry that fails its check is the server's fault: it is not caught
  // here and fails as an internal error.
  await verifySensoryRegistry();
  try {
    validateSensoryAnswers(request.answers);
    validateStageAromas(request.palate_aromas ?? []);
    validateStageAromas(request.finish_aromas ?? []);
  } catch (error) {
    if (error instanceof SensoryQuestionnaireError) {
      throw new TasteCardOrchestrationError(
        "sensory_questionnaire_invalid",
        error.message,
      );
    }
    throw error;
  }
}

async function markRetryable(
  dependencies: TasteCardOrchestratorDependencies,
  attempt: { attempt_ref: string; idempotency_key: string },
  errorCode: RetryableErrorCode,
  now: Date,
): Promise<CreateTasteCardResultResponse> {
  const retryAfter = new Date(now.getTime() + RETRY_AFTER_MS);
  await dependencies.repository.markRetryable({
    attempt_ref: attempt.attempt_ref,
    error_code: errorCode,
    retry_after: retryAfter.toISOString(),
  });
  return {
    state: "retryable",
    idempotency_key: attempt.idempotency_key,
    attempt_ref: attempt.attempt_ref,
    error_code: errorCode,
    retry_after_ms: RETRY_AFTER_MS,
  };
}

async function principalFor(
  request: CreateTasteCardResultRequest,
  auth: TasteCardAuthContext | null,
  clientAddressDigest: string | null,
  adCampaign: string | null,
  webOrigin: boolean,
): Promise<TasteCardPrincipal> {
  if (auth !== null) {
    if (request.anonymous_session_id !== null) {
      throw new TasteCardOrchestrationError(
        "authenticated_anonymous_session_forbidden",
      );
    }
    return { kind: "authenticated", user_id: auth.user_id };
  }
  if (request.anonymous_session_id === null) {
    throw new TasteCardOrchestrationError("anonymous_session_required");
  }
  return {
    kind: "anonymous",
    anonymous_session_digest: await anonymousSessionDigest(
      request.anonymous_session_id,
    ),
    client_address_digest: clientAddressDigest,
    ad_campaign: adCampaign,
    web_origin: webOrigin,
  };
}

/** Account gates apply to every request, including replays of stored results. */
async function assertPrincipalReady(
  dependencies: Pick<TasteCardOrchestratorDependencies, "repository">,
  principal: TasteCardPrincipal,
): Promise<string | null> {
  if (principal.kind === "anonymous") return null;
  const profile = await dependencies.repository.getProfileGate(
    principal.user_id,
  );
  if (!profile.active) {
    throw new TasteCardOrchestrationError("active_account_required");
  }
  if (!profile.complete_adult_profile) {
    throw new TasteCardOrchestrationError("complete_profile_required");
  }
  return profile.display_name;
}

/**
 * Issues a conversion token that never outlives the anonymous retention
 * window counted from the attempt's first receipt, so retries and token
 * refreshes cannot extend it (ADR-150).
 */
async function issueConversion(
  dependencies: TasteCardOrchestratorDependencies,
  attempt: { attempt_ref: string; created_at: string },
  anonymousSessionDigest: string,
  target: { result_id: string; snapshot_ref: string },
  now: Date,
): Promise<{ token: string; expires_at: string }> {
  const notAfter = new Date(
    Date.parse(attempt.created_at) + ANONYMOUS_RESULT_RETENTION_MS,
  );
  if (now.getTime() >= notAfter.getTime()) {
    throw new TasteCardOrchestrationError("anonymous_result_expired");
  }
  return await dependencies.token_signer.issue({
    result_id: target.result_id,
    snapshot_ref: target.snapshot_ref,
    anonymous_session_digest: anonymousSessionDigest,
  }, { not_after: notAfter });
}

async function restoreConversionForReplay(
  dependencies: TasteCardOrchestratorDependencies,
  request: CreateTasteCardResultRequest,
  principal: TasteCardPrincipal,
  attempt: { attempt_ref: string; created_at: string },
  stored: TasteCardResultEnvelope,
  now: Date,
): Promise<TasteCardResultEnvelope> {
  if (principal.kind === "authenticated") {
    return { ...explained(stored), ownership_state: "saved", conversion: null };
  }
  if (stored.ownership_state === "saved") {
    // A member already claimed this card; the anonymous session gets no
    // further proof for it.
    throw new TasteCardOrchestrationError("anonymous_result_claimed");
  }
  const issued = await issueConversion(
    dependencies,
    attempt,
    principal.anonymous_session_digest,
    { result_id: stored.result_id, snapshot_ref: stored.snapshot_ref },
    now,
  );
  await dependencies.repository.refreshConversionExpiry({
    attempt_ref: attempt.attempt_ref,
    conversion_key_version: dependencies.token_signer.key_version,
    conversion_expires_at: issued.expires_at,
  });
  return {
    ...explained(stored),
    ownership_state: "anonymous",
    conversion: {
      anonymous_session_id: request.anonymous_session_id!,
      conversion_token: issued.token,
    },
  };
}

function retryableResponse(
  attempt: NonNullable<Awaited<ReturnType<TasteCardRepository["findAttempt"]>>>,
  now: Date,
): CreateTasteCardResultResponse {
  return {
    state: "retryable",
    idempotency_key: attempt.idempotency_key,
    attempt_ref: attempt.attempt_ref,
    error_code: attempt.error_code ?? "engine_temporarily_unavailable",
    retry_after_ms: attempt.retry_after === null
      ? null
      : Math.max(0, Date.parse(attempt.retry_after) - now.getTime()),
  };
}
