///|
// oracle: A (items and texts read by hand from the literal source)
test "items of a file" {
  let text =
    #|// 𝔸 before the code: one code point, two UTF-16 units
    #|using @num { half, type Num as N }
    #|struct Box { v : @num.Num; w : Array[Int] }
    #|fn Box::get(self : Box, k~ : Int) -> @num.Num { if k > 0 { self.v } else { self.v } }
    #|impl Show for Box with output(self, logger) { () }
    #|extern "c" fn stub() -> Unit = "stub"
  let parsed = @syntax.parse({ path: "a.mbt", text, })
  assert_eq(parsed.diagnostics.length(), 0)
  let lines = parsed.items.map(item => {
    match item {
      Function(def) => {
        let owner = match def.owner {
          Free => "free"
          Inherent(t) => "inherent \{t.name}"
          TraitImpl(t) => "impl \{t.name}"
        }
        let params = def.params
          .map(p => {
            match p.written_type {
              Some(t) => "\{p.name}:\{t.package_alias.unwrap_or("")}.\{t.name}"
              None => p.name
            }
          })
          .join(",")
        let body = match def.body {
          Code(If(cond_text~, span~, ..)) =>
            "if `\{cond_text}` at \{span.start_text()}"
          Code(_) => "code"
          Extern => "extern"
        }
        "fn \{def.name} (\{owner}) [\{params}] \{body}"
      }
      Record(name~, fields~) =>
        "record \{name} \{fields.map(f => "\{f.0}:\{f.1.name}").join(",")}"
      UsingValue(package_alias~, local_name~, name~) =>
        "using value @\{package_alias}.\{name} as \{local_name}"
      UsingType(package_alias~, local_name~, name~) =>
        "using type @\{package_alias}.\{name} as \{local_name}"
    }
  })
  inspect(
    lines.join("\n"),
    content=(
      #|using value @num.half as half
      #|using type @num.Num as N
      #|record Box v:Num,w:Array
      #|fn get (inherent Box) [self:.Box,k:.Int] if `k > 0` at a.mbt:4:49
      #|fn output (impl Box) [self:.Box,logger] code
      #|fn stub (free) [] extern
    ),
  )
}

///|
// oracle: A (receiver paths and callee texts read by hand)
test "calls and receivers" {
  let text = "fn f(a : A) -> Unit { a.lo_.is_zero(); (a).m(1); @p.g(2); T::h(3) }\n"
  let parsed = @syntax.parse({ path: "a.mbt", text, })
  guard parsed.items is [Function({ body: Code(Steps(steps)), .. })] else {
    fail("no body")
  }
  let shown = steps.map(step => {
    match step {
      Call(callee~, callee_text~, args~, ..) => {
        let what = match callee {
          Name(n) => "name \{n}"
          Qualified(package_alias~, name~) =>
            "qualified @\{package_alias}.\{name}"
          TypeMethod(t, method_name~) => "type method \{t.name}::\{method_name}"
          Method(receiver_path~, method_name~, ..) =>
            "method \{method_name} on [\{receiver_path.join(".")}]"
          Value(_) => "value"
        }
        "\{callee_text}: \{what} (\{args.map(a => a.text).join(", ")})"
      }
      _ => "other"
    }
  })
  inspect(
    shown.join("\n"),
    content=(
      #|a.lo_.is_zero: method is_zero on [a.lo_] ()
      #|(a).m: method m on [a] (1)
      #|@p.g: qualified @p.g (2)
      #|T::h: type method T::h (3)
    ),
  )
}
