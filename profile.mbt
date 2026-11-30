///|
#derive(ToJson)
pub(all) struct Frequency {
  value : String
  count : Int32
}

///|
#derive(ToJson)
pub(all) struct ColumnProfile {
  name : String
  present : Int32
  missing : Int32
  distinct : Int32
  singleton_values : Int32
  leading_zero_values : Int32
  padded_values : Int32
  inferred_type : String
  min_length : Int32?
  max_length : Int32?
  frequent : Array[Frequency]
}

///|
#derive(ToJson)
pub(all) struct DatasetProfile {
  records : Int32
  blank_records : Int32
  columns : Array[ColumnProfile]
}

///|
fn ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn digits(text : String) -> Bool {
  if text.is_empty() {
    return false
  }
  for c in text {
    if !ascii_digit(c) {
      return false
    }
  }
  true
}

///|
fn leap_year(y : Int32) -> Bool {
  y % 400 == 0 || (y % 4 == 0 && y % 100 != 0)
}

///|
fn civil_date(value : String) -> Bool {
  let parts = value.split("-").map(s => s.to_owned()).collect()
  guard parts.length() == 3 else { return false }
  let year = parts[0]
  let month = parts[1]
  let day = parts[2]
  if year.length() != 4 || month.length() != 2 || day.length() != 2 {
    return false
  }
  if !digits(year) || !digits(month) || !digits(day) {
    return false
  }
  let y = @string.parse_int(year) catch { _ => return false }
  let m = @string.parse_int(month) catch { _ => return false }
  let d = @string.parse_int(day) catch { _ => return false }
  let limit = match m {
    2 => if leap_year(y) { 29 } else { 28 }
    4 | 6 | 9 | 11 => 30
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    _ => return false
  }
  y >= 1 && d >= 1 && d <= limit
}

///|
fn number_kind(value : String) -> String {
  let mut first = true
  let mut point = false
  let mut whole = 0
  let mut fraction = 0
  let mut zero = false
  for c in value {
    if first {
      first = false
      if c == '-' || c == '+' {
        continue
      }
    }
    if c == '.' {
      if point || whole == 0 {
        return "text"
      }
      point = true
    } else if ascii_digit(c) {
      if point {
        fraction += 1
      } else {
        if whole == 0 {
          zero = c == '0'
        }
        whole += 1
      }
    } else {
      return "text"
    }
  }
  if whole == 0 || (point && fraction == 0) {
    return "text"
  }
  if zero && whole > 1 {
    return "identifier"
  }
  if point {
    "decimal"
  } else {
    "integer"
  }
}

///|
fn classify(value : String) -> String {
  match value {
    "true" | "false" | "TRUE" | "FALSE" => "boolean"
    _ => if civil_date(value) { "date" } else { number_kind(value) }
  }
}

///|
fn common_type(left : String, right : String) -> String {
  if left == "empty" || left == right {
    return right
  }
  match (left, right) {
    ("integer", "decimal") | ("decimal", "integer") => "decimal"
    ("integer", "identifier") | ("identifier", "integer") => "identifier"
    _ => "mixed"
  }
}

///|
fn profile_column(
  name : String,
  index : Int32,
  rows : Array[Array[String]],
) -> ColumnProfile {
  let counts : Map[String, Int32] = Map([])
  let mut missing = 0
  let mut padded_values = 0
  let mut leading_zero_values = 0
  let mut inferred_type = "empty"
  let mut min_length = None
  let mut max_length = None
  for row in rows {
    let raw = row[index]
    let value = raw.trim().to_owned()
    if value != raw {
      padded_values += 1
    }
    if value.is_empty() {
      missing += 1
      continue
    }
    let kind = classify(value)
    if kind == "identifier" {
      leading_zero_values += 1
    }
    inferred_type = common_type(inferred_type, kind)
    let mut length = 0
    for _ in value {
      length += 1
    }
    if min_length is None || (min_length is Some(n) && length < n) {
      min_length = Some(length)
    }
    if max_length is None || (max_length is Some(n) && length > n) {
      max_length = Some(length)
    }
    counts[value] = counts.get(value).unwrap_or(0) + 1
  }
  let ranked : Array[Frequency] = []
  let mut singleton_values = 0
  for value, count in counts {
    ranked.push({ value, count, })
    if count == 1 {
      singleton_values += 1
    }
  }
  ranked.sort_by((a, b) => {
    if a.count == b.count {
      a.value.compare(b.value)
    } else {
      b.count.compare(a.count)
    }
  })
  let frequent = []
  for i, item in ranked {
    if i >= 5 {
      break
    }
    frequent.push(item)
  }
  {
    name,
    present: rows.length() - missing,
    missing,
    distinct: counts.length(),
    singleton_values,
    leading_zero_values,
    padded_values,
    inferred_type,
    min_length,
    max_length,
    frequent,
  }
}

///|
pub fn profile_csv(source : String) -> Result[DatasetProfile, String] {
  let records = match parse_csv(source) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let (columns, _) = match validate_header(records) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let valid = []
  let mut blank_records = 0
  for i = 1; i < records.length(); i = i + 1 {
    let row = records[i]
    if row.all(s => s.trim().is_empty()) {
      blank_records += 1
    } else if row.length() != columns.length() {
      return Err("Unexpected column count in record \{i+1}")
    } else {
      valid.push(row)
    }
  }
  let profiles = columns.mapi((i, name) => profile_column(name, i, valid))
  Ok({ records: valid.length(), blank_records, columns: profiles, })
}
