#!/bin/bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCS_DIR="$PROJECT_ROOT/docs"
BUILD_LOG_FILE="$PROJECT_ROOT/build.log"

DRY_RUN=0
CLEAN_LOGS=0

usage() {
    cat <<'EOF'
Usage: bash clean.sh [--dry-run] [--logs] [--all] [--help]

Options:
    --dry-run    Show what would be removed without deleting anything.
    --logs       Also remove build.log.
    --all        Same as --logs.
    --help       Show this help message.

TODO: A couple of sensible future additions for this script:
  - Add a --verbose or --quiet mode if you want cleaner CI output.
  - Add a guard that warns about unexpected non-generated files inside docs/ before deleting anything.
  - If you later introduce caches or helper temp directories under src/scripts/ or .cache/, clean.sh --all is the right place to
  clean those too.
EOF
}

remove_path() {
    local target="$1"

    if [ ! -e "$target" ]; then
        return
    fi

    if [ "$DRY_RUN" -eq 1 ]; then
        printf 'Would remove %s\n' "$target"
        return
    fi

    rm -rf "$target"
    printf 'Removed %s\n' "$target"
}

for arg in "$@"; do
    case "$arg" in
        --dry-run)
            DRY_RUN=1
            ;;
        --logs|--all)
            CLEAN_LOGS=1
            ;;
        --help)
            usage
            exit 0
            ;;
        *)
            printf 'Unknown option: %s\n\n' "$arg" >&2
            usage >&2
            exit 1
            ;;
    esac
done

mkdir -p "$DOCS_DIR"

generated_paths=(
    "$DOCS_DIR/about"
    "$DOCS_DIR/assets"
    "$DOCS_DIR/blog"
    "$DOCS_DIR/privacy-policy"
    "$DOCS_DIR/posts"
    "$DOCS_DIR/tags"
    "$DOCS_DIR/404.html"
    "$DOCS_DIR/favicon.ico"
    "$DOCS_DIR/index.html"
    "$DOCS_DIR/robots.txt"
    "$DOCS_DIR/rss.xml"
    "$DOCS_DIR/sitemap.xml"
)

for target in "${generated_paths[@]}"; do
    remove_path "$target"
done

if [ "$DRY_RUN" -eq 1 ]; then
    printf 'Would ensure %s exists\n' "$DOCS_DIR/.nojekyll"
else
    : > "$DOCS_DIR/.nojekyll"
    printf 'Ensured %s exists\n' "$DOCS_DIR/.nojekyll"
fi

if [ "$CLEAN_LOGS" -eq 1 ]; then
    remove_path "$BUILD_LOG_FILE"
fi

printf 'Clean complete.\n'
