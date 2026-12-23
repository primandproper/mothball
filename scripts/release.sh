#!/usr/bin/env bash
# Archives a Release build, uploads it to App Store Connect, and tags the commit it came from.
# Submitting the build for review and releasing it stay manual, in App Store Connect.
# Usage: release.sh <key_id> <issuer_id> <op_key_item>
set -euo pipefail

key_id="${1:?App Store Connect API key ID}"
issuer_id="${2:?App Store Connect issuer ID}"
op_key_item="${3:?1Password item holding the API key}"

cd "$(dirname "${BASH_SOURCE[0]}")/.."

fail() {
  echo "release: $*" >&2
  exit 1
}

# Ship only what's on origin/main.
[[ -z "$(git status --porcelain)" ]] || fail "working tree isn't clean"
[[ "$(git rev-parse --abbrev-ref HEAD)" == "main" ]] || fail "not on main"
git fetch --quiet origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "HEAD isn't origin/main; push or pull first"

# The app and its App Store page link to these, and App Review opens them.
for page in mothball/ mothball/privacy/; do
  curl --fail --silent --show-error --location --output /dev/null "https://primandproper.software/$page" ||
    fail "https://primandproper.software/$page isn't up"
done

make lint test

version="$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"$/\1/p' project.yml)"
[[ -n "$version" ]] || fail "no MARKETING_VERSION in project.yml"
build="$(git rev-list --count HEAD)"
tag="v$version+$build"
echo "releasing $version ($build)"

# xcodebuild wants the key as a file; keep it only as long as this script runs.
key_dir="$(mktemp -d)"
trap 'rm -rf "$key_dir"' EXIT
key_file="$key_dir/AuthKey_$key_id.p8"
category="$(op item get "$op_key_item" --format json | jq -r '.category')"
case "$category" in
  DOCUMENT) op document get "$op_key_item" --out-file "$key_file" --force >/dev/null ;;
  API_CREDENTIAL) op item get "$op_key_item" --fields label=credential --reveal >"$key_file" ;;
  *) fail "1Password item $op_key_item is a $category; expected a Document or API Credential" ;;
esac
chmod 600 "$key_file"

auth=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$key_file"
  -authenticationKeyID "$key_id"
  -authenticationKeyIssuerID "$issuer_id"
)

archive="build/release/Mothball-$version-$build.xcarchive"
xcodebuild \
  -project Mothball.xcodeproj \
  -scheme Mothball \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -derivedDataPath build \
  -archivePath "$archive" \
  "${auth[@]}" \
  -quiet \
  CURRENT_PROJECT_VERSION="$build" \
  archive

xcodebuild \
  -exportArchive \
  -archivePath "$archive" \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath "build/release/export-$build" \
  "${auth[@]}" \
  -quiet

git tag "$tag"
git push --quiet origin "$tag"
echo "uploaded $version ($build) and tagged $tag; it shows up in TestFlight once App Store Connect processes it"
