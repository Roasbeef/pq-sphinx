// Command onionsize prints the onion packet size tables used in the
// specification and the wiki, as GitHub-flavored markdown. The numbers come
// from the same functions the packet code uses, so the documents can be
// checked against the implementation by running it again.
package main

import (
	"fmt"
	"strings"

	pqsphinx "github.com/roasbeef/pq-sphinx"
	"github.com/roasbeef/pq-sphinx/kem"
)

const (
	// classicalOnion is the size of today's BOLT 4 onion packet.
	classicalOnion = 1366

	// htlcOverhead is the size of update_add_htlc without its onion: the
	// 1450-byte message of today less the 1366-byte onion.
	htlcOverhead = 84

	// messageLimit is the largest Lightning message, type included.
	messageLimit = 65535
)

// hopCounts are the route-length caps the tables are drawn for.
var hopCounts = []int{4, 6, 8, 10, 15, 20}

// row is one scheme in a table.
type row struct {
	sizes       kem.Sizes
	implemented bool
}

// rows lists the schemes in table order: the lattice schemes alone, then the
// hybrids. The Kaiburr hybrids are size-only: nothing stops NewHybrid from
// building them, but they are not among the schemes the package exports.
func rows() []row {
	var (
		k256  = kem.SizesOf(kem.DHKEMSecp256k1)
		k384  = kem.SizesOf(kem.DHKEMSecp384k1)
		k1792 = kem.SizesOf(kem.Kaiburr1792)
		k4608 = kem.SizesOf(kem.Kaiburr4608)
	)

	return []row{
		{kem.SizesOf(kem.MLKEM512), true},
		{kem.SizesOf(kem.MLKEM768), true},
		{kem.SizesOf(kem.MLKEM1024), true},
		{k1792, true},
		{k4608, true},
		{kem.SizesOf(kem.Kaiburr6144), true},
		{kem.SizesOf(kem.Secp256k1MLKEM768), true},
		{kem.SizesOf(kem.Secp384k1MLKEM768), true},
		{kem.SizesOf(kem.Secp384k1MLKEM1024), true},
		{kem.SizesOf(kem.Secp512k1MLKEM768), true},
		{kem.SizesOf(kem.Secp512k1MLKEM1024), true},
		{kem.SizesOf(kem.P521MLKEM768), true},
		{kem.SizesOf(kem.P521MLKEM1024), true},
		{k256.Plus(k1792), false},
		{k384.Plus(k1792), false},
		{k384.Plus(k4608), false},
	}
}

// packetSize returns the onion size for a ciphertext size and hop cap.
func packetSize(ciphertext, maxHops int) int {
	return pqsphinx.PacketSize(ciphertext, pqsphinx.RoutingInfoSize(
		ciphertext, maxHops, pqsphinx.DefaultFrameSize,
	))
}

// num formats n with thousands separators.
func num(n int) string {
	s := fmt.Sprint(n)
	for i := len(s) - 3; i > 0; i -= 3 {
		s = s[:i] + "," + s[i:]
	}

	return s
}

func main() {
	fmt.Printf("Per-hop frame budget: %d bytes (length, payload, HMAC), "+
		"plus one ciphertext.\n\n", pqsphinx.DefaultFrameSize)

	fmt.Println("| Scheme | Implemented | Public key | Ciphertext | " +
		"Per hop | vs. 65-byte legacy hop | vs. 132-byte TLV hop |")
	fmt.Println("|---|---|---:|---:|---:|---:|---:|")
	for _, r := range rows() {
		perHop := r.sizes.Ciphertext + pqsphinx.DefaultFrameSize
		impl := "no"
		if r.implemented {
			impl = "yes"
		}
		fmt.Printf("| %s | %s | %s | %s | %s | %.1fx | %.1fx |\n",
			r.sizes.Name, impl, num(r.sizes.PublicKey),
			num(r.sizes.Ciphertext), num(perHop),
			float64(perHop)/65,
			float64(perHop)/pqsphinx.DefaultFrameSize)
	}

	fmt.Printf("\nOnion packet size in bytes by maximum hop count. " +
		"A dash means the packet exceeds a Lightning message.\n\n")

	header := []string{"Scheme"}
	for _, n := range hopCounts {
		header = append(header, fmt.Sprint(n))
	}
	fmt.Printf("| %s | Max hops |\n", strings.Join(header, " | "))
	fmt.Printf("|---|%s---:|\n", strings.Repeat("---:|", len(hopCounts)))
	fmt.Printf("| Classical Sphinx (BOLT 4) | %s20 |\n", strings.Repeat(
		num(classicalOnion)+" | ", len(hopCounts),
	))

	// The onion must leave room for the rest of update_add_htlc.
	limit := messageLimit - 2 - htlcOverhead
	for _, r := range rows() {
		cells := []string{r.sizes.Name}
		for _, n := range hopCounts {
			size := packetSize(r.sizes.Ciphertext, n)
			if size > limit {
				cells = append(cells, "-")
				continue
			}
			cells = append(cells, num(size))
		}
		fmt.Printf("| %s | %d |\n", strings.Join(cells, " | "),
			pqsphinx.MaxHops(
				r.sizes.Ciphertext, pqsphinx.DefaultFrameSize,
				limit,
			))
	}
}
