#!/bin/sh
# Run from the repository root.
set -eu
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
# Reuse the pre-optimization implementation with only the threshold and
# traversal order adapted. An external reference may also be provided.
ref=${1:-$root/reference.sh}
if [ "$#" -eq 0 ]; then
  git show 75d1d66:dirDiff.sh >"$root/base"
  sed 's/count\[word\] > limit/count[word] <= limit/; /find "\$cache_dir" -type f -print /s/-print /-print | sort /' "$root/base" >"$ref"
fi
check() {
  sh "$ref" "$1" >"$root/before"
  sh ./dirDiff.sh "$1" >"$root/after"
  cmp "$root/before" "$root/after"
  printf 'PASS %s\n' "${1##*/}"
}
mkdir "$root/order" "$root/long" "$root/mixed"
for name in a b c; do
  printf 'abc varMy zzz 1 01 1e0\n%s: abc...zzz!\n' "$name" >"$root/order/$name"
done
printf 'abc varMy zzz 1 01 1e0\n' >>"$root/order/a"
touch "$root/order/d" "$root/order/e" "$root/order/f"
check "$root/order"
awk 'BEGIN { for (i=0;i<32000;i++) printf "abc,xyz;" }' >"$root/long/a"
touch "$root/long/b"
check "$root/long"
printf 'foo foo foo\r\n\nfooé\nfoo\000bar\n' >"$root/mixed/a b"
printf 'foo\r\nbar\nfoo' >"$root/mixed/b"
printf 'foo\377bar\n' >"$root/mixed/c"
check "$root/mixed"
