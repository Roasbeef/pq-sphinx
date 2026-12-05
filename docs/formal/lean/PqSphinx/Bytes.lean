/-!
# Byte strings and stream-cipher XOR

A byte string is a `List UInt8`, and a keystream is an arbitrary function from
stream position to byte. Nothing here assumes anything about how the stream is
generated, so every theorem built on these definitions holds for any stream
cipher, ChaCha20 included.
-/

namespace PqSphinx

/-- A byte string. -/
abbrev Bytes := List UInt8

/-- A keystream: the byte at each position of one hop's cipher stream. -/
abbrev Keystream := Nat → UInt8

/-- `xorKs ks off l` XORs `l` with the keystream starting at position `off`,
so byte `j` of the result is `l[j] ^^^ ks (off + j)`. -/
def xorKs (ks : Keystream) (off : Nat) (l : Bytes) : Bytes :=
  l.mapIdx fun j b => b ^^^ ks (off + j)

/-- `zeros n` is `n` zero bytes. -/
def zeros (n : Nat) : Bytes := List.replicate n 0

@[simp] theorem length_xorKs (ks : Keystream) (off : Nat) (l : Bytes) :
    (xorKs ks off l).length = l.length := by
  simp [xorKs]

@[simp] theorem getElem_xorKs (ks : Keystream) (off : Nat) (l : Bytes) (i : Nat)
    (h : i < (xorKs ks off l).length) :
    (xorKs ks off l)[i] = l[i]'(by simpa using h) ^^^ ks (off + i) := by
  simp [xorKs]

@[simp] theorem length_zeros (n : Nat) : (zeros n).length = n := by
  simp [zeros]

@[simp] theorem getElem_zeros (n i : Nat) (h : i < (zeros n).length) :
    (zeros n)[i] = 0 := by
  simp [zeros]

/-- XORing the same keystream byte twice cancels. -/
@[simp] theorem xor_xor_cancel (a b : UInt8) : a ^^^ b ^^^ b = a := by
  rw [UInt8.xor_assoc, UInt8.xor_self, UInt8.xor_zero]

/-- Encrypting twice under the same stream and offset is the identity. -/
@[simp] theorem xorKs_xorKs (ks : Keystream) (off : Nat) (l : Bytes) :
    xorKs ks off (xorKs ks off l) = l := by
  apply List.ext_getElem <;> simp

end PqSphinx
