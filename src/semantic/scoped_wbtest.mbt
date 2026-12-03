// R2-1 scoped Boolean evidence. The oracle here is independent of the reason
// engine: a native evaluator over plain `Bool` values, enumerating every
// assignment of the function's Bool parameters, and native closures written
// from the source text.

///|
/// Evaluates a formula with plain Bool operations. Independent of
/// `@reason.eval_reference`: only the variable names are shared.
fn oracle_eval(formula : @reason.Formula, values : Map[String, Bool]) -> Bool {
  match formula {
    True => true
    False => false
    Atom(v) => values.get(v.name).unwrap()
    Not(inner) => !oracle_eval(inner, values)
    And(a, b) => oracle_eval(a, values) && oracle_eval(b, values)
    Or(a, b) => oracle_eval(a, values) || oracle_eval(b, values)
  }
}

///|
/// Every assignment of `names`, as maps from variable name to value.
fn oracle_assignments(names : Array[String]) -> Array[Map[String, Bool]] {
  let out : Array[Map[String, Bool]] = []
  let n = names.length()
  for bits in 0..<(1 << n) {
    let m : Map[String, Bool] = Map([])
    for i in 0..<n {
      m[names[i]] = ((bits >> i) & 1) == 1
    }
    out.push(m)
  }
  out
}

///|
/// The analyzer's formula for `condition` agrees with `expected` on every
/// assignment of the model's domain. `expected` reads the values by the
/// source names in the order of `params`.
fn oracle_agrees(
  model : SemanticModel,
  condition : ConditionFact,
  expected : (Array[Bool]) -> Bool,
) -> Bool raise {
  let formula = match condition.formula() {
    Some(formula) => formula
    None => fail("the condition has no formula")
  }
  let names = model
    .bool_domain()
    .map(b => b.name() + "#" + b.id().binder_ordinal.to_string())
  for values in oracle_assignments(names) {
    let args = names.map(name => values.get(name).unwrap())
    if oracle_eval(formula, values) != expected(args) {
      return false
    }
  }
  true
}

///|
// oracle: A
test "truth tables: repeated a && b, an alias of it, and shadowed aliases" {
  let source =
    #|fn f(a : Bool, b : Bool, c : Bool) -> Int {
    #|  if a && b { return 1 }
    #|  let q = a && b
    #|  if q { return 2 }
    #|  if c {
    #|    let q = a
    #|    if q { return 3 }
    #|  }
    #|  if !c {
    #|    let q = b
    #|    if q { return 4 }
    #|  }
    #|  if q || c { return 5 }
    #|  0
    #|}
  let model = model_of(source, "f")
  let conditions = model.conditions()
  assert_eq(conditions.length(), 7)
  assert_true(oracle_agrees(model, conditions[0], v => v[0] && v[1]))
  assert_true(oracle_agrees(model, conditions[1], v => v[0] && v[1]))
  // The shadowed `q` inside each branch is its own binding.
  assert_true(oracle_agrees(model, conditions[3], v => v[0]))
  assert_true(oracle_agrees(model, conditions[5], v => v[1]))
  // The outer `q` is visible again after the branches: the inner aliases did
  // not escape their scope.
  assert_true(oracle_agrees(model, conditions[6], v => (v[0] && v[1]) || v[2]))
  // Independent negative control: the two shadowed aliases are different
  // formulas, which plain enumeration confirms.
  assert_false(oracle_agrees(model, conditions[3], v => v[1]))
}

///|
// oracle: A
test "truth tables: a literal alias in a function with no parameters" {
  let source =
    #|fn f() -> Int {
    #|  let q = true
    #|  if q { return 1 }
    #|  let r = !q
    #|  if r { return 2 }
    #|  0
    #|}
  let model = model_of(source, "f")
  assert_eq(model.bool_domain().length(), 0)
  let conditions = model.conditions()
  assert_true(oracle_agrees(model, conditions[0], _ => true))
  assert_true(oracle_agrees(model, conditions[1], _ => false))
  // The one-valuation domain decides the path facts too: `r` is false on the
  // only valuation, so after `if q { return }` nothing is known (the return
  // makes the join unavailable), and the decisions stay unknown.
  let (unsat, _, _) = conditions[0].local_path_decisions(model.domain_model())
  assert_eq(unsat.text(), "refuted")
}

///|
// oracle: B
test "an alias expansion is charged its full size against the node budget" {
  // `q` is 64 atoms joined by `&&`: 127 nodes.
  let mut q = "a"
  for _ in 1..<64 {
    q = q + " && a"
  }
  // `!(q && q)`: 1 + 1 + 127 + 127 = 256 nodes, exactly the budget.
  let fits = "fn f(a : Bool) -> Int {\n  let q = " +
    q +
    "\n  if !(q && q) { return 1 }\n  0\n}\n"
  let model = model_of(fits, "f")
  assert_true(model.conditions()[0].formula() is Some(_))
  // `q && q && a`: 1 + 1 + 127 + 127 + 1 = 257 nodes, one over.
  let over = "fn g(a : Bool) -> Int {\n  let q = " +
    q +
    "\n  if q && q && a { return 1 }\n  0\n}\n"
  let refused = model_of(over, "g").conditions()[0]
  assert_true(refused.formula() is None)
  assert_true(refused.unsupported().join("; ").contains("exceeds"))
}

///|
// oracle: A
test "mutable, annotated, captured, opaque and arithmetic locals are not aliases" {
  let source =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  let mut m = a
    #|  m = b
    #|  if m { return 1 }
    #|  let t : Bool = a
    #|  if t { return 2 }
    #|  let o = opaque(a)
    #|  if o { return 3 }
    #|  let n = 1 + 2
    #|  if n > 0 { return 4 }
    #|  0
    #|}
  let model = model_of(source, "f")
  let conditions = model.conditions()
  assert_eq(conditions.length(), 4)
  for condition in conditions {
    assert_true(condition.formula() is None)
    assert_true(condition.unsupported().length() > 0)
  }
  let captured =
    #|fn g(a : Bool) -> Int {
    #|  let q = a
    #|  let k = fn() { q }
    #|  if q { return 1 }
    #|  0
    #|}
  let closure = model_of(captured, "g")
  assert_true(closure.conditions()[0].formula() is None)
}

///|
// oracle: A
test "a parameter whose type is not the builtin Bool is outside the domain" {
  let source =
    #|fn f(a : MyBool, b : @other.Bool) -> Int {
    #|  if a { return 1 }
    #|  if b { return 2 }
    #|  0
    #|}
  let model = model_of(source, "f")
  assert_eq(model.bool_domain().length(), 0)
  for condition in model.conditions() {
    assert_true(condition.formula() is None)
  }
}

///|
// oracle: A
test "loop condition, body, update and exit carry no path facts or aliases" {
  let source =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  let q = a
    #|  for i = 0; q && i < 3; i = i + 1 {
    #|    if b { return 1 }
    #|  } nobreak {
    #|    if a { return 2 }
    #|  }
    #|  while b {
    #|    if q { return 3 }
    #|  }
    #|  if q { return 4 }
    #|  0
    #|}
  let model = model_of(source, "f")
  let domain = model.domain_model()
  // for-condition, `if b`, nobreak `if a`, while-condition, `if q` in the
  // while body, and `if q` after both loops.
  assert_eq(model.conditions().length(), 6)
  for condition in model.conditions() {
    // No condition in or after a loop has a path premise in this milestone.
    assert_true(condition.path_formula_text() is None)
    assert_eq(condition.path_provenance().length(), 0)
    let (unsat, positive, negative) = condition.local_path_decisions(domain)
    assert_eq(unsat.text(), "unknown")
    assert_eq(positive.text(), "unknown")
    assert_eq(negative.text(), "unknown")
  }
  // The alias does not survive the loops either.
  let last = model.conditions()[model.conditions().length() - 1]
  assert_true(last.formula() is None)
}

///|
// oracle: A
test "a guard records its own identity, not one of a nested condition" {
  let source =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  guard (if b { true } else { false }) else { return 0 }
    #|  if a { return 1 }
    #|  0
    #|}
  let model = model_of(source, "f")
  let conditions = model.conditions()
  assert_eq(conditions.length(), 3)
  // 0 is the guard, 1 the `if b` nested in its condition, 2 the `if a`.
  assert_eq(conditions[0].text().contains("if b"), true)
  let path = conditions[2].path()
  assert_eq(path.length(), 1)
  assert_eq(path[0].condition(), 0)
  assert_true(path[0].positive())
}

///|
// oracle: A
test "a terminating guard narrows the rest; an unproven else does not" {
  let terminating =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  guard a else { return 0 }
    #|  if a || b { return 1 }
    #|  0
    #|}
  let model = model_of(terminating, "f")
  let after = model.conditions()[1]
  assert_eq(after.path_formula_text(), Some("(true && a#0)"))
  let (unsat, positive, negative) = after.local_path_decisions(
    model.domain_model(),
  )
  assert_eq(unsat.text(), "refuted")
  assert_eq(positive.text(), "proven")
  assert_eq(negative.text(), "refuted")
  // The else block falls through to a value, not to a return the analyzer can
  // see; the rest is not narrowed.
  let unproven =
    #|fn g(a : Bool, b : Bool) -> Int {
    #|  guard a else { log(0); 0 }
    #|  if a || b { return 1 }
    #|  0
    #|}
  let other = model_of(unproven, "g")
  let rest = other.conditions()[1]
  assert_true(rest.path_formula_text() is None)
  let (unsat, positive, _) = rest.local_path_decisions(other.domain_model())
  assert_eq(unsat.text(), "unknown")
  assert_eq(positive.text(), "unknown")
}

///|
// oracle: A
test "a join with an unknown incoming path is unknown, a known one is the disjunction" {
  let source =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  let mut n = 0
    #|  if a { n = 1 } else { n = 2 }
    #|  if b { n = 3 }
    #|  if a { touch(n) }
    #|  if b { return n }
    #|  0
    #|}
  let model = model_of(source, "f")
  let conditions = model.conditions()
  // After `if a {..} else {..}` the path is `(a) || (!a)`: known, satisfiable.
  match conditions[1].path_formula_text() {
    Some(text) => assert_true(text.contains("||"))
    None => fail("expected a known joined path")
  }
  assert_true(conditions[1].path_provenance().contains("join("))
  // After a branch that calls an unknown function the path is unavailable.
  assert_true(conditions[3].path_formula_text() is None)
  let (unsat, _, _) = conditions[3].local_path_decisions(model.domain_model())
  assert_eq(unsat.text(), "unknown")
}

///|
// oracle: A
test "path decisions under another model or without a model are unknown" {
  let source =
    #|fn f(a : Bool) -> Int {
    #|  if a {
    #|    if a { return 1 }
    #|  }
    #|  0
    #|}
  let model = model_of(source, "f")
  let other = model_of(
    (
      #|fn g(a : Bool) -> Int {
      #|  if a { return 1 }
      #|  0
      #|}
    ),
    "g",
  )
  let inner = model.conditions()[1]
  let (u1, u2, u3) = inner.local_path_decisions(other.domain_model())
  assert_eq([u1.text(), u2.text(), u3.text()], ["unknown", "unknown", "unknown"])
  let (n1, n2, n3) = inner.local_path_decisions(None)
  assert_eq([n1.text(), n2.text(), n3.text()], ["unknown", "unknown", "unknown"])
  // The own model decides it.
  let (o1, o2, _) = inner.local_path_decisions(model.domain_model())
  assert_eq([o1.text(), o2.text()], ["refuted", "proven"])
}

///|
// oracle: A
test "an oversized Bool domain has no model and no path decision" {
  let mut params = "p0 : Bool"
  for i in 1..<13 {
    params = params + ", p\{i} : Bool"
  }
  let source = "fn f(" +
    params +
    ") -> Int {\n  if p0 {\n    if p0 { return 1 }\n  }\n  0\n}\n"
  let model = model_of(source, "f")
  assert_true(model.domain_model() is None)
  let (unsat, positive, negative) = model.conditions()[1].local_path_decisions(
    model.domain_model(),
  )
  assert_eq([unsat.text(), positive.text(), negative.text()], [
    "unknown", "unknown", "unknown",
  ])
}

///|
// oracle: A
test "positive and negative controls for local implication" {
  let source =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  if a {
    #|    if b { return 1 }
    #|  }
    #|  0
    #|}
  let model = model_of(source, "f")
  let inner = model.conditions()[1]
  let (unsat, positive, negative) = inner.local_path_decisions(
    model.domain_model(),
  )
  // `a` neither implies `b` nor `!b`: both implications are refuted with a
  // witness, and the path is satisfiable.
  assert_eq(unsat.text(), "refuted")
  assert_eq(positive.text(), "refuted")
  assert_eq(negative.text(), "refuted")
  match positive {
    Refuted(counterexample~) => assert_true(counterexample.length() > 0)
    _ => fail("expected a witness")
  }
  assert_eq(inner.path_provenance()[0], "root")
  assert_true(inner.path_provenance()[1].has_prefix("c0@"))
  assert_true(inner.path_provenance()[1].has_suffix(":+"))
}
