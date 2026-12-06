/-!
# Arithmetic modulo q

A transcription of the field arithmetic in `kem/lattice.go`: `feReduceOnce`,
`feAdd`, `feSub`, `feReduce`, `feMul`, `feAddMul`, the per-pair body of
`addMulNTT`, and the repeated multiplication that builds `zetas` and `gammas`.

Fixed-width arithmetic is modelled with Lean's `UInt16`, `UInt32` and `UInt64`,
whose operations wrap modulo `2 ^ 16`, `2 ^ 32` and `2 ^ 64` exactly as Go's
unsigned integers do. Go's `fieldElement` is a `uint16`, so it is `UInt16`
here. Each Go conversion (`uint32(a)`, `uint16(x)`, `uint64(a)`) is the
matching `toUInt32`, `toUInt16` or `toUInt64`. Shift counts in this file are
constants below the width, where Lean's shifts (which take the count modulo the
width) and Go's agree.

The theorems are stated on `toNat` of the results, with the modulus written
as the literal `3329` (`latticeQ` in Go) so that `omega` sees a constant.
-/

namespace PqKaiburr

/-- A field element is reduced when it is below q. The Go type comment says
`fieldElement` is always held fully reduced; this is that invariant. -/
def Reduced (a : UInt16) : Prop := a.toNat < 3329

/-- `feReduceOnce` in `lattice.go`. -/
def feReduceOnce (a : UInt16) : UInt16 :=
  let x := a - 3329
  -- If the subtraction wrapped, the top bit is set, and q is added back.
  x + (x >>> 15) * 3329

/-- `feAdd` in `lattice.go`. -/
def feAdd (a b : UInt16) : UInt16 :=
  feReduceOnce (a + b)

/-- `feSub` in `lattice.go`. -/
def feSub (a b : UInt16) : UInt16 :=
  feReduceOnce (a - b + 3329)

/-- `feReduce` in `lattice.go`: Barrett reduction with the multiplier
`5039 = floor(2^24 / q)` and a shift of 24. -/
def feReduce (a : UInt32) : UInt16 :=
  let quotient : UInt32 := ((a.toUInt64 * 5039) >>> 24).toUInt32
  feReduceOnce (a - quotient * 3329).toUInt16

/-- `feMul` in `lattice.go`. -/
def feMul (a b : UInt16) : UInt16 :=
  feReduce (a.toUInt32 * b.toUInt32)

/-- `feAddMul` in `lattice.go`. -/
def feAddMul (a b c d : UInt16) : UInt16 :=
  feReduce (a.toUInt32 * b.toUInt32 + c.toUInt32 * d.toUInt32)

/-! ## feReduceOnce -/

/-- `feReduceOnce` reduces every value below `2q` to its residue. -/
theorem feReduceOnce_spec (a : UInt16) (h : a.toNat < 2 * 3329) :
    (feReduceOnce a).toNat = a.toNat % 3329 := by
  unfold feReduceOnce
  simp only [UInt16.toNat_add, UInt16.toNat_mul, UInt16.toNat_shiftRight,
    UInt16.toNat_sub, UInt16.toNat_ofNat, Nat.shiftRight_eq_div_pow,
    Nat.reducePow, Nat.reduceMod]
  -- omega alone gives up on the nested modular terms, so the two cases of
  -- the wrap are fixed first.
  rcases Nat.lt_or_ge a.toNat 3329 with h1 | h1
  · have hx : (62207 + a.toNat) % 65536 = 62207 + a.toNat :=
      Nat.mod_eq_of_lt (by omega)
    have he : (62207 + a.toNat) / 32768 = 1 := by omega
    rw [hx, he]
    omega
  · have hx : (62207 + a.toNat) % 65536 = a.toNat - 3329 := by omega
    have he : (a.toNat - 3329) / 32768 = 0 := by omega
    rw [hx, he]
    omega

/-- The result of `feReduceOnce` on a value below `2q` is reduced. -/
theorem feReduceOnce_reduced (a : UInt16) (h : a.toNat < 2 * 3329) :
    Reduced (feReduceOnce a) := by
  unfold Reduced
  rw [feReduceOnce_spec a h]
  omega

/-! ## feReduce -/

/-- The Barrett estimate, as arithmetic on naturals: for every `a` below
`2q^2`, the quotient `floor(a * 5039 / 2^24)` times q does not pass `a`, and
the remainder it leaves is below `2q`. So the estimate is the true quotient or
one less, which is the claim in the Go comment. -/
theorem barrett_bound (a : Nat) (h : a < 2 * 3329 * 3329) :
    a * 5039 / 2 ^ 24 * 3329 ≤ a ∧ a - a * 5039 / 2 ^ 24 * 3329 < 2 * 3329 := by
  omega

/-- The value `feReduce` hands to `feReduceOnce`: none of the fixed-width
operations wraps, so it is the Barrett remainder as a natural number. -/
theorem feReduce_remainder (a : UInt32) (h : a.toNat < 2 * 3329 * 3329) :
    (a - ((a.toUInt64 * 5039) >>> 24).toUInt32 * 3329).toUInt16.toNat
      = a.toNat - a.toNat * 5039 / 2 ^ 24 * 3329 := by
  have hb := barrett_bound a.toNat h
  have hq : (a.toNat * 5039) % 2 ^ 64 = a.toNat * 5039 :=
    Nat.mod_eq_of_lt (by omega)
  have hq2 : a.toNat * 5039 / 2 ^ 24 % 2 ^ 32 = a.toNat * 5039 / 2 ^ 24 :=
    Nat.mod_eq_of_lt (by omega)
  have hq3 : a.toNat * 5039 / 2 ^ 24 * 3329 % 2 ^ 32
      = a.toNat * 5039 / 2 ^ 24 * 3329 :=
    Nat.mod_eq_of_lt (by omega)
  simp only [UInt32.toNat_toUInt16, UInt32.toNat_sub, UInt32.toNat_mul,
    UInt64.toNat_toUInt32, UInt64.toNat_shiftRight, UInt64.toNat_mul,
    UInt32.toNat_toUInt64, UInt32.toNat_ofNat, UInt64.toNat_ofNat,
    Nat.shiftRight_eq_div_pow]
  simp only [Nat.reducePow, Nat.reduceMod] at hq hq2 hq3 ⊢
  rw [hq, hq2, hq3]
  omega

/-- `feReduce` computes `a mod q` for every `a` below `2q^2`. -/
theorem feReduce_spec (a : UInt32) (h : a.toNat < 2 * 3329 * 3329) :
    (feReduce a).toNat = a.toNat % 3329 := by
  have hb := barrett_bound a.toNat h
  unfold feReduce
  simp only
  rw [feReduceOnce_spec _ (by rw [feReduce_remainder a h]; omega),
    feReduce_remainder a h]
  omega

/-- The result of `feReduce` on a value below `2q^2` is reduced. -/
theorem feReduce_reduced (a : UInt32) (h : a.toNat < 2 * 3329 * 3329) :
    Reduced (feReduce a) := by
  unfold Reduced
  rw [feReduce_spec a h]
  omega

/-! ## feAdd and feSub -/

/-- On reduced inputs the `uint16` sum in `feAdd` does not wrap. -/
theorem feAdd_noOverflow (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    (a + b).toNat = a.toNat + b.toNat := by
  unfold Reduced at ha hb
  rw [UInt16.toNat_add]
  omega

/-- `feAdd` is addition modulo q on reduced inputs. -/
theorem feAdd_spec (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    (feAdd a b).toNat = (a.toNat + b.toNat) % 3329 := by
  have h := feAdd_noOverflow a b ha hb
  unfold Reduced at ha hb
  unfold feAdd
  rw [feReduceOnce_spec _ (by omega), h]

/-- `feAdd` keeps values reduced. -/
theorem feAdd_reduced (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    Reduced (feAdd a b) := by
  unfold Reduced
  rw [feAdd_spec a b ha hb]
  omega

/-- On reduced inputs the `uint16` expression `a - b + latticeQ` in `feSub`
has the value of the integer `a - b + q`. The inner subtraction wraps when
`a < b`, and adding q wraps it back. -/
theorem feSub_noOverflow (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    (a - b + 3329).toNat = a.toNat + 3329 - b.toNat := by
  unfold Reduced at ha hb
  simp only [UInt16.toNat_add, UInt16.toNat_sub, UInt16.toNat_ofNat]
  omega

/-- `feSub` is subtraction modulo q on reduced inputs, stated over the
integers so that the result is the least non-negative residue of `a - b`. -/
theorem feSub_spec (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    ((feSub a b).toNat : Int) = ((a.toNat : Int) - b.toNat) % 3329 := by
  have h := feSub_noOverflow a b ha hb
  unfold Reduced at ha hb
  unfold feSub
  rw [feReduceOnce_spec _ (by omega), h]
  omega

/-- `feSub` keeps values reduced. -/
theorem feSub_reduced (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    Reduced (feSub a b) := by
  have h := feSub_noOverflow a b ha hb
  unfold Reduced at ha hb ⊢
  unfold feSub
  rw [feReduceOnce_spec _ (by omega)]
  omega

/-! ## feMul and feAddMul -/

/-- The product of two reduced values is at most `(q-1)^2`. -/
theorem mul_le_of_reduced (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    a.toNat * b.toNat ≤ 3328 * 3328 :=
  Nat.mul_le_mul (by unfold Reduced at ha; omega) (by unfold Reduced at hb; omega)

/-- On reduced inputs the `uint32` product in `feMul` does not wrap. -/
theorem feMul_noOverflow (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    (a.toUInt32 * b.toUInt32).toNat = a.toNat * b.toNat := by
  have := mul_le_of_reduced a b ha hb
  rw [UInt32.toNat_mul, UInt16.toNat_toUInt32, UInt16.toNat_toUInt32]
  omega

/-- `feMul` is multiplication modulo q on reduced inputs. -/
theorem feMul_spec (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    (feMul a b).toNat = a.toNat * b.toNat % 3329 := by
  have := mul_le_of_reduced a b ha hb
  unfold feMul
  rw [feReduce_spec _ (by rw [feMul_noOverflow a b ha hb]; omega),
    feMul_noOverflow a b ha hb]

/-- `feMul` keeps values reduced. -/
theorem feMul_reduced (a b : UInt16) (ha : Reduced a) (hb : Reduced b) :
    Reduced (feMul a b) := by
  unfold Reduced
  rw [feMul_spec a b ha hb]
  omega

/-- On reduced inputs neither `uint32` product in `feAddMul` nor their sum
wraps, and the sum is below `2q^2`, the range `feReduce` handles. This is the
fact that lets `addMulNTT` reduce every term as it goes at any rank. -/
theorem feAddMul_noOverflow (a b c d : UInt16) (ha : Reduced a) (hb : Reduced b)
    (hc : Reduced c) (hd : Reduced d) :
    (a.toUInt32 * b.toUInt32 + c.toUInt32 * d.toUInt32).toNat
        = a.toNat * b.toNat + c.toNat * d.toNat ∧
      a.toNat * b.toNat + c.toNat * d.toNat < 2 * 3329 * 3329 := by
  have h1 := mul_le_of_reduced a b ha hb
  have h2 := mul_le_of_reduced c d hc hd
  refine ⟨?_, by omega⟩
  rw [UInt32.toNat_add, feMul_noOverflow a b ha hb, feMul_noOverflow c d hc hd]
  omega

/-- `feAddMul` computes `a*b + c*d` modulo q on reduced inputs. -/
theorem feAddMul_spec (a b c d : UInt16) (ha : Reduced a) (hb : Reduced b)
    (hc : Reduced c) (hd : Reduced d) :
    (feAddMul a b c d).toNat = (a.toNat * b.toNat + c.toNat * d.toNat) % 3329 := by
  have h := feAddMul_noOverflow a b c d ha hb hc hd
  unfold feAddMul
  rw [feReduce_spec _ (by rw [h.1]; exact h.2), h.1]

/-- `feAddMul` keeps values reduced. -/
theorem feAddMul_reduced (a b c d : UInt16) (ha : Reduced a) (hb : Reduced b)
    (hc : Reduced c) (hd : Reduced d) :
    Reduced (feAddMul a b c d) := by
  unfold Reduced
  rw [feAddMul_spec a b c d ha hb hc hd]
  omega

/-! ## One pair of addMulNTT -/

/-- The body of the loop in `addMulNTT` for one index `i`: the base-case
product of `(a0, a1)` and `(b0, b1)` with root `gamma`, added to the
accumulator pair `(acc0, acc1)`. -/
def addMulPair (acc0 acc1 a0 a1 b0 b1 gamma : UInt16) : UInt16 × UInt16 :=
  let c0 := feAddMul a0 b0 (feMul a1 b1) gamma
  let c1 := feAddMul a0 b1 a1 b0
  (feAdd acc0 c0, feAdd acc1 c1)

/-- On reduced inputs, one step of `addMulNTT` leaves both accumulator
entries reduced and equal to the base-case product added modulo q. -/
theorem addMulPair_spec (acc0 acc1 a0 a1 b0 b1 gamma : UInt16)
    (h0 : Reduced acc0) (h1 : Reduced acc1) (ha0 : Reduced a0) (ha1 : Reduced a1)
    (hb0 : Reduced b0) (hb1 : Reduced b1) (hg : Reduced gamma) :
    let r := addMulPair acc0 acc1 a0 a1 b0 b1 gamma
    Reduced r.1 ∧ Reduced r.2 ∧
      r.1.toNat = (acc0.toNat + a0.toNat * b0.toNat
        + a1.toNat * b1.toNat % 3329 * gamma.toNat) % 3329 ∧
      r.2.toNat = (acc1.toNat + a0.toNat * b1.toNat + a1.toNat * b0.toNat) % 3329 := by
  have hm := feMul_reduced a1 b1 ha1 hb1
  have hc0 := feAddMul_reduced a0 b0 (feMul a1 b1) gamma ha0 hb0 hm hg
  have hc1 := feAddMul_reduced a0 b1 a1 b0 ha0 hb1 ha1 hb0
  simp only [addMulPair]
  refine ⟨feAdd_reduced _ _ h0 hc0, feAdd_reduced _ _ h1 hc1, ?_, ?_⟩
  · rw [feAdd_spec _ _ h0 hc0, feAddMul_spec _ _ _ _ ha0 hb0 hm hg,
      feMul_spec _ _ ha1 hb1]
    omega
  · rw [feAdd_spec _ _ h1 hc1, feAddMul_spec _ _ _ _ ha0 hb1 ha1 hb0]
    omega

/-- Accumulation over a module of any rank, one coefficient pair at a time:
the list holds, per module entry, the pair from `f` and the pair from `g`.
This is the `addMulNTT` call sequence of `DeriveKeyPair`, `encrypt` and
`decrypt` restricted to one index `i`. -/
def accumulate (gamma : UInt16) :
    UInt16 × UInt16 → List ((UInt16 × UInt16) × (UInt16 × UInt16)) → UInt16 × UInt16
  | acc, [] => acc
  | acc, ((a0, a1), (b0, b1)) :: rest =>
    accumulate gamma (addMulPair acc.1 acc.2 a0 a1 b0 b1 gamma) rest

/-- The exact sum the accumulation should produce, before reduction. -/
def pairSum (gamma : Nat) :
    List ((UInt16 × UInt16) × (UInt16 × UInt16)) → Nat × Nat
  | [] => (0, 0)
  | ((a0, a1), (b0, b1)) :: rest =>
    let s := pairSum gamma rest
    (a0.toNat * b0.toNat + a1.toNat * b1.toNat * gamma + s.1,
      a0.toNat * b1.toNat + a1.toNat * b0.toNat + s.2)

/-- Every entry of the list is a pair of pairs of reduced values. -/
def AllReduced (l : List ((UInt16 × UInt16) × (UInt16 × UInt16))) : Prop :=
  ∀ x ∈ l, Reduced x.1.1 ∧ Reduced x.1.2 ∧ Reduced x.2.1 ∧ Reduced x.2.2

/-- At any rank (any list length), accumulation from reduced inputs stays
reduced and equals the exact sum of base-case products modulo q. Nothing in
the sum is ever held unreduced, so there is no rank at which it overflows. -/
theorem accumulate_spec (gamma : UInt16) (hg : Reduced gamma) :
    ∀ (l : List ((UInt16 × UInt16) × (UInt16 × UInt16))) (acc : UInt16 × UInt16),
      Reduced acc.1 → Reduced acc.2 → AllReduced l →
      let r := accumulate gamma acc l
      Reduced r.1 ∧ Reduced r.2 ∧
        r.1.toNat = (acc.1.toNat + (pairSum gamma.toNat l).1) % 3329 ∧
        r.2.toNat = (acc.2.toNat + (pairSum gamma.toNat l).2) % 3329
  | [], acc, h1, h2, _ => by
    simp only [accumulate, pairSum, Nat.add_zero]
    unfold Reduced at h1 h2
    exact ⟨h1, h2, (Nat.mod_eq_of_lt h1).symm, (Nat.mod_eq_of_lt h2).symm⟩
  | ((a0, a1), (b0, b1)) :: rest, acc, h1, h2, hl => by
    have hx := hl ((a0, a1), (b0, b1)) (List.mem_cons_self ..)
    have hrest : AllReduced rest := fun x hx' => hl x (List.mem_cons_of_mem _ hx')
    obtain ⟨r1, r2, e1, e2⟩ :=
      addMulPair_spec acc.1 acc.2 a0 a1 b0 b1 gamma h1 h2 hx.1 hx.2.1 hx.2.2.1 hx.2.2.2 hg
    obtain ⟨s1, s2, f1, f2⟩ := accumulate_spec gamma hg rest _ r1 r2 hrest
    simp only [accumulate, pairSum]
    refine ⟨s1, s2, ?_, ?_⟩
    · rw [f1, e1]
      simp only [Nat.add_mod, Nat.mul_mod, Nat.mod_mod]
      omega
    · rw [f2, e2]
      simp only [Nat.add_mod, Nat.mod_mod]
      omega

/-! ## The roots -/

/-- The inner `pow` of the `zetas` initializer: `e` multiplications by 17
with `feMul`, starting from 1. -/
def fePow17 : Nat → UInt16
  | 0 => 1
  | e + 1 => feMul (fePow17 e) 17

/-- `pow` computes `17^e mod q` for every exponent. -/
theorem fePow17_spec : ∀ e, (fePow17 e).toNat = 17 ^ e % 3329
  | 0 => rfl
  | e + 1 => by
    have ih := fePow17_spec e
    have hr : Reduced (fePow17 e) := by unfold Reduced; omega
    rw [fePow17, feMul_spec _ _ hr (by unfold Reduced; decide), ih, Nat.pow_succ]
    simp [Nat.mul_mod]

/-- `BitRev7` as the `zetas` initializer computes it. -/
def bitRev7 (i : Nat) : Nat :=
  (List.range 7).foldl (fun rev bit => rev ||| (((i >>> bit) &&& 1) <<< (6 - bit))) 0

set_option maxRecDepth 4096 in
/-- `bitRev7` reverses seven bits: it is its own inverse on `[0, 128)` and
stays in that range. Checked by evaluation. -/
theorem bitRev7_involutive : ∀ i < 128, bitRev7 i < 128 ∧ bitRev7 (bitRev7 i) = i := by
  decide

/-- `zetas[i]` as the initializer computes it. -/
def zeta (i : Nat) : UInt16 := fePow17 (bitRev7 i)

/-- `gammas[i]` as the initializer computes it. -/
def gamma (i : Nat) : UInt16 := fePow17 (2 * bitRev7 i + 1)

/-- Every entry of `zetas` and `gammas` is `17` to the power FIPS 203,
section 4.3, prescribes, reduced modulo q. -/
theorem zeta_gamma_spec (i : Nat) :
    (zeta i).toNat = 17 ^ bitRev7 i % 3329 ∧
      (gamma i).toNat = 17 ^ (2 * bitRev7 i + 1) % 3329 :=
  ⟨fePow17_spec _, fePow17_spec _⟩

/-- Two entries of `zetas`, computed by evaluation: `zetas[1] = 1729` and
`zetas[127] = 2154`. These are the second and last entries of the table in
FIPS 203, appendix A, as that table is usually reproduced; the standard is
not in `docs/raw`, so that comparison is not checked here. -/
theorem zeta_examples : (zeta 1).toNat = 1729 ∧ (zeta 127).toNat = 2154 := by
  rw [(zeta_gamma_spec 1).1, (zeta_gamma_spec 127).1]
  decide

set_option maxRecDepth 4096 in
/-- 17 is a primitive 256th root of unity modulo q: its 256th power is 1 and
no smaller positive power is. Checked by evaluation in the kernel. -/
theorem seventeen_primitive :
    17 ^ 256 % 3329 = 1 ∧ ∀ k, 0 < k → k < 256 → 17 ^ k % 3329 ≠ 1 := by
  refine ⟨by decide, ?_⟩
  intro k h1 h2
  have : ∀ k < 256, 0 < k → 17 ^ k % 3329 ≠ 1 := by decide
  exact this k h2 h1

/-- 3303, the constant `invNTT` multiplies by at the end, is the inverse of
128 modulo q. -/
theorem inv128 : 3303 * 128 % 3329 = 1 := by decide

end PqKaiburr
