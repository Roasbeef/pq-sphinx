---
title: Packet sizes
type: concept
updated: 2026-12-09
sources: [cmd/onionsize/main.go, params.go, kem/sizes.go, kem/kaiburr.go, docs/raw/2026-12-05-delving-pq-lightning-bolt4-section.md, docs/raw/2026-12-05-eprint-papers.md]
---

# Packet sizes

The price of [KEM Sphinx](kem-sphinx.md) is bytes: one KEM ciphertext per
hop where classical Sphinx has one curve point per packet. This page holds
the size tables and what follows from them.

## The formula

With a per-hop budget of 132 bytes for the length prefix, payload and HMAC,
an onion sized for N hops under a KEM with C-byte ciphertexts is
`N * (C + 132) + 33` bytes. The derivation is on the
[packet format](packet-format.md) page. The 33 is the version byte and the
packet HMAC. The functions are `RoutingInfoSize`, `PacketSize` and `MaxHops`
in `params.go`.

## The tables

Everything between the two rules below is the output of
`go run ./cmd/onionsize`, run on 2026-12-07 and pasted unedited. Rerun the
command to check it. The tool computes every number from the functions in
`params.go` and the sizes the `kem` package reports.

---

Per-hop frame budget: 132 bytes (length, payload, HMAC), plus one ciphertext.

| Scheme | Implemented | Public key | Ciphertext | Per hop | vs. 65-byte legacy hop | vs. 132-byte TLV hop |
|---|---|---:|---:|---:|---:|---:|
| ML-KEM-512 | yes | 800 | 768 | 900 | 13.8x | 6.8x |
| ML-KEM-768 | yes | 1,184 | 1,088 | 1,220 | 18.8x | 9.2x |
| ML-KEM-1024 | yes | 1,568 | 1,568 | 1,700 | 26.2x | 12.9x |
| Kaiburr-1792 | yes | 2,720 | 3,072 | 3,204 | 49.3x | 24.3x |
| Kaiburr-4608 | yes | 6,944 | 7,296 | 7,428 | 114.3x | 56.3x |
| Kaiburr-6144 | yes | 9,248 | 9,600 | 9,732 | 149.7x | 73.7x |
| DHKEM-secp256k1+ML-KEM-768 | yes | 1,217 | 1,121 | 1,253 | 19.3x | 9.5x |
| DHKEM-secp384k1+ML-KEM-768 | yes | 1,232 | 1,136 | 1,268 | 19.5x | 9.6x |
| DHKEM-secp384k1+ML-KEM-1024 | yes | 1,616 | 1,616 | 1,748 | 26.9x | 13.2x |
| DHKEM-secp512k1+ML-KEM-768 | yes | 1,248 | 1,152 | 1,284 | 19.8x | 9.7x |
| DHKEM-secp512k1+ML-KEM-1024 | yes | 1,632 | 1,632 | 1,764 | 27.1x | 13.4x |
| DHKEM-P521+ML-KEM-768 | yes | 1,251 | 1,155 | 1,287 | 19.8x | 9.8x |
| DHKEM-P521+ML-KEM-1024 | yes | 1,635 | 1,635 | 1,767 | 27.2x | 13.4x |
| DHKEM-secp256k1+Kaiburr-1792 | no | 2,753 | 3,105 | 3,237 | 49.8x | 24.5x |
| DHKEM-secp384k1+Kaiburr-1792 | no | 2,768 | 3,120 | 3,252 | 50.0x | 24.6x |
| DHKEM-secp384k1+Kaiburr-4608 | no | 6,992 | 7,344 | 7,476 | 115.0x | 56.6x |

Onion packet size in bytes by maximum hop count. A dash means the packet exceeds a Lightning message.

| Scheme | 4 | 6 | 8 | 10 | 15 | 20 | Max hops |
|---|---:|---:|---:|---:|---:|---:|---:|
| Classical Sphinx (BOLT 4) | 1,366 | 1,366 | 1,366 | 1,366 | 1,366 | 1,366 | 20 |
| ML-KEM-512 | 3,633 | 5,433 | 7,233 | 9,033 | 13,533 | 18,033 | 72 |
| ML-KEM-768 | 4,913 | 7,353 | 9,793 | 12,233 | 18,333 | 24,433 | 53 |
| ML-KEM-1024 | 6,833 | 10,233 | 13,633 | 17,033 | 25,533 | 34,033 | 38 |
| Kaiburr-1792 | 12,849 | 19,257 | 25,665 | 32,073 | 48,093 | 64,113 | 20 |
| Kaiburr-4608 | 29,745 | 44,601 | 59,457 | - | - | - | 8 |
| Kaiburr-6144 | 38,961 | 58,425 | - | - | - | - | 6 |
| DHKEM-secp256k1+ML-KEM-768 | 5,045 | 7,551 | 10,057 | 12,563 | 18,828 | 25,093 | 52 |
| DHKEM-secp384k1+ML-KEM-768 | 5,105 | 7,641 | 10,177 | 12,713 | 19,053 | 25,393 | 51 |
| DHKEM-secp384k1+ML-KEM-1024 | 7,025 | 10,521 | 14,017 | 17,513 | 26,253 | 34,993 | 37 |
| DHKEM-secp512k1+ML-KEM-768 | 5,169 | 7,737 | 10,305 | 12,873 | 19,293 | 25,713 | 50 |
| DHKEM-secp512k1+ML-KEM-1024 | 7,089 | 10,617 | 14,145 | 17,673 | 26,493 | 35,313 | 37 |
| DHKEM-P521+ML-KEM-768 | 5,181 | 7,755 | 10,329 | 12,903 | 19,338 | 25,773 | 50 |
| DHKEM-P521+ML-KEM-1024 | 7,101 | 10,635 | 14,169 | 17,703 | 26,538 | 35,373 | 37 |
| DHKEM-secp256k1+Kaiburr-1792 | 12,981 | 19,455 | 25,929 | 32,403 | 48,588 | 64,773 | 20 |
| DHKEM-secp384k1+Kaiburr-1792 | 13,041 | 19,545 | 26,049 | 32,553 | 48,813 | 65,073 | 20 |
| DHKEM-secp384k1+Kaiburr-4608 | 29,937 | 44,889 | 59,841 | - | - | - | 8 |

---

## Reading the tables

**Implemented** says whether the scheme has Go code behind `kem.Scheme` and
is in `kem.All()`. The sizes of implemented schemes are read from the schemes
themselves with `kem.SizesOf`. The three Kaiburr hybrids are the only rows
marked no: `cmd/onionsize` computes them from their parts with `Sizes.Plus`,
and nothing prevents `NewHybrid` from building them. The Kaiburr sizes agree
with Table 4 of the Kaiburr paper. See [Kaiburr](../schemes/kaiburr.md).

**Per hop** is the ciphertext plus the 132-byte frame budget.

**vs. 65-byte legacy hop** divides that per-hop figure by 65, the size of a
legacy BOLT 4 hop. It mixes two frame sizes: the numerator has a 132-byte
frame and the denominator a 65-byte one. So it overstates the growth for a
node that already sends TLV payloads, and it is not the Delving post's
legacy comparison either, which puts a 65-byte frame on both sides (1,153
bytes against 65 for ML-KEM-768).

**vs. 132-byte TLV hop** divides the same per-hop figure by 132, the frame
budget itself. Numerator and denominator then have the same frame, so the
ratio is the cost of adding the ciphertext and nothing else. For ML-KEM-768
it is 1,220 against 132, the comparison the post makes for the TLV frame.
The tool prints both columns so that neither has to be worked out by hand.

**Max hops** is the largest N whose onion fits in 65,449 bytes. That is the
65,535-byte Lightning message limit, less 2 bytes for the message type, less
84 bytes for the rest of `update_add_htlc`. The 84 is the tool's constant
`htlcOverhead`, taken from the Delving post's figures of 1,450 bytes for
today's message and 1,366 for today's onion. A dash in a size column means the
onion exceeds the same limit.

## What the tables show

The three ML-KEM rows reproduce the Delving post's table cell for cell.
`TestPacketSizesMatchPost` asserts the same eighteen numbers.

A hybrid costs little on top of its lattice half. Pairing ML-KEM-768 with
secp256k1 adds 33 bytes per hop, with secp384k1 adds 48, with secp512k1 adds
64, and with P-521 adds 67. At 20 hops that is 660, 960, 1,280 or 1,340 bytes
on a 24,433-byte onion; the 1,280 is 20 times 64, arithmetic and not a
measurement.

Kaiburr-1792 fits a 20-hop route in one Lightning message. Alone the onion is
64,113 bytes. As a hybrid with secp384k1 it is 65,073 bytes, which with the
other 84 bytes of `update_add_htlc` and the 2-byte type makes a 65,159-byte
message, 376 bytes under the limit. Twenty is the maximum for all three
Kaiburr-1792 rows: a twenty-first hop does not fit. So the smallest Kaiburr
parameter set, alone or hybrid, can keep BOLT 4's current 20-hop cap, with no
room to spare for a larger per-hop payload at full length.

The two larger Kaiburr sets cannot. Kaiburr-4608 tops out at 8 hops and
Kaiburr-6144 at 6. Using them means either a low hop cap or a message format
that can exceed 65,535 bytes.

## Against the Delving post

The post says the per-hop overhead "increases by a factor of 10-20x". Its own
table, two lines later, gives ratios from about 7 times (ML-KEM-512 against a
TLV frame) to about 25 times (ML-KEM-1024 against a legacy frame). The table
is the more precise statement.

The full post also has an `update_add_htlc` table, which is not in the raw
excerpt here. According to a fetch of the post made on 2026-12-05, that table
sizes the onion with 65-byte frames (16,693 bytes for 20 hops of ML-KEM-512),
while the max-N table reproduced above uses 132-byte frames (18,033 bytes for
the same case). The post does not say which frame size it intends. This repo
uses 132 throughout.

## What else grows

The onion is not the only thing a KEM makes larger. Each node has to
advertise its KEM public key, sizes for which are in the first table. That
cost falls on gossip, not on the onion, and is outside this repo's scope.
