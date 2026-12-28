///|
test "write a hand-built token stream including empty containers" {
  let tokens : Array[@jstream.Token] = [
    ObjectStart,
    String("a"),
    ArrayStart,
    ObjectStart,
    ObjectEnd,
    ArrayStart,
    ArrayEnd,
    True,
    False,
    Null,
    Number(-1.25),
    ArrayEnd,
    String("a"),
    String("second"),
    ObjectEnd,
  ]
  assert_eq(
    @jstream.stringify(tokens.iter()),
    "{\"a\":[{},[],true,false,null,-1.25],\"a\":\"second\"}",
  )
}

///|
test "read, write, and read escaped keys and scalar values" {
  for
    input in [
      "null", "true", "-1.5E+2", "\"中文😀\"", "[[],{}]", "{\"a\\n\\\"\":\"\\t\\u0000\\\\😀\",\"b\":[1,null]}",
    ] {
    let tokens = @jstream.parse(input.iter()).collect()
    let encoded = @jstream.stringify(tokens.iter())
    let parser = @jstream.Parser::new()
    let decoded = []
    let emit = token => decoded.push(token)
    parser.consume(@utf8.encode(encoded), emit)
    parser.finish(emit)
    assert_eq(decoded, tokens)
  }
}

///|
test "the first chunk is written before the next token is pulled" {
  let mut reads = 0
  let tokens : Array[@jstream.Token] = [ArrayStart, True, Null, ArrayEnd]
  let input = tokens
    .iter()
    .map(token => {
      reads += 1
      token
    })
  let out = StringBuilder()
  @jstream.stringify_to(input, chunk => {
    if out.is_empty() {
      assert_eq(reads, 1)
      assert_eq(chunk, "[")
    }
    out.write_string(chunk)
  })
  assert_eq(out.to_string(), "[true,null]")
}

///|
priv suberror SinkError {
  Stopped
}

///|
test "a sink failure stops consumption immediately" {
  let tokens : Array[@jstream.Token] = [ArrayStart, Null, ArrayEnd]
  let input = tokens.iter()
  try @jstream.stringify_to(input, _ => raise Stopped) catch {
    Stopped => ()
    _ => fail("lost the sink error")
  } noraise {
    _ => fail("sink failure ignored")
  }
  assert_true(input.next() is Some(Null))
}

///|
test "reject malformed events, dangling keys and multiple roots" {
  let invalid : Array[Array[@jstream.Token]] = [
    [],
    [ArrayEnd],
    [ObjectEnd],
    [ArrayStart],
    [ObjectStart],
    [True, False],
    [ObjectStart, True, Null, ObjectEnd],
    [ObjectStart, String("key"), ObjectEnd],
    [ObjectStart, String("key"), ArrayEnd],
    [ArrayStart, ObjectEnd],
    [ObjectStart, ArrayEnd],
    [ObjectStart, String("key"), Null, Number(1.0), ObjectEnd],
    [Null, ArrayStart, ArrayEnd],
  ]
  for tokens in invalid {
    try @jstream.stringify(tokens.iter()) catch {
      @jstream.InvalidToken | @jstream.IncompleteDocument => ()
      _ => fail("unexpected error")
    } noraise {
      _ => fail("accepted an invalid token stream")
    }
  }
}

///|
test "non-finite numbers cannot silently become JSON strings or null" {
  for n in [1.0 / 0.0, -1.0 / 0.0, 0.0 / 0.0] {
    let tokens : Array[@jstream.Token] = [Number(n)]
    try @jstream.stringify(tokens.iter()) catch {
      @jstream.NonFiniteNumber => ()
      _ => fail("unexpected error")
    } noraise {
      _ => fail("accepted a non-finite number")
    }
  }
}

///|
test "deep containers are iterative in both directions" {
  let input = "[".repeat(10000) + "0" + "]".repeat(10000)
  assert_eq(@jstream.stringify(@jstream.parse(input.iter())), input)
}
