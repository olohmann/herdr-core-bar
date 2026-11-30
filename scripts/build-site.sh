#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=scripts/lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

[[ $# -eq 1 ]] || die "usage: scripts/build-site.sh <empty-output-directory>"
require_cmd python3

output="$1"
mkdir -p "$output"
[[ -z "$(find "$output" -mindepth 1 -print -quit)" ]] || die "output directory must be empty: $output"

cp "$REPO_ROOT/site/index.html" "$REPO_ROOT/site/styles.css" \
    "$REPO_ROOT/site/robots.txt" "$REPO_ROOT/site/sitemap.xml" "$output/"
mkdir "$output/images"
for image in icon popover-light popover-dark menubar-light menubar-dark \
    feature-usage-light feature-usage-dark feature-logos-light feature-logos-dark; do
    cp "$REPO_ROOT/docs/images/$image.png" "$output/images/"
done

python3 "$REPO_ROOT/scripts/check_site.py" "$output"
ok "Website staged in $output"
