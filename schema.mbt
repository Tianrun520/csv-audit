///|
priv enum FieldKind {
  TextField
  IntegerField
  DecimalField
  DateField
  BooleanField
  IdentifierField
}

///|
priv struct FieldRule {
  column : String
  kind : FieldKind
  required : Bool
  unique : Bool
  min_length : Int32?
  max_length : Int32?
}

///|
fn parse_field_kind(value : String) -> Result[FieldKind, String] {
  match value {
    "text" => Ok(TextField)
    "integer" => Ok(IntegerField)
    "decimal" => Ok(DecimalField)
    "date" => Ok(DateField)
    "boolean" => Ok(BooleanField)
    "identifier" => Ok(IdentifierField)
    _ => Err("Unknown field type: " + value)
  }
}

///|
fn parse_flag(value : String) -> Result[Bool, String] {
  match value {
    "true" => Ok(true)
    "false" => Ok(false)
    _ => Err("Expected true or false, got: " + value)
  }
}

///|
fn parse_length(value : String) -> Result[Int32?, String] {
  if value == "" {
    return Ok(None)
  }
  if !digits(value) {
    return Err("Expected a non-negative length: " + value)
  }
  let length = @string.parse_int(value) catch {
    _ => return Err("Length out of range: " + value)
  }
  Ok(Some(length))
}

///|
fn read_rules(source : String) -> Result[Array[FieldRule], String] {
  let records = match parse_csv(source) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let (header, pos) = match validate_header(records) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let expected = [
    "column", "type", "required", "unique", "min_length", "max_length",
  ]
  for field in expected {
    if !pos.contains(field) {
      return Err("Rule file missing column: " + field)
    }
  }
  if header.length() != expected.length() {
    return Err("Unexpected rule file column")
  }
  let rules = []
  let seen : Map[String, Bool] = Map([])
  for i = 1; i < records.length(); i = i + 1 {
    let row = records[i].map(s => s.trim().to_owned())
    if row.all(s => s == "") {
      continue
    }
    let context = "Rule record \{i+1}: "
    if row.length() != header.length() {
      return Err(context + "wrong column count")
    }
    let column = row[pos["column"]]
    if column.is_empty() || seen.contains(column) {
      return Err(context + "missing or duplicate column name")
    }
    seen[column] = true
    let kind = match parse_field_kind(row[pos["type"]]) {
      Ok(r) => r
      Err(e) => return Err(context + e)
    }
    let required = match parse_flag(row[pos["required"]]) {
      Ok(r) => r
      Err(e) => return Err(context + e)
    }
    let unique = match parse_flag(row[pos["unique"]]) {
      Ok(r) => r
      Err(e) => return Err(context + e)
    }
    let min_length = match parse_length(row[pos["min_length"]]) {
      Ok(r) => r
      Err(e) => return Err(context + e)
    }
    let max_length = match parse_length(row[pos["max_length"]]) {
      Ok(r) => r
      Err(e) => return Err(context + e)
    }
    if min_length is Some(low) && max_length is Some(high) && low > high {
      return Err(context + "min_length exceeds max_length")
    }
    rules.push({ column, kind, required, unique, min_length, max_length, })
  }
  if rules.is_empty() {
    return Err("No field rules supplied")
  }
  Ok(rules)
}

///|
fn conforms(value : String, kind : FieldKind) -> Bool {
  match kind {
    TextField => true
    IntegerField => number_kind(value) == "integer"
    DecimalField => {
      let t = number_kind(value)
      t == "integer" || t == "decimal"
    }
    DateField => civil_date(value)
    BooleanField => classify(value) == "boolean"
    IdentifierField => digits(value)
  }
}

///|
pub fn validate_csv(
  source : String,
  filename : String,
  schema : String,
) -> Result[AuditReport, String] {
  let rules = match read_rules(schema) {
    Ok(r) => r
    Err(e) => return Err("Rules: " + e)
  }
  let records = match parse_csv(source) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let (header, positions) = match validate_header(records) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let findings = []
  let active : Array[(FieldRule, Int32, Map[String, SourceLocation])] = []
  for rule in rules {
    match positions.get(rule.column) {
      None =>
        findings.push(
          finding(
            "missing_column",
            { file: filename, record: 1, },
            column=rule.column,
          ),
        )
      Some(index) => active.push((rule, index, Map([])))
    }
  }
  let mut checked = 0
  for i = 1; i < records.length(); i = i + 1 {
    let row = records[i]
    let loc = { file: filename, record: i + 1, }
    if row.all(s => s.trim().is_empty()) {
      findings.push(finding("blank_row", loc))
      continue
    }
    if row.length() != header.length() {
      findings.push(
        finding(
          "wrong_width",
          loc,
          value=row.length().to_string(),
          previous=header.length().to_string(),
        ),
      )
      continue
    }
    checked += 1
    for entry in active {
      let (rule, index, seen) = entry
      let column = rule.column
      let value = row[index].trim().to_owned()
      if value == "" {
        if rule.required {
          findings.push(finding("required", loc, column~))
        }
        continue
      }
      if !conforms(value, rule.kind) {
        findings.push(finding("invalid_type", loc, column~, value~))
      }
      let mut length = 0
      for _ in value {
        length += 1
      }
      if rule.min_length is Some(n) && length < n {
        findings.push(
          finding("too_short", loc, column~, value~, previous=n.to_string()),
        )
      }
      if rule.max_length is Some(n) && length > n {
        findings.push(
          finding("too_long", loc, column~, value~, previous=n.to_string()),
        )
      }
      if rule.unique {
        match seen.get(value) {
          Some(origin) =>
            findings.push(finding("not_unique", loc, column~, value~, origin~))
          None => seen[value] = loc
        }
      }
    }
  }
  Ok({
    files: 1,
    data_records: records.length() - 1,
    checked_records: checked,
    findings,
  })
}
