# diff-multi

Compare top-level text files, including `.gz` files, without editing the originals.
Runs with a shell, GNU file utilities, gzip and awk (tested with gawk and mawk).

```sh
./dirDiff.sh configs/            # raw lines, no word masking
./dirDiff.sh -v configs/         # context variables
./dirDiff.sh --mapping configs/  # implies -v; append original values as TSV
```

The default is now raw comparison. There is no single-placeholder mode.
Both modes print differences to stdout. Lines found in **more than half**
of the files are common. The report lists each non-common line occurring
exactly once in the current file, then the common lines missing from it.

## Context variables

With `-v`, a word appearing in **at most half** of the files is variable,
regardless of repetitions within a file. An empty file counts toward the
threshold. With only one file no words are masked.

An ID denotes a slot in a whole-line template, not a value. Fixed words,
spacing, punctuation and the number of slots define the template. IDs are
assigned in encounter order across sorted filenames, starting at 1 for each
run. Changing the input set can change the templates and IDs. Adjacent
fields get separate IDs, even if they contain the same value. Internal dots
and hyphens keep IPv4 addresses and hostnames together. This is a lexical
heuristic, not a parser for quoted fields or a secret scrubber.

For example, `server paris ip 10.0.0.1 port 8080` in file `a` and
`server london ip 10.0.0.3 port 443` in `b` both become:

```text
server ${var1} ip ${var2} port ${var3}
```

This common line is omitted from both difference lists. `--mapping` also
prints these values, with distinct values per cell in encounter order:

| Variable | a | b |
|---|---|---|
| `${var1}` | paris | london |
| `${var2}` | 10.0.0.1 | 10.0.0.3 |
| `${var3}` | 8080 | 443 |

**Privacy:** the mapping contains original values. Do not share it if the
inputs contain secrets. Raw comparison also shows original differences.

## Tests

```sh
for test in tests/*.sh; do sh "$test" || exit 1; done
```
