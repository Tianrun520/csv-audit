import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { test } from "node:test";

const root = fileURLToPath(new URL("../", import.meta.url));
const moon = process.argv[2] || "moon";

function run(args, input) {
  const result = spawnSync(moon, ["run", "--target", "js", "cmd/main", "--", ...args], {
    cwd: root,
    encoding: "utf8",
    input,
  });
  if (result.error) throw result.error;
  return result;
}

test("merges store exports and keeps the report out of the CSV", () => {
  const { status, stdout, stderr } = run([
    "--report", "--key=order_id",
    "examples/store-east.csv", "examples/store-west.csv", "examples/store-south.csv",
  ]);
  assert.equal(status, 0, stderr);
  assert.deepEqual(stdout.trimEnd().split(/\r?\n/), [
    '"order_id","store","amount"',
    '"0001","East","125.00"',
    '"0002","East","88.00"',
    '"0003","West","42.00"',
    '"0004","South","60.00"',
  ]);
  assert.deepEqual(JSON.parse(stderr), {
    inputs: 3, source_rows: 7, blank_rows: 1, duplicate_rows: 2, output_rows: 4,
  });
});

test("a conflicting business key exits without a partial export", () => {
  const { status, stdout, stderr } = run([
    "--report", "--key=customer_id",
  ], "customer_id,city\n001,Shanghai\n001,Beijing\n");
  assert.equal(status, 1, stderr);
  assert.equal(stdout, "");
  assert.match(stderr, /001/);
});

test("identifies unreadable files without writing a partial export", () => {
  const path = "examples/missing-store.csv";
  const { status, stdout, stderr } = run(["examples/store-east.csv", path]);
  assert.equal(status, 1, stderr);
  assert.equal(stdout, "");
  assert.ok(stderr.includes(`Cannot read input file 2: ${path}`), stderr);
});
