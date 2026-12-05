<!--
Source: https://delvingbitcoin.org/t/post-quantum-lightning-layer-by-layer/2479
Title:  Post Quantum Lightning: Layer by Layer
Author: roasbeef
Posted: 2026-05-05
Scope:  The "Onion Layer: BOLT 4" section only, as the author pasted it into
        the session of 2026-12-05. Tables are tab-separated as pasted. The
        rest of the post is not reproduced here.
-->

Today we use the Sphinx mixnet packet format in BOLT 4. It uses a repeated blinding trick to generate a relatively compact final mixnet packet. Rather than include a new ECDH key for each hop to derive the shared onion/session secret, it includes one key in the packet, then instructs each hop to tweak the existing key in a deterministic way to generate a key for the next hop. If such a technique wasn’t possible, then the packet would be much larger as you’d need to include a new ECDH for each hop, up to a max of 20 hops (the packet is always fixed sized).

PQ Sphinx
Ignoring [Isogenies](https://eprint.iacr.org/2021/633), ML-KEM doesn’t support such a commutative operation, so we’re forced to go back to the old format that includes the information to derive the shared secret with each hop. For now we’ll assume that the same ML-KEM key is used for BOLT 8 encrypted transport creation, and also the onion layer.

Thankfully, [David Stainton has mostly worked everything out for us](https://eprint.iacr.org/2023/1960). Packet processing+generation is more or less unchanged. The only difference is that rather than sending that nice 33 byte ECDH key, instead we need to send the 1 KB ML-KEM capsule to each hop. They can then decapsulate to derive the shared secret key, and process the packet as normal.

As you can imagine, this makes the onion packets much larger.

The overhead per hop increases by a factor of 10-20x (per-hop overhead here includes the MAC):

Variant	per-hop (legacy 65)	per-hop (TLV ~132)	classical equivalent
Classical Sphinx (today)	65	132	1×
KEM Sphinx, ML-KEM-512	833	900	~13× / ~7×
KEM Sphinx, ML-KEM-768	1,153	1,220	~18× / ~9×
KEM Sphinx, ML-KEM-1024	1,633	1,700	~25× / ~13×
If we assume around 132 bytes of max payload space per hop, then we arrive at the following size comparison:

max N	Classical	ML-KEM-512	ML-KEM-768	ML-KEM-1024
4	1,366	3,633	4,913	6,833
6	1,366	5,433	7,353	10,233
8	1,366	7,233	9,793	13,633
10	1,366	9,033	12,233	17,033
15	1,366	13,533	18,333	25,533
20	1,366	18,033	24,433	34,033
Notice how for classical, we can stay at the same size no matter the number of hops. This is because we only ever include a single ECDH key as we can use the blinding trick. For ML-KEM however, we need to include a capsule for each hop. So for a realistic view, you can just look at the 20-hop limit.

One way to mitigate the size impact here is to actually reduce the max number of hops possible with a packet. 20 in practice is extremely large (the network’s median path length is 4-6 hops), and I’m not sure anyone has ever created an organic 20-hop route in the wild with vanilla software.

These sizes also have direct impact on blinded paths and trampoline. Either the max hop size for them is rather small (as they eat into the size of the outer onion), or the broader onion becomes even larger.
