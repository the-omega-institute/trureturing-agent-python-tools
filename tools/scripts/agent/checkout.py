"""Agent publication and mirror operations on host-managed Chrono worktrees."""
import json
import os
from pathlib import Path
import subprocess
import sys


def require(condition, message):
    if not condition:
        raise ValueError(message)


def git(root, *args):
    result = subprocess.run(["git", "-C", root, *args], text=True, capture_output=True)
    if result.returncode:
        raise ValueError(result.stderr.strip() or f"git {args[0]} failed")
    return result.stdout.rstrip("\n")


def chrono(root, *args):
    mirror = args[0] in ("checkout-detached", "remove-exact")
    profile = root / ("Meta/agent-mirror-worktree" if mirror else "Meta/research-worktree")
    require((profile / "mise.toml").is_file(), f"Missing worktree profile {profile}")
    return ["mise", "--quiet", "-C", str(profile), "exec", "http:chrono-worktree",
            "--", "chrono-worktree", *args]


def mirror_checkout(root, operation, *args):
    result = subprocess.run(chrono(root, operation, *args), capture_output=True, text=True)
    require(result.returncode == 0, result.stderr.strip() or f"Chrono {operation} failed")


def identity(root, path):
    require(path.is_dir() and not path.is_symlink(), "Missing or linked checkout")
    result = subprocess.run(chrono(root, "require-common-dir", "--anchor", root, "--path", path),
                            capture_output=True, text=True)
    require(result.returncode == 0, result.stderr or "Checkout identity failed")
    root_dir = git(path, "rev-parse", "--show-toplevel")
    require(Path(root_dir).resolve() == path.resolve(), "Expected checkout root")
    records = git(root, "worktree", "list", "--porcelain", "-z").split("\0\0")
    require(sum(row.startswith(f"worktree {path.resolve()}\0") for row in records) == 1,
            "Unregistered checkout")
    metadata = Path(git(path, "rev-parse", "--absolute-git-dir")).resolve()
    common = Path(git(root, "rev-parse", "--path-format=absolute", "--git-common-dir")).resolve()
    if metadata != common:
        pointer = path / ".git"
        require(pointer.is_file() and not pointer.is_symlink(), "Invalid checkout pointer")
        target = pointer.read_text().strip()
        require(target.startswith("gitdir: ") and (path / target[8:]).resolve() == metadata,
                "Mismatched checkout pointer")
        require((metadata / (metadata / "gitdir").read_text().strip()).resolve() == pointer.resolve(),
                "Mismatched checkout backlink")


def commit(root, ref):
    return git(root, "rev-parse", "--verify", "--end-of-options", ref + "^{commit}")


def validate(root, head, base, merge, message):
    head, merge = commit(root, head), commit(root, merge)
    parents = git(root, "show", "-s", "--format=%P", head).split()
    require(len(parents) == 1, "Expected a single mirror parent")
    trailer = "%(trailers:key=Original-Dev-Commit,valueonly)"
    require(git(root, "show", "-s", "--format=" + trailer, head) == merge
            and git(root, "show", "-s", "--format=%s", head) == message, "Mirror identity changed")
    git(root, "merge-base", "--is-ancestor", parents[0], commit(root, base))
    return dict(commit=head, base=parents[0], original_commit=merge)


def prepare(root, path, branch, base, merge, message):
    require(not os.path.lexists(path), "Mirror destination exists")
    path = path.parent.resolve(strict=True) / path.name
    ref = "refs/heads/" + branch
    git(root, "check-ref-format", "--branch", branch)
    endpoint, = git(root, "remote", "get-url", "--push", "--all", "origin").splitlines()
    base, merge = commit(root, base), commit(root, merge)
    present = git(root, "branch", "--list", "--format=%(refname)", branch)
    require(not present or present == ref, "Unexpected mirror branch")
    tip = commit(root, ref) if present else base
    # Chrono creates detached checkouts only from the primary checkout.
    primary = git(root, "worktree", "list", "--porcelain", "-z").split("\0", 1)[0]
    require(primary.startswith("worktree "), "Missing primary checkout")
    main = Path(primary.removeprefix("worktree "))
    mirror_checkout(root, "checkout-detached", "--host-root", main, "--commit", tip, "--path", path)
    identity(root, path)
    require(commit(path, "HEAD") == tip, "Mirror base changed")
    if present:
        git(path, "switch", "--no-guess", "--", branch)
    else:
        git(path, "switch", "--no-track", "-c", branch, tip)
    require(commit(path, "HEAD") == tip and git(path, "symbolic-ref", "HEAD") == ref,
            "Mirror branch changed")
    if commit(path, "HEAD") == base:
        parents = git(path, "show", "-s", "--format=%P", merge).split()
        mainline = ["--mainline", "1"] if len(parents) > 1 else []
        git(path, "cherry-pick", "--no-commit", *mainline, merge)
        git(path, "commit", "--allow-empty", "-m", message + "\n\nOriginal-Dev-Commit: " + merge)
    result = validate(path, "HEAD", base, merge, message)
    head = result["commit"]
    git(path, "push", "--", endpoint, head + ":" + ref)
    require(git(path, "ls-remote", "--refs", "--", endpoint, ref) == head + "\t" + ref,
            "Mirror push not confirmed")
    return result


def main(root, operation, *args):
    # Ignore Git's caller-local checkout selection when switching worktrees.
    allowed = {"GIT_SSH", "GIT_SSH_COMMAND", "GIT_SSH_VARIANT", "GIT_ASKPASS",
               "GIT_TERMINAL_PROMPT", "GIT_AUTHOR_NAME", "GIT_AUTHOR_EMAIL", "GIT_AUTHOR_DATE",
               "GIT_COMMITTER_NAME", "GIT_COMMITTER_EMAIL", "GIT_COMMITTER_DATE"}
    for key in list(os.environ):
        if key.startswith("GIT_") and key not in allowed:
            del os.environ[key]
    os.environ.update(MSBUILDDISABLENODEREUSE="1", DOTNET_CLI_USE_MSBUILD_SERVER="0",
                      UseSharedCompilation="false", UseRazorBuildServer="false",
                      _RazorForceBuildServer="false")
    root = Path(root).absolute()
    if operation == "validate":
        print(json.dumps(validate(root, *args)))
        return
    identity(root, root)
    if operation == "with":
        os.chdir(root)
        os.execvp(args[0], args)
    elif operation in ("checkpoint", "publish"):
        command = chrono(root, operation, "--host-root", root, *args)
        os.execvp(command[0], command)
    elif operation == "prepare":
        print(json.dumps(prepare(root, Path(args[0]), *args[1:])))
    elif operation == "remove":
        path = Path(args[0])
        identity(root, path)
        require(commit(path, "HEAD") == args[1], "Mirror changed after publication")
        mirror_checkout(root, "remove-exact", "--host-root", root, "--path", path.resolve(strict=True),
                        "--expected-head", args[1])
    else:
        raise ValueError(f"Unknown checkout operation {operation}")


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"WORKTREE_RETAINED {error}")
