SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := up
MACHINE ?= A

PY ?= $(or $(wildcard .venv/bin/python),$(wildcard $(HOME)/cs5104-venv/bin/python),python3)
export PY

-include mk/*.mk

.PHONY: up down data load test setup ip

up:
	@case "$(MACHINE)" in A|B|C) ;; *) echo 'MACHINE must be A, B or C' >&2; exit 2 ;; esac
	docker compose --profile $(MACHINE) up -d --build --wait

down:
	@case "$(MACHINE)" in A|B|C) ;; *) echo 'MACHINE must be A, B or C' >&2; exit 2 ;; esac
	@echo 'Removing project containers and data volumes on machine $(MACHINE).'
	docker compose --profile $(MACHINE) down -v

data:
	@if [[ -f data/lab/summary.json ]]; then \
		printf '%s\n' 'data/lab/summary.json exists; generation skipped.'; \
	else \
		PYTHONUTF8=1 $(PY) CS5104_Project_DataGen/de01_hospital/generate.py --size lab --out data/lab; \
	fi

load:
	bash scripts/load.sh

test:
	for script in scripts/*.sh; do /bin/bash -n "$$script" || exit 1; done
	$(PY) -c 'import json, subprocess, sys; sys.path.insert(0, "scripts"); from deployment import read_config; \
	config = read_config(); \
	compose = json.loads(subprocess.check_output(["docker", "compose", "--profile", "*", "config", "--format", "json"])); \
	assert compose["name"] == "cs5104final"; \
	assert set(compose["services"]) == set(config["sites"]) | {"ref"}; \
	assert all(compose["services"][name]["profiles"] == [site["machine"]] and int(compose["services"][name]["ports"][0]["published"]) == site["port"] and compose["services"][name]["environment"]["POSTGRES_DB"] == config["dbname"] for name, site in {**config["sites"], "ref": config["ref"]}.items())'

.PHONY: link check

link:
	bash scripts/link.sh

check:
	$(PY) scripts/check.py

setup:
	@for py in python3.13 python3.12 python3.11 python3; do \
	  if "$$py" -c 'import sys; sys.exit(sys.version_info < (3,11))' 2>/dev/null; then \
	    "$$py" -m venv .venv && .venv/bin/python -m pip install -r requirements.txt; exit $$?; \
	  fi; done; echo 'Python >= 3.11 required' >&2; exit 1

ip:
	@ipconfig getifaddr en0 2>/dev/null || hostname -I 2>/dev/null | cut -d' ' -f1 || echo 'Windows: chạy ipconfig, xem IPv4 Address'
