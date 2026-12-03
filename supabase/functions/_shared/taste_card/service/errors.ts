// The errors the card service throws, kept apart from the engine so the
// shared error mapper can tell them apart without loading the card engine.

/** The request body does not follow the wire contract. */
export class TasteCardContractError extends Error {
  constructor(public readonly code: string, public readonly path: string) {
    super(`${code}:${path}`);
    this.name = "TasteCardContractError";
  }
}

/** The conversion token in the request is missing, forged or expired. */
export class ConversionTokenError extends Error {
  constructor(public readonly code: string) {
    super(code);
    this.name = "ConversionTokenError";
  }
}

/** A gate or rule of the card flow refused the request. */
export class TasteCardOrchestrationError extends Error {
  constructor(public readonly code: string, message = code) {
    super(message);
    this.name = "TasteCardOrchestrationError";
  }
}

/**
 * A visitor without an account has made every card its limits allow for
 * now. [retry_at] is when the next one may be made (ISO 8601, UTC), or null
 * when the database did not say.
 */
export class AnonymousGenerationLimitError extends TasteCardOrchestrationError {
  constructor(public readonly retry_at: string | null) {
    super("anonymous_generation_limit_reached");
    this.name = "AnonymousGenerationLimitError";
  }
}

/**
 * A store call failed, or what it returned does not read. The code is the
 * database's (SQLSTATE) when it gave one. `transient` when trying again later
 * may succeed: a timeout, a dropped connection, an unavailable server.
 * [details] is the refusal's detail, when the database gave one.
 */
export class TasteCardRepositoryError extends Error {
  constructor(
    public readonly code: string,
    message = code,
    public readonly transient = false,
    public readonly details?: string,
  ) {
    super(message);
    this.name = "TasteCardRepositoryError";
  }
}
