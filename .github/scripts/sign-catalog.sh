#!/usr/bin/env bash
# Sign the catalog files that index.json lists, and index.json itself, with
# cosign sign-blob. Each file gets <file>.sigstore.json next to it.
#
# Usage: sign-catalog.sh [--all] [<catalog dir>]
#
# A file is signed when --all is given, when its bundle is missing, or when the
# last commit that changed it is not an ancestor of the last commit that changed
# its bundle. The decision comes from history, not from one push, so a change
# whose publish run failed or was superseded is signed by the next run.
#
# Environment:
#   CATALOG_COSIGN_KEY  cosign key reference, default env://CATALOG_COSIGN_PRIVATE_KEY
#   COSIGN_PASSWORD     password of the private key (read by cosign)
#
# Nothing is sent to a transparency log: --use-signing-config=false and
# --tlog-upload=false are both required for that with cosign v3.
set -euo pipefail

usage() {
  echo "usage: $0 [--all] [<catalog dir>]" >&2
  exit 2
}

all=false
while [ $# -gt 0 ]; do
  case "$1" in
    --all) all=true; shift ;;
    -*) usage ;;
    *) break ;;
  esac
done
[ $# -le 1 ] || usage
list_filter="$(cd "$(dirname "$0")" && pwd)/catalog-files.jq"
cd "${1:-.}"

key="${CATALOG_COSIGN_KEY:-env://CATALOG_COSIGN_PRIVATE_KEY}"

# stale <file>: true when the file changed after its bundle was last written.
stale() {
  local file_commit bundle_commit
  file_commit="$(git log -1 --format=%H -- "$1")"
  bundle_commit="$(git log -1 --format=%H -- "$1.sigstore.json")"
  [ -n "$file_commit" ] && [ -n "$bundle_commit" ] || return 1
  ! git merge-base --is-ancestor "$file_commit" "$bundle_commit"
}

files="$(jq -r -f "$list_filter" index.json)"

signed=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  bundle="$f.sigstore.json"
  if [ "$all" = true ] || [ ! -e "$bundle" ] || stale "$f"; then
    if ! out="$(cosign sign-blob --key "$key" --use-signing-config=false --tlog-upload=false \
      --yes --bundle "$bundle" "$f" 2>&1)"; then
      echo "$out" >&2
      echo "Signing $f failed." >&2
      exit 1
    fi
    echo "Signed $f"
    signed=$((signed + 1))
  fi
done <<<"$files"$'\n'index.json

echo "Signed $signed file(s)."
