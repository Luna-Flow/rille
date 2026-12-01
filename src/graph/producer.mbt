// What produced a graph, so that a document can be traced to the tool and
// the source it was drawn from.

///|
/// What is known of a commit.
#derive(Eq, Debug)
pub(all) enum Commit {
  /// The full hash of the commit.
  Known(String)
  /// Not known; `reason` says why.
  Unknown(reason~ : String)
}

///|
/// The run that produced a graph: the tool's name, version and commit, and
/// the commit of the module it read.
#derive(Eq, Debug)
pub(all) struct Producer {
  /// The tool, `rille`.
  name : String
  /// The tool's version, as in its `moon.mod`.
  version : String
  /// The commit the tool was built from.
  commit : Commit
  /// The commit checked out at the analysed module's root (`HEAD`; the
  /// working tree may differ from it).
  module_commit : Commit
}

///|
/// `rille 0.1.0 (commit 3bea539c...)` or `rille 0.1.0 (commit unknown:
/// <reason>)`.
pub fn Producer::tool_text(self : Producer) -> String {
  "\{self.name} \{self.version} (\{commit_text(self.commit)})"
}

///|
fn commit_text(commit : Commit) -> String {
  match commit {
    Known(hash) => "commit \{hash}"
    Unknown(reason~) => "commit unknown: \{reason}"
  }
}

///|
/// One line that names the producer and the graph: tool, version and
/// commit, the module and its commit, the entry, depth and target. Renderers
/// print it as a comment at the top.
pub fn Producer::summary(self : Producer, graph : Graph) -> String {
  "\{self.tool_text()}; module \{graph.module_name} (\{commit_text(self.module_commit)}); package \{graph.package_path}; entry \{graph.entry}; depth \{graph.depth}; target \{graph.target}"
}
