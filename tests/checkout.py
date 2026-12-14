"""Exercise installed scripts on isolated Git worktrees and a local bare origin."""
from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile

agent = Path(__file__).resolve().parents[1] / "tools/scripts/agent"
env = os.environ.copy()
env.update(GIT_AUTHOR_NAME="Local test", GIT_AUTHOR_EMAIL="test@example.invalid",
           GIT_COMMITTER_NAME="Local test", GIT_COMMITTER_EMAIL="test@example.invalid",
           GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")


def run(*cmd, ok=True):
    result = subprocess.run(cmd, cwd=root, capture_output=True, text=True, env=env)
    assert (result.returncode == 0) == ok, (cmd, result.stdout, result.stderr)
    return result.stdout.rstrip()


def checkout(*args, ok=True):
    return run(sys.executable, agent / "checkout.py", root, *args, ok=ok)


with tempfile.TemporaryDirectory() as scratch:
    tmp = Path(scratch).resolve()
    root = tmp / "source repo"
    root.mkdir()
    run("git", "init", "--initial-branch=dev")
    (root / ".gitignore").write_text(".chrono-harness/state/\n")
    run("git", "add", ".gitignore")
    run("git", "init", "--bare", tmp / "bare")
    run("git", "remote", "add", "origin", tmp / "bare")
    profile = root / "Meta/research-worktree"
    profile.mkdir(parents=True)
    mirror = root / "Meta/agent-mirror-worktree"
    mirror.mkdir()
    if os.getenv("TEST_CHRONO_PROFILE"):
        (profile / "mise.toml").write_bytes(Path(env["TEST_CHRONO_PROFILE"]).read_bytes())
        (mirror / "mise.toml").write_bytes(Path(env["TEST_MIRROR_PROFILE"]).read_bytes())
        policy = Path(env["TEST_CHRONO_PROFILE"]).parents[2] / ".chrono-harness"
        (root / ".chrono-harness").mkdir()
        (root / ".chrono-harness/worktree.json").write_bytes((policy / "worktree.json").read_bytes())
        run("git", "add", ".chrono-harness")
    else:
        (profile / "mise.toml").touch()
        (mirror / "mise.toml").touch()
        (tmp / "mise").write_text("""#!/bin/sh
[ "$1 $2" = "--quiet -C" ] || exit 3
profile=$3
shift 3
[ "$1 $2 $3 $4" = "exec http:chrono-worktree -- chrono-worktree" ] || exit 4
shift 4
case "$1" in
checkout-detached|remove-exact) [ "$profile" = "$PWD/Meta/agent-mirror-worktree" ] || exit 3;;
*) [ "$profile" = "$PWD/Meta/research-worktree" ] || exit 3;;
esac
case "$1" in
require-common-dir) [ "$2" = --anchor ] && [ "$3" = "$PWD" ] && [ "$4" = --path ] && [ -d "$5" ];;
checkout-detached)
  [ "$2" = --host-root ] && [ "$3" = "$PWD" ] && [ "$4" = --commit ] && [ "$6" = --path ] || exit 6
  git worktree add --detach -- "$7" "$5";;
remove-exact)
  [ "$2" = --host-root ] && [ "$3" = "$PWD" ] && [ "$4" = --path ] && [ "$6" = --expected-head ] || exit 7
  [ "$(git -C "$5" rev-parse HEAD)" = "$7" ] || exit 8
  git worktree remove -- "$5";;
checkpoint|publish) echo "$*";;
*) exit 5;;
esac
""")
        (tmp / "mise").chmod(0o755)
        env["PATH"] = str(tmp) + os.pathsep + env["PATH"]
        assert checkout("checkpoint", "--message-file", "my file") == f"checkpoint --host-root {root} --message-file my file"
        assert checkout("publish", "--branch", "sample", "--commit", "ff") == f"publish --host-root {root} --branch sample --commit ff"
    run("git", "add", "Meta")
    run("git", "commit", "-m", "base")
    base = run("git", "rev-parse", "HEAD")
    (root / "note").write_text("a local change\n")
    run("git", "add", "note")
    run("git", "commit", "-m", "change")
    merge = run("git", "rev-parse", "HEAD")
    msg = tmp / "message"
    msg.write_text("local message\n")
    env["LAND_VALIDATION_HELD"] = "1"
    for branch in ("lane/math/example", "lane/governance/name", "lane/theory/one"):
        run("bash", agent / "land.sh", root, branch, msg)
    for branch in ("dev", "lane/other/name", "lane/math/nested/name", "lane/math/../bad"):
        run("bash", agent / "land.sh", root, branch, msg, ok=False)
    del env["LAND_VALIDATION_HELD"]
    env["LAND_PARTICIPATION_HELD"] = "1"
    env["LAND_LOG_DIR"] = str(tmp / "outside")
    env["LAND_BASE"] = base
    run("bash", agent / "land.sh", root, "lane/math/local", msg, ok=False)
    assert not (tmp / "outside").exists()
    for key in ("LAND_LOG_DIR", "LAND_PARTICIPATION_HELD", "LAND_BASE"):
        del env[key]
    if os.getenv("TEST_CHRONO_PROFILE"):
        run("git", "switch", "-c", "lane/math/local")
        msg = tmp / "commit message"
        msg.write_text("Record local checkpoint\n")
        (root / "note").write_text("checkpoint\n")
        checkout("checkpoint", "--message-file", msg)
        checkpoint = run("git", "rev-parse", "HEAD")
        assert checkpoint != merge
        checkout("publish", "--branch", "lane/math/local", "--commit", checkpoint)
        assert run("git", "ls-remote", "origin", "refs/heads/lane/math/local").split()[0] == checkpoint
        run("git", "switch", "dev")
    tree = tmp / "mirror checkout"
    message = "mirror: #17 commit"
    branch = "mirror/local"
    args = ("prepare", tree, branch, base, merge, message)
    selected = mirror / "mise.toml"
    saved = selected.rename(tmp / "mirror.toml")
    checkout(*args, ok=False)
    assert not tree.exists()
    saved.rename(selected)
    first = json.loads(checkout(*args))
    head = first["commit"]
    assert first == dict(commit=head, base=base, original_commit=merge)
    assert run("git", "ls-remote", "origin", "refs/heads/" + branch).split()[0] == head
    checkout("validate", head, base, merge, message + " changed", ok=False)
    checkout("remove", tree, merge, ok=False)
    other = tmp / "other" / tree.name
    run("git", "worktree", "add", "--detach", other, head)
    run("git", "worktree", "lock", tree)
    checkout("remove", tree, head, ok=False)
    run("git", "worktree", "unlock", tree)
    alias = tmp / "link"
    alias.symlink_to(tree, target_is_directory=True)
    checkout("remove", alias, head, ok=False)
    assert tree.exists()
    checkout("remove", tree, head)
    assert not tree.exists() and (other / ".git").is_file()
    assert json.loads(checkout(*args)) == first
    (tree / "keep").touch()
    checkout("remove", tree, head, ok=False)
    assert (tree / "keep").exists()
    (tree / "keep").unlink()
    checkout("remove", tree, head)
    run("git", "remote", "set-url", "--push", "origin", tmp / "missing")
    checkout(*args, ok=False)
    assert tree.exists()
    (profile / "mise.toml").unlink()
    checkout("with", "git", "status", ok=False)
print("Agent worktree, mirror and retained-checkout cases passed")
