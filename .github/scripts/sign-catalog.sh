#!/usr/bin/env bash
# Sign the catalog files that index.json lists, and index.json itself, with
# cosign sign-blob. Each file gets <file>.sigstore.json next to it.
#
# Usage: sign-catalog.sh [--all | --since <commit>] [<catalog dir>]
#
# A file is signed when its bundle is missing, when --all is given, or when it
# changed between <commit> and HEAD. A <commit> that does not resolve (such as
# the all-zero "before" of a first push) signs every file.
#
# Environment:
#   CATALOG_COSIGN_KEY  cosign key reference, default env://CATALOG_COSIGN_PRIVATE_KEY
#   COSIGN_PASSWORD     password of the private key (read by cosign)
#
# Nothing is sent to a transparency log: --use-signing-config=false and
# --tlog-upload=false are both required for that with cosign v3.
set -euo pipefail

usage() {
  echo "usage: $0 [--all | --since <commit>] [<catalog dir>]" >&2
  exit 2
}

all=false
since=""
while [ $# -gt 0 ]; do
  case "$1" in
    --all) all=true; shift ;;
    --since) [ $# -ge 2 ] || usage; since="$2"; shift 2 ;;
    -*) usage ;;
    *) break ;;
  esac
done
[ $# -le 1 ] || usage
list_filter="$(cd "$(dirname "$0")" && pwd)/catalog-files.jq"
cd "${1:-.}"

key="${CATALOG_COSIGN_KEY:-env://CATALOG_COSIGN_PRIVATE_KEY}"

if [ -n "$since" ] && ! git rev-parse --verify --quiet "${since}^{commit}" >/dev/null; then
  echo "Commit $since not found: signing every file."
  all=true
fi

changed=""
if [ "$all" = false ] && [ -n "$since" ]; then
  changed="$(git diff --name-only "$since" HEAD --)"
fi

files="$(jq -r -f "$list_filter" index.json)"

signed=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  bundle="$f.sigstore.json"
  if [ "$all" = true ] || [ ! -e "$bundle" ] || grep -Fxq -- "$f" <<<"$changed"; then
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
