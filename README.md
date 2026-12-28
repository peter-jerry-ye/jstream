# JStream

Read JSON tokens from UTF-8 chunks or a character iterator. Import
`"moonbit-community/jstream/json" @jstream` in your package. Both interfaces
emit the same tokens for valid input. Object keys and string values both emit
`String`. Numbers use `Double` and can lose precision.

## Validate a UTF-8 document as chunks arrive

```mbt
let parser = @jstream.Parser::new()
let emit = token => println(token)
parser.consume(b"[true,1", emit)
parser.consume(b"2]", emit)
parser.finish(emit)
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

```mbt
let tokens = @jstream.parse("[true,12]".iter())
for token in tokens {
  println(token)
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
