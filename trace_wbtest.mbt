///|
let first =
  #|{"span":"aa","trace":"private","service":"x","at_ms":987654321000,"duration_ms":42,"status":"ok","other":{"secret":"DO_NOT_COPY"}}

///|
let child =
  #|{"span":"bb","parent":"aa","trace":"private","service":"x","at_ms":987654321015,"duration_ms":37,"status":"error"}

///|
let other =
  #|{"span":"aa","trace":"other","service":"y","at_ms":0,"duration_ms":1,"status":"ok"}

///|
fn expect_error(
  data : String,
  code : String,
  row : Int32,
  focus~ : Int32 = 0,
  quantum~ : Int32 = 1,
) -> Unit raise {
  let expected : Json = { "error": code, "line": row }
  assert_eq(project(data, focus, quantum), expected.stringify())
}

///|
test "exact contract: CRLF, out of order, repeated service and late exit" {
  let out = project(other + "\r\n" + child + "\r\n" + first + "\r\n", 0, 10)
  let expected =
    #|{"format":"logloom/1","quantum_ms":10,"services":1,"missing_parents":0,"events":[{"id":1,"parent":0,"service":1,"offset_ms":0,"duration_ms":50,"status":"ok","outside_parent":false},{"id":2,"parent":1,"service":1,"offset_ms":10,"duration_ms":40,"status":"error","outside_parent":true}]}
  assert_eq(out, expected)
}

///|
test "physical row selection and isolation" {
  assert_eq(project(other + "\n\n" + child, 1, 1), project(other, 0, 1))
  assert_eq(project(other + "\n\n" + child, 3, 1), project(child, 0, 1))
  expect_error(other + "\n\n" + child, "focus", 0, focus=2)
}

///|
test "empty and invalid lines are not reflected" {
  expect_error("\n  ", "empty", 0)
  expect_error(first + "\n{secret", "json", 2)
  expect_error("[]", "object", 1)
  expect_error("{\"x\":1,\"x\":2}", "json", 1)
  expect_error(first, "precision", 0, quantum=0)
}

///|
test "orphan references are local aliases" {
  let out = project(child, 0, 1)
  assert_true(out.contains("\"missing_parents\":1"))
  assert_true(out.contains("\"parent\":-1"))
  assert_false(out.contains("aa"))
}

///|
test "reject duplicate and cyclic span graphs" {
  expect_error(first + "\n" + first, "duplicate", 2)
  let root =
    #|{"trace":"private","span":"aa","parent":"bb","at_ms":1,"duration_ms":1,"status":"ok","service":"u"}
  let tail =
    #|{"trace":"private","span":"bb","parent":"aa","at_ms":2,"duration_ms":1,"status":"ok","service":"v"}
  expect_error(root + "\n" + tail, "cycle", 1)
}

///|
test "strict bounds on identifiers, status and time" {
  expect_error("{\"status\":\"SECRET\"}", "status", 1)
  expect_error("{\"status\":\"ok\"}", "identifier", 1)
  for
    value in [
      "-1", "1.0000000000000001", "1e20", "9007199254740992", "null", "true",
    ] {
    let bad =
      $|{"span":"a","trace":"t","service":"x","at_ms":\{value},"duration_ms":0,"status":"ok"}
    expect_error(bad, "time", 1)
  }
  expect_error(String::make(65537, 'a'), "limit", 1)
}

///|
test "id replacement and time translation leave the projection unchanged" {
  let renamed =
    #|{"trace":"other","span":"雪","parent":null,"service":"🌘","at_ms":0,"duration_ms":42,"status":"ok","unexpected":"SENSITIVE"}
  assert_eq(project(first, 0, 1), project(renamed, 0, 1))
}

///|
test "another request cannot supply a missing parent" {
  // The other request has span aa, but its child belongs to a different trace.
  assert_eq(project(other + "\n" + child, 0, 1), project(child, 0, 1))
}

///|
test "equal starts keep input order and late parent resolves" {
  let before =
    #|{"span":"bb","trace":"private","service":"y","at_ms":987654321000,"parent":"aa","duration_ms":0,"status":"unset"}
  let report = project(before + "\n" + first, 0, 100)
  assert_true(report.contains("\"id\":1,\"parent\":2,\"service\":1"))
  assert_true(report.contains("\"duration_ms\":0,\"status\":\"unset\""))
  assert_false(report.contains("\"outside_parent\":true"))
}

///|
test "a later syntactic error invalidates even an explicit selection" {
  expect_error(first + "\n\n{", "json", 3, focus=1)
}
