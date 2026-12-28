///|
/// Serialization requires exactly one complete JSON value.
#derive(Debug)
pub suberror StringifyError {
  InvalidToken
  IncompleteDocument
  NonFiniteNumber
}

///|
// A value at the root or after a key needs no separator. Each open
// container keeps just one slot, even when it has many children.
priv enum Slot {
  SingleValue
  Elements(first~ : Bool)
  Fields(first~ : Bool)
}

///|
/// Write compact JSON fragments as tokens arrive. The sink may raise,
/// which stops iteration immediately. On any error it may have received
/// a prefix of the document.
///
/// ```mbt check
/// test {
///   let out = StringBuilder()
///   let tokens = @jstream.parse("[true, null]".iter())
///   @jstream.stringify_to(tokens, part => out.write_string(part))
///   assert_eq(out.to_string(), "[true,null]")
/// }
/// ```
pub fn stringify_to(
  tokens : Iter[Token],
  write : (String) -> Unit raise,
) -> Unit raise {
  let pending : Array[Slot] = [SingleValue]
  for token in tokens {
    guard pending.pop() is Some(slot) else { raise InvalidToken }
    match (slot, token) {
      (Elements(..), ArrayEnd) => {
        write("]")
        continue
      }
      (Fields(..), ObjectEnd) => {
        write("}")
        continue
      }
      (Fields(first~), String(key)) => {
        if !first {
          write(",")
        }
        write(Json::string(key).stringify())
        write(":")
        pending.push(Fields(first=false))
        pending.push(SingleValue)
        continue
      }
      (Fields(..), _) => raise InvalidToken
      (Elements(first~), _) => {
        if !first {
          write(",")
        }
        pending.push(Elements(first=false))
      }
      (SingleValue, _) => ()
    }
    match token {
      ArrayStart => {
        write("[")
        pending.push(Elements(first=true))
      }
      ObjectStart => {
        write("{")
        pending.push(Fields(first=true))
      }
      True => write("true")
      False => write("false")
      Null => write("null")
      String(text) => write(Json::string(text).stringify())
      Number(n) => {
        guard n.is_finite() else { raise NonFiniteNumber }
        write(Json::number(n).stringify())
      }
      ArrayEnd | ObjectEnd => raise InvalidToken
    }
  }
  guard pending.is_empty() else { raise IncompleteDocument }
}

///|
/// Return a single compact JSON document. Duplicate keys and event order
/// are preserved. Number spelling follows Core's Double serialization.
///
/// ```mbt check
/// test {
///   let tokens : Array[@jstream.Token] = [
///     ObjectStart,
///     String("n"),
///     Number(2.0),
///     ObjectEnd,
///   ]
///   assert_eq(@jstream.stringify(tokens.iter()), "{\"n\":2}")
/// }
/// ```
pub fn stringify(tokens : Iter[Token]) -> String raise {
  let out = StringBuilder()
  stringify_to(tokens, part => out.write_string(part))
  out.to_string()
}
