// `rille obligations`: the rewrite plan of one candidate for one named
// rewrite, read from a stored dataset. The plan is derived from the evidence
// the dataset already holds; nothing is written, and nothing is certified.

///|
fn run_obligations(
  db : String,
  id : String,
  kind_text : String,
  site : String?,
  max_output_bytes : Int32?,
) -> String raise CliError {
  // Canonical names first; the three strings this branch published before the
  // table was completed are accepted as explicit deprecated aliases.
  let mut alias_text = ""
  let kind = match @obligation.RewriteKind::parse(kind_text) {
    Some(kind) => kind
    None =>
      match @obligation.RewriteKind::alias_of(kind_text) {
        Some(kind) => {
          alias_text = kind_text
          kind
        }
        None =>
          raise Usage(
            "obligations: unknown --kind " +
            kind_text +
            "; expected " +
            @obligation.RewriteKind::names().join(", "),
          )
      }
  }
  let view = read_metadata(db)
  // A structural dataset holds no evidence records at all, so every obligation
  // would be `missing`. Say what to run instead of printing a plan that looks
  // like a verdict.
  if view.profile() == "structural" {
    raise Usage(
      "obligations: " +
      db +
      " was written with --profile structural and holds no evidence records; scan again with --profile evidence",
    )
  }
  let io = @dataset.QueryIo::new(loader=payload_loader(db, view.manifest()))
  let candidate = view.candidate(id~) catch {
    @dataset.DatasetError::NotFound(id~) => raise Entry("no candidate \{id}")
    e => raise Invalid("\{e}")
  }
  let records = view.candidate_evidence(id~, io~) catch {
    @dataset.DatasetError::NotFound(id~) => raise Entry("no candidate \{id}")
    e => raise Invalid("\{e}")
  }
  let dataset = view.dataset_id() catch {
    e => raise Invalid("dataset \{db}: \{e}")
  }
  // The model version is part of the evidence identity: a plan must know
  // whether the dataset's predicate judgments are global or path-qualified.
  let semantic_version = view.semantic_model_version()
  let document = @obligation.plan(
    kind~,
    candidate~,
    records~,
    dataset~,
    semantic_version~,
    site~,
    alias_text~,
  ) catch {
    @obligation.ObligationError::KindNotApplicable(_, ..) as e =>
      raise Usage("\{e}")
    @obligation.ObligationError::MalformedCandidate(_, ..) as e =>
      raise Invalid("obligations: \{e}")
    e => raise Internal("obligations: \{e}")
  }
  let document = @obligation.check_budget(document, max_output_bytes) catch {
    @obligation.ObligationError::BudgetTooSmall(message~) =>
      raise Usage(message)
    e => raise Internal("obligations: \{e}")
  }
  document.stringify() + "\n"
}
