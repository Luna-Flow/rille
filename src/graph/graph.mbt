// The graph and the only way to build one.
//
// Invariants, kept by `GraphBuilder` by construction:
// - the first node is the root, a `Function` node;
// - ids are unique: a child's id is its parent's id and the edge that leads
//   to it (`then0`, `body2`, ...), counted per parent and edge kind;
// - every edge leads to a node of the graph, and every node but the root
//   has exactly one incoming edge;
// - nodes are stored in pre-order: a node comes after its parent, and the
//   subtree of a node is contiguous.

///|
/// An edge to a child node.
#derive(Eq, Debug)
pub struct Edge {
  kind : EdgeKind
  to : NodeId
}

///|
/// One node: its id and site, its kind with its text, its span, and its
/// edges to its children in source order. `kind` is private: it is read
/// through `Node::kind`, which returns a defensive copy, so a caller cannot
/// mutate a stored graph's resolution payloads.
#derive(Debug)
pub struct Node {
  id : NodeId
  site : SiteId
  priv kind : NodeKind
  span : @source.Span
  priv edges : Array[Edge]
}

///|
/// The kind of the node, as a defensive copy. Mutating the returned value
/// (including the arrays nested in an unresolved call) never changes the
/// graph. Within the package the stored kind is read directly.
pub fn Node::kind(self : Node) -> NodeKind {
  self.kind.copy()
}

///|
/// Whether the node is a test, read directly without copying its kind's
/// mutable payloads.
pub fn Node::is_test(self : Node) -> Bool {
  self.kind.is_test()
}

///|
/// Whether the node leaves the function early, read directly without copying
/// its kind's mutable payloads.
pub fn Node::is_exit(self : Node) -> Bool {
  self.kind.is_exit()
}

///|
/// The name of the node's kind in output, read directly without copying its
/// kind's mutable payloads.
pub fn Node::kind_name(self : Node) -> String {
  self.kind.name()
}

///|
/// Whether the node is a function body (the entry, or an expanded callee),
/// read directly without copying its kind's mutable payloads.
pub fn Node::is_function(self : Node) -> Bool {
  match self.kind {
    Function(_) => true
    _ => false
  }
}

///|
/// The edges to the children, in source order. Edges of one kind form a
/// sequence: the `then` edges of an `if` are the steps of its then-branch.
pub fn Node::edges(self : Node) -> Iter[Edge] {
  self.edges.iter()
}

///|
/// A decision graph of one entry function.
pub struct Graph {
  /// The module name from `moon.mod`.
  module_name : String
  /// The full path of the entry's package.
  package_path : String
  /// The entry as given: `name` or `Type::name`.
  entry : String
  /// Calls are expanded at most this many levels below the entry.
  depth : Int32
  /// The target the files were chosen for, such as `native`.
  target : String
  priv nodes : Array[Node]
  priv index : Map[NodeId, Int32]
}

///|
/// The root: the entry's `Function` node.
pub fn Graph::root(self : Graph) -> Node {
  self.nodes[0]
}

///|
/// Every node, in pre-order: the order in which the flow meets them.
pub fn Graph::nodes(self : Graph) -> Iter[Node] {
  self.nodes.iter()
}

///|
/// The number of nodes.
pub fn Graph::length(self : Graph) -> Int32 {
  self.nodes.length()
}

///|
/// The node with this id.
pub fn Graph::node(self : Graph, id : NodeId) -> Node? {
  match self.index.get(id) {
    Some(i) => Some(self.nodes[i])
    None => None
  }
}

///|
/// The children of a node with the kinds of the edges that lead to them.
pub fn Graph::children(self : Graph, node : Node) -> Iter[(EdgeKind, Node)] {
  node.edges
  .iter()
  .filter_map(edge => {
    match self.index.get(edge.to) {
      Some(i) => Some((edge.kind, self.nodes[i]))
      None => None
    }
  })
}

///|
/// The tests, in pre-order.
pub fn Graph::tests(self : Graph) -> Iter[Node] {
  self.nodes.iter().filter(node => node.kind.is_test())
}

///|
/// Adding a node to a builder failed.
pub suberror GraphError {
  /// The parent is not a node of this builder.
  UnknownParent(NodeId)
  /// The parent is a node of this builder but no longer on the open path:
  /// adding to it would break pre-order.
  ClosedParent(NodeId)
}

///|
pub impl Show for GraphError with fn output(self, logger) {
  match self {
    UnknownParent(id) => logger.write_string("unknown parent \{id}")
    ClosedParent(id) => logger.write_string("parent \{id} is closed")
  }
}

///|
/// Builds a graph node by node, in pre-order.
pub struct GraphBuilder {
  priv module_name : String
  priv package_path : String
  priv entry : String
  priv depth : Int32
  priv target : String
  priv nodes : Array[Node]
  priv index : Map[NodeId, Int32]
  /// Edges of each kind per parent, for the child's id.
  priv counts : Map[(NodeId, EdgeKind), Int32]
  /// The open path: the root and the last node added under each open node.
  priv open : Array[NodeId]
}

///|
/// A builder whose root is the `Function` node of `root`. Returns the
/// builder and the root's id.
pub fn GraphBuilder::new(
  module_name~ : String,
  package_path~ : String,
  entry~ : String,
  depth~ : Int32,
  target~ : String,
  root~ : FnKey,
  span~ : @source.Span,
) -> (GraphBuilder, NodeId) {
  let id : NodeId = { path: "\{root}", }
  let node : Node = {
    id,
    site: { function: root, path: "", },
    kind: Function(root),
    span,
    edges: [],
  }
  let builder : GraphBuilder = {
    module_name,
    package_path,
    entry,
    depth,
    target,
    nodes: [node],
    index: Map([(id, 0)]),
    counts: Map([]),
    open: [id],
  }
  (builder, id)
}

///|
/// Adds a child of `parent` under an edge of kind `edge` and returns its id.
/// `parent` must be on the open path: the last node added or one of its
/// ancestors. Adding to an ancestor closes the nodes below it.
pub fn GraphBuilder::add(
  self : GraphBuilder,
  parent : NodeId,
  edge : EdgeKind,
  kind : NodeKind,
  span : @source.Span,
) -> NodeId raise GraphError {
  guard self.index.get(parent) is Some(parent_index) else {
    raise UnknownParent(parent)
  }
  guard self.open.iter().any(id => id == parent) else {
    raise ClosedParent(parent)
  }
  while self.open[self.open.length() - 1] != parent {
    ignore(self.open.pop())
  }
  let parent_node = self.nodes[parent_index]
  let k = self.counts.get((parent, edge)).unwrap_or(0)
  self.counts[(parent, edge)] = k + 1
  let segment = "\{edge.name()}\{k}"
  let id : NodeId = { path: parent.path + "/" + segment, }
  let site : SiteId = match kind {
    Function(key) => { function: key, path: "", }
    _ =>
      {
        function: parent_node.site.function,
        path: if parent_node.site.path == "" {
          segment
        } else {
          parent_node.site.path + "/" + segment
        },
      }
  }
  parent_node.edges.push({ kind: edge, to: id, })
  self.index[id] = self.nodes.length()
  self.nodes.push({ id, site, kind, span, edges: [], })
  self.open.push(id)
  id
}

///|
/// The graph built so far. The builder can go on; the graph does not change.
pub fn GraphBuilder::finish(self : GraphBuilder) -> Graph {
  {
    module_name: self.module_name,
    package_path: self.package_path,
    entry: self.entry,
    depth: self.depth,
    target: self.target,
    nodes: self.nodes.map(node => {
      ..node,
      kind: node.kind.copy(),
      edges: node.edges.copy(),
    }),
    index: Map::from_iter(self.index.iter()),
  }
}
