#!/usr/bin/env bash
set -euo pipefail

FABRIC_HOME="${PEFY_FABRIC_HOME:-$HOME/.local/share/pefy-agent-fabric}"
REGISTRY="${PEFY_FABRIC_REGISTRY:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/registry.json}"
SCOPE="${PEFY_FABRIC_SCOPE:-core}"
INSTALL_DEPS="${PEFY_FABRIC_INSTALL_DEPS:-0}"

command -v git >/dev/null 2>&1 || { echo "ERROR: git is required" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 is required" >&2; exit 2; }

mkdir -p "$FABRIC_HOME/components"

echo "PEFY Agent Collaboration Fabric"
echo "home=$FABRIC_HOME scope=$SCOPE install_deps=$INSTALL_DEPS"

python3 - "$REGISTRY" "$SCOPE" <<'PY' | while IFS=$'\t' read -r component_id repo tier required; do
import json, sys
registry, scope = sys.argv[1], sys.argv[2]
with open(registry, "r", encoding="utf-8") as fh:
    data = json.load(fh)
for c in data["components"]:
    if scope != "all" and c["tier"] != scope:
        continue
    print(c["id"], c["repo"], c["tier"], str(c["required"]).lower(), sep="\t")
PY
  target="$FABRIC_HOME/components/$component_id"
  if [[ -d "$target/.git" ]]; then
    echo "[UPDATE] $component_id"
    git -C "$target" fetch --prune origin
    default_branch="$(git -C "$target" remote show origin 2>/dev/null | awk '/HEAD branch/ {print $NF}' || true)"
    default_branch="${default_branch:-main}"
    git -C "$target" checkout "$default_branch" >/dev/null 2>&1 || true
    git -C "$target" pull --ff-only origin "$default_branch" || {
      echo "WARN: $component_id could not fast-forward; preserving local state" >&2
    }
  else
    echo "[CLONE] $component_id"
    git clone --filter=blob:none "$repo" "$target"
  fi

  if [[ "$INSTALL_DEPS" != "1" ]]; then
    continue
  fi

  echo "[DEPS] $component_id"
  if [[ -f "$target/uv.lock" || -f "$target/pyproject.toml" ]]; then
    if command -v uv >/dev/null 2>&1; then
      (cd "$target" && uv sync) || {
        if [[ "$required" == "true" ]]; then
          echo "ERROR: dependency install failed for required component $component_id" >&2
          exit 3
        fi
        echo "WARN: dependency install failed for optional component $component_id" >&2
      }
    else
      echo "WARN: uv not installed; Python dependencies skipped for $component_id" >&2
    fi
  elif [[ -f "$target/pnpm-lock.yaml" ]]; then
    if command -v corepack >/dev/null 2>&1; then
      (cd "$target" && corepack enable && pnpm install --frozen-lockfile) || echo "WARN: pnpm install failed for $component_id" >&2
    else
      echo "WARN: corepack not installed; JS dependencies skipped for $component_id" >&2
    fi
  elif [[ -f "$target/package-lock.json" ]]; then
    if command -v npm >/dev/null 2>&1; then
      (cd "$target" && npm ci) || echo "WARN: npm install failed for $component_id" >&2
    else
      echo "WARN: npm not installed; JS dependencies skipped for $component_id" >&2
    fi
  fi

done

echo "Bootstrap complete. Run agent-fabric/verify.sh against this FABRIC_HOME before declaring runtime readiness."
