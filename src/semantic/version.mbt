// The semantic model's own version and limits. They are part of the analysis
// configuration identity: evidence produced by a different model version or
// with a different budget is not interchangeable with this one, even when the
// analyzer's version string is identical.

///|
pub let model_version : String = "semantic-local/4"

///|
/// How many local Bool aliases one condition may be resolved through. A longer
/// chain is reported as unsupported instead of followed, so the formula stays a
/// bounded rewrite of the condition. Depth four permits four expansions.
pub let substitution_depth : Int32 = 4

///|
/// How many expression nodes one condition formula may visit. The bound is
/// enforced before a larger formula is built, so an oversized condition is
/// reported as unsupported rather than evaluated.
pub let formula_node_limit : Int32 = 256

///|
/// The largest finite Boolean domain the model supports.
pub let model_max_variables : Int32 = 12

///|
/// The number of assignments one finite Boolean query may enumerate.
pub let model_evaluation_budget : Int32 = 1_000_000
