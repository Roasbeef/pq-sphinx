import PqSphinx

/-!
# Test vector records

The shape of the data `gen/main.go` extracts from `testdata/vectors.json`. Byte
strings are kept as hex so the generated file stays readable and diffable.
-/

namespace PqSphinx.Vectors

/-- One hop of a recorded route. -/
structure HopData where
  /-- The hop's payload. -/
  payload : String
  /-- The KEM ciphertext in the packet this hop receives. -/
  ct : String
  /-- The routing info in the packet this hop receives. -/
  ri : String
  /-- The HMAC in the packet this hop receives. -/
  hmac : String
  /-- The hop's routing-info keystream, as far as the model reads it. -/
  ks : String

/-- One recorded route. -/
structure Route where
  /-- The vector's name. -/
  name : String
  /-- Routing info size. -/
  R : Nat
  /-- KEM ciphertext size. -/
  C : Nat
  /-- The hops in route order. -/
  hops : List HopData

end PqSphinx.Vectors
