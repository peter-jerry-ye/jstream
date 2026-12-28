// Copyright 2024 peter-jerry-ye
// SPDX-License-Identifier: MIT

///|
/// A structural or scalar event. Object keys are emitted as String tokens.
#derive(Eq, Debug)
pub(all) enum Token {
  ObjectStart
  ObjectEnd
  ArrayStart
  ArrayEnd
  True
  False
  Null
  String(String)
  Number(Double)
}
