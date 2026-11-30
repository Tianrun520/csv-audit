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
  merge_csv([source])
}

///|
fn validate_header(
  records : Array[Array[String]],
) -> Result[(Array[String], Map[String, Int32]), String] {
  guard records.get(0) is Some(header) else { return Err("Missing CSV header") }
  let normalized_header = header.map(cell => cell.trim().to_owned())
  let seen : Map[String, Int32] = Map([])
  for index, column in normalized_header {
    if column == "" || seen.contains(column) {
      return Err("Empty or duplicate column name")
    }
    seen[column] = index
  }
  Ok((normalized_header, seen))
}

///|
/// Merge CSVs with matching headers in the column order of the first input.
pub fn merge_csv(sources : Array[String]) -> Result[String, String] {
  merge_csv_with_report(sources).map(result => result.0)
}

///|
#derive(ToJson)
pub(all) struct MergeReport {
  inputs : Int32
  source_rows : Int32
  blank_rows : Int32
  duplicate_rows : Int32
  output_rows : Int32
}

///|
pub fn merge_csv_with_report(
  sources : Array[String],
  key? : String,
) -> Result[(String, MergeReport), String] {
  if sources.is_empty() {
    return Err("No CSV input")
  }
  let mut header = []
  let rows = []
  let keyed_rows : Map[String, Array[String]] = Map([])
  let mut key_position = None
  let mut source_rows = 0
  let mut blank_rows = 0
  for source_index, source in sources {
    let context = if sources.length() == 1 {
      ""
    } else {
      "Input \{source_index + 1}: "
    }
    let records = match parse_csv(source) {
      Ok(value) => value
      Err(reason) => return Err(context + reason)
    }
    let (columns, positions) = match validate_header(records) {
      Ok(value) => value
      Err(reason) => return Err(context + reason)
    }
    if source_index == 0 {
      header = columns
      if key is Some(column) {
        guard positions.get(column) is Some(position) else {
          return Err("Unknown key column: " + column)
        }
        key_position = Some(position)
      }
    }
    if columns.length() != header.length() {
      return Err(context + "Columns differ from the first input")
    }
    let order = []
    for column in header {
      guard positions.get(column) is Some(index) else {
        return Err(context + "Columns differ from the first input")
      }
      order.push(index)
    }
    for index = 1; index < records.length(); index = index + 1 {
      let row = records[index]
      source_rows += 1
      if row.all(cell => cell.trim().is_empty()) {
        blank_rows += 1
        continue
      }
      if row.length() != header.length() {
        return Err(context + "Unexpected column count in record \{index + 1}")
      }
      let normalized = order.map(position => row[position].trim().to_owned())
      if key_position is Some(position) {
        let identity = normalized[position]
        let location = context + "record \{index + 1}"
        if identity == "" {
          return Err("Missing key in " + location)
        }
        if keyed_rows.get(identity) is Some(previous) && previous != normalized {
          return Err("Conflicting rows for key " + identity + " in " + location)
        }
        keyed_rows[identity] = normalized
      }
      rows.push(normalized)
    }
  }
  let (cleaned, _, duplicate_rows) = clean_rows(rows)
  let output = [header]
  output.append(cleaned)
  Ok(
    (
      encode_csv(output),
      {
        inputs: sources.length(),
        source_rows,
        blank_rows,
        duplicate_rows,
        output_rows: cleaned.length(),
      },
    ),
  )
}
