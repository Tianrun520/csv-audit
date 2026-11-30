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
  let sources = []
  let count = file_count()
  let report = report_requested()
  let after_report = if report { 1 } else { 0 }
  let key = key_at(after_report)
  let first = if key is Some(_) { after_report + 1 } else { after_report }
  if count == first {
    sources.push(read_stdin())
  }
  for index = first; index < count; index = index + 1 {
    guard read_input(index) is Some(source) else {
      fail("Cannot read input file \{index - first + 1}")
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
