# BOLT 4, "Route Blinding", as read on 2026-12-05

Source: `04-onion-routing.md` in <https://github.com/lightning/bolts>, at the
file's latest commit on that date, `c278aa94a61d63c8b8bda796eac63d1b2c73c8b7`
(committed 2026-10-13). Fetched through the GitHub API. The text is not
copied here; it is public and versioned at that commit. These are the points
taken from it.

## The construction (section "Route Blinding", Requirements)

- A `blinded_path` is `first_node_id`, `first_path_key`, and a list of
  `blinded_path_hop`, each a `blinded_node_id` (a point) and
  `encrypted_recipient_data`.
- The writer picks `e_0` and sets `E_0 = e_0 * G`. For each node,
  `ss_i = SHA256(e_i * N_i)`, `rho_i = HMAC256("rho", ss_i)`,
  `E_(i+1) = SHA256(E_i || ss_i) * E_i`, and the blinded node id is
  `B_i = HMAC256("blinded_node_id", ss_i) * N_i`.
- The instructions are encrypted with ChaCha20-Poly1305 under `rho_i`.
- The writer may replace `E_(i+1)` with another value, and must then put it
  in `next_path_key_override` in that hop's instructions.
- The reader of the path, when paying, should build an unblinded onion to
  `first_node_id` and include `first_path_key` as `current_path_key`. For
  each later entry it encrypts the onion to the `blinded_node_id`.
- A hop computes `ss_i` from the path key and its own private key, tweaks
  its private key by `HMAC256("blinded_node_id", ss_i)`, decrypts its
  instructions, and includes the next path key in the message to the next
  node.

## From "payload format" and its requirements

- `current_path_key` is payload TLV type 12.
- If `path_key` is set in the incoming `update_add_htlc`, the hop must use
  it for decryption and must return an error if `current_path_key` is also
  present.

## From the rationale

- Blinded routes are reusable in some cases, onion messages being the
  example given.
- Two blinded routes made by different nodes can be joined, using
  `next_path_key_override`.
- Nodes inside a blinded route return failures through
  `update_fail_malformed_htlc`.
- The final recipient must check that the route was created by it and is
  used in the right context, for instance through `path_id`.

## Not in this file

The file at this commit contains no text on trampoline routing (a search
for the word finds nothing). Trampoline was not read from any source on
this date.
