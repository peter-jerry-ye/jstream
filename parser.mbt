// Copyright 2024 peter-jerry-ye
// SPDX-License-Identifier: MIT

///|
/// Pull tokens from one JSON value. Malformed input stops the iterator,
/// preserving the tokens already emitted. A number may read one delimiter
/// ahead. Use Parser::finish on the byte API to check the whole document.
///
/// ```mbt check
/// test {
///   let tokens = @jstream.parse("[true,42]".iter()).collect()
///   assert_true(tokens is [ArrayStart, True, Number(42.0), ArrayEnd])
/// }
/// ```
pub fn parse(string : Iter[Char]) -> Iter[Token] {
  let stack = [Value]
  let mut pending : Char? = None
  fn next_token() -> Token raise ParseError {
    for ;; {
      let first = match pending {
        Some(ch) => {
          pending = None
          ch
        }
        None => {
          guard string.next() is Some(ch) else { raise UnexpectedEof }
          ch
        }
      }
      match start_token(stack, first) {
        Skip => continue
        Emit(token) => return token
        Literal(rest, token) => {
          for b in rest {
            guard string.next() == Some(b.to_char()) else { raise InvalidInput }
          }
          return token
        }
        Quoted => {
          let text = StringBuilder()
          text.write_char(first)
          for ch in string; escaped = false {
            guard ch >= ' ' else { raise InvalidInput }
            text.write_char(ch)
            if !escaped && ch == '"' {
              return parse_scalar(text.to_string())
            }
            continue !escaped && ch == '\\'
          } nobreak {
            raise UnexpectedEof
          }
        }
        Numeric => {
          let text = StringBuilder()
          text.write_char(first)
          for ch in string {
            if !number_continues(ch) {
              pending = Some(ch)
              break
            }
            text.write_char(ch)
          }
          return parse_scalar(text.to_string())
        }
      }
    }
  }

  Iter(fn() {
    guard !stack.is_empty() else { return None }
    Some(next_token()) catch {
      _ => {
        stack.clear()
        None
      }
    }
  })
}
