# diff-multi

`./dirDiff.sh <directory>` compares top-level files and prints a report to
standard output. Gzip files are decompressed in a temporary workspace; the
originals are not edited. Redirect stdout to save the report.

## Two different thresholds

* **Tokens:** mask a word with `${varMy}` if it occurs in **at most half**
  of the files, following the [historical Multidiff rule](https://infocepo.com/wiki/Multidiff)
  (the commented token filter in revision 1422). Each file counts once,
  regardless of repetitions. With four files, words in one or two files are
  masked; words in three or four stay visible. A single file masks nothing.
* **Lines:** after masking, a line is common if it occurs in **more than half**
  of the files. Each report keeps records occurring exactly once in the
  concatenation of the file, headers and common lines. `=== missing ===`
  introduces the common lines absent from that file.

This changes the previous GitHub token rule (`> 50%`). Files are reported in
locale sort order. GNU awk and iconv enable faster masking; the fallback uses
GNU sed. No compilation required.

## Tests

```sh
sh tests/threshold.sh
sh tests/readonly.sh
sh tests/compare.sh
```

## Diagram

```mermaid
flowchart TD
    A[Validate input] --> B[Copy and decompress files]
    B --> C[Count files per word]
    C --> D[Mask words in at most half the files]
    D --> E[Identify lines in more than half the files]
    E --> F[Print differences and missing lines]
    F --> G[Clean up temporary files]
```
