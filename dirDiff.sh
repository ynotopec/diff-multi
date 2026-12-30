#!/bin/sh
# diff "<directory>"
# APA 20180712
# ynotopec at gmail.com
#
set -eu

usage() {
  cat <<'USAGE' >&2
Usage: dirDiff.sh <directory>

Generate simplified diffs for every file contained in <directory>.
The script extracts shared lines across files and highlights only the
lines that are unique to each file.
USAGE
}

if [ "$#" -ne 1 ]; then
  usage
  exit 1
fi

input_dir=$1
if [ ! -d "$input_dir" ]; then
  printf 'Error: "%s" is not a directory.\n' "$input_dir" >&2
  usage
  exit 1
fi

work_root=$(mktemp -d "${TMPDIR:-/tmp}/dirDiff.XXXXXX")
cleanup() {
  rm -rf "$work_root"
}
trap cleanup EXIT HUP INT TERM

files_dir="$work_root/files"
cache_dir="$work_root/files.cache"
diff_dir="$work_root/diff"
comm_file="$work_root/comm"
stat_words_vars="$work_root/statWords.vars"
tmp_file="$work_root/tmp"

mkdir -p "$files_dir" "$cache_dir" "$diff_dir"

# Copy files into the working directory.
find "$input_dir" -mindepth 1 -maxdepth 1 -type f -print \
  | while IFS= read -r file_name; do
      cp -p "$file_name" "$files_dir/"
    done

if ! find "$files_dir" -mindepth 1 -maxdepth 1 -type f | read -r _; then
  printf 'Error: "%s" does not contain any files to diff.\n' "$input_dir" >&2
  exit 1
fi

# Decompress gzip archives so they can be diffed like regular files.
find "$files_dir" -type f -name '*.gz' -print \
  | while IFS= read -r gz_file; do
      gunzip -f "$gz_file"
    done

file_count=$(find "$files_dir" -type f | wc -l)
trigger_value=$(( file_count / 2 ))

# Count each token once per file, sorting only infrequent tokens for varMy.
# Keep tr byte semantics. A dot cannot occur in a token, so it marks a
# file boundary even after an empty file or an unterminated last word.
find "$files_dir" -type f -print \
  | while IFS= read -r file_name; do
      tr -c '[:alnum:]_' '\n' <"$file_name"
      printf '\n.\n'
    done | awk -v limit="$trigger_value" '
  BEGIN { id = 1 }
  $0 == "." { id++; next }
  length && last[$0] != id {
    last[$0] = id
    count[$0]++
  }
  END { for (word in count) if (count[word] <= limit) print word }
' | sort -u >"$stat_words_vars"

cp -a "$files_dir/." "$cache_dir/"
# One word already takes just one sed pass. Keep the original loop also
# when awk lacks GNU split/RT support or iconv is unavailable.
if [ "$(wc -l <"$stat_words_vars")" -le 1 ] ||
   ! awk 'BEGIN { exit !("version" in PROCINFO) }' 2>/dev/null ||
   ! command -v iconv >/dev/null 2>&1; then
  while IFS= read -r token; do
    sed -i "s#\b${token}\b#\$""{varMy}#g" "$cache_dir"/*
  done <"$stat_words_vars"
else
  for cache_file in "$cache_dir"/*; do
    if ! iconv -f UTF-8 -t UTF-8 "$cache_file" >/dev/null 2>&1; then
      while IFS= read -r token; do
        sed -i "s#\b${token}\b#\$""{varMy}#g" "$cache_file"
      done <"$stat_words_vars"
      continue
    fi
    awk '
      NR == FNR {
        # Only placeholders inserted BEFORE the varMy pass get masked twice.
        rank[$0] = FNR
        if ($0 == "varMy") pivot = FNR
        next
      }
      {
        n = split($0, words, /[^[:alnum:]_]+/, sep)
        for (i = 1; i <= n; i++) {
          w = words[i]
          if (w in rank)
            w = (rank[w] < pivot ? "${${varMy}}" : "${varMy}")
          printf "%s%s", w, sep[i]
        }
        printf "%s", RT
      }
    ' "$stat_words_vars" "$cache_file" >"$work_root/mask.tmp"
    # Replace the private copy even when cp -p preserved a read-only mode.
    mv -f "$work_root/mask.tmp" "$cache_file"
  done
fi

# Track per-file membership and first appearance in sorted file order.
find "$cache_dir" -type f -print | sort >"$work_root/paths"
awk -v limit="$trigger_value" '
  {
    path = $0
    while ((status = (getline line < path)) > 0) {
      if (last[line] == NR) continue
      last[line] = NR
      if (++count[line] == 1) ordered[++size] = line
    }
    if (status < 0) exit 1
    close(path)
  }
  END {
    for (i = 1; i <= size; i++)
      if (count[ordered[i]] > limit) print ordered[i]
  }
' "$work_root/paths" >"$comm_file"

# Build a diff for each file, highlighting only the unique lines.
while IFS= read -r file_name; do
  {
    printf '== %s ==\n' "$(basename "$file_name")"
    cat "$file_name"
    printf '=== missing ===\n'
    cat "$comm_file"
  } >"$tmp_file"

  awk 'NR == FNR { count[$0]++; next } count[$0] == 1' "$tmp_file" "$tmp_file" \
    | tee "$diff_dir/$(basename "$file_name")"
done <"$work_root/paths"
