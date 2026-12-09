import PqGoose.GenerateFiller
import PqGoose.GeneratedProof.github_com.roasbeef.pq_sphinx
import PqGoose.PeelBytes

/-!
# The contracts `Process` is proved under

`Process` calls six things whose bodies are not translated. Each is taken as
a contract: a named `Prop` that a theorem receives as a hypothesis. None is an
axiom, and none says anything about how strong a primitive is. Every one is
stated over an arbitrary function (`K`, `KS`, `MAC`, `Dec`), so the theorem
that takes them holds for any key schedule, stream, MAC and KEM, which is how
the model's own theorems are stated.

| Contract | Go code it stands for |
|---|---|
| `DeriveKeyContract K` (in `GenerateFiller.lean`) | `deriveKey`, HMAC-SHA256 |
| `StreamContract isStream KS` | `newStream` and `(*chacha20.Cipher).XORKeyStream` |
| `PacketHMACContract MAC` | `packetHMAC`, HMAC-SHA256 |
| `HmacEqualContract` | `hmac.Equal` |
| `SchemeContract kem C Dec` | `CiphertextSize` and `Decapsulate` of a `kem.Scheme` value |
| `ValidateContract valid` | `Params.Validate` |

The stream cipher is stateful: `Process` calls `XORKeyStream` twice on one
cipher, and the second call continues the stream where the first stopped. So
its contract is over a representation predicate `isStream c ks off`, "the
cipher at `c` produces the stream `ks` and has consumed `off` bytes of it",
which the contract leaves abstract.
-/

set_option linter.unusedSectionVars false

namespace Perennial
open Iris Iris.BI Iris.ProgramLogic Iris.Std Iris.ProofMode
open github_com.roasbeef.pq_sphinx

/-- Go bytes XORed with a keystream from position `off`. -/
def xorW (ks : PqSphinx.Keystream) (off : Nat) (l : List w8) : List w8 :=
  l.mapIdx fun j b => b ^^^ (ks (off + j)).toBitVec

@[simp] theorem length_xorW (ks : PqSphinx.Keystream) (off : Nat) (l : List w8) :
    (xorW ks off l).length = l.length := by
  simp [xorW]

/-- `xorW` on the Go view of model bytes is the model's `xorKs`. -/
theorem xorW_map (ks : PqSphinx.Keystream) (off : Nat) (l : PqSphinx.Bytes) :
    xorW ks off (l.map UInt8.toBitVec) = (PqSphinx.xorKs ks off l).map UInt8.toBitVec := by
  apply List.ext_getElem
  · simp
  · intro i h1 h2
    simp [xorW, PqSphinx.xorKs]

section
variable [GooseExts] [GooseSemantics] [GooseInterp] [GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [go.Semantics]

/-- Contract for `newStream` and `(*chacha20.Cipher).XORKeyStream`, whose
bodies (ChaCha20) are not translated. `newStream(key)` returns a cipher at
the start of the stream `KS key`. `XORKeyStream(dst, src)` writes `src` XORed
with the next bytes of the stream to the front of `dst` and advances the
cipher by `len(src)`, for `dst` and `src` that do not overlap and for
`dst` and `src` the same slice, the two cases the Go documentation allows. -/
structure StreamContract (isStream : Loc → PqSphinx.Keystream → Nat → IProp GF)
    (KS : GoArray w8 32 → PqSphinx.Keystream) : Prop where
  /-- `newStream(key)`. -/
  new : ∀ (key : GoArray w8 32),
    {{ (True : IProp GF) }}
      (App (Val (@! newStream)) (Val #key))
    {{ (c : Loc), RET #c; isStream c (KS key) 0 }}
  /-- `c.XORKeyStream(dst, src)` on separately owned slices. -/
  xor : ∀ (c : Loc) (ks : PqSphinx.Keystream) (off : Nat) (dst src : GoSlice)
      (d s : List w8) (dq : DFrac), s.length ≤ d.length →
    {{ isStream c ks off ∗ dst ↦* d ∗ src ↦*{dq} s }}
      (App (App (Val (c @!! go.GoType.PointerType golang_org.x.crypto.chacha20.Cipher.ty @!!
        go!"XORKeyStream")) (Val #dst)) (Val #src))
    {{ RET #(); isStream c ks (off + s.length) ∗
        dst ↦* (xorW ks off s ++ d.drop s.length) ∗ src ↦*{dq} s }}
  /-- `c.XORKeyStream(b, b)`, in place. -/
  xorInPlace : ∀ (c : Loc) (ks : PqSphinx.Keystream) (off : Nat) (b : GoSlice) (d : List w8),
    {{ isStream c ks off ∗ b ↦* d }}
      (App (App (Val (c @!! go.GoType.PointerType golang_org.x.crypto.chacha20.Cipher.ty @!!
        go!"XORKeyStream")) (Val #b)) (Val #b))
    {{ RET #(); isStream c ks (off + d.length) ∗ b ↦* xorW ks off d }}

/-- Contract for `packetHMAC`, whose body (HMAC-SHA256) is not translated: it
returns `MAC` of the secret, the version byte, the ciphertext, the routing
info and the associated data, and leaves all of them unchanged. `MAC` is an
arbitrary function. -/
def PacketHMACContract
    (MAC : GoArray w8 32 → w8 → List w8 → List w8 → List w8 → GoArray w8 32) : Prop :=
  ∀ (l : Loc) (ss : GoArray w8 32) (ver : w8) (ct ri ad : GoSlice) (cts ris ads : List w8)
    (dq dqc dqr dqa : DFrac),
    {{ (l ↦{dq} ss : IProp GF) ∗ ct ↦*{dqc} cts ∗ ri ↦*{dqr} ris ∗ ad ↦*{dqa} ads }}
      (App (App (App (App (App (Val (@! packetHMAC)) (Val #l)) (Val #ver)) (Val #ct)) (Val #ri))
        (Val #ad))
    {{ RET #(MAC ss ver cts ris ads);
        l ↦{dq} ss ∗ ct ↦*{dqc} cts ∗ ri ↦*{dqr} ris ∗ ad ↦*{dqa} ads }}

/-- Contract for `hmac.Equal`: it reports whether the two byte strings are
equal. Its constant-time property is not expressible here. -/
def HmacEqualContract : Prop :=
  ∀ (a b : GoSlice) (xs ys : List w8) (dqa dqb : DFrac),
    {{ (a ↦*{dqa} xs : IProp GF) ∗ b ↦*{dqb} ys }}
      (App (App (Val (@! crypto.hmac.Equal)) (Val #a)) (Val #b))
    {{ RET #(decide (xs = ys)); a ↦*{dqa} xs ∗ b ↦*{dqb} ys }}

/-- An error that `errors.Is` can compare with a target made by `errors.New`:
it has an error tree in the sense of Perennial's `errors.Is` specification,
whatever its `Is` and `Unwrap` methods answer. -/
noncomputable def errWalkable [errors.Assumptions] (err : GoError) : IProp GF :=
  iprop(∀ target : GoError, ⌜∀ tii, target = interface.ok tii → errors.IsPointerError tii⌝ -∗
    ∃ (S : GoError → Prop) (I : GoInterfaceOk → Bool → Prop)
      (U : GoInterfaceOk → List GoError → Prop),
      ⌜errors.TreeTyped S target ∧ S err⌝ ∗ errors.errorWalkTree (GF := GF) S I U target)

/-- Contract for the two methods of a `kem.Scheme` value that `Process`
calls. `CiphertextSize()` returns `C`. `Decapsulate(sk, ct)` returns the
secret `Dec sk ct` gives with a nil error, or, where `Dec` gives none, a
non-nil error that `errors.Is` can inspect; it leaves the ciphertext
unchanged. `Dec` is an arbitrary function, so nothing is assumed about the
KEM. -/
structure SchemeContract [errors.Assumptions] (kem : GoInterfaceOk) (C : Nat)
    (Dec : GoInterface → List w8 → Option (GoArray w8 32)) : Prop where
  /-- `CiphertextSize()`. -/
  ctSize :
    {{ (True : IProp GF) }}
      (App (Val #(methods kem.ty go!"CiphertextSize" kem.v)) (Val #()))
    {{ RET #(W64 (C : Int)); True }}
  /-- `Decapsulate(sk, ct)`. -/
  decap : ∀ (sk : GoInterface) (ct : GoSlice) (cts : List w8) (dq : DFrac),
    {{ (ct ↦*{dq} cts : IProp GF) }}
      (App (App (Val #(methods kem.ty go!"Decapsulate" kem.v)) (Val #sk)) (Val #ct))
    {{ (ss : GoArray w8 32) (err : GoError), RET (PairV #ss #err); ct ↦*{dq} cts ∗
        match Dec sk cts with
        | some s => ⌜ss = s ∧ err = interface.nil⌝
        | none => ⌜err ≠ interface.nil⌝ ∗ errWalkable err }}

/-- Contract for `Params.Validate`, called through a pointer: it returns a
nil error exactly when `valid` says so and leaves the parameters unchanged. -/
def ValidateContract (valid : Params → Bool) : Prop :=
  ∀ (p : Loc) (pv : Params) (dq : DFrac),
    {{ (p ↦{dq} pv : IProp GF) }}
      (App (Val (p @!! go.GoType.PointerType Params.ty @!! go!"Validate")) (Val #()))
    {{ (err : GoError), RET #err; p ↦{dq} pv ∗ ⌜err = interface.nil ↔ valid pv = true⌝ }}

end

end Perennial
