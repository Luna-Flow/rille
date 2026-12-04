// The command contracts and limits the documentation states. Each row below
// is checked here against the parser (`parse_args`) or, where the parser
// leaves it to the command, against `run`; the documentation fact checker
// (scripts/doccheck) reads these two tables and checks every executable
// command example and every stated limit against them. A row is never only
// written down: the tests below fail when it does not hold.

///|
/// (command, condition, relation, flag). The condition and the flag are a
/// flag alone or a flag and its value; an empty condition always holds.
/// `requires`: an invocation meeting the condition must give the flag.
/// `forbids`: it must not.
let command_contracts : Array[(String, String, String, String)] = [
  ("scan", "--format summary", "requires", "--out"),
  ("inventory", "--package", "requires", "--format summary"),
  ("findings", "--with-evidence", "requires", "--format compact"),
  ("findings", "--group-by", "forbids", "--limit"),
  ("findings", "--group-by", "forbids", "--cursor"),
  ("findings", "--group-by", "forbids", "--with-evidence"),
  ("obligations", "", "requires", "--db"),
  ("obligations", "", "requires", "--id"),
  ("obligations", "", "requires", "--kind"),
  ("ledger validate", "", "requires", "--db"),
  ("ledger validate", "", "requires", "--ledger"),
]

///|
/// (command, flag, bound, value): `max` is the largest value (or count of
/// repetitions) the parser accepts, `default` the value it uses when the
/// flag is not given.
let command_limits : Array[(String, String, String, Int32)] = [
  ("inspect", "--id", "max", 32),
  ("inspect", "--max-nodes", "default", 80),
  ("findings", "--limit", "max", 1000),
  ("findings", "--limit", "default", 20),
  ("ledger query", "--limit", "max", 1000),
  ("ledger query", "--limit", "default", 20),
  ("coverage", "--limit", "default", 20),
]

///|
/// A command that meets every contract of its command: the base each test
/// changes one flag of.
fn contract_base(command : String, condition : String) -> Array[String] {
  match (command, condition) {
    ("scan", _) =>
      ["scan", "--module", "m", "--format", "summary", "--out", "o"]
    ("inventory", _) =>
      ["inventory", "--module", "m", "--package", "p", "--format", "summary"]
    ("findings", "--with-evidence") =>
      ["findings", "--db", "d", "--format", "compact", "--with-evidence"]
    ("findings", _) => ["findings", "--db", "d", "--group-by", "rule"]
    ("obligations", _) =>
      [
        "obligations", "--db", "d", "--id", "c", "--kind", "remove_repeated_condition",
      ]
    ("ledger validate", _) =>
      ["ledger", "validate", "--db", "d", "--ledger", "l"]
    _ => []
  }
}

///|
/// `args` without the flag (and its value, if it takes one).
fn contract_without(args : Array[String], flag : String) -> Array[String] {
  let words = flag.split(" ").map(w => w.to_owned()).to_array()
  let out : Array[String] = []
  let mut i = 0
  while i < args.length() {
    if args[i] == words[0] {
      // A flag with a value drops both words.
      i = i +
        (if i + 1 < args.length() && !args[i + 1].has_prefix("--") {
          2
        } else {
          1
        })
      continue
    }
    out.push(args[i])
    i = i + 1
  }
  out
}

///|
/// `args` with the flag added; a valueless flag is added alone.
fn contract_with(args : Array[String], flag : String) -> Array[String] {
  let out = args.copy()
  match flag {
    "--limit" => out.append(["--limit", "5"])
    "--cursor" => out.append(["--cursor", "c"])
    "--with-evidence" => out.push("--with-evidence")
    _ => out.append(flag.split(" ").map(w => w.to_owned()).to_array())
  }
  out
}

///|
/// The usage error a command gets, or "" when the parser and the command
/// accept its arguments as far as the contract is concerned. `ledger
/// validate` leaves `--ledger` to the command, so it is run; a later error
/// that is not a usage error (the dataset does not exist) means the
/// arguments were accepted.
fn contract_error(args : Array[String]) -> String {
  match parse_args(args[:]) {
    Err(message) => message
    Ok(_) =>
      if args[0] == "ledger" {
        try run(args[:]) catch {
          e => if e.exit_status() == 2 { e.message() } else { "" }
        } noraise {
          _ => ""
        }
      } else {
        ""
      }
  }
}

///|
test "every documented command contract holds in the parser" {
  for row in command_contracts {
    let (command, condition, relation, flag) = row
    let base = contract_base(command, condition)
    assert_true(base.length() > 0, msg="no base command for \{command}")
    let flag_name = flag.split(" ").next().unwrap().to_owned()
    match relation {
      "requires" => {
        // The base meets the contract; without the flag it is refused, and
        // the refusal names the flag.
        assert_eq(contract_error(base), "", msg=base.join(" "))
        let broken = contract_without(base, flag)
        let message = contract_error(broken)
        assert_true(
          message != "" && message.contains(flag_name),
          msg="\{broken.join(" ")}: \{message}",
        )
      }
      "forbids" => {
        assert_eq(contract_error(base), "", msg=base.join(" "))
        let broken = contract_with(base, flag)
        assert_true(contract_error(broken) != "", msg=broken.join(" "))
        // Without the condition the flag is not refused for its sake.
        let unconditioned = contract_with(
          contract_without(base, condition),
          flag,
        )
        assert_false(
          contract_error(unconditioned).contains(condition),
          msg=unconditioned.join(" "),
        )
      }
      _ => fail("unknown relation \{relation}")
    }
  }
}

///|
/// The command for a limit row, with `extra` arguments.
fn limit_command(command : String, extra : Array[String]) -> Array[String] {
  let head = match command {
    "inspect" => ["inspect", "--db", "d"]
    "findings" => ["findings", "--db", "d"]
    "ledger query" => ["ledger", "query", "--db", "d", "--ledger", "l"]
    "coverage" => ["coverage", "--db", "d"]
    _ => []
  }
  let out = head.copy()
  out.append(extra)
  if command == "inspect" && !extra.contains("--id") {
    out.append(["--id", "c"])
  }
  out
}

///|
/// The parsed value of a defaulted flag.
fn limit_default(command : String, flag : String) -> Int32? {
  match (parse_args(limit_command(command, [])[:]), flag) {
    (Ok(Inspect(max_nodes~, ..)), "--max-nodes") => Some(max_nodes)
    (Ok(Findings(limit~, ..)), "--limit") => Some(limit)
    (Ok(Ledger(limit~, ..)), "--limit") => Some(limit)
    (Ok(Coverage(limit~, ..)), "--limit") => Some(limit)
    _ => None
  }
}

///|
test "every documented limit and default holds in the parser" {
  for row in command_limits {
    let (command, flag, bound, value) = row
    match bound {
      "max" => {
        let at = (n : Int32) => {
          if flag == "--id" {
            let extra : Array[String] = []
            for i in 0..<n {
              extra.append(["--id", "c\{i}"])
            }
            limit_command(command, extra)
          } else {
            limit_command(command, [flag, n.to_string()])
          }
        }
        assert_true(parse_args(at(value)[:]) is Ok(_), msg="\{command} \{flag}")
        assert_true(
          parse_args(at(value + 1)[:]) is Err(_),
          msg="\{command} \{flag}",
        )
      }
      "default" =>
        assert_eq(limit_default(command, flag), Some(value), msg="\{command}")
      _ => fail("unknown bound \{bound}")
    }
  }
}
