# JStream

Read JSON tokens from UTF-8 chunks or a character iterator, and write them
back as compact JSON. Add this import to `moon.pkg`.

```moonbit
import {
  "moonbit-community/jstream",
}
```

Both interfaces emit `@jstream.Token` values. Object keys and string values
both emit `String`. Numbers use `Double` and can lose precision. Tokens support
equality and debug output. Use `repr(token)` for diagnostics.

## Validate a UTF-8 document as chunks arrive

```mbt check
test "count events as they arrive" {
  let parser = @jstream.Parser::new()
  let mut count = 0
  let emit = (_ : @jstream.Token) => count += 1
  parser.consume(b"[true,1", emit)
  assert_eq(count, 2)
  parser.consume(b"2]", emit)
  parser.finish(emit)
  assert_eq(count, 4)
}
```

The first call emits `ArrayStart` and `True`. The second emits `Number(12)`
and `ArrayEnd`. No per-byte calls or intermediate token arrays are required.

* Pass a `BytesView` for each read. The parser borrows it only until
  `consume` returns. Empty chunks do not signal EOF.
* Call `finish` once at EOF, even if the last chunk emitted a token. A root
  number may be emitted here because its last digit is not a delimiter.
* Callbacks run synchronously. Do not re-enter the same parser. Events already
  delivered are provisional until `finish` succeeds. Start a new parser after
  an error or successful completion.

An invalid token or extra root value raises `InvalidInput`. An open container
or unfinished string at EOF raises `UnexpectedEof`. Reusing a finished or failed
parser raises `Closed`.

## Pull tokens from a character iterator

```mbt check
test "pull a value" {
  let tokens : Iter[@jstream.Token] = @jstream.parse("[true,12]".iter())
  assert_true(tokens.next() is Some(ArrayStart))
  assert_true(tokens.collect() is [True, Number(12.0), ArrayEnd])
}
```

`parse` reads on demand and stops after one value. A number can read one
delimiter ahead. Malformed input ends the iterator silently, leaving earlier
tokens visible. Use the byte parser and call `finish` when trailing input or
truncation must be reported.

Both interfaces keep a stack for nested containers and buffer the current
string or number. Core validates these scalars once complete, so errors can
surface at the delimiter or EOF. Memory grows with nesting depth and the
largest scalar. Neither has a configured limit.

## Write one JSON document

Use `stringify` for a complete string, or `stringify_to` to receive fragments
as tokens are pulled. Both accept an iterator of tokens, including tokens
that you construct directly.

```mbt check
test "write generated events" {
  let events : Array[@jstream.Token] = [
    ObjectStart, String("ok"), True, ObjectEnd,
  ]
  assert_eq(@jstream.stringify(events.iter()), "{\"ok\":true}")
}
```

```mbt check
test "write fragments to a sink" {
  let out = StringBuilder()
  let tokens = @jstream.parse("[1, true]".iter())
  @jstream.stringify_to(tokens, part => out.write_string(part))
  assert_eq(out.to_string(), "[1,true]")
}
```

The writer tracks open containers, inserts separators and escapes strings.
It preserves member order and duplicate keys. Numbers are formatted from
their `Double` values, so original spellings can change. A sink may receive
partial output before an error. If it raises, the error propagates immediately
and the writer stops pulling tokens.

Each call requires one complete value. Invalid structure raises
`InvalidToken`, an unfinished or empty stream raises `IncompleteDocument`,
and NaN or infinity raises `NonFiniteNumber`. Validation covers only the
tokens supplied. Use the byte parser with `finish` to validate source text
that could contain trailing values.

## Migrating from the json subpackage

Import `moonbit-community/jstream` at the module root and use
`@jstream.Token` in place of `@json.T`. Use `repr` for diagnostics and
`stringify` for JSON output. The token type no longer implements `Show`.
