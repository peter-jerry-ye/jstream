// Copyright 2024 peter-jerry-ye
// SPDX-License-Identifier: MIT

///|
/// A structural or scalar event. Object keys are emitted as String tokens.
#derive(Eq, Debug)
pub enum T {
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

///|
pub impl Show for T with fn output(self, logger) {
  logger.write(Repr(self))
}
