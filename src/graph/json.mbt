// The JSON document, schema `rille.graph/1`. Fields are written in a fixed
// order, so equal graphs print equal text.

///|
/// Name and version of the JSON document.
pub let schema_version : String = "rille.graph/1"

///|
fn text_json(value : String) -> Json {
  Json::string(value)
}

///|
fn span_json(span : @source.Span) -> Json {
  let m : Map[String, Json] = Map([])
  m["file"] = text_json(span.file)
  m["start"] = [
    Json::number(span.start_line.to_double()),
    Json::number(span.start_col.to_double()),
  ]
  m["end"] = [
    Json::number(span.end_line.to_double()),
    Json::number(span.end_col.to_double()),
  ]
  Json::object(m)
}

///|
fn keys_json(keys : Array[FnKey]) -> Json {
  Json::array(keys.map(key => text_json("\{key}")))
}

///|
fn resolution_json(resolution : Resolution) -> Json {
  let m : Map[String, Json] = Map([])
  match resolution {
    Expanded(key) => {
      m["status"] = "expanded"
      m["target"] = text_json("\{key}")
    }
    BackEdge(key) => {
      m["status"] = "back_edge"
      m["target"] = text_json("\{key}")
    }
    DepthLimit(key) => {
      m["status"] = "depth_limit"
      m["target"] = text_json("\{key}")
    }
    Local(name~) => {
      m["status"] = "local"
      m["name"] = text_json(name)
    }
    Unresolved(reason) => {
      m["status"] = "unresolved"
      m["reason"] = text_json(reason.code())
      m["message"] = text_json(reason.message())
      match reason {
        UntypedReceiver(candidates~, ..) =>
          m["candidates"] = keys_json(candidates)
        Ambiguous(definitions~, ..) =>
          m["candidates"] = Json::array(
            definitions.map(d => text_json("\{d.0} \{d.1.start_text()}")),
          )
        ExternStub(key) => m["candidates"] = keys_json([key])
        _ => ()
      }
    }
  }
  Json::object(m)
}

///|
/// The fields of a kind: its name, then its texts.
fn kind_fields(kind : NodeKind, m : Map[String, Json]) -> Unit {
  m["kind"] = text_json(kind.name())
  match kind {
    Function(key) => m["function"] = text_json("\{key}")
    If(cond~) | Guard(cond~) | ArmGuard(cond~) | While(cond~) =>
      m["cond"] = text_json(cond)
    Match(scrutinee~) => m["scrutinee"] = text_json(scrutinee)
    Arm(pattern~) => m["pattern"] = text_json(pattern)
    For(cond~) =>
      match cond {
        Some(c) => m["cond"] = text_json(c)
        None => ()
      }
    ForIn(binders~, iterable~) => {
      m["binders"] = text_json(binders)
      m["iterable"] = text_json(iterable)
    }
    Return(value~) =>
      match value {
        Some(v) => m["value"] = text_json(v)
        None => ()
      }
    Raise(value~) => m["value"] = text_json(value)
    Abort(args~) => m["args"] = text_json(args)
    Call(callee~, resolution~, target~) => {
      m["callee"] = text_json(callee)
      m["resolution"] = resolution_json(resolution)
      match target {
        Known => ()
        Unknown(file~) => m["target_unknown"] = text_json(file)
      }
    }
    Closure(text~) => m["text"] = text_json(text)
    Try | Panic => ()
  }
}

///|
/// The node as a JSON object: `id`, `site`, `kind` and the kind's texts,
/// `span`, `edges`.
pub impl ToJson for Node with fn to_json(self) {
  let m : Map[String, Json] = Map([])
  m["id"] = text_json("\{self.id}")
  m["site"] = text_json("\{self.site}")
  kind_fields(self.kind, m)
  m["span"] = span_json(self.span)
  m["edges"] = Json::array(
    self.edges.map(edge => {
      let e : Map[String, Json] = Map([])
      e["kind"] = text_json(edge.kind.name())
      e["to"] = text_json("\{edge.to}")
      Json::object(e)
    }),
  )
  Json::object(m)
}

///|
/// The fields of the document, with `producer` after `schema` when given.
fn graph_object(graph : Graph, producer : Producer?) -> Json {
  let m : Map[String, Json] = Map([])
  m["schema"] = text_json(schema_version)
  match producer {
    Some(p) => m["producer"] = p.to_json(graph)
    None => ()
  }
  m["module"] = text_json(graph.module_name)
  m["package"] = text_json(graph.package_path)
  m["entry"] = text_json(graph.entry)
  m["depth"] = Json::number(graph.depth.to_double())
  m["target"] = text_json(graph.target)
  m["root"] = text_json("\{graph.root().id}")
  m["nodes"] = Json::array(graph.nodes.map(node => node.to_json()))
  Json::object(m)
}

///|
/// The graph alone in the form of schema `rille.graph/1`, without
/// `producer`; `Graph::document` is what rille prints.
pub impl ToJson for Graph with fn to_json(self) {
  graph_object(self, None)
}

///|
fn commit_fields(commit : Commit, key : String, m : Map[String, Json]) -> Unit {
  match commit {
    Known(hash) => m[key] = text_json(hash)
    Unknown(reason~) => {
      m[key] = Json::null()
      m[key + "_unknown"] = text_json(reason)
    }
  }
}

///|
/// The producer as a JSON object: `name`, `version`, `commit`, `module`,
/// `module_commit`; a commit that is not known is `null`, followed by
/// `commit_unknown` or `module_commit_unknown` with the reason.
pub fn Producer::to_json(self : Producer, graph : Graph) -> Json {
  let m : Map[String, Json] = Map([])
  m["name"] = text_json(self.name)
  m["version"] = text_json(self.version)
  commit_fields(self.commit, "commit", m)
  m["module"] = text_json(graph.module_name)
  commit_fields(self.module_commit, "module_commit", m)
  Json::object(m)
}

///|
/// The document `rille graph --format json` prints: the graph's JSON form
/// with `producer` after `schema`.
pub fn Graph::document(self : Graph, producer : Producer) -> Json {
  graph_object(self, Some(producer))
}
