SHELL := /bin/bash

.DEFAULT_GOAL := all

PROJECT_ROOT := $(CURDIR)
BUILD_SCRIPT := $(PROJECT_ROOT)/build.sh
CLEAN_SCRIPT := $(PROJECT_ROOT)/clean.sh
DOCS_DIR := $(PROJECT_ROOT)/docs

PYTHON ?= python3
PANDOC ?= pandoc
PORT ?= 8000
BRANCH ?=
MSG ?=

.PHONY: all help check build clean rebuild serve preview publish-check status diff stage commit push publish deploy

all: build

help:
	@printf '%s\n' \
		'Targets:' \
		'  make check          Verify required local tools are installed.' \
		'  make build          Build the site into docs/.' \
		'  make clean          Remove generated docs/ output and keep .nojekyll.' \
		'  make rebuild        Clean and build again.' \
		'  make serve          Serve docs/ locally at http://localhost:$(PORT).' \
		'  make preview        Build and then serve locally.' \
		'  make publish-check  Build and validate key GitHub Pages output paths.' \
		'  make status         Show git status in short format.' \
		'  make diff           Show git diff statistics.' \
		'  make stage          Stage source files, build scripts, and docs/ output.' \
		'  make commit MSG="Your message"' \
		'                      Commit staged changes with an explicit message.' \
		'  make push [BRANCH=name]' \
		'                      Push the current branch or the branch you pass in.' \
		'  make publish MSG="Your message" [BRANCH=name]' \
		'                      Run publish-check, stage, commit, and push.' \
		'  make deploy ...     Alias for publish.'

check:
	@command -v bash >/dev/null 2>&1 || { echo 'Missing required tool: bash' >&2; exit 1; }
	@command -v $(PANDOC) >/dev/null 2>&1 || { echo 'Missing required tool: $(PANDOC)' >&2; exit 1; }
	@command -v $(PYTHON) >/dev/null 2>&1 || { echo 'Missing required tool: $(PYTHON)' >&2; exit 1; }
	@command -v git >/dev/null 2>&1 || { echo 'Missing required tool: git' >&2; exit 1; }
	@echo 'Environment check passed.'

build: check
	bash $(BUILD_SCRIPT)

clean:
	bash $(CLEAN_SCRIPT)

rebuild: clean build

serve:
	$(PYTHON) -m http.server $(PORT) -d $(DOCS_DIR)

preview: build serve

publish-check: build
	@test -f $(DOCS_DIR)/index.html || { echo 'Missing docs/index.html' >&2; exit 1; }
	@test -f $(DOCS_DIR)/404.html || { echo 'Missing docs/404.html' >&2; exit 1; }
	@test -f $(DOCS_DIR)/.nojekyll || { echo 'Missing docs/.nojekyll' >&2; exit 1; }
	@test -f $(DOCS_DIR)/about/index.html || { echo 'Missing docs/about/index.html' >&2; exit 1; }
	@test -f $(DOCS_DIR)/privacy-policy/index.html || { echo 'Missing docs/privacy-policy/index.html' >&2; exit 1; }
	@test -d $(DOCS_DIR)/assets || { echo 'Missing docs/assets/' >&2; exit 1; }
	@test -f $(DOCS_DIR)/assets/search-index.json || { echo 'Missing docs/assets/search-index.json' >&2; exit 1; }
	@test -f $(DOCS_DIR)/blog/index.html || { echo 'Missing docs/blog/index.html' >&2; exit 1; }
	@test -f $(DOCS_DIR)/robots.txt || { echo 'Missing docs/robots.txt' >&2; exit 1; }
	@test -f $(DOCS_DIR)/rss.xml || { echo 'Missing docs/rss.xml' >&2; exit 1; }
	@test -f $(DOCS_DIR)/sitemap.xml || { echo 'Missing docs/sitemap.xml' >&2; exit 1; }
	@test -f $(DOCS_DIR)/tags/index.html || { echo 'Missing docs/tags/index.html' >&2; exit 1; }
	@if [ -d $(DOCS_DIR)/blog/2 ]; then \
		test -f $(DOCS_DIR)/blog/2/index.html || { echo 'Missing docs/blog/2/index.html' >&2; exit 1; }; \
	fi
	@find $(DOCS_DIR)/posts -mindepth 2 -maxdepth 2 -name index.html | grep -q . || { echo 'Missing generated post pages in docs/posts/' >&2; exit 1; }
	@find $(DOCS_DIR)/tags -mindepth 2 -maxdepth 2 -name index.html | grep -q . || { echo 'Missing generated tag pages in docs/tags/' >&2; exit 1; }
	@echo 'Publish check passed.'

status:
	git status --short

diff:
	git diff --stat

stage:
	git add src docs build.sh build_sitemap.sh build_rss.sh site.config.sh clean.sh Makefile README.md AGENTS.md .gitignore

commit:
	@test -n "$(strip $(MSG))" || { echo 'Provide a commit message with MSG="Your message"' >&2; exit 1; }
	git commit -m "$(MSG)"

push:
	@if [ -n "$(strip $(BRANCH))" ]; then \
		git push origin "$(BRANCH)"; \
	else \
		git push; \
	fi

publish: publish-check stage commit push

deploy: publish
