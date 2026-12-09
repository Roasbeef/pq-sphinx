import PqGoose.Code.github_com.roasbeef.pq_sphinx
import Perennial.Golang.Theory
import PqSphinx.LenCodec

/-!
# The translated `bigSizeLen` returns the model's `bigSizeLen`

`bigSizeLen` in `crypto.go` is a four-way switch on a `uint64`. Goose
translates it to `github_com.roasbeef.pq_sphinx.bigSizeLen.impl`. The theorem
below states, as a Perennial triple, that the translated function returns the
model's `PqSphinx.bigSizeLen` of the argument, as a Go `int`.
`wpBigSizeLenCall` is the same triple for a call through the function value,
which is how other translated functions call it.
-/

namespace PqSphinx

/-- Below 0xfd, the encoding is one byte. -/
theorem bigSizeLen_one (n : Nat) (h : n < 253) : bigSizeLen n = 1 := by
  simp [bigSizeLen, h]

/-- From 0xfd to 0xffff, it is three bytes. -/
theorem bigSizeLen_three (n : Nat) (h1 : ¬ n < 253) (h2 : n ≤ 65535) :
    bigSizeLen n = 3 := by
  simp [bigSizeLen, h1, h2]

/-- Up to 0xffffffff, it is five bytes. -/
theorem bigSizeLen_five (n : Nat) (h1 : ¬ n < 253) (h2 : ¬ n ≤ 65535)
    (h3 : n ≤ 4294967295) : bigSizeLen n = 5 := by
  simp [bigSizeLen, h1, h2, h3]

/-- Above 0xffffffff, it is nine bytes. -/
theorem bigSizeLen_nine (n : Nat) (h1 : ¬ n < 253) (h2 : ¬ n ≤ 65535)
    (h3 : ¬ n ≤ 4294967295) : bigSizeLen n = 9 := by
  simp [bigSizeLen, h1, h2, h3]

end PqSphinx

namespace Perennial
open Iris Iris.BI Iris.ProgramLogic Iris.Std Iris.ProofMode

section
variable [GooseExts] [GooseSemantics] [GooseInterp] [GoGlobalContext]
variable {hlc : HasLC} {GF : BundledGFunctors} [hG : HeapGS hlc GF]
variable [go.Semantics]

/-- The translated `bigSizeLen` returns the model's `bigSizeLen` of its
argument. -/
theorem wpBigSizeLen (v : w64) :
    {{ (True : IProp GF) }}
      (App (Val github_com.roasbeef.pq_sphinx.bigSizeLen.impl) (Val #v))
    {{ RET #(W64 (PqSphinx.bigSizeLen v.toNat)); True }} := by
  wp_start
  wp_auto
  wp_if_destruct
  · rw [PqSphinx.bigSizeLen_one _ (by simp [uint.Z] at *; omega)]
    wp_end
  · wp_if_destruct
    · rw [PqSphinx.bigSizeLen_three _ (by simp [uint.Z] at *; omega)
        (by simp [uint.Z] at *; omega)]
      wp_end
    · wp_if_destruct
      · rw [PqSphinx.bigSizeLen_five _ (by simp [uint.Z] at *; omega)
          (by simp [uint.Z] at *; omega) (by simp [uint.Z] at *; omega)]
        wp_end
      · rw [PqSphinx.bigSizeLen_nine _ (by simp [uint.Z] at *; omega)
          (by simp [uint.Z] at *; omega) (by simp [uint.Z] at *; omega)]
        wp_end

/-- The same triple for a call through the function value `@! bigSizeLen`, as
callers in the translation make it, given that calling it runs its body. -/
theorem wpBigSizeLenCall
    [FuncUnfold github_com.roasbeef.pq_sphinx.bigSizeLen [] github_com.roasbeef.pq_sphinx.bigSizeLen.impl]
    (v : w64) :
    {{ (True : IProp GF) }}
      (App (Val (@! github_com.roasbeef.pq_sphinx.bigSizeLen)) (Val #v))
    {{ RET #(W64 (PqSphinx.bigSizeLen v.toNat)); True }} := by
  wp_start
  wp_auto
  wp_if_destruct
  · rw [PqSphinx.bigSizeLen_one _ (by simp [uint.Z] at *; omega)]
    wp_end
  · wp_if_destruct
    · rw [PqSphinx.bigSizeLen_three _ (by simp [uint.Z] at *; omega)
        (by simp [uint.Z] at *; omega)]
      wp_end
    · wp_if_destruct
      · rw [PqSphinx.bigSizeLen_five _ (by simp [uint.Z] at *; omega)
          (by simp [uint.Z] at *; omega) (by simp [uint.Z] at *; omega)]
        wp_end
      · rw [PqSphinx.bigSizeLen_nine _ (by simp [uint.Z] at *; omega)
          (by simp [uint.Z] at *; omega) (by simp [uint.Z] at *; omega)]
        wp_end

end
end Perennial
