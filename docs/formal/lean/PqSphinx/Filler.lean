import PqSphinx.Model

/-!
# P2: the filler

The central fact is `tail_wrapAux`: at every hop, the last bytes of the routing
info that hop receives are the filler of the hops before it, exactly as
`generateFiller` would compute it after that many iterations. From it,
`fwdRi_wrapAux` shows that a forwarding hop's shift-and-extend turns its own
routing info into the next hop's, and `filler_correct` shows that after every
forwarding hop the final hop's routing info ends in the filler the origin
computed.

None of this needs the length codec or the MAC beyond its output length. It is
the keystream algebra alone, and holds for every combination of frame lengths
that fits in `R`.
-/

namespace PqSphinx

variable (g : Geometry)

/-- The routing info used by a list of forwarding frames: the length of the
filler they produce. -/
def prefLen (hs : List Hop) : Nat :=
  (hs.map (frameLen g · false)).sum

/-- The well-formedness every theorem assumes of a route: ciphertexts are `C`
bytes and MACs are `H` bytes. -/
structure WellSized (hs : List Hop) : Prop where
  /-- Every ciphertext has the KEM's size. -/
  ct_len : ∀ x ∈ hs, x.ct.length = g.C
  /-- Every MAC has the HMAC's size. -/
  mac_len : ∀ x ∈ hs, ∀ c r, (x.mac c r).length = g.H

theorem WellSized.tail {g : Geometry} {h : Hop} {hs : List Hop}
    (w : WellSized g (h :: hs)) : WellSized g hs :=
  ⟨fun x hx => w.ct_len x (List.mem_cons_of_mem _ hx),
   fun x hx => w.mac_len x (List.mem_cons_of_mem _ hx)⟩

@[simp] theorem prefLen_nil : prefLen g [] = 0 := rfl

@[simp] theorem prefLen_append (a b : List Hop) :
    prefLen g (a ++ b) = prefLen g a + prefLen g b := by
  simp [prefLen]

@[simp] theorem prefLen_cons (h : Hop) (hs : List Hop) :
    prefLen g (h :: hs) = frameLen g h false + prefLen g hs := by
  simp [prefLen]

theorem length_filler_foldl (hs : List Hop) (φ : Bytes) :
    (hs.foldl (fillerStep g) φ).length = φ.length + prefLen g hs := by
  induction hs generalizing φ with
  | nil => simp
  | cons h hs ih => simp [ih, fillerStep]; omega

/-- The filler is as long as the frames it replays. -/
@[simp] theorem length_filler (hs : List Hop) :
    (filler g hs).length = prefLen g hs := by
  simp [filler, length_filler_foldl]

theorem filler_append_single (hs : List Hop) (h : Hop) :
    filler g (hs ++ [h]) = fillerStep g (filler g hs) h := by
  simp [filler, List.foldl_append]

/-- The frames before the last take no more room than the whole route. -/
theorem prefLen_dropLast_le (h : Hop) (rest : List Hop) :
    prefLen g (h :: rest).dropLast ≤ routeLen g (h :: rest) := by
  induction rest generalizing h with
  | nil => simp
  | cons h' rest ih =>
    rw [List.dropLast_cons_cons, prefLen_cons]
    simp only [routeLen]
    have := ih h'
    omega

theorem frameLen_le_routeLen (h h' : Hop) (rest : List Hop) :
    frameLen g h false ≤ routeLen g (h :: h' :: rest) := by
  simp only [routeLen]; omega

theorem length_frame (h : Hop) (m c : Bytes) (hm : m.length = g.H)
    (hc : c.length = g.C) : (frame g h m c).length = frameLen g h false := by
  simp [frame, frameLen, hm, hc]; omega

theorem length_frame_final (h : Hop) :
    (frame g h (zeros g.H) []).length = frameLen g h true := by
  simp [frame, frameLen] <;> omega

/-- Every routing info the wrap produces is `R` bytes. -/
theorem length_wrapAux_ri (φ pad : Bytes) (hpad : pad.length = g.R)
    (hφ : φ.length ≤ g.R) (h : Hop) (rest : List Hop) :
    (wrapAux g φ pad h rest).ri.length = g.R := by
  induction rest generalizing h with
  | nil => simp [wrapAux, hpad] <;> omega
  | cons h' rest ih => simp [wrapAux, ih] <;> omega

theorem hmac_wrapAux (φ pad : Bytes) (h : Hop) (rest : List Hop) :
    (wrapAux g φ pad h rest).hmac =
      h.mac h.ct (wrapAux g φ pad h rest).ri := by
  cases rest <;> rfl

theorem ct_wrapAux (φ pad : Bytes) (h : Hop) (rest : List Hop) :
    (wrapAux g φ pad h rest).ct = h.ct := by
  cases rest <;> rfl

/-- The final hop's routing info ends in the filler, by the splice in the
wrap loop. -/
theorem tail_wrapAux_final (φ pad : Bytes) (hpad : pad.length = g.R) (h : Hop) :
    (wrapAux g φ pad h []).ri.drop (g.R - φ.length) = φ := by
  simp only [wrapAux]
  apply List.drop_left'
  simp [hpad] <;> omega

/-- **The tail invariant.** At hop `h`, with `pre` the hops before it and
`rest` the hops after it, the routing info `h` receives ends in the filler of
`pre`. For the first hop that is the empty filler, and for the final hop it is
the whole filler. -/
theorem tail_wrapAux (pad : Bytes) (hpad : pad.length = g.R) (φ : Bytes) :
    ∀ (rest pre : List Hop) (h : Hop),
      WellSized g (h :: rest) →
      prefLen g pre + routeLen g (h :: rest) ≤ g.R →
      φ = filler g (pre ++ (h :: rest).dropLast) →
      (wrapAux g φ pad h rest).ri.drop (g.R - prefLen g pre) = filler g pre := by
  intro rest
  induction rest with
  | nil =>
    intro pre h _ hfit hφ
    simp only [List.dropLast_singleton, List.append_nil] at hφ
    have hlen : φ.length = prefLen g pre := by simp [hφ]
    rw [← hlen, tail_wrapAux_final g φ pad hpad]
    exact hφ
  | cons h' rest ih =>
    intro pre h w hfit hφ
    have hL := frameLen_le_routeLen g h h' rest
    have hfit' : prefLen g (pre ++ [h]) + routeLen g (h' :: rest) ≤ g.R := by
      simp only [routeLen] at hfit; simp; omega
    have hφ' : φ = filler g ((pre ++ [h]) ++ (h' :: rest).dropLast) := by
      rw [hφ, List.dropLast_cons_cons]; simp
    have ihφ := ih (pre ++ [h]) h' w.tail hfit' hφ'
    rw [filler_append_single] at ihφ
    have hφlen : φ.length ≤ g.R := by
      have := prefLen_dropLast_le g h (h' :: rest)
      rw [hφ, length_filler, prefLen_append]; omega
    have hri := length_wrapAux_ri g φ pad hpad hφlen h' rest
    have hF := length_frame g h (wrapAux g φ pad h' rest).hmac h'.ct
      (by rw [hmac_wrapAux]; exact w.mac_len h' (by simp) _ _)
      (w.ct_len h' (by simp))
    have hT : prefLen g pre = (filler g pre).length := by simp
    simp only [wrapAux]
    apply List.ext_getElem
    · simp [hri, hF]; omega
    · intro t h₁ h₂
      have ht : t < prefLen g pre := by simpa using h₂
      -- Byte `t` of the induction hypothesis: the next hop's tail is the
      -- prefix filler encrypted once more under this hop's stream.
      have e1 : (wrapAux g φ pad h' rest).ri[g.R - (prefLen g pre +
            frameLen g h false) + t]'(by rw [hri]; omega) =
          (filler g pre)[t]'(by simpa using ht) ^^^
            h.ks (g.R - prefLen g pre + t) := by
        have key := congrArg (fun l => l[t]?) ihφ
        simp only [fillerStep, prefLen_append, prefLen_cons, prefLen_nil,
          Nat.add_zero] at key
        rw [List.getElem?_drop, List.getElem?_eq_getElem (by rw [hri]; omega),
          List.getElem?_eq_getElem (by simp; omega)] at key
        simp only [Option.some.injEq] at key
        rw [key]
        simp [← hT, ht]
      simp only [List.getElem_drop, getElem_xorKs, List.getElem_take,
        List.getElem_append]
      have hn : ¬ (g.R - prefLen g pre + t <
          (frame g h (wrapAux g φ pad h' rest).hmac h'.ct).length) := by
        rw [hF]; omega
      simp only [hn, ↓reduceDIte]
      have hidx : g.R - prefLen g pre + t -
          (frame g h (wrapAux g φ pad h' rest).hmac h'.ct).length =
          g.R - (prefLen g pre + frameLen g h false) + t := by
        rw [hF]; omega
      simp only [hidx, e1, Nat.zero_add, xor_xor_cancel]

/-- A forwarding hop's shift-and-extend turns the routing info it receives
into the routing info the wrap built for the next hop. The bytes it appends are
fresh keystream, and they match because the next hop's tail is the filler. -/
theorem fwdRi_wrapAux (pad : Bytes) (hpad : pad.length = g.R) (φ : Bytes)
    (pre : List Hop) (h h' : Hop) (rest : List Hop)
    (w : WellSized g (h :: h' :: rest))
    (hfit : prefLen g pre + routeLen g (h :: h' :: rest) ≤ g.R)
    (hφ : φ = filler g (pre ++ (h :: h' :: rest).dropLast)) :
    fwdRi g h (wrapAux g φ pad h (h' :: rest)).ri = (wrapAux g φ pad h' rest).ri := by
  have hL := frameLen_le_routeLen g h h' rest
  have hfit' : prefLen g (pre ++ [h]) + routeLen g (h' :: rest) ≤ g.R := by
    simp only [routeLen] at hfit; simp; omega
  have hφ' : φ = filler g ((pre ++ [h]) ++ (h' :: rest).dropLast) := by
    rw [hφ, List.dropLast_cons_cons]; simp
  have tail := tail_wrapAux g pad hpad φ rest (pre ++ [h]) h' w.tail hfit' hφ'
  rw [filler_append_single] at tail
  have hφlen : φ.length ≤ g.R := by
    have := prefLen_dropLast_le g h (h' :: rest)
    rw [hφ, length_filler, prefLen_append]; omega
  have hri := length_wrapAux_ri g φ pad hpad hφlen h' rest
  have hF := length_frame g h (wrapAux g φ pad h' rest).hmac h'.ct
    (by rw [hmac_wrapAux]; exact w.mac_len h' (by simp) _ _)
    (w.ct_len h' (by simp))
  have hT : prefLen g pre = (filler g pre).length := by simp
  simp only [fwdRi, wrapAux]
  apply List.ext_getElem
  · simp [hri, hF] <;> omega
  · intro m h₁ h₂
    have hm : m < g.R := by rw [hri] at h₂; exact h₂
    simp only [List.getElem_drop, getElem_xorKs, List.getElem_append,
      List.getElem_take, length_xorKs, List.length_take, hri, hF, getElem_zeros,
      List.length_append]
    by_cases hin : frameLen g h false + m < g.R
    · have hn : ¬ (frameLen g h false + m < frameLen g h false) := by omega
      simp only [Nat.lt_min, hin, true_and, ↓reduceDIte, Nat.zero_add, hn]
      have hlt : frameLen g h false + m < frameLen g h false + g.R := by omega
      simp only [hlt, ↓reduceDIte, xor_xor_cancel, Nat.add_sub_cancel_left]
    · have hn : ¬ (frameLen g h false + m < min g.R (frameLen g h false + g.R)) := by
        omega
      simp only [hn, ↓reduceDIte, UInt8.zero_xor, Nat.zero_add]
      -- Past the end, the byte is fresh keystream; the tail invariant says the
      -- next hop's routing info holds exactly that keystream there.
      have key := congrArg (fun l => l[m - (g.R - (prefLen g pre + frameLen g h false))]?) tail
      simp only [fillerStep, prefLen_append, prefLen_cons, prefLen_nil,
        Nat.add_zero] at key
      rw [List.getElem?_drop, List.getElem?_eq_getElem (by rw [hri]; omega),
        List.getElem?_eq_getElem (by simp; omega)] at key
      simp only [Option.some.injEq] at key
      have hidx : g.R - (prefLen g pre + frameLen g h false) +
          (m - (g.R - (prefLen g pre + frameLen g h false))) = m := by omega
      simp only [hidx] at key
      rw [key]
      have hge : ¬ (m - (g.R - (prefLen g pre + frameLen g h false)) <
          (filler g pre).length) := by rw [← hT]; omega
      simp only [getElem_xorKs, List.getElem_append, hge, ↓reduceDIte,
        getElem_zeros, UInt8.zero_xor]
      congr 1; rw [← hT]; omega

/-- Forwarding through every hop but the last, from the packet the first hop
receives, yields the final hop's routing info. -/
theorem fwd_chain (pad : Bytes) (hpad : pad.length = g.R) (φ : Bytes) :
    ∀ (rest pre : List Hop) (h : Hop),
      WellSized g (h :: rest) →
      prefLen g pre + routeLen g (h :: rest) ≤ g.R →
      φ = filler g (pre ++ (h :: rest).dropLast) →
      (h :: rest).dropLast.foldl (fun ri x => fwdRi g x ri) (wrapAux g φ pad h rest).ri =
        (wrapAux g φ pad ((h :: rest).getLast (List.cons_ne_nil _ _)) []).ri := by
  intro rest
  induction rest with
  | nil => intro pre h _ _ _; rfl
  | cons h' rest ih =>
    intro pre h w hfit hφ
    have hfit' : prefLen g (pre ++ [h]) + routeLen g (h' :: rest) ≤ g.R := by
      simp only [routeLen] at hfit; simp; omega
    have hφ' : φ = filler g ((pre ++ [h]) ++ (h' :: rest).dropLast) := by
      rw [hφ, List.dropLast_cons_cons]; simp
    rw [List.dropLast_cons_cons, List.foldl_cons,
      fwdRi_wrapAux g pad hpad φ pre h h' rest w hfit hφ, List.getLast_cons_cons]
    exact ih (pre ++ [h]) h' w.tail hfit' hφ'

/-- **P2.** For any route the wrap accepts, with any frame lengths that fit in
`R` and any keystreams, applying every forwarding hop's routing info
transformation in turn leaves a routing info of `R` bytes whose tail is exactly
the filler the origin computed. -/
theorem filler_correct (pad : Bytes) (hs : List Hop) (p : Packet)
    (w : WellSized g hs) (hp : wrap g pad hs = some p) :
    (hs.dropLast.foldl (fun ri x => fwdRi g x ri) p.ri).length = g.R ∧
    (hs.dropLast.foldl (fun ri x => fwdRi g x ri) p.ri).drop
        (g.R - (filler g hs.dropLast).length) = filler g hs.dropLast := by
  match hs, w, hp with
  | h :: rest, w, hp =>
    simp only [wrap] at hp
    split at hp
    · contradiction
    · rename_i hok
      simp only [not_or, Nat.not_lt, Decidable.not_not] at hok
      obtain ⟨hfit, hpad⟩ := hok
      simp only [Option.some.injEq] at hp
      subst hp
      have hφlen := prefLen_dropLast_le g h rest
      rw [fwd_chain g pad hpad _ rest [] h w (by simpa using hfit) (by simp)]
      exact ⟨length_wrapAux_ri g _ _ hpad (by simp; omega) _ _,
        tail_wrapAux_final g _ _ hpad _⟩

end PqSphinx
