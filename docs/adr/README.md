# Architecture decision records

One file per decision whose consequences outlive the change that made it,
numbered in the order the decisions were taken. Numbers are append-only. An
ADR is amended by a dated addendum inside it, never by a silent edit and
never by renumbering.

Each record has four parts: the context that forced a choice, the decision,
what follows from it, and what was considered and not done.

## Index

- [001](001-kem-is-a-parameter.md): the packet code is written against a
  KEM interface with deterministic, seed-driven operations.
- [002](002-ciphertext-in-the-frame.md): each hop's ciphertext rides in the
  previous hop's frame, and the final frame omits it.
- [003](003-bolt4-conventions-kept.md): keep BOLT 4's ciphers, labels and
  payload placement; drop Stainton's separate SPRP payload.
- [004](004-hybrid-combiner.md): hybrids use the split-key PRF combiner and
  a hashed-ElGamal DHKEM.
- [005](005-route-blinding-by-delegated-key.md): blinded paths give each
  hop a KEM key pair derived from a ciphertext to its node key. Direction
  only; not specified or implemented.
- [006](006-ml-kem-on-the-lattice-code.md): the three ML-KEM sets run on
  the repository's own lattice code, with circl kept as a test reference.
- [007](007-p521-dhkem.md): NIST P-521 joins secp256k1 and secp384k1 as a
  classical half for hybrids, on the standard library's `crypto/ecdh`.
- [008](008-secp512k1-dhkem.md): secp512k1, the 512-bit curve of the
  finneycurves family, joins the other three as an experimental classical
  half for hybrids.
