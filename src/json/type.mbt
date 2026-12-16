// Copyright 2024 peter-jerry-ye
// SPDX-License-Identifier: MIT

///|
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
