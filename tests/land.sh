#!/usr/bin/env bash
# Run the two landing phases with the host command boundaries mocked.
set -eu
script="$PWD/tools/scripts/agent/land.sh"
root=$(mktemp -d)
root=$(cd "$root" && pwd -P)
trap 'rm -rf "$root"' EXIT
lane="$root/work tree"
mkdir -p "$lane/.git" "$lane/build/land-logs/flights"
msg="$root/change request.msg"
printf 'test\n' > "$msg"
head_sha=0123456789abcdef0123456789abcdef01234567
export TRURETURING_AGENT_HOST_ROOT="$lane"
unset LAND_PARTICIPATION_HELD LAND_VALIDATION_HELD LAND_LOG_DIR LAND_BASE

git() {
  case "$*" in
    "rev-parse origin/dev") echo base ;;
    "rev-parse --verify HEAD^{commit}") echo "$head_sha" ;;
    *) exit 70 ;;
  esac
}
gh() { echo false; }
sleep() { exit 71; }
uname() { if [[ $1 == -s ]]; then echo Linux; else echo x86_64; fi; }
python3() {
  case "$*" in
    *" make gate BASE=base") echo gate >> "$root/order" ;;
    *" checkpoint "*" --message-file $msg") echo checkpoint >> "$root/order" ;;
    *" publish "*" --branch feature/demo --commit $head_sha") echo publish >> "$root/order" ;;
    *) printf 'Unexpected protocol call %s\n' "$*" >&2; exit 72 ;;
  esac
}
make() {
  [[ $# == 4 && $1 == pr-open && $2 == HEAD=feature/demo &&
     $3 == "MESSAGE=$msg" && $4 == AUTO_MERGE=1 ]] || exit 73
  echo open >> "$root/order"
  echo pr=52
}
mise() {
  local expected=(--quiet -C "$lane/Meta/landing-pr" exec http:chrono-pr --
    chrono-pr pr-merge-watch --host-root "$lane" --repository the-omega-institute/trureturing
    --pr "$number" --no-deadline)
  if [[ $number == 52 ]]; then expected+=(--head-sha "$head_sha"); fi
  [[ $# == ${#expected[@]} ]] || exit 74
  for arg in "${expected[@]}"; do [[ $1 == "$arg" ]] || exit 75; shift; done
  read -r notice && [[ $notice == event ]] || exit 76
  echo "watch $number" >> "$root/order"
  return "$watch_status"
}

check() {
  local number=$1 watch_status=$2 status=0 order=""
  : > "$root/order"
  (
    if [[ $number == 52 ]]; then export LAND_PARTICIPATION_HELD=1; fi
    source "$script" "$lane" feature/demo "$msg" --wait-pr 41
  ) <<< event > "$root/out" 2> "$root/err" || status=$?
  if [[ $status != "$watch_status" ]]; then
    cat "$root/err" >&2
    echo "PR $number expected status $watch_status, got $status" >&2
    exit 1
  fi
  if [[ $number == 52 ]]; then order=$'gate\ncheckpoint\npublish\nopen\n'; fi
  [[ $(<"$root/order") == "${order}watch $number" ]]
  if [[ $status == 0 ]]; then
    [[ $(<"$root/out") == *PHASE1_MERGED ]]
  else
    [[ $(<"$root/out") != *PHASE1_MERGED* && $(<"$root/out") != *WAITED_PR=* ]]
  fi
}
check 41 2
check 52 4
check 52 0
