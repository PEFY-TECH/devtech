#!/usr/bin/env bash
set -euo pipefail

FABRIC_HOME="${PEFY_FABRIC_HOME:-$HOME/.local/share/pefy-agent-fabric}"
REGISTRY="${PEFY_FABRIC_REGISTRY:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/registry.json}"
FAIL=0
WARN=0

pass() { printf 'PASS  %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*"; WARN=$((WARN+1)); }
fail() { printf 'FAIL  %s\n' "$*"; FAIL=$((FAIL+1)); }

command -v python3 >/dev/null 2>&1 && pass "python3 available" || fail "python3 missing"
command -v git >/dev/null 2>&1 && pass "git available" || fail "git missing"
command -v curl >/dev/null 2>&1 && pass "curl available" || warn "curl missing; service probes disabled"
command -v docker >/dev/null 2>&1 && pass "docker available" || warn "docker missing"
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  pass "docker compose available"
else
  warn "docker compose unavailable"
fi
command -v uv >/dev/null 2>&1 && pass "uv available" || warn "uv unavailable; Python workspace verification reduced"

python3 - "$REGISTRY" <<'PY' || exit 4
import json, sys
p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    d = json.load(f)
ids = [c["id"] for c in d["components"]]
assert len(ids) == len(set(ids)), "duplicate component ids"
assert d["fabric"]["default_ingress"] == "nginx"
assert d["fabric"]["default_event_bus"] == "nats"
assert d["fabric"]["default_state_store"] == "postgres"
assert d["fabric"]["default_cache_lock"] == "redis"
for c in d["components"]:
    assert c["repo"].startswith("https://github.com/PEFY-TECH/")
    assert c["tier"] in {"core", "extended"}
    assert isinstance(c["always_on"], bool)
print("PASS  registry schema/invariants")
PY

while IFS=$'\t' read -r component_id required; do
  target="$FABRIC_HOME/components/$component_id"
  if [[ -d "$target/.git" ]]; then
    pass "$component_id repository present"
  elif [[ "$required" == "true" ]]; then
    fail "$component_id required repository missing at $target"
  else
    warn "$component_id optional repository not installed"
  fi
done < <(python3 - "$REGISTRY" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    d = json.load(f)
for c in d["components"]:
    print(c["id"], str(c["required"]).lower(), sep="\t")
PY
)

crew="$FABRIC_HOME/components/crewai"
if [[ -d "$crew" ]]; then
  if command -v uv >/dev/null 2>&1; then
    if (cd "$crew" && uv run --package crewai python -c 'import crewai; print(crewai.__name__)' >/dev/null 2>&1); then
      pass "CrewAI Python runtime imports"
    else
      warn "CrewAI repo exists but import probe did not pass; run bootstrap with PEFY_FABRIC_INSTALL_DEPS=1"
    fi
  else
    warn "CrewAI import probe skipped because uv is unavailable"
  fi
fi

deer="$FABRIC_HOME/components/deer-flow"
if [[ -d "$deer" ]]; then
  [[ -f "$deer/backend/pyproject.toml" ]] && pass "DeerFlow backend manifest present" || fail "DeerFlow backend manifest missing"
  [[ -f "$deer/Makefile" ]] && pass "DeerFlow Makefile present" || fail "DeerFlow Makefile missing"
fi

agency="$FABRIC_HOME/components/agency-agents"
if [[ -d "$agency" ]]; then
  [[ -x "$agency/scripts/install.sh" ]] && pass "Agency Agents installer executable" || warn "Agency Agents installer not executable"
  [[ -x "$agency/scripts/convert.sh" ]] && pass "Agency Agents converter executable" || warn "Agency Agents converter not executable"
fi

probe_url() {
  local name="$1" url="$2"
  [[ -z "$url" ]] && return 0
  if ! command -v curl >/dev/null 2>&1; then
    warn "$name endpoint configured but curl unavailable"
    return 0
  fi
  if curl --fail --silent --show-error --max-time 5 "$url" >/dev/null; then
    pass "$name endpoint reachable: $url"
  else
    fail "$name endpoint unreachable: $url"
  fi
}

probe_url "gateway" "${PEFY_GATEWAY_HEALTH_URL:-}"
probe_url "deer-flow" "${PEFY_DEERFLOW_HEALTH_URL:-}"
probe_url "crewai-adapter" "${PEFY_CREWAI_HEALTH_URL:-}"
probe_url "n8n" "${PEFY_N8N_HEALTH_URL:-}"

printf '\nVerification summary: failures=%d warnings=%d\n' "$FAIL" "$WARN"
if (( FAIL > 0 )); then
  exit 1
fi
exit 0
