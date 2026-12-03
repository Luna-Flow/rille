// The finite Boolean reasoner: exhaustive decisions, explicit budgets, and
// agreement with an independent reference evaluator.

///|
fn two_variable_model(budget : Int32) -> Model raise ReasonError {
  Model::new(
    id="test",
    kind="test",
    origin="test-origin",
    configuration="test-configuration",
    assumptions=["a and b are independent Boolean parameters"],
    variable_names=["a", "b"],
    max_variables=12,
    budget~,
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
  match implies(model, a, b) {
    Refuted(counterexample~) =>
      assert_eq(counterexample, [("a", true), ("b", false)])
    other => fail("expected a counterexample, got \{other.text()}")
  }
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
  let names = Array::makei(13, i => "v" + i.to_string())
  let rejected = try
    Model::new(
      id="too-large",
      kind="test",
      origin="test-origin",
      configuration="test-configuration",
      assumptions=[],
      variable_names=names,
      max_variables=12,
      budget=1000,
    )
  catch {
    _ => None
  } noraise {
    model => Some(model)
  }
  assert_eq(rejected, None)
  let model = two_variable_model(1000)
  let foreign = Formula::atom(
    VarId::new(
      index=7,
      name="foreign",
      model="test",
      binding_function=0,
      binding_ordinal=0,
    ),
  )
  match satisfiable(model, foreign) {
    Unknown(reason~) => assert_true(reason.contains("outside the domain"))
    other => fail("expected an unknown atom, got \{other.text()}")
  }
}

///|
// oracle: A
test "independently created program models are incompatible" {
  let left = Model::new(
    id="f#bool-params",
    kind="immutable_bool_parameters",
    origin="decl-a",
    configuration="cfg",
    assumptions=["a"],
    variable_names=["x"],
    max_variables=12,
    budget=100,
  )
  let right = Model::new(
    id="f#bool-params",
    kind="immutable_bool_parameters",
    origin="decl-b",
    configuration="cfg",
    assumptions=["a"],
    variable_names=["x"],
    max_variables=12,
    budget=100,
  )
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
  let var_a = left.domain().variables()[0]
  let var_b = right.domain().variables()[0]
  assert_true(var_a != var_b)
  assert_eq(var_a.model(), left.identity())
}
