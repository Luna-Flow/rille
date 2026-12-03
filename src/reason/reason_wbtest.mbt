// The finite Boolean reasoner: exhaustive decisions, explicit budgets, an
// independent reference evaluator and structured model identities.

///|
fn two_variable_model(budget : Int32) -> Model raise ReasonError {
  Model::synthetic(
    namespace_name="test",
    kind="test",
    assumptions=["a and b are independent Boolean parameters"],
    binding_domain=[
      BindingDescriptor::new(name="a", function_ordinal=0, binder_ordinal=0),
      BindingDescriptor::new(name="b", function_ordinal=0, binder_ordinal=1),
    ],
    max_variables=12,
    evaluation_budget=budget,
  )
}

///|
fn program_model(
  snapshot : String,
  declaration : String,
  target~ : String = "native",
  binding~ : String = "x",
) -> Model raise ReasonError {
  Model::program(
    source_snapshot_id=snapshot,
    target~,
    declaration~,
    kind="immutable_bool_parameters",
    semantic_version="semantic-local/1",
    assumptions=["the parameter is an immutable Bool"],
    binding_domain=[
      BindingDescriptor::new(name=binding, function_ordinal=0, binder_ordinal=0),
    ],
    max_variables=12,
    evaluation_budget=100,
  )
}

///|
// oracle: A (hand-written truth table)
test "finite connectives agree with the reference evaluator" {
  let model = two_variable_model(1000)
  let variables = model.domain().variables()
  let a = Formula::atom(variables[0])
  let b = Formula::atom(variables[1])
  let formulas = [
    True,
    False,
    a,
    b,
    Not(a),
    And(a, b),
    Or(a, b),
    And(a, Or(b, Not(a))),
    Or(And(a, b), And(Not(a), Not(b))),
  ]
  for formula in formulas {
    for mask in 0..<4 {
      let assignment : Map[Int32, Bool] = Map([])
      for i in 0..<2 {
        assignment[i] = (mask & (1 << i)) != 0
      }
      assert_eq(
        eval_reference(formula, assignment),
        Some(eval_mask(model, formula, mask)),
      )
    }
  }
}

///|
// oracle: A
test "satisfiability, implication, equivalence and contradiction" {
  let model = two_variable_model(1000)
  let variables = model.domain().variables()
  let a = Formula::atom(variables[0])
  let b = Formula::atom(variables[1])
  match satisfiable(model, And(a, b)) {
    Proven(witness~, ..) => assert_eq(witness.length(), 2)
    other => fail("expected a witness, got \{other.text()}")
  }
  assert_eq(implies(model, a, Or(a, b)).text(), "proven")
  assert_eq(implies(model, a, b).text(), "refuted")
  assert_eq(equivalent(model, a, Not(Not(a))).text(), "proven")
  assert_eq(equivalent(model, a, b).text(), "refuted")
  assert_eq(contradiction(model, And(a, Not(a))).text(), "proven")
  assert_eq(tautology(model, Or(a, Not(a))).text(), "proven")
}

///|
// oracle: A
test "the evaluation budget is explicit" {
  let model = try two_variable_model(2) catch {
    _ => fail("the model should be valid")
  } noraise {
    model => model
  }
  let variables = model.domain().variables()
  let formula = And(Formula::atom(variables[0]), Formula::atom(variables[1]))
  match satisfiable(model, formula) {
    Unknown(reason~) => assert_true(reason.contains("budget"))
    other => fail("expected an exhausted budget, got \{other.text()}")
  }
}

///|
// oracle: A
test "invalid domains and foreign atoms are rejected" {
  let too_many : Array[BindingDescriptor] = []
  for i in 0..<13 {
    too_many.push(
      BindingDescriptor::new(
        name="v" + i.to_string(),
        function_ordinal=0,
        binder_ordinal=i,
      ),
    )
  }
  let rejected = try
    Model::synthetic(
      namespace_name="test",
      kind="test",
      assumptions=[],
      binding_domain=too_many,
      max_variables=12,
      evaluation_budget=1000,
    )
  catch {
    _ => None
  } noraise {
    model => Some(model)
  }
  assert_eq(rejected, None)
  // The same binding twice, even under two names, is not a domain.
  let duplicate_binding = try
    Model::synthetic(
      namespace_name="test",
      kind="test",
      assumptions=[],
      binding_domain=[
        BindingDescriptor::new(name="x", function_ordinal=0, binder_ordinal=0),
        BindingDescriptor::new(name="y", function_ordinal=0, binder_ordinal=0),
      ],
      max_variables=12,
      evaluation_budget=10,
    )
  catch {
    _ => None
  } noraise {
    model => Some(model)
  }
  assert_eq(duplicate_binding, None)
  // An atom from another program model is foreign even at the same index.
  let model = program_model("snapshot-s0", "decl-a")
  let other = program_model("snapshot-s1", "decl-a")
  let foreign = Formula::atom(
    VarId::new(
      index=0,
      name="x",
      model=other.identity(),
      binding_function=0,
      binding_ordinal=0,
    ),
  )
  match satisfiable(model, foreign) {
    Unknown(reason~) => assert_true(reason.contains("outside the domain"))
    other => fail("expected an unknown atom, got \{other.text()}")
  }
  // The model's own atom is accepted and decided.
  let own = Formula::atom(model.domain().variables()[0])
  assert_eq(satisfiable(model, own).text(), "proven")
}

///|
// oracle: A
test "independently created program models are incompatible" {
  let left = program_model("snapshot-s0", "decl-a")
  let right = program_model("snapshot-s1", "decl-a")
  // The display id is the same; only the structured identity separates them.
  assert_eq(left.id(), right.id())
  let rejected = try left.compatible(right) catch {
    _ => true
  } noraise {
    _ => false
  }
  assert_true(rejected)
  let same = try left.compatible(left) catch {
    _ => false
  } noraise {
    _ => true
  }
  assert_true(same)
  // Varying one component alone also breaks compatibility.
  for
    other in [
      program_model("snapshot-s0", "decl-a", binding="z"),
      program_model("snapshot-s0", "decl-b"),
      program_model("snapshot-s0", "decl-a", target="js"),
    ] {
    let failed = try left.compatible(other) catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(failed)
  }
  // A variable's model is the model's own structured identity.
  assert_eq(left.domain().variables()[0].model(), left.identity())
}

///|
// oracle: A
test "constructor inputs and accessor copies cannot mutate a model" {
  let bindings = [
    BindingDescriptor::new(name="x", function_ordinal=0, binder_ordinal=0),
  ]
  let assumptions = ["a"]
  let model = Model::synthetic(
    namespace_name="test",
    kind="test",
    assumptions~,
    binding_domain=bindings,
    max_variables=12,
    evaluation_budget=10,
  )
  let before = model.identity_text()
  bindings.push(
    BindingDescriptor::new(name="y", function_ordinal=1, binder_ordinal=0),
  )
  assumptions.push("b")
  assert_eq(model.identity_text(), before)
  assert_eq(model.domain().variables().length(), 1)
  // Accessor arrays are copies.
  model.domain().variables().clear()
  assert_eq(model.domain().variables().length(), 1)
  model.assumptions().clear()
  assert_eq(model.assumptions().length(), 1)
}

///|
// oracle: A
test "a program model needs its exact inputs and a budget" {
  let no_snapshot = try
    Model::program(
      source_snapshot_id="",
      target="native",
      declaration="decl-a",
      kind="k",
      semantic_version="v",
      assumptions=[],
      binding_domain=[],
      max_variables=12,
      evaluation_budget=10,
    )
  catch {
    _ => None
  } noraise {
    model => Some(model)
  }
  assert_eq(no_snapshot, None)
  let no_budget = try
    Model::program(
      source_snapshot_id="snapshot-s0",
      target="native",
      declaration="decl-a",
      kind="k",
      semantic_version="v",
      assumptions=[],
      binding_domain=[],
      max_variables=12,
      evaluation_budget=0,
    )
  catch {
    _ => None
  } noraise {
    model => Some(model)
  }
  assert_eq(no_budget, None)
}
