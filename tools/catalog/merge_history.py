"""Resolve recorded catalog merges for duplicate checks. Never merge rows or infer direction."""

import csv
import json
from collections import defaultdict


def read_merges(paths):
    links = defaultdict(set)
    for path in paths:
        with path.open(encoding="utf-8-sig") as f:
            if path.suffix == ".json":
                entries = json.load(f, object_pairs_hook=list)
            else:
                table = csv.DictReader(f)
                fields = next((pair for pair in (("dropped_id", "kept_id"), ("dropped", "kept"),
                                                 ("지운 ID", "남긴 ID"))
                               if set(pair) <= set(table.fieldnames or ())), None)
                if not fields:
                    raise ValueError(f"Missing directed merge columns in {path.name}")
                entries = ((r[fields[0]], r[fields[1]]) for r in table)
            for old, new in entries:
                if not all(isinstance(i, str) and i.strip() for i in (old, new)) or old == new:
                    raise ValueError(f"Invalid merge in {path.name}")
                links[old.strip()].add(new.strip())
    return links


def successor(uid, links, catalog):
    """All branches must terminate at the same live ID, including older multi-step merges."""
    pending = [(uid, set())]
    found = set()
    while pending:
        current, path = pending.pop()
        if current in path:
            return None
        if current in catalog:
            found.add(current)
        elif current in links and links[current]:
            pending.extend((next_id, path | {current}) for next_id in links[current])
        else:
            return None
    return next(iter(found)) if len(found) == 1 else None
