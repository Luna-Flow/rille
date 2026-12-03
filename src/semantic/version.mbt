// The semantic model's own version and limits. They are part of the analysis
// configuration identity: evidence produced by a different model version or
// with a different budget is not interchangeable with this one, even when the
// analyzer's version string is identical.

///|
pub let model_version : String = "semantic-local/1"

///|
/// The largest finite Boolean domain the model supports.
pub let model_max_variables : Int32 = 12

///|
/// The number of assignments one finite Boolean query may enumerate.
pub let model_evaluation_budget : Int32 = 1_000_000
