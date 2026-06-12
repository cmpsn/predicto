# Predicto Blog

A small static blog built with Pandoc and published with GitHub Pages. The website is vibecoded.

The project keeps source files in `src/` and writes the generated site to `docs/`.

## Overview

Build pipeline:

```text
Markdown
  -> Pandoc
  -> HTML templates
  -> Static assets
  -> docs/
  -> GitHub Pages
```

Current generated features:

- blog posts under `docs/posts/<slug>/`
- blog pagination under `docs/blog/<n>/`
- privacy policy page under `docs/privacy-policy/`
- tag archive pages under `docs/tags/<tag>/`
- custom `404.html`
- client-side search powered by `docs/assets/search-index.json`
- `docs/robots.txt` for crawler guidance and sitemap discovery
- `docs/sitemap.xml` for search engine discovery
- `docs/rss.xml` for the latest blog posts

## Project Layout

```text
src/
  content/
    pages/
    posts/
    drafts/
  templates/
  assets/

docs/
  about/
  blog/
  privacy-policy/
  posts/
  tags/
  assets/
  404.html
  index.html
  robots.txt
  rss.xml
  sitemap.xml
  .nojekyll

build.sh
build_sitemap.sh
build_rss.sh
site.config.sh
clean.sh
Makefile
```

## Requirements

Install these tools locally:

- `bash`
- `pandoc`
- `python3`
- `git`
- `make`

## Development

Starting local server for development:

```bash
$ cd <project directory>
$ python3 -m http.server 8000 -d docs
```

## Content Format

Pages and posts use Markdown with YAML front matter.

```md
---
title: Example Post
date: 2026-05-28
description: Short summary
tags:
  - blogging
  - linux
---
```

When writing Markdown for a post, image paths must be written relative to the generated post page in `docs/posts/<slug>/index.html`, not relative to the source file in `src/content/posts/`.

Example:

```md
![Alt text](../../assets/images/example-image-1.jpg)
```

That path works because the built post lives under `docs/posts/<slug>/`, while shared images are served from `docs/assets/images/`.

## Build

Build the site:

```bash
make build
```

Or call the script directly:

```bash
bash build.sh
```

The main build delegates sitemap and feed generation to:

```bash
bash build_sitemap.sh
bash build_rss.sh
```

Clean generated output:

```bash
make clean
```

Rebuild from scratch:

```bash
make rebuild
```

Preview locally:

```bash
make serve
```

Default local URL:

```text
http://localhost:8000
```

Build and preview in one step:

```bash
make preview
```

## Verification

Run the integrated publish checks:

```bash
make publish-check
```

This validates the main GitHub Pages outputs, including:

- `docs/index.html`
- `docs/about/index.html`
- `docs/privacy-policy/index.html`
- `docs/404.html`
- `docs/assets/search-index.json`
- `docs/robots.txt`
- `docs/sitemap.xml`
- `docs/rss.xml`
- generated post pages
- generated tag pages

## Publishing

This repository is intended to publish with GitHub Pages from the `/docs` folder of the selected branch.

Before pushing a publishable change:

1. Build the site.
2. Preview it locally.
3. Run `make publish-check`.
4. Commit both source changes and generated `docs/` output.
5. Push the branch used by GitHub Pages.

Useful Git targets:

```bash
make status
make diff
make stage
make commit MSG="Your commit message"
make push
```

Or run the full local publish flow:

```bash
make publish MSG="Your commit message"
```

## Notes

- `build.sh` is the main build entrypoint.
- `build_sitemap.sh` and `build_rss.sh` generate `docs/sitemap.xml` and `docs/rss.xml`.
- `site.config.sh` is the shared source of truth for `SITE_TITLE`, `SITE_TAGLINE`, `SITE_LANG`, `SITE_URL`, and `CURRENT_YEAR`.
- `clean.sh` removes only generated `docs/` artifacts by default.
- Blog pagination is currently set to `20` posts per page.
- Search is client-side and must work on page 1 and on paginated blog pages.
- Generated paths should always stay inside `docs/`.
