#!/bin/bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_DIR="$PROJECT_ROOT/src"
CONTENT_DIR="$SRC_DIR/content"
POSTS_DIR="$CONTENT_DIR/posts"
PAGES_DIR="$CONTENT_DIR/pages"
ASSETS_DIR="$SRC_DIR/assets"
TEMPLATES_DIR="$SRC_DIR/templates"
DOCS_DIR="$PROJECT_ROOT/docs"
DOCS_POSTS_DIR="$DOCS_DIR/posts"
BUILD_SCRIPT="$PROJECT_ROOT/build.sh"
BUILD_LOG_FILE="$PROJECT_ROOT/build.log"
SEARCH_INDEX_FILE="$DOCS_DIR/assets/search-index.json"
FAVICON_SOURCE="$ASSETS_DIR/images/favicon.ico"
ROBOTS_SOURCE="$ASSETS_DIR/robots.txt"
ROBOTS_FILE="$DOCS_DIR/robots.txt"

source "$PROJECT_ROOT/site.config.sh"
POSTS_PER_PAGE=20

INDEX_SOURCE="$PAGES_DIR/index.md"
ABOUT_SOURCE="$PAGES_DIR/about.md"
PRIVACY_POLICY_SOURCE="$PAGES_DIR/privacy-policy.md"
NOT_FOUND_SOURCE="$PAGES_DIR/404.md"
TAGS_SOURCE="$PAGES_DIR/tags.md"
INDEX_TEMPLATE="$TEMPLATES_DIR/index.html"
ABOUT_TEMPLATE="$TEMPLATES_DIR/about.html"
NOT_FOUND_TEMPLATE="$TEMPLATES_DIR/404.html"
POST_TEMPLATE="$TEMPLATES_DIR/post.html"
TAG_TEMPLATE="$TEMPLATES_DIR/tag.html"
TAGS_TEMPLATE="$TEMPLATES_DIR/tags.html"

css_args_for() {
    local prefix="$1"
    local css_args=()

    if [ ! -d "$ASSETS_DIR/css" ]; then
        printf '%s' ""
        return
    fi

    while IFS= read -r css_file; do
        css_args+=("--css=$prefix${css_file#$ASSETS_DIR/}")
    done < <(find "$ASSETS_DIR/css" -type f -name '*.css' | sort)

    printf '%s\n' "${css_args[@]}"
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

json_escape() {
    python3 -c 'import json, sys; print(json.dumps(sys.stdin.read()))'
}

trim_site_url() {
    printf '%s' "${SITE_URL%/}"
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

post_card_html() {
    local title="$1"
    local date="$2"
    local url="$3"
    local description="$4"

    printf '<article class="post-list-item">'
    printf '<h3><a href="%s">%s</a></h3>' "$url" "$title"
    if [ -n "$date" ]; then
        printf '<p class="post-date">%s</p>' "$date"
    fi
    if [ -n "$description" ]; then
        printf '<p class="post-description">%s</p>' "$description"
    fi
    printf '</article>'
}

tag_list_html() {
    local tags_file="$1"
    local prefix="$2"

    if [ ! -s "$tags_file" ]; then
        return
    fi

    printf '<ul>'
    while IFS='|' read -r tag_slug tag_label tag_count; do
        [ -n "$tag_slug" ] || continue
        printf '<li><a href="%stags/%s/">%s</a>' "$prefix" "$tag_slug" "$tag_label"
        if [ -n "$tag_count" ]; then
            printf ' (%s)' "$tag_count"
        fi
        printf '</li>'
    done < "$tags_file"
    printf '</ul>'
}

post_tags_html() {
    local post_file="$1"
    local prefix="$2"
    local tag_markup=""

    while IFS= read -r tag_label; do
        [ -n "$tag_label" ] || continue
        tag_slug="$(slugify_tag "$tag_label")"
        tag_markup="${tag_markup}<li><a href=\"${prefix}tags/${tag_slug}/\">${tag_label}</a></li>"
    done < <(metadata_list tags "$post_file")

    if [ -n "$tag_markup" ]; then
        printf '<ul>%s</ul>' "$tag_markup"
    fi
}

json_array_from_lines() {
    local file_path="$1"
    local json_items=()

    if [ ! -s "$file_path" ]; then
        printf '[]'
        return
    fi

    while IFS= read -r line; do
        [ -n "$line" ] || continue
        json_items+=("$(printf '%s' "$line" | json_escape)")
    done < "$file_path"

    local IFS=,
    printf '[%s]' "${json_items[*]}"
}

json_array_from_metadata_list() {
    local key="$1"
    local file_path="$2"
    local json_items=()

    while IFS= read -r value; do
        [ -n "$value" ] || continue
        json_items+=("$(printf '%s' "$value" | json_escape)")
    done < <(metadata_list "$key" "$file_path")

    if [ "${#json_items[@]}" -eq 0 ]; then
        printf '[]'
        return
    fi

    local IFS=,
    printf '[%s]' "${json_items[*]}"
}

render_homepage() {
    local source_file="$1"
    local output_file="$2"
    local posts_index_html="$3"
    local tags_index_html="$4"
    local home_path="$5"
    local blog_path="$6"
    local about_path="$7"
    local tags_path="$8"
    local previous_page_path="$9"
    local next_page_path="${10}"
    local current_page="${11}"
    local total_pages="${12}"
    local css_prefix="${13}"
    local hero_image_default_path="${14}"
    local hero_image_small_path="${15}"
    local hero_image_normal_path="${16}"
    local search_enabled="${17}"
    local search_index_path="${18}"
    local search_script_path="${19}"
    local privacy_policy_path="${20}"
    local page_css_args=()
    local description=""

    mapfile -t page_css_args < <(css_args_for "$css_prefix")
    description="$(metadata_value description "$source_file")"

    pandoc "$source_file" \
        --from=markdown \
        --standalone \
        --template="$INDEX_TEMPLATE" \
        --output="$output_file" \
        "${page_css_args[@]}" \
        --variable="lang=$SITE_LANG" \
        --variable="description-meta=$description" \
        --variable="site_title=$SITE_TITLE" \
        --variable="site_tagline=$SITE_TAGLINE" \
        --variable="year=$CURRENT_YEAR" \
        --variable="home_path=$home_path" \
        --variable="blog_path=$blog_path" \
        --variable="about_path=$about_path" \
        --variable="tags_path=$tags_path" \
        --variable="privacy_policy_path=$privacy_policy_path" \
        --variable="posts_index=$posts_index_html" \
        --variable="tags_index=$tags_index_html" \
        --variable="current_page=$current_page" \
        --variable="total_pages=$total_pages" \
        --variable="previous_page_path=$previous_page_path" \
        --variable="next_page_path=$next_page_path" \
        --variable="hero_image_default_path=$hero_image_default_path" \
        --variable="hero_image_small_path=$hero_image_small_path" \
        --variable="hero_image_normal_path=$hero_image_normal_path" \
        --variable="search_enabled=$search_enabled" \
        --variable="search_index_path=$search_index_path" \
        --variable="search_script_path=$search_script_path"
}

render_about_page() {
    local source_file="$1"
    local output_file="$2"
    local home_path="$3"
    local blog_path="$4"
    local about_path="$5"
    local tags_path="$6"
    local privacy_policy_path="$7"
    local page_css_args=()
    local description=""

    mapfile -t page_css_args < <(css_args_for "../assets/")
    description="$(metadata_value description "$source_file")"

    pandoc "$source_file" \
        --from=markdown \
        --standalone \
        --template="$ABOUT_TEMPLATE" \
        --output="$output_file" \
        "${page_css_args[@]}" \
        --variable="lang=$SITE_LANG" \
        --variable="description-meta=$description" \
        --variable="site_title=$SITE_TITLE" \
        --variable="site_tagline=$SITE_TAGLINE" \
        --variable="year=$CURRENT_YEAR" \
        --variable="home_path=$home_path" \
        --variable="blog_path=$blog_path" \
        --variable="about_path=$about_path" \
        --variable="tags_path=$tags_path" \
        --variable="privacy_policy_path=$privacy_policy_path"
}

render_not_found_page() {
    local source_file="$1"
    local output_file="$2"
    local page_css_args=()
    local description=""

    mapfile -t page_css_args < <(css_args_for "assets/")
    description="$(metadata_value description "$source_file")"

    pandoc "$source_file" \
        --from=markdown \
        --standalone \
        --template="$NOT_FOUND_TEMPLATE" \
        --output="$output_file" \
        "${page_css_args[@]}" \
        --variable="lang=$SITE_LANG" \
        --variable="description-meta=$description" \
        --variable="site_title=$SITE_TITLE" \
        --variable="site_tagline=$SITE_TAGLINE" \
        --variable="year=$CURRENT_YEAR" \
        --variable="home_path=index.html" \
        --variable="blog_path=blog/" \
        --variable="about_path=about/" \
        --variable="tags_path=tags/" \
        --variable="privacy_policy_path=privacy-policy/"
}

render_post() {
    local source_file="$1"
    local output_file="$2"
    local post_tags_html="$3"
    local page_css_args=()
    local description=""

    mapfile -t page_css_args < <(css_args_for "../../assets/")
    description="$(metadata_value description "$source_file")"

    pandoc "$source_file" \
        --from=markdown \
        --standalone \
        --syntax-highlighting=pygments \
        --toc \
        --template="$POST_TEMPLATE" \
        --output="$output_file" \
        "${page_css_args[@]}" \
        --variable="lang=$SITE_LANG" \
        --variable="description-meta=$description" \
        --variable="site_title=$SITE_TITLE" \
        --variable="site_tagline=$SITE_TAGLINE" \
        --variable="year=$CURRENT_YEAR" \
        --variable="home_path=../../index.html" \
        --variable="blog_path=../../blog/" \
        --variable="about_path=../../about/" \
        --variable="tags_path=../../tags/" \
        --variable="privacy_policy_path=../../privacy-policy/" \
        --variable="post_tags_html=$post_tags_html"
}

render_tag_page() {
    local source_file="$1"
    local output_file="$2"
    local tag_label="$3"
    local tag_posts_index="$4"
    local tag_title="Eticheta: $tag_label"
    local tag_description="Articole cu eticheta $tag_label."
    local page_css_args=()

    mapfile -t page_css_args < <(css_args_for "../../assets/")

    pandoc "$source_file" \
        --from=markdown \
        --standalone \
        --template="$TAG_TEMPLATE" \
        --output="$output_file" \
        "${page_css_args[@]}" \
        --variable="lang=$SITE_LANG" \
        --variable="description-meta=$tag_description" \
        --variable="site_title=$SITE_TITLE" \
        --variable="site_tagline=$SITE_TAGLINE" \
        --variable="year=$CURRENT_YEAR" \
        --variable="title=$tag_title" \
        --variable="home_path=../../index.html" \
        --variable="blog_path=../../blog/" \
        --variable="about_path=../../about/" \
        --variable="tags_path=../../tags/" \
        --variable="privacy_policy_path=../../privacy-policy/" \
        --variable="tag_label=$tag_label" \
        --variable="tag_posts_index=$tag_posts_index"
}

render_tags_page() {
    local source_file="$1"
    local output_file="$2"
    local tags_index_html="$3"
    local page_css_args=()
    local description=""

    mapfile -t page_css_args < <(css_args_for "../assets/")
    description="$(metadata_value description "$source_file")"

    pandoc "$source_file" \
        --from=markdown \
        --standalone \
        --template="$TAGS_TEMPLATE" \
        --output="$output_file" \
        "${page_css_args[@]}" \
        --variable="lang=$SITE_LANG" \
        --variable="description-meta=$description" \
        --variable="site_title=$SITE_TITLE" \
        --variable="site_tagline=$SITE_TAGLINE" \
        --variable="year=$CURRENT_YEAR" \
        --variable="home_path=../index.html" \
        --variable="blog_path=../blog/" \
        --variable="about_path=../about/" \
        --variable="tags_path=./" \
        --variable="privacy_policy_path=../privacy-policy/" \
        --variable="tags_index=$tags_index_html"
}

mkdir -p "$DOCS_DIR" "$DOCS_POSTS_DIR"
touch "$DOCS_DIR/.nojekyll"
rm -rf "$DOCS_DIR/tags"
mkdir -p "$DOCS_DIR/tags"
: > "$BUILD_LOG_FILE"

if [ -d "$ASSETS_DIR" ]; then
    mkdir -p "$DOCS_DIR/assets"
    cp -R "$ASSETS_DIR"/. "$DOCS_DIR/assets/"
    rm -f "$DOCS_DIR/assets/robots.txt"
fi

if [ -f "$FAVICON_SOURCE" ]; then
    cp "$FAVICON_SOURCE" "$DOCS_DIR/favicon.ico"
fi

if [ -f "$ROBOTS_SOURCE" ]; then
    sed "s|__SITE_URL__|$(trim_site_url)|g" "$ROBOTS_SOURCE" > "$ROBOTS_FILE"
fi

post_metadata_file="$(mktemp)"
search_metadata_file="$(mktemp)"
tags_metadata_file="$(mktemp)"
all_tags_file="$(mktemp)"
sorted_posts_file="$(mktemp)"
tag_posts_file="$(mktemp)"
tag_counts_file="$(mktemp)"
fallback_index_source="$(mktemp --suffix=.md)"
trap 'rm -f "$post_metadata_file" "$search_metadata_file" "$tags_metadata_file" "$all_tags_file" "$sorted_posts_file" "$tag_posts_file" "$tag_counts_file" "$fallback_index_source"' EXIT

printf '%s\n' "---" "title: Home" "subtitle: Latest writing" "---" > "$fallback_index_source"

if [ -d "$POSTS_DIR" ]; then
    echo "Building posts"
    while IFS= read -r post_file; do
        slug="$(basename "$post_file" .md)"
        output_dir="$DOCS_POSTS_DIR/$slug"
        output_file="$output_dir/index.html"

        mkdir -p "$output_dir"
        rendered_post_tags="$(post_tags_html "$post_file" "../../")"

        if build_needed "$output_file" "$post_file" "$POST_TEMPLATE" "$TAG_TEMPLATE" "$BUILD_SCRIPT" "$ABOUT_TEMPLATE" "$INDEX_TEMPLATE"; then
            echo "Building post: $slug" >> "$BUILD_LOG_FILE"
            render_post "$post_file" "$output_file" "$rendered_post_tags"
        else
            echo "Skipping post: $slug" >> "$BUILD_LOG_FILE"
        fi

        post_date="$(metadata_value date "$post_file")"
        post_title="$(metadata_value title "$post_file")"
        post_description="$(metadata_value description "$post_file")"
        post_mtime="$(stat -c '%Y' "$post_file")"
        post_tags_json="$(json_array_from_metadata_list tags "$post_file")"
        printf '%s|%s|%s|%s|%s\n' \
            "$post_date" \
            "$post_mtime" \
            "$post_title" \
            "posts/$slug/" \
            "$post_description" >> "$post_metadata_file"
        printf '%s|%s|%s|%s|%s|%s\n' \
            "$post_date" \
            "$post_mtime" \
            "$post_title" \
            "posts/$slug/" \
            "$post_description" \
            "$post_tags_json" >> "$search_metadata_file"

        while IFS= read -r tag_label; do
            [ -n "$tag_label" ] || continue
            tag_slug="$(slugify_tag "$tag_label")"
            printf '%s\n' "$tag_label" >> "$all_tags_file"
            printf '%s|%s|%s|%s|%s|%s|%s\n' \
                "$tag_slug" \
                "$tag_label" \
                "$post_date" \
                "$post_mtime" \
                "$post_title" \
                "posts/$slug/" \
                "$post_description" >> "$tag_posts_file"
        done < <(metadata_list tags "$post_file")
    done < <(find "$POSTS_DIR" -maxdepth 1 -type f -name '*.md' | sort)
fi

posts_index_html=""
if [ -s "$post_metadata_file" ]; then
    while IFS='|' read -r post_date post_mtime post_title post_url post_description; do
        [ -n "$post_title" ] || continue
        posts_index_html+=$(post_card_html "$post_title" "$post_date" "$post_url" "$post_description")
    done < <(sort -t'|' -k1,1r -k2,2nr -k3,3 "$post_metadata_file")
fi

if [ -s "$all_tags_file" ]; then
    sort -u "$all_tags_file" > "$tags_metadata_file"
fi

if [ -s "$post_metadata_file" ]; then
    sort -t'|' -k1,1r -k2,2nr -k3,3 "$post_metadata_file" > "$sorted_posts_file"
fi
if [ -s "$search_metadata_file" ]; then
    sort -t'|' -k1,1r -k2,2nr -k3,3 "$search_metadata_file" > "$search_metadata_file.sorted"
    mv "$search_metadata_file.sorted" "$search_metadata_file"
fi
if [ -s "$tag_posts_file" ]; then
    sort -t'|' -k1,1 -k3,3r -k4,4nr -k5,5 "$tag_posts_file" > "$tag_posts_file.sorted"
    mv "$tag_posts_file.sorted" "$tag_posts_file"
    awk -F'|' '
        {
            key = $1 "|" $2
            counts[key]++
        }
        END {
            for (key in counts) {
                split(key, parts, "|")
                print parts[1] "|" parts[2] "|" counts[key]
            }
        }
    ' "$tag_posts_file" | sort -t'|' -k2,2 -k1,1 > "$tag_counts_file"
fi

search_index_needs_build=0
if build_needed "$SEARCH_INDEX_FILE" "$BUILD_SCRIPT"; then
    search_index_needs_build=1
elif [ -d "$POSTS_DIR" ]; then
    while IFS= read -r post_file; do
        if [ "$post_file" -nt "$SEARCH_INDEX_FILE" ]; then
            search_index_needs_build=1
            break
        fi
    done < <(find "$POSTS_DIR" -maxdepth 1 -type f -name '*.md' | sort)
fi

if [ "$search_index_needs_build" -eq 1 ]; then
    mkdir -p "$(dirname "$SEARCH_INDEX_FILE")"
    {
        printf '[\n'
        first_item=1
        while IFS='|' read -r post_date post_mtime post_title post_url post_description post_tags_json; do
            [ -n "$post_title" ] || continue

            title_json="$(printf '%s' "$post_title" | json_escape)"
            url_json="$(printf '%s' "$post_url" | json_escape)"
            date_json="$(printf '%s' "$post_date" | json_escape)"
            description_json="$(printf '%s' "$post_description" | json_escape)"

            if [ "$first_item" -eq 0 ]; then
                printf ',\n'
            fi

            printf '    {"title":%s,"url":%s,"date":%s,"description":%s,"tags":%s}' \
                "$title_json" \
                "$url_json" \
                "$date_json" \
                "$description_json" \
                "$post_tags_json"

            first_item=0
        done < "$search_metadata_file"
        printf '\n]\n'
    } > "$SEARCH_INDEX_FILE"
fi

tags_index_markup="$(tag_list_html "$tag_counts_file" "../")"

homepage_source="$INDEX_SOURCE"
if [ ! -f "$homepage_source" ]; then
    homepage_source="$fallback_index_source"
fi

homepage_dependencies=("$homepage_source" "$INDEX_TEMPLATE" "$BUILD_SCRIPT")
if [ -d "$POSTS_DIR" ]; then
    while IFS= read -r post_file; do
        homepage_dependencies+=("$post_file")
    done < <(find "$POSTS_DIR" -maxdepth 1 -type f -name '*.md' | sort)
fi

mapfile -t sorted_posts < "$sorted_posts_file"
total_posts="${#sorted_posts[@]}"
total_pages=1
if [ "$total_posts" -gt 0 ]; then
    total_pages=$(( (total_posts + POSTS_PER_PAGE - 1) / POSTS_PER_PAGE ))
fi

homepage_needs_build=0
for ((page_number = 1; page_number <= total_pages; page_number++)); do
    if [ "$page_number" -eq 1 ]; then
        page_output="$DOCS_DIR/index.html"
        blog_page_output="$DOCS_DIR/blog/index.html"
    else
        page_output="$DOCS_DIR/blog/$page_number/index.html"
    fi

    if build_needed "$page_output" "${homepage_dependencies[@]}"; then
        homepage_needs_build=1
        break
    fi

    if [ "$page_number" -eq 1 ] && build_needed "$blog_page_output" "${homepage_dependencies[@]}"; then
        homepage_needs_build=1
        break
    fi
done

if [ "$homepage_needs_build" -eq 1 ]; then
    echo "Building homepage pages"

    for ((page_number = 1; page_number <= total_pages; page_number++)); do
        start_index=$(( (page_number - 1) * POSTS_PER_PAGE ))
        end_index=$(( start_index + POSTS_PER_PAGE - 1 ))
        page_posts_html=""
        blog_page_posts_html=""

        if [ "$end_index" -ge "$total_posts" ]; then
            end_index=$(( total_posts - 1 ))
        fi

        if [ "$page_number" -eq 1 ]; then
            page_output="$DOCS_DIR/index.html"
            page_home_path="index.html"
            page_blog_path="blog/"
            page_about_path="about/"
            page_tags_path="tags/"
            page_privacy_policy_path="privacy-policy/"
            page_css_prefix="assets/"
            page_previous_path=""
            if [ "$total_pages" -gt 1 ]; then
                page_next_path="blog/2/"
            else
                page_next_path=""
            fi
            page_tags_markup=""
            page_hero_image_default_path="assets/images/little-blogger-normal.webp"
            page_hero_image_small_path="assets/images/little-blogger-small.webp"
            page_hero_image_normal_path="assets/images/little-blogger-normal.webp"
            page_search_enabled="true"
            page_search_index_path="assets/search-index.json"
            page_search_script_path="assets/js/search.js"
        else
            page_output="$DOCS_DIR/blog/$page_number/index.html"
            mkdir -p "$(dirname "$page_output")"
            page_home_path="../../index.html"
            page_blog_path="../"
            page_about_path="../../about/"
            page_tags_path="../../tags/"
            page_privacy_policy_path="../../privacy-policy/"
            page_css_prefix="../../assets/"
            if [ "$page_number" -eq 2 ]; then
                page_previous_path="../"
            else
                page_previous_path="../$((page_number - 1))/"
            fi
            if [ "$page_number" -lt "$total_pages" ]; then
                page_next_path="../$((page_number + 1))/"
            else
                page_next_path=""
            fi
            page_tags_markup=""
            page_hero_image_default_path="../../assets/images/little-blogger-normal.webp"
            page_hero_image_small_path="../../assets/images/little-blogger-small.webp"
            page_hero_image_normal_path="../../assets/images/little-blogger-normal.webp"
            page_search_enabled="true"
            page_search_index_path="../../assets/search-index.json"
            page_search_script_path="../../assets/js/search.js"
        fi

        if [ "$total_posts" -gt 0 ]; then
            for ((post_index = start_index; post_index <= end_index; post_index++)); do
                IFS='|' read -r post_date post_mtime post_title post_url post_description <<< "${sorted_posts[$post_index]}"
                [ -n "$post_title" ] || continue
                if [ "$page_number" -eq 1 ]; then
                    page_posts_html+=$(post_card_html "$post_title" "$post_date" "$post_url" "$post_description")
                    blog_page_posts_html+=$(post_card_html "$post_title" "$post_date" "../$post_url" "$post_description")
                else
                    page_posts_html+=$(post_card_html "$post_title" "$post_date" "../../$post_url" "$post_description")
                fi
            done
        fi

        if [ "$page_number" -eq 1 ]; then
            render_homepage \
                "$homepage_source" \
                "$page_output" \
                "$page_posts_html" \
                "$page_tags_markup" \
                "$page_home_path" \
                "$page_blog_path" \
                "$page_about_path" \
                "$page_tags_path" \
                "$page_previous_path" \
                "$page_next_path" \
                "$page_number" \
                "$total_pages" \
                "$page_css_prefix" \
                "$page_hero_image_default_path" \
                "$page_hero_image_small_path" \
                "$page_hero_image_normal_path" \
                "$page_search_enabled" \
                "$page_search_index_path" \
                "$page_search_script_path" \
                "$page_privacy_policy_path"

            page_output="$DOCS_DIR/blog/index.html"
            mkdir -p "$(dirname "$page_output")"
            page_home_path="../index.html"
            page_blog_path="./"
            page_about_path="../about/"
            page_tags_path="../tags/"
            page_privacy_policy_path="../privacy-policy/"
            page_css_prefix="../assets/"
            page_previous_path=""
            if [ "$total_pages" -gt 1 ]; then
                page_next_path="2/"
            else
                page_next_path=""
            fi
            page_tags_markup=""
            page_hero_image_default_path="../assets/images/little-blogger-normal.webp"
            page_hero_image_small_path="../assets/images/little-blogger-small.webp"
            page_hero_image_normal_path="../assets/images/little-blogger-normal.webp"
            page_search_enabled="true"
            page_search_index_path="../assets/search-index.json"
            page_search_script_path="../assets/js/search.js"
            page_posts_html="$blog_page_posts_html"
        fi

        render_homepage \
            "$homepage_source" \
            "$page_output" \
            "$page_posts_html" \
            "$page_tags_markup" \
            "$page_home_path" \
            "$page_blog_path" \
            "$page_about_path" \
            "$page_tags_path" \
            "$page_previous_path" \
            "$page_next_path" \
            "$page_number" \
            "$total_pages" \
            "$page_css_prefix" \
            "$page_hero_image_default_path" \
            "$page_hero_image_small_path" \
            "$page_hero_image_normal_path" \
            "$page_search_enabled" \
            "$page_search_index_path" \
            "$page_search_script_path" \
            "$page_privacy_policy_path"
    done
else
    echo "Skipping homepage pages"
fi

if [ -f "$TAGS_SOURCE" ]; then
    tags_output_dir="$DOCS_DIR/tags"
    tags_output_file="$tags_output_dir/index.html"
    tags_page_dependencies=("$TAGS_SOURCE" "$TAGS_TEMPLATE" "$BUILD_SCRIPT")
    mkdir -p "$tags_output_dir"

    if [ -d "$POSTS_DIR" ]; then
        while IFS= read -r post_file; do
            tags_page_dependencies+=("$post_file")
        done < <(find "$POSTS_DIR" -maxdepth 1 -type f -name '*.md' | sort)
    fi

    if build_needed "$tags_output_file" "${tags_page_dependencies[@]}"; then
        echo "Building tags page"
        render_tags_page "$TAGS_SOURCE" "$tags_output_file" "$tags_index_markup"
    else
        echo "Skipping tags page"
    fi
fi

if [ -s "$tag_counts_file" ]; then
    echo "Building tag pages"
    while IFS='|' read -r tag_slug tag_label tag_count; do
        [ -n "$tag_slug" ] || continue
        tag_output_dir="$DOCS_DIR/tags/$tag_slug"
        tag_output_file="$tag_output_dir/index.html"
        tag_source_file="$(mktemp --suffix=.md)"
        tag_posts_markup=""
        mkdir -p "$tag_output_dir"

        while IFS='|' read -r post_tag_slug post_tag_label post_date post_mtime post_title post_url post_description; do
            [ "$post_tag_slug" = "$tag_slug" ] || continue
            tag_posts_markup+=$(post_card_html "$post_title" "$post_date" "../../$post_url" "$post_description")
        done < "$tag_posts_file"

        render_tag_page "$tag_source_file" "$tag_output_file" "$tag_label" "$tag_posts_markup"
        rm -f "$tag_source_file"
    done < "$tag_counts_file"
fi

if [ -f "$ABOUT_SOURCE" ]; then
    about_output_dir="$DOCS_DIR/about"
    about_output_file="$about_output_dir/index.html"
    mkdir -p "$about_output_dir"

    if build_needed "$about_output_file" "$ABOUT_SOURCE" "$ABOUT_TEMPLATE" "$BUILD_SCRIPT" "$INDEX_TEMPLATE"; then
        echo "Building about page"
        render_about_page "$ABOUT_SOURCE" "$about_output_file" "../index.html" "../blog/" "./" "../tags/" "../privacy-policy/"
    else
        echo "Skipping about page"
    fi
fi

if [ -f "$PRIVACY_POLICY_SOURCE" ]; then
    privacy_policy_output_dir="$DOCS_DIR/privacy-policy"
    privacy_policy_output_file="$privacy_policy_output_dir/index.html"
    mkdir -p "$privacy_policy_output_dir"

    if build_needed "$privacy_policy_output_file" "$PRIVACY_POLICY_SOURCE" "$ABOUT_TEMPLATE" "$BUILD_SCRIPT" "$INDEX_TEMPLATE"; then
        echo "Building privacy policy page"
        render_about_page "$PRIVACY_POLICY_SOURCE" "$privacy_policy_output_file" "../index.html" "../blog/" "../about/" "../tags/" "./"
    else
        echo "Skipping privacy policy page"
    fi
fi

if [ -f "$NOT_FOUND_SOURCE" ]; then
    not_found_output_file="$DOCS_DIR/404.html"

    if build_needed "$not_found_output_file" "$NOT_FOUND_SOURCE" "$NOT_FOUND_TEMPLATE" "$BUILD_SCRIPT" "$ABOUT_TEMPLATE"; then
        echo "Building 404 page"
        render_not_found_page "$NOT_FOUND_SOURCE" "$not_found_output_file"
    else
        echo "Skipping 404 page"
    fi
fi

bash "$PROJECT_ROOT/build_sitemap.sh"

bash "$PROJECT_ROOT/build_rss.sh"

echo "Build complete."
