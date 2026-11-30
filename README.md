# CSV Audit

CSV Audit is a MoonBit command-line tool for cleaning UTF-8 CSV exports. It trims
field edges, drops blank rows and exact duplicate rows, preserves row order and
text identifiers such as `001`, and rejects malformed quotations and inconsistent
column counts before writing anything to standard output.

Use the MoonBit toolchain and Node.js 22 or newer. From a POSIX shell or Windows
Command Prompt, run:

```sh
moon test --target js
moon run --target js cmd/main < input.csv > cleaned.csv
```

To try the included fixture:

```sh
moon run --target js cmd/main < examples/input.csv
```

Expected output:

```csv
"id","description"
"001","Blue, small"
"002","Green ""sample"""
```

Input always needs a header with unique, nonempty names. CSV files can contain a
UTF-8 BOM, quoted commas, escaped quotes and line breaks inside quoted fields.
Errors are written to standard error and exit with code 1. If importing output
into spreadsheet software, choose a text column type for identifiers whose
leading zeros matter.

The current version processes one CSV at a time. Native Excel workbook input
and configurable deduplication keys are outside its current scope.
