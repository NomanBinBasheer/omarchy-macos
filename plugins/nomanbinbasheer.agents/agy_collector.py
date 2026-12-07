#!/usr/bin/python3
"""Enhanced Google Antigravity usage collector for the cloned Omarchy Agents panel.

Improvements over the stock omarchy-agent-usage-agy:
1. Multi-account support via ~/.local/state/omarchy/agents/accounts/agy.json
   (each account gets its own live limits, plan, email, and cache).
2. Uses `agy usage --json` in an isolated HOME (DBUS_SESSION_BUS_ADDRESS="")
   so expired access tokens auto-refresh cleanly and BOTH Gemini Models
   (Session + Weekly) and Claude/GPT allowances are returned accurately.
3. Also discovers T3 Code's Antigravity provider token & conversation transcripts
   under ~/.t3/userdata/providers/antigravity/*/antigravity-acp/.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import math
import os
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

PLUGIN_DIR = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(PLUGIN_DIR))

from collectors import (  # noqa: E402
  HttpError,
  LimitsCache,
  Stats,
  account_entry,
  base_record,
  cached_scan,
  canonical_roots,
  emit,
  now_ms,
  number,
  open_json,
  opencode_db,
  pi_session_roots,
  read_json,
  scan_max_age,
  scan_opencode,
  scan_pi_sessions,
)
import agy_accounts  # noqa: E402

AGENT_ID = "agy"
AGENT_NAME = "Antigravity"
AUTH_HELP = "Click + to sign in to Antigravity, or run `agy`."
DEFAULT_CLOUD_CODE_URL = "https://daily-cloudcode-pa.googleapis.com"


# ------------------------------------------------------------ time & limits


def parse_time(value: Any) -> datetime | None:
  if value is None or value == "" or isinstance(value, bool):
    return None
  try:
    if isinstance(value, (int, float)) or str(value).isdigit():
      stamp = float(value)
      if not stamp > 0:
        return None
      parsed = datetime.fromtimestamp(stamp / 1000 if stamp > 1e12 else stamp, timezone.utc)
    else:
      raw = str(value).replace("Z", "+00:00")
      raw = re.sub(r"(\.\d{6})\d+", r"\1", raw)
      parsed = datetime.fromisoformat(raw)
      if not parsed.tzinfo:
        parsed = parsed.replace(tzinfo=timezone.utc)
  except (ValueError, OverflowError, OSError):
    return None
  return None if parsed == datetime.min.replace(tzinfo=timezone.utc) else parsed


def local_day(value: Any) -> str:
  parsed = parse_time(value)
  if parsed is None:
    return ""
  try:
    day = parsed.astimezone().date()
  except (ValueError, OverflowError, OSError):
    return ""
  return day.isoformat() if 2000 <= day.year <= 2100 else ""


def reset_of(bucket: dict[str, Any]) -> str:
  parsed = parse_time(bucket.get("resetTime") or bucket.get("reset_time"))
  return parsed.isoformat() if parsed else ""


def used(bucket: dict[str, Any]) -> float | None:
  if bucket.get("disabled") is True:
    return None
  remaining = bucket.get("remainingFraction", bucket.get("remaining_fraction"))
  amount = bucket.get("remainingAmount", bucket.get("remaining_amount"))
  if remaining is None and amount is not None:
    return 1.0 if amount in (0, "0") and not isinstance(amount, bool) else None
  if remaining is None and reset_of(bucket):
    return 1.0
  if remaining is None or isinstance(remaining, bool):
    return None
  try:
    remaining_f = float(remaining)
  except (TypeError, ValueError):
    return None
  if not math.isfinite(remaining_f):
    return None
  return round(max(0.0, min(1.0, 1.0 - remaining_f)), 4)


def listed(data: dict[str, Any], key: str) -> bool:
  return data.get(key) is None or isinstance(data[key], list)


def extract_limits(data: Any) -> list[dict[str, Any]] | None:
  if not isinstance(data, dict) or "error" in data or not listed(data, "groups") or not listed(data, "buckets"):
    return None
  groups = [g for g in (data.get("groups") or []) if isinstance(g, dict)]
  if not groups and data.get("buckets"):
    groups = [{"displayName": "Gemini", "buckets": data["buckets"]}]
  if not groups:
    return []

  def group_name(g: dict[str, Any]) -> str:
    return str(g.get("displayName") or g.get("name") or "").strip()

  gemini = next((g for g in groups if "gemini" in group_name(g).lower()), groups[0])
  if not listed(gemini, "buckets"):
    return None

  limits: list[dict[str, Any]] = []
  session = weekly = None
  for bucket in gemini.get("buckets") or []:
    if not isinstance(bucket, dict) or used(bucket) is None:
      continue
    window = str(bucket.get("window") or "").lower()
    bucket_id = str(bucket.get("bucketId") or bucket.get("id") or "").lower()
    name = str(bucket.get("displayName") or bucket.get("name") or "").lower()
    if window == "5h" or "5h" in bucket_id or "five" in name:
      session = bucket
    elif window == "weekly" or "weekly" in bucket_id or "week" in name:
      weekly = bucket
  if session:
    limits.append({"label": "Session (5-hour)", "title": "Session", "percent": used(session), "resetsAt": reset_of(session)})
  if weekly:
    limits.append({"label": "Weekly (7-day)", "title": "Weekly", "percent": used(weekly), "resetsAt": reset_of(weekly)})

  for group in groups:
    if group is gemini:
      continue
    gname = group_name(group)
    short = "Claude/GPT" if "claude" in gname.lower() else (gname or "3P")
    buckets = group.get("buckets")
    for bucket in buckets if isinstance(buckets, list) else []:
      if isinstance(bucket, dict) and (used(bucket) or 0) > 0:
        w = str(bucket.get("window") or "").lower()
        title = f"{short} {'Weekly' if 'week' in w else 'Session'}"
        limits.append({"label": title, "title": title, "percent": used(bucket), "resetsAt": reset_of(bucket)})
  return limits


def post_cloud_code(endpoint: str, token: str, body: dict[str, Any] | None = None) -> Any:
  import urllib.request

  base = (os.environ.get("CLOUD_CODE_URL") or DEFAULT_CLOUD_CODE_URL).rstrip("/")
  if not base.startswith("https://"):
    base = DEFAULT_CLOUD_CODE_URL
  req = urllib.request.Request(
    f"{base}/v1internal:{endpoint}",
    data=json.dumps(body or {}).encode("utf-8"),
    headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json", "User-Agent": "antigravity"},
  )
  return open_json(req, timeout=8)


def project_body(data: Any) -> dict[str, str]:
  project = data.get("cloudaicompanionProject") if isinstance(data, dict) else None
  project = project.get("id") if isinstance(project, dict) else project
  return {"project": project.strip()} if isinstance(project, str) and project.strip() else {}


def cache_for_token(token_data: dict[str, Any], identity_hint: str = "") -> LimitsCache | None:
  fields = agy_accounts.token_fields(token_data)
  key = identity_hint or fields["refreshToken"] or fields["accessToken"]
  return LimitsCache(AGENT_ID, key) if key else None


def probe_via_agy_cli(home: Path, token_data: dict[str, Any], persist_to: Path | None = None, sync_keyring: bool = False) -> tuple[list[dict[str, Any]] | None, dict[str, Any], str]:
  """Run `agy usage --json` in an isolated HOME to refresh tokens and get full quota groups.

  Returns (limits_or_None, possibly_refreshed_token_data, error_kind).
  error_kind is "", "auth", "transport", or "other".
  """
  agy = agy_accounts.find_agy_binary()
  if not agy:
    return None, token_data, "no_binary"

  use_temp = persist_to is None
  work_home = Path(tempfile.mkdtemp(prefix="omarchy-agy-probe-")) if use_temp else home
  try:
    tfile = agy_accounts.token_path(work_home)
    if use_temp or not tfile.is_file():
      agy_accounts.write_json_atomic(tfile, token_data, mode=0o600)

    env = dict(os.environ, HOME=str(work_home), DBUS_SESSION_BUS_ADDRESS="")
    proc = subprocess.run(
      [agy, "usage", "--json"],
      stdin=subprocess.DEVNULL,
      capture_output=True,
      text=True,
      env=env,
      timeout=25,
    )
    refreshed = read_json(tfile)
    if isinstance(refreshed, dict) and agy_accounts.token_valid(refreshed):
      if refreshed != token_data:
        token_data = refreshed
        if persist_to is not None and persist_to != tfile:
          agy_accounts.write_json_atomic(persist_to, token_data, mode=0o600)
        if sync_keyring:
          agy_accounts.write_keyring_token(token_data)

    if proc.returncode != 0:
      msg = (proc.stderr or proc.stdout or "").lower()
      if any(w in msg for w in ("sign in", "unauthenticated", "invalid_grant", "401", "403", "unauthorized")):
        return None, token_data, "auth"
      if any(w in msg for w in ("dial tcp", "no such host", "connection refused", "timeout", "deadline exceeded", "eof")):
        return None, token_data, "transport"
      return None, token_data, "other"

    payload = json.loads(proc.stdout)
    cmd_data = ((payload.get("command") or {}).get("data")) if isinstance(payload, dict) else None
    limits = extract_limits(cmd_data)
    if limits is None:
      return None, token_data, "other"
    return limits, token_data, ""
  except subprocess.TimeoutExpired:
    return None, token_data, "transport"
  except Exception:
    return None, token_data, "other"
  finally:
    if use_temp:
      shutil.rmtree(work_home, ignore_errors=True)


def collect_account_limits(
  home: Path,
  token_data: dict[str, Any] | None,
  force: bool,
  identity_hint: str = "",
  existing_plan: str = "",
  persist_to: Path | None = None,
  sync_keyring: bool = False,
) -> dict[str, Any]:
  result: dict[str, Any] = {
    "limits": [],
    "tierLabel": existing_plan,
    "usageStatusText": "",
    "authHelpText": "",
    "live": False,
    "fetchedAtMs": 0,
    "retryAdvised": False,
  }
  if not isinstance(token_data, dict) or not agy_accounts.token_valid(token_data):
    result.update(usageStatusText="Waiting for auth", authHelpText=AUTH_HELP)
    return result

  cache = cache_for_token(token_data, identity_hint)
  if cache:
    cached_tier = str(cache.data.get("tierLabel") or "")
    result.update(limits=cache.limits, tierLabel=cached_tier or existing_plan, fetchedAtMs=cache.fetched_at)
    if cache.fresh(force, allow_empty=True):
      result["live"] = True
      return result

  # 1) Prefer `agy usage --json` (auto-refreshes expired token + returns both Gemini & 3P groups).
  limits, token_data, err = probe_via_agy_cli(home, token_data, persist_to=persist_to, sync_keyring=sync_keyring)
  tier = result["tierLabel"]

  fields = agy_accounts.token_fields(token_data)
  access = fields["accessToken"]

  # 2) Fetch plan tier (loadCodeAssist) when we have a fresh access token.
  if access and (not tier or force):
    try:
      assist = post_cloud_code("loadCodeAssist", access)
      found_tier = agy_accounts.extract_tier(assist)
      if found_tier:
        tier = found_tier
      # Fallback to direct retrieveUserQuotaSummary if agy binary wasn't available.
      if limits is None and err == "no_binary":
        limits = extract_limits(post_cloud_code("retrieveUserQuotaSummary", access, project_body(assist)))
    except HttpError as http_err:
      if limits is None:
        if http_err.status in (401, 403):
          err = "auth"
        elif http_err.transport:
          err = "transport"
        else:
          err = "other"

  if limits is not None:
    fetched = cache.save(limits, tierLabel=tier) if cache else now_ms()
    result.update(limits=limits, tierLabel=tier, live=True, fetchedAtMs=fetched, usageStatusText="", authHelpText="", retryAdvised=False)
    return result

  # Probe failed; surface cached limits (if any) plus clear status.
  if err == "auth":
    result.update(usageStatusText="Sign-in expired", authHelpText="Antigravity sign-in expired. Click Sign-in required to sign in again.")
  elif err == "transport":
    result.update(authHelpText="Couldn't reach Google's quota service. Retrying shortly.", retryAdvised=True)
    if not result["limits"]:
      result["usageStatusText"] = "Antigravity limits unavailable"
  else:
    result.update(authHelpText="Couldn't refresh Antigravity limits right now.")
    if not result["limits"]:
      result["usageStatusText"] = "Antigravity limits unavailable"
  return result


# -------------------------------------------------------------- local stats


MODEL_SELECTION = re.compile(r"Model Selection` (?:from .+? )?to (.+?)\.(?:\s|$|<)")


def model_key(name: str) -> str:
  key = re.sub(r"[\s_]+", "-", re.sub(r"[()]", " ", str(name or "")).strip().lower())
  return re.sub(r"-+", "-", key).strip("-")


def step_model(step: dict[str, Any]) -> str:
  for field in ("model", "model_name", "model_id"):
    value = step.get(field)
    if isinstance(value, str) and model_key(value):
      return model_key(value)
  return ""


def selected_model(step: dict[str, Any]) -> str:
  content = step.get("content")
  if not isinstance(content, str) or "Model Selection" not in content:
    return ""
  match = MODEL_SELECTION.search(content)
  return model_key(match.group(1)) if match else ""


def step_tokens(step: dict[str, Any]) -> tuple[int, int, int, int] | None:
  usage = step.get("usage")
  for source in ([usage] if isinstance(usage, dict) else []) + [step]:
    if "prompt_token_count" in source or "candidates_token_count" in source:
      prompt = number(source.get("prompt_token_count"))
      cached = min(prompt, number(source.get("cached_content_token_count")))
      output = number(source.get("candidates_token_count")) + number(source.get("thoughts_token_count"))
      return prompt - cached, output, cached, 0
    if any(key in source for key in ("input_tokens", "output_tokens", "cache_read_tokens", "cache_write_tokens")):
      return (
        number(source.get("input_tokens")),
        number(source.get("output_tokens")),
        number(source.get("cache_read_tokens")),
        number(source.get("cache_write_tokens")),
      )
  return None


def agy_data_roots() -> list[Path]:
  roots = [agy_accounts.default_agy_dir()]
  t3_root = Path.home() / ".t3" / "userdata" / "providers" / "antigravity"
  if t3_root.is_dir():
    roots.extend(sorted(p for p in t3_root.glob("*/antigravity-acp") if p.is_dir()))
  return canonical_roots([r for r in roots if r.exists()])


def session_roots() -> list[Path]:
  roots = pi_session_roots()
  openclaw = Path(os.environ.get("OPENCLAW_STATE_DIR") or (Path.home() / ".openclaw"))
  try:
    roots.extend(sorted(child / "sessions" for child in (openclaw / "agents").iterdir() if child.is_dir()))
  except OSError:
    pass
  return canonical_roots(roots)


def pi_billed_here(provider: str, model: str, entry: Any) -> bool:
  return provider == "google-antigravity"


def opencode_billed_here(provider: str, model: str, entry: Any) -> bool:
  return provider.startswith("google") and model.startswith("antigravity-")


def local_stats(roots: list[Path], problems: list[str] | None = None) -> dict[str, Any]:
  problems = [] if problems is None else problems
  stats = Stats()
  seen_transcripts: set[str] = set()

  for root in roots:
    summaries = []
    db = root / "conversation_summaries.db"
    if db.is_file():
      try:
        conn = sqlite3.connect(db.resolve().as_uri() + "?mode=ro", uri=True, timeout=2)
        try:
          cols = {row[1] for row in conn.execute("PRAGMA table_info(conversation_summaries)")}
          parent = "parent_conversation_id" if "parent_conversation_id" in cols else "NULL"
          summaries = conn.execute(f"SELECT conversation_id, last_modified_time, {parent} FROM conversation_summaries").fetchall()
        finally:
          conn.close()
      except sqlite3.Error:
        problems.append(f"summaries:{root}")

    parents = {str(conv): str(par) for conv, _, par in summaries if conv and par}

    def session_of(conversation: str) -> str:
      conv, seen = str(conversation), set()
      while conv in parents and conv not in seen:
        seen.add(conv)
        conv = parents[conv]
      return conv

    hist = root / "history.jsonl"
    if hist.is_file():
      try:
        for line in hist.read_text(encoding="utf-8", errors="ignore").splitlines():
          try:
            entry = json.loads(line)
          except ValueError:
            continue
          if not isinstance(entry, dict):
            continue
          day = local_day(entry.get("timestamp"))
          if not day:
            continue
          conv = entry.get("conversationId") or entry.get("conversation_id") or entry.get("sessionId")
          stats.add_prompts(day, session_of(conv) if conv else None)
      except OSError:
        problems.append(f"history:{root}")

    for conv, modified, _ in summaries:
      if conv:
        stats.add_prompts(stats.today if local_day(modified) == stats.today else None, session_of(conv), 0)

    brain = root / "brain"
    if brain.is_dir():
      for transcript in brain.glob("*/.system_generated/logs/transcript.jsonl"):
        conv_id = transcript.parent.parent.parent.name
        if conv_id in seen_transcripts:
          continue
        seen_transcripts.add(conv_id)
        try:
          lines = transcript.read_text(encoding="utf-8", errors="ignore").splitlines()
        except OSError:
          problems.append(str(transcript))
          continue
        current = ""
        for line in lines:
          try:
            step = json.loads(line)
          except ValueError:
            continue
          if not isinstance(step, dict):
            continue
          current = step_model(step) or selected_model(step) or current
          tokens = step_tokens(step)
          if not tokens or not any(tokens):
            continue
          stats.add(local_day(step.get("created_at") or step.get("timestamp")) or None, None, current or "unknown", *tokens, prompts=0)

  pi_rows, pi_complete = scan_pi_sessions(r'"provider"\s*:\s*"google-antigravity"', pi_billed_here, session_roots())
  db_rows, db_complete = scan_opencode(["google"], opencode_billed_here)
  if not pi_complete:
    problems.append("sessions")
  if not db_complete:
    problems.append("opencode")
  for row in pi_rows + db_rows:
    stats.add_row(row, model_key(row.model) or "unknown")

  snapshot = stats.snapshot()
  return {"hasLocalStats": snapshot["totalPrompts"] > 0 or bool(stats.sessions) or bool(snapshot["modelUsage"]), **snapshot}


def cached_local_stats(max_age: int) -> dict[str, Any]:
  roots = agy_data_roots()

  def scan():
    problems: list[str] = []
    stats = local_stats(roots, problems)
    return stats, not problems

  return cached_scan(AGENT_ID + "-v2", [*roots, opencode_db(), *session_roots()], max_age, scan)


# -------------------------------------------------------------------- main


def collect_record(force: bool, limits_only: bool) -> dict[str, Any]:
  stats = cached_local_stats(scan_max_age(force, limits_only))
  reg_exists = agy_accounts.registry_path().is_file()

  if reg_exists:
    reg = agy_accounts.load_registry()
    reg_accounts = reg["accounts"]
    active_id = reg["active"]

    def probe_one(acct: dict[str, Any]) -> dict[str, Any]:
      home = agy_accounts.account_home(acct)
      tfile = agy_accounts.token_path(home)
      tdata = read_json(tfile)
      if acct.get("primary") and (not isinstance(tdata, dict) or not agy_accounts.token_valid(tdata)):
        tdata = agy_accounts.read_primary_source_token()
      is_active = acct["id"] == active_id
      hint = str(acct.get("email") or acct.get("accountId") or acct["id"])
      res = collect_account_limits(
        home=home,
        token_data=tdata,
        force=force,
        identity_hint=hint,
        existing_plan=str(acct.get("plan") or ""),
        persist_to=tfile,
        sync_keyring=is_active,
      )
      acct_view = dict(acct, active=is_active)
      return account_entry(acct_view, res, res["tierLabel"])

    if len(reg_accounts) > 1:
      with concurrent.futures.ThreadPoolExecutor(max_workers=min(4, len(reg_accounts))) as pool:
        accounts = list(pool.map(probe_one, reg_accounts))
    else:
      accounts = [probe_one(a) for a in reg_accounts]

    current = next((a for a in accounts if a["active"]), accounts[0] if accounts else None)
    ready = bool(accounts) or bool(stats.get("hasLocalStats"))
    record = base_record(
      AGENT_ID,
      AGENT_NAME,
      ready=ready,
      tierLabel=current["plan"] if current else "",
      usageStatusText=current["usageStatusText"] if current else "",
      authHelpText=current["authHelpText"] if current else "",
      limits=current["limits"] if current else [],
      limitsStale=current["stale"] if current else False,
      limitsFetchedAt=current["fetchedAt"] if current else 0,
      retryAdvised=any(a.get("retryAdvised") for a in accounts),
    )
    record.update(stats)
    if len(accounts) >= 2:
      record["accountSwitch"] = {"mode": reg["switch"], "threshold": reg["threshold"]}
      record["accounts"] = accounts
    return record

  # Single-account mode (no multi-account registry yet).
  keyring_tok = agy_accounts.read_keyring_token()
  token_data = keyring_tok or agy_accounts.read_primary_source_token()
  ready = bool(token_data) or bool(stats.get("hasLocalStats"))
  if ready:
    limits = collect_account_limits(
      home=agy_accounts.primary_home(),
      token_data=token_data,
      force=force,
      sync_keyring=keyring_tok is not None,
    )
  else:
    limits = {"limits": [], "tierLabel": "", "usageStatusText": "", "authHelpText": "", "live": False, "fetchedAtMs": 0, "retryAdvised": False}

  record = base_record(
    AGENT_ID,
    AGENT_NAME,
    ready=ready,
    tierLabel=limits["tierLabel"],
    usageStatusText=limits["usageStatusText"],
    authHelpText=limits["authHelpText"],
    limits=limits["limits"],
    limitsStale=not limits["live"] and bool(limits["limits"]),
    limitsFetchedAt=limits["fetchedAtMs"],
    retryAdvised=limits["retryAdvised"],
  )
  record.update(stats)
  return record


def write_record(record: dict[str, Any]) -> None:
  path = agy_accounts.usage_record_path()
  path.parent.mkdir(parents=True, exist_ok=True)
  fd, tmp = tempfile.mkstemp(prefix=".agy.", dir=str(path.parent))
  try:
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
      json.dump(record, handle, separators=(",", ":"))
      handle.write("\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)
  except Exception:
    Path(tmp).unlink(missing_ok=True)
    raise


def main() -> int:
  parser = argparse.ArgumentParser()
  parser.add_argument("--force", action="store_true")
  parser.add_argument("--limits-only", action="store_true")
  parser.add_argument("--write", action="store_true", help="Write directly to ~/.local/state/omarchy/agents/usage/agy.json")
  args = parser.parse_args()

  record = collect_record(args.force, args.limits_only)
  if args.write:
    write_record(record)
  else:
    emit(record)
  return 0


if __name__ == "__main__":
  sys.exit(main())
