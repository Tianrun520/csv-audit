///|
extern "js" fn read_stdin() -> String =
  #| () => process.getBuiltinModule("node:fs").readFileSync(0, "utf8")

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
  match @lib.clean_csv(read_stdin()) {
    Ok(output) => write_stdout(output)
    Err(reason) => fail(reason)
  }
}
