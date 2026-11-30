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
