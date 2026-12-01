// The JSON document, schema `rille.graph/0`. Fields are written in a fixed
// order, so equal graphs print equal text.

///|
/// Name and version of the JSON document.
pub let schema_version : String = "rille.graph/0"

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
    If(cond~) | Guard(cond~) | While(cond~) => m["cond"] = text_json(cond)
    Match(scrutinee~) => m["scrutinee"] = text_json(scrutinee)
    Arm(pattern~, arm_guard~) => {
      m["pattern"] = text_json(pattern)
      match arm_guard {
        Some(g) => m["guard"] = text_json(g)
        None => ()
      }
    }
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
/// The graph as the JSON document of schema `rille.graph/0`.
pub impl ToJson for Graph with fn to_json(self) {
  let m : Map[String, Json] = Map([])
  m["schema"] = text_json(schema_version)
  m["module"] = text_json(self.module_name)
  m["package"] = text_json(self.package_path)
  m["entry"] = text_json(self.entry)
  m["depth"] = Json::number(self.depth.to_double())
  m["root"] = text_json("\{self.root().id}")
  m["nodes"] = Json::array(self.nodes.map(node => node.to_json()))
  Json::object(m)
}
