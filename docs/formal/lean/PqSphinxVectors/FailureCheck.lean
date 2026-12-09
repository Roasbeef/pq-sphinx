import PqSphinxVectors.Data
import PqSphinxHarness.Run

/-!
# The failure model against the Go code

Runs `PqSphinx/Failure.lean` on the failure cases `gen/failure.go` wrote into
`Data.lean`. Each hop's `um` MAC is HMAC-SHA256 computed here, under the key
`deriveKey` in `crypto.go` gives: HMAC-SHA256 keyed by the label `um` over the
shared secret. Each hop's `ammag` keystream is the ChaCha20 output the
generator recorded, so as in the packet check the stream is supplied and the
MAC is computed.

Two things are compared. For a built case, the model's `encryptError` at the
failing hop and `wrapErr` at each hop before it must reproduce the packet
after every layer, byte for byte; when the pad is the one `EncryptError`
chooses, `EncryptError` itself must too. For every case, `decryptError` must
return what `DecryptError` returned: the same outcome, index and message.
-/

namespace PqSphinx.Vectors

/-- The `um` key of a shared secret. -/
def umKey (ss : Bytes) : ByteArray := Sha256.hmac "um".toUTF8 (toBA ss)

/-- The model's view of one hop of a failure case. -/
def fhopOf (ss ks : String) : FHop :=
  { ks := arrayStream (unhex ks).toArray,
    um := fun b => (Sha256.hmac (umKey (unhex ss)) (toBA b)).toList }

/-- The hops of a failure case, in route order. -/
def fhops (c : FailureCase) : List FHop := (c.secrets.zip c.streams).map fun (s, k) => fhopOf s k

/-- The verdict `DecryptError` gave, as a model `Verdict`. -/
def goVerdict (c : FailureCase) : Verdict :=
  match c.verdict with
  | "ok" => .ok c.gotIndex (unhex c.gotMsg)
  | "malformed" => .malformed c.gotIndex
  | "noOrigin" => .noOrigin
  | _ => .short

/-- The model's decryption agrees with `DecryptError`. -/
def decryptMatches (c : FailureCase) : Bool :=
  decryptError 32 (fhops c) (unhex c.packet) == goVerdict c

/-- For a built case, the model rebuilds the packet after every hop's layer,
the failing hop's first, and the packet that reaches the origin. -/
def buildMatches (c : FailureCase) : Bool :=
  let hs := fhops c
  let pkt := encryptError (hs.getD c.origin (fhopOf "" "")) (unhex c.msg) c.pad
  let layersOk := (List.range (c.origin + 1)).all fun j =>
    some (wrapAll ((hs.take c.origin).drop j) pkt) == (c.layers[j]?.map unhex)
  let viaEncrypt :=
    if c.pad = failureDataSize - (unhex c.msg).length then
      EncryptError (hs.getD c.origin (fhopOf "" "")) (unhex c.msg) == some (unhex (c.layers.getD c.origin ""))
    else true
  !c.built || (c.layers.length = c.origin + 1 && layersOk && viaEncrypt &&
    wrapAll (hs.take c.origin) pkt == unhex c.packet)

#guard failures.length = 32
#guard (failures.filter fun c => c.verdict = "ok").length = 23
#guard (failures.filter (·.built)).length = 21
#guard failures.all fun c => c.secrets.length = c.streams.length

-- Every outcome `DecryptError` has appears, and every failing position of
-- the five-hop route is attributed.
#guard ["ok", "malformed", "noOrigin", "short"].all fun v => failures.any (·.verdict = v)
#guard (List.range 5).all fun i => failures.any fun c => c.secrets.length = 5 && c.built &&
  c.origin = i && c.verdict = "ok" && c.gotIndex = i

-- The BOLT 4 vector is among the built cases, with its nonstandard pad.
#guard failures.any fun c => c.built && c.pad = 704 && c.origin = 4

#guard failures.all buildMatches
#guard failures.all decryptMatches

end PqSphinx.Vectors
