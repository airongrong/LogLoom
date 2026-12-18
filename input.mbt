///|
priv struct Raw {
  row : Int32
  trace : String
  span : String
  parent : String?
  service : String
  at : Int64
  duration : Int32
  status : String
}

///|
/// Only constant codes and physical line numbers may reach diagnostics.
priv suberror Invalid {
  Invalid(Int32, String)
}

///|
fn label(
  obj : Map[String, Json],
  key : String,
  row : Int32,
) -> String raise Invalid {
  guard obj.get(key) is Some(String(value)) else {
    raise Invalid(row, "identifier")
  }
  guard value.length() <= 256 && !value.trim().is_empty() else {
    raise Invalid(row, "identifier")
  }
  value
}

///|
/// Read the literal token. Never round a fractional or overflowing timestamp.
fn millis(
  obj : Map[String, Json],
  key : String,
  row : Int32,
  limit : Int64,
) -> Int64 raise Invalid {
  guard obj.get(key) is Some(Number(_, repr=Some(s))) else {
    raise Invalid(row, "time")
  }
  let n = @string.parse_int64(s[:], radix=10) catch {
    _ => raise Invalid(row, "time")
  }
  guard n >= 0L && n <= limit && n.to_string() == s else {
    raise Invalid(row, "time")
  }
  n
}

///|
fn decode(line : StringView, row : Int32) -> Raw raise Invalid {
  let value = @json.parse(
    line,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    _ => raise Invalid(row, "json")
  }
  guard value is Object(fields) else { raise Invalid(row, "object") }
  let parent = match fields.get("parent") {
    None | Some(Null) => None
    _ => Some(label(fields, "parent", row))
  }
  let status = match fields.get("status") {
    Some(String("ok")) => "ok"
    Some(String("error")) => "error"
    Some(String("unset")) => "unset"
    _ => raise Invalid(row, "status")
  }
  let trace = label(fields, "trace", row)
  let span = label(fields, "span", row)
  let service = label(fields, "service", row)
  let at = millis(fields, "at_ms", row, 9007199254740991L)
  let duration = millis(fields, "duration_ms", row, 86400000L).to_int()
  { row, trace, span, parent, service, at, duration, status, }
}

///|
fn select_trace(source : String, focus : Int32) -> Array[Raw] raise Invalid {
  guard source.length() <= 2097152 else { raise Invalid(0, "size") }
  let records : Array[Raw] = []
  let mut chosen : String? = None
  let mut row = 0
  for line in source.split("\n") {
    row += 1
    if row > 10001 {
      raise Invalid(row, "limit")
    }
    if line.trim().is_empty() {
      continue
    }
    if line.length() > 65536 || records.length() == 10000 {
      raise Invalid(row, "limit")
    }
    let event = decode(line, row)
    records.push(event)
    if row == focus || (focus == 0 && chosen is None && event.status == "error") {
      chosen = Some(event.trace)
    }
  }
  guard !records.is_empty() else { raise Invalid(0, "empty") }
  let target = match chosen {
    Some(id) => id
    None if focus == 0 => records[0].trace
    None => raise Invalid(0, "focus")
  }
  let spans = records.filter(fn(e) { e.trace == target })
  spans.sort_by(fn(a, b) {
    if a.at == b.at {
      a.row.compare(b.row)
    } else {
      a.at.compare(b.at)
    }
  })
  spans
}
