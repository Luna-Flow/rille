// Derived views of a graph: the index of a site's occurrences, parents,
// subtrees, and the grouping of call expansions whose callee subtrees are
// the same. Every query is read-only; the graph is kept whole.
//
// `same_expansions` compares two expanded calls by the complete sequence of
// `(site, resolution)` of the callee subtree in pre-order (DESIGN §2):
// a `SiteId` path already encodes the tree shape, so equal sequences mean
// equal structures. Hashing is only a prefilter; grouping is by exact
// bottom-up structural interning, so no collision can join two different
// subtrees. The graph root is a `Function`, never a call expansion.

///|
fn fnkey_key(key : @graph.FnKey) -> String {
  "\{key.package_path}::\{key.name}"
}

///|
fn span_key(span : @source.Span) -> String {
  "\{span.file}@\{span.start_line}:\{span.start_col}-\{span.end_line}:\{span.end_col}"
}

///|
/// An injective text of an unresolved call: two different reasons never
/// print the same text.
fn unresolved_key(reason : @graph.Unresolved) -> String {
  match reason {
    UntypedReceiver(method_name~, candidates~) =>
      "untyped_receiver[\{method_name}](\{candidates.map(fnkey_key).join(",")})"
    MissingMethod(type_name~, method_name~, package_path~) =>
      "missing_method[\{type_name}.\{method_name}@\{package_path}]"
    NoDefinition(name~, package_path~) =>
      "no_definition[\{name}@\{package_path}]"
    NotImported(package_alias~, package_path~) =>
      "not_imported[\{package_alias}@\{package_path}]"
    OutsideModule(package_path~) => "outside_module[\{package_path}]"
    Ambiguous(name~, definitions~) =>
      "ambiguous[\{name}](\{definitions.map(d => "\{fnkey_key(d.0)}@\{span_key(d.1)}").join(",")})"
    ExpressionCallee => "expression_callee"
    ExternStub(key) => "extern_stub[\{fnkey_key(key)}]"
  }
}

///|
/// An injective text of a call resolution.
fn resolution_key(resolution : @graph.Resolution) -> String {
  match resolution {
    Expanded(key) => "expanded:\{fnkey_key(key)}"
    BackEdge(key) => "back_edge:\{fnkey_key(key)}"
    DepthLimit(key) => "depth_limit:\{fnkey_key(key)}"
    Local(name~) => "local:\{name}"
    Unresolved(reason) => "unresolved:\{unresolved_key(reason)}"
  }
}

///|
/// The resolution part of a node's signature: empty for a node that is not
/// a call.
fn node_resolution_key(kind : @graph.NodeKind) -> String {
  match kind {
    Call(resolution~, ..) => resolution_key(resolution)
    _ => ""
  }
}

///|
/// The structural signature of a node's subtree: its site, its resolution
/// (empty for a non-call), and the interning ids of its children's
/// subtrees in order. Two equal signatures are two equal subtrees.
#derive(Eq, Hash)
priv struct Sig {
  site : @graph.SiteId
  resolution : String
  children : Array[Int32]
}

///|
/// A group of two or more expanded call nodes whose callee subtrees are the
/// same expansion.
pub struct ExpansionGroup {
  priv representative : @graph.NodeId
  priv members : Array[@graph.NodeId]
}

///|
/// The first member of the group in pre-order.
pub fn ExpansionGroup::representative(self : ExpansionGroup) -> @graph.NodeId {
  self.representative
}

///|
/// Every member of the group, in pre-order.
pub fn ExpansionGroup::members(self : ExpansionGroup) -> Iter[@graph.NodeId] {
  self.members.iter()
}

///|
/// A read-only snapshot of a graph with the indices a consumer asks for:
/// occurrences by site, parents, subtrees and same expansions. `new` builds
/// every index once in `O(N)` space and expected `O(N)` time; a query then
/// costs `O(1)` plus its output. The graph is kept whole and never changed.
pub struct GraphIndex {
  priv graph : @graph.Graph
  priv nodes : Array[@graph.Node]
  priv position : Map[@graph.NodeId, Int32]
  priv parent : Map[@graph.NodeId, @graph.NodeId]
  /// The first position after each node's subtree, so a subtree is a
  /// contiguous pre-order slice.
  priv subtree_end : Array[Int32]
  priv by_site : Map[@graph.SiteId, Array[@graph.Node]]
  priv groups : Array[ExpansionGroup]
}

///|
fn empty_nodes() -> Iter[@graph.Node] {
  let empty : Array[@graph.Node] = []
  empty.iter()
}

///|
/// Builds the indices of `graph`. The graph is a snapshot made by
/// `GraphBuilder::finish`, which copies every node's edges and the id
/// index, so later uses of the builder do not change it.
pub fn GraphIndex::new(graph : @graph.Graph) -> GraphIndex {
  let nodes = graph.nodes().collect()
  let n = nodes.length()
  let position : Map[@graph.NodeId, Int32] = Map([])
  let parent : Map[@graph.NodeId, @graph.NodeId] = Map([])
  let by_site : Map[@graph.SiteId, Array[@graph.Node]] = Map([])
  for i in 0..<n {
    let node = nodes[i]
    position[node.id] = i
    match by_site.get(node.site) {
      Some(arr) => arr.push(node)
      None => by_site[node.site] = [node]
    }
    for edge in node.edges() {
      parent[edge.to] = node.id
    }
  }
  // Subtree sizes, bottom-up: children come after their parent in
  // pre-order, so a reverse pass sees every child before its parent.
  let sizes : Array[Int32] = Array::makei(n, _ => 1)
  for i = n - 1; i >= 0; i = i - 1 {
    for edge in nodes[i].edges() {
      sizes[i] += sizes[position[edge.to]]
    }
  }
  let subtree_end : Array[Int32] = Array::makei(n, i => i + sizes[i])
  let groups = same_expansion_groups(nodes, position)
  { graph, nodes, position, parent, subtree_end, by_site, groups, }
}

///|
/// The graph the index was built from.
pub fn GraphIndex::graph(self : GraphIndex) -> @graph.Graph {
  self.graph
}

///|
/// The child of a call node under its `call` edge: the function body of its
/// expansion. Empty for a call that was not expanded.
fn call_child(node : @graph.Node) -> @graph.NodeId? {
  for edge in node.edges() {
    if edge.kind is Call {
      return Some(edge.to)
    }
  }
  None
}

///|
/// Groups the expanded calls of `nodes` by the structural id of their
/// callee subtree, and returns the groups of two or more, ordered by their
/// representative (the first member in pre-order).
fn same_expansion_groups(
  nodes : Array[@graph.Node],
  position : Map[@graph.NodeId, Int32],
) -> Array[ExpansionGroup] {
  let n = nodes.length()
  // Bottom-up interning: the id of a node's subtree, so that two nodes
  // with the same id have equal subtrees and vice versa.
  let sig_ids : Array[Int32] = Array::make(n, 0)
  let interned : Map[Sig, Int32] = Map([])
  for i = n - 1; i >= 0; i = i - 1 {
    let node = nodes[i]
    let children = []
    for edge in node.edges() {
      children.push(sig_ids[position[edge.to]])
    }
    let sig : Sig = {
      site: node.site,
      resolution: node_resolution_key(node.kind),
      children,
    }
    let id = match interned.get(sig) {
      Some(id) => id
      None => {
        let id = interned.length()
        interned[sig] = id
        id
      }
    }
    sig_ids[i] = id
  }
  let by_sig : Map[Int32, Array[@graph.NodeId]] = Map([])
  for i in 0..<n {
    let node = nodes[i]
    if node.kind is Call(resolution=Expanded(_), ..) {
      match call_child(node) {
        Some(child) => {
          let sig_id = sig_ids[position[child]]
          match by_sig.get(sig_id) {
            Some(arr) => arr.push(node.id)
            None => by_sig[sig_id] = [node.id]
          }
        }
        None => ()
      }
    }
  }
  let groups = []
  for _, members in by_sig {
    if members.length() >= 2 {
      groups.push({ representative: members[0], members, })
    }
  }
  groups.sort_by((a, b) => {
    position[a.representative].compare(position[b.representative])
  })
  groups
}

///|
/// Every node at the site, in pre-order. Every node belongs to exactly one
/// site, so these sets partition the graph's nodes.
pub fn GraphIndex::occurrences(
  self : GraphIndex,
  site : @graph.SiteId,
) -> Iter[@graph.Node] {
  match self.by_site.get(site) {
    Some(nodes) => nodes.iter()
    None => empty_nodes()
  }
}

///|
/// The parent of the node, `None` for the root or an id that is not in the
/// graph.
pub fn GraphIndex::parent(
  self : GraphIndex,
  id : @graph.NodeId,
) -> @graph.Node? {
  match self.parent.get(id) {
    Some(parent_id) =>
      match self.position.get(parent_id) {
        Some(i) => Some(self.nodes[i])
        None => None
      }
    None => None
  }
}

///|
/// The subtree of the node, itself included, in pre-order; empty for an id
/// that is not in the graph.
pub fn GraphIndex::subtree(
  self : GraphIndex,
  id : @graph.NodeId,
) -> Iter[@graph.Node] {
  match self.position.get(id) {
    Some(i) => self.nodes.clamped_view(start=i, end=self.subtree_end[i]).iter()
    None => empty_nodes()
  }
}

///|
/// The groups of two or more expanded calls whose callee subtrees are the
/// same, ordered by their first member in pre-order.
pub fn GraphIndex::same_expansions(self : GraphIndex) -> Iter[ExpansionGroup] {
  self.groups.iter()
}
