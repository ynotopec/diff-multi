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
stat_words="$work_root/statWords"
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

# Build the list of unique tokens per file.
find "$files_dir" -type f -print \
  | while IFS= read -r file_name; do
      tr -c '[:alnum:]_' '\n' <"$file_name" \
        | grep -v '^[[:space:]]*$' \
        | sort -u
    done >"$stat_words"

file_count=$(find "$files_dir" -type f | wc -l | tr -d '[:space:]')
trigger_value=$(( file_count / 2 ))

# Identify tokens that appear in more than half of the files and mask them so
# the diffs focus on the outliers rather than the shared structure.
awk -v limit="$trigger_value" '{ count[$0]++ } END { for (word in count) if (count[word] > limit) print word }' \
  "$stat_words" | sort -u >"$stat_words_vars"

# Copy the files so we can mask the majority tokens.
cp -a "$files_dir/." "$cache_dir/"

# Mask the majority tokens. One awk pass per file replaces the old
# per-token `sed -i` loop: whole-word replacement with the ${varMy}
# placeholder, tokens applied in sorted order (same as the old loop).
if [ -s "$stat_words_vars" ]; then
  for cache_file in "$cache_dir"/*; do
    # Invalid UTF-8 (binary-ish) files go through the legacy sed loop: the
    # old script's \b handling of invalid bytes is locale-dependent, and
    # running the same sed commands reproduces it byte-for-byte.
    if ! iconv -f UTF-8 -t UTF-8 "$cache_file" >/dev/null 2>&1; then
      while IFS= read -r token; do
        sed -i "s#\b${token}\b#\$""{varMy}#g" "$cache_file"
      done <"$stat_words_vars"
      continue
    fi
    # Detect a missing trailing newline so the output keeps the exact bytes
    # (sed -i preserved them; a plain awk print would append one).
    strip_nl=0
    if [ -s "$cache_file" ]; then
      last_byte=$(tail -c 1 "$cache_file" | od -An -c | tr -d '[:space:]')
      [ "$last_byte" = '\n' ] || strip_nl=1
    fi
    awk -v strip="$strip_nl" '
      NR==FNR { ismask[$0] = 1; order[++m] = $0; if ($0 == "varMy") quirk = 1; next }
      {
        line = $0
        if (quirk) {
          # Exact replay of the old sed loop: each token in sorted order
          # rescans the whole line (this is what re-masks "varMy" inside an
          # already-inserted ${varMy} placeholder).
          for (i = 1; i <= m; i++) line = repl(line, order[i])
        } else {
          # Fast path: one scan, hash lookup per word run. Equivalent to the
          # sequential passes as long as "varMy" is not itself masked
          # (otherwise the placeholder creates a new word run).
          out = ""; rest = line
          while (match(rest, /[[:alnum:]_]+/)) {
            out = out substr(rest, 1, RSTART-1)
            w = substr(rest, RSTART, RLENGTH)
            out = out (((w in ismask) ? "${varMy}" : w))
            rest = substr(rest, RSTART+RLENGTH)
          }
          line = out rest
        }
        if (strip) {
          if (FNR > 1) printf "%s\n", buf
          buf = line
        } else {
          print line
        }
      }
      END { if (strip && FNR > 0) printf "%s", buf }
      function repl(l, t,   out, rest, w, p) {
        out = ""; rest = l
        while (match(rest, /[[:alnum:]_]+/)) {
          p = substr(rest, 1, RSTART-1)
          w = substr(rest, RSTART, RLENGTH)
          out = out p ((w == t) ? "${varMy}" : w)
          rest = substr(rest, RSTART+RLENGTH)
        }
        return out rest
      }
    ' "$stat_words_vars" "$cache_file" >"$work_root/mask.tmp"
    # Replace the private copy even when cp -p preserved a read-only mode.
    mv -f "$work_root/mask.tmp" "$cache_file"
  done
fi

# Collect the common lines across all files.
find "$cache_dir" -type f -print \
  | while IFS= read -r file_name; do
      awk '!seen[$0]++' "$file_name"
    done >"$comm_file"

awk -v limit="$trigger_value" 'NR == FNR { count[$0]++; next } count[$0] > limit' \
  "$comm_file" "$comm_file" | awk '!seen[$0]++' >"${comm_file}.filtered"
mv "${comm_file}.filtered" "$comm_file"

# Build a diff for each file, highlighting only the unique lines.
find "$cache_dir" -type f -print \
  | while IFS= read -r file_name; do
      {
        printf '== %s ==\n' "$(basename "$file_name")"
        cat "$file_name"
        printf '=== missing ===\n'
        cat "$comm_file"
      } >"$tmp_file"

      awk 'NR == FNR { count[$0]++; next } count[$0] == 1' "$tmp_file" "$tmp_file" \
        | tee "$diff_dir/$(basename "$file_name")"
    done
