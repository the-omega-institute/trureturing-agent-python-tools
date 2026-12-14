#!/bin/bash
# op-require-base.sh <path> [expected-git-common-dir]
#
# Refuse a worktree that does not hang off the canonical base checkout.
#
# Automatic cache seeding looks for a donor only inside the same clone: a linked worktree clones
# the .lake of its clone's main checkout. Unless STRATALINT_LEAN_CACHE_DONOR_REPOSITORY names an
# explicit donor, an extra `git clone` therefore provisions a separate .lake (Release restore or
# rebuild) that shares no blocks with the base, and a full report run on one costs the volume a
# fresh copy. Dispatching a seat to a worktree of a second clone spends that cost silently: the
# lane builds, the gates pass, and the only symptom is the volume filling up somewhere no one is
# looking.
#
# Occupancy is judged by `df` and by before/after deltas around a deletion. `du` cannot be used:
# it counts clonefile and hard-linked blocks once per path, so summing the top-level directories
# on this host reported 1842 GiB against a volume using 791 GiB.
#
# The base comes from the dispatch checkout, which may be separate from this package.
set -u
P="${1:?worktree path}"
# Only a trusted host may choose the membership checker. Never inspect P for a profile.
owner=${TRURETURING_AGENT_HOST_ROOT:-}
if [ -z "$owner" ]; then
  host=$(git -C "$(dirname -- "$0")" rev-parse --show-toplevel 2>/dev/null) || host=
  if [ -n "$host" ] && [ -s "$host/Meta/research-worktree/mise.toml" ]; then
    owner=$host
  elif [ -n "${2:-}" ] && common=$(git -C "$2" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
    owner=$(dirname -- "$common")
  else
    owner=$(git rev-parse --show-toplevel 2>/dev/null) || owner=
  fi
fi
if [ -z "$owner" ] || [ ! -s "$owner/Meta/research-worktree/mise.toml" ]; then
  echo "BASE_CHECK_PROVIDER_FAILED missing host Meta/research-worktree/mise.toml" >&2
  exit 9
fi
owner=$(CDPATH= cd -- "$owner" && pwd -P) || exit 9
export MISE_CEILING_PATHS="$owner/Meta" MISE_OVERRIDE_CONFIG_FILENAMES=mise.toml
exec python3 - "$0" "$P" "${2:-}" "$owner" "$owner/Meta/research-worktree" <<'PYTHON'
import json
import os
from pathlib import Path
import subprocess
import sys

script, target, explicit, owner, profile = sys.argv[1:]
manager = os.environ.get("OP_BASE_MISE") or "mise"
anchor = ["--common-dir", os.path.abspath(explicit)] if explicit else ["--anchor", owner]
try:
    version = subprocess.check_output(
        [manager, "--quiet", "config", "get", "--file", str(Path(profile) / "mise.toml"),
         'tools."http:chrono-worktree".version'], text=True, cwd=profile).strip()
    selected = subprocess.run(
        [manager, "--quiet", "-C", profile, "exec", "http:chrono-worktree@" + version,
         "--", "chrono-worktree", "require-common-dir", *anchor, "--path", os.path.abspath(target)],
        capture_output=True, text=True, env={**os.environ, "MISE_ACTIVATE_AGGRESSIVE":"1"}, cwd=profile)
    reply = json.loads(selected.stdout if selected.returncode in (0, 1) else selected.stderr)
    if selected.returncode in (0, 1):
        actual, expected = reply["common_dir"], reply["expected_common_dir"]
        if selected.returncode == 0:
            # Keep the existing host's free-space unit and its empty Linux value.
            df = subprocess.run(["df", "-g", "/System/Volumes/Data"], capture_output=True, text=True)
            last = df.stdout.splitlines()[-1].split() if df.stdout else []
            free = last[3] if len(last) >= 4 else ""
            print(f"BASE_CHECK_OK path={target} common-dir={actual} free-gi={free}")
            sys.exit(0)
        print(f"BASE_CHECK_FOREIGN_CLONE path={target} common-dir={actual} expected={expected}", file=sys.stderr)
        print(f"Open the lane on the base instead: cd {os.path.dirname(expected)} && make worktree KIND=<kind> NAME=<lane>", file=sys.stderr)
        sys.exit(7)
    diagnostic = {"path": f"BASE_CHECK_NO_PATH {target}", "repository": f"BASE_CHECK_NOT_A_REPO {target}",
                  "anchor": f"BASE_CHECK_NO_EXPECTED {explicit}" if explicit else
                            f"BASE_CHECK_NO_DEFAULT script is not inside a git checkout: {script}"}
    print(diagnostic[reply["reason"]], file=sys.stderr)
except (OSError, subprocess.CalledProcessError, KeyError, ValueError) as error:
    print(f"BASE_CHECK_PROVIDER_FAILED {error}", file=sys.stderr)
sys.exit(9)
PYTHON
