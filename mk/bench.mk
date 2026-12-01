.PHONY: bench delay-on delay-off

bench:
	$(PY) scripts/bench.py

delay-on:
	bash scripts/delay.sh on 30

delay-off:
	bash scripts/delay.sh off
