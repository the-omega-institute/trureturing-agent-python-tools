#!/usr/bin/env bash
# op-body-shapes.sh WORKTREE MODULE_DOTTED — per-public-declaration evidence table for a deposit PR body.
#
# Machine columns describe elaborated dependencies and axioms; proof shape requires review.
set -uo pipefail
W="${1:?worktree}"; MOD="${2:?module dotted}"
worktree="$(cd "$W" && pwd)" || { echo "SHAPES_FAIL no-worktree" >&2; exit 3; }
owner="${TRURETURING_AGENT_HOST_ROOT:-$worktree}"
table_profile="$owner/Meta/deposit-evidence-table"
edge_profile="$owner/Meta/deposit-proof-edges"
for profile in "$table_profile" "$edge_profile"; do
  [ -s "$profile/mise.toml" ] || { echo "SHAPES_FAIL missing $profile/mise.toml" >&2; exit 3; }
done
table=$(mise -C "$table_profile" exec http:trureturing-deposit-table -- /usr/bin/which trureturing-deposit-table) || exit $?
exec mise -C "$edge_profile" exec http:trureturing-proof-edges -- \
  /usr/bin/env -C "$PWD" "$table" "$worktree" "$MOD"
