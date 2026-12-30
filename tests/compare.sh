#!/bin/sh
# Run from the repository root with a reference script as argument.
set -eu
ref=${1:?usage: sh tests/compare.sh reference.sh}
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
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
check "$root/order"
awk 'BEGIN { for (i=0;i<32000;i++) printf "abc,xyz;" }' >"$root/long/a"
check "$root/long"
printf 'foo foo foo\r\n\nfooé\nfoo\000bar\n' >"$root/mixed/a b"
printf 'foo\r\nbar\nfoo' >"$root/mixed/b"
printf 'foo\377bar\n' >"$root/mixed/c"
check "$root/mixed"