#!/bin/sh
set -eu
script=${1:-./dirDiff.sh}
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir "$root/input"
printf 'alpha beta\n' > "$root/original"
cp "$root/original" "$root/input/a"
printf 'gamma delta\n' > "$root/input/b"
chmod 444 "$root/input/a"
printf '== a ==\n=== missing ===\n== b ==\n=== missing ===\n' > "$root/expected"
sh "$script" -v "$root/input" > "$root/result"
cmp "$root/expected" "$root/result"
cmp "$root/original" "$root/input/a"
test "$(stat -c %a "$root/input/a")" = 444
printf 'PASS readonly: output, source bytes and mode 444\n'
