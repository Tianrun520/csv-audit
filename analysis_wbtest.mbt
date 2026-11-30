///|
test "inspect preserves both locations across a reordered header" {
  let report = inspect_sources(
    [("west", "id,total\n001,4"), ("east", "total,id\n6,001\n7,\n6,001")],
    key="id",
  )
  assert_eq(report.checked_records, 4)
  assert_eq(report.findings.map(f => f.kind), [
    "key_conflict", "missing_key", "duplicate_row", "key_conflict",
  ])
  let first = report.findings[0]
  assert_eq(first.value, Some("6"))
  assert_eq(first.previous, Some("4"))
  assert_eq(first.location.file, "east")
  assert_eq(first.location.record, 2)
  assert_eq(first.column, Some("total"))
  guard first.origin is Some(origin) else { abort("missing origin") }
  assert_eq(origin.file, "west")
  assert_eq(origin.record, 2)
}

///|
test "inspect continues after unreadable schema and quoted syntax" {
  let report = inspect_sources([
    ("a", "id,n\n1,ok"),
    ("b", "id,d\n2,x"),
    ("c", "id\n\"oops"),
    ("d", "n,id\nvalue"),
  ])
  assert_eq(report.findings.map(f => f.kind), [
    "missing_column", "extra_column", "parse_error", "wrong_width",
  ])
  assert_eq(report.checked_records, 1)
}

///|
test "profile keeps identifiers and handles date boundaries" {
  assert_eq(civil_date("2000-02-29"), true)
  assert_eq(civil_date("1900-02-29"), false)
  assert_eq(civil_date("2024-04-31"), false)
  assert_eq(civil_date("0000-01-01"), false)
  guard profile_csv(
      "id,name,date\n001, 猫 ,2000-02-29\n002,,2001-01-01\n001,猫,2001-01-02",
    )
    is Ok(p) else {
    abort("profile failed")
  }
  assert_eq(p.columns[0].inferred_type, "identifier")
  assert_eq(p.columns[0].frequent[0].count, 2)
  assert_eq(p.columns[1].missing, 1)
  assert_eq(p.columns[1].padded_values, 1)
  assert_eq(p.columns[1].max_length, Some(1))
  assert_eq(p.columns[2].inferred_type, "date")
}

///|
test "compare separates schema drift from shared-field edits" {
  guard compare_csv(
      "id,n,old\na,1,x\nb,2,y\nc,3,z", "new,n,id\nx,3,c\ny,4,b\nz,5,d", "id",
    )
    is Ok(c) else {
    abort("diff failed")
  }
  assert_eq(c.added_columns, ["new"])
  assert_eq(c.removed_columns, ["old"])
  assert_eq(c.unchanged, 1)
  assert_eq(c.modified[0].key, "b")
  assert_eq(c.modified[0].changes[0].before, "2")
  assert_eq(c.modified[0].changes[0].after, "4")
  assert_eq(c.deleted[0].key, "a")
  assert_eq(c.inserted[0].key, "d")
  assert_true(compare_csv("id\na\na", "id\na", "id") is Err(_))
}

///|
test "validate reports required, uniqueness, date and identifier length" {
  let rules = "column,type,required,unique,min_length,max_length\nid,identifier,true,true,3,3\ndate,date,true,false,,"
  guard validate_csv(
      "id,date\n01,2001-02-29\n01,\n123,2024-02-29", "orders", rules,
    )
    is Ok(r) else {
    abort("validation failed")
  }
  assert_eq(r.findings.map(f => f.kind), [
    "too_short", "invalid_type", "too_short", "not_unique", "required",
  ])
  assert_eq(r.checked_records, 3)
  assert_true(validate_csv("id\na", "orders", "column,type\nid,fake") is Err(_))
}
