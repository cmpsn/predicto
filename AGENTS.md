# Repository Guidelines

## Project Structure & Module Organization
This repository builds a small static site with Pandoc for a personal blog hosted with Github Pages. What you are building is essentially a Pandoc-based blog with a custom static site pipeline:

```text
Markdown
   ↓
Pandoc
   ↓
HTML templates
   ↓
Static files
   ↓
GitHub Pages
```

You should separate:

* source content
* templates
* assets
* generated output
* build tooling

Source content lives in `src/`. Markdown source files with content for pages and posts live in `src/content/pages/` and `src/content/posts/`. Pandoc HTML templates live in `src/templates/`, and front-end source assets live in `src/assets/`. The `src/` folder should contain only:
* markdown content
* templates
* source assets

Generated site pages is written to `docs/`, blog posts should be generated in `docs/posts/`, tag archive pages in `docs/tags/`, paginated homepage pages in `docs/blog/`, and static assets under `docs/assets/`.
Do NOT mix generated files with source files.

This project currently follows a source-in-`src/`, generated-site-in-`docs/` model for GitHub Pages publishing from the `/docs` folder of the main branch.

##  Refined Structure of the Project
Detailed structure of the project:

```text
├── src/
│   ├── content/
│   │   ├── posts/
│   │   ├── pages/
│   │   └── drafts/
│   │
│   ├── templates/
│   │   ├── index.html
│   │   ├── about.html
│   │   ├── 404.html
│   │   ├── post.html
│   │   ├── tag.html
│   │   ├── tags.html
│   │   └── meta-post.md
│   │
│   └── assets/
│       ├── css/
│       ├── js/
│       ├── images/
│       └── fonts/
│
├── docs/
│   ├── about/
│   ├── blog/
│   ├── privacy-policy/
│   ├── posts/
│   ├── tags/
│   ├── assets/
│   │   ├── css/
│   │   ├── images/
│   │   ├── js/
│   │   └── search-index.json
│   ├── 404.html
│   ├── index.html
│   ├── robots.txt
│   ├── rss.xml
│   ├── sitemap.xml
│   ├── favicon.ico
│   └── .nojekyll
│
├── build.sh
├── build_sitemap.sh
├── build_rss.sh
├── site.config.sh
├── clean.sh
├── Makefile
├── build.log
├── README.md
├── AGENTS.md
└── .gitignore
```

## Architectural Recommendation

### Build Pipeline

The root `build.sh` script should:

- Copy assets
- Generate posts
- Generate the homepage, the about page, the privacy policy page, and the custom `404` page
- Generate paginated homepage pages
- Generate an aggregate tags page at `docs/tags/index.html`
- Generate tag archive pages
- Generate a client-side search index JSON file under `docs/assets/`
- Generate `docs/robots.txt`
- Generate `docs/sitemap.xml`
- Generate `docs/rss.xml`
- Generate an index on the home page
    * collecting metadata
    * sorting posts
    * generating post cards/list
    * generating tag links and counts

Always generate output into `docs/`, never generate into `src` or project root.

### Build Requirements

In the building process the following tasks are mandatory:

- The assets under `src/assets/` should be copied to  `docs/assets/`.
- You should create or keep an empty `docs/.nojekyll` file.
- You should build or rebuild a page or a post only if it does not exist or if it was modified comparing with the existing markdown file.
- The homepage should be generated from `src/content/pages/index.md`.
- The about page should be generated from `src/content/pages/about.md` into `docs/about/index.html`.
- The privacy policy page should be generated from `src/content/pages/privacy-policy.md` into `docs/privacy-policy/index.html`.
- The custom `404` page should be generated from `src/content/pages/404.md` into `docs/404.html`.
- Homepage pagination should keep page 1 at `docs/index.html`, also generate a supplementary blog index at `docs/blog/index.html`, and generate page 2+ as `docs/blog/<n>/index.html`.
- The aggregate tags page should be generated from `src/content/pages/tags.md` into `docs/tags/index.html`.
- Tag archive pages should be generated as `docs/tags/<tag-slug>/index.html`.
- Tags in posts and on the aggregate tags page should link to their corresponding tag archive pages.
- The aggregate tags page should include counts for each tag.
- The homepage and paginated homepage pages should not render the aggregate tags list.
- Search must be available on the landing page and on every paginated homepage page.
- The generated search index should be written to `docs/assets/search-index.json` and include each post title, URL, date, description, and tags.
- Search result links must resolve against the site root, not against the current `/blog/<n>/` URL, otherwise result links break on paginated pages.
- The generated robots file should be written to `docs/robots.txt`.
- The generated sitemap should be written to `docs/sitemap.xml` and use absolute URLs.
- The generated RSS feed should be written to `docs/rss.xml`, use absolute URLs, and contain the latest blog posts.

### Use “pretty URLs”

Instead of using `posts/post-name.html` URLs, generate cleaner `posts/post-name/index.html` URLs, so pages resolve as `example.com/posts/my-post/`. The same rule applies for generated pages like `tags/tag-name/index.html` and `blog/2/index.html`.

### Current Build Coordinates

The current implementation uses these strategic conventions:

- `build.sh` is the main entrypoint and should stay that way even if helper scripts are later split out.
- `build_sitemap.sh` generates `docs/sitemap.xml`.
- `build_rss.sh` generates `docs/rss.xml`.
- `site.config.sh` stores shared site configuration values used by all build scripts.
- `clean.sh` removes only generated `docs/` artifacts by default and then recreates `docs/.nojekyll`.
- `Makefile` is orchestration only. It should call `build.sh` and `clean.sh`, not duplicate their logic.
- The site title, tagline, language, canonical site URL, and current year are configured once in `site.config.sh`.
- Homepage pagination is currently fixed at `20` posts per page.
- Posts are sorted descending by date, then by file modification time, then by title.
- Tag pages and the aggregate tags page are built from YAML front matter tags.
- Tag slugs are lowercase hyphenated strings and should normalize Romanian diacritics like `ă â î ș ț`.
- Homepage search is client-side and implemented by `src/assets/js/search.js`.
- The search UI is rendered by `src/templates/index.html` and is toggled via Pandoc template variables.
- Search should hide the default post list, pagination, and tags while results are visible, then restore them when cleared.
- Main navigation should include a `Tags` link that points to the aggregate tags page with the correct relative path for each page depth.
- The site title link should point to the landing page at `docs/index.html`, while the `Blog` navigation item should point to the blog index at `docs/blog/index.html`.
- The footer of generated pages should include a link to `docs/privacy-policy/index.html` with the correct relative path for each page depth.
- The homepage template currently uses hero images from `src/assets/images/little-blogger-small.webp` and `src/assets/images/little-blogger-normal.webp`.

## Additional Recommendation

If the root `build.sh` grows too much, eventually split helper scripts into `src/scripts/`, but keep `build.sh` in the project root as the main entrypoint.

### Metadata Format

Use YAML frontmatter.

Example:

```markdown
---
title: My First Post
date: 2026-05-28
description: Introductory article
tags:
  - go
  - linux
  - backend
---

# My First Post

Content here...
```

Pandoc handles this very well.

---

## Build, Test, and Development Commands
- `bash build.sh`: builds the site into `docs/`, including homepage pagination, about page, privacy policy page, posts, tag archive pages, copied assets under `docs/assets/`, plus `docs/robots.txt`, `docs/sitemap.xml`, and `docs/rss.xml`.
- `bash clean.sh`: removes generated site artifacts from `docs/` and recreates `docs/.nojekyll`.
- `bash clean.sh --dry-run`: previews what would be removed without deleting anything.
- `python3 -m http.server 8000 -d docs`: serves the generated site locally for browser checks.
- `make`: default alias for `make build`.
- `make build`: runs the full site build through `build.sh`.
- `make clean`: runs `clean.sh`.
- `make rebuild`: cleans generated output and rebuilds the site.
- `make serve`: serves `docs/` locally.
- `make preview`: builds and then serves locally.
- `make publish-check`: builds the site and verifies the critical GitHub Pages output paths.
- `make status`, `make diff`, `make stage`, `make commit MSG="..."`, `make push`, `make publish`: convenience targets for local Git workflows.

## Dependencies And Runtime Assumptions

Another agent reconstructing this project should assume these tools are required locally:

- `bash`
- `pandoc`
- `python3`
- `git`
- `make`

`ripgrep` is helpful for development but is not required by the runtime build pipeline.

## Coding Style & Naming Conventions
Use Markdown with YAML front matter for pages and posts:

Example:

```markdown
---
title: Example Post
date: 2026-05-28
---
```

Keep indentation to 4 spaces in HTML and shell scripts, matching the existing files. Prefer lowercase, hyphenated filenames such as `new-post.md`. Keep template variables Pandoc-compatible (`$title$`, `$body$`, `$date$`, `$table-of-contents$`), and avoid hardcoding generated paths outside `docs/`. Tags should be declared in front matter and are used to generate post links, aggregate tags page links, counts, and tag archive pages.

When adding links or asset references in templates, always account for relative depth:

- root pages like `docs/index.html` and `docs/404.html` use `assets/...`
- `docs/about/index.html` uses `../assets/...`
- post and tag pages use `../../assets/...`
- paginated homepage pages under `docs/blog/<n>/index.html` also use `../../assets/...`

The same relative-depth rule applies to links for `index.html`, `about/`, `posts/...`, and `tags/...`.

When writing Markdown inside `src/content/posts/*.md`, also write image paths relative to the final generated post page, not relative to the source Markdown file.

Example for a post image copied to `docs/assets/images/example-image-1.jpg`:

```md
![Alt text](../../assets/images/example-image-1.jpg)
```

This is correct because the final post page is generated at `docs/posts/<slug>/index.html`.

### CSS Structure
Avoid one gigantic CSS file.

Good structure example:

```text
css/
├── base.css
├── layout.css
├── typography.css
├── components/
│   ├── article.css
│   ├── buttons.css
│   ├── cards.css
│   ├── navbar.css
│   └── code.css
└── utilities.css
```

### CSS functionality
The website must be responsive, it should work on desktop, laptop, tablet, and mobile screens of all sizes.
The site must have a light theme, a dark theme and when loading should respect the system settings of the client browser or the operating system theme.

## Page Layout

### Keep width constrained

Readable text width:

```css
max-width: 70ch;
```

### Use whitespace aggressively

Good blogs have:

* large line height
* spacing between sections
* generous margins
* consistent rhythm

Example:

```css
line-height: 1.7;
padding: 1rem;
```

Use a correct contrast between colors, between text and background.

## Content structure

### Home page
The homepage should have a good structure for a blog landing page. For example:

```text
------------------------------------------------
HEADER
- logo/site title
- navigation
------------------------------------------------
HERO / INTRO
- short intro
------------------------------------------------
LATEST POSTS
------------------------------------------------
PAGINATION
------------------------------------------------
TOPICS / TAGS
------------------------------------------------
FOOTER
------------------------------------------------
```

The current homepage template also contains:

- a hero section with intro copy and a hero image
- a client-side search panel
- pagination controls

There is also a separate tags landing page at `docs/tags/index.html` that lists all tags vertically using the same pill styling as post tags.
There is also a supplementary blog index at `docs/blog/index.html` that mirrors the landing page post list and acts as the stable target for the `Blog` navigation item.

### Blog Post Page

This is the most important page.

Good structure:

```text
------------------------------------------------
HEADER / NAV
------------------------------------------------
ARTICLE TITLE
- publish date
------------------------------------------------
TABLE OF CONTENTS (optional)
------------------------------------------------
ARTICLE CONTENT
------------------------------------------------
RELATED TAGS
------------------------------------------------
FOOTER
------------------------------------------------
```

## GitHub Pages Publishing Notes

The intended deployment model is:

- GitHub Pages publishes from the `/docs` directory of the chosen branch.
- Generated output in `docs/` is committed to git.
- `docs/.nojekyll` must exist so Pages does not interfere with the generated structure.
- `docs/404.html` should always be generated because GitHub Pages supports a custom 404 page there.

Before publishing, verify at minimum:

- `docs/index.html`
- `docs/blog/index.html`
- `docs/about/index.html`
- `docs/privacy-policy/index.html`
- `docs/404.html`
- `docs/robots.txt`
- `docs/assets/search-index.json`
- `docs/robots.txt`
- `docs/sitemap.xml`
- `docs/rss.xml`
- `docs/tags/index.html`
- `docs/posts/<slug>/index.html`
- `docs/tags/<slug>/index.html`
- `docs/blog/2/index.html` when enough posts exist for pagination

## Commit & Pull Request Guidelines
Follow a simple imperative style for commits, such as `Add article template` or `Fix homepage post sorting`. Keep each commit focused on one concern.

For pull requests, include:
- a short summary of the change and affected paths
- manual verification steps, for example `bash build.sh`
