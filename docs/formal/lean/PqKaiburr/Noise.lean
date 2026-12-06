import PqKaiburr.Field

/-!
# Noise sampling

A transcription of `bitAt`, `cbd2` and `kaiburrNoise` in `kem/lattice.go`.

The samplers' loops are split in two here. `kaiburrCoeff` and `cbd2Coeff` are
the loop bodies: one coefficient, computed from a bit source `bit`, where
`bit j` stands for the Go expression `bitAt(buf, b+j)`. `kaiburrSample` and
`cbd2Sample` put them back into the loop over the 256 coefficients, with the
bit source read from the buffer by `bitAt`.

The theorems are about one coefficient as a function of its input bits, for
every assignment of those bits. That every bit of a uniformly random buffer is
an independent fair coin, so that the counts below are probabilities, is the
usual reading of the sampler's input and is not modelled.
-/

namespace PqKaiburr

/-- `bitAt` in `lattice.go`. A read past the end of the buffer, where Go would
panic, reads a zero byte here; the samplers never read past the end of the
buffer `sampleNoise` allocates. -/
def bitAt (buf : List UInt8) (i : Nat) : UInt16 :=
  ((buf.getD (i >>> 3) 0) >>> UInt8.ofNat (i &&& 7)).toUInt16 &&& 1

/-- `bitAt` reads bit `i % 8` of byte `i / 8`, least significant first. -/
theorem bitAt_spec (buf : List UInt8) (i : Nat) :
    (bitAt buf i).toNat = (buf.getD (i / 8) 0).toNat / 2 ^ (i % 8) % 2 := by
  have h7 : i &&& 7 = i % 8 := Nat.and_two_pow_sub_one_eq_mod i 3
  unfold bitAt
  simp only [UInt16.toNat_and, UInt8.toNat_toUInt16, UInt8.toNat_shiftRight,
    UInt8.toNat_ofNat', h7, Nat.shiftRight_eq_div_pow]
  have h1 : (1 : UInt16).toNat = 2 ^ 1 - 1 := rfl
  rw [h1, Nat.and_two_pow_sub_one_eq_mod]
  have : i % 8 % 2 ^ 8 % 8 = i % 8 := by omega
  rw [this, Nat.pow_one]

/-- `bitAt` returns 0 or 1. -/
theorem bitAt_le_one (buf : List UInt8) (i : Nat) : (bitAt buf i).toNat ≤ 1 := by
  rw [bitAt_spec]
  omega

/-- The loop body of `kaiburrNoise`'s sampler: one coefficient of the noise
family f(t). `bit j` is `bitAt(buf, b+j)`. -/
def kaiburrCoeff (t : Nat) (bit : Nat → UInt16) : UInt16 :=
  let a1 := bit 0
  let prod := (List.range' 1 (t - 2)).foldl (fun p j => p &&& bit j) a1
  let sign := bit (t - 1)
  -- Select between the magnitude and its negation without branching on the
  -- sign.
  let mag : UInt16 := 1 - a1 + 2 * prod
  let neg := feSub 0 mag
  let mask : UInt16 := -sign
  (mag &&& mask) ||| (neg &&& ~~~mask)

/-- The sampler `kaiburrNoise(t)` builds: coefficient `i` reads bits `t*i` to
`t*i + t - 1` of the buffer. -/
def kaiburrSample (t : Nat) (buf : List UInt8) : List UInt16 :=
  (List.range 256).map fun i => kaiburrCoeff t (fun j => bitAt buf (t * i + j))

/-- The loop body of `cbd2`: one coefficient of the centered binomial
distribution with eta = 2. -/
def cbd2Coeff (bit : Nat → UInt16) : UInt16 :=
  let x := bit 0 + bit 1
  let y := bit 2 + bit 3
  feSub x y

/-- The sampler `cbd2`. -/
def cbd2Sample (buf : List UInt8) : List UInt16 :=
  (List.range 256).map fun i => cbd2Coeff (fun j => bitAt buf (4 * i + j))

/-- The paper's formula for f(t), with the bits `a_1` to `a_t` as `a 0` to
`a (t-1)`: `(2*a_t - 1) * (1 - a_1 + 2 * a_1*a_2*...*a_(t-1))`. -/
def kaiburrFormula (t : Nat) (a : Nat → Nat) : Int :=
  (2 * (a (t - 1) : Int) - 1) *
    (1 - (a 0 : Int) + 2 * (((List.range (t - 1)).map a).prod : Nat))

/-- A centered integer as a field element: its least non-negative residue. -/
def toField (z : Int) : Nat := (z % 3329).toNat

/-! ## The product loop -/

/-- On 0 and 1, AND is multiplication. -/
theorem and_eq_mul (x y : Nat) (hx : x ≤ 1) (hy : y ≤ 1) : (x &&& y) = x * y := by
  obtain rfl | rfl : x = 0 ∨ x = 1 := by omega
  · simp
  · obtain rfl | rfl : y = 0 ∨ y = 1 := (by omega)
    · decide
    · decide

/-- The `prod &= bitAt(...)` loop multiplies its bits together. -/
theorem fold_and (bit : Nat → UInt16) (hb : ∀ j, (bit j).toNat ≤ 1) :
    ∀ n s (p : UInt16), p.toNat ≤ 1 →
      ((List.range' s n).foldl (fun p j => p &&& bit j) p).toNat
        = p.toNat * ((List.range' s n).map (fun j => (bit j).toNat)).prod
  | 0, s, p, _ => by simp
  | n + 1, s, p, hp => by
    have hand : (p &&& bit s).toNat = p.toNat * (bit s).toNat := by
      rw [UInt16.toNat_and, and_eq_mul _ _ hp (hb s)]
    have hle : (p &&& bit s).toNat ≤ 1 := by
      rw [hand]
      have := Nat.mul_le_mul hp (hb s)
      omega
    rw [List.range'_succ, List.foldl_cons, fold_and bit hb n (s + 1) _ hle, hand,
      List.map_cons, List.prod_cons, Nat.mul_assoc]

/-- A product of bits is a bit. -/
theorem prod_le_one (l : List Nat) (h : ∀ x ∈ l, x ≤ 1) : l.prod ≤ 1 := by
  induction l with
  | nil => simp
  | cons x xs ih =>
    rw [List.prod_cons]
    have hx := h x (List.mem_cons_self ..)
    have hxs := ih (fun y hy => h y (List.mem_cons_of_mem _ hy))
    obtain hx0 | hx1 : x = 0 ∨ x = 1 := by omega
    · simp [hx0]
    · simp [hx1, hxs]

/-! ## The branchless select -/

/-- A `uint16` whose value is at most 1 is 0 or 1. -/
theorem uint16_bit (x : UInt16) (h : x.toNat ≤ 1) : x = 0 ∨ x = 1 := by
  obtain h0 | h1 : x.toNat = 0 ∨ x.toNat = 1 := by omega
  · exact Or.inl (UInt16.toNat_inj.mp h0)
  · exact Or.inr (UInt16.toNat_inj.mp h1)

/-- The tail of `kaiburrCoeff`, from the magnitude to the masked select, on
three bits: it is the field element of `(2*sign - 1) * (1 - a1 + 2*prod)`.
All eight combinations are checked by evaluation, including the one
(`a1 = 0`, `prod = 1`) that the loop cannot produce. -/
theorem select_spec (a1 p s : UInt16) (ha : a1.toNat ≤ 1) (hp : p.toNat ≤ 1)
    (hs : s.toNat ≤ 1) :
    (let mag : UInt16 := 1 - a1 + 2 * p
     let neg := feSub 0 mag
     let mask : UInt16 := -s
     (mag &&& mask) ||| (neg &&& ~~~mask)).toNat
      = toField ((2 * (s.toNat : Int) - 1) * (1 - (a1.toNat : Int) + 2 * (p.toNat : Int))) := by
  rcases uint16_bit a1 ha with rfl | rfl <;> rcases uint16_bit p hp with rfl | rfl <;>
    rcases uint16_bit s hs with rfl | rfl <;> decide

/-! ## The formula -/

/-- For every `t ≥ 2` and every assignment of bits, the Go loop body computes
the field element of the paper's formula. -/
theorem kaiburrCoeff_spec (t : Nat) (ht : 2 ≤ t) (bit : Nat → UInt16)
    (hb : ∀ j, (bit j).toNat ≤ 1) :
    (kaiburrCoeff t bit).toNat = toField (kaiburrFormula t (fun j => (bit j).toNat)) := by
  have hfold := fold_and bit hb (t - 2) 1 (bit 0) (hb 0)
  have hprod : ((List.range' 1 (t - 2)).foldl (fun p j => p &&& bit j) (bit 0)).toNat ≤ 1 := by
    rw [hfold]
    have hl : ((List.range' 1 (t - 2)).map (fun j => (bit j).toNat)).prod ≤ 1 := by
      apply prod_le_one
      intro x hx
      simp only [List.mem_map] at hx
      obtain ⟨j, _, rfl⟩ := hx
      exact hb j
    have := Nat.mul_le_mul (hb 0) hl
    omega
  unfold kaiburrCoeff
  simp only
  rw [select_spec _ _ _ (hb 0) hprod (hb (t - 1)), hfold]
  unfold kaiburrFormula
  have hr : List.range (t - 1) = 0 :: List.range' 1 (t - 2) := by
    rw [List.range_eq_range', show t - 1 = (t - 2) + 1 by omega, List.range'_succ]
  rw [hr, List.map_cons, List.prod_cons]

/-- Every coefficient `kaiburrSample` produces is the field element of the
paper's formula applied to its `t` bits of the buffer, least significant
first. -/
theorem kaiburrSample_spec (t : Nat) (ht : 2 ≤ t) (buf : List UInt8) (i : Nat)
    (hi : i < 256) :
    ((kaiburrSample t buf)[i]'(by simp [kaiburrSample]; exact hi)).toNat
      = toField (kaiburrFormula t (fun j => (bitAt buf (t * i + j)).toNat)) := by
  simp only [kaiburrSample, List.getElem_map, List.getElem_range]
  exact kaiburrCoeff_spec t ht _ (fun j => bitAt_le_one buf _)

/-- The formula's value is in `{-2, ..., 2}` for every `t ≥ 2` and every
assignment of bits. -/
theorem kaiburrFormula_range (t : Nat) (ht : 2 ≤ t) (a : Nat → Nat) (ha : ∀ j, a j ≤ 1) :
    -2 ≤ kaiburrFormula t a ∧ kaiburrFormula t a ≤ 2 := by
  unfold kaiburrFormula
  have hr : List.range (t - 1) = 0 :: List.range' 1 (t - 2) := by
    rw [List.range_eq_range', show t - 1 = (t - 2) + 1 by omega, List.range'_succ]
  rw [hr, List.map_cons, List.prod_cons]
  have hrest : ((List.range' 1 (t - 2)).map a).prod ≤ 1 := by
    apply prod_le_one
    intro x hx
    simp only [List.mem_map] at hx
    obtain ⟨j, _, rfl⟩ := hx
    exact ha j
  have h0 := ha 0
  have hs := ha (t - 1)
  generalize ((List.range' 1 (t - 2)).map a).prod = r at hrest
  obtain h | h : a 0 = 0 ∨ a 0 = 1 := (by omega) <;>
    obtain h' | h' : r = 0 ∨ r = 1 := (by omega) <;>
    obtain h'' | h'' : a (t - 1) = 0 ∨ a (t - 1) = 1 := (by omega) <;>
    simp [h, h', h''] <;> decide

/-! ## The distribution -/

/-- Bit `j` of `v`, least significant first. -/
def bitsOf (v j : Nat) : Nat := v / 2 ^ j % 2

/-- How many of the `2^t` assignments of a coefficient's bits make the Go
loop body output the field element `c`. -/
def countOutputs (t : Nat) (c : UInt16) : Nat :=
  ((List.range (2 ^ t)).filter
    (fun v => kaiburrCoeff t (fun j => UInt16.ofNat (bitsOf v j)) == c)).length

/-- How many of the `2^t` assignments make the paper's formula equal `c`. -/
def countFormula (t : Nat) (c : Int) : Nat :=
  ((List.range (2 ^ t)).filter (fun v => kaiburrFormula t (bitsOf v) == c)).length

/-- The exact distribution of f(4) over its 16 inputs, for the Go loop body
(field elements 2, q-2, 1, q-1, 0) and for the formula (2, -2, 1, -1, 0). The
five counts add up to 16, so no other value occurs. -/
theorem kaiburr_distribution_4 :
    countOutputs 4 2 = 1 ∧ countOutputs 4 3327 = 1 ∧ countOutputs 4 1 = 4 ∧
      countOutputs 4 3328 = 4 ∧ countOutputs 4 0 = 6 ∧
    countFormula 4 2 = 1 ∧ countFormula 4 (-2) = 1 ∧ countFormula 4 1 = 4 ∧
      countFormula 4 (-1) = 4 ∧ countFormula 4 0 = 6 := by
  decide

/-- The exact distribution of f(6) over its 64 inputs. -/
theorem kaiburr_distribution_6 :
    countOutputs 6 2 = 1 ∧ countOutputs 6 3327 = 1 ∧ countOutputs 6 1 = 16 ∧
      countOutputs 6 3328 = 16 ∧ countOutputs 6 0 = 30 ∧
    countFormula 6 2 = 1 ∧ countFormula 6 (-2) = 1 ∧ countFormula 6 1 = 16 ∧
      countFormula 6 (-1) = 16 ∧ countFormula 6 0 = 30 := by
  decide

set_option maxRecDepth 16384 in
/-- The exact distribution of f(8) over its 256 inputs. -/
theorem kaiburr_distribution_8 :
    countOutputs 8 2 = 1 ∧ countOutputs 8 3327 = 1 ∧ countOutputs 8 1 = 64 ∧
      countOutputs 8 3328 = 64 ∧ countOutputs 8 0 = 126 ∧
    countFormula 8 2 = 1 ∧ countFormula 8 (-2) = 1 ∧ countFormula 8 1 = 64 ∧
      countFormula 8 (-1) = 64 ∧ countFormula 8 0 = 126 := by
  decide

/-! ## cbd2 -/

/-- `cbd2`'s loop body is `a_0 + a_1 - a_2 - a_3` modulo q on any bits. -/
theorem cbd2Coeff_spec (bit : Nat → UInt16) (hb : ∀ j, (bit j).toNat ≤ 1) :
    ((cbd2Coeff bit).toNat : Int)
      = ((bit 0).toNat + (bit 1).toNat - (bit 2).toNat - (bit 3).toNat : Int) % 3329 := by
  have h0 := hb 0
  have h1 := hb 1
  have h2 := hb 2
  have h3 := hb 3
  have hx := feAdd_noOverflow (bit 0) (bit 1) (by unfold Reduced; omega) (by unfold Reduced; omega)
  have hy := feAdd_noOverflow (bit 2) (bit 3) (by unfold Reduced; omega) (by unfold Reduced; omega)
  unfold cbd2Coeff
  simp only
  rw [feSub_spec _ _ (by unfold Reduced; omega) (by unfold Reduced; omega), hx, hy]
  omega

set_option maxRecDepth 8192 in
/-- At `t = 4` the Kaiburr loop body and `cbd2`'s produce the same multiset
of field elements over all 16 inputs: the same distribution, reached by a
different map from bits to values. -/
theorem kaiburr4_perm_cbd2 :
    ((List.range 16).map (fun v => kaiburrCoeff 4 (fun j => UInt16.ofNat (bitsOf v j)))).Perm
      ((List.range 16).map (fun v => cbd2Coeff (fun j => UInt16.ofNat (bitsOf v j)))) := by
  decide

end PqKaiburr
