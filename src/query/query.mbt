// Derived views of a graph: the index of a site's occurrences, parents,
// subtrees, and the grouping of call expansions whose callee subtrees are
// the same. Every query is read-only; the graph is kept whole.
//
// `same_expansions` compares two expanded calls by the complete sequence of
// `(site, resolution)` of the callee subtree in pre-order (DESIGN §2):
// a `SiteId` path already encodes the tree shape, so equal sequences mean
// equal structures. Grouping is by exact bottom-up structural interning: a
// cheap structural hash only chooses the candidate bucket, and the decisive
// comparison is structural ADT equality, so a hash collision can never join
// two different subtrees. The graph root is a `Function`, never a call
// expansion. Index time is proportional to the total size of the sites and
// resolution payloads it hashes and compares, not merely the node count.

///|
/// Mixes two hash ints. Deterministic; not committed to any particular hash.
fn mix(a : Int32, b : Int32) -> Int32 {
  a * 31 + b
}

///|
/// A structural prefilter hash of an unresolved call. Bucket key only: a
/// collision is always resolved by exact structural equality.
fn unresolved_prefilter(reason : @graph.Unresolved) -> Int32 {
  match reason {
    UntypedReceiver(method_name~, candidates~) =>
      mix(1, mix(Hash::hash(method_name), Hash::hash(candidates)))
    MissingMethod(type_name~, method_name~, package_path~) =>
      mix(
        2,
        mix(
          Hash::hash(type_name),
          mix(Hash::hash(method_name), Hash::hash(package_path)),
        ),
      )
    NoDefinition(name~, package_path~) =>
      mix(3, mix(Hash::hash(name), Hash::hash(package_path)))
    NotImported(package_alias~, package_path~) =>
      mix(4, mix(Hash::hash(package_alias), Hash::hash(package_path)))
    OutsideModule(package_path~) => mix(5, Hash::hash(package_path))
    Ambiguous(name~, definitions~) =>
      mix(6, mix(Hash::hash(name), Hash::hash(definitions)))
    ExpressionCallee => 7
    ExternStub(key) => mix(8, Hash::hash(key))
  }
}

///|
/// A structural prefilter hash of a resolution. Bucket key only.
fn resolution_prefilter(resolution : @graph.Resolution) -> Int32 {
  match resolution {
    Expanded(key) => mix(1, Hash::hash(key))
    BackEdge(key) => mix(2, Hash::hash(key))
    DepthLimit(key) => mix(3, Hash::hash(key))
    Local(name~) => mix(4, Hash::hash(name))
    Unresolved(reason) => mix(5, unresolved_prefilter(reason))
  }
}

///|
/// The resolution of a node, `None` for a node that is not a call.
fn node_resolution(kind : @graph.NodeKind) -> @graph.Resolution? {
  match kind {
    Call(resolution~, ..) => Some(resolution)
    _ => None
  }
}

///|
/// The bucket key of a subtree signature: a structural hash over the site,
/// the resolution and the children's interning ids. Bucket key only.
fn sig_prefilter(
  site : @graph.SiteId,
  resolution : @graph.Resolution?,
  children : Array[Int32],
) -> Int32 {
  let res = match resolution {
    Some(r) => resolution_prefilter(r)
    None => 0
  }
  mix(mix(Hash::hash(site), res), Hash::hash(children))
}

///|
/// The exact structural signature of a node's subtree: its site, its
/// resolution (`None` for a non-call), and the interning ids of its
/// children's subtrees in order. Equality is structural ADT equality; two
/// equal signatures are two equal subtrees.
#derive(Eq)
priv struct Sig {
  site : @graph.SiteId
  resolution : @graph.Resolution?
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
/// every index once in `O(N)` space plus the stored identity payloads, and
/// expected `O(N)` time, where hashing and structural comparison of a
/// subtree signature is proportional to the total size of its site and
/// resolution payloads (FnKey names, spans, candidate and definition arrays),
/// not merely the node count; same-expansion interning hashes each signature
/// once and, on a collision, scans only that candidate bucket. A query then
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
/// callee subtree, and returns the groups of two or more, in the order
/// their first members appear in pre-order (no sort). A cheap structural
/// hash only chooses the candidate bucket; exact ADT equality decides, so a
/// hash collision can never merge unequal subtrees.
fn same_expansion_groups(
  nodes : Array[@graph.Node],
  position : Map[@graph.NodeId, Int32],
) -> Array[ExpansionGroup] {
  let n = nodes.length()
  // Bottom-up interning: the id of a node's subtree, so that two nodes
  // with the same id have equal subtrees and vice versa.
  let sig_ids : Array[Int32] = Array::make(n, 0)
  let sigs : Array[Sig] = []
  let buckets : Map[Int32, Array[Int32]] = Map([])
  for i = n - 1; i >= 0; i = i - 1 {
    let node = nodes[i]
    let children : Array[Int32] = []
    for edge in node.edges() {
      children.push(sig_ids[position[edge.to]])
    }
    let sig : Sig = {
      site: node.site,
      resolution: node_resolution(node.kind()),
      children,
    }
    let pre = sig_prefilter(sig.site, sig.resolution, children)
    let id = match buckets.get(pre) {
      Some(ids) => {
        let mut found : Int32? = None
        for candidate in ids {
          if sigs[candidate] == sig {
            found = Some(candidate)
            break
          }
        }
        match found {
          Some(c) => c
          None => {
            let id = sigs.length()
            sigs.push(sig)
            ids.push(id)
            id
          }
        }
      }
      None => {
        let id = sigs.length()
        sigs.push(sig)
        buckets[pre] = [id]
        id
      }
    }
    sig_ids[i] = id
  }
  // Record groups in first-occurrence order: the first expanded call with a
  // given structural id is its representative.
  let groups : Array[ExpansionGroup] = []
  let group_index : Map[Int32, Int32] = Map([])
  for i in 0..<n {
    let node = nodes[i]
    if node.kind() is Call(resolution=Expanded(_), ..) {
      match call_child(node) {
        Some(child) => {
          let sig_id = sig_ids[position[child]]
          match group_index.get(sig_id) {
            Some(g) => groups[g].members.push(node.id)
            None => {
              group_index[sig_id] = groups.length()
              groups.push({ representative: node.id, members: [node.id], })
            }
          }
        }
        None => ()
      }
    }
  }
  groups.filter(group => group.members.length() >= 2)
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
/// The function's own nodes: the `Function` node `id` and every node of its
/// subtree that is not inside a nested `Function` node, in pre-order. A nested
/// `Function` node is an expanded callee (even a recursive one with the same
/// key), so its whole subtree is skipped by `subtree_end`, never by comparing
/// function names. Empty for an id that is not in the graph or is not a
/// function node.
pub fn GraphIndex::local_nodes(
  self : GraphIndex,
  id : @graph.NodeId,
) -> Iter[@graph.Node] {
  match self.position.get(id) {
    None => empty_nodes()
    Some(root) =>
      if !self.nodes[root].is_function() {
        empty_nodes()
      } else {
        let out = []
        let end = self.subtree_end[root]
        out.push(self.nodes[root])
        let mut i = root + 1
        while i < end {
          let node = self.nodes[i]
          if node.is_function() {
            i = self.subtree_end[i]
          } else {
            out.push(node)
            i += 1
          }
        }
        out.iter()
      }
  }
}

///|
/// The groups of two or more expanded calls whose callee subtrees are the
/// same, ordered by their first member in pre-order.
pub fn GraphIndex::same_expansions(self : GraphIndex) -> Iter[ExpansionGroup] {
  self.groups.iter()
}
