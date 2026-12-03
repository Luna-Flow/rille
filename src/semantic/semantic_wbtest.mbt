// The semantic projection and local analysis: bindings, reaching
// definitions, branch joins, unsupported constructs, regions and effects.

///|
fn semantic_repository(source : String) -> @inventory.Repository {
  let files = [
    @inventory.RepositoryFile::new(
      path="a.mbt",
      text=Some(source),
      read_error=None,
      target_condition=None,
      unknown_target=false,
    ),
  ]
  let packages = [
    @inventory.RepositoryPackage::new(
      path="p",
      imports=Map([]),
      config_error=None,
      files~,
      unknown_targets=[],
    ),
  ]
  @inventory.Repository::new(
    module_name="m",
    source_dir="",
    target="native",
    packages~,
  )
}

///|
fn model_of(source : String, name : String) -> SemanticModel raise {
  let repository = semantic_repository(source)
  let inventory = @inventory.Inventory::build(repository)
  let declarations = inventory
    .declaration_list()
    .filter(d => d.id().display_name() == name)
  if declarations.length() != 1 {
    fail("expected one declaration for " + name)
  }
  let declaration = declarations[0]
  let key = FunctionKey::from_declaration(declaration.id())
  let index = SemanticIndex::build(
    repository,
    [declaration],
    snapshot_id="snapshot-test",
  )
  match index.model(key) {
    Some(model) => model
    None => fail("no semantic model for " + name)
  }
}

///|
// oracle: A
test "bool parameters form a finite domain and conditions have formulas" {
  let source =
    #|fn f(alpha : Bool, beta : Bool) -> Int {
    #|  if alpha && beta { return 1 }
    #|  if alpha && beta { return 2 }
    #|  0
    #|}
  let model = model_of(source, "f")
  assert_eq(model.bool_domain().length(), 2)
  assert_true(model.domain_model() is Some(_))
  let conditions = model.conditions()
  assert_eq(conditions.length(), 2)
  assert_true(conditions[0].formula() is Some(_))
  assert_eq(conditions[0].atoms().length(), 2)
  assert_true(conditions[0].bindings().iter().all(f => f.stable()))
}

///|
// oracle: A
test "mutable reassignment and branch joins are conservative" {
  let source =
    #|fn f(flag : Bool) -> Int {
    #|  let mut value = 0
    #|  if flag { value = 1 } else { value = 2 }
    #|  if value > 0 { return 1 }
    #|  0
    #|}
  let model = model_of(source, "f")
  let condition = model.conditions()[1]
  let facts = condition.bindings()
  assert_eq(facts.length(), 1)
  assert_eq(facts[0].definitions().length(), 2)
  assert_true(!facts[0].stable())
  assert_true(condition.formula() is None)
}

///|
// oracle: A
test "lexical shadowing gives distinct binding ids" {
  let source =
    #|fn f(flag : Bool) -> Int {
    #|  let flag = false
    #|  if flag { 1 } else { 2 }
    #|}
  let model = model_of(source, "f")
  let flagged = model.bindings().filter(b => b.name() == "flag")
  assert_eq(flagged.length(), 2)
  assert_true(flagged[0].id() != flagged[1].id())
}

///|
// oracle: A
test "unknown calls and unsupported constructs invalidate facts" {
  let source =
    #|fn f(value : Int) -> Int {
    #|  external(value)
    #|  match value { 0 => 0; _ => 1 }
    #|}
  let model = model_of(source, "f")
  assert_true(model.diagnostics().iter().any(d => d.kind() == "unsupported"))
  assert_true(model.effect().effect().may_have(@flow.EffectKind::External))
  assert_true(model.effect().effect().may_have(@flow.EffectKind::Raise))
}

///|
// oracle: A
test "loop regions are classified and loops may diverge" {
  let source =
    #|fn f(flag : Bool, value : Int) -> Int {
    #|  let mut current = value
    #|  while flag {
    #|    if current > 0 { current = current - 1 } else { current = current + 1 }
    #|  }
    #|  current
    #|}
  let model = model_of(source, "f")
  let kinds = model.regions().map(r => r.kind().name())
  assert_true(kinds.contains("loop_condition"))
  assert_true(kinds.contains("loop_body"))
  assert_true(model.effect().effect().may_have(@flow.EffectKind::Diverge))
  assert_true(model.loop_conservative())
}

///|
// oracle: A
test "an unsupported match is not lowered to an empty step" {
  let source =
    #|fn f(value : Int) -> Int {
    #|  match value { 0 => 0; _ => 1 }
    #|}
  let model = model_of(source, "f")
  assert_eq(model.conditions().length(), 0)
  assert_true(
    model.diagnostics().iter().any(d => d.message().contains("match")),
  )
}

///|
// oracle: A
test "state copy and join keep every reaching definition" {
  let id = @syntax.BindingId::new(function_ordinal=0, binder_ordinal=0)
  let left : State = {
    values: Map([]),
    invalidated: Map([]),
    aliases: Map([]),
    in_loop: false,
    bool_path: Some({ premise: @reason.Formula::True, nodes: 1, origin: Root, }),
  }
  left.values[id] = [7]
  let same = @syntax.BindingId::new(function_ordinal=0, binder_ordinal=0)
  assert_eq(left.values.get(same), Some([7]))
  let right : State = {
    values: Map([]),
    invalidated: Map([]),
    aliases: Map([]),
    in_loop: false,
    bool_path: Some({ premise: @reason.Formula::True, nodes: 1, origin: Root, }),
  }
  right.values[id] = [8]
  assert_eq(state_copy(left).values.get(id), Some([7]))
  assert_eq(state_join(left, right).values.get(id), Some([7, 8]))
}

///|
// oracle: A
test "a local Bool alias is analyzed through its definition" {
  let source =
    #|fn f(alpha : Bool, beta : Bool) -> Int {
    #|  let is_enabled = alpha && beta
    #|  if is_enabled {
    #|    return 1
    #|  }
    #|  0
    #|}
  let model = model_of(source, "f") catch { e => fail("\{e}") }
  let condition = model.conditions()[0]
  // The alias is substituted, so the condition is a formula over the parameters
  // rather than an unsupported name.
  assert_true(condition.atoms() == ["alpha#0", "beta#1"])
  assert_eq(condition.unsupported().length(), 0)
  // The fact keeps the alias and the bindings it was defined from: a stable
  // alias must not hide a parameter whose value moves.
  assert_eq(condition.bindings().length(), 3)
  // A condition that every path reaches has no path facts.
  assert_eq(condition.path().length(), 0)
}

///|
// oracle: B
test "an alias chain longer than the bound is refused, not followed" {
  let short =
    #|fn f(alpha : Bool, beta : Bool) -> Int {
    #|  let c1 = alpha && beta
    #|  let c2 = c1
    #|  let c3 = c2
    #|  let c4 = c3
    #|  if c4 {
    #|    return 1
    #|  }
    #|  0
    #|}
  let model = model_of(short, "f") catch { e => fail("\{e}") }
  assert_eq(model.conditions()[0].unsupported().length(), 0)
  let long =
    #|fn g(alpha : Bool, beta : Bool) -> Int {
    #|  let c1 = alpha && beta
    #|  let c2 = c1
    #|  let c3 = c2
    #|  let c4 = c3
    #|  let c5 = c4
    #|  if c5 {
    #|    return 1
    #|  }
    #|  0
    #|}
  let deep = model_of(long, "g") catch { e => fail("\{e}") }
  let condition = deep.conditions()[0]
  assert_eq(condition.atoms().length(), 0)
  assert_true(condition.unsupported().join("; ").contains("nests deeper than"))
}

///|
// oracle: A
test "a condition records the branch decisions that reach it" {
  let source =
    #|fn f(alpha : Bool, beta : Bool) -> Int {
    #|  if alpha {
    #|    return 1
    #|  } else {
    #|    if beta {
    #|      return 2
    #|    }
    #|  }
    #|  0
    #|}
  let model = model_of(source, "f") catch { e => fail("\{e}") }
  let conditions = model.conditions()
  assert_eq(conditions.length(), 2)
  // The first condition is reached by every path.
  assert_eq(conditions[0].path().length(), 0)
  // The second sits in the else branch of the first.
  let path = conditions[1].path()
  assert_eq(path.length(), 1)
  assert_eq(path[0].condition(), 0)
  assert_false(path[0].positive())
  // A then-branch records the same decision with the other polarity.
  let then_source =
    #|fn g(alpha : Bool, beta : Bool) -> Int {
    #|  if alpha {
    #|    if beta {
    #|      return 1
    #|    }
    #|  }
    #|  0
    #|}
  let then_model = model_of(then_source, "g") catch { e => fail("\{e}") }
  let then_path = then_model.conditions()[1].path()
  assert_eq(then_path.length(), 1)
  assert_eq(then_path[0].condition(), 0)
  assert_true(then_path[0].positive())
}

///|
// oracle: A
test "a function without parameters still has a one-valuation domain" {
  // `if true` is a Boolean condition in a function with no parameters. The
  // empty domain is one valuation, not a missing model, and nothing may index
  // the parameter list to build it.
  let source =
    #|fn always() -> Int {
    #|  if true {
    #|    return 1
    #|  }
    #|  0
    #|}
  let model = model_of(source, "always") catch { e => fail("\{e}") }
  assert_eq(model.bool_domain().length(), 0)
  assert_true(model.domain_model() is Some(_))
  let condition = model.conditions()[0]
  assert_true(condition.formula() is Some(_))
  assert_eq(condition.atoms().length(), 0)
}

///|
// oracle: B
test "a condition wider than the node budget is refused, a narrower one is not" {
  // 130 atoms and 129 connectives visit 259 nodes: over the 256-node budget.
  let mut wide_body = "alpha"
  let mut terms = 0
  while terms < 129 {
    wide_body = wide_body + " && alpha"
    terms += 1
  }
  let wide_source = "fn wide(alpha : Bool) -> Int {\n  if " +
    wide_body +
    " {\n    return 1\n  }\n  0\n}\n"
  let wide = model_of(wide_source, "wide") catch { e => fail("\{e}") }
  let refused = wide.conditions()[0]
  assert_true(refused.formula() is None)
  assert_true(refused.unsupported().join("; ").contains("exceeds"))
  // 120 atoms and 119 connectives visit 239 nodes: inside the budget.
  let mut narrow_body = "alpha"
  let mut narrow_terms = 0
  while narrow_terms < 119 {
    narrow_body = narrow_body + " && alpha"
    narrow_terms += 1
  }
  let narrow_source = "fn narrow(alpha : Bool) -> Int {\n  if " +
    narrow_body +
    " {\n    return 1\n  }\n  0\n}\n"
  let narrow = model_of(narrow_source, "narrow") catch { e => fail("\{e}") }
  let accepted = narrow.conditions()[0]
  assert_true(accepted.formula() is Some(_))
  assert_eq(accepted.unsupported().length(), 0)
}

///|
// These tests use the existing semantic projection, not a mock evaluator.
test "local path implication is separate from global equivalence" {
  let source =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  if a {
    #|    if a || b { return 1 }
    #|    if !a { return 2 }
    #|  }
    #|  0
    #|}
  let model = model_of(source, "f") catch { e => fail("\{e}") }
  let facts = model.conditions()
  assert_eq(facts.length(), 3)
  let (unsat, positive, _) = facts[1].local_path_decisions(model.domain_model())
  assert_eq(unsat.text(), "refuted")
  assert_eq(positive.text(), "proven")
  // A separate branch is used below: a preceding return makes the joined
  // continuation conservatively unavailable in the current control model.
  let negative_source =
    #|fn g(a : Bool) -> Int {
    #|  if a {
    #|    if !a { return 2 }
    #|  }
    #|  0
    #|}
  let negative_model = model_of(negative_source, "g") catch {
    e => fail("\{e}")
  }
  let (reachable, _, negative) = negative_model.conditions()[1].local_path_decisions(
    negative_model.domain_model(),
  )
  assert_eq(reachable.text(), "refuted")
  assert_eq(negative.text(), "proven")
}

///|
test "unreachable path never yields actionable vacuous implications" {
  let source =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  if a {
    #|    if !a {
    #|      if b { return 1 }
    #|    }
    #|  }
    #|  0
    #|}
  let model = model_of(source, "f") catch { e => fail("\{e}") }
  let (unsat, positive, negative) = model.conditions()[2].local_path_decisions(
    model.domain_model(),
  )
  assert_eq(unsat.text(), "proven")
  assert_eq(positive.text(), "unknown")
  assert_eq(negative.text(), "unknown")
}

///|
test "unknown call invalidates an otherwise supported local alias" {
  let source =
    #|fn f(alpha_flag : Bool) -> Int {
    #|  let local_value = alpha_flag
    #|  if local_value { touch(alpha_flag) }
    #|  if local_value { return 1 }
    #|  0
    #|}
  let model = model_of(source, "f") catch { e => fail("\{e}") }
  assert_true(model.conditions()[0].formula() is Some(_))
  assert_true(model.conditions()[1].formula() is None)
  let (unsat, positive, negative) = model.conditions()[1].local_path_decisions(
    model.domain_model(),
  )
  assert_eq(unsat.text(), "unknown")
  assert_eq(positive.text(), "unknown")
  assert_eq(negative.text(), "unknown")
}

///|
test "loop facts cannot discharge local path propositions" {
  let source =
    #|fn f(a : Bool, b : Bool) -> Int {
    #|  while a {
    #|    let local_value = b
    #|    if local_value { return 1 }
    #|    return 2
    #|  }
    #|  0
    #|}
  let model = model_of(source, "f") catch { e => fail("\{e}") }
  let facts = model.conditions()
  assert_true(facts[1].formula() is None)
  for fact in facts {
    let (unsat, positive, negative) = fact.local_path_decisions(
      model.domain_model(),
    )
    assert_eq(unsat.text(), "unknown")
    assert_eq(positive.text(), "unknown")
    assert_eq(negative.text(), "unknown")
  }
}
