import PqSphinx.Filler

/-!
# P1: the round trip

`peel_wrapAux_forward` and `peel_wrapAux_final` say that the packet the wrap
builds for a hop peels, under that hop's keystream and MAC, into that hop's
payload and exactly the packet the wrap built for the next hop, or into the
payload alone at the final hop. `deliver_wrap` chains them over a whole route.
`forwardThrough_wrap` is P2 restated through `peel`: after every forwarding
hop, the routing info the final hop holds ends in the origin's filler.

Beyond `WellSized`, these need three assumptions, each stated where it is
used:

* Every tag the wrap embeds as a `next_hmac` is nonzero (`TagsNonzero`).
  `Process` treats a zero `next_hmac` as the end of the route, so a forwarding
  hop whose HMAC over this packet came out zero would end the route early. The
  hypothesis is about the tags of the one packet built, not about the MAC on
  every input, so it is the event a probability argument covers: for
  HMAC-SHA256 under an unknown key, about `2^-256` per forwarding hop. The
  first hop's tag is never parsed as a `next_hmac` and is not constrained.
* `R < 2^64`, so every payload length is in the range the length prefix
  encodes.
* The length codec is lawful (`LenCodec.Lawful`). `bigSize_lawful` discharges
  this for BigSize.
-/

namespace PqSphinx

variable (g : Geometry)

private theorem drop_len_add {α : Type} (a b : List α) (k : Nat) :
    (a ++ b).drop (a.length + k) = b.drop k := by
  simp [List.drop_append]

/-- The frame bytes laid out as the parser reads them. -/
private theorem frame_eq (h : Hop) (m c : Bytes) :
    frame g h m c = g.codec.enc h.payload.length ++ (h.payload ++ (m ++ c)) := by
  simp [frame]

/-- What the parser finds after a frame, whatever follows it. -/
private theorem parse_frame (hc : g.codec.Lawful) (h : Hop) (m c rest : Bytes)
    (hm : m.length = g.H) (hR : h.payload.length < 2 ^ 64) :
    let info := g.codec.enc h.payload.length ++ (h.payload ++ (m ++ (c ++ rest)))
    g.codec.dec info = some (h.payload.length, (g.codec.enc h.payload.length).length) ∧
    (info.drop (g.codec.enc h.payload.length).length).take h.payload.length = h.payload ∧
    (info.drop ((g.codec.enc h.payload.length).length + h.payload.length)).take g.H = m ∧
    (info.drop ((g.codec.enc h.payload.length).length + h.payload.length + g.H)).take
      c.length = c := by
  refine ⟨hc _ hR _, ?_, ?_, ?_⟩
  · simp
  · rw [drop_len_add, List.drop_left, List.take_left' hm]
  · rw [Nat.add_assoc, drop_len_add, ← hm, drop_len_add]; simp

/-- Every tag the wrap embeds as a `next_hmac` along the route from `h` on is
nonzero: the HMAC of the packet built for each hop after `h`. -/
def TagsNonzero (φ pad : Bytes) : Hop → List Hop → Prop
  | _, [] => True
  | _, h' :: rest =>
    (wrapAux g φ pad h' rest).hmac ≠ zeros g.H ∧ TagsNonzero φ pad h' rest

/-- `TagsNonzero` for the packet `wrap` builds from a whole route. -/
def WrapTagsNonzero (pad : Bytes) : List Hop → Prop
  | [] => True
  | h :: rest => TagsNonzero g (filler g (h :: rest).dropLast) pad h rest

/-- **P1, forwarding hop.** The packet the wrap built for hop `h`, which `h'`
follows, peels into `h`'s payload and exactly the packet the wrap built for
`h'`. -/
theorem peel_wrapAux_forward (pad : Bytes) (hpad : pad.length = g.R) (φ : Bytes)
    (pre : List Hop) (h h' : Hop) (rest : List Hop)
    (w : WellSized g (h :: h' :: rest))
    (hnz : (wrapAux g φ pad h' rest).hmac ≠ zeros g.H) (hR : g.R < 2 ^ 64)
    (hc : g.codec.Lawful)
    (hfit : prefLen g pre + routeLen g (h :: h' :: rest) ≤ g.R)
    (hφ : φ = filler g (pre ++ (h :: h' :: rest).dropLast)) :
    peel g h.ks h.mac (wrapAux g φ pad h (h' :: rest)) =
      some (.forward h.payload (wrapAux g φ pad h' rest)) := by
  have hL := frameLen_le_routeLen g h h' rest
  have hφlen : φ.length ≤ g.R := by
    have := prefLen_dropLast_le g h (h' :: rest)
    rw [hφ, length_filler, prefLen_append]; omega
  have hri' := length_wrapAux_ri g φ pad hpad hφlen h' rest
  have hri := length_wrapAux_ri g φ pad hpad hφlen h (h' :: rest)
  have hct := w.ct_len h (by simp)
  have hct' := w.ct_len h' (by simp)
  have hm' : (wrapAux g φ pad h' rest).hmac.length = g.H := by
    rw [hmac_wrapAux]; exact w.mac_len h' (by simp) _ _
  have hF := length_frame g h _ _ hm' hct'
  have hplen : h.payload.length < 2 ^ 64 := by
    simp only [frameLen] at hL; omega
  -- The decrypted routing info is the frame followed by the start of the next
  -- hop's routing info.
  have hinfo : xorKs h.ks 0 (wrapAux g φ pad h (h' :: rest)).ri =
      g.codec.enc h.payload.length ++ (h.payload ++
        ((wrapAux g φ pad h' rest).hmac ++ (h'.ct ++
          (wrapAux g φ pad h' rest).ri.take (g.R - frameLen g h false)))) := by
    have hFR : (frame g h (wrapAux g φ pad h' rest).hmac h'.ct).length ≤ g.R := by
      omega
    simp only [wrapAux, xorKs_xorKs]
    rw [List.take_append, List.take_of_length_le hFR, hF, frame_eq]
    simp
  obtain ⟨hdec, hpay, hnh, hcs⟩ := parse_frame g hc h _ h'.ct
    ((wrapAux g φ pad h' rest).ri.take (g.R - frameLen g h false)) hm' hplen
  rw [← hinfo] at hdec hpay hnh hcs
  rw [hct'] at hcs
  have hfe : (g.codec.enc h.payload.length).length + h.payload.length + g.H + g.C =
      frameLen g h false := by simp [frameLen]
  have hnz' := hnz
  have hfwd := fwdRi_wrapAux g pad hpad φ pre h h' rest w hfit hφ
  simp only [fwdRi] at hfwd
  have hpct := ct_wrapAux g φ pad h (h' :: rest)
  have hphm := hmac_wrapAux g φ pad h (h' :: rest)
  generalize wrapAux g φ pad h (h' :: rest) = p at *
  unfold peel
  simp only [hpct, hct, hri, hphm, ne_eq, not_true_eq_false, or_self, ↓reduceIte, hdec]
  have hb1 : ¬ (g.R < (g.codec.enc h.payload.length).length + h.payload.length + g.H) := by
    omega
  have hb3 : ¬ (g.R < frameLen g h false) := by omega
  simp only [hb1, hnh, hnz', hpay, hcs, hfe, hfwd, hb3, ↓reduceIte]
  cases rest <;> rfl

/-- **P1, final hop.** The packet the wrap built for the last hop peels into
its payload, with the zero `next_hmac` marking the end of the route. -/
theorem peel_wrapAux_final (pad : Bytes) (hpad : pad.length = g.R) (φ : Bytes)
    (pre : List Hop) (h : Hop) (w : WellSized g [h]) (hR : g.R < 2 ^ 64)
    (hc : g.codec.Lawful)
    (hfit : prefLen g pre + routeLen g [h] ≤ g.R) (hφ : φ = filler g pre) :
    peel g h.ks h.mac (wrapAux g φ pad h []) = some (.final h.payload) := by
  have hφlen : φ.length = prefLen g pre := by simp [hφ]
  have hF0 := length_frame_final g h
  simp only [routeLen] at hfit
  have hri := length_wrapAux_ri g φ pad hpad (by omega) h []
  have hct := w.ct_len h (by simp)
  have hplen : h.payload.length < 2 ^ 64 := by
    simp only [frameLen] at hfit; omega
  -- The final hop decrypts its own frame from the front of the routing info:
  -- the filler sits behind it and does not overlap.
  have htake : (xorKs h.ks 0 (wrapAux g φ pad h []).ri).take
      (frame g h (zeros g.H) []).length = frame g h (zeros g.H) [] := by
    apply List.ext_getElem
    · simp [hri]; omega
    · intro i h₁ h₂
      have hi : i < frameLen g h true := by rw [← hF0]; exact h₂
      simp only [wrapAux, List.getElem_take, getElem_xorKs, List.getElem_append,
        List.length_take, length_xorKs, List.length_append, hpad]
      have c1 : i < min (g.R - φ.length) (min g.R
          ((frame g h (zeros g.H) []).length + g.R)) := by rw [hF0]; omega
      have c2 : i < (frame g h (zeros g.H) []).length := h₂
      simp only [c1, c2, ↓reduceDIte, Nat.zero_add, xor_xor_cancel]
  have e := (List.take_append_drop (frame g h (zeros g.H) []).length
    (xorKs h.ks 0 (wrapAux g φ pad h []).ri)).symm
  rw [htake] at e
  obtain ⟨tl, htl⟩ : ∃ tl, xorKs h.ks 0 (wrapAux g φ pad h []).ri =
      frame g h (zeros g.H) [] ++ tl := ⟨_, e⟩
  rw [frame_eq] at htl
  have hinfo : xorKs h.ks 0 (wrapAux g φ pad h []).ri =
      g.codec.enc h.payload.length ++ (h.payload ++ (zeros g.H ++ ([] ++ tl))) := by
    rw [htl]; simp
  obtain ⟨hdec, hpay, hnh, -⟩ := parse_frame g hc h (zeros g.H) [] tl (by simp) hplen
  rw [← hinfo] at hdec hpay hnh
  have hpct := ct_wrapAux g φ pad h []
  have hphm := hmac_wrapAux g φ pad h []
  generalize wrapAux g φ pad h [] = p at *
  unfold peel
  have hb1 : ¬ (g.R < (g.codec.enc h.payload.length).length + h.payload.length + g.H) := by
    simp only [frameLen] at hfit; omega
  simp only [hpct, hct, hri, hphm, ne_eq, not_true_eq_false, or_self, ↓reduceIte, hdec,
    hb1, hnh, hpay]

/-- One step of `deliver` at a forwarding hop. -/
theorem deliver_forward {p nx : Packet} {h h' : Hop} {rest : List Hop} {pl : Bytes}
    (hpeel : peel g h.ks h.mac p = some (.forward pl nx)) :
    deliver g p (h :: h' :: rest) = (deliver g nx (h' :: rest)).map (pl :: ·) := by
  rw [deliver.eq_def]
  simp only [hpeel]

/-- **P1, whole route.** For any route the wrap accepts, peeling at each hop in
turn delivers every hop its payload, every hop but the last forwards, and the
last one stops. -/
theorem deliver_wrapAux (pad : Bytes) (hpad : pad.length = g.R) (φ : Bytes)
    (hR : g.R < 2 ^ 64) (hc : g.codec.Lawful) :
    ∀ (rest pre : List Hop) (h : Hop),
      WellSized g (h :: rest) →
      TagsNonzero g φ pad h rest →
      prefLen g pre + routeLen g (h :: rest) ≤ g.R →
      φ = filler g (pre ++ (h :: rest).dropLast) →
      deliver g (wrapAux g φ pad h rest) (h :: rest) = some ((h :: rest).map (·.payload)) := by
  intro rest
  induction rest with
  | nil =>
    intro pre h w _ hfit hφ
    simp only [List.dropLast_singleton, List.append_nil] at hφ
    simp only [deliver, peel_wrapAux_final g pad hpad φ pre h w hR hc hfit hφ, List.map]
  | cons h' rest ih =>
    intro pre h w hnz hfit hφ
    have hfit' : prefLen g (pre ++ [h]) + routeLen g (h' :: rest) ≤ g.R := by
      simp only [routeLen] at hfit; simp; omega
    have hφ' : φ = filler g ((pre ++ [h]) ++ (h' :: rest).dropLast) := by
      rw [hφ, List.dropLast_cons_cons]; simp
    rw [deliver_forward g (peel_wrapAux_forward g pad hpad φ pre h h' rest w
      hnz.1 hR hc hfit hφ), ih (pre ++ [h]) h' w.tail hnz.2 hfit' hφ']
    rfl

/-- **P1** from the top: the packet `wrap` returns delivers every payload of
the route, in order. -/
theorem deliver_wrap (pad : Bytes) (hs : List Hop) (p : Packet)
    (w : WellSized g hs) (hnz : WrapTagsNonzero g pad hs)
    (hR : g.R < 2 ^ 64) (hc : g.codec.Lawful) (hp : wrap g pad hs = some p) :
    deliver g p hs = some (hs.map (·.payload)) := by
  match hs, w, hnz, hp with
  | h :: rest, w, hnz, hp =>
    simp only [wrap] at hp
    split at hp
    · contradiction
    · rename_i hok
      simp only [not_or, Nat.not_lt, Decidable.not_not] at hok
      simp only [Option.some.injEq] at hp
      subst hp
      exact deliver_wrapAux g pad hok.2 _ hR hc rest [] h w hnz (by simpa using hok.1)
        (by simp)

/-- Forwarding through every hop but the last reaches the packet the wrap
built for the last hop. -/
theorem forwardThrough_wrapAux (pad : Bytes) (hpad : pad.length = g.R) (φ : Bytes)
    (hR : g.R < 2 ^ 64) (hc : g.codec.Lawful) :
    ∀ (rest pre : List Hop) (h : Hop),
      WellSized g (h :: rest) →
      TagsNonzero g φ pad h rest →
      prefLen g pre + routeLen g (h :: rest) ≤ g.R →
      φ = filler g (pre ++ (h :: rest).dropLast) →
      forwardThrough g (wrapAux g φ pad h rest) (h :: rest).dropLast =
        some (wrapAux g φ pad ((h :: rest).getLast (List.cons_ne_nil _ _)) []) := by
  intro rest
  induction rest with
  | nil => intro _ _ _ _ _ _; rfl
  | cons h' rest ih =>
    intro pre h w hnz hfit hφ
    have hfit' : prefLen g (pre ++ [h]) + routeLen g (h' :: rest) ≤ g.R := by
      simp only [routeLen] at hfit; simp; omega
    have hφ' : φ = filler g ((pre ++ [h]) ++ (h' :: rest).dropLast) := by
      rw [hφ, List.dropLast_cons_cons]; simp
    rw [List.dropLast_cons_cons, List.getLast_cons_cons]
    simp only [forwardThrough, peel_wrapAux_forward g pad hpad φ pre h h' rest w
      hnz.1 hR hc hfit hφ]
    exact ih (pre ++ [h]) h' w.tail hnz.2 hfit' hφ'

/-- **P2 through `peel`.** After the `n - 1` forwarding hops of a route the wrap
accepts have peeled it, the routing info that comes out ends in exactly the
filler the origin computed. -/
theorem forwardThrough_wrap (pad : Bytes) (hs : List Hop) (p : Packet)
    (w : WellSized g hs) (hnz : WrapTagsNonzero g pad hs)
    (hR : g.R < 2 ^ 64) (hc : g.codec.Lawful) (hp : wrap g pad hs = some p) :
    ∃ q, forwardThrough g p hs.dropLast = some q ∧
      q.ri.drop (g.R - (filler g hs.dropLast).length) = filler g hs.dropLast := by
  match hs, w, hnz, hp with
  | h :: rest, w, hnz, hp =>
    simp only [wrap] at hp
    split at hp
    · contradiction
    · rename_i hok
      simp only [not_or, Nat.not_lt, Decidable.not_not] at hok
      simp only [Option.some.injEq] at hp
      subst hp
      exact ⟨_, forwardThrough_wrapAux g pad hok.2 _ hR hc rest [] h w hnz
        (by simpa using hok.1) (by simp), tail_wrapAux_final g _ _ hok.2 _⟩

end PqSphinx
