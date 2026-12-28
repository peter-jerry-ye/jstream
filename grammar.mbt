// Copyright 2024 peter-jerry-ye
// SPDX-License-Identifier: MIT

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
priv enum TokenStart {
  Skip
  Emit(Token)
  Literal(BytesView, Token)
  Quoted
  Numeric
}

///|
// Both readers pop exactly one expectation for each non-space token or
// separator. After a comma the next key or element is mandatory.
fn start_token(
  stack : Array[Expected],
  ch : Char,
) -> TokenStart raise ParseError {
  if ch is (' ' | '\t' | '\r' | '\n') {
    return Skip
  }
  guard stack.pop() is Some(expected) else { raise InvalidInput }
  match (expected, ch) {
    (FirstElement | ArraySeparator, ']') => Emit(ArrayEnd)
    (FirstKey | ObjectSeparator, '}') => Emit(ObjectEnd)
    (ArraySeparator, ',') => {
      stack.push(ArraySeparator)
      stack.push(Value)
      Skip
    }
    (ObjectSeparator, ',') => {
      stack.push(Key)
      Skip
    }
    (FirstKey | Key, '"') => {
      stack.push(Colon)
      Quoted
    }
    (Colon, ':') => {
      stack.push(ObjectSeparator)
      stack.push(Value)
      Skip
    }
    (FirstElement | Value, _) => {
      if expected is FirstElement {
        stack.push(ArraySeparator)
      }
      match ch {
        '[' => {
          stack.push(FirstElement)
          Emit(ArrayStart)
        }
        '{' => {
          stack.push(FirstKey)
          Emit(ObjectStart)
        }
        '"' => Quoted
        't' => Literal(b"rue", True)
        'f' => Literal(b"alse", False)
        'n' => Literal(b"ull", Null)
        '-' | '0'..<='9' => Numeric
        _ => raise InvalidInput
      }
    }
    _ => raise InvalidInput
  }
}

///|
// Only isolate the lexeme here. Core checks sign, fraction and exponent
// placement. Reject an invalid suffix before publishing the number.
fn number_continues(ch : Char) -> Bool raise ParseError {
  match ch {
    '0'..<='9' | '.' | 'e' | 'E' | '+' | '-' => true
    ' ' | '\t' | '\r' | '\n' | ',' | ']' | '}' => false
    _ => raise InvalidInput
  }
}

///|
// Core sees only a single number or quoted string, never a container.
fn parse_scalar(text : String) -> Token raise ParseError {
  let value = @scalar.parse(text) catch { _ => raise InvalidInput }
  match value {
    String(s) => String(s)
    Number(n, ..) => Number(n)
    _ => raise InvalidInput
  }
}
