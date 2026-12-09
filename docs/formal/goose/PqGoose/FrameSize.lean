import PqGoose.BigSizeLen
import PqGoose.Init
import PqSphinx.Model

/-!
# The translated `frameSize` returns the model's `frameLen`

`frameSize(payloadLen, ciphertextSize, final)` in `packet.go` is the model's
`frameLen` for a geometry whose length codec is BigSize and whose HMAC is 32
bytes, the two facts the Go code fixes. The result is a Go `int`, so the
triple says it is `frameLen` modulo `2 ^ 64`; it is `frameLen` itself
whenever that is below `2 ^ 63`, which `NewPacket`'s route check implies.
-/

set_option linter.unusedSectionVars false

namespace Perennial
open Iris Iris.BI Iris.ProgramLogic Iris.Std Iris.ProofMode
open github_com.roasbeef.pq_sphinx

/-- `frameLen` with the BigSize codec, in terms of `bigSizeLen`. -/
theorem frameLen_bigSize (g : PqSphinx.Geometry) (h : PqSphinx.Hop) (final : Bool)
    (hcodec : g.codec = PqSphinx.bigSize) :
    PqSphinx.frameLen g h final =
      PqSphinx.bigSizeLen h.payload.length + h.payload.length + g.H +
        if final then 0 else g.C := by
  simp [PqSphinx.frameLen, hcodec, PqSphinx.bigSize, PqSphinx.length_bigSizeEnc]

section
variable [GooseExts] [GooseSemantics] [GooseInterp] [GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [go.Semantics]

/-- `frameSize` returns the model's `frameLen` of a hop whose payload is
`payloadLen` bytes, in a geometry with the BigSize codec, a 32-byte HMAC and
`ciphertextSize`-byte ciphertexts. -/
theorem wpFrameSize [github_com.roasbeef.pq_sphinx.Assumptions]
    (g : PqSphinx.Geometry) (h : PqSphinx.Hop) (final : Bool)
    (hcodec : g.codec = PqSphinx.bigSize) (hH : g.H = 32)
    (p c : w64) (hp : sint.Z p = h.payload.length) (hc : sint.Z c = g.C) :
    {{ isPkgInit (PROP := IProp GF) pkg_id.github_com.roasbeef.pq_sphinx }}
      (App (App (App (Val (@! frameSize)) (Val #p)) (Val #c)) (Val #final))
    {{ RET #(W64 (PqSphinx.frameLen g h final)); True }} := by
  wp_start
  wp_auto
  wp_apply wpBigSizeLenCall
  have hpn : p.toNat = h.payload.length := by
    have : uint.Z p = sint.Z p := by word
    simp only [uint.Z] at this; omega
  have hcn : c.toNat = g.C := by
    have : uint.Z c = sint.Z c := by word
    simp only [uint.Z] at this; omega
  rw [frameLen_bigSize g h final hcodec, hH, hpn]
  cases final
  · have heq : W64 (↑(PqSphinx.bigSizeLen h.payload.length + h.payload.length + 32 +
        if false = true then 0 else g.C) : Int) =
        W64 ↑(PqSphinx.bigSizeLen h.payload.length) + p + W64 32 + c := by
      apply BitVec.eq_of_toNat_eq
      simp [W64, BitVec.toNat_add, hpn, hcn]
      omega
    wp_auto
    rw [heq]
    iapply HΦ $$ []
    itrivial
  · have heq : W64 (↑(PqSphinx.bigSizeLen h.payload.length + h.payload.length + 32 +
        if true = true then 0 else g.C) : Int) =
        W64 ↑(PqSphinx.bigSizeLen h.payload.length) + p + W64 32 := by
      apply BitVec.eq_of_toNat_eq
      simp [W64, BitVec.toNat_add, hpn]
      omega
    wp_auto
    rw [heq]
    iapply HΦ $$ []
    itrivial

end

end Perennial
