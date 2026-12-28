// Copyright 2024 peter-jerry-ye
// SPDX-License-Identifier: MIT

///|
test "nested tokens retain order and agree with the byte parser" {
  let input =
    #|{
    #|  "a":"hello",
    #|  "x": [{"b": true}, null, 1.5, false, -0.27e+10],
    #|  "中文": [[], {}, "😀"]
    #|}
  let tokens = @jstream.parse(input.iter()).collect()
  assert_true(
    tokens
    is [
      ObjectStart,
      String("a"),
      String("hello"),
      String("x"),
      ArrayStart,
      ObjectStart,
      String("b"),
      True,
      ObjectEnd,
      Null,
      Number(1.5),
      False,
      Number(-2700000000.0),
      ArrayEnd,
      String("中文"),
      ArrayStart,
      ArrayStart,
      ArrayEnd,
      ObjectStart,
      ObjectEnd,
      String("😀"),
      ArrayEnd,
      ObjectEnd,
    ],
  )
  let parser = @jstream.Parser::new()
  let out = []
  let emit = token => out.push(token)
  let bytes = @utf8.encode(input)
  for i in 0..<bytes.length() {
    parser.consume(bytes[i:i + 1], emit)
  }
  parser.finish(emit)
  assert_eq(out, tokens)
}

///|
test "tokens are pulled lazily and only one root is parsed" {
  let mut reads = 0
  let source = "[1,2]true"
    .iter()
    .map(ch => {
      reads += 1
      ch
    })
  let tokens = @jstream.parse(source)
  assert_eq(reads, 0)
  assert_true(tokens.next() is Some(ArrayStart))
  assert_eq(reads, 1)
  assert_true(tokens.next() is Some(Number(1.0)))
  assert_eq(reads, 3)
  assert_true(tokens.collect() is [Number(2.0), ArrayEnd])
  assert_eq(reads, 5)
  assert_true(source.next() is Some('t'))
}

///|
test "complete numbers at EOF and before separators" {
  for
    (text, expected) in [
      ("0", 0.0),
      ("-23", -23.0),
      ("0.125", 0.125),
      ("1e3", 1000.0),
      ("0E-2", 0.0),
      ("-1.5E+2", -150.0),
    ] {
    let tokens = @jstream.parse(text.iter())
    guard tokens.next() is Some(Number(n)) else { fail(text) }
    assert_eq(n, expected)
    assert_true(tokens.next() is None)
  }
  assert_true(
    @jstream.parse(" \r\n[0 ,\t1e2,-2E-1]".iter()).collect()
    is [ArrayStart, Number(0.0), Number(100.0), Number(-0.2), ArrayEnd],
  )
}

///|
test "decode escapes and UTF-16 surrogate pairs" {
  let input =
    #|["\"\\\/\b\f\n\r\t", "\u0041\u2665\ud83D\uDE00"]
  assert_true(
    @jstream.parse(input.iter()).collect()
    is [ArrayStart, String("\"\\/\b\u000c\n\r\t"), String("A♥😀"), ArrayEnd],
  )
}

///|
test "malformed scalars and premature EOF end the stream" {
  for
    text in [
      "", " ", "nul", "tRue", "falsx", "-", "+1", "01", "-01", "1.", "1e", "1E+",
      "1x", "\"open", "\"\n\"", "\"\\x\"", "\"\\u00fg\"", "\"\\ud800\"", "\"\\uDC00\"",
      "\"\\uD800\\u1234\"",
    ] {
    let tokens = @jstream.parse(text.iter())
    assert_true(tokens.next() is None)
    assert_true(tokens.next() is None)
  }
}

///|
test "invalid structure preserves the prefix and never resumes" {
  for text in ["[true,]", "[true false]", "[true}", "[true", "[true,,null]"] {
    let tokens = @jstream.parse(text.iter())
    assert_true(tokens.collect() is [ArrayStart, True])
    assert_true(tokens.next() is None)
  }
  for text in ["{\"a\" 0}", "{\"a\":}"] {
    assert_true(
      @jstream.parse(text.iter()).collect() is [ObjectStart, String("a")],
    )
  }
  assert_true(
    @jstream.parse("{\"a\":\"0\",}".iter()).collect()
    is [ObjectStart, String("a"), String("0")],
  )
}

///|
test "token debugging and incomplete input" {
  let tokens = @jstream.parse("{\"a\":\"0\"}".iter())
  assert_true(tokens.next() is Some(ObjectStart))
  guard tokens.next() is Some(key) else { fail("missing key") }
  debug_inspect(key, content="String(\"a\")")
  assert_true(tokens.collect() is [String("0"), ObjectEnd])
  assert_true(@jstream.parse("{0}".iter()).collect() is [ObjectStart])
  assert_true(@jstream.parse("\"\\u00".iter()).next() is None)
}

///|
test "deep nesting does not recurse through the input" {
  let source = StringBuilder()
  for _ in 0..<10000 {
    source.write_char('[')
  }
  for _ in 0..<10000 {
    source.write_char(']')
  }
  let tokens = @jstream.parse(source.to_string().iter())
  for _ in 0..<10000 {
    assert_true(tokens.next() is Some(ArrayStart))
  }
  for _ in 0..<10000 {
    assert_true(tokens.next() is Some(ArrayEnd))
  }
  assert_true(tokens.next() is None)
}
