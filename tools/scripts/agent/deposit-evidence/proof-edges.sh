#!/usr/bin/env bash
# op-proof-edges.sh — kernel-derived direct proof/type dependency edges (consumer → prerequisite) among a module's
# non-auxiliary constants, plus per-constant axiom sets and a closed-numeric-certificate flag, from the elaborated
# environment. usage: op-proof-edges.sh WORKTREE MODULE_DOTTED OUT_JSON(absolute)   sentinel: EDGES_OK edges=<n> kernel_nonauxiliary_constants=<n> | EDGES_FAIL
# The second count is what the kernel enumerated, NOT the authored public surface; the
# rendered table filters to authored declarations and is legitimately smaller. A review
# seat read the old `public=` label as an inconsistency against that table.
set -uo pipefail
W="${1:?worktree}"; MOD="${2:?module dotted}"; OUT="${3:?out json (absolute)}"
worktree="$(cd "$W" && pwd)" || { echo "EDGES_FAIL no-worktree"; exit 3; }
owner="${TRURETURING_AGENT_HOST_ROOT:-$worktree}"
profile="$owner/Meta/deposit-proof-edges"
[ -s "$profile/mise.toml" ] || { echo "EDGES_FAIL missing $profile/mise.toml" >&2; exit 3; }
exec mise -C "$profile" exec http:trureturing-proof-edges -- \
  /usr/bin/env -C "$PWD" trureturing-proof-edges "$worktree" "$MOD" "$OUT"
