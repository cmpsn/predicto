#!/bin/bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONTENT_DIR="$PROJECT_ROOT/src/content"
POSTS_DIR="$CONTENT_DIR/posts"
DOCS_DIR="$PROJECT_ROOT/docs"
RSS_FILE="$DOCS_DIR/rss.xml"
BUILD_SCRIPT="$PROJECT_ROOT/build_rss.sh"

source "$PROJECT_ROOT/site.config.sh"

sorted_posts_file=""

cleanup() {
    rm -f "$sorted_posts_file"
}

trap cleanup EXIT

xml_escape() {
    python3 -c 'import html, sys; print(html.escape(sys.stdin.read(), quote=True), end="")'
}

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

metadata_list() {
    local key="$1"
    local file_path="$2"

    awk -v key="$key" '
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
        in_frontmatter && $0 ~ ("^" key ":[[:space:]]*$") {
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
    ' "$file_path"
}

date_to_rfc822() {
    local date_value="$1"

    python3 - "$date_value" <<'PY'
import datetime
import email.utils
import sys

value = sys.argv[1].strip()
if not value:
    sys.exit(0)

try:
    parsed = datetime.date.fromisoformat(value)
except ValueError:
    sys.exit(1)

timestamp = datetime.datetime.combine(
    parsed,
    datetime.time.min,
    tzinfo=datetime.timezone.utc,
)
print(email.utils.format_datetime(timestamp))
PY
}

epoch_to_rfc822() {
    local epoch_value="$1"

    python3 - "$epoch_value" <<'PY'
import datetime
import email.utils
import sys

value = sys.argv[1].strip()
if not value:
    sys.exit(0)

timestamp = datetime.datetime.fromtimestamp(int(value), tz=datetime.timezone.utc)
print(email.utils.format_datetime(timestamp))
PY
}

post_pubdate_rfc822() {
    local post_date="$1"
    local post_mtime="$2"

    if [ -n "$post_date" ]; then
        date_to_rfc822 "$post_date"
        return
    fi

    epoch_to_rfc822 "$post_mtime"
}

rss_dependencies=("$BUILD_SCRIPT" "$PROJECT_ROOT/site.config.sh")

if [ -d "$POSTS_DIR" ]; then
    while IFS= read -r post_file; do
        rss_dependencies+=("$post_file")
    done < <(find "$POSTS_DIR" -maxdepth 1 -type f -name '*.md' | sort)
fi

if ! build_needed "$RSS_FILE" "${rss_dependencies[@]}"; then
    echo "Skipping RSS feed"
    exit 0
fi

echo "Building RSS feed"

mkdir -p "$DOCS_DIR"

sorted_posts_file="$(mktemp)"

if [ -d "$POSTS_DIR" ]; then
    while IFS= read -r post_file; do
        post_date="$(metadata_value date "$post_file")"
        post_title="$(metadata_value title "$post_file")"
        post_description="$(metadata_value description "$post_file")"
        post_mtime="$(stat -c '%Y' "$post_file")"
        slug="$(basename "$post_file" .md)"

        printf '%s|%s|%s|%s|%s|%s\n' \
            "$post_date" \
            "$post_mtime" \
            "$post_title" \
            "posts/$slug/" \
            "$post_description" \
            "$post_file" >> "$sorted_posts_file"
    done < <(find "$POSTS_DIR" -maxdepth 1 -type f -name '*.md' | sort)
fi

sort -t'|' -k1,1r -k2,2nr -k3,3 "$sorted_posts_file" -o "$sorted_posts_file"

{
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>'
    printf '%s\n' '<rss version="2.0">'
    printf '%s\n' '    <channel>'
    printf '        <title>%s</title>\n' "$(printf '%s' "$SITE_TITLE" | xml_escape)"
    printf '        <link>%s</link>\n' "$(absolute_url "")"
    printf '        <description>%s</description>\n' "$(printf '%s' "$SITE_TAGLINE" | xml_escape)"
    printf '        <language>%s</language>\n' "$(printf '%s' "$SITE_LANG" | xml_escape)"
    printf '        <lastBuildDate>%s</lastBuildDate>\n' "$(epoch_to_rfc822 "$(date +%s)")"
    printf '        <atom:link href="%s" rel="self" type="application/rss+xml" xmlns:atom="http://www.w3.org/2005/Atom"/>\n' "$(absolute_url "rss.xml")"

    while IFS='|' read -r post_date post_mtime post_title post_url post_description post_file; do
        [ -n "$post_title" ] || continue

        printf '%s\n' '        <item>'
        printf '            <title>%s</title>\n' "$(printf '%s' "$post_title" | xml_escape)"
        printf '            <link>%s</link>\n' "$(absolute_url "$post_url")"
        printf '            <guid isPermaLink="true">%s</guid>\n' "$(absolute_url "$post_url")"
        printf '            <pubDate>%s</pubDate>\n' "$(post_pubdate_rfc822 "$post_date" "$post_mtime")"
        if [ -n "$post_description" ]; then
            printf '            <description>%s</description>\n' "$(printf '%s' "$post_description" | xml_escape)"
        fi
        while IFS= read -r tag_label; do
            [ -n "$tag_label" ] || continue
            printf '            <category>%s</category>\n' "$(printf '%s' "$tag_label" | xml_escape)"
        done < <(metadata_list tags "$post_file")
        printf '%s\n' '        </item>'
    done < "$sorted_posts_file"

    printf '%s\n' '    </channel>'
    printf '%s\n' '</rss>'
} > "$RSS_FILE"
