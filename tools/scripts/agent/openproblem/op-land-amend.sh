#!/bin/bash
# op-land-amend.sh <worktree>
#
# The pinned amend component rejects Lean changes and handles prose-only corrections.
set -u
WT="${1:?worktree path}"
cd "$WT" || { echo "AMEND_FAIL_CD $WT"; exit 9; }
profile="$PWD/Meta/research-amend"
[ -s "$profile/mise.toml" ] || { echo "AMEND_FAIL_PROVIDER missing $profile/mise.toml" >&2; exit 9; }
export MISE_ACTIVATE_AGGRESSIVE=1
exec mise --quiet -C "$profile" exec http:trureturing-research-amend -- \
  /usr/bin/env -C "$PWD" trureturing-research-amend "$PWD"
