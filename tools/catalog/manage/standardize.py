"""Apply a reproducible subset of the read-only normalization plan to the local catalog."""

import datetime
import json
from collections import Counter, defaultdict
from itertools import chain

from tools.catalog.dictionary.item_facts import grape_key
from tools.catalog.discovery import key as name_key, release_markers
from tools.catalog.evidence_store import digest
from tools.catalog.field_contract import BLEND, TITLES, same_value
from tools.catalog.field_rules import check, triage
from tools.catalog.manage import aliases, changes, normalize, review, store, terms
from tools.catalog.normalization import labels
from tools.catalog.normalization.names import replacements
from tools.catalog.support import canonical_json as encode


def title_conflicts(items, proposed, *, pending=()):
    """A new spelling must not steal another bottle's primary name or search alias."""

    def tokens(row):
        return {name_key(s) for s in (row["name_ko"], row["name_en"], *row["other_names"]) if s}

    new_names = defaultdict(set)
    held = set()
    for uid, new in proposed.items():
        old = items[uid]
        for k in ("name_ko", "name_en"):
            if new[k] != old[k] and release_markers(old[k], old["category"]) != release_markers(
                new[k], old["category"]
            ):
                held.add(uid)
            if name_key(new[k]) != name_key(old[k]):
                new_names[name_key(new[k])].add(uid)
        for token in tokens(new) - tokens(old):
            new_names[token].add(uid)
    for ids in new_names.values():
        if len(ids) > 1:
            held.update(ids)
    # Until a receipt is verified the old title may still be in use on DEV.
    for uid, row in chain(items.items(), pending):
        for token in tokens(row):
            if token in new_names:
                held.update(new_names[token] - {uid})
    return held


def reviewed_synonyms(db):
    """Only an explicit synonym review in the current dictionary queue can repair a missing key."""
    targets = {}
    for basis, data in db.execute(
        "select basis,detail from term_review where route='previous' and decision is null"
    ):
        entry = json.loads(data)
        decision = entry.get("review", {})
        source = entry["key"]
        target = decision.get("canonical_key")
        if (
            entry["domain"] == "grape"
            and entry["category"] == "wine"
            and entry["issues"] == ["missing_term"]
            and decision.get("basis") == basis
            and decision.get("key") == source
            and decision.get("domain") == "grape"
            and decision.get("category") == "wine"
            and decision.get("result") == "confirmed"
            and decision.get("classification") == "existing"
            and decision.get("scope") == "synonym"
            and target in labels.grape_keys()
            and grape_key(source) == source
            and labels.grape(source) == source
            and source not in labels.grape_keys()
        ):
            for uid in entry["item_ids"]:
                targets.setdefault(uid, {})[source] = (target, basis)
    return targets


def repairable(db, items):
    """Keep all manual holds. A waiting C6 review can close only if its only issue disappears."""
    targets = reviewed_synonyms(db)
    book = aliases.Registry(db)
    for uid, revision, reasons in db.execute("""select r.item,r.revision,r.reasons from review r
        join inspection s on s.item=r.item join item i on i.id=r.item
        where r.status='대기' and r.owner='' and r.memo='' and r.next_check=''
        and not s.identity_hold and not s.scope_changed and i.publish_status<>'staging'
        and i.category='wine' and r.item not in (select id from incoming)
        and not exists(select 1 from field_work where item=r.item and route='reconcile')
        and not exists(select 1 from finding where item=r.item and status='review')
        and not exists(select 1 from delivery where item=r.item and receipt is null)
        and not exists(select 1 from claim where item=r.item)"""):
        old = items[uid]
        known = targets.get(uid, {}).copy()
        for raw in old.get("grape_variety_keys") or []:
            if not book.rules:
                break
            key = book.item_key("wine", aliases.GRAPE, raw, old.get("country_code"), old.get("region_key"))
            result = book.lookup(key)
            if result["status"] == "reviewed":
                prior = known.get(raw)
                if prior and prior[0] != result["target"]:
                    known.pop(raw)
                else:
                    known[raw] = (result["target"], "alias:" + str(result["revision"]))
            elif result.get("revision") and result["status"] in ("conflict", "hold"):
                known.pop(raw, None)
        if not known:
            continue
        reasons = json.loads(reasons)
        if not reasons or not all(
            reason.startswith("C6 ") and reason.split()[-1] in known for reason in reasons
        ):
            continue
        grapes = old["grape_variety_keys"] or []
        shares = old["grape_shares"] or {}
        links = {k: known[k] for k in grapes if k in known}
        if not links or not {r.split()[-1] for r in reasons} <= links.keys():
            continue

        def correct(k):
            return links[k][0] if k in links else k

        new = [correct(k) for k in grapes]
        amounts = {correct(k): v for k, v in shares.items()}
        if any(labels.stored_grape_needs_review(k) for k in (*new, *amounts)):
            continue
        if len(new) != len(set(new)) or len(amounts) != len(shares):
            continue
        updated = dict(old, grape_variety_keys=new)
        if shares:
            updated["grape_shares"] = amounts
        yield uid, updated, dict(revision=revision, links=links)


def plan(db, out=None):
    store.check_books(db)
    vocab = check.Vocab.load()
    items, proposed, rejected = normalize.inspect_all(db, vocab, replacements())
    blocked = normalize.blocked_items(db)
    pending = {
        uid: json.loads(original)
        for uid, original in db.execute("select item,original from delivery where receipt is null")
    }
    book = aliases.Registry(db)
    # Preserve a precise historical cultivar even if a broader key is accepted for compatibility.
    for uid, new in list(proposed.items()):
        old = items[uid]
        modified = {k for k in new if not same_value(new[k], old[k])}
        if modified - (TITLES | BLEND):
            rejected[uid] = ["unsupported_change"]
            del proposed[uid]
        elif modified & BLEND:
            keys = [*(old["grape_variety_keys"] or []), *(old["grape_shares"] or {})]
            resolve = book.for_item(old)
            if any(labels.stored_grape_needs_review(k, resolve) for k in keys):
                rejected[uid] = ["alias_requires_review"]
                del proposed[uid]
    for uid in title_conflicts(items, proposed, pending=pending.items()):
        rejected[uid] = ["title_conflict"]
        del proposed[uid]
    repairs = {}
    for uid, updated, proof in repairable(db, items):
        proposed[uid] = updated
        rejected.pop(uid, None)
        blocked.discard(uid)
        repairs[uid] = proof
    if pending:
        # Independent bottles can proceed. Keep each outstanding wine family together.
        families = {row.get("wine_item_id") or uid for uid, row in pending.items()}
        blocked.update(uid for uid, row in items.items() if (row.get("wine_item_id") or uid) in families)
    normalize.screen(aliases.audit_items(db, items), proposed, rejected, vocab, blocked, repairs=repairs)
    edits = {}
    for uid in sorted(proposed):
        old = store.flat(store.product(db, uid))
        patch = {k: v for k, v in proposed[uid].items() if not same_value(old[k], v)}
        if not patch or not patch.keys() <= (BLEND if uid in repairs else TITLES | BLEND):
            raise ValueError("unexpected edit")
        edits[uid] = (old, patch, repairs.get(uid))
    if out:
        patches = {uid: patch for uid, (_, patch, _) in edits.items()}
        normalize.write_csv(out, items, patches, rejected, approved=True)
    stamp = digest(encode(edits).encode())
    counts = Counter(reason.split(" ", 1)[0] for reasons in rejected.values() for reason in reasons)
    summary = dict(
        basis=stamp,
        products=len(items),
        eligible=len(edits),
        titles=sum(bool(p.keys() & TITLES) for _, p, _ in edits.values()),
        grapes=sum(bool(p.keys() & BLEND) for _, p, _ in edits.values()),
        repaired=sum(bool(r) for _, _, r in edits.values()),
        held=len(rejected),
        reasons=counts,
    )
    return summary, edits, items | proposed


def run(db, expected=None, owner=None, reason=None, out=None):
    if out and expected is not None:
        raise ValueError("export a preview before accepting")
    summary, edits, final = plan(db, out)
    if expected is None:
        return summary
    if expected != summary["basis"] or not edits or not (owner or "").strip() or not (reason or "").strip():
        raise ValueError("need the current nonempty preview, reviewer and reason")
    if db.execute("select 1 from assignment where status='active'").fetchone():
        raise ValueError("finish active assignments first")
    report = triage.inspection(final, check.Vocab.load(), datetime.date.today().year, formatting=True)
    if report.review_items(include_gaps=True).keys() & edits.keys():
        raise ValueError("unresolved product review")
    formatting = report.formatting_items()
    backup = store.backup(db, "local catalog standardization " + expected[:12])
    for uid, (original, patch, proof) in edits.items():
        batch = digest(encode([expected, uid]).encode())
        current = changes.persist(db, uid, original, patch, batch)
        review.log(
            db,
            uid,
            "accepted",
            dict(
                owner=owner, reason=reason, standardization=expected, batch=batch, patch=patch, repair=proof
            ),
        )
        review.refresh_fields(db, uid, current, formatting.get(uid, []))
    for uid, (_, _, proof) in edits.items():
        if proof:
            review.update(db, uid, proof["revision"], "해소", owner, reason)
    count = terms.refresh(db)
    review.log(db, None, "standardization", dict(**summary, owner=owner, reason=reason, backup=backup.name))
    return dict(**summary, backup=backup.name, terms=count, pending_dev=len(edits))
