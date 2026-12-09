import PqSphinx.Bytes

/-!
# The failure message

A transcription of `failure.go`: `encryptError` and `EncryptError` build the
failure packet at the hop that fails, `wrapErr` is `WrapError`, the layer
each hop adds on the way back, and `decryptError` is `DecryptError`, which
the origin runs to name the failing hop and recover its message.

What is abstracted, as in `Model.lean`:

* Each hop's `ammag` stream is an arbitrary keystream, and its `um` HMAC an
  arbitrary function of the body. The only fact used about the MAC is its
  output length, `H`, which is 32 in the Go code.
* Key derivation. Each hop is handed its two functions directly, so the
  model starts where the origin and the hop hold the same shared secret.
* The error values. `Verdict` says which of Go's four outcomes a call has,
  not which wrapped error it carries.

Go's `uint16` length fields are modelled by `u16` and `readU16`. Go casts
the length to `uint16`, which wraps; `u16` agrees with that cast for every
value below `2^16`, and every theorem here assumes that bound, which
`EncryptError` enforces for the message and which holds for the pad length
it computes.
-/

namespace PqSphinx

/-- One hop of the return path as the origin sees it: the two functions its
shared secret determines. -/
structure FHop where
  /-- The hop's `ammag` keystream. -/
  ks : Keystream
  /-- The hop's HMAC under its `um` key, over a failure body. -/
  um : Bytes → Bytes

/-- `u16 n` is `n` as two big-endian bytes, Go's `AppendUint16` of
`uint16(n)` for `n < 2^16`. -/
def u16 (n : Nat) : Bytes := [UInt8.ofNat (n / 256), UInt8.ofNat n]

/-- `readU16 b` is Go's `binary.BigEndian.Uint16(b)` for `b` of two bytes or
more. -/
def readU16 (b : Bytes) : Nat := (b.getD 0 0).toNat * 256 + (b.getD 1 0).toNat

/-- The plaintext body the failing hop authenticates:
`failure_len | failuremsg | pad_len | pad`. -/
def failureBody (msg : Bytes) (pad : Nat) : Bytes :=
  u16 msg.length ++ msg ++ u16 pad ++ zeros pad

/-- `WrapError`: one hop's `ammag` layer. -/
def wrapErr (h : FHop) (p : Bytes) : Bytes := xorKs h.ks 0 p

/-- `encryptError`: the failure packet with an explicit pad length, the HMAC
followed by the body, under the failing hop's own layer. -/
def encryptError (h : FHop) (msg : Bytes) (pad : Nat) : Bytes :=
  wrapErr h (h.um (failureBody msg pad) ++ failureBody msg pad)

/-- The longest failure message the length field describes,
`maxFailureSize`. -/
def maxFailureSize : Nat := 0xffff

/-- The minimum length of message plus padding, `FailureDataSize`. -/
def failureDataSize : Nat := 256

/-- `EncryptError`: refuse a message the length field cannot describe, and
pad a short one to `failureDataSize`. Natural subtraction is Go's
`max(0, FailureDataSize-len(failure))`. -/
def EncryptError (h : FHop) (msg : Bytes) : Option Bytes :=
  if msg.length > maxFailureSize then none
  else some (encryptError h msg (failureDataSize - msg.length))

/-- `wrapAll hs x` is the packet `x` after every hop of `hs` has added its
layer on the way back, the last hop of `hs` first. With `hs` the hops before
the failing one, it is what reaches the origin. -/
def wrapAll (hs : List FHop) (x : Bytes) : Bytes := hs.foldr wrapErr x

/-- `strip hs p` is the packet `p` with the layers of `hs` removed in route
order, as the origin's loop removes them. -/
def strip (hs : List FHop) (p : Bytes) : Bytes := hs.foldl (fun p h => wrapErr h p) p

variable (H : Nat)

/-- A packet verifies under a hop when its first `H` bytes are the hop's
HMAC of the rest. -/
def Verifies (h : FHop) (p : Bytes) : Prop := h.um (p.drop H) = p.take H

instance (h : FHop) (p : Bytes) : Decidable (Verifies H h p) :=
  inferInstanceAs (Decidable (_ = _))

/-- The message an authenticated body carries, or `none` when its length
field leaves no room for the two-byte pad length after it. The pad length
and the pad are not read, as in Go. -/
def parseBody (body : Bytes) : Option Bytes :=
  if readU16 body > body.length - 4 then none
  else some ((body.drop 2).take (readU16 body))

/-- The loop of `DecryptError`. `found` is the first hop whose HMAC verified,
with its parsed message; once it is set, the loop keeps stripping layers and
ignores further matches, as the Go loop does. -/
def decryptLoop : List FHop → Nat → Bytes → Option (Nat × Option Bytes) →
    Option (Nat × Option Bytes)
  | [], _, _, found => found
  | h :: hs, i, p, found =>
    let p' := wrapErr h p
    let found' := match found with
      | some s => some s
      | none => if Verifies H h p' then some (i, parseBody (p'.drop H)) else none
    decryptLoop hs (i + 1) p' found'

/-- What `DecryptError` returns, without the error values' text. -/
inductive Verdict where
  /-- `ErrFailureSize` before the loop: the packet is shorter than `H + 4`. -/
  | short
  /-- `ErrFailureOrigin`: no hop's HMAC verified. -/
  | noOrigin
  /-- `ErrFailureSize` with an index: the hop's HMAC verified but its length
  field overruns the body. -/
  | malformed (origin : Nat)
  /-- Success: the failing hop and its message. -/
  | ok (origin : Nat) (msg : Bytes)
  deriving DecidableEq, Repr

/-- `DecryptError` over the route's hops in order, the first hop first. -/
def decryptError (hops : List FHop) (p : Bytes) : Verdict :=
  if p.length < H + 4 then .short
  else match decryptLoop H hops 0 p none with
    | none => .noOrigin
    | some (i, none) => .malformed i
    | some (i, some m) => .ok i m

/-- `NoTag hs x` says that no hop of `hs` finds its own valid HMAC on the
packet it received when `x` is carried back through `hs`. Hop `j` of `hs`
receives `wrapAll (hs.drop (j+1)) x`, which is also what the origin holds
after stripping the layers of hops `0` to `j`. For an honest failure this is
the event that no hop before the failing one sees a chance HMAC match; for a
packet a corrupting hop emitted, it is the event that the corrupter did not
forge the HMAC of any honest hop closer to the origin. -/
def NoTag (h : Nat) : List FHop → Bytes → Prop
  | [], _ => True
  | hop :: hs, x => ¬ Verifies h hop (wrapAll hs x) ∧ NoTag h hs x

/-- The size law for one hop's MAC. -/
def MacSized (h : FHop) : Prop := ∀ b, (h.um b).length = H

/-! ## Facts about the pieces -/

@[simp] theorem wrapErr_wrapErr (h : FHop) (p : Bytes) : wrapErr h (wrapErr h p) = p := by
  simp [wrapErr]

@[simp] theorem length_wrapErr (h : FHop) (p : Bytes) : (wrapErr h p).length = p.length := by
  simp [wrapErr]

@[simp] theorem length_wrapAll (hs : List FHop) (x : Bytes) :
    (wrapAll hs x).length = x.length := by
  induction hs with
  | nil => rfl
  | cons h hs ih => simp [wrapAll, List.foldr] at *; exact ih

theorem wrapAll_cons (h : FHop) (hs : List FHop) (x : Bytes) :
    wrapAll (h :: hs) x = wrapErr h (wrapAll hs x) := rfl

theorem strip_cons (h : FHop) (hs : List FHop) (p : Bytes) :
    strip (h :: hs) p = strip hs (wrapErr h p) := rfl

/-- Stripping the layers of `hs` undoes carrying a packet back through `hs`. -/
@[simp] theorem strip_wrapAll (hs : List FHop) (x : Bytes) : strip hs (wrapAll hs x) = x := by
  induction hs generalizing x with
  | nil => rfl
  | cons h hs ih => rw [wrapAll_cons, strip_cons, wrapErr_wrapErr, ih]

/-- Every packet is some packet carried back through `hs`. -/
@[simp] theorem wrapAll_strip (hs : List FHop) (p : Bytes) : wrapAll hs (strip hs p) = p := by
  induction hs generalizing p with
  | nil => rfl
  | cons h hs ih => rw [wrapAll_cons, strip_cons, ih, wrapErr_wrapErr]

theorem readU16_u16 (n : Nat) (rest : Bytes) (hn : n < 65536) : readU16 (u16 n ++ rest) = n := by
  simp only [readU16, u16]
  simp
  omega

@[simp] theorem length_u16 (n : Nat) : (u16 n).length = 2 := rfl

@[simp] theorem length_failureBody (msg : Bytes) (pad : Nat) :
    (failureBody msg pad).length = msg.length + pad + 4 := by
  simp [failureBody]; omega

theorem parseBody_failureBody (msg : Bytes) (pad : Nat) (hm : msg.length < 65536) :
    parseBody (failureBody msg pad) = some msg := by
  have hr : readU16 (failureBody msg pad) = msg.length := by
    unfold failureBody
    simp only [List.append_assoc]
    exact readU16_u16 _ _ hm
  unfold parseBody
  rw [hr, ite_eq_right (by simp)]
  simp [failureBody, u16]

/-! ## The loop -/

/-- Once a hop has matched, the loop's answer does not change. -/
theorem decryptLoop_found (hs : List FHop) (i : Nat) (p : Bytes) (s : Nat × Option Bytes) :
    decryptLoop H hs i p (some s) = some s := by
  induction hs generalizing i p with
  | nil => rfl
  | cons h hs ih => exact ih _ _

/-- The hops before the one that failed are transparent: if none of them
finds its own HMAC on the packet it received, the origin's loop over the
whole route gives what a loop over the rest of the route, started at the
packet those hops were handed, would give, with indices shifted. -/
theorem decryptLoop_wrapAll (pre post : List FHop) (i : Nat) (x : Bytes)
    (hno : NoTag H pre x) :
    decryptLoop H (pre ++ post) i (wrapAll pre x) none =
      decryptLoop H post (i + pre.length) x none := by
  induction pre generalizing i with
  | nil => rfl
  | cons h pre ih =>
    obtain ⟨hv, hrest⟩ := hno
    simp only [List.cons_append, decryptLoop, wrapAll_cons, wrapErr_wrapErr, ite_eq_right hv]
    rw [ih _ hrest]
    simp [Nat.add_assoc, Nat.add_comm 1]

/-- The hop at the head of the rest of the route verifies the packet it built
itself. -/
theorem verifies_encryptError (h : FHop) (msg : Bytes) (pad : Nat) (hs : MacSized H h) :
    Verifies H h (wrapErr h (encryptError h msg pad)) := by
  unfold Verifies encryptError
  rw [wrapErr_wrapErr]
  have hl := hs (failureBody msg pad)
  rw [List.drop_left' hl, List.take_left' hl]

/-! ## Round trip -/

/-- The round trip with the route given as the hops before the failing one,
the failing hop, and the hops after it. -/
theorem decryptError_roundTrip_split (pre : List FHop) (h : FHop) (post : List FHop)
    (msg : Bytes) (pad : Nat) (hm : msg.length < 65536) (hs : MacSized H h)
    (hno : NoTag H pre (encryptError h msg pad)) :
    decryptError H (pre ++ h :: post) (wrapAll pre (encryptError h msg pad)) =
      .ok pre.length msg := by
  have hl := hs (failureBody msg pad)
  unfold decryptError
  have hpl : (wrapAll pre (encryptError h msg pad)).length = H + (msg.length + pad + 4) := by
    simp [encryptError, hl]
  rw [ite_eq_right (by omega), decryptLoop_wrapAll H _ _ 0 _ hno]
  simp only [decryptLoop, Nat.zero_add, ite_eq_left (verifies_encryptError H _ msg pad hs),
    decryptLoop_found]
  rw [encryptError, wrapErr_wrapErr, List.drop_left' hl, parseBody_failureBody msg pad hm]

/-- **Round trip.** On a route of any length, a failure built by hop `i`
with any message the length field describes and any pad length, carried
back through hops `i-1` to `0`, is attributed by the origin to hop `i` with
the original message. The hypotheses are that hop `i`'s MAC has the HMAC
length, and `NoTag`: no hop before `i` finds its own HMAC on the packet it
forwarded. -/
theorem decryptError_roundTrip (hops : List FHop) (i : Nat) (hi : i < hops.length)
    (msg : Bytes) (pad : Nat) (hm : msg.length < 65536)
    (hs : MacSized H hops[i])
    (hno : NoTag H (hops.take i) (encryptError hops[i] msg pad)) :
    decryptError H hops (wrapAll (hops.take i) (encryptError hops[i] msg pad)) = .ok i msg := by
  have hsplit : hops.take i ++ hops[i] :: hops.drop (i + 1) = hops := by simp
  have hlen : (hops.take i).length = i := by simp; omega
  have := decryptError_roundTrip_split H (hops.take i) hops[i] (hops.drop (i + 1)) msg pad hm hs hno
  rw [hsplit, hlen] at this
  exact this

/-- The round trip for `EncryptError`: when it accepts a message, the origin
recovers that message and the failing hop's index. -/
theorem EncryptError_roundTrip (hops : List FHop) (i : Nat) (hi : i < hops.length)
    (msg pkt : Bytes) (henc : EncryptError hops[i] msg = some pkt)
    (hs : MacSized H hops[i]) (hno : NoTag H (hops.take i) pkt) :
    decryptError H hops (wrapAll (hops.take i) pkt) = .ok i msg := by
  unfold EncryptError at henc
  split at henc
  · simp at henc
  · cases henc
    exact decryptError_roundTrip H hops i hi msg _ (by unfold maxFailureSize at *; omega) hs hno

/-! ## Attribution under corruption -/

/-- Shift the hop index of a verdict. -/
def Verdict.shift (k : Nat) : Verdict → Verdict
  | .malformed j => .malformed (j + k)
  | .ok j m => .ok (j + k) m
  | v => v

/-- **Corruption.** Let hop `c = pre.length` emit any packet `y` at all, and
let the hops before it, `pre`, carry it back honestly. If none of those
hops finds its own HMAC on what it received (`NoTag`, the event that the
corrupter did not forge an honest earlier hop's HMAC), then the origin's
verdict is the verdict a route made of hop `c` onward gives on `y`, with
every index shifted by `c`. In particular it depends only on `y` and on the
hops from `c` on. -/
theorem decryptError_corrupt (pre post : List FHop) (y : Bytes) (hno : NoTag H pre y) :
    decryptError H (pre ++ post) (wrapAll pre y) =
      (decryptError H post y).shift pre.length := by
  unfold decryptError
  rw [length_wrapAll, decryptLoop_wrapAll H pre post 0 y hno, Nat.zero_add]
  split
  · rfl
  · -- The shifted loop's answer is the unshifted one with every index moved.
    have key : ∀ (hs : List FHop) (i k : Nat) (p : Bytes) (f : Option (Nat × Option Bytes)),
        decryptLoop H hs (i + k) p (f.map fun s => (s.1 + k, s.2)) =
          (decryptLoop H hs i p f).map fun s => (s.1 + k, s.2) := by
      intro hs
      induction hs with
      | nil => intro i k p f; rfl
      | cons h hs ih =>
        intro i k p f
        cases f with
        | some s => simp [decryptLoop, decryptLoop_found]
        | none =>
          simp only [decryptLoop, Option.map_none]
          by_cases hv : Verifies H h (wrapErr h p)
          · simp only [ite_eq_left hv, decryptLoop_found, Option.map_some]
          · simp only [ite_eq_right hv]
            rw [show i + k + 1 = (i + 1) + k by omega]
            exact ih (i + 1) k _ none
    have := key post 0 pre.length y none
    simp only [Nat.zero_add, Option.map_none] at this
    rw [this]
    cases decryptLoop H post 0 y none with
    | none => rfl
    | some s =>
      obtain ⟨j, m⟩ := s
      cases m <;> simp [Verdict.shift]

/-- The index a verdict names, if any. -/
def Verdict.origin : Verdict → Option Nat
  | .malformed j => some j
  | .ok j _ => some j
  | _ => none

/-- **No blame closer to the origin.** Under the same hypothesis, a
corrupting hop `c` cannot make the origin name any hop before it: the
origin names hop `c`, a hop after it, or no hop. -/
theorem decryptError_corrupt_origin (pre post : List FHop) (y : Bytes) (hno : NoTag H pre y)
    (j : Nat) (hj : (decryptError H (pre ++ post) (wrapAll pre y)).origin = some j) :
    pre.length ≤ j := by
  rw [decryptError_corrupt H pre post y hno] at hj
  cases hv : decryptError H post y <;> simp [hv, Verdict.shift, Verdict.origin] at hj <;> omega

/-! ## What a named origin means -/

/-- **Blame is evidence.** Whatever packet reaches the origin, if the origin
names hop `j` (with a message or as malformed), then the route splits as
`pre ++ h :: post` with `pre.length = j`, hop `j`'s HMAC verifies on the
packet with the layers of hops `0` to `j` removed, and no earlier hop's
HMAC verified on the packet it received when that packet is carried back.
This holds with no hypothesis on the MACs. -/
theorem decryptError_origin_verifies (hops : List FHop) (p : Bytes) (j : Nat)
    (hj : (decryptError H hops p).origin = some j) :
    ∃ pre h post, hops = pre ++ h :: post ∧ pre.length = j ∧
      NoTag H pre (strip pre p) ∧ Verifies H h (wrapErr h (strip pre p)) := by
  -- The loop's first match is preceded only by non-matches.
  have key : ∀ (hs : List FHop) (i : Nat) (p : Bytes) (s : Nat × Option Bytes),
      decryptLoop H hs i p none = some s →
      ∃ pre h post, hs = pre ++ h :: post ∧ i + pre.length = s.1 ∧
        NoTag H pre (strip pre p) ∧ Verifies H h (wrapErr h (strip pre p)) := by
    intro hs
    induction hs with
    | nil => intro i p s h; simp [decryptLoop] at h
    | cons h hs ih =>
      intro i p s hl
      simp only [decryptLoop] at hl
      by_cases hv : Verifies H h (wrapErr h p)
      · rw [ite_eq_left hv, decryptLoop_found] at hl
        cases hl
        exact ⟨[], h, hs, rfl, rfl, trivial, hv⟩
      · rw [ite_eq_right hv] at hl
        obtain ⟨pre, h', post, hsplit, hidx, hno, hver⟩ := ih _ _ _ hl
        refine ⟨h :: pre, h', post, by simp [hsplit], by simp; omega, ?_, ?_⟩
        · refine ⟨?_, ?_⟩
          · simpa [strip_cons, wrapAll_strip] using hv
          · simpa [strip_cons] using hno
        · simpa [strip_cons] using hver
  unfold decryptError at hj
  split at hj
  · simp [Verdict.origin] at hj
  · split at hj
    · simp [Verdict.origin] at hj
    · rename_i i hl
      simp [Verdict.origin] at hj
      obtain ⟨pre, h, post, hs, hidx, hno, hv⟩ := key _ _ _ _ hl
      exact ⟨pre, h, post, hs, by simp at hidx; omega, hno, hv⟩
    · rename_i i m hl
      simp [Verdict.origin] at hj
      obtain ⟨pre, h, post, hs, hidx, hno, hv⟩ := key _ _ _ _ hl
      exact ⟨pre, h, post, hs, by simp at hidx; omega, hno, hv⟩

end PqSphinx
