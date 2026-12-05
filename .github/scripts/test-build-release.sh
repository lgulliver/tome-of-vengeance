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

# Release notes come from this version's CHANGELOG section, without its heading or later sections.
notes="$work/dist/notes.md"
[[ "$(head -1 "$notes")" == "- Killing sprees and outing streaks count killing blows only."* ]] \
  || { echo "FAIL notes: should start with the first $version entry" >&2; exit 1; }
[[ "$(tail -1 "$notes")" == "- Added Guilds page ranking enemy guilds" ]] \
  || { echo "FAIL notes: should end with the last $version entry" >&2; exit 1; }
if grep -q '^## ' "$notes"; then echo "FAIL notes: contains a heading" >&2; exit 1; fi
source .github/scripts/build-release.sh
printf '# Changelog\n\n## Unreleased\n\n- beta change\n\n## 1.0.0\n\n- old\n' > "$work/cl.md"
[[ "$(release_notes 1.1.0-beta.1 "$work/cl.md")" == "- beta change" ]] || { echo "FAIL notes: beta should use Unreleased" >&2; exit 1; }
if release_notes 1.1.0 "$work/cl.md" > /dev/null 2>&1; then
  echo "FAIL notes: release without a CHANGELOG section should fail" >&2
  exit 1
fi
echo "PASS release notes"
