// Copyright 2024 peter-jerry-ye
// SPDX-License-Identifier: MIT

///|
priv enum State {
  ExpectValue
  ExpectString(mut state~ : ParseString, buffer~ : StringBuilder)
  ExpectObject(mut state~ : ParseObject)
  ExpectArray(mut state~ : ParseArray)
  ExpectTrue(mut expectation~ : ArrayView[Char])
  ExpectFalse(mut expectation~ : ArrayView[Char])
  ExpectNull(mut expectation~ : ArrayView[Char])
  ExpectNumber(mut state~ : ParseNumber, buffer~ : StringBuilder)
}

///|
priv enum ParseString {
  ExpectCharPoint
  ExpectEscapedChar
  ExpectHex(mut len~ : Int32, mut value~ : Int32)
}

///|
priv enum ParseNumber {
  ExpectDigit
  ExpectDigitOrFractionOrExponentOrEnd
  ExpectFractionOrExponentOrEnd
  ExpectFractionDigit
  ExpectFractionDigitOrExponentOrEnd
  ExpectExponentSignOrDigit
  ExpectExponentDigit
  ExpectExponentDigitOrEnd
}

///|
priv enum ParseObject {
  ExpectEndOrFieldName
  ExpectEndOrNext
  ExpectFieldName
  ExpectFieldValue
}

///|
priv enum ParseArray {
  ExpectEndOrNext
  ExpectEndOrValue
}

///|
priv suberror Err {
  Err
}

///|
fn is_white_space(char : Char) -> Bool {
  match char {
    ' ' | '\n' | '\r' | '\t' => true
    _ => false
  }
}

///|
/// Parses a JSON string and generates an iterator of JSON tokens.
/// 
/// # Parameters
/// 
/// - `string` : An iterator of characters representing the JSON string to be parsed.
/// 
/// # Returns
/// 
/// - An iterator of JSON tokens (`Iter[T]`).
/// 
/// # Examples
/// 
/// ```mbt check
/// test "parse" {
///   (
///     #|{
///     #|  "a":"hello",
///     #|  "x": [{"b": true}, null, 1.5, false, -0.27e+10]
///     #|}
///   ).iter()
///   |> @json.parse
///   |> Iter::take(10)
///   |> Iter::collect
///   |> debug_inspect(
///     content=(
///       #|[
///       #|  ObjectStart,
///       #|  String("a"),
///       #|  String("hello"),
///       #|  String("x"),
///       #|  ArrayStart,
///       #|  ObjectStart,
///       #|  String("b"),
///       #|  True,
///       #|  ObjectEnd,
///       #|  Null,
///       #|]
///     ),
///   )
/// }
/// ```
pub fn parse(string : Iter[Char]) -> Iter[T] {
  let true_str = ['t', 'r', 'u', 'e']
  let false_str = ['f', 'a', 'l', 's', 'e']
  let null_str = ['n', 'u', 'l', 'l']
  let stack = @deque.from_array([ExpectValue])
  // A number consumes a delimiter that must be processed on the next pull.
  let mut pending : Char? = None
  let mut done = false
  Iter(() => {
    if done {
      return None
    }
    for ;; {
      let char = match pending {
        Some(c) => {
          pending = None
          c
        }
        None => {
          guard string.next() is Some(c) else {
            done = true
            return None
          }
          c
        }
      }
      try {
        for current = stack.back() {
          match current {
            None => raise Err
            Some(ExpectValue) =>
              match char {
                't' => {
                  ignore(stack.pop_back())
                  stack.push_back(ExpectTrue(expectation=true_str[1:]))
                }
                'f' => {
                  ignore(stack.pop_back())
                  stack.push_back(ExpectFalse(expectation=false_str[1:]))
                }
                'n' => {
                  ignore(stack.pop_back())
                  stack.push_back(ExpectNull(expectation=null_str[1:]))
                }
                '[' => {
                  ignore(stack.pop_back())
                  stack.push_back(ExpectArray(state=ExpectEndOrValue))
                  return Some(ArrayStart)
                }
                '{' => {
                  ignore(stack.pop_back())
                  stack.push_back(ExpectObject(state=ExpectEndOrFieldName))
                  return Some(ObjectStart)
                }
                '"' => {
                  ignore(stack.pop_back())
                  stack.push_back(
                    ExpectString(state=ExpectCharPoint, buffer=StringBuilder()),
                  )
                }
                '-' => {
                  ignore(stack.pop_back())
                  let buffer = StringBuilder()
                  buffer.write_char('-')
                  stack.push_back(ExpectNumber(state=ExpectDigit, buffer~))
                }
                '0' => {
                  ignore(stack.pop_back())
                  let buffer = StringBuilder()
                  buffer.write_char('0')
                  stack.push_back(
                    ExpectNumber(state=ExpectFractionOrExponentOrEnd, buffer~),
                  )
                }
                _ =>
                  if char <= '9' && char >= '1' {
                    ignore(stack.pop_back())
                    let buffer = StringBuilder()
                    buffer.write_char(char)
                    stack.push_back(
                      ExpectNumber(
                        state=ExpectDigitOrFractionOrExponentOrEnd,
                        buffer~,
                      ),
                    )
                  } else if !is_white_space(char) {
                    raise Err
                  }
              }
            Some(ExpectString(state~, buffer~) as expect) =>
              match state {
                ExpectCharPoint =>
                  if char == '\\' {
                    expect.state = ExpectEscapedChar
                  } else if char == '"' {
                    ignore(stack.pop_back())
                    return Some(String(buffer.to_string()))
                  } else if char < ' ' {
                    raise Err
                  } else {
                    buffer.write_char(char)
                  }
                ExpectEscapedChar =>
                  match char {
                    '"' => {
                      buffer.write_char('"')
                      expect.state = ExpectCharPoint
                    }
                    '\\' => {
                      buffer.write_char('\\')
                      expect.state = ExpectCharPoint
                    }
                    '/' => {
                      buffer.write_char('/')
                      expect.state = ExpectCharPoint
                    }
                    'b' => {
                      buffer.write_char('\b')
                      expect.state = ExpectCharPoint
                    }
                    'f' => {
                      buffer.write_char('\u000c')
                      expect.state = ExpectCharPoint
                    }
                    'n' => {
                      buffer.write_char('\n')
                      expect.state = ExpectCharPoint
                    }
                    'r' => {
                      buffer.write_char('\r')
                      expect.state = ExpectCharPoint
                    }
                    't' => {
                      buffer.write_char('\t')
                      expect.state = ExpectCharPoint
                    }
                    'u' => expect.state = ExpectHex(len=4, value=0)
                    _ => raise Err
                  }
                ExpectHex(..) as exp => {
                  if char >= '0' && char <= '9' {
                    exp.value = (exp.value << 4) | (char.to_int() - 0x30)
                  } else if char >= 'a' && char <= 'f' {
                    exp.value = (exp.value << 4) | (char.to_int() - 0x61 + 0xa)
                  } else if char >= 'A' && char <= 'F' {
                    exp.value = (exp.value << 4) | (char.to_int() - 0x41 + 0xa)
                  } else {
                    raise Err
                  }
                  exp.len -= 1
                  if exp.len == 0 {
                    expect.buffer.write_char(exp.value.unsafe_to_char())
                    expect.state = ExpectCharPoint
                  }
                }
              }
            Some(ExpectArray(state~) as expect) =>
              match state {
                ExpectEndOrValue =>
                  if char == ']' {
                    ignore(stack.pop_back())
                    return Some(ArrayEnd)
                  } else if !is_white_space(char) {
                    expect.state = ExpectEndOrNext
                    stack.push_back(ExpectValue)
                    continue stack.back()
                  }
                ExpectEndOrNext =>
                  if char == ']' {
                    ignore(stack.pop_back())
                    return Some(ArrayEnd)
                  } else if char == ',' {
                    stack.push_back(ExpectValue)
                  } else if !is_white_space(char) {
                    raise Err
                  }
              }
            Some(ExpectObject(state~) as expect) =>
              match state {
                ExpectEndOrFieldName =>
                  if char == '}' {
                    ignore(stack.pop_back())
                    return Some(ObjectEnd)
                  } else if char == '"' {
                    expect.state = ExpectFieldValue
                    stack.push_back(
                      ExpectString(
                        state=ExpectCharPoint,
                        buffer=StringBuilder(),
                      ),
                    )
                  } else if !is_white_space(char) {
                    raise Err
                  }
                ExpectEndOrNext =>
                  if char == '}' {
                    ignore(stack.pop_back())
                    return Some(ObjectEnd)
                  } else if char == ',' {
                    expect.state = ExpectFieldName
                  } else if !is_white_space(char) {
                    raise Err
                  }
                ExpectFieldName =>
                  if char == '"' {
                    expect.state = ExpectFieldValue
                    stack.push_back(
                      ExpectString(
                        state=ExpectCharPoint,
                        buffer=StringBuilder(),
                      ),
                    )
                  } else if !is_white_space(char) {
                    raise Err
                  }
                ExpectFieldValue =>
                  if char == ':' {
                    expect.state = ExpectEndOrNext
                    stack.push_back(ExpectValue)
                  } else if !is_white_space(char) {
                    raise Err
                  }
              }
            Some(ExpectTrue(expectation~) as expect) =>
              if expectation[0] == char {
                expect.expectation = expectation[1:]
                if expect.expectation.length() == 0 {
                  ignore(stack.pop_back())
                  return Some(True)
                }
              } else {
                raise Err
              }
            Some(ExpectFalse(expectation~) as expect) =>
              if expectation[0] == char {
                expect.expectation = expectation[1:]
                if expect.expectation.length() == 0 {
                  ignore(stack.pop_back())
                  return Some(False)
                }
              } else {
                raise Err
              }
            Some(ExpectNull(expectation~) as expect) =>
              if expectation[0] == char {
                expect.expectation = expectation[1:]
                if expect.expectation.length() == 0 {
                  ignore(stack.pop_back())
                  return Some(Null)
                }
              } else {
                raise Err
              }
            Some(ExpectNumber(state~, buffer~) as expect) =>
              match state {
                ExpectDigit =>
                  if char == '0' {
                    buffer.write_char('0')
                    expect.state = ExpectFractionOrExponentOrEnd
                  } else if char <= '9' && char >= '1' {
                    buffer.write_char(char)
                    expect.state = ExpectDigitOrFractionOrExponentOrEnd
                  } else {
                    raise Err
                  }
                ExpectDigitOrFractionOrExponentOrEnd =>
                  if char <= '9' && char >= '0' {
                    buffer.write_char(char)
                  } else if char == '.' {
                    buffer.write_char(char)
                    expect.state = ExpectFractionDigit
                  } else if char == 'e' || char == 'E' {
                    expect.state = ExpectExponentSignOrDigit
                  } else {
                    let number = @string.parse_double(buffer.to_string()) catch {
                      _ => raise Err
                    }
                    ignore(stack.pop_back())
                    pending = Some(char)
                    return Some(Number(number))
                  }
                ExpectFractionOrExponentOrEnd =>
                  if char == '.' {
                    buffer.write_char(char)
                    expect.state = ExpectFractionDigit
                  } else if char == 'e' || char == 'E' {
                    expect.state = ExpectExponentSignOrDigit
                  } else {
                    let number = @string.parse_double(buffer.to_string()) catch {
                      _ => raise Err
                    }
                    ignore(stack.pop_back())
                    pending = Some(char)
                    return Some(Number(number))
                  }
                ExpectFractionDigit =>
                  if char <= '9' && char >= '0' {
                    buffer.write_char(char)
                    expect.state = ExpectFractionDigitOrExponentOrEnd
                  } else {
                    raise Err
                  }
                ExpectFractionDigitOrExponentOrEnd =>
                  if char <= '9' && char >= '0' {
                    buffer.write_char(char)
                  } else if char == 'e' || char == 'E' {
                    buffer.write_char(char)
                    expect.state = ExpectExponentSignOrDigit
                  } else {
                    let number = @string.parse_double(buffer.to_string()) catch {
                      _ => raise Err
                    }
                    ignore(stack.pop_back())
                    pending = Some(char)
                    return Some(Number(number))
                  }
                ExpectExponentSignOrDigit =>
                  if char == '-' || char == '+' {
                    buffer.write_char(char)
                    expect.state = ExpectExponentDigit
                  } else if char <= '9' && char >= '0' {
                    buffer.write_char(char)
                    expect.state = ExpectExponentDigitOrEnd
                  } else {
                    raise Err
                  }
                ExpectExponentDigit =>
                  if char >= '0' && char <= '9' {
                    buffer.write_char(char)
                    expect.state = ExpectExponentDigitOrEnd
                  } else {
                    raise Err
                  }
                ExpectExponentDigitOrEnd =>
                  if char >= '0' && char <= '9' {
                    buffer.write_char(char)
                    expect.state = ExpectExponentDigitOrEnd
                  } else {
                    let number = @string.parse_double(buffer.to_string()) catch {
                      _ => raise Err
                    }
                    ignore(stack.pop_back())
                    pending = Some(char)
                    return Some(Number(number))
                  }
              }
          }
          break
        }
      } catch {
        _ => {
          done = true
          return None
        }
      }
    }
  })
}

///|
test "parse" {
  (
    #|{
    #|  "a":"hello",
    #|  "x": [{"b": true}, null, 1.5, false, -0.27e+10]
    #|}
  ).iter()
  |> parse
  |> Iter::collect
  |> assert_eq([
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
    Number(-2.7e9),
    ArrayEnd,
    ObjectEnd,
  ])
  (
    #|{
    #|  "a":"0"
    #|}
  ).iter()
  |> parse
  |> Iter::collect
  |> debug_inspect(
    content=(
      #|[ObjectStart, String("a"), String("0"), ObjectEnd]
    ),
  )
}
