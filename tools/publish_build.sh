#!/usr/bin/env bash
# Publishes exported builds as assets of a GitHub Release (builds are never committed).
#
# Setup (once):
#   Save a GitHub token as the project secret GITHUB_TOKEN.
#   Fine-grained token: repository access to this repo, Contents = Read and write.
#   Classic token: scope "repo".
#   If the repo has no git remote named origin, also save GITHUB_REPO=owner/repo.
#
# Usage:
#   tools/publish_build.sh TAG FILE [FILE...]
#
# Example:
#   tools/publish_build.sh android-2026-12-21-01 \
#     builds/android/LivingDungeon-debug.apk \
#     builds/android/LivingDungeon-debug.apk.idsig
#
# Calling it again with the same TAG adds the files to the same release.
# Optional: RELEASE_NOTES="text" adds the release description.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
API="https://api.github.com"

die() { echo "publish_build: $*" >&2; exit 1; }

[ "$#" -ge 2 ] || die "usage: tools/publish_build.sh TAG FILE [FILE...]"
TAG="$1"
shift

[ -n "${GITHUB_TOKEN:-}" ] || die "GITHUB_TOKEN is not set. Save a GitHub token as a project secret (Contents: read and write) and run again."

REPO="${GITHUB_REPO:-${GITHUB_REPOSITORY:-}}"
if [ -z "$REPO" ]; then
  url="$(git -C "$ROOT" remote get-url origin 2>/dev/null || true)"
  case "$url" in
    https://github.com/*) REPO="${url#https://github.com/}" ;;
    git@github.com:*)      REPO="${url#git@github.com:}" ;;
    ssh://git@github.com/*) REPO="${url#ssh://git@github.com/}" ;;
  esac
  REPO="${REPO%.git}"
fi
printf '%s' "$REPO" | grep -Eq '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' \
  || die "set GITHUB_REPO=owner/repo (or add a GitHub origin remote) first; got: '$REPO'"

for file in "$@"; do
  [ -f "$file" ] || die "file not found: $file"
done

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

AUTH_HEADER="Authorization: Bearer ${GITHUB_TOKEN}"
ACCEPT_HEADER="Accept: application/vnd.github+json"
VERSION_HEADER="X-GitHub-Api-Version: 2022-11-28"

# Look for an existing release for this tag so the command can add more files to it.
status="$(curl -sS -o "$TMP" -w '%{http_code}' \
  -H "$AUTH_HEADER" -H "$ACCEPT_HEADER" -H "$VERSION_HEADER" \
  "$API/repos/$REPO/releases/tags/$TAG")"
case "$status" in
  200)
    echo "Using existing release $TAG in $REPO"
    ;;
  404)
    echo "Creating release $TAG in $REPO"
    NOTES="${RELEASE_NOTES:-Test build. Download the files from the Assets section below.}"
    payload="$(python3 - "$TAG" "$NOTES" <<'PY'
import json, sys
tag, notes = sys.argv[1], sys.argv[2]
print(json.dumps({
    "tag_name": tag,
    "name": tag,
    "body": notes,
    "draft": False,
    "prerelease": False,
    "make_latest": "true",
}))
PY
)"
    status="$(curl -sS -o "$TMP" -w '%{http_code}' -X POST \
      -H "$AUTH_HEADER" -H "$ACCEPT_HEADER" -H "$VERSION_HEADER" \
      -H "Content-Type: application/json" \
      -d "$payload" \
      "$API/repos/$REPO/releases")"
    [ "$status" = "201" ] || { echo "GitHub API error (HTTP $status):" >&2; cat "$TMP" >&2; exit 1; }
    ;;
  *)
    echo "GitHub API error (HTTP $status):" >&2; cat "$TMP" >&2; exit 1
    ;;
esac

readarray -t META < <(python3 - "$TMP" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    release = json.load(f)
print(release["upload_url"].split("{")[0])
print(release["html_url"])
PY
)
UPLOAD_URL="${META[0]}"
RELEASE_URL="${META[1]}"

for file in "$@"; do
  name="$(basename "$file")"
  enc_name="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$name")"
  size="$(du -h "$file" | cut -f1)"
  echo "Uploading $name ($size) ..."
  status="$(curl -sS -o "$TMP" -w '%{http_code}' -X POST \
    -H "$AUTH_HEADER" -H "$ACCEPT_HEADER" -H "$VERSION_HEADER" \
    -H "Content-Type: application/octet-stream" \
    -T "$file" \
    "$UPLOAD_URL?name=$enc_name")"
  if [ "$status" != "201" ]; then
    echo "Upload failed for $file (HTTP $status):" >&2
    cat "$TMP" >&2
    exit 1
  fi
  python3 - "$TMP" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    asset = json.load(f)
print("  " + asset["browser_download_url"])
PY
done

echo "Release: $RELEASE_URL"
