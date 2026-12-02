#!/usr/bin/env bash
set -euo pipefail

# Inspect real archives from the same builder used by the release workflow.
root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
version=$(sed -n 's/^## Version: *//p' TomeOfVengeance/TomeOfVengeance.toc | tr -d '\r')
GITHUB_REF_NAME="v$version" DIST_DIR="$work/dist" GITHUB_ENV= bash .github/scripts/build-release.sh > "$work/build.log"
count=0
while IFS=$'\t' read -r flavour archive; do
  unzip -q "$archive" -d "$work/$flavour"
  unzip -Z1 "$archive" > "$work/entries"
  if grep -qv '^TomeOfVengeance/' "$work/entries" || grep -qE '(^|/)tools/' "$work/entries"; then
    echo "FAIL $flavour: unexpected archive content" >&2
    exit 1
  fi
  diff -r TomeOfVengeance/Libs "$work/$flavour/TomeOfVengeance/Libs"
  cmp TomeOfVengeance/TomeOfVengeance.toc "$work/$flavour/TomeOfVengeance/TomeOfVengeance.toc"
  test -f "$work/$flavour/TomeOfVengeance/LICENSE"
  count=$((count + 1))
  echo "PASS $flavour: complete unmodified Libs, TOC and LICENSE; tools excluded"
done < "$work/dist/packages.tsv"
test "$count" -eq 5
echo "$count release archives passed"
