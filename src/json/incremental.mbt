///|
/// One parser accepts exactly one UTF-8 JSON document.
#derive(Debug)
pub suberror ParseError {
  InvalidInput
  UnexpectedEof
  Closed
}

///|
priv enum Expected {
  Value
  FirstElement
  ArraySeparator
  FirstKey
  Key
  Colon
  ObjectSeparator
}

///|
priv enum Scan {
  Idle
  OpeningQuote
  Quoted(escaped~ : Bool)
  Numeric
  Literal(BytesView, T)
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
pub fn Parser::new() -> Parser {
  { stack: [Value], partial: @buffer.Buffer(), scan: Idle, closed: false, }
}

///|
// Only a complete string (including its quotes) or number reaches Core.
// Containers are never materialized. A split token owns its unfinished bytes.
fn Parser::scalar(self : Parser, tail : BytesView) -> T raise ParseError {
  let text = if self.partial.is_empty() {
    @utf8.decode(tail) catch {
      _ => raise InvalidInput
    }
  } else {
    self.partial.write_bytesview(tail)
    let bytes = self.partial.to_bytes()
    self.partial.reset()
    @utf8.decode(bytes) catch {
      _ => raise InvalidInput
    }
  }
  let value = @scalar.parse(text) catch { _ => raise InvalidInput }
  self.scan = Idle
  match value {
    String(s) => String(s)
    Number(n, ..) => Number(n)
    _ => raise InvalidInput
  }
}

///|
/// Consume a borrowed chunk, emitting tokens synchronously. Empty chunks
/// are not EOF. An error closes the parser; earlier events are not rolled back.
pub fn Parser::consume(
  self : Parser,
  chunk : BytesView,
  emit : (T) -> Unit,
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
          match chunk[j] {
            b'0'..<=b'9' | b'.' | b'e' | b'E' | b'+' | b'-' => ()
            _ => break j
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
    if b is (b' ' | b'\t' | b'\r' | b'\n') {
      continue i + 1
    }
    guard self.stack.pop() is Some(expected) else { raise InvalidInput }
    match (expected, b) {
      (FirstElement | ArraySeparator, b']') => emit(ArrayEnd)
      (FirstKey | ObjectSeparator, b'}') => emit(ObjectEnd)
      (ArraySeparator, b',') => {
        self.stack.push(ArraySeparator)
        self.stack.push(Value)
      }
      (ObjectSeparator, b',') => self.stack.push(Key)
      (FirstKey | Key, b'"') => {
        self.stack.push(Colon)
        self.scan = OpeningQuote
        continue i
      }
      (Colon, b':') => {
        self.stack.push(ObjectSeparator)
        self.stack.push(Value)
      }
      (FirstElement | Value, _) => {
        if expected is FirstElement {
          self.stack.push(ArraySeparator)
        }
        match b {
          b'[' => {
            self.stack.push(FirstElement)
            emit(ArrayStart)
          }
          b'{' => {
            self.stack.push(FirstKey)
            emit(ObjectStart)
          }
          b'"' => {
            self.scan = OpeningQuote
            continue i
          }
          b't' => self.scan = Literal(b"rue", True)
          b'f' => self.scan = Literal(b"alse", False)
          b'n' => self.scan = Literal(b"ull", Null)
          b'-' | b'0'..<=b'9' => {
            self.scan = Numeric
            continue i
          }
          _ => raise InvalidInput
        }
      }
      _ => raise InvalidInput
    }
    continue i + 1
  }
  self.closed = false
}

///|
/// Signal EOF. A final number may emit its token here.
pub fn Parser::finish(
  self : Parser,
  emit : (T) -> Unit,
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
