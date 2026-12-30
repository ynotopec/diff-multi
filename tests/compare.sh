#!/bin/sh
set -eu
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir "$root/in"
cat >"$root/in/a" <<'END'
server paris ip 10.0.0.1 port 8080
server lyon ip 10.0.0.2 port 9090
user alice alice enabled
  host=web-01!
END
cat >"$root/in/b" <<'END'
server london ip 10.0.0.3 port 443
server berlin ip 10.0.0.4 port 8443
user bob guest enabled
  host=web-02!
END
# Raw mode exposes the original values and performs no substitutions.
for name in a b; do
  printf '== %s ==\n' "$name"
  cat "$root/in/$name"
  printf '=== missing ===\n'
done >"$root/raw"
./dirDiff.sh "$root/in" >"$root/out"
cmp "$root/raw" "$root/out"
printf '== a ==\n=== missing ===\n== b ==\n=== missing ===\n' >"$root/expected"
./dirDiff.sh -v "$root/in" >"$root/out"
cmp "$root/expected" "$root/out"
cat >>"$root/expected" <<'END'
=== mapping ===
Variable	a	b
${var1}	paris, lyon	london, berlin
${var2}	10.0.0.1, 10.0.0.2	10.0.0.3, 10.0.0.4
${var3}	8080, 9090	443, 8443
${var4}	alice	bob
${var5}	alice	guest
${var6}	web-01	web-02
END
./dirDiff.sh --mapping "$root/in" >"$root/out"
cmp "$root/expected" "$root/out"
if ./dirDiff.sh -m "$root/in" 2>/dev/null; then exit 1; fi
printf 'PASS raw, adjacent slots, IPv4, hostnames, mapping and unsupported option\n'
