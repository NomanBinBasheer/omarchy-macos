#!/usr/bin/python3
"""Manage Google Antigravity accounts for the cloned Omarchy Agents panel.

Supports:
  check                                   Check claude/codex/grok + agy sign-in state
  add [--events] [--reauth <id>] [label]  Sign in to a first, additional, or existing Antigravity account
  list                                    Print Antigravity account registry JSON
  use <id|next>                           Switch active Antigravity account (syncs keyring)
  rename <id> <label>                     Rename an Antigravity account
  remove <id>                             Remove a non-primary Antigravity account
  mode <manual|auto> [threshold]          Set account switch mode
  autoswitch                              Evaluate threshold-based autoswitch
"""

from __future__ import annotations

import base64
import datetime as dt
import fcntl
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

PLUGIN_DIR = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(PLUGIN_DIR))

DEFAULT_THRESHOLD = 95
RESERVED_IDS = {"next", "add", "claude", "codex", "grok", "agy", "primary"}
SWITCH_MODES = ("manual", "auto")
DEFAULT_CLOUD_CODE_URL = "https://daily-cloudcode-pa.googleapis.com"
KEYRING_LABEL = "Password for 'antigravity' on 'gemini'"
MAX_TEXT_LEN = 256


class AccountError(Exception):
  pass


# ------------------------------------------------------------------- paths


def state_root() -> Path:
  return Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state")) / "omarchy" / "agents"


def accounts_root() -> Path:
  return state_root() / "accounts"


def registry_path() -> Path:
  return accounts_root() / "agy.json"


def agy_accounts_dir() -> Path:
  return accounts_root() / "agy"


def usage_record_path() -> Path:
  return state_root() / "usage" / "agy.json"


def primary_home() -> Path:
  return agy_accounts_dir() / "main"


def account_home(account: dict[str, Any]) -> Path:
  home = str(account.get("home") or "").strip()
  return Path(home) if home else primary_home()


def token_path(home: Path) -> Path:
  return home / ".gemini" / "antigravity-cli" / "antigravity-oauth-token"


def default_agy_dir() -> Path:
  return Path(os.environ.get("AGY_DIR") or (Path.home() / ".gemini" / "antigravity-cli"))


def find_agy_binary() -> str | None:
  found = shutil.which("agy")
  if found and os.access(found, os.X_OK):
    return found
  mise_candidate = Path.home() / ".local" / "share" / "mise" / "installs" / "antigravity-cli" / "latest" / "agy"
  if mise_candidate.is_file() and os.access(mise_candidate, os.X_OK):
    return str(mise_candidate)
  mise = shutil.which("mise")
  if mise:
    try:
      out = subprocess.run([mise, "which", "agy"], capture_output=True, text=True, timeout=8)
      resolved = out.stdout.strip()
      if out.returncode == 0 and resolved and os.path.isfile(resolved):
        return resolved
    except Exception:
      pass
  return None


# ------------------------------------------------------------------ helpers


def clean_text(value: Any, max_len: int = MAX_TEXT_LEN) -> str:
  text = str(value or "")
  text = re.sub(r"[\x00-\x1f\x7f]+", " ", text).strip()
  return text[:max_len]


def read_json(path: Path) -> Any:
  try:
    return json.loads(path.read_text(encoding="utf-8"))
  except Exception:
    return None


def write_json_atomic(path: Path, data: Any, mode: int = 0o600) -> None:
  path.parent.mkdir(parents=True, exist_ok=True)
  try:
    os.chmod(path.parent, 0o700)
  except OSError:
    pass
  fd, tmp = tempfile.mkstemp(prefix=path.name + ".", dir=str(path.parent))
  try:
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
      json.dump(data, handle, indent=2)
      handle.write("\n")
    os.chmod(tmp, mode)
    os.replace(tmp, path)
  except Exception:
    Path(tmp).unlink(missing_ok=True)
    raise


def tr(lookup: str, english: str, *args: Any) -> str:
  key = lookup.split()[1]
  values = [str(arg) for arg in args]
  try:
    text = subprocess.run(["omarchy-i18n", key, *values], capture_output=True, text=True, check=True).stdout
  except (OSError, subprocess.CalledProcessError):
    text = ""
  if not text or text == key:
    text = english
    for index in range(len(values), 0, -1):
      text = text.replace(f"%{index}", values[index - 1])
  return text


def notify(title: str, body: str = "", critical: bool = False) -> None:
  cmd = ["omarchy-notification-send", "--app-name", "Omarchy Agents", "-g", "󰚩"]
  if critical:
    cmd += ["-u", "critical"]
  cmd.append(clean_text(title, 200))
  if body:
    cmd.append(clean_text(body, 400))
  subprocess.run(cmd, check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def slug(label: str) -> str:
  return re.sub(r"[^a-z0-9]+", "-", label.lower()).strip("-")


def jwt_claims(token: str) -> dict[str, Any]:
  try:
    payload = str(token or "").split(".")[1]
    payload += "=" * (-len(payload) % 4)
    claims = json.loads(base64.urlsafe_b64decode(payload.encode("ascii")))
    return claims if isinstance(claims, dict) else {}
  except Exception:
    return {}


def parse_time(value: Any) -> dt.datetime | None:
  if value is None or value == "" or isinstance(value, bool):
    return None
  try:
    if isinstance(value, (int, float)) or str(value).isdigit():
      stamp = float(value)
      if not stamp > 0:
        return None
      return dt.datetime.fromtimestamp(stamp / 1000 if stamp > 1e12 else stamp, dt.timezone.utc)
    raw = str(value).replace("Z", "+00:00")
    # Python <3.11 or nanosecond fractional seconds: trim >6 fractional digits.
    raw = re.sub(r"(\.\d{6})\d+", r"\1", raw)
    parsed = dt.datetime.fromisoformat(raw)
    if parsed.tzinfo is None:
      parsed = parsed.replace(tzinfo=dt.timezone.utc)
    return parsed
  except Exception:
    return None


def token_fields(data: Any) -> dict[str, Any]:
  if not isinstance(data, dict):
    return {"accessToken": "", "refreshToken": "", "expiresAt": 0.0, "idToken": ""}
  tok = data.get("token") if isinstance(data.get("token"), dict) else {}
  expires = parse_time(tok.get("expiry") or data.get("expiry"))
  return {
    "accessToken": str(tok.get("access_token") or data.get("access_token") or ""),
    "refreshToken": str(tok.get("refresh_token") or data.get("refresh_token") or ""),
    "expiresAt": expires.timestamp() if expires else 0.0,
    "idToken": str(data.get("id_token") or tok.get("id_token") or ""),
  }


def token_valid(data: Any) -> bool:
  fields = token_fields(data)
  return bool(fields["accessToken"] or fields["refreshToken"])


def token_fresh(data: Any) -> bool:
  fields = token_fields(data)
  if not fields["accessToken"]:
    return False
  return not fields["expiresAt"] or fields["expiresAt"] > (time.time() + 30)


def read_keyring_token() -> dict[str, Any] | None:
  try:
    raw = subprocess.check_output(
      ["secret-tool", "lookup", "service", "gemini", "username", "antigravity"],
      text=True, stderr=subprocess.DEVNULL, timeout=3,
    )
    data = json.loads(raw) if raw.strip() else None
    return data if isinstance(data, dict) and token_valid(data) else None
  except Exception:
    return None


def write_keyring_token(data: dict[str, Any]) -> bool:
  try:
    proc = subprocess.run(
      ["secret-tool", "store", f"--label={KEYRING_LABEL}", "service", "gemini", "username", "antigravity"],
      input=json.dumps(data), text=True, capture_output=True, timeout=5,
    )
    return proc.returncode == 0
  except Exception:
    return False


def read_t3_tokens() -> list[tuple[Path, dict[str, Any]]]:
  root = Path.home() / ".t3" / "userdata" / "providers" / "antigravity"
  if not root.is_dir():
    return []
  found = []
  for path in sorted(root.glob("*/antigravity-acp/antigravity-oauth-token")):
    data = read_json(path)
    if isinstance(data, dict) and token_valid(data):
      found.append((path, data))
  found.sort(key=lambda item: token_fields(item[1])["expiresAt"], reverse=True)
  return found


def read_primary_source_token() -> dict[str, Any] | None:
  """Read an existing Antigravity sign-in from keyring, agy file, or T3 Code."""
  for candidate in (
    read_keyring_token(),
    read_json(default_agy_dir() / "antigravity-oauth-token"),
    read_json(token_path(primary_home())),
  ):
    if isinstance(candidate, dict) and token_valid(candidate):
      return candidate
  t3 = read_t3_tokens()
  return t3[0][1] if t3 else None


def normalize_tier_label(name: str, tier_id: str = "") -> str:
  for word in ("ultra", "pro", "free"):
    if word in tier_id.lower() or word in name.lower():
      return word.capitalize()
  if name.lower().startswith("google ai "):
    return name[10:].strip()
  return clean_text(name or tier_id.replace("-tier", "").capitalize(), 64)


def extract_tier(data: Any) -> str:
  if not isinstance(data, dict):
    return ""
  for key in ("paidTier", "currentTier"):
    tier = data.get(key)
    if isinstance(tier, dict):
      name = str(tier.get("name") or "").strip()
      tier_id = str(tier.get("id") or "").strip()
      if name or tier_id:
        return normalize_tier_label(name, tier_id)
  return ""


def refresh_home_via_agy(home: Path) -> bool:
  agy = find_agy_binary()
  if not agy or not token_path(home).is_file():
    return False
  env = dict(os.environ, HOME=str(home), DBUS_SESSION_BUS_ADDRESS="")
  try:
    proc = subprocess.run(
      [agy, "usage", "--json"],
      stdin=subprocess.DEVNULL, capture_output=True, text=True, env=env, timeout=25,
    )
    return proc.returncode == 0
  except Exception:
    return False


def http_json(url: str, token: str, body: dict[str, Any] | None = None, user_agent: str | None = None) -> dict[str, Any] | None:
  headers = {"Authorization": f"Bearer {token}"}
  data = None
  if body is not None:
    headers["Content-Type"] = "application/json"
    data = json.dumps(body).encode("utf-8")
  if user_agent:
    headers["User-Agent"] = user_agent
  req = urllib.request.Request(url, data=data, headers=headers)
  try:
    with urllib.request.urlopen(req, timeout=8) as resp:
      raw = resp.read(262144)
      parsed = json.loads(raw.decode("utf-8"))
      return parsed if isinstance(parsed, dict) else None
  except Exception:
    return None


def fetch_identity(home: Path, existing: dict[str, Any] | None = None) -> dict[str, str]:
  """Identify who an isolated Antigravity home is signed in as."""
  tfile = token_path(home)
  data = read_json(tfile)
  if not isinstance(data, dict) or not token_valid(data):
    return {"accountId": "", "email": "", "org": "", "plan": ""}

  if not token_fresh(data):
    refresh_home_via_agy(home)
    refreshed = read_json(tfile)
    if isinstance(refreshed, dict) and token_valid(refreshed):
      data = refreshed

  fields = token_fields(data)
  access = fields["accessToken"]
  claims = jwt_claims(fields["idToken"])

  account_id = str(claims.get("sub") or "")
  email = str(claims.get("email") or "")
  plan = str((existing or {}).get("plan") or "")

  if access:
    userinfo = http_json("https://www.googleapis.com/oauth2/v2/userinfo", access)
    if isinstance(userinfo, dict):
      account_id = clean_text(userinfo.get("id") or account_id, 128)
      email = clean_text(userinfo.get("email") or email, 160)

    base = (os.environ.get("CLOUD_CODE_URL") or DEFAULT_CLOUD_CODE_URL).rstrip("/")
    if not base.startswith("https://"):
      base = DEFAULT_CLOUD_CODE_URL
    assist = http_json(f"{base}/v1internal:loadCodeAssist", access, body={}, user_agent="antigravity")
    if isinstance(assist, dict):
      found_tier = extract_tier(assist)
      if found_tier:
        plan = found_tier

  if not account_id and existing:
    account_id = clean_text(existing.get("accountId") or "", 128)
  if not email and existing:
    email = clean_text(existing.get("email") or "", 160)
  if not account_id and email:
    account_id = f"email:{email.lower()}"
  if not account_id and fields["refreshToken"]:
    account_id = "tok:" + hashlib.sha256(fields["refreshToken"].encode("utf-8")).hexdigest()[:24]

  return {
    "accountId": account_id,
    "email": email,
    "org": "",
    "plan": clean_text(plan, 64),
  }


# ---------------------------------------------------------------- registry


def empty_registry() -> dict[str, Any]:
  return {"active": "main", "switch": "manual", "threshold": DEFAULT_THRESHOLD, "alert": "", "accounts": []}


def ensure_primary_token_backed_up() -> Path:
  """Make sure accounts/agy/main has a copy of the primary Antigravity token."""
  home = primary_home()
  tfile = token_path(home)
  if not tfile.is_file():
    source = read_primary_source_token()
    if source:
      write_json_atomic(tfile, source, mode=0o600)
  return home


def primary_entry() -> dict[str, Any]:
  home = ensure_primary_token_backed_up()
  entry: dict[str, Any] = {"id": "main", "label": "Main", "home": str(home), "primary": True}
  if token_path(home).is_file():
    entry.update(fetch_identity(home))
  else:
    entry.update({"accountId": "", "email": "", "org": "", "plan": ""})
  return entry


def normalized(data: Any) -> dict[str, Any]:
  registry = empty_registry()
  if isinstance(data, dict):
    for key in registry:
      if key in data:
        registry[key] = data[key]
  accounts = [a for a in registry["accounts"] if isinstance(a, dict) and a.get("id")]
  if not any(a.get("primary") for a in accounts):
    accounts.insert(0, primary_entry())
  registry["accounts"] = accounts
  if registry["switch"] not in SWITCH_MODES:
    registry["switch"] = "manual"
  try:
    registry["threshold"] = max(50, min(100, int(registry["threshold"])))
  except Exception:
    registry["threshold"] = DEFAULT_THRESHOLD
  if not find_account(registry, registry["active"]):
    registry["active"] = accounts[0]["id"]
  return registry


def load_registry() -> dict[str, Any]:
  return normalized(read_json(registry_path()))


def save_registry(registry: dict[str, Any]) -> None:
  write_json_atomic(registry_path(), registry, mode=0o600)


class Locked:
  def __init__(self, save_on_exit: bool = True):
    self.save_on_exit = save_on_exit

  def __enter__(self) -> dict[str, Any]:
    accounts_root().mkdir(parents=True, exist_ok=True)
    os.chmod(accounts_root(), 0o700)
    self.handle = open(accounts_root() / ".agy.lock", "w", encoding="utf-8")
    fcntl.flock(self.handle, fcntl.LOCK_EX)
    self.registry = load_registry()
    return self.registry

  def __exit__(self, kind, value, tb) -> None:
    try:
      if kind is None and self.save_on_exit:
        save_registry(self.registry)
    finally:
      fcntl.flock(self.handle, fcntl.LOCK_UN)
      self.handle.close()


def find_account(registry: dict[str, Any], target: str) -> dict[str, Any] | None:
  for account in registry["accounts"]:
    if account.get("id") == target:
      return account
  if target in ("primary", ":primary"):
    for account in registry["accounts"]:
      if account.get("primary"):
        return account
  return None


def active_account(registry: dict[str, Any]) -> dict[str, Any]:
  return find_account(registry, registry["active"]) or registry["accounts"][0]


def unique_id(registry: dict[str, Any], label: str, keep: dict[str, Any] | None = None) -> str:
  base = slug(label) or "account"
  account_id, n = base, 2
  while True:
    taken = find_account(registry, account_id)
    if account_id not in RESERVED_IDS and (taken is None or taken is keep):
      if keep is not None or not (agy_accounts_dir() / account_id).exists():
        return account_id
    account_id, n = f"{base}-{n}", n + 1


def primary_signed_in() -> bool:
  if registry_path().is_file():
    reg = load_registry()
    prim = find_account(reg, "primary")
    if prim and token_path(account_home(prim)).is_file():
      return True
  return read_primary_source_token() is not None


def sync_active_to_keyring(account: dict[str, Any]) -> None:
  """Sync the active Antigravity account's token into Secret Service keyring."""
  data = read_json(token_path(account_home(account)))
  if not isinstance(data, dict) or not token_valid(data):
    return
  if not write_keyring_token(data):
    # Fallback when Secret Service is unavailable.
    write_json_atomic(default_agy_dir() / "antigravity-oauth-token", data, mode=0o600)


def trigger_collector(force: bool = True, background: bool = True) -> None:
  collector = PLUGIN_DIR / "agy_collector.py"
  if not collector.is_file():
    return
  cmd = [sys.executable, str(collector), "--write"]
  if force:
    cmd.append("--force")
  if background:
    subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
  else:
    subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


# --------------------------------------------------------------- commands


def cmd_check() -> int:
  # Preserve stock checks for claude, codex, grok.
  try:
    proc = subprocess.run(["omarchy-agent-account-add", "--check"], capture_output=True, text=True, timeout=10)
    if proc.stdout:
      sys.stdout.write(proc.stdout)
      if not proc.stdout.endswith("\n"):
        sys.stdout.write("\n")
  except Exception:
    pass
  print(f"agy {'additional' if primary_signed_in() else 'first'}")
  sys.stdout.flush()
  return 0


def launch_browser(url: str, private: bool) -> None:
  cmd = ["omarchy-launch-browser", "--private", url] if private else ["omarchy-launch-browser", url]
  try:
    subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
  except Exception:
    pass


def run_agy_login(target_home: Path, private: bool, events: bool) -> tuple[bool, str]:
  agy = find_agy_binary()
  if not agy:
    return False, "Antigravity CLI (`agy`) is not installed."

  gemini_dir = target_home / ".gemini"
  gemini_dir.mkdir(parents=True, exist_ok=True)
  os.chmod(target_home, 0o700)

  env = dict(os.environ, HOME=str(target_home), DBUS_SESSION_BUS_ADDRESS="")
  proc = subprocess.Popen(
    [agy, "acp", "--login", "--gemini-dir", str(gemini_dir), "--app-data-dir", "antigravity-cli"],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    env=env,
    text=True,
    bufsize=1,
  )

  cancelled = False

  def handle_sig(signum, frame):
    nonlocal cancelled
    cancelled = True
    try:
      proc.terminate()
    except Exception:
      pass

  old_term = signal.signal(signal.SIGTERM, handle_sig)
  old_int = signal.signal(signal.SIGINT, handle_sig)

  # Forward user-pasted code / redirect URL from our stdin to agy acp --login.
  def forward_stdin():
    try:
      for line in sys.stdin:
        if proc.poll() is not None:
          break
        if proc.stdin:
          proc.stdin.write(line)
          proc.stdin.flush()
    except Exception:
      pass

  reader = threading.Thread(target=forward_stdin, daemon=True)
  reader.start()

  opened = False
  last_error = ""
  try:
    assert proc.stdout is not None
    for raw_line in proc.stdout:
      line = raw_line.rstrip("\r\n")
      match = re.search(r"(https://accounts\.google\.com/\S+)", line)
      if match and not opened:
        opened = True
        url = match.group(1)
        launch_browser(url, private=private)
        # Emit URL for Panel.qml's "Reopen sign-in page" link.
        print(url, flush=True)
        if events:
          status = (
            tr("omarchy-i18n agents.signInPrivate", "Sign in as the account you're adding in the private window that opens.")
            if private
            else tr("omarchy-i18n agents.signInBrowser", "Sign in to %1 in the browser window that opens.", "Antigravity")
          )
          print(f"@@omarchy status {status}", flush=True)
        else:
          print(f"Open in browser:\n  {url}", flush=True)
      elif line.strip():
        if not events:
          print(line, flush=True)
        low = line.lower()
        if "error" in low or "failed" in low or "cancelled" in low:
          last_error = clean_text(line, 200)
    code = proc.wait()
  finally:
    signal.signal(signal.SIGTERM, old_term)
    signal.signal(signal.SIGINT, old_int)
    try:
      if proc.stdin:
        proc.stdin.close()
    except Exception:
      pass

  if cancelled:
    return False, "__cancelled__"
  tfile = token_path(target_home)
  if code == 0 and tfile.is_file() and token_valid(read_json(tfile)):
    return True, ""
  return False, last_error or tr("omarchy-i18n agents.signInFailed", "Could not sign in to %1.", "Antigravity")


def cmd_add(args: list[str]) -> int:
  events = False
  reauth = ""
  positional: list[str] = []
  i = 0
  while i < len(args):
    arg = args[i]
    if arg == "--events":
      events = True
    elif arg == "--reauth":
      if i + 1 >= len(args):
        raise AccountError("Missing account id for --reauth")
      reauth = args[i + 1]
      i += 1
    elif not arg.startswith("--"):
      positional.append(arg)
    i += 1

  label = clean_text(positional[0] if positional else "", 80)

  def say(msg: str) -> None:
    if events:
      print(f"@@omarchy status {clean_text(msg, 200)}", flush=True)
    else:
      print(msg, flush=True)

  def finish(msg: str) -> None:
    if events:
      print(f"@@omarchy done {clean_text(msg, 200)}", flush=True)
      notify(msg)
    else:
      print(f"\n{msg}", flush=True)

  def fail(msg: str) -> int:
    if msg == "__cancelled__":
      return 130
    if events:
      print(f"@@omarchy error {clean_text(msg, 200)}", flush=True)
      notify(tr("omarchy-i18n agents.addFailed", "Couldn't add %1", "Antigravity"), msg, critical=True)
    else:
      print(msg, file=sys.stderr)
    return 1

  pending_root = agy_accounts_dir() / ".pending"
  pending_root.mkdir(parents=True, exist_ok=True)
  os.chmod(agy_accounts_dir(), 0o700)
  pending_home = Path(tempfile.mkdtemp(prefix="login-", dir=str(pending_root)))

  try:
    # Re-authenticate an existing account.
    if reauth:
      is_primary_reauth = reauth in (":primary", "primary", "main")
      target_acct = None
      if registry_path().is_file():
        reg = load_registry()
        target_acct = find_account(reg, reauth)
        if not target_acct:
          return fail(tr("omarchy-i18n agents.noAccountNamed", "No %1 account named %2", "Antigravity", reauth))
        is_primary_reauth = bool(target_acct.get("primary"))

      say(
        tr("omarchy-i18n agents.signInAgainBrowser", "Sign in to %1 again in the browser window that opens.", "Antigravity")
        if is_primary_reauth
        else tr("omarchy-i18n agents.signInAgainPrivate", "Sign in again in the private window that opens.")
      )
      ok, err = run_agy_login(pending_home, private=not is_primary_reauth, events=events)
      if not ok:
        return fail(err)

      new_token = read_json(token_path(pending_home))
      ident = fetch_identity(pending_home)

      if registry_path().is_file():
        with Locked() as reg:
          acct = find_account(reg, reauth)
          if not acct:
            return fail(tr("omarchy-i18n agents.noAccountNamed", "No %1 account named %2", "Antigravity", reauth))
          dest = account_home(acct)
          write_json_atomic(token_path(dest), new_token, mode=0o600)
          acct.update({k: v for k, v in ident.items() if v})
          if reg["active"] == acct["id"]:
            sync_active_to_keyring(acct)
      else:
        write_json_atomic(token_path(primary_home()), new_token, mode=0o600)
        if not write_keyring_token(new_token):
          write_json_atomic(default_agy_dir() / "antigravity-oauth-token", new_token, mode=0o600)

      trigger_collector(force=True, background=True)
      finish(tr("omarchy-i18n agents.signedInAgain", "Signed in to %1 again.", "Antigravity"))
      return 0

    # First sign-in on a machine with no Antigravity login yet.
    if not primary_signed_in():
      say(tr("omarchy-i18n agents.signInBrowser", "Sign in to %1 in the browser window that opens.", "Antigravity"))
      ok, err = run_agy_login(pending_home, private=False, events=events)
      if not ok:
        return fail(err)

      new_token = read_json(token_path(pending_home))
      write_json_atomic(token_path(primary_home()), new_token, mode=0o600)
      if not write_keyring_token(new_token):
        write_json_atomic(default_agy_dir() / "antigravity-oauth-token", new_token, mode=0o600)

      trigger_collector(force=True, background=True)
      finish(tr("omarchy-i18n agents.signedIn", "Signed in to %1.", "Antigravity"))
      return 0

    # Additional account sign-in.
    say(tr("omarchy-i18n agents.signInPrivate", "Sign in as the account you're adding in the private window that opens."))
    ok, err = run_agy_login(pending_home, private=True, events=events)
    if not ok:
      return fail(err)

    found = fetch_identity(pending_home)
    if not found["accountId"]:
      return fail(tr("omarchy-i18n agents.loginUnfinished", "The login didn't finish, so no account was added."))

    with Locked(save_on_exit=False) as reg:
      # Refresh identities of existing accounts (including primary) for duplicate check.
      for acct in reg["accounts"]:
        home = account_home(acct)
        if acct.get("primary") and not token_path(home).is_file():
          ensure_primary_token_backed_up()
        if token_path(home).is_file():
          refreshed = fetch_identity(home, existing=acct)
          for k, v in refreshed.items():
            if v:
              acct[k] = v

      for acct in reg["accounts"]:
        same_id = bool(acct.get("accountId") and acct.get("accountId") == found["accountId"])
        same_email = bool(acct.get("email") and found["email"] and acct["email"].lower() == found["email"].lower())
        if same_id or same_email:
          if found["email"]:
            return fail(tr("omarchy-i18n agents.sameAccountEmail", "That's %1 (%2). Try again, and sign in as the other account in the private window.", acct["label"], found["email"]))
          return fail(tr("omarchy-i18n agents.sameAccount", "That's %1 (already added). Try again, and sign in as the other account in the private window.", acct["label"]))

      final_label = label or (found["email"].split("@")[0] if found["email"] else "Account")
      account_id = unique_id(reg, final_label)
      dest_home = agy_accounts_dir() / account_id
      pending_home.rename(dest_home)
      pending_home = None  # Moved successfully; don't delete in finally.

      entry: dict[str, Any] = {
        "id": account_id,
        "label": final_label,
        "home": str(dest_home),
        "primary": False,
        **found,
      }
      reg["accounts"].append(entry)
      save_registry(reg)

    added_desc = f"{entry['label']} ({entry['email']})" if entry.get("email") else entry["label"]
    trigger_collector(force=True, background=True)
    finish(tr("omarchy-i18n agents.added", "Added %1.", added_desc))
    return 0
  finally:
    if pending_home is not None and pending_home.exists():
      shutil.rmtree(pending_home, ignore_errors=True)


def cmd_list() -> int:
  if not registry_path().is_file():
    print(json.dumps([]))
    return 0
  reg = load_registry()
  out = []
  for acct in reg["accounts"]:
    home = account_home(acct)
    out.append({
      "id": acct["id"],
      "label": acct["label"],
      "home": str(home),
      "primary": bool(acct.get("primary")),
      "active": reg["active"] == acct["id"],
      "signedIn": token_path(home).is_file(),
      "email": acct.get("email", ""),
      "plan": acct.get("plan", ""),
      "accountId": acct.get("accountId", ""),
    })
  print(json.dumps([{"provider": "agy", "switch": {"mode": reg["switch"], "threshold": reg["threshold"]}, "accounts": out}], indent=2))
  return 0


def cmd_use(target: str) -> int:
  with Locked() as reg:
    previous = active_account(reg)
    if target == "next":
      ids = [a["id"] for a in reg["accounts"]]
      target = ids[(ids.index(previous["id"]) + 1) % len(ids)]
    acct = find_account(reg, target)
    if not acct:
      raise AccountError(f"No Antigravity account named {target}")
    reg["active"] = acct["id"]
    reg["alert"] = ""
    sync_active_to_keyring(acct)

  if previous["id"] != acct["id"]:
    notify(
      tr("omarchy-i18n agents.newSessionsUse", "New %1 sessions now use %2", "Antigravity", acct["label"]),
      tr("omarchy-i18n agents.runningStayOn", "Running sessions stay on %1.", previous["label"]),
    )
    trigger_collector(force=False, background=True)
  print(json.dumps({"previous": previous, "active": acct}))
  return 0


def cmd_rename(target: str, label: str) -> int:
  label = clean_text(label, 80)
  if not label:
    raise AccountError("Give the account a name")
  with Locked() as reg:
    acct = find_account(reg, target)
    if not acct:
      raise AccountError(f"No Antigravity account named {target}")
    new_id = unique_id(reg, label, keep=acct)
    if reg["active"] == acct["id"]:
      reg["active"] = new_id
    reg["alert"] = ""
    acct["id"] = new_id
    acct["label"] = label
    result = dict(acct)
  trigger_collector(force=False, background=True)
  print(json.dumps(result))
  return 0


def cmd_remove(target: str) -> int:
  with Locked() as reg:
    acct = find_account(reg, target)
    if not acct:
      raise AccountError(f"No Antigravity account named {target}")
    if acct.get("primary"):
      raise AccountError(f"{acct['label']} is the primary Antigravity login; it can't be removed here.")
    home = account_home(acct)
    if home.resolve().parent == agy_accounts_dir().resolve():
      shutil.rmtree(home, ignore_errors=True)
    reg["accounts"] = [a for a in reg["accounts"] if a["id"] != acct["id"]]
    if reg["active"] == acct["id"]:
      reg["active"] = reg["accounts"][0]["id"]
      sync_active_to_keyring(reg["accounts"][0])
    removed = dict(acct)
  trigger_collector(force=False, background=True)
  print(json.dumps(removed))
  return 0


def cmd_mode(mode: str, threshold: str | None) -> int:
  if mode not in SWITCH_MODES:
    raise AccountError("Switch mode is manual or auto")
  with Locked() as reg:
    reg["switch"] = mode
    if threshold is not None:
      try:
        reg["threshold"] = max(50, min(100, int(threshold)))
      except ValueError:
        raise AccountError("The threshold is a percentage between 50 and 100")
    reg["alert"] = ""
    result = dict(reg)
  trigger_collector(force=False, background=True)
  print(json.dumps(result))
  return 0


def window_open(limit: dict[str, Any], now: dt.datetime) -> bool:
  raw = str(limit.get("resetsAt") or "")
  if not raw:
    return True
  parsed = parse_time(raw)
  return True if parsed is None else parsed > now


def peak(limits: Any, now: dt.datetime) -> float | None:
  if not isinstance(limits, list):
    return None
  known = [l for l in limits if isinstance(l, dict) and isinstance(l.get("percent"), (int, float))]
  if not known:
    return None
  open_windows = [float(l["percent"]) * 100 for l in known if window_open(l, now)]
  return max(open_windows) if open_windows else 0.0


def cmd_autoswitch() -> int:
  if not registry_path().is_file():
    return 0
  now = dt.datetime.now(dt.timezone.utc)
  with Locked() as reg:
    if len(reg["accounts"]) < 2:
      return 0
    record = read_json(usage_record_path()) or {}
    by_id = {
      str(a["id"]): a.get("limits")
      for a in (record.get("accounts") or [])
      if isinstance(a, dict) and a.get("id") and a.get("usageStatusText") != "Waiting for auth"
    }
    threshold = float(reg["threshold"])
    current = active_account(reg)
    cur_peak = peak(by_id.get(current["id"]), now)
    if cur_peak is None or cur_peak < threshold:
      if reg.get("alert"):
        reg["alert"] = ""
      return 0

    candidates = []
    for acct in reg["accounts"]:
      if acct["id"] == current["id"]:
        continue
      lvl = peak(by_id.get(acct["id"]), now)
      if lvl is None or lvl >= threshold:
        continue
      candidates.append((lvl, acct))
    candidates.sort(key=lambda item: item[0])
    if not candidates:
      return 0

    target = candidates[0][1]
    action = "switch" if reg["switch"] == "auto" else "notify"
    alert = f"{action}:{current['id']}:{target['id']}"
    if reg.get("alert") == alert:
      return 0
    reg["alert"] = alert
    if action == "switch":
      reg["active"] = target["id"]
      sync_active_to_keyring(target)
      notify(
        tr("omarchy-i18n agents.atLimit", "%1 is at %2% of a %3 limit", current["label"], round(cur_peak), "Antigravity"),
        tr("omarchy-i18n agents.newSessionsUse", "New %1 sessions now use %2", "Antigravity", target["label"]),
      )
      print(target["id"])
    else:
      notify(
        tr("omarchy-i18n agents.atLimit", "%1 is at %2% of a %3 limit", current["label"], round(cur_peak), "Antigravity"),
        f"{target['label']} has room available.",
      )
  return 0


def main() -> int:
  argv = sys.argv[1:]
  if not argv:
    print("Usage: agy-accounts.py <check|add|list|use|rename|remove|mode|autoswitch> [args...]", file=sys.stderr)
    return 1
  cmd, rest = argv[0], argv[1:]
  try:
    if cmd == "check":
      return cmd_check()
    if cmd == "add":
      return cmd_add(rest)
    if cmd == "list":
      return cmd_list()
    if cmd == "use":
      if not rest:
        raise AccountError("Usage: agy-accounts.py use <id|next>")
      return cmd_use(rest[0])
    if cmd == "rename":
      if len(rest) < 2:
        raise AccountError("Usage: agy-accounts.py rename <id> <label>")
      return cmd_rename(rest[0], " ".join(rest[1:]))
    if cmd == "remove":
      if not rest:
        raise AccountError("Usage: agy-accounts.py remove <id>")
      return cmd_remove(rest[0])
    if cmd == "mode":
      if not rest:
        raise AccountError("Usage: agy-accounts.py mode <manual|auto> [threshold]")
      return cmd_mode(rest[0], rest[1] if len(rest) > 1 else None)
    if cmd == "autoswitch":
      return cmd_autoswitch()
    raise AccountError(f"Unknown command: {cmd}")
  except AccountError as err:
    print(str(err), file=sys.stderr)
    return 1


if __name__ == "__main__":
  sys.exit(main())
