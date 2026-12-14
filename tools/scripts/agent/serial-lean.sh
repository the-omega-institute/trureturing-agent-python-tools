#!/usr/bin/env bash
set -u
export LC_ALL=C

fail() { echo "SERIAL_LEAN status=error built=0 failed=0 missing=0 tree=${TREE:-none} reason=$1"; exit 2; }

TREE="${1:-$(pwd)}"
[[ -d "$TREE" ]] || fail "no-such-tree"
TREE="$(cd "$TREE" && pwd -P)"
BUDGET="${2:-1200}"
case "$BUDGET" in ''|*[!0-9]*) fail "timeout-not-a-number" ;; esac
[[ "${FULL_BUILD:-0}" == 1 ]] || fail "full-build-requires-FULL_BUILD=1"
profile="$TREE/Meta/serial-lean"
[ -s "$profile/mise.toml" ] || fail "missing-Meta/serial-lean/mise.toml"
export MISE_OVERRIDE_CONFIG_FILENAMES=mise.toml MISE_CEILING_PATHS="$TREE/Meta" MISE_ACTIVATE_AGGRESSIVE=1
exec mise -C "$profile" exec http:trureturing-compiled-judge-runtime -- \
  trureturing-compiled-judge-runtime --host-root "$TREE" serial-build "$BUDGET"
