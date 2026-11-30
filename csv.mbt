///|
priv enum CsvState {
  FieldStart
  Unquoted
  Quoted
  ClosedQuote
}

///|
pub fn parse_csv(source : String) -> Result[Array[Array[String]], String] {
  let records = []
  let mut row = []
  let mut field = StringBuilder()
  let mut state = FieldStart
  let mut previous_cr = false
  let mut first = true
  for ch in source {
    if first {
      first = false
      if ch == '\u{feff}' {
        continue
      }
    }
    if previous_cr {
      previous_cr = false
      if ch == '\n' {
        continue
      }
    }
    if state is Quoted {
      if ch == '"' {
        state = ClosedQuote
      } else {
        field.write_char(ch)
      }
      continue
    }
    match ch {
      '"' =>
        match state {
          FieldStart => state = Quoted
          ClosedQuote => {
            field.write_char('"')
            state = Quoted
          }
          _ => return Err("Unexpected quote in an unquoted field")
        }
      ',' | '\n' | '\r' => {
        row.push(field.to_string())
        field = StringBuilder()
        state = FieldStart
        if ch != ',' {
          records.push(row)
          row = []
          previous_cr = ch == '\r'
        }
      }
      _ => {
        if state is ClosedQuote {
          return Err("Expected a delimiter after a closing quote")
        }
        field.write_char(ch)
        state = Unquoted
      }
    }
  }
  if state is Quoted {
    return Err("Unclosed quoted field")
  }
  if !(state is FieldStart) || !row.is_empty() {
    row.push(field.to_string())
    records.push(row)
  }
  Ok(records)
}

///|
fn quote_cell(cell : String) -> String {
  let out = StringBuilder()
  out.write_char('"')
  for ch in cell {
    if ch == '"' {
      out.write_char('"')
    }
    out.write_char(ch)
  }
  out.write_char('"')
  out.to_string()
}

///|
pub fn encode_csv(records : Array[Array[String]]) -> String {
  let out = StringBuilder()
  for row in records {
    out.write_string(row.map(quote_cell).join(","))
    out.write_string("\r\n")
  }
  out.to_string()
}

///|
pub fn clean_csv(source : String) -> Result[String, String] {
  let records = match parse_csv(source) {
    Ok(value) => value
    Err(reason) => return Err(reason)
  }
  guard records.get(0) is Some(header) else { return Err("Missing CSV header") }
  let normalized_header = header.map(cell => cell.trim().to_owned())
  let seen : Map[String, Bool] = Map([])
  for column in normalized_header {
    if column == "" || seen.contains(column) {
      return Err("Empty or duplicate column name")
    }
    seen[column] = true
  }
  let rows = []
  for index = 1; index < records.length(); index = index + 1 {
    let row = records[index]
    if !row.all(cell => cell.trim().is_empty()) &&
      row.length() != header.length() {
      return Err("Unexpected column count in record \{index + 1}")
    }
    rows.push(row)
  }
  let (cleaned, _, _) = clean_rows(rows)
  let output = [normalized_header]
  output.append(cleaned)
  Ok(encode_csv(output))
}
