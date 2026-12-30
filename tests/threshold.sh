#!/bin/sh
set -eu
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir "$root/input"
# host: 3/4; half: 2/4 despite repetitions; rare: 1/4.
printf 'host half half rare!\ncommon\n' >"$root/input/a"
printf 'host half?\ncommon\n' >"$root/input/b"
printf 'host.\ncommon\n' >"$root/input/c"
: >"$root/input/d"
cat >"$root/expected" <<'END'
== a ==
host ${varMy} ${varMy} ${varMy}!
=== missing ===
== b ==
host ${varMy}?
=== missing ===
== c ==
host.
=== missing ===
== d ==
=== missing ===
common
END
sh "${1:-./dirDiff.sh}" "$root/input" >"$root/result"
cmp "$root/expected" "$root/result"
printf 'PASS rare, exact half, majority, repeated tokens and missing common line\n'
