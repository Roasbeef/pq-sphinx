import PqKaiburr.Field

/-!
# Compression

A transcription of `compress` and `decompress` in `kem/lattice.go`, and the
proofs that they compute the FIPS 203 formulas (section 4.2.1) for every input
in range, together with the one-bit decoding facts decryption relies on.

The Go functions take the bit count `d` as an `int`. Here it is a `Nat`,
converted with `UInt64.ofNat`, `UInt32.ofNat` or `UInt16.ofNat` where Go
converts it implicitly in a shift. Go's untyped constant `1` in `1<<d - 1`
takes the type `uint16` from the surrounding expression, and in
`1<<(d-1)` the type `uint32`, so the model does the same. Lean takes a shift
count modulo the width and Go does not; the theorems need `d ≤ 11`, where the
two agree.
-/

namespace PqKaiburr

/-- `compress` in `lattice.go`. The multiplier is `ceil(2^36 / q)`. -/
def compress (x : UInt16) (d : Nat) : UInt16 :=
  let dividend : UInt64 := (x.toUInt64 <<< UInt64.ofNat d) + 3329 / 2
  let quotient : UInt64 := (dividend * 20642679) >>> 36
  quotient.toUInt16 &&& ((1 <<< UInt16.ofNat d) - 1)

/-- `decompress` in `lattice.go`. -/
def decompress (y : UInt16) (d : Nat) : UInt16 :=
  ((y.toUInt32 * (3329 : UInt32) + ((1 : UInt32) <<< UInt32.ofNat (d - 1)))
    >>> UInt32.ofNat d).toUInt16

/-- The multiply-and-shift in `compress` is an exact division by q for every
dividend below `2^25`. The largest dividend `compress` sees, at `d = 11`, is
`3328 * 2^11 + 1664 = 6817408`. -/
theorem magic_div (D : Nat) (h : D < 2 ^ 25) : D * 20642679 / 2 ^ 36 = D / 3329 := by
  omega

/-- The mask `1<<d - 1`, as `uint16`, is `2^d - 1`. -/
theorem mask_toNat (d : Nat) (hd : d < 16) :
    ((1 <<< UInt16.ofNat d) - 1 : UInt16).toNat = 2 ^ d - 1 := by
  have h1 : 2 ^ d ≤ 2 ^ 15 := Nat.pow_le_pow_right (by decide) (by omega)
  have h2 : 0 < 2 ^ d := Nat.two_pow_pos d
  simp only [UInt16.toNat_sub, UInt16.toNat_shiftLeft, UInt16.toNat_ofNat',
    UInt16.toNat_ofNat, Nat.shiftLeft_eq]
  rw [Nat.mod_eq_of_lt (a := d) (by omega), Nat.mod_eq_of_lt (a := d) (by omega)]
  omega

/-- `compress` computes `floor((2^d * x + floor(q/2)) / q) mod 2^d` for every
reduced `x` and every `d` from 1 to 11, which covers the 1, 4, 5, 10 and 11 of
ML-KEM. No `uint64` operation wraps on that range. -/
theorem compress_spec (x : UInt16) (d : Nat) (hx : Reduced x) (hd1 : 1 ≤ d)
    (hd : d ≤ 11) :
    (compress x d).toNat = (2 ^ d * x.toNat + 3329 / 2) / 3329 % 2 ^ d := by
  unfold Reduced at hx
  have hP : 2 ^ d ≤ 2 ^ 11 := Nat.pow_le_pow_right (by decide) hd
  have hP0 : 0 < 2 ^ d := Nat.two_pow_pos d
  have hxP : x.toNat * 2 ^ d ≤ 3328 * 2 ^ 11 := Nat.mul_le_mul (by omega) hP
  have hdiv := magic_div (x.toNat * 2 ^ d + 1664) (by omega)
  have hdvd : 2 ^ d ∣ 2 ^ 16 := Nat.pow_dvd_pow 2 (by omega)
  unfold compress
  simp only [UInt16.toNat_and, mask_toNat d (by omega), Nat.and_two_pow_sub_one_eq_mod,
    UInt64.toNat_toUInt16, UInt64.toNat_shiftRight, UInt64.toNat_mul, UInt64.toNat_add,
    UInt64.toNat_shiftLeft, UInt16.toNat_toUInt64, UInt64.toNat_ofNat',
    UInt64.toNat_ofNat, UInt64.toNat_div, Nat.shiftLeft_eq, Nat.shiftRight_eq_div_pow]
  rw [Nat.mod_mod_of_dvd _ hdvd, Nat.mod_eq_of_lt (a := d) (by omega),
    Nat.mod_eq_of_lt (a := d) (by omega)]
  simp only [Nat.reducePow, Nat.reduceMod, Nat.reduceDiv] at hdiv ⊢
  rw [Nat.mod_eq_of_lt (a := x.toNat * 2 ^ d) (by omega),
    Nat.mod_eq_of_lt (a := x.toNat * 2 ^ d + 1664) (by omega),
    Nat.mod_eq_of_lt (a := (x.toNat * 2 ^ d + 1664) * 20642679) (by omega), hdiv,
    Nat.mul_comm x.toNat]

/-- The formula in `compress_spec` is rounding to the nearest integer, ties
up, of `2^d * x / q`, written as `floor((2 * 2^d * x + q) / (2q))`: the two
agree for every numerator because `2 * 2^d * x + q` is odd and so never a
multiple of `2q`. -/
theorem compress_round (n : Nat) :
    (n + 3329 / 2) / 3329 = (2 * n + 3329) / (2 * 3329) := by
  omega

/-- `decompress` computes `floor((q * y + 2^(d-1)) / 2^d)`, which is
`q / 2^d * y` rounded to the nearest integer with ties up, for every `y`
below `2^d` and every `d` from 1 to 11, and the result is reduced. No
`uint32` operation wraps on that range. -/
theorem decompress_spec (y : UInt16) (d : Nat) (hy : y.toNat < 2 ^ d) (hd1 : 1 ≤ d)
    (hd : d ≤ 11) :
    (decompress y d).toNat = (3329 * y.toNat + 2 ^ (d - 1)) / 2 ^ d ∧
      Reduced (decompress y d) := by
  have hP : 2 ^ d ≤ 2 ^ 11 := Nat.pow_le_pow_right (by decide) hd
  have hh : 2 ^ d = 2 * 2 ^ (d - 1) := by
    rw [← Nat.pow_succ']
    congr 1
    omega
  -- With y ≤ 2^d - 1 the numerator is below q * 2^d.
  have hlt : (3329 * y.toNat + 2 ^ (d - 1)) / 2 ^ d < 3329 := by
    have hy' : 3329 * y.toNat + 2 ^ (d - 1) < 3329 * 2 ^ d := by omega
    exact Nat.div_lt_of_lt_mul (by rw [Nat.mul_comm (2 ^ d)]; exact hy')
  have hval : (decompress y d).toNat = (3329 * y.toNat + 2 ^ (d - 1)) / 2 ^ d := by
    unfold decompress
    simp only [UInt32.toNat_toUInt16, UInt32.toNat_shiftRight, UInt32.toNat_add,
      UInt32.toNat_mul, UInt32.toNat_shiftLeft, UInt16.toNat_toUInt32,
      UInt32.toNat_ofNat', UInt32.toNat_ofNat, Nat.shiftLeft_eq,
      Nat.shiftRight_eq_div_pow]
    rw [Nat.mod_eq_of_lt (a := d) (by omega), Nat.mod_eq_of_lt (a := d - 1) (by omega),
      Nat.mod_eq_of_lt (a := d - 1) (by omega), Nat.mod_eq_of_lt (a := d) (by omega)]
    simp only [Nat.reducePow, Nat.reduceMod] at hP ⊢
    rw [Nat.one_mul, Nat.mod_eq_of_lt (a := y.toNat * 3329) (by omega),
      Nat.mod_eq_of_lt (a := 2 ^ (d - 1)) (by omega),
      Nat.mod_eq_of_lt (a := y.toNat * 3329 + 2 ^ (d - 1)) (by omega), Nat.mul_comm y.toNat]
    apply Nat.mod_eq_of_lt
    omega
  refine ⟨hval, ?_⟩
  unfold Reduced
  rw [hval]
  exact hlt

/-! ## One bit -/

/-- `compress` at `d = 1` returns 1 exactly on the interval `[833, 2496]`. -/
theorem compress_one_iff (x : UInt16) (hx : Reduced x) :
    (compress x 1).toNat = 1 ↔ 833 ≤ x.toNat ∧ x.toNat ≤ 2496 := by
  rw [compress_spec x 1 hx (by decide) (by decide)]
  unfold Reduced at hx
  omega

/-- `compress` at `d = 1` returns a bit. -/
theorem compress_one_bit (x : UInt16) (hx : Reduced x) : (compress x 1).toNat < 2 := by
  rw [compress_spec x 1 hx (by decide) (by decide)]
  omega

/-- The same interval, stated as distances: `compress x 1` is 1 exactly when
`x` is strictly closer to `q/2` than to 0 and to q. Distances are doubled so
that `q/2 = 1664.5` is the integer 3329. -/
theorem compress_one_nearest (x : UInt16) (hx : Reduced x) :
    (compress x 1).toNat = 1 ↔
      (if 2 * x.toNat ≥ 3329 then 2 * x.toNat - 3329 else 3329 - 2 * x.toNat)
        < 2 * min x.toNat (3329 - x.toNat) := by
  rw [compress_one_iff x hx]
  unfold Reduced at hx
  split <;> omega

/-- `decompress` at `d = 1` maps a bit `b` to `b * (q+1)/2`: 0 to 0 and 1 to
1665. -/
theorem decompress_one (b : UInt16) (hb : b.toNat < 2) :
    (decompress b 1).toNat = 1665 * b.toNat := by
  rw [(decompress_spec b 1 hb (by decide) (by decide)).1]
  omega

/-- The one-bit round trip: compressing a decompressed bit returns it. -/
theorem compress_decompress_one (b : UInt16) (hb : b.toNat < 2) :
    compress (decompress b 1) 1 = b := by
  have hd := decompress_spec b 1 hb (by decide) (by decide)
  apply UInt16.toNat_inj.mp
  rw [compress_spec _ 1 hd.2 (by decide) (by decide), decompress_one b hb]
  obtain h | h : b.toNat = 0 ∨ b.toNat = 1 := by omega
  all_goals rw [h]

/-- The decoding margin decryption relies on: a bit survives an additive
error `e` modulo q, applied to its decompressed value, whenever `e` is in
`[-832, 831]`. The range is asymmetric because 1 decompresses to 1665 rather
than to `q/2 = 1664.5`. -/
theorem compress_decompress_noise (b : UInt16) (hb : b.toNat < 2) (e : Int)
    (he1 : -832 ≤ e) (he2 : e ≤ 831) :
    compress (UInt16.ofNat (((decompress b 1).toNat + e) % 3329).toNat) 1 = b := by
  rw [decompress_one b hb]
  have hlt : (((1665 * b.toNat : Nat) + e) % 3329).toNat < 3329 := by omega
  have hv : (UInt16.ofNat (((1665 * b.toNat : Nat) + e) % 3329).toNat).toNat
      = (((1665 * b.toNat : Nat) + e) % 3329).toNat := by
    rw [UInt16.toNat_ofNat']
    omega
  have hr : Reduced (UInt16.ofNat (((1665 * b.toNat : Nat) + e) % 3329).toNat) := by
    unfold Reduced
    omega
  apply UInt16.toNat_inj.mp
  rw [compress_spec _ 1 hr (by decide) (by decide), hv]
  obtain h | h : b.toNat = 0 ∨ b.toNat = 1 := by omega
  all_goals rw [h]; simp only [Nat.reducePow, Nat.reduceMul, Nat.reduceDiv]; omega

/-- The margin is tight: an error of 832 on the bit 1 or of -833 on either bit
flips it. -/
theorem compress_decompress_noise_tight :
    compress (UInt16.ofNat ((1665 + 832) % 3329)) 1 = 0 ∧
      compress (UInt16.ofNat ((1665 + 3329 - 833) % 3329)) 1 = 0 ∧
      compress (UInt16.ofNat ((0 + 3329 - 833) % 3329)) 1 = 1 := by
  decide

end PqKaiburr
