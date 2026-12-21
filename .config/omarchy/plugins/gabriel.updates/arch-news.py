#!/usr/bin/env python3
import fcntl
import json
import os
import re
import tempfile
import xml.etree.ElementTree as ET
from email.utils import parsedate_to_datetime
from pathlib import Path
from urllib.request import build_opener, HTTPRedirectHandler

FEED = "https://archlinux.org/feeds/news/"
LIMIT = 512 * 1024
LINK = re.compile(r"https://archlinux\.org/news/[a-z0-9-]{1,240}/")
MANUAL = re.compile(r"manual (?:user )?(?:intervention|action|steps?)|action required|before upgrading", re.I)
IMPORTANT = re.compile(
    r"security|vulnerab|CVE-\d+|malicious|compromis|attack|remote code execution|"
    r"breaking change|migration|deprecat|urgent|critical|now defaults|"
    r"needs? attention|end of (?:life|support)|signing key|data loss", re.I)


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def parse(raw):
    if len(raw) > LIMIT or b"<!DOCTYPE" in raw.upper() or b"\0" in raw:
        raise ValueError("Invalid feed")
    rows = {}
    for item in ET.fromstring(raw).findall("./channel/item")[:30]:
        url = item.findtext("link", "").strip()
        title = " ".join(item.findtext("title", "").split())[:240]
        if not title or not LINK.fullmatch(url):
            continue
        try:
            date = parsedate_to_datetime(item.findtext("pubDate", "")).date().isoformat()
        except (ValueError, TypeError, OverflowError):
            continue
        body = re.sub(r"<[^>]*>", " ", item.findtext("description", "")[:8192])
        manual = bool(MANUAL.search(title + " " + " ".join(body.split())))
        rows[url] = dict(url=url, title=title, date=date, manual=manual,
                         important=manual or bool(IMPORTANT.search(title)))
    if not rows:
        raise ValueError("No valid news")
    return list(rows.values())


def fetch():
    with build_opener(NoRedirect()).open(FEED, timeout=10) as response:
        raw = response.read(LIMIT + 1)
    return raw, parse(raw)


def load(folder):
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    cache = folder / "news.xml"
    with (folder / "news.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            with cache.open("rb") as f:
                old = parse(f.read(LIMIT + 1))
        except (OSError, ValueError, ET.ParseError):
            old = []
        try:
            raw, rows = fetch()
        except Exception:
            return dict(items=old, stale=True)
        with tempfile.NamedTemporaryFile(dir=folder, delete=False) as tmp:
            tmp.write(raw)
        os.replace(tmp.name, cache)
        known = {item["url"] for item in old}
        for item in rows:
            item["fresh"] = bool(old) and item["url"] not in known
        return dict(items=rows, stale=False)


if __name__ == "__main__":
    folder = Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "gabriel.updates"
    print(json.dumps(load(folder)))
