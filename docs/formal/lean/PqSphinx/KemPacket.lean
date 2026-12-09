import PqSphinx.Kem
import PqSphinx.RoundTrip

/-!
# P1 over a KEM

`Model.lean` starts after decapsulation: each `Hop` is handed its keystream
and MAC. This file closes that gap. `newPacket` encapsulates to each hop's
public key and derives the hop's keystream and MAC from the shared secret,
`process` decapsulates with the hop's secret key and then peels, and
`deliverKEM_newPacket` says the route's payloads come out, for any `KEM`
whose encapsulations on this route round trip.

`deliverKEM_newPacket_correct` is the same statement for a `CorrectKEM` with
keys derived by `keygen`, where the round trip is a law and no longer a
hypothesis. It applies to a Diffie-Hellman KEM and to a hybrid of two
perfectly correct KEMs. The hybrids the Go code defines each contain ML-KEM,
so they are covered by `deliverKEM_newPacket` with `hybrid_roundTrips`
supplying the hypothesis from the halves, not by the unconditional form.

What is still abstract, beyond what `Model.lean` lists:

* The key schedule. `KeySchedule` is two arbitrary functions of the shared
  secret, standing for the `rho` stream and the `mu` HMAC of `crypto.go`. The
  version byte and the associated data are folded into `S.mac`, and the
  secret is a byte string of any length where the Go code fixes 32 bytes.
* `ParsePublicKey` and `Params.Validate`. A `Target` holds a parsed key.
* The replay tag and the `Router` around `Process`.
* Which error is returned. Every failure is `none`, where the Go code turns
  a ciphertext error into the HMAC error and passes others through.

`process` decapsulates before `peel` checks the packet's sizes, where the Go
code checks sizes first. Decapsulation is a pure function here, so the result
is the same. The assumptions on tags and sizes are those of `RoundTrip.lean`,
unchanged.
-/

namespace PqSphinx

/-- How a shared secret determines a hop's keystream and packet MAC. -/
structure KeySchedule where
  /-- The routing-info keystream for a shared secret. -/
  ks : Bytes → Keystream
  /-- The packet MAC for a shared secret, over a ciphertext and a routing
  info. -/
  mac : Bytes → Bytes → Bytes → Bytes

/-- One hop as the sender addresses it: the public key to encapsulate to, the
encapsulation seed, and the payload. -/
structure Target (K : KEM) where
  /-- The hop's public key. -/
  pk : K.PublicKey
  /-- The seed for this hop's encapsulation. -/
  seed : Bytes
  /-- The data delivered to this hop. -/
  payload : Bytes

variable (g : Geometry) (K : KEM) (S : KeySchedule)

/-- Encapsulate to one hop and derive its keystream and MAC. -/
def sealHop (t : Target K) : Option Hop :=
  match K.encaps t.pk t.seed with
  | some (ct, ss) => some ⟨t.payload, ct, S.ks ss, S.mac ss⟩
  | none => none

/-- Encapsulate to every hop of a route, failing if any encapsulation
fails. -/
def sealRoute : List (Target K) → Option (List Hop)
  | [] => some []
  | t :: ts =>
    match sealHop K S t, sealRoute ts with
    | some h, some hs => some (h :: hs)
    | _, _ => none

/-- `NewPacket`: encapsulate to every hop, then wrap. -/
def newPacket (pad : Bytes) (route : List (Target K)) : Option Packet :=
  match sealRoute K S route with
  | some hs => wrap g pad hs
  | none => none

/-- `Process`: decapsulate the packet's ciphertext, derive the keystream and
MAC from the secret, and peel. -/
def process (sk : K.SecretKey) (p : Packet) : Option Peeled :=
  match K.decaps sk p.ct with
  | some ss => peel g (S.ks ss) (S.mac ss) p
  | none => none

/-- `process` at each hop of a route in turn, collecting payloads. It is
`deliver` with a secret key in place of a keystream and a MAC. -/
def deliverKEM : Packet → List K.SecretKey → Option (List Bytes)
  | _, [] => none
  | p, sk :: rest =>
    match process g K S sk p, rest with
    | some (.final pl), [] => some [pl]
    | some (.forward pl nx), _ :: _ => (deliverKEM nx rest).map (pl :: ·)
    | _, _ => none

/-- `sk` opens `h`: decapsulating the hop's ciphertext yields a secret whose
keystream and MAC are the hop's. -/
def Opens (sk : K.SecretKey) (h : Hop) : Prop :=
  ∃ ss, K.decaps sk h.ct = some ss ∧ h.ks = S.ks ss ∧ h.mac = S.mac ss

/-- Each secret key opens the hop at its position. -/
def OpensAll : List K.SecretKey → List Hop → Prop
  | [], [] => True
  | sk :: sks, h :: hs => Opens K S sk h ∧ OpensAll sks hs
  | _, _ => False

/-- Each hop's encapsulation round trips under the secret key at its
position. -/
def RoundTripsAll : List (Target K) → List K.SecretKey → Prop
  | [], [] => True
  | t :: ts, sk :: sks => K.RoundTrips t.pk sk t.seed ∧ RoundTripsAll ts sks
  | _, _ => False

/-- A sealed hop carries the target's payload and a ciphertext of the KEM's
size, and any key under which the encapsulation round trips opens it. -/
theorem sealHop_spec {t : Target K} {h : Hop} (hs : sealHop K S t = some h) :
    h.payload = t.payload ∧ h.ct.length = K.ctSize ∧
    (∃ ss, h.mac = S.mac ss) ∧
    ∀ sk, K.RoundTrips t.pk sk t.seed → Opens K S sk h := by
  simp only [sealHop] at hs
  split at hs
  · rename_i ct ss he
    simp only [Option.some.injEq] at hs
    subst hs
    exact ⟨rfl, K.encaps_ct _ _ _ _ he, ⟨ss, rfl⟩, fun sk hr => ⟨ss, hr ct ss he, rfl, rfl⟩⟩
  · contradiction

/-- What sealing a route gives: the payloads in order, hops of the right
sizes, and hops the round-tripping keys open. -/
theorem sealRoute_spec (hC : g.C = K.ctSize)
    (hmac : ∀ ss c r, (S.mac ss c r).length = g.H) :
    ∀ (route : List (Target K)) (hs : List Hop),
      sealRoute K S route = some hs →
      hs.map (·.payload) = route.map (·.payload) ∧ WellSized g hs ∧
      ∀ sks, RoundTripsAll K route sks → OpensAll K S sks hs := by
  intro route
  induction route with
  | nil =>
    intro hs h
    simp only [sealRoute, Option.some.injEq] at h
    subst h
    refine ⟨rfl, ⟨by simp, by simp⟩, ?_⟩
    intro sks hr
    cases sks with
    | nil => trivial
    | cons _ _ => exact hr
  | cons t ts ih =>
    intro hs h
    simp only [sealRoute] at h
    split at h
    · rename_i h0 hs0 e0 e1
      simp only [Option.some.injEq] at h
      subst h
      obtain ⟨hp, hl, ⟨ss, hm⟩, ho⟩ := sealHop_spec K S e0
      obtain ⟨ihp, ihw, iho⟩ := ih hs0 e1
      refine ⟨by simp [hp, ihp], ⟨?_, ?_⟩, ?_⟩
      · intro x hx
        rcases List.mem_cons.mp hx with rfl | hx
        · rw [hC]; exact hl
        · exact ihw.ct_len x hx
      · intro x hx c r
        rcases List.mem_cons.mp hx with rfl | hx
        · rw [hm]; exact hmac ss c r
        · exact ihw.mac_len x hx c r
      · intro sks hr
        cases sks with
        | nil => exact hr
        | cons sk sks => exact ⟨ho sk hr.1, iho sks hr.2⟩
    · contradiction

/-- With a key that opens the hop, `process` on the packet built for that hop
is `peel` under the hop's own keystream and MAC. -/
theorem process_wrapAux (φ pad : Bytes) (h : Hop) (rest : List Hop)
    (sk : K.SecretKey) (ho : Opens K S sk h) :
    process g K S sk (wrapAux g φ pad h rest) =
      peel g h.ks h.mac (wrapAux g φ pad h rest) := by
  obtain ⟨ss, hd, hk, hm⟩ := ho
  simp only [process, ct_wrapAux, hd, hk, hm]

/-- One step of `deliverKEM` at a forwarding hop. -/
theorem deliverKEM_forward {p : Packet} {sk sk' : K.SecretKey}
    {sks : List K.SecretKey} {pl : Bytes} {nx : Packet}
    (h : process g K S sk p = some (.forward pl nx)) :
    deliverKEM g K S p (sk :: sk' :: sks) =
      (deliverKEM g K S nx (sk' :: sks)).map (pl :: ·) := by
  rw [deliverKEM.eq_def]
  simp only [h]

/-- `deliverKEM` over the wrap loop, by the induction of `deliver_wrapAux`. -/
theorem deliverKEM_wrapAux (pad : Bytes) (hpad : pad.length = g.R) (φ : Bytes)
    (hR : g.R < 2 ^ 64) (hc : g.codec.Lawful) :
    ∀ (rest pre : List Hop) (h : Hop) (sks : List K.SecretKey),
      WellSized g (h :: rest) →
      TagsNonzero g φ pad h rest →
      prefLen g pre + routeLen g (h :: rest) ≤ g.R →
      φ = filler g (pre ++ (h :: rest).dropLast) →
      OpensAll K S sks (h :: rest) →
      deliverKEM g K S (wrapAux g φ pad h rest) sks =
        some ((h :: rest).map (·.payload)) := by
  intro rest
  induction rest with
  | nil =>
    intro pre h sks w _ hfit hφ ho
    simp only [List.dropLast_singleton, List.append_nil] at hφ
    match sks, ho with
    | [sk], ho =>
      simp only [deliverKEM, process_wrapAux g K S φ pad h [] sk ho.1,
        peel_wrapAux_final g pad hpad φ pre h w hR hc hfit hφ, List.map]
    | _ :: _ :: _, ho => exact absurd ho.2 (by simp [OpensAll])
  | cons h' rest ih =>
    intro pre h sks w hnz hfit hφ ho
    have hfit' : prefLen g (pre ++ [h]) + routeLen g (h' :: rest) ≤ g.R := by
      simp only [routeLen] at hfit; simp; omega
    have hφ' : φ = filler g ((pre ++ [h]) ++ (h' :: rest).dropLast) := by
      rw [hφ, List.dropLast_cons_cons]; simp
    match sks, ho with
    | [_], ho => exact absurd ho.2 (by simp [OpensAll])
    | sk :: sk' :: sks, ho =>
      have hproc : process g K S sk (wrapAux g φ pad h (h' :: rest)) =
          some (.forward h.payload (wrapAux g φ pad h' rest)) := by
        rw [process_wrapAux g K S φ pad h (h' :: rest) sk ho.1]
        exact peel_wrapAux_forward g pad hpad φ pre h h' rest w hnz.1 hR hc hfit hφ
      rw [deliverKEM_forward g K S hproc,
        ih (pre ++ [h]) h' (sk' :: sks) w.tail hnz.2 hfit' hφ' ho.2]
      rfl

/-- **P1 over a KEM.** If `newPacket` accepts a route, and each hop's
encapsulation round trips under that hop's secret key, then processing the
packet at each hop in turn yields the route's payloads in order.

`hnz` is the tag assumption of `deliver_wrap`, about the hops the route seals
to. `hmac` says the key schedule's MAC has the HMAC's size, and `hC` that the
packet geometry uses the KEM's ciphertext size. That every ciphertext has
that size is not assumed: it is the `encaps_ct` law of `KEM`. -/
theorem deliverKEM_newPacket (pad : Bytes) (route : List (Target K))
    (sks : List K.SecretKey) (p : Packet)
    (hC : g.C = K.ctSize) (hmac : ∀ ss c r, (S.mac ss c r).length = g.H)
    (hnz : ∀ hs, sealRoute K S route = some hs → WrapTagsNonzero g pad hs)
    (hR : g.R < 2 ^ 64) (hc : g.codec.Lawful)
    (hrt : RoundTripsAll K route sks)
    (hp : newPacket g K S pad route = some p) :
    deliverKEM g K S p sks = some (route.map (·.payload)) := by
  simp only [newPacket] at hp
  split at hp
  · rename_i hs hseal
    obtain ⟨hpl, w, hopen⟩ := sealRoute_spec g K S hC hmac route hs hseal
    have hnz' := hnz hs hseal
    have ho := hopen sks hrt
    rw [← hpl]
    match hs, w, hnz', ho, hp with
    | h :: rest, w, hnz', ho, hp =>
      simp only [wrap] at hp
      split at hp
      · contradiction
      · rename_i hok
        simp only [not_or, Nat.not_lt, Decidable.not_not] at hok
        simp only [Option.some.injEq] at hp
        subst hp
        exact deliverKEM_wrapAux g K S pad hok.2 _ hR hc rest [] h sks w hnz'
          (by simpa using hok.1) (by simp) ho
  · contradiction

/-- Each secret key was derived, with the public key at its position, from
some key seed. -/
def DerivedAll : List (Target K) → List K.SecretKey → Prop
  | [], [] => True
  | t :: ts, sk :: sks => (∃ keySeed, K.keygen keySeed = some (t.pk, sk)) ∧ DerivedAll ts sks
  | _, _ => False

/-- For a perfectly correct KEM, derived keys round trip on every seed. -/
theorem roundTripsAll_of_correct (K : CorrectKEM) :
    ∀ (route : List (Target K.toKEM)) (sks : List K.SecretKey),
      DerivedAll K.toKEM route sks → RoundTripsAll K.toKEM route sks
  | [], [], _ => trivial
  | t :: ts, sk :: sks, ⟨⟨keySeed, hk⟩, hd⟩ =>
    ⟨K.correct keySeed t.pk sk hk t.seed, roundTripsAll_of_correct K ts sks hd⟩
  | [], _ :: _, hd => hd
  | _ :: _, [], hd => hd

/-- **P1 for a perfectly correct KEM.** With keys derived by `keygen`, the
round trip needs no hypothesis about the KEM. Taking `K` to be
`hybridCorrect A B comb` gives the statement for a hybrid. -/
theorem deliverKEM_newPacket_correct (K : CorrectKEM) (pad : Bytes)
    (route : List (Target K.toKEM)) (sks : List K.SecretKey) (p : Packet)
    (hC : g.C = K.ctSize) (hmac : ∀ ss c r, (S.mac ss c r).length = g.H)
    (hnz : ∀ hs, sealRoute K.toKEM S route = some hs → WrapTagsNonzero g pad hs)
    (hR : g.R < 2 ^ 64) (hc : g.codec.Lawful)
    (hd : DerivedAll K.toKEM route sks)
    (hp : newPacket g K.toKEM S pad route = some p) :
    deliverKEM g K.toKEM S p sks = some (route.map (·.payload)) :=
  deliverKEM_newPacket g K.toKEM S pad route sks p hC hmac hnz hR hc
    (roundTripsAll_of_correct K route sks hd) hp

end PqSphinx
