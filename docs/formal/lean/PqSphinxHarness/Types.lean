import PqSphinx

/-!
# Test vector records

The shape of the data `gen/main.go` writes. Byte strings are kept as hex so the
generated file stays readable and diffable.
-/

namespace PqSphinx.Vectors

/-- One hop of a recorded route. -/
structure HopData where
  /-- The hop's payload. -/
  payload : String
  /-- The secret `Process` returned at this hop. The check derives the hop's
  HMAC key from it. -/
  ss : String
  /-- The KEM ciphertext in the packet this hop receives. -/
  ct : String
  /-- The routing info in the packet this hop receives. -/
  ri : String
  /-- The HMAC in the packet this hop receives. -/
  hmac : String
  /-- The hop's routing-info keystream, as far as the model reads it. -/
  ks : String

/-- One recorded route, built by `NewPacket` and walked by `Process`. -/
structure Route where
  /-- What the route is for. -/
  name : String
  /-- The KEM's name. -/
  kem : String
  /-- Routing info size. -/
  R : Nat
  /-- KEM ciphertext size. -/
  C : Nat
  /-- The packet version byte. -/
  version : Nat
  /-- The associated data every HMAC covers. -/
  ad : String
  /-- The `R` bytes of padding `NewPacket` drew from its random source. -/
  pad : String
  /-- The hops in route order. -/
  hops : List HopData

/-- One packet handed to `Process` at one hop, and what `Process` did. -/
structure PeelCase where
  /-- What the case tests. -/
  name : String
  /-- Routing info size. -/
  R : Nat
  /-- KEM ciphertext size. -/
  C : Nat
  /-- The version the hop's parameters name. -/
  version : Nat
  /-- The hop's shared secret under the honest ciphertext. -/
  ss : String
  /-- The hop's keystream, as far as the model may read it. -/
  ks : String
  /-- The associated data the hop processes the packet with. -/
  ad : String
  /-- The packet's version byte. -/
  pktVersion : Nat
  /-- The packet's ciphertext. -/
  ct : String
  /-- The packet's routing info. -/
  ri : String
  /-- The packet's HMAC. -/
  hmac : String
  /-- `"final"`, `"forward"`, or the error class `Process` returned. -/
  verdict : String
  /-- The payload `Process` returned, if it accepted. -/
  payload : String
  /-- The forwarded packet's ciphertext, if it forwarded. -/
  nextCt : String
  /-- The forwarded packet's routing info, if it forwarded. -/
  nextRi : String
  /-- The forwarded packet's HMAC, if it forwarded. -/
  nextHmac : String

/-- A route `NewPacket` refused, by its payload lengths. -/
structure RefusedRoute where
  /-- What the case tests. -/
  name : String
  /-- Routing info size. -/
  R : Nat
  /-- KEM ciphertext size. -/
  C : Nat
  /-- The payload lengths in route order. -/
  lens : List Nat
  /-- The error class `NewPacket` returned. -/
  verdict : String

end PqSphinx.Vectors
