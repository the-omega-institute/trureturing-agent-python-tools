#!/bin/bash
# op-land.sh <worktree> <module-relpath-without-extension> <branch> <title> [trailer-file]
#
# The pinned deposit provider owns the ledger, emission, corpus, header and publish stages.
set -u
WT="${1:?worktree path}"; MOD="${2:?module path without .lean}"; BR="${3:?branch}"
TITLE="${4:?commit title}"; TRAILER="${5:-}"
# Check the caller's checkout before entering the target worktree.
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P) || { echo "LAND_FAIL_SCRIPT_DIR $0"; exit 9; }

# A report run on a worktree of a second clone builds a cache that is never shared with the
# base, and nothing downstream reports the cost. Refuse before producing one.
bash "$HERE/op-require-base.sh" "$WT" "${OP_BASE_GIT:-}" \
  || { echo "LAND_ABORT_FOREIGN_CLONE"; exit 7; }

owner=${TRURETURING_AGENT_HOST_ROOT:-}
if [ -z "$owner" ]; then
  owner=$(git rev-parse --show-toplevel 2>/dev/null) || owner=$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null)
fi
[ -n "$owner" ] || { echo "LAND_FAIL_PROVIDER missing host" >&2; exit 9; }
owner=$(CDPATH= cd -- "$owner" && pwd -P) || exit 9
profile="$owner/Meta/research-deposit"
[ -s "$profile/mise.toml" ] || { echo "LAND_FAIL_PROVIDER missing $profile/mise.toml" >&2; exit 9; }
WT=$(CDPATH= cd -- "$WT" && pwd -P) || { echo "LAND_FAIL_CD $WT"; exit 9; }
if [[ -n ${OP_BASE_GIT:-} ]]; then
  OP_BASE_GIT=$(CDPATH= cd -- "$OP_BASE_GIT" && pwd -P) || exit 9
  export OP_BASE_GIT
fi
export MISE_ACTIVATE_AGGRESSIVE=1
exec mise --quiet -C "$profile" exec http:trureturing-research-deposit -- \
  /usr/bin/env -C "$owner" trureturing-research-deposit "$WT" "$MOD" "$BR" "$TITLE" "$TRAILER"
