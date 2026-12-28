///|
test "emit before EOF, retain incomplete numbers, reprocess their delimiters" {
  let parser = @jstream.Parser::new()
  let tokens = []
  let emit = t => tokens.push(t)
  parser.consume(b"[true,1", emit)
  assert_true(tokens is [ArrayStart, True])
  parser.consume(b"", emit)
  parser.consume(b"2e", emit)
  assert_true(tokens is [ArrayStart, True])
  parser.consume(b"+1]", emit)
  assert_true(tokens is [ArrayStart, True, Number(120.0), ArrayEnd])
  parser.finish(emit)
}

///|
test "every byte boundary, including UTF-8, escaped quotes and surrogate pairs" {
  let data = b"{\"k\":[\"\xe4\xb8\xad\\\"\\\\\\uD83D\\uDE00\",-1.25e+2,false,null,{},[]]}"
  for cut in 0..<=data.length() {
    let p = @jstream.Parser::new()
    let out = []
    let emit = t => out.push(t)
    p.consume(data[:cut], emit)
    p.consume(b"", emit)
    p.consume(data[cut:], emit)
    p.finish(emit)
    assert_true(
      out
      is [
        ObjectStart,
        String("k"),
        ArrayStart,
        String("中\"\\😀"),
        Number(-125.0),
        False,
        Null,
        ObjectStart,
        ObjectEnd,
        ArrayStart,
        ArrayEnd,
        ArrayEnd,
        ObjectEnd,
      ],
    )
  }
}

///|
test "flush a root number once and close the parser" {
  let p = @jstream.Parser::new()
  let out = []
  let emit = t => out.push(t)
  p.consume(b"-42", emit)
  assert_true(out.is_empty())
  p.finish(emit)
  assert_true(out is [Number(-42.0)])
  try p.finish(emit) catch {
    Closed => ()
    _ => fail("expected Closed")
  } noraise {
    _ => fail("second finish accepted")
  }
  assert_eq(out.length(), 1)
}

///|
test "stream many chunks without collecting tokens or recursively walking containers" {
  let p = @jstream.Parser::new()
  let mut count = 0
  let emit = _ => count += 1
  for _ in 0..<2048 {
    p.consume(b"[", emit)
  }
  assert_eq(count, 2048)
  for _ in 0..<4096 {
    p.consume(b"\"value\",", emit)
  }
  p.consume(b"null", emit)
  assert_eq(count, 2048 + 4096 + 1)
  for _ in 0..<2048 {
    p.consume(b"]", emit)
  }
  p.finish(emit)
  assert_eq(count, 8193)
}

///|
test "one token can span many chunks without retaining the input" {
  let p = @jstream.Parser::new()
  let out = []
  let emit = t => out.push(t)
  let data = b"[\"a\\\"b\\\\c\xe4\xb8\xad\",true,12.5e-1]"
  for i in 0..<data.length() {
    p.consume(data[i:i + 1], emit)
  }
  p.finish(emit)
  assert_true(
    out is [ArrayStart, String("a\"b\\c中"), True, Number(1.25), ArrayEnd],
  )
}

///|
test "invalid number suffix rejects the scalar before emission" {
  let p = @jstream.Parser::new()
  let out = []
  let emit = t => out.push(t)
  p.consume(b"[1,2", emit)
  try p.consume(b"x]", emit) catch {
    InvalidInput => ()
    _ => fail("expected InvalidInput")
  } noraise {
    _ => fail("invalid suffix accepted")
  }
  assert_true(out is [ArrayStart, Number(1.0)])
  try p.finish(emit) catch {
    Closed => ()
    _ => fail("expected Closed")
  } noraise {
    _ => fail("failed parser accepted EOF")
  }
}

///|
test "unfinished containers and strings report unexpected EOF" {
  for data in [b"[true", b"{\"key\":", b"\"unfinished", b"nu"] {
    let p = @jstream.Parser::new()
    p.consume(data, _ => ())
    try p.finish(_ => ()) catch {
      UnexpectedEof => ()
      _ => fail("expected UnexpectedEof")
    } noraise {
      _ => fail("accepted truncated document")
    }
  }
}

///|
test "reject malformed documents even with one-byte chunks" {
  let bad : ReadOnlyArray[Bytes] = [
    b"", b" ", b"nu", b"nulx", b"true false", b"[", b"[1,]", b"[1 2]", b"{\"x\":}",
    b"{\"x\":1,}", b"{1:true}", b"{\"a\"0}", b"1e", b"01", b"\"\\x\"", b"\"abc",
    b"\"\\uD800\"", b"\"\\uDC00\"", b"\"\xf0\x9f\"", b"\"\n\"", b"\"\xc0\xaf\"",
    b"\"\xed\xa0\x80\"", b"\"\xf4\x90\x80\x80\"",
  ]
  for bytes in bad {
    let p = @jstream.Parser::new()
    try {
      for i in 0..<bytes.length() {
        p.consume(bytes[i:i + 1], _ => ())
      }
      p.finish(_ => ())
    } catch {
      InvalidInput | UnexpectedEof => ()
      _ => fail("unexpected parser error")
    } noraise {
      _ => fail("accepted malformed input: \{repr(bytes)}")
    }
    try p.consume(b"null", _ => ()) catch {
      Closed => ()
      _ => fail("expected Closed")
    } noraise {
      _ => fail("parser reopened after failure")
    }
  }
}
