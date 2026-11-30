///|
extern "js" fn read_stdin() -> String =
  #| () => process.getBuiltinModule("node:fs").readFileSync(0, "utf8")

///|
extern "js" fn file_count() -> Int32 =
  #| () => process.argv.length - 2

///|
extern "js" fn report_requested() -> Bool =
  #| () => process.argv[2] === "--report"

///|
extern "js" fn help_requested() -> Bool =
  #| () => process.argv.length === 3 && ["--help", "-h"].includes(process.argv[2])

///|
extern "js" fn option_like(index : Int32) -> Bool =
  #| index => process.argv[index + 2].startsWith("-")

///|
extern "js" fn input_path(index : Int32) -> String =
  #| index => process.argv[index + 2]

///|
extern "js" fn key_at(index : Int32) -> String? =
  #| index => {
  #|   const value = process.argv[index + 2];
  #|   return value?.startsWith("--key=") ? value.slice(6) : undefined;
  #| }

///|
#borrow(message)
extern "js" fn write_report(message : String) -> Unit =
  #| message => { process.stderr.write(message + "\n"); }

///|
extern "js" fn read_input(index : Int32) -> String? =
  #| index => {
  #|   try {
  #|     return process.getBuiltinModule("node:fs").readFileSync(process.argv[index + 2], "utf8");
  #|   } catch {
  #|     return undefined;
  #|   }
  #| }

///|
#borrow(data)
extern "js" fn write_stdout(data : String) -> Unit =
  #| data => { process.stdout.write(data); }

///|
#borrow(message)
extern "js" fn fail(message : String) -> Unit =
  #| message => {
  #|   process.stderr.write(message + "\n");
  #|   process.exitCode = 1;
  #| }

///|
fn main {
  if help_requested() {
    write_stdout(
      "Usage: csv-audit [--report] [--key=COLUMN] [FILE ...]\nWith no files, reads CSV from standard input.\n--report writes JSON statistics to standard error.\n--key checks for conflicting rows with the same column value.\nFor filenames starting with a dash, use a relative or absolute path.\n",
    )
    return
  }
  let sources = []
  let count = file_count()
  let report = report_requested()
  let after_report = if report { 1 } else { 0 }
  let key = key_at(after_report)
  let first = if key is Some(_) { after_report + 1 } else { after_report }
  if key is Some("") {
    fail("--key requires a column name")
    return
  }
  for index = first; index < count; index = index + 1 {
    if option_like(index) {
      fail("Unexpected option. Run with --help to see usage.")
      return
    }
  }
  if count == first {
    sources.push(read_stdin())
  }
  for index = first; index < count; index = index + 1 {
    guard read_input(index) is Some(source) else {
      fail("Cannot read input file \{index - first + 1}: \{input_path(index)}")
      return
    }
    sources.push(source)
  }
  match @lib.merge_csv_with_report(sources, key?) {
    Ok((output, statistics)) => {
      write_stdout(output)
      if report {
        write_report(@json.ToJson::to_json(statistics).stringify())
      }
    }
    Err(reason) => fail(reason)
  }
}
