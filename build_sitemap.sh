#!/bin/bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCS_DIR="$PROJECT_ROOT/docs"
CONTENT_DIR="$PROJECT_ROOT/src/content"
POSTS_DIR="$CONTENT_DIR/posts"
PAGES_DIR="$CONTENT_DIR/pages"
SITEMAP_FILE="$DOCS_DIR/sitemap.xml"
BUILD_SCRIPT="$PROJECT_ROOT/build_sitemap.sh"

source "$PROJECT_ROOT/site.config.sh"

homepage_source_cleanup=""
sorted_posts_file=""
tag_slugs_file=""

cleanup() {
    rm -f "$homepage_source_cleanup" "$sorted_posts_file" "$tag_slugs_file"
}

trap cleanup EXIT

trim_site_url() {
    printf '%s' "${SITE_URL%/}"
}

absolute_url() {
    local relative_path="$1"
    local site_url=""

    site_url="$(trim_site_url)"
    relative_path="${relative_path#/}"

    if [ -n "$relative_path" ]; then
        printf '%s/%s' "$site_url" "$relative_path"
        return
    fi

    printf '%s/' "$site_url"
}

build_needed() {
    local output_file="$1"
    shift

    if [ ! -f "$output_file" ]; then
        return 0
    fi

    for dependency in "$@"; do
        if [ -f "$dependency" ] && [ "$dependency" -nt "$output_file" ]; then
            return 0
        fi
    done

    return 1
}

date_to_iso8601() {
    local date_value="$1"

    python3 - "$date_value" <<'PY'
import datetime
import sys

value = sys.argv[1].strip()
if not value:
    sys.exit(0)

try:
    parsed = datetime.date.fromisoformat(value)
except ValueError:
    sys.exit(1)

print(parsed.isoformat())
PY
}

epoch_to_iso8601() {
    local epoch_value="$1"

    python3 - "$epoch_value" <<'PY'
import datetime
import sys

value = sys.argv[1].strip()
if not value:
    sys.exit(0)

timestamp = datetime.datetime.fromtimestamp(int(value), tz=datetime.timezone.utc)
print(timestamp.date().isoformat())
PY
}

metadata_value() {
    local key="$1"
    local file_path="$2"

    awk -v key="$key" '
        BEGIN { in_frontmatter = 0 }
        NR == 1 && $0 == "---" { in_frontmatter = 1; next }
        in_frontmatter && $0 == "---" { exit }
        in_frontmatter && $0 ~ ("^" key ":[[:space:]]*") {
            sub("^" key ":[[:space:]]*", "", $0)
            print
            exit
        }
    ' "$file_path"
}

slugify_tag() {
    local value="$1"

    value="${value//ă/a}"
    value="${value//â/a}"
    value="${value//î/i}"
    value="${value//ș/s}"
    value="${value//ş/s}"
    value="${value//ț/t}"
    value="${value//ţ/t}"
    value="${value//Ă/A}"
    value="${value//Â/A}"
    value="${value//Î/I}"
    value="${value//Ș/S}"
    value="${value//Ş/S}"
    value="${value//Ț/T}"
    value="${value//Ţ/T}"
    value="$(printf '%s' "$value" | tr '[:upper:]' '[:lower:]')"
    value="$(printf '%s' "$value" | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')"

    if [ -z "$value" ]; then
        value="tag"
    fi

    printf '%s' "$value"
}

post_lastmod_iso8601() {
    local post_date="$1"
    local post_mtime="$2"

    if [ -n "$post_date" ]; then
        date_to_iso8601 "$post_date"
        return
    fi

    epoch_to_iso8601 "$post_mtime"
}

homepage_source="$PAGES_DIR/index.md"
about_source="$PAGES_DIR/about.md"
privacy_policy_source="$PAGES_DIR/privacy-policy.md"
tags_source="$PAGES_DIR/tags.md"

if [ ! -f "$homepage_source" ]; then
    homepage_source_cleanup="$(mktemp --suffix=.md)"
    homepage_source="$homepage_source_cleanup"
    printf '%s\n' "---" "title: Home" "subtitle: Latest writing" "---" > "$homepage_source"
fi

sitemap_dependencies=("$BUILD_SCRIPT" "$PROJECT_ROOT/site.config.sh" "$homepage_source")

if [ -f "$about_source" ]; then
    sitemap_dependencies+=("$about_source")
fi

if [ -f "$privacy_policy_source" ]; then
    sitemap_dependencies+=("$privacy_policy_source")
fi

if [ -f "$tags_source" ]; then
    sitemap_dependencies+=("$tags_source")
fi

if [ -d "$POSTS_DIR" ]; then
    while IFS= read -r post_file; do
        sitemap_dependencies+=("$post_file")
    done < <(find "$POSTS_DIR" -maxdepth 1 -type f -name '*.md' | sort)
fi

if ! build_needed "$SITEMAP_FILE" "${sitemap_dependencies[@]}"; then
    echo "Skipping sitemap"
    exit 0
fi

echo "Building sitemap"

mkdir -p "$DOCS_DIR"

homepage_lastmod="$(epoch_to_iso8601 "$(stat -c '%Y' "$homepage_source")")"
about_lastmod=""
privacy_policy_lastmod=""
tags_lastmod=""

if [ -f "$about_source" ]; then
    about_lastmod="$(epoch_to_iso8601 "$(stat -c '%Y' "$about_source")")"
fi

if [ -f "$privacy_policy_source" ]; then
    privacy_policy_lastmod="$(epoch_to_iso8601 "$(stat -c '%Y' "$privacy_policy_source")")"
fi

if [ -f "$tags_source" ]; then
    tags_lastmod="$(epoch_to_iso8601 "$(stat -c '%Y' "$tags_source")")"
fi

sorted_posts_file="$(mktemp)"
tag_slugs_file="$(mktemp)"

if [ -d "$POSTS_DIR" ]; then
    while IFS= read -r post_file; do
        post_date="$(metadata_value date "$post_file")"
        post_title="$(metadata_value title "$post_file")"
        post_mtime="$(stat -c '%Y' "$post_file")"
        slug="$(basename "$post_file" .md)"

        printf '%s|%s|%s|%s\n' \
            "$post_date" \
            "$post_mtime" \
            "$post_title" \
            "posts/$slug/" >> "$sorted_posts_file"

        awk '
            BEGIN {
                in_frontmatter = 0
                capture = 0
            }
            NR == 1 && $0 == "---" {
                in_frontmatter = 1
                next
            }
            in_frontmatter && $0 == "---" {
                exit
            }
            in_frontmatter && $0 ~ /^tags:[[:space:]]*$/ {
                capture = 1
                next
            }
            capture && $0 ~ /^[[:space:]]*-[[:space:]]+/ {
                sub(/^[[:space:]]*-[[:space:]]+/, "", $0)
                print
                next
            }
            capture {
                exit
            }
        ' "$post_file" | while IFS= read -r tag_label; do
            [ -n "$tag_label" ] || continue
            slugify_tag "$tag_label"
            printf '\n'
        done >> "$tag_slugs_file"
    done < <(find "$POSTS_DIR" -maxdepth 1 -type f -name '*.md' | sort)
fi

sort -t'|' -k1,1r -k2,2nr -k3,3 "$sorted_posts_file" -o "$sorted_posts_file"

total_posts=0
if [ -s "$sorted_posts_file" ]; then
    total_posts="$(wc -l < "$sorted_posts_file")"
fi

posts_per_page=20
total_pages=1
if [ "$total_posts" -gt 0 ]; then
    total_pages=$(( (total_posts + posts_per_page - 1) / posts_per_page ))
fi

{
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>'
    printf '%s\n' '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'

    printf '    <url><loc>%s</loc><lastmod>%s</lastmod></url>\n' "$(absolute_url "")" "$homepage_lastmod"
    printf '    <url><loc>%s</loc><lastmod>%s</lastmod></url>\n' "$(absolute_url "blog/")" "$homepage_lastmod"

    if [ -f "$about_source" ]; then
        printf '    <url><loc>%s</loc><lastmod>%s</lastmod></url>\n' "$(absolute_url "about/")" "$about_lastmod"
    fi

    if [ -f "$privacy_policy_source" ]; then
        printf '    <url><loc>%s</loc><lastmod>%s</lastmod></url>\n' "$(absolute_url "privacy-policy/")" "$privacy_policy_lastmod"
    fi

    if [ -f "$tags_source" ]; then
        printf '    <url><loc>%s</loc><lastmod>%s</lastmod></url>\n' "$(absolute_url "tags/")" "$tags_lastmod"
    fi

    if [ "$total_pages" -gt 1 ]; then
        for ((page_number = 2; page_number <= total_pages; page_number++)); do
            printf '    <url><loc>%s</loc><lastmod>%s</lastmod></url>\n' "$(absolute_url "blog/$page_number/")" "$homepage_lastmod"
        done
    fi

    while IFS='|' read -r post_date post_mtime post_title post_url; do
        [ -n "$post_title" ] || continue
        printf '    <url><loc>%s</loc><lastmod>%s</lastmod></url>\n' \
            "$(absolute_url "$post_url")" \
            "$(post_lastmod_iso8601 "$post_date" "$post_mtime")"
    done < "$sorted_posts_file"

    if [ -s "$tag_slugs_file" ] && [ -f "$tags_source" ]; then
        sort -u "$tag_slugs_file" | while IFS= read -r tag_slug; do
            [ -n "$tag_slug" ] || continue
            printf '    <url><loc>%s</loc><lastmod>%s</lastmod></url>\n' "$(absolute_url "tags/$tag_slug/")" "$tags_lastmod"
        done
    fi

    printf '%s\n' '</urlset>'
} > "$SITEMAP_FILE"
