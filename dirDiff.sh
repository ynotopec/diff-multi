#!/bin/sh
# diff "<directory>"
# APA 20180712
# ynotopec at gmail.com
#
set -eu

usage() {
  printf '%s\n' 'Usage: dirDiff.sh [-v] [--mapping] [--] <directory>' \
    '  Default: compare unmasked lines.' \
    '  -v          Mask infrequent fields by template and position.' \
    '  --mapping   Also show original values by file (implies -v).'
}

variables=0
mapping=0
while [ "$#" -gt 0 ]; do
  case $1 in
    -v) variables=1 ;;
    --mapping) variables=1; mapping=1 ;;
    -h|--help) usage; exit 0 ;;
    --) shift; break ;;
    -*) usage >&2; exit 1 ;;
    *) break ;;
  esac
  shift
done
[ "$#" -eq 1 ] && [ -d "$1" ] || { usage >&2; exit 1; }
root=$(mktemp -d "${TMPDIR:-/tmp}/dirDiff.XXXXXX")
trap 'rm -rf "$root"' EXIT HUP INT TERM
mkdir "$root/files" "$root/cache"
find "$1" -maxdepth 1 -type f -exec cp -p -t "$root/files" -- {} +
cd "$root"
find files -type f -name '*.gz' -exec gunzip -f {} +
if [ -n "$(find files -type f -name '*
*' -print -quit)" ]; then
  printf 'Newlines in filenames are not supported.\n' >&2
  exit 1
fi
find files -type f -printf '%f\n' | sort >paths
[ -s paths ] || { printf 'No files to compare.\n' >&2; exit 1; }

awk -v variables="$variables" -v mapping="$mapping" '
# Keep internal dots and hyphens, but return edge punctuation to separators.
function tokenize(line, w, sep,    n,i,j,part) {
  n = split(line, w, /[^[:alnum:]_.-]+/)
  split(line, part, /[[:alnum:]_.-]+/)
  j = (w[1] == "" ? 0 : 1)
  sep[0] = ""
  for (i = 1; i <= n; i++) {
    sep[i] = part[i+j]
    if (match(w[i], /^[.-]+/)) {
      sep[i-1] = sep[i-1] substr(w[i], 1, RLENGTH)
      w[i] = substr(w[i], RLENGTH+1)
    }
    if (match(w[i], /[.-]+$/)) {
      sep[i] = substr(w[i], RSTART) sep[i]
      w[i] = substr(w[i], 1, RSTART-1)
    }
  }
  return n
}
function countWords(line, file,    n,i,w,s) {
  n = tokenize(line, w, s)
  for (i = 1; i <= n; i++) {
    if (!length(w[i]) || seen[w[i]] == file) continue
    seen[w[i]] = file
    freq[w[i]]++
  }
}

# Split words and separators separately so plain awk can keep punctuation.
# Allocate a contiguous range of IDs per template, not per distinct value.
function normalize(line, file, dest,    n,i,w,s,key,slots,id) {
  n = tokenize(line, w, s)
  key = s[0]
  for (i = 1; i <= n; i++) {
    if (w[i] in freq && freq[w[i]] <= limit) {
      key = key "\034"
      slots++
    } else key = key w[i]
    key = key s[i]
  }
  if (!slots) { print line > dest; return }
  if (!(key in first)) {
    first[key] = total + 1
    total += slots
  }
  printf "%s", s[0] > dest
  id = first[key]
  for (i = 1; i <= n; i++) {
    if (w[i] in freq && freq[w[i]] <= limit) {
      if (mapping && !recorded[id,file,w[i]]++) {
        if (values[id,file] != "") values[id,file] = values[id,file] ", "
        values[id,file] = values[id,file] w[i]
      }
      w[i] = "${var" id++ "}"
    }
    printf "%s%s", w[i], s[i] > dest
  }
  print "" > dest
}

{ names[NR] = $0 }
END {
  limit = int(NR / 2)
  # Optional word census and normalization, then line census and report.
  for (pass = (variables ? 1 : 3); pass <= 4; pass++) {
    for (f = 1; f <= NR; f++) {
      src = "files/" names[f]
      dest = "cache/" names[f]
      if (pass >= 3 && variables) src = dest
      if (pass == 2) printf "" > dest
      if (pass == 4) { delete hits; rows = 0 }
      while ((status = (getline line < src)) > 0) {
        if (pass == 1) countWords(line, f)
        else if (pass == 2) normalize(line, f, dest)
        else if (pass == 3 && last[line] != f) {
          last[line] = f
          if (++count[line] == 1) ordered[++size] = line
        } else if (pass == 4) {
          if (++hits[line] == 1) localLine[++rows] = line
        }
      }
      if (status < 0) exit 1
      close(src)
      if (pass == 2) close(dest)
      if (pass == 4) {
        print "== " names[f] " =="
        for (i = 1; i <= rows; i++) {
          line = localLine[i]
          if (hits[line] == 1 && count[line] <= limit) print line
        }
        print "=== missing ==="
        for (i = 1; i <= common; i++)
          if (!(shared[i] in hits)) print shared[i]
      }
    }
    if (pass == 3)
      for (i = 1; i <= size; i++)
        if (count[ordered[i]] > limit) shared[++common] = ordered[i]
  }
  if (mapping) {
    print "=== mapping ==="
    printf "Variable"
    for (f = 1; f <= NR; f++) printf "\t%s", names[f]
    for (i = 1; i <= total; i++) {
      printf "\n${var%d}", i
      for (f = 1; f <= NR; f++) printf "\t%s", ((i,f) in values ? values[i,f] : "")
    }
    print ""
  }
}' paths
