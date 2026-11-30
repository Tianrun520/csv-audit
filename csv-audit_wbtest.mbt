// Whitebox tests run within the package scope.
// Use them to validate internal helpers or invariants.
// Keep them focused; public behavior belongs in `_test.mbt`.

///|
test "clean rows preserve order and literal identifiers" {
  let (rows, blanks, duplicates) = clean_rows([
    ["001", " Alice "],
    ["", " "],
    ["001", "Alice"],
    ["002", "Bob"],
  ])
  assert_eq(rows, [["001", "Alice"], ["002", "Bob"]])
  assert_eq(blanks, 1)
  assert_eq(duplicates, 1)
}

///|
test "quoted fields and CRLF input" {
  let data = "\u{feff}id,description\r\n001,\"a,b\"\r\n001,\"a,b\"\r\n002,\"one\r\ntwo \"\"words\"\"\"\r\n"
  assert_eq(
    clean_csv(data),
    Ok(
      "\"id\",\"description\"\r\n\"001\",\"a,b\"\r\n\"002\",\"one\r\ntwo \"\"words\"\"\"\r\n",
    ),
  )
}

///|
test "malformed CSV is rejected" {
  assert_eq(clean_csv("id,id\na,b"), Err("Empty or duplicate column name"))
  assert_eq(
    clean_csv("id,name\n001"),
    Err("Unexpected column count in record 2"),
  )
  assert_eq(clean_csv("id\n\"001"), Err("Unclosed quoted field"))
}

///|
test "merge reordered reports and reject a different schema" {
  let first = "id,region\n001,East\n002,West\n"
  let second = "region,id\nEast,001\nSouth,003\n"
  assert_eq(
    merge_csv([first, second]),
    Ok(
      "\"id\",\"region\"\r\n\"001\",\"East\"\r\n\"002\",\"West\"\r\n\"003\",\"South\"\r\n",
    ),
  )
  assert_eq(
    merge_csv([first, "id,cost\n003,12"]),
    Err("Input 2: Columns differ from the first input"),
  )
}

///|
test "an order ID cannot silently hide conflicting values" {
  let first = "order_id,amount\n0001,12.00\n"
  let identical = "amount,order_id\n12.00,0001\n"
  let changed = "amount,order_id\n13.00,0001\n"
  match merge_csv_with_report([first, identical], key="order_id") {
    Ok((_, report)) => assert_eq(report.duplicate_rows, 1)
    Err(reason) => fail(reason)
  }
  match merge_csv_with_report([first, changed], key="order_id") {
    Ok(_) => fail("Expected a conflict")
    Err(reason) =>
      assert_eq(reason, "Conflicting rows for key 0001 in Input 2: record 2")
  }
}
