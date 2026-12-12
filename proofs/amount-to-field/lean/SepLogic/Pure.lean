module

public import Iris.BI.BIBase

@[expose] public section

/-!
# Facts in ownership contracts

The notation `⌊condition⌋` records an ordinary mathematical fact, such as
`len ≤ capacity`, without granting permission to read, write or free memory.
It does not claim that no Rust allocations remain live, and it can be used
without assuming that other memory-access rights may be discarded.

The notation is scoped, so that a library with its own root `⌊_⌋` can be imported
beside this one. Open the notation scope exported by this module before using it.
-/

namespace MiniRust.SepLogic

scoped syntax "⌊" term "⌋" : term

macro_rules
  | `(iprop(⌊$φ⌋)) => ``(Iris.BI.BIBase.affinely (Iris.BI.BIBase.pure $φ))

-- A term expansion also supports clients with another notation for floor.
macro_rules
  | `(⌊$φ⌋) => ``(iprop(⌊$φ⌋))

end MiniRust.SepLogic
