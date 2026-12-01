all: pybuild

RELEASE=dev1

# These tests exersise components exclusive to the C part of klipper
EXCLUDED_TESTS:=test_buildcommands_kconfig.py test_kconfig_defconfig_roundtrip.py

.PHONY: all pyenv pybuild pytree check check-smoke check-pytest

pyenv: .venv/.deps-installed

pybuild: build-report.json
build-report.json: pyenv pytree
	./.venv/bin/pyproject-build kalico --outdir dist/ --report build-report.json

pytree: kalico/pyproject.toml kalico/.version kalico/README.md

.venv/.deps-installed: .venv/pyvenv.cfg bin/gen-pyproject
	.venv/bin/pip install --requirements-from-script bin/gen-pyproject build
	touch .venv/.deps-installed

kalico/pyproject.toml: kalico.upstream/pyproject.toml kalico/.version bin/gen-pyproject .venv/.deps-installed
	.venv/bin/python3 bin/gen-pyproject --verfile kalico/.version --pre "$(RELEASE)" $< $@

kalico/README.md: fork-banner.md.inc kalico.upstream/README.md
	cat $^ > $@
	

.venv/pyvenv.cfg:
	python3 -m venv .venv --upgrade-deps --prompt pkgtools

HELPER_SCRIPTS = console.py canbus_query.py dump_mcu.py whconsole.py parsecandump.py graph_accelerometer.py graph_extruder.py graph_motion.py graph_shaper.py graph_temp_sensor.py graphstats.py logextract.py stepstats.py

kalico/.version: .git/modules/kalico/HEAD kalico-dicts.tar.zst
	test -d kalico || mkdir kalico
	cp -r \
		kalico.upstream/COPYING \
		kalico.upstream/klippy \
		kalico.upstream/test \
		kalico.upstream/config \
		kalico
	rm $(foreach x,$(EXCLUDED_TESTS),kalico/test/$x)
	tar -xvf kalico-dicts.tar.zst -C kalico/test
	test -d kalico/kalico/scripts || mkdir -p kalico/kalico/scripts
	cp $(foreach x,$(HELPER_SCRIPTS),kalico.upstream/scripts/$x) kalico/kalico/scripts
	cp MANIFEST.in.pkg kalico/MANIFEST.in
	touch kalico/kalico/scripts/__init__.py kalico/kalico/__init__.py
	GIT_DIR=kalico.upstream/.git \
	GIT_WORK_TREE=kalico.upstream \
	git describe --always --tags --long > $@

.venv.smoketest/pyvenv.cfg:
	python3 -m venv .venv.smoketest --upgrade-deps --prompt kalico-smoketest

.venv.smoketest/.installed: .venv.smoketest/pyvenv.cfg build-report.json .venv/.deps-installed
	.venv.smoketest/bin/pip install $(shell bin/whl-from-report ./build-report.json)
	touch $@

.venv.pytest/pyvenv.cfg:
	python3 -m venv .venv.pytest --upgrade-deps --prompt kalico-pytest

.venv.pytest/.installed: .venv.pytest/pyvenv.cfg
	.venv.pytest/bin/pip install -r kalico.upstream/scripts/klippy-requirements.txt -r kalico.upstream/scripts/requirements_dev.txt
	touch $@

kalico-dicts.tar.zst:
	bin/get-test-dicts $@

check: check-smoke check-pytest

check-smoke: .venv.smoketest/.installed
	.venv.smoketest/bin/kalico --import-test

check-pytest: .venv.pytest/.installed kalico/.version
	cd kalico && $(CURDIR)/.venv.pytest/bin/pytest --dictdir test/dicts

clean:
	rm -rf kalico dist .venv.pytest .venv.smoketest build-report.json

distclean: clean
	rm -rf .venv kalico-dicts.tar.zst
