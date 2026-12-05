import PqSphinx.Model

/-!
# P3: parser safety

`peel` on an arbitrary packet, under an arbitrary keystream, MAC and length
codec, either fails or returns slices that lie inside the routing info. In the
Go code every slice expression in `Process` is then in bounds, and a forwarded
packet has the sizes the next hop's own size check demands, so it can be fed
to `peel` again.

List operations in Lean cannot fault, so "in bounds" is stated as arithmetic on
the offsets the Go code slices at: the frame end never passes `R`. Nothing here
assumes anything of the codec: the bound comes from `peel`'s own check, which is
the property the Go code relies on when it converts the attacker-chosen length.
-/

namespace PqSphinx

variable (g : Geometry)

/-- **P3.** If `peel` accepts a packet, the packet had the right sizes and a
matching MAC, the decoded frame ends inside the routing info, the payload is
the slice the frame names, and a forwarded packet is well sized with a nonzero
`next_hmac`. -/
theorem peel_safe (ks : Keystream) (mac : Bytes → Bytes → Bytes) (p : Packet)
    (r : Peeled) (hp : peel g ks mac p = some r) :
    p.ct.length = g.C ∧ p.ri.length = g.R ∧ mac p.ct p.ri = p.hmac ∧
    ∃ len k, g.codec.dec (xorKs ks 0 p.ri) = some (len, k) ∧
      k + len + g.H ≤ g.R ∧
      match r with
      | .final pl =>
        pl = ((xorKs ks 0 p.ri).drop k).take len ∧ pl.length = len
      | .forward pl nx =>
        k + len + g.H + g.C ≤ g.R ∧
        pl = ((xorKs ks 0 p.ri).drop k).take len ∧ pl.length = len ∧
        nx.ct = ((xorKs ks 0 p.ri).drop (k + len + g.H)).take g.C ∧
        nx.hmac = ((xorKs ks 0 p.ri).drop (k + len)).take g.H ∧
        nx.ct.length = g.C ∧ nx.ri.length = g.R ∧ nx.hmac.length = g.H ∧
        nx.hmac ≠ zeros g.H := by
  unfold peel at hp
  split at hp
  · contradiction
  rename_i hsz
  simp only [ne_eq, not_or, Decidable.not_not] at hsz
  obtain ⟨hct, hri⟩ := hsz
  split at hp
  · contradiction
  rename_i hmac
  simp only [ne_eq, Decidable.not_not] at hmac
  refine ⟨hct, hri, hmac, ?_⟩
  dsimp only at hp
  split at hp
  · contradiction
  rename_i len k hdec
  refine ⟨len, k, hdec, ?_⟩
  split at hp
  · contradiction
  rename_i hb
  refine ⟨by omega, ?_⟩
  split at hp
  · simp only [Option.some.injEq] at hp
    subst hp
    simp only [List.length_take, List.length_drop, length_xorKs, hri, true_and]
    omega
  · rename_i hnz
    split at hp
    · contradiction
    rename_i hb2
    simp only [Option.some.injEq] at hp
    subst hp
    simp only [List.length_take, List.length_drop, length_xorKs, hri,
      List.length_append, length_zeros, true_and]
    refine ⟨by omega, by omega, by omega, by omega, by omega, hnz⟩

/-- `peel`'s bounds check is the Go check. `Process` tests
`payloadLen > riSize-lenSize-HMACSize` in unsigned arithmetic, which is
meaningful only if the subtraction does not wrap. Under BigSize the prefix is
at most 9 bytes, and `Params.Validate` requires `R ≥ 9 + H` (41 bytes), so the
subtraction cannot wrap and the two checks reject exactly the same lengths. -/
theorem boundsCheck_eq_go (l : Bytes) (len k R H : Nat)
    (hdec : bigSizeDec l = some (len, k)) (hR : 9 + H ≤ R) :
    k + H ≤ R ∧ (R < k + len + H ↔ R - k - H < len) := by
  have := bigSizeDec_consumed_le l len k hdec
  omega

end PqSphinx
