#!/usr/bin/env python3
from email.utils import formatdate, parsedate_to_datetime
import fcntl
import json
import os
from pathlib import Path
import re
import sys
import tempfile
import time
from urllib.error import HTTPError
from urllib.request import HTTPRedirectHandler, Request, build_opener
import xml.etree.ElementTree as ET

FEED = "https://archlinux.org/feeds/news/"
LIMIT = 512 * 1024
CACHE_TTL_SECS = 1800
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


def fetch(if_modified_since=None):
    headers = {"User-Agent": "omarchy-gabriel-updates/1.3"}
    if if_modified_since is not None:
        headers["If-Modified-Since"] = formatdate(if_modified_since, usegmt=True)
    req = Request(FEED, headers=headers)
    try:
        with build_opener(NoRedirect()).open(req, timeout=10) as response:
            raw = response.read(LIMIT + 1)
        return raw, parse(raw), False
    except HTTPError as err:
        if err.code == 304:
            return None, None, True
        raise


def write_atomic(folder, target, raw):
    tmp_path = None
    try:
        with tempfile.NamedTemporaryFile(dir=folder, delete=False) as tmp:
            tmp_path = tmp.name
            tmp.write(raw)
        os.replace(tmp_path, target)
    except Exception:
        if tmp_path:
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
        raise


def load(folder, force=False):
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    cache = folder / "news.xml"
    with (folder / "news.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        old = []
        cache_mtime = None
        try:
            cache_mtime = cache.stat().st_mtime
            with cache.open("rb") as f:
                old = parse(f.read(LIMIT + 1))
        except (OSError, ValueError, ET.ParseError):
            old = []
            cache_mtime = None

        if not force and old and cache_mtime is not None and (time.time() - cache_mtime) < CACHE_TTL_SECS:
            for item in old:
                item["fresh"] = False
            return dict(items=old, stale=False)

        try:
            raw, rows, not_modified = fetch(cache_mtime if old else None)
        except Exception:
            return dict(items=old, stale=True)

        if not_modified and old:
            try:
                os.utime(cache, None)
            except OSError:
                pass
            for item in old:
                item["fresh"] = False
            return dict(items=old, stale=False)

        write_atomic(folder, cache, raw)
        known = {item["url"] for item in old}
        for item in rows:
            item["fresh"] = bool(old) and item["url"] not in known
        return dict(items=rows, stale=False)


if __name__ == "__main__":
    folder = Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "gabriel.updates"
    force = "--force" in sys.argv[1:]
    print(json.dumps(load(folder, force=force)))
