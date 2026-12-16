# JStream

Tokenize one UTF-8 JSON document as chunks arrive. Import
`"moonbit-community/jstream/json" @jstream` in your package.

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

The parser tracks nesting and buffers incomplete strings and numbers, not
whole containers. Core validates complete scalars, so a malformed scalar may
only be reported at its delimiter or EOF. Memory depends on nesting depth and
the largest scalar; neither is capped. Object keys and string values both
emit `String` tokens. The original `parse(Iter[Char])` entry point remains
available with its original behavior.
