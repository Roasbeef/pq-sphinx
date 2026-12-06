import PqKaiburr.Compress

/-!
# Bit packing

A transcription of `packBits` and `unpackBits` in `kem/lattice.go` (FIPS 203,
algorithms 5 and 6), and the proof that unpacking what was packed returns the
values, for every list of values below `2^d` and every `d` from 1 to 12.

The Go functions work on a fixed array of 256 values. Here the values are a
list of any length, and `unpackBits` takes the count. Both loops keep the Go
state: a `uint32` accumulator `acc`, a bit count `n`, and in `unpackBits` a
byte position `pos`. The inner `for` loops are the recursive functions
`flush` and `fill`.

The proofs go through numbers: a byte string is read as a little-endian
number (`natOfBytes`), and a list of `d`-bit values as the number whose base
`2^d` digits they are (`natOfValues`). `packBits_spec` says packing produces
the bytes of that number, and `unpackBits_spec` says unpacking reads base
`2^d` digits from the bytes' number.
-/

namespace PqKaiburr

/-! ## The model -/

/-- The inner loop of `packBits`: while at least 8 bits are held, append the
low byte and shift it out. The pattern `n + 8` is the loop condition
`n >= 8`; writing it as a pattern makes the recursion structural, so the
kernel can evaluate it. -/
def flush (out : List UInt8) (acc : UInt32) : Nat → List UInt8 × UInt32 × Nat
  | n + 8 => flush (out ++ [acc.toUInt8]) (acc >>> 8) n
  | n => (out, acc, n)

/-- The outer loop of `packBits`, over the remaining values. -/
def packLoop (d : Nat) : List UInt16 → List UInt8 → UInt32 → Nat → List UInt8
  | [], out, _, _ => out
  | v :: vs, out, acc, n =>
    let acc := acc ||| (v.toUInt32 <<< UInt32.ofNat n)
    let n := n + d
    let r := flush out acc n
    packLoop d vs r.1 r.2.1 r.2.2

/-- `packBits` in `lattice.go`: appends the values to `out`, `d` bits each. -/
def packBits (out : List UInt8) (values : List UInt16) (d : Nat) : List UInt8 :=
  packLoop d values out 0 0

/-- The inner loop of `unpackBits`: while fewer than `d` bits are held, read
the next byte above them. A read past the end of `b`, where Go would panic,
reads a zero byte here. -/
def fill (b : List UInt8) (d : Nat) (acc : UInt32) (n pos : Nat) : UInt32 × Nat × Nat :=
  if n < d then
    fill b d (acc ||| ((b.getD pos 0).toUInt32 <<< UInt32.ofNat n)) (n + 8) (pos + 1)
  else (acc, n, pos)
termination_by d - n
decreasing_by omega

/-- The outer loop of `unpackBits`, for `k` more values. -/
def unpackLoop (b : List UInt8) (d : Nat) : Nat → UInt32 → Nat → Nat → List UInt16
  | 0, _, _, _ => []
  | k + 1, acc, n, pos =>
    let r := fill b d acc n pos
    (r.1.toUInt16 &&& ((1 <<< UInt16.ofNat d) - 1)) ::
      unpackLoop b d k (r.1 >>> UInt32.ofNat d) (r.2.1 - d) r.2.2

/-- `unpackBits` in `lattice.go`: reads `count` values of `d` bits from `b`. -/
def unpackBits (b : List UInt8) (d count : Nat) : List UInt16 :=
  unpackLoop b d count 0 0 0

/-! ## Numbers -/

/-- A byte string as a little-endian number. -/
def natOfBytes : List UInt8 → Nat
  | [] => 0
  | x :: xs => x.toNat + 256 * natOfBytes xs

/-- A list of values as the number whose base `2^d` digits they are, least
significant first. -/
def natOfValues (d : Nat) : List UInt16 → Nat
  | [] => 0
  | v :: vs => v.toNat + 2 ^ d * natOfValues d vs

/-- `k` base `2^d` digits of `x`, least significant first. -/
def readValues (d : Nat) : Nat → Nat → List Nat
  | 0, _ => []
  | k + 1, x => x % 2 ^ d :: readValues d k (x / 2 ^ d)

theorem natOfBytes_append (out : List UInt8) (x : UInt8) :
    natOfBytes (out ++ [x]) = natOfBytes out + 2 ^ (8 * out.length) * x.toNat := by
  induction out with
  | nil => simp [natOfBytes]
  | cons y ys ih =>
    simp only [List.cons_append, natOfBytes, ih, List.length_cons]
    rw [show 8 * (ys.length + 1) = 8 * ys.length + 8 by omega, Nat.pow_add]
    grind

theorem natOfBytes_lt (b : List UInt8) : natOfBytes b < 2 ^ (8 * b.length) := by
  induction b with
  | nil => simp [natOfBytes]
  | cons y ys ih =>
    simp only [natOfBytes, List.length_cons]
    rw [show 8 * (ys.length + 1) = 8 + 8 * ys.length by omega, Nat.pow_add]
    have : y.toNat < 256 := y.toNat_lt
    have h : natOfBytes ys + 1 ≤ 2 ^ (8 * ys.length) := ih
    have h2 := Nat.mul_le_mul_left 256 h
    simp only [Nat.reducePow]
    omega

/-- Byte `pos` of a byte string is digit `pos` of its number, including past
the end, where both are zero. -/
theorem getD_eq_digit (b : List UInt8) (pos : Nat) :
    (b.getD pos 0).toNat = natOfBytes b / 2 ^ (8 * pos) % 256 := by
  induction b generalizing pos with
  | nil => simp [natOfBytes]
  | cons y ys ih =>
    have : y.toNat < 256 := y.toNat_lt
    cases pos with
    | zero => simp [natOfBytes]
    | succ p =>
      simp only [List.getD_cons_succ, ih, natOfBytes]
      rw [show 8 * (p + 1) = 8 + 8 * p by omega, Nat.pow_add, ← Nat.div_div_eq_div_mul]
      congr 2
      omega

/-- The low `m` bits shifted down by `d`. -/
theorem mod_pow_div (x d m : Nat) (h : d ≤ m) :
    x % 2 ^ m / 2 ^ d = x / 2 ^ d % 2 ^ (m - d) := by
  have hm : 2 ^ m = 2 ^ d * 2 ^ (m - d) := by rw [← Nat.pow_add]; congr 1; omega
  rw [hm, Nat.mod_mul, Nat.add_comm, Nat.mul_add_div (Nat.two_pow_pos d),
    Nat.div_eq_of_lt (Nat.mod_lt _ (Nat.two_pow_pos d)), Nat.add_zero]

/-- ORing bits above a value below `2^n` is adding them. -/
theorem or_shift (acc v n : Nat) (h : acc < 2 ^ n) : acc ||| v * 2 ^ n = acc + 2 ^ n * v := by
  rw [Nat.mul_comm, Nat.or_comm, ← Nat.two_pow_add_eq_or_of_lt h, Nat.add_comm]

/-! ## Packing -/

theorem flush_ge (out : List UInt8) (acc : UInt32) (n : Nat) (h : 8 ≤ n) :
    flush out acc n = flush (out ++ [acc.toUInt8]) (acc >>> 8) (n - 8) := by
  obtain ⟨m, rfl⟩ : ∃ m, n = m + 8 := ⟨n - 8, by omega⟩
  exact flush.eq_1 out acc m

theorem flush_lt (out : List UInt8) (acc : UInt32) (n : Nat) (h : n < 8) :
    flush out acc n = (out, acc, n) :=
  flush.eq_2 out acc n (fun m hm => by omega)

/-- `flush` emits the low bytes of the accumulator and keeps fewer than 8
bits, and the bytes written followed by the bits held are unchanged as a
number. Nothing wraps while fewer than 32 bits are held. -/
theorem flush_spec : ∀ (n : Nat) (out : List UInt8) (acc : UInt32),
    acc.toNat < 2 ^ n → n < 32 →
    let r := flush out acc n
    r.2.2 < 8 ∧ r.2.1.toNat < 2 ^ r.2.2 ∧ 8 * r.1.length + r.2.2 = 8 * out.length + n ∧
      natOfBytes r.1 + 2 ^ (8 * r.1.length) * r.2.1.toNat
        = natOfBytes out + 2 ^ (8 * out.length) * acc.toNat
  | n, out, acc, ha, hn => by
    rcases Nat.lt_or_ge n 8 with h | h
    · rw [flush_lt out acc n h]
      exact ⟨h, ha, rfl, rfl⟩
    · rw [flush_ge out acc n h]
      have hpow : 2 ^ n = 2 ^ (n - 8) * 2 ^ 8 := by rw [← Nat.pow_add]; congr 1; omega
      have hs : (acc >>> 8).toNat = acc.toNat / 2 ^ 8 := by
        rw [UInt32.toNat_shiftRight, Nat.shiftRight_eq_div_pow]
        rfl
      have hlt : (acc >>> 8).toNat < 2 ^ (n - 8) := by
        rw [hs]
        exact Nat.div_lt_of_lt_mul (by rw [Nat.mul_comm, ← hpow]; exact ha)
      obtain ⟨h1, h2, h3, h4⟩ := flush_spec (n - 8) (out ++ [acc.toUInt8]) (acc >>> 8) hlt (by omega)
      refine ⟨h1, h2, ?_, ?_⟩
      · rw [h3, List.length_append, List.length_singleton]
        omega
      · rw [h4, natOfBytes_append, List.length_append, List.length_singleton, hs,
          UInt32.toNat_toUInt8]
        have hm := Nat.mod_add_div acc.toNat (2 ^ 8)
        have hp : 2 ^ (8 * (out.length + 1)) = 2 ^ (8 * out.length) * 2 ^ 8 := by
          rw [← Nat.pow_add, Nat.mul_add, Nat.mul_one]
        rw [hp]
        generalize 2 ^ (8 * out.length) = A at *
        generalize acc.toNat = a at *
        grind
termination_by n => n

/-- The outer loop of `packBits`, started with fewer than 8 bits held: the
bytes written followed by the bits still held are the bytes already in
`out`, then the bits held at the start, then every value in `d` bits. -/
theorem packLoop_spec (d : Nat) (hd1 : 1 ≤ d) (hd : d ≤ 12) :
    ∀ (vs : List UInt16) (out : List UInt8) (acc : UInt32) (n : Nat),
      n < 8 → acc.toNat < 2 ^ n → (∀ v ∈ vs, v.toNat < 2 ^ d) →
      ∃ accf nf, nf < 8 ∧ accf < 2 ^ nf ∧
        8 * (packLoop d vs out acc n).length + nf = 8 * out.length + n + d * vs.length ∧
        natOfBytes (packLoop d vs out acc n) + 2 ^ (8 * (packLoop d vs out acc n).length) * accf
          = natOfBytes out + 2 ^ (8 * out.length) * (acc.toNat + 2 ^ n * natOfValues d vs)
  | [], out, acc, n, hn, ha, _ => by
    refine ⟨acc.toNat, n, hn, ha, ?_, ?_⟩ <;> simp [packLoop, natOfValues]
  | v :: vs, out, acc, n, hn, ha, hv => by
    have hv0 := hv v (List.mem_cons_self ..)
    have hvs : ∀ w ∈ vs, w.toNat < 2 ^ d := fun w hw => hv w (List.mem_cons_of_mem _ hw)
    have hdP : 2 ^ d ≤ 2 ^ 12 := Nat.pow_le_pow_right (by decide) hd
    have hnP : 2 ^ n ≤ 2 ^ 7 := Nat.pow_le_pow_right (by decide) (by omega)
    have hvn : v.toNat * 2 ^ n < 2 ^ 20 := by
      have := Nat.mul_le_mul (Nat.le_of_lt_succ (Nat.lt_of_lt_of_le hv0 hdP)) hnP
      simp only [Nat.reducePow] at this ⊢
      omega
    -- The new value lands above the bits held, so OR is addition.
    have hacc : (acc ||| (v.toUInt32 <<< UInt32.ofNat n)).toNat = acc.toNat + 2 ^ n * v.toNat := by
      rw [UInt32.toNat_or, UInt32.toNat_shiftLeft, UInt16.toNat_toUInt32, UInt32.toNat_ofNat',
        Nat.shiftLeft_eq, Nat.mod_eq_of_lt (a := n) (by omega),
        Nat.mod_eq_of_lt (a := n) (by omega), Nat.mod_eq_of_lt (a := v.toNat * 2 ^ n) (by omega)]
      exact or_shift _ _ _ ha
    have hlt : (acc ||| (v.toUInt32 <<< UInt32.ofNat n)).toNat < 2 ^ (n + d) := by
      rw [hacc, Nat.pow_add]
      have : acc.toNat + 2 ^ n * v.toNat < 2 ^ n + 2 ^ n * v.toNat := by omega
      have h2 : 2 ^ n + 2 ^ n * v.toNat = 2 ^ n * (v.toNat + 1) := by grind
      have h3 := Nat.mul_le_mul_left (2 ^ n) (show v.toNat + 1 ≤ 2 ^ d by omega)
      omega
    obtain ⟨f1, f2, f3, f4⟩ :=
      flush_spec (n + d) out (acc ||| (v.toUInt32 <<< UInt32.ofNat n)) hlt (by omega)
    obtain ⟨accf, nf, g1, g2, g3, g4⟩ := packLoop_spec d hd1 hd vs _ _ _ f1 f2 hvs
    refine ⟨accf, nf, g1, g2, ?_, ?_⟩
    · simp only [packLoop]
      rw [g3, List.length_cons]
      grind
    · simp only [packLoop]
      rw [g4, natOfValues]
      rw [hacc] at f4
      -- Rejoin the powers of two: the bits written after this value start
      -- at bit 8 * |out| + n + d.
      have hp : 2 ^ (8 * (flush out (acc ||| v.toUInt32 <<< UInt32.ofNat n) (n + d)).1.length) *
          2 ^ (flush out (acc ||| v.toUInt32 <<< UInt32.ofNat n) (n + d)).2.2
          = 2 ^ (8 * out.length) * 2 ^ n * 2 ^ d := by
        rw [← Nat.pow_add, ← Nat.pow_add, ← Nat.pow_add, f3, Nat.add_assoc]
      generalize (flush out (acc ||| v.toUInt32 <<< UInt32.ofNat n) (n + d)) = r at *
      grind

/-- Packing a list of values below `2^d` into an empty buffer, when `8` divides
the bit count, writes `d * length / 8` bytes whose little-endian number has
the values as its base `2^d` digits. -/
theorem packBits_spec (d : Nat) (hd1 : 1 ≤ d) (hd : d ≤ 12) (vs : List UInt16)
    (hv : ∀ v ∈ vs, v.toNat < 2 ^ d) (h8 : 8 ∣ d * vs.length) :
    natOfBytes (packBits [] vs d) = natOfValues d vs ∧
      8 * (packBits [] vs d).length = d * vs.length := by
  obtain ⟨accf, nf, g1, g2, g3, g4⟩ := packLoop_spec d hd1 hd vs [] 0 0 (by decide) (by decide) hv
  simp only [List.length_nil, Nat.mul_zero, Nat.add_zero, Nat.zero_add] at g3 g4
  have hnf : nf = 0 := by omega
  subst hnf
  simp only [Nat.pow_zero] at g2
  have : accf = 0 := by omega
  subst this
  unfold packBits
  simp only [natOfBytes, UInt32.toNat_zero, Nat.pow_zero, Nat.one_mul, Nat.mul_zero,
    Nat.add_zero, Nat.zero_add] at g4
  exact ⟨g4, by omega⟩

/-! ## Unpacking -/

/-- `fill` reads whole bytes above the bits held until at least `d` are
held. With `X` the input read as a number and shifted down by the bits
already consumed, the accumulator always holds the low `n` bits of `X`. -/
theorem fill_spec (b : List UInt8) (d : Nat) (hd : d ≤ 12) :
    ∀ (acc : UInt32) (n pos c : Nat),
      acc.toNat = natOfBytes b / 2 ^ c % 2 ^ n → 8 * pos = c + n → n < d + 8 →
      let r := fill b d acc n pos
      r.1.toNat = natOfBytes b / 2 ^ c % 2 ^ r.2.1 ∧ 8 * r.2.2 = c + r.2.1 ∧
        d ≤ r.2.1 ∧ r.2.1 < d + 8
  | acc, n, pos, c, ha, hp, hn => by
    rw [fill]
    split
    · rename_i h
      have hbyte := getD_eq_digit b pos
      have hnP : 2 ^ n ≤ 2 ^ 11 := Nat.pow_le_pow_right (by decide) (by omega)
      have hblt : (b.getD pos 0).toNat < 2 ^ 8 := (b.getD pos 0).toNat_lt
      have hbn : (b.getD pos 0).toNat * 2 ^ n < 2 ^ 32 := by
        have := Nat.mul_le_mul (Nat.le_of_lt_succ hblt) hnP
        simp only [Nat.reducePow] at this ⊢
        omega
      have hacc : (acc ||| (b.getD pos 0).toUInt32 <<< UInt32.ofNat n).toNat
          = natOfBytes b / 2 ^ c % 2 ^ (n + 8) := by
        rw [UInt32.toNat_or, UInt32.toNat_shiftLeft, UInt8.toNat_toUInt32, UInt32.toNat_ofNat',
          Nat.shiftLeft_eq, Nat.mod_eq_of_lt (a := n) (by omega),
          Nat.mod_eq_of_lt (a := n) (by omega), Nat.mod_eq_of_lt hbn,
          or_shift _ _ _ (by rw [ha]; exact Nat.mod_lt _ (Nat.two_pow_pos n)), ha, hbyte,
          hp, Nat.pow_add, ← Nat.div_div_eq_div_mul, Nat.pow_add, Nat.mod_mul]
      exact fill_spec b d hd _ (n + 8) (pos + 1) c hacc (by omega) (by omega)
    · rename_i h
      refine ⟨ha, hp, ?_, hn⟩
      show d ≤ n
      omega
termination_by _ n => d - n

/-- The outer loop of `unpackBits` reads base `2^d` digits from the input's
number, starting at the bits already consumed. -/
theorem unpackLoop_spec (b : List UInt8) (d : Nat) (hd1 : 1 ≤ d) (hd : d ≤ 12) :
    ∀ (k : Nat) (acc : UInt32) (n pos c : Nat),
      n < 8 → acc.toNat = natOfBytes b / 2 ^ c % 2 ^ n → 8 * pos = c + n →
      (unpackLoop b d k acc n pos).map UInt16.toNat = readValues d k (natOfBytes b / 2 ^ c)
  | 0, _, _, _, _, _, _, _ => by simp [unpackLoop, readValues]
  | k + 1, acc, n, pos, c, hn, ha, hp => by
    obtain ⟨f1, f2, f3, f4⟩ := fill_spec b d hd acc n pos c ha hp (by omega)
    simp only [unpackLoop, List.map_cons, readValues]
    generalize fill b d acc n pos = r at *
    have hdvd16 : 2 ^ d ∣ 2 ^ 16 := Nat.pow_dvd_pow 2 (by omega)
    have hdvdn : 2 ^ d ∣ 2 ^ r.2.1 := Nat.pow_dvd_pow 2 f3
    have hval : (r.1.toUInt16 &&& ((1 <<< UInt16.ofNat d) - 1)).toNat
        = natOfBytes b / 2 ^ c % 2 ^ d := by
      rw [UInt16.toNat_and, mask_toNat d (by omega), Nat.and_two_pow_sub_one_eq_mod,
        UInt32.toNat_toUInt16, Nat.mod_mod_of_dvd _ hdvd16, f1, Nat.mod_mod_of_dvd _ hdvdn]
    have hacc : (r.1 >>> UInt32.ofNat d).toNat = natOfBytes b / 2 ^ (c + d) % 2 ^ (r.2.1 - d) := by
      rw [UInt32.toNat_shiftRight, UInt32.toNat_ofNat', Nat.mod_eq_of_lt (a := d) (by omega),
        Nat.mod_eq_of_lt (a := d) (by omega), Nat.shiftRight_eq_div_pow, f1,
        mod_pow_div _ _ _ f3, Nat.div_div_eq_div_mul, ← Nat.pow_add]
    have ih := unpackLoop_spec b d hd1 hd k _ (r.2.1 - d) r.2.2 (c + d) (by omega) hacc (by omega)
    rw [hval, ih, Nat.div_div_eq_div_mul, ← Nat.pow_add]

/-- `unpackBits` reads `count` base `2^d` digits from the little-endian number
of its input. -/
theorem unpackBits_spec (b : List UInt8) (d count : Nat) (hd1 : 1 ≤ d) (hd : d ≤ 12) :
    (unpackBits b d count).map UInt16.toNat = readValues d count (natOfBytes b) := by
  have := unpackLoop_spec b d hd1 hd count 0 0 0 0 (by decide)
    (by simp [Nat.mod_one]) (by decide)
  simp only [Nat.pow_zero, Nat.div_one] at this
  exact this

/-- Reading the base `2^d` digits of a number built from values below `2^d`
returns the values. -/
theorem readValues_natOfValues (d : Nat) :
    ∀ (vs : List UInt16), (∀ v ∈ vs, v.toNat < 2 ^ d) →
      readValues d vs.length (natOfValues d vs) = vs.map UInt16.toNat
  | [], _ => rfl
  | v :: vs, hv => by
    have hv0 := hv v (List.mem_cons_self ..)
    have hvs : ∀ w ∈ vs, w.toNat < 2 ^ d := fun w hw => hv w (List.mem_cons_of_mem _ hw)
    have hP := Nat.two_pow_pos d
    simp only [List.length_cons, readValues, natOfValues, List.map_cons]
    rw [Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hv0, Nat.add_comm, Nat.mul_add_div hP,
      Nat.div_eq_of_lt hv0, Nat.add_zero, readValues_natOfValues d vs hvs]

/-- Two lists of `uint16` with the same values are equal. -/
theorem map_toNat_inj : ∀ (xs ys : List UInt16), xs.map UInt16.toNat = ys.map UInt16.toNat → xs = ys
  | [], [], _ => rfl
  | [], _ :: _, h => by simp at h
  | _ :: _, [], h => by simp at h
  | x :: xs, y :: ys, h => by
    simp only [List.map_cons, List.cons.injEq] at h
    rw [UInt16.toNat_inj.mp h.1, map_toNat_inj xs ys h.2]

/-- The round trip: for every `d` from 1 to 12 and every list of values below
`2^d` whose bit count is a multiple of 8 (256 values always are),
`unpackBits` returns exactly what `packBits` packed. -/
theorem unpackBits_packBits (d : Nat) (hd1 : 1 ≤ d) (hd : d ≤ 12) (vs : List UInt16)
    (hv : ∀ v ∈ vs, v.toNat < 2 ^ d) (h8 : 8 ∣ d * vs.length) :
    unpackBits (packBits [] vs d) d vs.length = vs := by
  apply map_toNat_inj
  rw [unpackBits_spec _ _ _ hd1 hd, (packBits_spec d hd1 hd vs hv h8).1,
    readValues_natOfValues d vs hv]

/-- The round trip at the ML-KEM widths, for the 256 values of a polynomial. -/
theorem unpackBits_packBits_256 (d : Nat) (hdset : d = 1 ∨ d = 4 ∨ d = 5 ∨ d = 10 ∨ d = 11 ∨ d = 12)
    (vs : List UInt16) (hlen : vs.length = 256) (hv : ∀ v ∈ vs, v.toNat < 2 ^ d) :
    unpackBits (packBits [] vs d) d 256 = vs := by
  rw [← hlen]
  exact unpackBits_packBits d (by omega) (by omega) vs hv (by rw [hlen]; omega)

/-! ## Packing after other bytes, unpacking before other bytes -/

theorem flush_append : ∀ (n : Nat) (out x : List UInt8) (acc : UInt32),
    flush (out ++ x) acc n = (out ++ (flush x acc n).1, (flush x acc n).2)
  | n, out, x, acc => by
    rcases Nat.lt_or_ge n 8 with h | h
    · rw [flush_lt _ _ _ h, flush_lt _ _ _ h]
    · rw [flush_ge _ _ _ h, flush_ge _ _ _ h, List.append_assoc]
      exact flush_append (n - 8) out _ _
termination_by n => n

theorem packLoop_append (d : Nat) : ∀ (vs : List UInt16) (out x : List UInt8) (acc : UInt32)
    (n : Nat), packLoop d vs (out ++ x) acc n = out ++ packLoop d vs x acc n
  | [], _, _, _, _ => rfl
  | v :: vs, out, x, acc, n => by
    simp only [packLoop]
    rw [flush_append]
    exact packLoop_append d vs out _ _ _

/-- `packBits` appends to its buffer and leaves what was there alone. -/
theorem packBits_append (out : List UInt8) (vs : List UInt16) (d : Nat) :
    packBits out vs d = out ++ packBits [] vs d := by
  have := packLoop_append d vs out [] 0 0
  simpa [packBits] using this

theorem natOfBytes_append_list (p r : List UInt8) :
    natOfBytes (p ++ r) = natOfBytes p + 2 ^ (8 * p.length) * natOfBytes r := by
  induction p with
  | nil => simp [natOfBytes]
  | cons y ys ih =>
    simp only [List.cons_append, natOfBytes, ih, List.length_cons]
    rw [show 8 * (ys.length + 1) = 8 + 8 * ys.length by omega, Nat.pow_add]
    grind

/-- Reading `k` digits ignores everything above the low `d * k` bits. -/
theorem readValues_add (d : Nat) : ∀ (k x y : Nat),
    readValues d k (x + 2 ^ (d * k) * y) = readValues d k x
  | 0, _, _ => rfl
  | k + 1, x, y => by
    have hp : 2 ^ (d * (k + 1)) = 2 ^ d * 2 ^ (d * k) := by
      rw [← Nat.pow_add]; congr 1; rw [Nat.mul_add, Nat.mul_one, Nat.add_comm]
    simp only [readValues]
    rw [hp, Nat.mul_assoc, Nat.add_mul_mod_self_left, Nat.add_mul_div_left _ _ (Nat.two_pow_pos d),
      readValues_add d k]

/-- The round trip as `encrypt` and `decrypt` use it: a polynomial packed
onto the end of a ciphertext that already holds other bytes, then unpacked
from its own offset with any further bytes after it, comes back unchanged. -/
theorem unpackBits_packBits_slice (d : Nat) (hd1 : 1 ≤ d) (hd : d ≤ 12) (vs : List UInt16)
    (hv : ∀ v ∈ vs, v.toNat < 2 ^ d) (h8 : 8 ∣ d * vs.length) (out rest : List UInt8) :
    unpackBits ((packBits out vs d).drop out.length ++ rest) d vs.length = vs := by
  rw [packBits_append, List.drop_left]
  apply map_toNat_inj
  have hs := packBits_spec d hd1 hd vs hv h8
  have hl : 8 * (packBits [] vs d).length = d * vs.length := hs.2
  rw [unpackBits_spec _ _ _ hd1 hd, natOfBytes_append_list, hl, readValues_add, hs.1,
    readValues_natOfValues d vs hv]

/-- `packBits` does not mask its values to `d` bits, though its comment says
it appends "the low d bits of each value". A value of 2 at `d = 1` sets the
bit of the next value. Its callers pass only values below `2^d`
(`compress` masks, and a reduced coefficient is below `2^12`), so this is a
comment that overstates, not a wrong encoding. -/
theorem packBits_unmasked :
    packBits [] [2, 0, 0, 0, 0, 0, 0, 0] 1 = [2] := by
  decide

end PqKaiburr
