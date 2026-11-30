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
moon run --target js cmd/main -- store-a.csv store-b.csv > merged.csv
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

When merging, all files must have the same named columns, but their order can
differ. Output follows the first file's column order. Deduplication spans all
inputs and retains the first occurrence. The tool accepts CSV exports.

### Reconcile three store exports

```sh
moon run --target js cmd/main -- --report --key=order_id examples/store-east.csv examples/store-west.csv examples/store-south.csv > merged.csv 2> report.json
```

The CSV contains four orders in first-seen order, using the first file's column
order. The JSON report records three inputs and seven source data rows: one
blank, two duplicates, and four written. Header rows are excluded from the
counts. The report goes to standard error so it never corrupts the CSV.

With `--key=order_id`, each data row needs an order ID. If the same ID has
different values across reports, the tool identifies the conflicting record
and exits before writing any CSV output. Omit `--key` to remove only exact
duplicate rows without checking for conflicting IDs.
