"""Refresh reviewed producer lists into discovery inputs. Supply list URLs at runtime.

Each trusted JSONL recipe covers one homogeneous product section. Only identity enters the job. The private archive keeps URLs and checksums.
"""
from __future__ import annotations

import argparse
import http.client
import json
import re
import sys
import time
from collections import Counter, defaultdict
from html.parser import HTMLParser
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urldefrag, urljoin, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener
from urllib.robotparser import RobotFileParser

from tools.catalog.discovery import KINDS, key, read
from tools.catalog.evidence_store import archive, default_db, inventory_page
from tools.catalog.support import canonical_json, stable_database_uuid

AGENT = "SoolgyulCatalog"
MAX_BYTES = 4_000_000


class Unavailable(Exception):
    pass


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def fetch(url):
    try:
        request = Request(url, headers={"User-Agent": AGENT + "/1.0"})
        with build_opener(NoRedirect).open(request, timeout=15) as r:
            body = r.read(MAX_BYTES + 1)
            if len(body) > MAX_BYTES or r.status != 200:
                raise Unavailable("invalid_response")
            return body.decode(r.headers.get_content_charset() or "utf-8-sig")
    except HTTPError as e:
        e.close()
        raise Unavailable(f"http_{e.code}") from None
    except (OSError, ValueError, LookupError, http.client.HTTPException) as e:
        raise Unavailable("read_error") from e


class Site:
    def __init__(self, url, get):
        self.get = get
        self.policy = RobotFileParser()
        try:
            rules = get(urljoin(url, "/robots.txt"))
        except Unavailable as error:
            if str(error) != "http_404":
                raise
            rules = ""
        if "<" in rules or re.search(r"(?im)^\s*disallow\s*:.*[*$]", rules):
            raise Unavailable("check_robots")
        self.policy.parse(rules.splitlines())
        rate = self.policy.request_rate(AGENT)
        self.delay = max(1, self.policy.crawl_delay(AGENT) or 0,
                         rate.seconds / rate.requests if rate and rate.requests else 0)
        self.last = time.monotonic()

    def markup(self, url):
        if not self.policy.can_fetch(AGENT, url):
            raise Unavailable("disallowed")
        time.sleep(max(0, self.last + self.delay - time.monotonic()))
        self.last = time.monotonic()
        return self.get(url)

    def page(self, url, *, capture=None):
        markup = self.markup(url)
        if capture:
            capture(url, markup)
        doc = Headings()
        doc.feed(markup)
        doc.close()
        return doc


class Headings(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = defaultdict(set)
        self.groups = defaultdict(set)
        self.headings = defaultdict(list)
        self.opened = {}

    def handle_starttag(self, tag, attrs):
        if tag in ("a", "title", "h1", "h2", "h3"):
            self.opened[tag] = (dict(attrs).get("href"), [])

    def handle_data(self, data):
        for _, parts in self.opened.values():
            parts.append(data)

    def handle_endtag(self, tag):
        if tag not in self.opened:
            return
        href, parts = self.opened.pop(tag)
        label = " ".join(" ".join(parts).split())
        if tag == "a" and href:
            self.links[href].add(label)
            if self.headings["h2"]:
                self.groups[href].add(self.headings["h2"][-1])
        elif tag != "a" and label:
            self.headings[tag].append(label)


def listings(spec, page):
    """Distinct product locations and their link labels, scoped to the list origin."""
    root = spec["url"]
    if "inline" in spec:
        for heading in page.headings[spec["inline"]]:
            for label in heading.split(","):
                if re.fullmatch(spec["item"], label.strip()):
                    yield None, [label.strip()], []
        return
    links = defaultdict(set)
    headings = defaultdict(set)
    for href, labels in page.links.items():
        url = urldefrag(urljoin(root, href))[0]
        parsed = urlsplit(url)
        if (parsed.scheme == "https" and parsed.netloc == urlsplit(root).netloc
                and not parsed.query and re.fullmatch(spec["item"], parsed.path) and url != root):
            links[url].update(labels)
            if spec.get("group_heading"):
                headings[url].update(page.groups[href])
    for url, labels in sorted(links.items()):
        yield url, sorted(labels), sorted(headings[url])


def identify(spec, labels, doc, groups=()):
    """Only extract names and explicit vintage years from the selected section."""
    maker = spec["producer"]
    lang = spec.get("lang", "en")
    issues = []
    year = None
    if doc is None:
        name = labels[0]
        title = name
    else:
        choices = [m for text in doc.headings["title"]
                   if (m := re.fullmatch(spec["title"], text, re.I))]
        if len(choices) != 1 or len(doc.headings["h1"]) != 1:
            raise Unavailable("check_template")
        match = choices[0]
        title = name = match["name"].strip()
        h1 = doc.headings["h1"][0]
        if spec.get("group_heading") and {key(s) for s in groups} != {key(title)}:
            issues.append("listing_identity")
        if "vintage" in match.groupdict():
            if spec["category"] != "wine":
                raise Unavailable("check_vintage")
            vintage = match["vintage"]
            if re.fullmatch(r"(?:19|20)\d{2}", vintage or ""):
                year = int(vintage)
            elif (vintage or "").lower() != "non":
                raise Unavailable("check_vintage")
            if ({key(s) for s in labels if s} != {key(vintage + " Vintage")}
                    or not re.match(rf"^{vintage if year else 'Non Vintage'}\s+", h1, re.I)):
                issues.append("vintage_scope")
            short = re.sub(r"^(?:\d{4}|non vintage)\s+", "", h1, flags=re.I)
            # Only remove a separately checked region, never a reserve, colour or cuvée.
            expanded = {key(f"{maker} {region} {short}") for region in ["", *spec.get("regions", [])]}
            if not key(short) or (year and key(title) not in expanded) or (
                    not year and (not key(title).startswith(key(maker)) or not key(title).endswith(key(short)))):
                issues.append("detail_identity")
            if year and not issues:
                name = maker + " " + short
        else:
            sub = next(iter(doc.headings["h2"]), "")
            if re.fullmatch(r"(?:batch\s*#?\s*\d+|\d{4} edition|cask strength)", sub, re.I):
                h1 += " " + sub
                if not key(title).endswith(key(sub)):
                    name += " " + sub
                    issues.append("release_scope")
            if key(name) not in (key(h1), key(maker + " " + h1)):
                issues.append("detail_identity")
            if not key(h1) or not any(key(s).startswith(key(h1)) for s in labels):
                issues.append("listing_identity")
    if not key(name) or len(name) > 160 or len(title) > 200 or "://" in title + name:
        raise Unavailable("check_name")
    return {"category": spec["category"], "country": spec["country"],
            f"producer_{lang}": maker, f"name_{lang}": name, "listed_name": title,
            "vintage_year": year, "issues": sorted(issues), "check_short_name": True,
            "category_needs_confirmation": doc is None, "fields": []}


def listed_vintage(spec, labels, groups):
    """Keep an explicit listing even when the detail link is dead. Never attach it."""
    if (spec["category"] != "wine" or len(groups) != 1 or len(labels) != 1
            or not key(groups[0]).startswith(key(spec["producer"]))):
        return None
    vintage = re.fullmatch(r"((?:19|20)\d{2}) Vintage", labels[0], re.I)
    if not vintage:
        return None
    try:
        row = identify(spec, groups, None)
    except Unavailable:
        return None
    row.update(vintage_year=int(vintage[1]), issues=["detail_unavailable"])
    return row


def index(rows):
    result = {}
    for row in rows:
        if row["ref"] in result:
            raise ValueError("Duplicate inventory reference")
        result[row["ref"]] = row
    return result


def save(path, rows):
    temp = path.with_suffix(".tmp")
    with temp.open("w", encoding="utf8") as f:
        for row in rows:
            f.write(canonical_json(row) + "\n")
    temp.replace(path)


def refresh(job, previous, recipes, *, get=fetch, now=None, days=7, limit=50, evidence_db=None):
    if job.resolve() == previous.resolve() or days < 0 or limit < 1:
        raise ValueError("Choose a new job and valid refresh limits")
    specs = list(recipes)
    if not specs:
        raise ValueError("Missing sections")
    rows = index(read([previous / "inputs.jsonl"]))
    state = previous / "inventory.jsonl"
    old = index(read([state])) if state.exists() else {}
    current = dict(old)
    now = int(time.time()) if now is None else now
    sections = set()
    blocked = set()
    sites = {}
    log = []
    for spec in specs:
        root = spec["url"]
        origin = urlsplit(root)
        if (origin.scheme != "https" or not origin.hostname or origin.username is not None
                or origin.query or origin.fragment or spec["category"] not in KINDS
                or not spec["producer"] or not re.fullmatch("[A-Z]{2}", spec["country"])
                or spec.get("lang", "en") not in ("en", "ko")
                or ("inline" not in spec and "name" not in re.compile(spec["title"]).groupindex)):
            raise ValueError("Invalid producer section")
        section = stable_database_uuid("inventory_section", root + "|" + spec["item"])
        if section in sections:
            raise ValueError("Duplicate section")
        def capture(ref):
            if evidence_db is None:
                return None
            def store(url, markup):
                with archive(evidence_db) as db:
                    inventory_page(db, job.name, spec, ref, url, markup, now)
            return store

        sections.add(section)
        event = {"section": section, "category": spec["category"], "observed": now}
        log.append(event)
        try:
            if origin.netloc in blocked:
                raise Unavailable("stopped")
            if origin.netloc not in sites:
                sites[origin.netloc] = Site(root, get)
            site = sites[origin.netloc]
            items = list(listings(spec, site.page(root, capture=capture(section))))
            if not items:
                raise Unavailable("no_items")
        except Unavailable as error:
            event["failure"] = str(error)
            if str(error) in ("http_403", "http_429", "http_503"):
                blocked.add(origin.netloc)
            continue
        seen = set()
        count = 0
        stopped = False
        for url, labels, groups in items:
            ref = "P-" + stable_database_uuid("inventory", url or root + "#" + key(labels[0]))
            if ref in seen:
                continue
            if ref in current and current[ref]["section"] != section:
                raise ValueError("Overlapping producer sections")
            seen.add(ref)
            signature = stable_database_uuid("listing", canonical_json([spec, labels, groups]))
            last = old.get(ref, {})
            item = dict(ref=ref, section=section, signature=signature, observed=now)
            current[ref] = item
            if (last.get("status") in ("read", "reused", "http_404") and last["signature"] == signature
                    and ref in rows and 0 <= now - last.get("checked", last["observed"]) < days * 86400):
                status = "http_404" if last["status"] == "http_404" else "reused"
                item.update(status=status, checked=last.get("checked", last["observed"]))
                continue
            if stopped or (url and count >= limit):
                item["status"] = "stopped" if stopped else "limit"
                continue
            try:
                count += int(bool(url))
                row = identify(spec, labels, site.page(url, capture=capture(ref)) if url else None, groups)
                rows[ref] = dict(row, ref=ref)
                item.update(status="read", checked=now)
            except Unavailable as error:
                item["status"] = str(error)
                item["checked"] = now
                if ref not in rows and spec.get("group_heading"):
                    fallback = listed_vintage(spec, labels, groups)
                    if fallback:
                        rows[ref] = dict(fallback, ref=ref)
                stopped = str(error) in ("http_403", "http_429", "http_503", "disallowed")
                if stopped:
                    blocked.add(origin.netloc)
        event.update(listed=len(seen), requested=count)
        event["not_listed"] = 0
        for ref, record in old.items():
            if record["section"] == section and ref not in seen:
                current[ref] = dict(record, status="not_listed", observed=now)
                event["not_listed"] += 1
        event["counts"] = dict(Counter(current[r]["status"] for r in seen))
    job.mkdir(parents=True, exist_ok=True)
    save(job / "inputs.jsonl", (rows[r] for r in sorted(rows)))
    save(job / "inventory.jsonl", (current[r] for r in sorted(current)))
    save(job / "sections.jsonl", log)
    return log


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--job", required=True, type=Path)
    parser.add_argument("--previous", required=True, type=Path)
    parser.add_argument("--evidence-db", type=Path, default=default_db())
    parser.add_argument("--days", type=int, default=7, help="Re-read unchanged details after N days")
    parser.add_argument("--limit", type=int, default=50, help="Detail requests per section")
    args = parser.parse_args()
    for log in refresh(args.job, args.previous, (json.loads(s) for s in sys.stdin if s.strip()),
                       days=args.days, limit=args.limit, evidence_db=args.evidence_db):
        print(canonical_json(log))
