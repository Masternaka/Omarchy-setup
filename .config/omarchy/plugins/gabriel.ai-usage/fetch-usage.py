#!/usr/bin/env python3
"""Fetch usage data for Codex, Claude, Gemini, and DeepSeek.

Primary source: `ai-usagebar usage --json` (when available).
Secondary / enrichment source: `~/.cache/omarchy/agent-usage/` and
direct DeepSeek balance lookup if an API key is configured.
"""

from __future__ import annotations

import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tomllib
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

CACHE_DIR = Path.home() / ".cache" / "omarchy" / "agent-usage"
AI_USAGEBAR_CFG = Path.home() / ".config" / "ai-usagebar" / "config.toml"
MAX_HTTP_BYTES = 32768
HTTP_TIMEOUT_SEC = 5


def clean_str(val: object, limit: int = 80) -> str:
    if val is None:
        return ""
    text = str(val).replace("\r", " ").replace("\n", " ").strip()
    return text[:limit]


def clamp_pct(val: object) -> int:
    try:
        num = float(val)
    except (TypeError, ValueError):
        return -1
    if num != num:  # NaN
        return -1
    return max(0, min(100, int(round(num))))


def severity_for_percent(pct: int) -> str:
    if pct < 0:
        return "low"
    if pct >= 90:
        return "critical"
    if pct >= 75:
        return "high"
    if pct >= 50:
        return "mid"
    return "low"


def format_reset_delta(iso_str: str | None) -> str:
    if not iso_str:
        return ""
    try:
        dt = datetime.fromisoformat(iso_str.replace("Z", "+00:00"))
        now = datetime.now(timezone.utc)
        secs = int((dt - now).total_seconds())
        if secs <= 0:
            return "soon"
        days, rem = divmod(secs, 86400)
        hours, rem = divmod(rem, 3600)
        mins = rem // 60
        if days > 0:
            return f"{days}d {hours}h"
        if hours > 0:
            return f"{hours}h {mins}m"
        return f"{mins}m"
    except Exception:
        return ""


def short_metric_label(raw_label: str, window_secs: object) -> str:
    low = raw_label.lower()
    if window_secs == 18000 or "5h" in low or "5-hour" in low or "session" in low:
        return "5h"
    if window_secs == 604800 or "week" in low or "7-day" in low or "7d" in low:
        return "7d"
    if "balance" in low or "credit" in low:
        return "Balance"
    return clean_str(raw_label, 24) or "Quota"


def extract_reset_info(detail: str, reset_at: str | None) -> tuple[str, str]:
    delta = format_reset_delta(reset_at)
    if detail:
        part = detail.split("·")[0].strip()
        if part:
            m = re.search(r"resets?\s+in\s+(.+)$", part, re.IGNORECASE)
            if m and not delta:
                delta = clean_str(m.group(1), 24)
            return clean_str(part, 40), delta
    return (f"Resets in {delta}" if delta else ""), delta


def read_ai_usagebar() -> dict[str, dict]:
    binary = shutil.which("ai-usagebar")
    if not binary:
        return {}
    try:
        proc = subprocess.run(
            [binary, "usage", "--json"],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return {}
        data = json.loads(proc.stdout)
        entries = data.get("entries", [])
        out: dict[str, dict] = {}
        if isinstance(entries, list):
            for entry in entries:
                if isinstance(entry, dict):
                    eid = str(entry.get("id") or entry.get("brand") or "").lower()
                    if eid:
                        out[eid] = entry
        return out
    except Exception:
        return {}


def read_latest_cache(pattern: str) -> dict | None:
    if not CACHE_DIR.is_dir():
        return None
    matches = sorted(
        glob.glob(str(CACHE_DIR / pattern)),
        key=lambda p: os.path.getmtime(p),
        reverse=True,
    )
    for path in matches:
        try:
            with open(path, "r", encoding="utf-8") as fh:
                data = json.load(fh)
            if isinstance(data, dict):
                return data
        except Exception:
            continue
    return None


def read_today_scan(prefix: str) -> tuple[int, int]:
    scan = read_latest_cache(f"{prefix}-scan-*.json")
    if not scan:
        return 0, 0
    stats = scan.get("stats")
    if not isinstance(stats, dict):
        return 0, 0
    tokens = stats.get("todayTotalTokens", 0)
    prompts = stats.get("todayPrompts", 0)
    try:
        return max(0, int(tokens)), max(0, int(prompts))
    except (TypeError, ValueError):
        return 0, 0


def find_deepseek_api_key() -> str:
    env_key = os.environ.get("DEEPSEEK_API_KEY", "").strip()
    if env_key:
        return env_key
    if AI_USAGEBAR_CFG.is_file():
        try:
            with open(AI_USAGEBAR_CFG, "rb") as fh:
                cfg = tomllib.load(fh)
            ds = cfg.get("deepseek")
            if isinstance(ds, dict):
                key = str(ds.get("api_key", "")).strip()
                if key:
                    return key
        except Exception:
            pass
    return ""


def fetch_deepseek_balance(api_key: str) -> dict | None:
    req = urllib.request.Request(
        "https://api.deepseek.com/user/balance",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Accept": "application/json",
            "User-Agent": "gabriel.ai-usage/1.0",
        },
        method="GET",
    )
    try:
        with urllib.request.urlopen(req, timeout=HTTP_TIMEOUT_SEC) as resp:
            raw = resp.read(MAX_HTTP_BYTES)
        data = json.loads(raw.decode("utf-8", errors="replace"))
        if not isinstance(data, dict):
            return None
        infos = data.get("balance_infos")
        if not isinstance(infos, list) or not infos:
            return None
        preferred = infos[0]
        for item in infos:
            if isinstance(item, dict) and str(item.get("currency", "")).upper() == "USD":
                preferred = item
                break
        currency = clean_str(preferred.get("currency", "USD"), 8).upper()
        total_str = str(preferred.get("total_balance", "0"))
        try:
            total_val = float(total_str)
        except ValueError:
            total_val = 0.0
        symbol = "$" if currency == "USD" else ("¥" if currency == "CNY" else f"{currency} ")
        formatted = f"{symbol}{total_val:.2f}"
        sev = "critical" if total_val <= 0.5 else ("high" if total_val <= 2.0 else "low")
        return {
            "status": "ready",
            "plan": "API",
            "barValue": formatted,
            "primaryPercent": -1,
            "severity": sev,
            "metrics": [
                {
                    "label": "Balance",
                    "value": formatted,
                    "percent": -1,
                    "detail": currency,
                    "severity": sev,
                }
            ],
        }
    except (urllib.error.URLError, TimeoutError, ValueError, OSError):
        return None


def parse_usagebar_entry(entry: dict, filter_label: str | None = None) -> dict | None:
    status = str(entry.get("status", "")).lower()
    if status != "ready":
        err = clean_str(entry.get("error", ""), 160)
        is_unconf = any(
            tok in err.lower()
            for tok in ("no such file", "credentials", "no api key", "not found", "unauthorized")
        )
        return {
            "status": "unconfigured" if is_unconf else "error",
            "plan": "",
            "barValue": "",
            "primaryPercent": -1,
            "severity": "low",
            "metrics": [],
        }

    raw_metrics = entry.get("metrics") or []
    metrics = []
    seen_labels: set[str] = set()
    for m in raw_metrics:
        if not isinstance(m, dict):
            continue
        raw_lbl = str(m.get("label", ""))
        if filter_label and filter_label.lower() not in raw_lbl.lower():
            continue
        lbl = short_metric_label(raw_lbl, m.get("window_secs"))
        if lbl in seen_labels:
            continue
        seen_labels.add(lbl)
        pct = clamp_pct(m.get("percent"))
        val = clean_str(m.get("value"), 24)
        if not val and pct >= 0:
            val = f"{pct}%"
        sev = clean_str(m.get("severity"), 16).lower()
        if sev not in ("low", "mid", "high", "critical"):
            sev = severity_for_percent(pct)
        detail, reset_in = extract_reset_info(str(m.get("detail", "")), m.get("reset_at"))
        metrics.append(
            {
                "label": lbl,
                "value": val,
                "percent": pct,
                "detail": detail,
                "resetIn": reset_in,
                "severity": sev,
            }
        )
        if len(metrics) >= 3:
            break

    if not metrics:
        return None

    primary = metrics[0]
    worst_sev = "low"
    order = {"low": 0, "mid": 1, "high": 2, "critical": 3}
    for m in metrics:
        if order.get(m["severity"], 0) > order.get(worst_sev, 0):
            worst_sev = m["severity"]

    return {
        "status": "ready",
        "plan": clean_str(entry.get("plan"), 32),
        "barValue": primary["value"],
        "primaryPercent": primary["percent"],
        "severity": worst_sev,
        "metrics": metrics,
    }


def parse_omarchy_limits_cache(prefix: str) -> dict | None:
    data = read_latest_cache(f"{prefix}-limits-*.json")
    if not data:
        return None
    raw_limits = data.get("limits")
    if not isinstance(raw_limits, list) or not raw_limits:
        return None
    metrics = []
    for item in raw_limits[:3]:
        if not isinstance(item, dict):
            continue
        raw_pct = item.get("percent")
        try:
            pct_f = float(raw_pct)
            pct = clamp_pct(pct_f * 100.0 if pct_f <= 1.0 else pct_f)
        except (TypeError, ValueError):
            pct = -1
        lbl = short_metric_label(str(item.get("label") or item.get("title") or ""), None)
        sev = severity_for_percent(pct)
        detail, reset_in = extract_reset_info("", item.get("resetsAt"))
        metrics.append(
            {
                "label": lbl,
                "value": f"{pct}%" if pct >= 0 else "—",
                "percent": pct,
                "detail": detail,
                "resetIn": reset_in,
                "severity": sev,
            }
        )
    if not metrics:
        return None
    return {
        "status": "ready",
        "plan": clean_str(data.get("tierLabel"), 32),
        "barValue": metrics[0]["value"],
        "primaryPercent": metrics[0]["percent"],
        "severity": max(
            (m["severity"] for m in metrics),
            key=lambda s: {"low": 0, "mid": 1, "high": 2, "critical": 3}.get(s, 0),
        ),
        "metrics": metrics,
    }


def build_provider(
    pid: str,
    name: str,
    short: str,
    hint_key: str,
    usagebar_entries: dict[str, dict],
    usagebar_id: str,
    cache_prefix: str,
    filter_label: str | None = None,
) -> dict:
    today_tokens, today_prompts = read_today_scan(cache_prefix)
    parsed = None

    if usagebar_id in usagebar_entries:
        parsed = parse_usagebar_entry(usagebar_entries[usagebar_id], filter_label=filter_label)

    if (parsed is None or parsed["status"] != "ready") and pid in ("codex", "gemini", "claude"):
        cached = parse_omarchy_limits_cache(cache_prefix)
        if cached is not None:
            parsed = cached

    if pid == "deepseek" and (parsed is None or parsed["status"] != "ready"):
        api_key = find_deepseek_api_key()
        if api_key:
            ds = fetch_deepseek_balance(api_key)
            if ds is not None:
                parsed = ds

    if parsed is None:
        parsed = {
            "status": "unconfigured",
            "plan": "",
            "barValue": "",
            "primaryPercent": -1,
            "severity": "low",
            "metrics": [],
        }

    return {
        "id": pid,
        "name": name,
        "short": short,
        "hintKey": hint_key,
        "status": parsed["status"],
        "plan": parsed["plan"],
        "barValue": parsed["barValue"],
        "primaryPercent": parsed["primaryPercent"],
        "severity": parsed["severity"],
        "metrics": parsed["metrics"],
        "todayTokens": today_tokens,
        "todayPrompts": today_prompts,
    }


def main() -> int:
    usagebar_entries = read_ai_usagebar()

    providers = [
        build_provider("codex", "Codex", "Cdx", "hintCodex", usagebar_entries, "openai", "codex"),
        build_provider("claude", "Claude", "Cld", "hintClaude", usagebar_entries, "anthropic", "claude"),
        build_provider(
            "gemini",
            "Gemini",
            "Gem",
            "hintGemini",
            usagebar_entries,
            "antigravity",
            "agy",
            filter_label="gemini",
        ),
        build_provider("deepseek", "DeepSeek", "DS", "hintDeepseek", usagebar_entries, "deepseek", "deepseek"),
    ]

    result = {
        "updatedAt": datetime.now().strftime("%H:%M"),
        "providers": providers,
    }
    sys.stdout.write(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
