/-!
# Failure case records

The shape of the failure cases `gen/failure.go` writes into `Data.lean`. It
is a module of its own, outside `PqSphinxHarness/Types.lean`, so that the
failure check can be added without touching the packet check's types. Byte
strings are hex, as in the packet records.
-/

namespace PqSphinx.Vectors

/-- One failure packet at the origin, and what `DecryptError` did with it. -/
structure FailureCase where
  /-- What the case tests. -/
  name : String
  /-- Whether the packet was built honestly: by `EncryptError`, or for the
  BOLT 4 vector by `encryptError` with `pad`, at hop `origin`, and wrapped by
  every hop before it. -/
  built : Bool
  /-- The failing hop of a built case. -/
  origin : Nat
  /-- The message of a built case. -/
  msg : String
  /-- The pad length of a built case. -/
  pad : Nat
  /-- Each hop's shared secret, in route order. The check derives the `um`
  key from it. -/
  secrets : List String
  /-- Each hop's `ammag` keystream, as long as the packet. -/
  streams : List String
  /-- For a built case, the packet after each hop's layer, hop 0 first;
  empty otherwise. -/
  layers : List String
  /-- The packet that reaches the origin. -/
  packet : String
  /-- `"ok"`, `"malformed"`, `"noOrigin"` or `"short"`. -/
  verdict : String
  /-- The index `DecryptError` returned. -/
  gotIndex : Nat
  /-- The message `DecryptError` returned. -/
  gotMsg : String

end PqSphinx.Vectors
