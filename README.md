# Trureturing Agent Python tools

This repository owns the Python sources formerly distributed under `tools/scripts/agent/` in [trureturing-tools](https://github.com/the-omega-institute/trureturing-tools). The [first import](https://github.com/the-omega-institute/trureturing-agent-python-tools/commit/e514dde349456b10d61003a921097d08f6f3ccc6) preserves all 43 files shipped in Tools #471. The [second import](https://github.com/the-omega-institute/trureturing-agent-python-tools/commit/2be79f07e03a3cc07bd4f74e32f71d320271e07d) picks up three brief changes from Tools `bea56258e7b0`. Open-problem templates, fixtures and their shell helpers travel with the generators.

## Run from a Trureturing checkout

Unpack the pinned release into `build/agent-python-tools` or set `TRURETURING_AGENT_PYTHON_ROOT` to the unpacked directory. Run from the main checkout.

```sh
export TRURETURING_AGENT_HOST_ROOT="$(git rev-parse --show-toplevel)"
export TRURETURING_AGENT_PYTHON_ROOT="${TRURETURING_AGENT_PYTHON_ROOT:-$TRURETURING_AGENT_HOST_ROOT/build/agent-python-tools}"
agent="$TRURETURING_AGENT_PYTHON_ROOT/tools/scripts/agent"
python3 "$agent/deposit-evidence/facts.py" --selftest
python3 "$agent/scan-template-check.py" --selftest
```

The host supplies Git history, pinned profiles under `Meta/`, worktree support and any required Lean artifacts. The Python release provides scripts and local data. Use existing pinned host commands for production checks, publication, and worktree management. Shell helpers included with open-problem briefs may also require external seat and worktree tools.

## Local checks

From a clone with Python 3.12 or later, Bash and Git, run `make test`. These tests use local fixtures. The full Lean dependency entry test additionally needs a host checkout with the native inspector fixtures and the Lean toolchain.

Licensed under Apache-2.0. See [LICENSE](LICENSE).
