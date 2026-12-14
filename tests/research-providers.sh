#!/usr/bin/env bash
# Check the handoff from a standalone package to the caller's profiles.
set -eu
agent="$PWD/tools/scripts/agent"
op="$agent/openproblem"
root=$(mktemp -d)
root=$(cd "$root" && pwd -P)
trap 'rm -rf "$root"' EXIT
host="$root/host checkout"
mkdir -p "$host" "$root/bin"
export TRURETURING_AGENT_HOST_ROOT="$host" LANE_FLIGHT_PREFIX=test LANE_SCRATCH="$root"
export PATH="$root/bin:$PATH" FULL_BUILD=1
cat > "$root/bin/mise" <<'MOCK'
#!/usr/bin/env bash
set -eu
host=$TRURETURING_AGENT_HOST_ROOT
if [[ $1 == --quiet ]]; then shift; fi
if [[ $1 == config ]]; then echo 1.2.3; exit 0; fi
[[ $1 == -C && $3 == exec && $5 == -- && -s "$2/mise.toml" ]] || exit 71
profile=$2
tool=$4
shift 5
if [[ $1 == /usr/bin/env ]]; then [[ $2 == -C ]] || exit 72; shift 3; fi
case ${profile##*/} in
  research-worktree)
    [[ $tool == http:chrono-worktree@1.2.3 ]] || exit 73
    echo '{"common_dir":"base","expected_common_dir":"base"}'
    exit 0 ;;
  research-amend) [[ $1 == trureturing-research-amend && $2 == "$host" ]] || exit 74 ;;
  research-deposit)
    [[ $1 == trureturing-research-deposit ]] || exit 75
    if [[ $2 == --lane-status ]]; then
      [[ $3 == "$host" && $4 == example ]] || exit 76
    else
      [[ $2 == "$host" && $3 == D5/Proof && $4 == lane && $5 == 'A title' && $6 == 'a trailer' ]] || exit 77
    fi ;;
  research-seat-attempt) [[ $* == 'trureturing-seat-attempt --lane-verdicts example' ]] || exit 78 ;;
  serial-lean) [[ $1 == trureturing-compiled-judge-runtime && $2 == --host-root && $3 == "$host" && $4 == serial-build && $5 == 42 ]] || exit 79 ;;
  deposit-evidence-table)
    [[ $* == '/usr/bin/which trureturing-deposit-table' ]] || exit 80
    echo "$host/table binary"
    exit 0 ;;
  deposit-proof-edges)
    [[ $2 == "$host" && $3 == D5.Proof ]] || exit 81
    [[ $1 == "$host/table binary" || ( $1 == trureturing-proof-edges && $4 == out ) ]] || exit 82 ;;
  *) exit 83 ;;
esac
echo "provider=${profile##*/}"
exit 45
MOCK
chmod +x "$root/bin/mise"
cd "$host"
for key in research-worktree research-amend research-deposit research-seat-attempt serial-lean deposit-evidence-table deposit-proof-edges; do
  mkdir -p "Meta/$key"
  echo pinned > "Meta/$key/mise.toml"
done
check() {
  local profile=$1 missing=$2 provider=$3 status=0
  shift 3
  bash "$@" > "$root/out" 2>&1 || status=$?
  [[ $status == 45 && $(<"$root/out") == *"provider=$provider"* ]] || { cat "$root/out"; exit 1; }
  mv "Meta/$profile/mise.toml" "$root/withdrawn"
  status=0
  bash "$@" > "$root/out" 2>&1 || status=$?
  [[ $status == "$missing" && $(<"$root/out") == *"Meta/$profile/mise.toml"* ]] || { cat "$root/out"; exit 1; }
  mv "$root/withdrawn" "Meta/$profile/mise.toml"
}
check research-deposit 9 research-deposit "$op/op-land.sh" . D5/Proof lane 'A title' 'a trailer'
check research-amend 9 research-amend "$op/op-land-amend.sh" .
check research-deposit 2 research-deposit "$op/lane.sh" status example
check research-seat-attempt 2 research-seat-attempt "$op/lane.sh" verdicts example
check serial-lean 2 serial-lean "$agent/serial-lean.sh" . 42
check deposit-proof-edges 3 deposit-proof-edges "$agent/deposit-evidence/proof-edges.sh" . D5.Proof out
check deposit-evidence-table 3 deposit-proof-edges "$agent/deposit-evidence/shapes.sh" . D5.Proof
check deposit-proof-edges 3 deposit-proof-edges "$agent/deposit-evidence/shapes.sh" . D5.Proof
[[ ! -e tools && ! -e Meta/tools-release.json ]]
