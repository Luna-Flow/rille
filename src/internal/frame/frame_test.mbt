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

///|
test "the frame reader reads exactly what the writer wrote" {
  let text = @frame.identity_list("t", [
    @frame.identity_atom("ü"),
    @frame.identity_atom(""),
  ])
  let reader = @frame.FrameReader::new(text)
  assert_eq(reader.list("t"), Some(2))
  assert_eq(reader.atom(), Some("ü"))
  assert_eq(reader.atom(), Some(""))
  assert_true(reader.at_end())
  assert_eq(reader.atom(), None)
  for bad in ["01:a", "2:a", ":a", "1a", "-1:a", "1234567890:a", "1:"] {
    assert_eq(@frame.FrameReader::new(bad).atom(), None)
  }
  // A length that ends inside a multi-byte character.
  assert_eq(@frame.FrameReader::new("1:ü").atom(), None)
  assert_eq(@frame.FrameReader::new("1:x").list("y"), None)
  assert_eq(@frame.FrameReader::new("1:t2:-1").list("t"), None)
}

///|
test "frame integers are canonical and never overflow" {
  assert_eq(@frame.parse_frame_int("0"), Some(0))
  assert_eq(@frame.parse_frame_int("-7"), Some(-7))
  assert_eq(@frame.parse_frame_int("2147483647"), Some(2147483647))
  assert_eq(@frame.parse_frame_int("-2147483648"), Some(-2147483648))
  for
    bad in [
      "", "-", "-0", "00", "07", "+7", "2147483648", "-2147483649", "99999999999",
      "1 ", "1e3",
    ] {
    assert_eq(@frame.parse_frame_int(bad), None)
  }
}
