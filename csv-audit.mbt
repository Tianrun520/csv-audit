// Main package file for your library code.
// Put public APIs and shared helpers here.
// Keep blocks small and focused for easy refactors.

///|
/// Normalize already parsed data rows, dropping blanks and exact duplicates.
pub fn clean_rows(
  rows : Array[Array[String]],
) -> (Array[Array[String]], Int32, Int32) {
  let cleaned = []
  let seen : Map[Array[String], Bool] = Map([])
  let mut blanks = 0
  let mut duplicates = 0
  for row in rows {
    let normalized = row.map(cell => cell.trim().to_owned())
    if normalized.all(cell => cell == "") {
      blanks += 1
    } else if seen.contains(normalized) {
      duplicates += 1
    } else {
      seen[normalized] = true
      cleaned.push(normalized)
    }
  }
  (cleaned, blanks, duplicates)
}
