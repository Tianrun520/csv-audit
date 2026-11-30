///|
#derive(ToJson)
pub(all) struct SourceLocation {
  file : String
  record : Int32
}

///|
#derive(ToJson)
pub(all) struct Finding {
  kind : String
  location : SourceLocation
  column : String?
  value : String?
  previous : String?
  origin : SourceLocation?
}

///|
#derive(ToJson)
pub(all) struct AuditReport {
  files : Int32
  data_records : Int32
  checked_records : Int32
  findings : Array[Finding]
}

///|
priv struct LocatedRow {
  location : SourceLocation
  values : Array[String]
}

///|
fn finding(
  kind : String,
  location : SourceLocation,
  column? : String,
  value? : String,
  previous? : String,
  origin? : SourceLocation,
) -> Finding {
  { kind, location, column, value, previous, origin, }
}

///|
pub fn inspect_sources(
  inputs : Array[(String, String)],
  key? : String,
) -> AuditReport {
  let findings = []
  let first_rows : Map[Array[String], SourceLocation] = Map([])
  let identities : Map[String, LocatedRow] = Map([])
  let mut canonical : Array[String]? = None
  let mut data_records = 0
  let mut checked_records = 0
  for input in inputs {
    let (file, source) = input
    let head = { file, record: 1, }
    let records = match parse_csv(source) {
      Err(reason) => {
        findings.push(
          finding("parse_error", { file, record: 0, }, value=reason),
        )
        continue
      }
      Ok(rows) => rows
    }
    data_records += if records.is_empty() { 0 } else { records.length() - 1 }
    let (header, positions) = match validate_header(records) {
      Err(reason) => {
        findings.push(finding("invalid_header", head, value=reason))
        continue
      }
      Ok(result) => result
    }
    let columns = match canonical {
      Some(cols) => cols
      None => {
        canonical = Some(header)
        header
      }
    }
    let expected : Map[String, Bool] = Map([])
    let order = []
    let mut different = false
    for column in columns {
      expected[column] = true
      match positions.get(column) {
        Some(index) => order.push(index)
        None => {
          different = true
          findings.push(finding("missing_column", head, column~))
        }
      }
    }
    for column in header {
      if !expected.contains(column) {
        different = true
        findings.push(finding("extra_column", head, column~))
      }
    }
    if different {
      continue
    }
    if key is Some(column) && !positions.contains(column) {
      findings.push(finding("unknown_key_column", head, column~))
      continue
    }
    for i = 1; i < records.length(); i = i + 1 {
      let row = records[i]
      let loc = { file, record: i + 1, }
      if row.all(cell => cell.trim().is_empty()) {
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
      checked_records += 1
      let values = order.map(index => row[index].trim().to_owned())
      match first_rows.get(values) {
        Some(origin) => findings.push(finding("duplicate_row", loc, origin~))
        None => first_rows[values] = loc
      }
      if key is Some(column) && positions.get(column) is Some(index) {
        let id = row[index].trim().to_owned()
        if id == "" {
          findings.push(finding("missing_key", loc, column~))
          continue
        }
        match identities.get(id) {
          None => identities[id] = { location: loc, values, }
          Some(prior) =>
            for pos, value in values {
              if value != prior.values[pos] {
                findings.push(
                  finding(
                    "key_conflict",
                    loc,
                    column=columns[pos],
                    value~,
                    previous=prior.values[pos],
                    origin=prior.location,
                  ),
                )
              }
            }
        }
      }
    }
  }
  { files: inputs.length(), data_records, checked_records, findings, }
}
