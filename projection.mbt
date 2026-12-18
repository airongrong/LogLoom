///|
/// No arbitrary input strings are stored in a successful report.
#derive(ToJson)
priv struct Event {
  id : Int32
  parent : Int32
  service : Int32
  offset_ms : Int32
  duration_ms : Int32
  status : String
  outside_parent : Bool
}

///|
/// Check the parent graph without using the call stack, even for a 10k span chain.
fn check_graph(events : Array[Event], spans : Array[Raw]) -> Unit raise Invalid {
  // 0 unseen, 1 on the current path, 2 complete. Slot zero is the root sentinel.
  let mark = Array::make(events.length() + 1, 0)
  for event in events {
    let mut id = event.id
    while id > 0 && mark[id] == 0 {
      mark[id] = 1
      id = events[id - 1].parent
    }
    if id > 0 && mark[id] == 1 {
      raise Invalid(spans[id - 1].row, "cycle")
    }
    id = event.id
    while id > 0 && mark[id] == 1 {
      mark[id] = 2
      id = events[id - 1].parent
    }
  }
}

///|
fn intern_id(table : Map[String, Int32], name : String) -> Int32 {
  match table.get(name) {
    Some(n) => n
    None => {
      let n = table.length() + 1
      table[name] = n
      n
    }
  }
}

///|
fn build_report(
  source : String,
  focus : Int32,
  quantum : Int32,
) -> Json raise Invalid {
  guard quantum == 1 || quantum == 10 || quantum == 100 else {
    raise Invalid(0, "precision")
  }
  let spans = select_trace(source, focus)
  let base = spans[0].at
  let ids : Map[String, Int32] = Map([])
  let services : Map[String, Int32] = Map([])
  let missing : Map[String, Int32] = Map([])
  let events : Array[Event] = []
  for i, s in spans {
    if ids.contains(s.span) {
      raise Invalid(s.row, "duplicate")
    }
    ids[s.span] = i + 1
  }
  for i, s in spans {
    let delta = s.at - base
    guard delta <= 86400000L else { raise Invalid(s.row, "range") }
    let parent = match s.parent {
      None => 0
      Some(k) =>
        match ids.get(k) {
          Some(p) => p
          None => -intern_id(missing, k)
        }
    }
    let outside_parent = if parent > 0 {
      let p = spans[parent - 1]
      s.at < p.at || s.at + s.duration.to_int64() > p.at + p.duration.to_int64()
    } else {
      false
    }
    events.push({
      id: i + 1,
      parent,
      service: intern_id(services, s.service),
      offset_ms: delta.to_int() / quantum * quantum,
      duration_ms: (s.duration + quantum - 1) / quantum * quantum,
      status: s.status,
      outside_parent,
    })
  }
  check_graph(events, spans)
  {
    "format": "logloom/1",
    "quantum_ms": quantum,
    "services": services.length(),
    "missing_parents": missing.length(),
    "events": events,
  }
}

///|
/// focus = physical row (zero for auto), quantum = 1, 10 or 100 milliseconds.
/// Returns either a minimal timeline or a public error code, never partial data.
#export_name("project")
pub fn project(source : String, focus : Int32, quantum : Int32) -> String {
  let report : Json = build_report(source, focus, quantum) catch {
    Invalid(row, code) => { "error": code, "line": row }
  }
  report.stringify()
}
