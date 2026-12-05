import PqSphinx.Bytes

/-!
# The length prefix

A frame starts with its payload length as a BigSize. The packet theorems do not
depend on the BigSize byte layout, only on one law: the decoder reads back what
the encoder wrote, whatever follows it. `LenCodec` is any encoder and decoder,
and `LenCodec.Lawful` is that law, which the theorems that parse a frame take as
a hypothesis. `bigSize` is the BigSize codec of `crypto.go`, and
`bigSize_lawful` proves it satisfies the law, so the theorems apply to it.
-/

namespace PqSphinx

/-- A length-prefix codec. `dec` returns the decoded value and the number of
bytes it consumed, or `none` if the input does not start with a valid
prefix. -/
structure LenCodec where
  /-- Encodes a length. -/
  enc : Nat → Bytes
  /-- Decodes a length from the front of a byte string. -/
  dec : Bytes → Option (Nat × Nat)

/-- The law the round-trip theorems need: decoding an encoded value returns it
and the encoding's length, whatever bytes follow. It is required only below
`2 ^ 64`, the range BigSize covers. -/
def LenCodec.Lawful (c : LenCodec) : Prop :=
  ∀ n, n < 2 ^ 64 → ∀ rest, c.dec (c.enc n ++ rest) = some (n, (c.enc n).length)

/-- The low `w` bytes of `n`, most significant first. -/
def beBytes : Nat → Nat → Bytes
  | 0, _ => []
  | w + 1, n => beBytes w (n / 256) ++ [(n % 256).toUInt8]

/-- A big-endian byte string read as a number. -/
def beNat (l : Bytes) : Nat :=
  l.foldl (fun acc b => acc * 256 + b.toNat) 0

/-- `bigSizeLen` in `crypto.go`: the length of a value's minimal BigSize. -/
def bigSizeLen (v : Nat) : Nat :=
  if v < 0xfd then 1 else if v ≤ 0xffff then 3 else if v ≤ 0xffffffff then 5 else 9

/-- `appendBigSize` in `crypto.go`. -/
def bigSizeEnc (v : Nat) : Bytes :=
  if v < 0xfd then [v.toUInt8]
  else if v ≤ 0xffff then 0xfd :: beBytes 2 v
  else if v ≤ 0xffffffff then 0xfe :: beBytes 4 v
  else 0xff :: beBytes 8 v

/-- `readBigSize` in `crypto.go`, including its rejection of short input and
of non-minimal encodings. -/
def bigSizeDec : Bytes → Option (Nat × Nat)
  | [] => none
  | b :: t =>
    let (v, n) :=
      if b = 0xfd then (beNat (t.take 2), 3)
      else if b = 0xfe then (beNat (t.take 4), 5)
      else if b = 0xff then (beNat (t.take 8), 9)
      else (b.toNat, 1)
    if t.length < n - 1 then none
    else if bigSizeLen v ≠ n then none
    else some (v, n)

/-- The BigSize codec. -/
def bigSize : LenCodec := ⟨bigSizeEnc, bigSizeDec⟩

@[simp] theorem length_beBytes (w n : Nat) : (beBytes w n).length = w := by
  induction w generalizing n with
  | zero => rfl
  | succ w ih => simp [beBytes, ih]

theorem beNat_append_single (l : Bytes) (b : UInt8) :
    beNat (l ++ [b]) = beNat l * 256 + b.toNat := by
  simp [beNat, List.foldl_append]

theorem beNat_beBytes (w n : Nat) : beNat (beBytes w n) = n % 256 ^ w := by
  induction w generalizing n with
  | zero => simp [beBytes, beNat]; omega
  | succ w ih =>
    rw [beBytes, beNat_append_single, ih, Nat.pow_succ, Nat.mul_comm (256 ^ w),
      Nat.mod_mul]
    simp
    omega

/-- The BigSize encoding of `v` is `bigSizeLen v` bytes. -/
theorem length_bigSizeEnc (v : Nat) : (bigSizeEnc v).length = bigSizeLen v := by
  unfold bigSizeEnc bigSizeLen
  split
  · rfl
  · split
    · simp
    · split <;> simp

private theorem toUInt8_ne {v : Nat} (hv : v < 0xfd) (c : UInt8) (hc : 0xfd ≤ c.toNat) :
    v.toUInt8 ≠ c := by
  intro h
  have := congrArg UInt8.toNat h
  simp at this
  omega

/-- BigSize satisfies the codec law. -/
theorem bigSize_lawful : bigSize.Lawful := by
  intro v hv rest
  simp only [bigSize, bigSizeEnc]
  by_cases h1 : v < 0xfd
  · have a := toUInt8_ne h1 0xfd (by decide)
    have b := toUInt8_ne h1 0xfe (by decide)
    have c := toUInt8_ne h1 0xff (by decide)
    simp [h1, bigSizeDec, a, b, c, bigSizeLen]
    omega
  · by_cases h2 : v ≤ 0xffff
    · have hm : v % 65536 = v := Nat.mod_eq_of_lt (by omega)
      simp [h1, h2, hm, bigSizeDec, List.take_left', beNat_beBytes, bigSizeLen]
    · by_cases h3 : v ≤ 0xffffffff
      · have hm : v % 4294967296 = v := Nat.mod_eq_of_lt (by omega)
        simp [h1, h2, h3, hm, bigSizeDec, List.take_left', beNat_beBytes, bigSizeLen]
      · have hm : v % 18446744073709551616 = v := Nat.mod_eq_of_lt (by omega)
        simp [h1, h2, h3, hm, bigSizeDec, List.take_left', beNat_beBytes, bigSizeLen]

/-- BigSize never consumes more than 9 bytes. -/
theorem bigSizeDec_consumed_le (l : Bytes) (v k : Nat)
    (h : bigSizeDec l = some (v, k)) : k ≤ 9 := by
  cases l with
  | nil => simp [bigSizeDec] at h
  | cons b t =>
    simp only [bigSizeDec] at h
    split at h <;> (try split at h) <;> (try split at h) <;>
      (try split at h) <;> simp at h <;> omega

end PqSphinx
