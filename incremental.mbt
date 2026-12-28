///|
/// One parser accepts exactly one UTF-8 JSON document.
#derive(Debug)
pub suberror ParseError {
  InvalidInput
  UnexpectedEof
  Closed
}

///|
priv enum Scan {
  Idle
  OpeningQuote
  Quoted(escaped~ : Bool)
  Numeric
  Literal(BytesView, Token)
}

///|
/// A synchronous, incremental tokenizer. Supply chunks in order, then call
/// `finish` once. Do not call the same parser from inside its callback.
struct Parser {
  stack : Array[Expected]
  partial : @buffer.Buffer
  mut scan : Scan
  mut closed : Bool
}

///|
/// Create a parser for one document. Call `finish` after the last chunk.
///
/// ```mbt check
/// test {
///   let parser = @jstream.Parser::new()
///   let tokens = []
///   let emit = token => tokens.push(token)
///   parser.consume(b"[true,1", emit)
///   assert_true(tokens is [ArrayStart, True])
///   parser.consume(b"2]", emit)
///   parser.finish(emit)
///   assert_true(tokens is [ArrayStart, True, Number(12.0), ArrayEnd])
/// }
/// ```
pub fn Parser::new() -> Parser {
  { stack: [Value], partial: @buffer.Buffer(), scan: Idle, closed: false, }
}

///|
// Borrow a whole scalar directly. Only a split token owns unfinished bytes.
fn Parser::scalar(self : Parser, tail : BytesView) -> Token raise ParseError {
  let bytes = if self.partial.is_empty() {
    tail
  } else {
    self.partial.write_bytesview(tail)
    let bytes = self.partial.to_bytes()
    self.partial.reset()
    bytes[:]
  }
  let text = @utf8.decode(bytes) catch { _ => raise InvalidInput }
  self.scan = Idle
  parse_scalar(text)
}

///|
/// Consume a borrowed chunk, emitting tokens synchronously. Empty chunks
/// are not EOF. An error closes the parser; earlier events are not rolled back.
pub fn Parser::consume(
  self : Parser,
  chunk : BytesView,
  emit : (Token) -> Unit,
) -> Unit raise ParseError {
  guard !self.closed else { raise Closed }
  self.closed = true
  for i = 0; i < chunk.length(); {
    let b = chunk[i]
    match self.scan {
      Literal(rest, token) => {
        guard b == rest[0] else { raise InvalidInput }
        if rest.length() == 1 {
          self.scan = Idle
          emit(token)
        } else {
          self.scan = Literal(rest[1:], token)
        }
        continue i + 1
      }
      OpeningQuote | Quoted(..) => {
        let (start, escaped) = match self.scan {
          Quoted(escaped~) => (i, escaped)
          _ => (i + 1, false)
        }
        let (end, escape) = for j = start, escape = escaped; j < chunk.length(); {
          let c = chunk[j]
          if !escape && c == b'"' {
            break (j, false)
          }
          guard c >= 0x20 else { raise InvalidInput }
          continue j + 1, !escape && c == b'\\'
        } nobreak {
          (j, escape)
        }
        if end == chunk.length() {
          self.partial.write_bytesview(chunk[i:])
          self.scan = Quoted(escaped=escape)
          break
        }
        emit(self.scalar(chunk[i:end + 1]))
        continue end + 1
      }
      Numeric => {
        let end = for j = i; j < chunk.length(); j = j + 1 {
          if !number_continues(chunk[j].to_char()) {
            break j
          }
        } nobreak {
          j
        }
        if end == chunk.length() {
          self.partial.write_bytesview(chunk[i:])
          break
        }
        emit(self.scalar(chunk[i:end]))
        // The delimiter still belongs to the enclosing container.
        continue end
      }
      Idle => ()
    }
    match start_token(self.stack, b.to_char()) {
      Skip => ()
      Emit(token) => emit(token)
      Literal(rest, token) => self.scan = Literal(rest, token)
      Quoted => {
        self.scan = OpeningQuote
        continue i
      }
      Numeric => {
        self.scan = Numeric
        continue i
      }
    }
    continue i + 1
  }
  self.closed = false
}

///|
/// Signal EOF. A final number may emit its token here.
pub fn Parser::finish(
  self : Parser,
  emit : (Token) -> Unit,
) -> Unit raise ParseError {
  guard !self.closed else { raise Closed }
  self.closed = true
  match self.scan {
    Numeric => emit(self.scalar(b""))
    Idle => ()
    _ => raise UnexpectedEof
  }
  guard self.stack.is_empty() else { raise UnexpectedEof }
}
