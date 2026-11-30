///|
#derive(ToJson)
pub(all) struct ValueChange {
  column : String
  before : String
  after : String
}

///|
#derive(ToJson)
pub(all) struct RecordChange {
  key : String
  before_record : Int32?
  after_record : Int32?
  changes : Array[ValueChange]
}

///|
#derive(ToJson)
pub(all) struct Comparison {
  key_column : String
  shared_columns : Array[String]
  added_columns : Array[String]
  removed_columns : Array[String]
  inserted : Array[RecordChange]
  deleted : Array[RecordChange]
  modified : Array[RecordChange]
  unchanged : Int32
}

///|
priv struct SnapshotRow {
  record : Int32
  values : Array[String]
}

///|
priv struct Snapshot {
  columns : Array[String]
  positions : Map[String, Int32]
  keys : Array[String]
  rows : Map[String, SnapshotRow]
}

///|
fn snapshot(source : String, key : String) -> Result[Snapshot, String] {
  let records = match parse_csv(source) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let (columns, positions) = match validate_header(records) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  guard positions.get(key) is Some(pos) else {
    return Err("Unknown key column: " + key)
  }
  let keys = []
  let rows : Map[String, SnapshotRow] = Map([])
  for i = 1; i < records.length(); i = i + 1 {
    let row = records[i]
    if row.all(cell => cell.trim().is_empty()) {
      continue
    }
    let record = i + 1
    if row.length() != columns.length() {
      return Err("Unexpected column count in record \{record}")
    }
    let values = row.map(cell => cell.trim().to_owned())
    let identity = values[pos]
    if identity.is_empty() {
      return Err("Missing key in record \{record}")
    }
    if rows.get(identity) is Some(prior) {
      return Err(
        "Duplicate key " +
        identity +
        " in records \{prior.record} and \{record}",
      )
    }
    keys.push(identity)
    rows[identity] = { record, values, }
  }
  Ok({ columns, positions, keys, rows, })
}

///|
pub fn compare_csv(
  before : String,
  after : String,
  key : String,
) -> Result[Comparison, String] {
  let left = match snapshot(before, key) {
    Ok(s) => s
    Err(e) => return Err("Before: " + e)
  }
  let right = match snapshot(after, key) {
    Ok(s) => s
    Err(e) => return Err("After: " + e)
  }
  let added_columns = []
  let removed_columns = []
  let shared_columns = []
  let alignment = []
  for i, column in left.columns {
    match right.positions.get(column) {
      Some(j) => {
        shared_columns.push(column)
        alignment.push((column, i, j))
      }
      None => removed_columns.push(column)
    }
  }
  for column in right.columns {
    if !left.positions.contains(column) {
      added_columns.push(column)
    }
  }
  let inserted = []
  let deleted = []
  let modified = []
  let mut unchanged = 0
  for id in left.keys {
    let original = left.rows[id]
    match right.rows.get(id) {
      None =>
        deleted.push({
          key: id,
          before_record: Some(original.record),
          after_record: None,
          changes: [],
        })
      Some(current) => {
        let changes = []
        for entry in alignment {
          let (column, i, j) = entry
          let before = original.values[i]
          let after = current.values[j]
          if before != after {
            changes.push({ column, before, after, })
          }
        }
        if changes.is_empty() {
          unchanged += 1
        } else {
          modified.push({
            key: id,
            before_record: Some(original.record),
            after_record: Some(current.record),
            changes,
          })
        }
      }
    }
  }
  for id in right.keys {
    if !left.rows.contains(id) {
      inserted.push({
        key: id,
        before_record: None,
        after_record: Some(right.rows[id].record),
        changes: [],
      })
    }
  }
  Ok({
    key_column: key,
    shared_columns,
    added_columns,
    removed_columns,
    inserted,
    deleted,
    modified,
    unchanged,
  })
}
