#!/usr/bin/env bash
# An unpacked agent must resolve providers from the host before entering the target.
set -eu
agent="$PWD/tools/scripts/agent/openproblem"
root=$(mktemp -d)
root=$(cd "$root" && pwd -P)
trap 'rm -rf "$root"' EXIT
host="$root/host checkout"
target="$root/foreign"
git init --quiet "$host"
git init --quiet "$target"
profile=Meta/research-worktree
mkdir -p "$host/$profile" "$target/$profile"
echo selected > "$host/$profile/mise.toml"
echo rejected > "$target/$profile/mise.toml"
cp "$agent/op-require-base.sh" "$root/"
export OP_BASE_MISE="$root/mise" CHECK_PROFILE="$host/$profile"
cat > "$OP_BASE_MISE" <<'EOF'
#!/usr/bin/env bash
set -eu
[[ $PWD == "$CHECK_PROFILE" ]] || exit 3
if [[ $2 == config ]]; then
  [[ $5 == "$CHECK_PROFILE/mise.toml" ]] || exit 4
  echo 1.2.3
  exit 0
fi
[[ $3 == "$CHECK_PROFILE" && $5 == http:chrono-worktree@1.2.3 && $8 == require-common-dir ]] || exit 5
echo '{"common_dir":"foreign","expected_common_dir":"host"}'
exit 1
EOF
chmod +x "$OP_BASE_MISE"
check() {
  local expected=$1 diagnostic=$2 result=0
  shift 2
  bash "$root/op-require-base.sh" "$target" "$@" > "$root/out" 2> "$root/err" || result=$?
  [[ $result == "$expected" && $(<"$root/err") == *"$diagnostic"* ]] || {
    cat "$root/out" "$root/err" >&2
    exit 1
  }
}
cd "$host"
check 7 BASE_CHECK_FOREIGN_CLONE
TRURETURING_AGENT_HOST_ROOT="$root/no-lock" check 9 BASE_CHECK_PROVIDER_FAILED
cd "$root"
check 9 BASE_CHECK_PROVIDER_FAILED
check 7 BASE_CHECK_FOREIGN_CLONE "$host/.git"
TRURETURING_AGENT_HOST_ROOT="$host" check 7 BASE_CHECK_FOREIGN_CLONE
template=$(<"$agent/templates/mirror-check-template.md")
[[ $template == *'test -s Meta/direct-lean-slot/mise.toml && mise -C Meta/direct-lean-slot '* ]]
[[ $template != *lean-exclusive.sh* ]]
header='test -s Meta/research-header-check/mise.toml && MISE_ACTIVATE_AGGRESSIVE=1 mise --quiet -C Meta/research-header-check exec http:trureturing-admission -- /usr/bin/env -C "$PWD" trureturing-admission header-check'
for file in README.md templates/{impl-base-brief,mirror-check-template,review-template}.md briefgen/{continuation_head,rework_brief}.py; do
  source_text=$(<"$agent/$file")
  [[ $source_text == *"$header "* && $source_text != *header-check.sh* ]] || {
    echo "Expected host header check in $file" >&2
    exit 1
  }
done
