///|
test "identity atoms count UTF-8 bytes and lists keep their arity" {
  inspect(@frame.identity_atom("ü"), content="2:ü")
  inspect(@frame.identity_list("t", []), content="1:t1:0")
  inspect(
    @frame.identity_list("t", [
      @frame.identity_atom("a"),
      @frame.identity_atom(""),
    ]),
    content="1:t1:21:a0:",
  )
}

///|
test "json field readers are lenient about absent or mistyped fields" {
  let json : Json = { "s": "x", "a": [1], "n": 1 }
  assert_eq(@frame.json_string_field(json, "s"), Some("x"))
  assert_eq(@frame.json_string_field(json, "n"), None)
  assert_eq(@frame.json_array_field(json, "a").length(), 1)
  assert_eq(@frame.json_array_field(json, "s").length(), 0)
  assert_eq(@frame.json_field(Json::string("x"), "s"), None)
}

///|
test "a cursor offset never wraps" {
  assert_eq(@frame.parse_cursor_offset("0"), Some(0))
  assert_eq(@frame.parse_cursor_offset("2147483647"), Some(2147483647))
  assert_eq(@frame.parse_cursor_offset("2147483648"), None)
  assert_eq(@frame.parse_cursor_offset("99999999999"), None)
  assert_eq(@frame.parse_cursor_offset(""), None)
  assert_eq(@frame.parse_cursor_offset("-1"), None)
  assert_eq(@frame.parse_cursor_offset("1x"), None)
}
