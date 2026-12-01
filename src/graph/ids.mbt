// Names in a graph. Each is its own type, so a node id, a site and a
// function key cannot be mixed up; their text forms appear only in output.

///|
/// A function of the module: its package path and its name in the package,
/// `name` for a function and `Type::name` for a method.
#derive(Eq, Hash, Compare, Debug)
pub struct FnKey {
  package_path : String
  name : String
}

///|
pub fn FnKey::new(package_path : String, name : String) -> FnKey {
  { package_path, name, }
}

///|
/// `package::name`, for example `Luna-Flow/floating/binary::Binary::pown_ctx`.
pub impl Show for FnKey with fn output(self, logger) {
  logger.write_string(self.package_path)
  logger.write_string("::")
  logger.write_string(self.name)
}

///|
/// A place in the source, independent of the call path that reaches it: the
/// function and the path of edges from the function's body to the node. The
/// path of the function itself is empty.
#derive(Eq, Hash, Compare, Debug)
pub struct SiteId {
  function : FnKey
  path : String
}

///|
/// `package::name` for a function, `package::name#path` inside it.
pub impl Show for SiteId with fn output(self, logger) {
  logger.write_object(self.function)
  if self.path != "" {
    logger.write_char('#')
    logger.write_string(self.path)
  }
}

///|
/// The id of a node: the path of edges from the root of its graph. Only a
/// `GraphBuilder` makes ids, so an id names a node of the graph it came from.
#derive(Eq, Hash, Compare, Debug)
pub struct NodeId {
  priv path : String
}

///|
pub impl Show for NodeId with fn output(self, logger) {
  logger.write_string(self.path)
}
