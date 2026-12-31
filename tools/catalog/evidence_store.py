"""Private local collection history. All interactions here are offline."""

from __future__ import annotations

import hashlib
import os
import re
import sqlite3
import warnings
from contextlib import contextmanager
from datetime import date, datetime, timezone
from pathlib import Path
from urllib.parse import parse_qsl, unquote, urlencode, urlsplit, urlunsplit

from tools.catalog.support import canonical_json

ROOT = Path(__file__).resolve().parents[2]
UTC = timezone.utc  # noqa: UP017 - macOS Python 3.9 also runs the catalog tools.


def project_root():
    root = ROOT
    git = root / ".git"
    if git.is_file():
        location = git.read_text().strip().removeprefix("gitdir: ")
        common = root / location / "commondir"
        if common.is_file():
            shared = (common.parent / common.read_text().strip()).resolve()
            if shared.name == ".git":
                root = shared.parent
    return root


def default_db():
    override = os.getenv("SOOL_EVIDENCE_DB")
    if override:
        return Path(override)
    return project_root() / "manual-import/fill-work/rows.sqlite3"


SCHEMA = """
CREATE TABLE IF NOT EXISTS document (
    id INTEGER PRIMARY KEY, url TEXT NOT NULL, source TEXT NOT NULL,
    collected TEXT NOT NULL, kind TEXT NOT NULL, digest TEXT NOT NULL,
    media TEXT NOT NULL, body BLOB, UNIQUE(url, source, collected, kind, digest, media)
);
CREATE INDEX IF NOT EXISTS by_url ON document(url);
CREATE TABLE IF NOT EXISTS record (
    id INTEGER PRIMARY KEY, fingerprint TEXT UNIQUE NOT NULL,
    job TEXT NOT NULL, origin TEXT NOT NULL, item TEXT NOT NULL, scope TEXT NOT NULL,
    parent TEXT NOT NULL, year INTEGER NOT NULL, release TEXT NOT NULL,
    field TEXT NOT NULL, kind TEXT NOT NULL, payload TEXT NOT NULL,
    doc INTEGER REFERENCES document(id)
);
CREATE INDEX IF NOT EXISTS by_target ON record(item,scope,parent,year,release,field);
CREATE INDEX IF NOT EXISTS by_job ON record(job,kind);
CREATE INDEX IF NOT EXISTS by_kind ON record(kind);
CREATE INDEX IF NOT EXISTS by_doc ON record(doc);
CREATE TABLE IF NOT EXISTS processing (
    record INTEGER REFERENCES record(id), version TEXT NOT NULL, output TEXT NOT NULL,
    PRIMARY KEY(record,version)
);
CREATE TABLE IF NOT EXISTS imported (file TEXT PRIMARY KEY, digest TEXT NOT NULL);
"""
SECRET = re.compile(
    r"(?i)(?:bearer\s+\S+|(?:api[-_]?key|token|password|secret|cookie|authorization|"
    r"signature|credential|sessionid)[\x22']?\s*[:=]\s*\S+|eyJ[\w-]+\.eyJ[\w-]+\.[\w-]+)"
)
# Product selectors only. Signed links and arbitrary query strings do not belong here.
SELECTORS = {
    "id",
    "product",
    "product_id",
    "product_no",
    "goodsno",
    "item",
    "p",
    "idx",
    "no",
    "code",
    "sku",
    "page",
    "lang",
    "year",
    "vintage",
    "wineyear",
    "product_cd",
    "num",
    "ps_ctid",
    "ps_goid",
    "wnrseq",
    "wseq",
    "bo_table",
    "wr_id",
    "reidx",
    "it_id",
    "seq",
    "brandcd2",
    "wid",
    "idxno",
}


# Some sites use session-like parameter names for public product IDs. Keep them
# strictly scoped to the observed endpoint and value format.
_SOURCE_PARAMS = {
    ("www.zennihon.co.kr", "/sake_brands/"): {"bmode": r"view"},
    ("www.niigata-meijo.com", "/item_info.asp"): {"itd": r"[0-9]{1,10}"},
    ("www.chiyomusubi.co.jp", "/products/list"): {"category_id": r"[0-9]{1,10}"},
    ("www.umikiwhisky.com", "/"): {"language": r"[a-z]{2}"},
    ("www.diwinetaste.com", "/english/WineForm.php"): {"wd": r"[0-9]{1,10}"},
    ("www.diwinetaste.com", "/italiano/SchedaVino.php"): {"wd": r"[0-9]{1,10}"},
    ("wine.co.za", "/wine/wine.aspx"): {"WINEID": r"[0-9]{1,10}"},
    ("wine.co.za", "/wine/wine-pdf.aspx"): {"WINEID": r"[0-9]{1,10}"},
    ("www.gangnam.wine", "/shop/shopdetail.html"): {"branduid": r"[0-9]{1,12}"},
    ("gangnam.wine", "/shop/shopdetail.html"): {"branduid": r"[0-9]{1,12}"},
    ("www.wine.dk", "/vine/vin"): {"productid": r"[0-9]{1,14}"},
    ("walter-wine.com", "/produit-pdf"): {"id_product": r"[0-9]{1,10}"},
    ("laroutedesblancs.com", "/module/mwslrdb/lrdbpdf"): {"id_product": r"[0-9]{1,10}"},
    ("www.oxerwines.com", "/"): {"page_id": r"[0-9]{1,10}"},
    ("tindalwine.com", "/"): {"get_factsheet": r"[0-9]{1,12}"},
    **{(host, "/"): {"pid": r"[0-9]{1,12}"} for host in (
        "thewineshop.tokyo", "www.ayakiku.com", "shop.sake-japan.jp", "takaryou.com",
        "imanishiya.shop-pro.jp", "www.sake-ehime.com", "kikunotsukasa.shop-pro.jp",
        "www.happysun-hinode.com", "www.kanauchi-ajijiman.jp", "hiraizumi.online",
        "mizusinsaketen.com", "kitajima.shop-pro.jp", "jizake-ya.shop-pro.jp",
        "nmt-sake.shop-pro.jp", "mizumotosake.shop-pro.jp", "www.liquorsmasami.jp",
        "fujimatsu-online.com", "sake-marukei.com",
    )},
    ("www.youtube.com", "/watch"): {"v": r"[A-Za-z0-9_-]{11}"},
    ("m.gsshop.com", "/prd/prd.gs"): {"prdid": r"[0-9]{1,12}"},
    ("cbiz.chosun.com", "/svc/bulletin/bulletin_art.html"): {"contid": r"[0-9]{1,16}"},
    ("thesool.com", "/front/find/M000000082/view.do"): {"productId": r"[A-Za-z]{2}[0-9]{8}"},
    ("ft.boisset.fr", "/pdf/pdf_fiche_jcb.php"): {
        "id_lang": r"[0-9]{1,4}", "id_millesime": r"[0-9]{1,9}", "id_vin": r"[0-9]{1,12}",
    },
    ("www.internationalwinechallenge.com", "/canopy/beverage_details"): {"sid": r"[0-9]{1,10}"},
    ("www.meimonshu.jp", "/xp_sake/"): {"lid": r"[0-9]{1,10}"},
    ("www.mitobesake.com", "/wp/"): {"page_id": r"[0-9]{1,10}"},
    ("matsuishuzo.com", "/"): {"pid": r"[0-9]{1,12}", "mode": r"f[0-9]{1,4}"},
    ("moritasake.com", "/products"): {"cat_id": r"[0-9]{1,10}"},
    ("ginban.co.jp", "/products"): {"cat_id": r"[0-9]{1,10}", "kura_id": r"[0-9]{1,10}"},
    ("www.jozen.co.jp", "/top/items/item.asp"): {"o": r"[0-9]{1,10}"},
    ("www.takarashuzo.co.jp", "/tkr-shohin/cmn_p_detail.php"): {"p_prodid": r"[0-9]{1,10}"},
    ("www.meimonshu.jp", "/modules/sakemap3/index.php"): {"lid": r"[0-9]{1,10}"},
    ("kizakura.co.jp", "/ja/product_introduction/info.php"): {"type": r"items[0-9]{1,3}"},
    ("www.alliancewine.com", "/umbraco/Surface/Pdf/DownloadPdf"): {
        "culture": r"[a-z]{2}-[A-Z]{2}",
        "pageName": r"[a-z0-9][a-z0-9.-]{0,145}_[0-9]{4}_[0-9]{1,10}",
        "url": r"https://www\.alliancewine\.com/[a-z0-9-]{1,100}/[a-z0-9-]{1,160}-[0-9]{4}-[0-9]{1,10}\?altTemplate=winePdf",
    },
}


def _source_params(parts):
    if parts.hostname in ("www.shigemasu.jp", "www.benten-goto.com", "www.echigo.sake-harasho.com") and (
        re.fullmatch(r"/view/item/[0-9]{12}", parts.path)
    ):
        return {"category_page_id": r"all_items|daiginjou|ct[0-9]{1,6}"}
    if parts.hostname == "shop.tamada-sake.com" and re.fullmatch(r"/(?:en/)?products/[^/]+", parts.path):
        return {"variant": r"[0-9]{1,16}"}
    if parts.hostname == "thesool.com" and re.fullmatch(
        r"/front/publication/M0000000(?:66|78)/view\.do", parts.path
    ):
        return {"bbsId": r"[A-Za-z][0-9]{9}", "publicationId": r"[A-Za-z][0-9]{9}"}
    if parts.path == "/wine.php" and parts.hostname in (
        "www.farrvintners.com", "farrvintners.com", "www.kenswineguide.com"
    ):
        return {"wine": r"[0-9]{1,12}"}
    if parts.hostname == "gismondionwine.com" and parts.path.startswith("/tasting-notes/"):
        return {"note": r"[0-9]{1,10}", "date": r"[0-9]{4}-[0-9]{2}"}
    if parts.hostname == "www.jeanclaudeboisset.com" and re.fullmatch(
        r"/[a-z]{2}/[a-z0-9.-]+/[a-z0-9.-]+\.v-[0-9]+\.html", parts.path
    ):
        return {"id_millesime": r"[0-9]{1,9}"}
    if parts.hostname == "www.gordonandmacphail.com" and parts.path.startswith("/our-whiskies/"):
        return {"hsLang": r"[a-z]{2}-[a-z]{2}"}
    return _SOURCE_PARAMS.get((parts.hostname, parts.path), {})


def _source_address(value):
    if not isinstance(value, str) or re.search(r"[\s\\\x00-\x1f]", value):
        raise ValueError("Invalid source address")
    parts = urlsplit(value)
    if (
        parts.scheme not in ("https", "http")
        or not parts.hostname
        or parts.username is not None
        or parts.port not in (None, 80, 443)
        or SECRET.search(unquote(value))
        or "@" in unquote(parts.path)
    ):
        raise ValueError("Expected a public source address without credentials")
    params = _source_params(parts)
    supplied = parse_qsl(parts.query.replace("&amp;", "&"))
    query = [
        (k, v)
        for k, v in supplied
        if (k in params and re.fullmatch(params[k], v))
        or (k.casefold() in SELECTORS and re.fullmatch(r"[\w.-]{1,72}", v))
        or (
            k.casefold() in {"post", "type", "preview"}
            and re.fullmatch(r"[0-9]{1,16}", v)
        )
    ]
    fragment = parts.fragment if re.fullmatch(r"page=\d+", parts.fragment) else ""
    dropped = fragment != parts.fragment or any(
        (k, v) not in query and not k.lower().startswith("utm_") and k.lower() not in ("gclid", "fbclid")
        for k, v in supplied
    )
    address = urlunsplit((parts.scheme, parts.netloc.lower(), parts.path, urlencode(query), fragment))
    return address, dropped


def public_url(value):
    return _source_address(value)[0]


def digest(data):
    return hashlib.sha256(data).hexdigest()


@contextmanager
def archive(path=None):
    path = Path(path) if path else default_db()
    from tools.catalog.manage import store
    if path.name == "rows.sqlite3":
        with store.connect(path,write=True) as db:
            yield db
        return
    if path.resolve()==(store.WORK / "evidence/archive.sqlite3").resolve() and store.DATABASE.is_file() and store.DATABASE.stat().st_size:
        raise ValueError("the old archive is frozen")
    if (
        path.is_symlink()
        or (path.exists() and path.stat().st_nlink > 1)
    ):
        raise ValueError("Use a dedicated evidence archive")
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    if not path.exists():
        path.touch(mode=0o600)
    db = sqlite3.connect(path, timeout=30)
    try:
        db.row_factory = sqlite3.Row
        db.execute("PRAGMA foreign_keys=ON")
        names = {
            r[0]
            for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")
        }
        if "catalog_meta" in names or (names or path.stat().st_size) and not {
            "document",
            "record",
            "processing",
            "imported",
        } <= names:
            raise ValueError("Not a catalog evidence archive")
        path.chmod(0o600)
        db.executescript(SCHEMA)
        with db:
            yield db
    finally:
        db.close()


def document(
    db, url, collected, kind, *, source=None, body=None, allowed=False, checksum=None, details=None
):
    url, dropped = _source_address(url)
    if dropped and kind in ("reading", "source"):
        # Never store or log a rejected key or value. A warning alone disappears after import.
        if details is not None:
            details["check_source_locator"] = True
        warnings.warn("출처 주소의 일부 항목을 제외했습니다. 같은 상품과 연도인지 확인하세요.", UserWarning)
    source = source or urlsplit(url).hostname
    if not isinstance(source, str) or SECRET.search(source) or "://" in source:
        raise ValueError("Invalid source name")
    if len(collected) == 10:
        date.fromisoformat(collected)
    elif datetime.fromisoformat(collected).tzinfo is None:
        raise ValueError("Include a timezone")
    media = "metadata"
    if body is not None:
        if allowed is not True or kind == "search":
            raise ValueError("Raw preservation not enabled for this source")
        if isinstance(body, str):
            if SECRET.search(body) or not body.strip() or "://" in body:
                raise ValueError("Expected a clean source excerpt")
            media, body = "text", body.encode()
        elif isinstance(body, bytes) and body.startswith(b"%PDF-"):
            if SECRET.search(body.decode("latin-1")):
                raise ValueError("Remove credentials from the PDF")
            media = "pdf"
        else:
            raise ValueError("Expected text or a PDF")
        if checksum and checksum != digest(body):
            raise ValueError("Document checksum mismatch")
        checksum = digest(body)
    if checksum and not re.fullmatch("[a-f0-9]{64}", checksum):
        raise ValueError("Invalid content checksum")
    key = url, source, collected, kind, checksum or "", media
    db.execute(
        """INSERT INTO document(url,source,collected,kind,digest,media,body)
                  VALUES(?,?,?,?,?,?,?) ON CONFLICT DO NOTHING""",
        (*key, body),
    )
    return db.execute(
        """SELECT id FROM document WHERE url=? AND source=? AND collected=?
                         AND kind=? AND digest=? AND media=?""",
        key,
    ).fetchone()[0]


def target(row):
    item, scope = row["id"], row.get("scope") or "unscoped"
    parent = row.get("parent_id", row.get("parent")) or ""
    year = row.get("vintage_year", row.get("year"))
    if not isinstance(item, str) or not item.strip() or not isinstance(parent, str):
        raise ValueError("Invalid item or parent")
    if year is not None and (type(year) is not int or not 1000 <= year <= 9999):
        raise ValueError("Invalid vintage")
    release = {k: row[k] for k in ("market", "ml", "release") if row.get(k) is not None}
    return item, scope, parent, year or 0, canonical_json(release)


def record(db, job, origin, row, field, kind, data, doc=None):
    if not all(isinstance(v, str) and v.strip() for v in (job, field, origin)):
        raise ValueError("Missing job, field or origin")
    payload = canonical_json(data)
    if not db.execute("select json_valid(?)", (payload,)).fetchone()[0]:
        raise ValueError("invalid evidence JSON")
    meta = canonical_json([job, origin, *target(row), field, kind])
    if any(SECRET.search(s) or "://" in s for s in (payload, meta)):
        raise ValueError("Keep addresses in source metadata and remove credentials")
    args = (job, origin, *target(row), field, kind, payload, doc)
    fingerprint = digest(canonical_json(args).encode())
    db.execute(
        """INSERT INTO record(fingerprint,job,origin,item,scope,parent,year,release,
                  field,kind,payload,doc) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
                  ON CONFLICT(fingerprint) DO NOTHING""",
        (fingerprint, *args),
    )


def lookup(db, row, field, *, omit_job=None):
    """Only the exact product, release and field. Never infer parent equivalence."""
    return db.execute(
        """SELECT r.*, d.source,d.url,d.collected,d.digest,d.media
        FROM record r LEFT JOIN document d ON d.id=r.doc
        WHERE r.item=? AND r.scope=? AND r.parent=? AND r.year=? AND r.release=?
        AND r.field=? AND (? IS NULL OR r.job<>?) ORDER BY r.id DESC""",
        (*target(row), field, omit_job, omit_job),
    ).fetchall()


def research(db, job, tasks, raw, decisions=()):
    """Link the original reading and its exact passages. Decisions remain separate."""
    for n, row in raw.items():
        task = tasks[n]
        if row["id"] != task["id"]:
            raise ValueError("Mismatched reading")
        origin = f"case/{n}"
        for field, answer in row["answers"].items():
            record(
                db,
                job,
                origin,
                task,
                field,
                "reading",
                {
                    "identity": {
                        k: task.get(k)
                        for k in (
                            "category",
                            "name",
                            "ko",
                            "producer",
                            "country",
                            "abv",
                            "abv_min_percent",
                            "abv_max_percent",
                        )
                    },
                    "answer": answer,
                    **({"identity_review": True} if row.get("identity_review") else {}),
                    "conflicts": row.get("conflicts", {}).get(field),
                },
            )
        for pos, ref in enumerate(row["evidence"], 1):
            field = ref.get("field")
            if not field:
                field = task["fields"][0] if len(task["fields"]) == 1 else "unassigned"
            if field not in task["fields"] and field != "unassigned":
                raise ValueError("Unassigned evidence field")
            keep = ref.get("raw_preservation_allowed") is True
            doc = None
            locator = {}
            if "url" in ref:
                doc = document(
                    db,
                    ref["url"],
                    ref.get("collected_at") or job_date(job),
                    "reading",
                    source=ref.get("source"),
                    body=ref["note"] if keep else None,
                    allowed=keep,
                    checksum=None if keep else digest(ref["note"].encode()),
                    details=locator,
                )
            details = {
                k: ref[k]
                for k in (
                    "record",
                    "title",
                    "section",
                    "vintage_year",
                    "abv_percent",
                    "label_abv_percent",
                    "strength_role",
                    "abv_min_percent",
                    "abv_max_percent",
                    *MEASUREMENT,
                    "ml",
                    "market",
                    "release",
                    "page",
                )
                if k in ref
            }
            record(db, job, f"{origin}/{pos}", task, field, "passage", details | locator, doc)
    for r in decisions:
        record(
            db, job, f"case/{r['case']}", tasks[r["case"]], r["field"], "decision", r
        )


def job_date(job):
    try:
        return date.fromisoformat(job[:10]).isoformat()
    except ValueError:
        return datetime.now(UTC).date().isoformat()


MEASUREMENT = {"unit", "scale", "estimated", "grade", "upper_exclusive", "complete_grape_list"}


def capture(db, row):
    """One structured observation per field. A document may support several fields."""
    if row.get("scope") not in (
        "published",
        "vintage",
        "staging",
        "missing_vintage",
        "release",
        "product",
        "unscoped",
        "listing",
    ):
        raise ValueError("Specify a collection scope")
    for short, full in (("year", "vintage_year"), ("parent", "parent_id")):
        if short in row and full in row and row[short] != row[full]:
            raise ValueError("Conflicting vintage information")
    _, scope, parent, year, _ = target(row)
    if scope in ("vintage", "missing_vintage") and not (parent and year):
        raise ValueError("A vintage needs a parent and year")
    if scope in ("published", "product", "staging") and (year or parent):
        raise ValueError("Do not apply vintage evidence to an undated product")
    if scope == "release" and not any(
        row.get(k) for k in ("market", "ml", "release", "vintage_year")
    ):
        raise ValueError("Missing release identity")
    from tools.catalog.sensory.bottle_observation import EXTRA, validate_capture

    if row.get("field") in EXTRA and (
        not row.get("reason")
        or row.get("result") == "confirmed"
        or row.keys() & {"observations", "value", "expression", "making_amounts",
                         "grape_variety_keys", "grape_shares", "abv_percent"}
    ):
        validate_capture(db, row)
    allowed = row.get("raw_preservation_allowed") is True
    body = row.get("excerpt")
    if "pdf" in row:
        if body is not None or not allowed:
            raise ValueError("Use one permitted document per capture")
        path = Path(row["pdf"])
        if not path.is_file() or path.is_symlink() or path.suffix.lower() != ".pdf":
            raise ValueError("Expected a local PDF file")
        body = path.read_bytes()
    locator = {}
    doc = document(
        db,
        row["url"],
        row["collected_at"],
        "source",
        source=row.get("source"),
        body=body,
        allowed=allowed,
        checksum=row.get("sha256"),
        details=locator,
    )
    data = {
        k: row[k]
        for k in (
            "title",
            "page",
            "section",
            "value",
            "observations",
            "grape_variety_keys",
            "grape_shares",
            "making_amounts",
            "expression",
            "catalog_identity", "identity_review", "risks", "result", "reason_key", "abv_min_percent", "abv_max_percent",
            "label_abv_percent", "strength_role", *MEASUREMENT,
            "abv_percent",
            "reason",
            "next_evidence",
            "source_type",
        )
        if k in row
    }
    if row.get("catalog_identity"):
        known = {"origin","id","job","field","scope","vintage_year","parent_id","year","parent",
                 "release","market","ml","source","url","collected_at","raw_preservation_allowed",
                 "excerpt","pdf","sha256"}
        if unexpected := row.keys()-data.keys()-known:
            raise ValueError(f"unsupported observation attributes: {sorted(unexpected)}")
    if not data.keys() & {"value", "observations", "grape_variety_keys", "grape_shares", "expression",
                          "abv_percent","making_amounts","reason","next_evidence"}:
        raise ValueError("Include an observation or a reason for deferral")
    record(db, row["job"], row["origin"], row, row["field"], "extraction", data | locator, doc)
    return doc


def inventory_page(db, job, spec, ref, url, markup, observed):
    """The inventory reference is not a catalog ID. Never attach a listing automatically."""
    data = {
        "producer": spec["producer"],
        "country": spec["country"],
        "category": spec["category"],
    }
    doc = document(
        db,
        url,
        datetime.fromtimestamp(observed, UTC).isoformat(),
        "inventory",
        source=spec["producer"],
        checksum=digest(markup.encode()),
    )
    record(
        db,
        job,
        ref,
        {"id": ref, "scope": "listing"},
        "catalog_identity",
        "listing",
        data,
        doc,
    )
