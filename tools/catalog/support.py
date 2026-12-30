"""Small deterministic helpers shared by retained catalog maintenance tools."""

from __future__ import annotations

import json
import uuid
from typing import Any, Iterable, Mapping


_CATALOG_NAMESPACE = uuid.UUID("3b1a1384-30e4-5bb2-a4ec-84927373a8be")


def canonical_json(value: Any) -> str:
    return json.dumps(
        value,
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    )


def jsonl_bytes(rows: Iterable[Mapping[str, Any]]) -> bytes:
    return "".join(canonical_json(row) + "\n" for row in rows).encode("utf-8")


def stable_database_uuid(entity_type: str, external_id: str) -> str:
    if not entity_type or not external_id:
        raise ValueError("entity_type and external_id are required")
    return str(uuid.uuid5(_CATALOG_NAMESPACE, f"{entity_type}:{external_id}"))


def _unique_fields(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON field: {key}")
        result[key] = value
    return result


def read_json(line):
    """Read submitted data without last-key-wins or non-finite numeric values."""
    def finite(token):
        import math

        number = float(token)
        if not math.isfinite(number):
            raise ValueError("non-finite JSON number")
        return number

    return json.loads(line, object_pairs_hook=_unique_fields, parse_constant=finite, parse_float=finite)
