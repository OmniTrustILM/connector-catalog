#!/usr/bin/env bash
# Tests for sign-catalog.sh against a throwaway git history, with cosign
# replaced by a stub that records which files it signs.
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/sign-catalog.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin"
cat > "$work/bin/cosign" <<'EOF'
#!/usr/bin/env bash
bundle=""
while [ $# -gt 1 ]; do
  if [ "$1" = --bundle ]; then bundle="$2"; shift; fi
  shift
done
echo "signed $1" > "$bundle"
echo "$1" >> "$SIGNED_LOG"
EOF
chmod +x "$work/bin/cosign"
export PATH="$work/bin:$PATH" SIGNED_LOG="$work/signed.log"

repo="$work/catalog"
mkdir -p "$repo/publishers"
cd "$repo"
git init -q .
git config user.name test
git config user.email test@example.invalid
echo '{"publishers":[{"path":"publishers/a.yaml"},{"path":"publishers/b.yaml"}]}' > index.json
echo a > publishers/a.yaml
echo b > publishers/b.yaml
git add . && git commit -q -m initial

failures=0
# expect <description> <expected signed files, sorted, space separated> [sign-catalog args]
expect() {
  local description="$1" want="$2" got
  shift 2
  : > "$SIGNED_LOG"
  "$script" "$@" . > /dev/null
  got="$(sort "$SIGNED_LOG" | tr '\n' ' ' | sed 's/ $//')"
  if [ "$got" = "$want" ]; then
    echo "ok   $description"
  else
    echo "FAIL $description: signed '$got', want '$want'"
    failures=$((failures + 1))
  fi
  git add --all && git commit -q --allow-empty -m "bundles: $description"
}

expect "missing bundles are signed" "index.json publishers/a.yaml publishers/b.yaml"
expect "current bundles are kept" ""

# A change whose publish run never happened, followed by an unrelated commit.
echo a2 > publishers/a.yaml
git commit -q -am "change a"
echo readme > README.md
git add README.md && git commit -q -m "unrelated change"
expect "a stale bundle is replaced, a current one kept" "publishers/a.yaml"

expect "--all signs every file" "index.json publishers/a.yaml publishers/b.yaml" --all

[ "$failures" -eq 0 ]
