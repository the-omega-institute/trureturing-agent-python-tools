PYTHON ?= python3
AGENT := tools/scripts/agent
export PYTHONDONTWRITEBYTECODE := 1
unexport TRURETURING_AGENT_HOST_ROOT

.PHONY: test
test:
	bash tests/land.sh
	$(PYTHON) tests/checkout.py
	bash tests/research-dispatch.sh
	bash tests/research-providers.sh
	PYTHONPATH="$(AGENT)/nyx:$(AGENT)/research_readouts" $(PYTHON) -m unittest test_nyx test_readouts test_compiled_dependencies.DependencyTests
	$(PYTHON) $(AGENT)/scan-template-check.py --selftest
	$(PYTHON) $(AGENT)/deposit-evidence/facts.py --selftest
	$(PYTHON) $(AGENT)/openproblem/standing-check.py --selftest
	$(PYTHON) $(AGENT)/openproblem/briefgen/selftest.py --selftest
