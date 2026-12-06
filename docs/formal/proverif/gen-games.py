#!/usr/bin/env python3
"""Writes the eight unlinkability games, lu*.pv and ti*.pv.

The games differ only in the route and in which onion each world gets, so
they are written from one template rather than by hand. Run it from this
directory after changing the template, and commit the .pv files it writes;
run-equiv.sh reads those, not this script.
"""

import textwrap

# The games: kind, route length, position of the honest hop H.
GAMES = [
    ("lu", 2, 1), ("lu", 2, 2), ("lu", 3, 1), ("lu", 3, 2), ("lu", 3, 3),
    ("ti", 2, 1), ("ti", 3, 1), ("ti", 3, 2),
]


def onion(tag, keys, pls):
    """Returns the names and let lines that build an onion over keys.

    keys holds "H" for the honest hop and a position for a corrupt one, whose
    secret key the adversary supplies as sk<position>. pls holds the payload
    term for each hop. The layers are named o<tag>1 to o<tag>n.
    """
    n = len(keys)
    names = [f"r{tag}{i}: rand" for i in range(1, n + 1)]
    # One name for the final frame's padding, and one per unused slot.
    npads = {1: 4, 2: 3, 3: 2}[n]
    names += [f"q{tag}{i}: bitstring" for i in range(npads)]
    lets = []
    for i in range(1, n + 1):
        k = "pk(skH)" if keys[i - 1] == "H" else f"pk(sk{keys[i - 1]})"
        lets.append(f"let ss{tag}{i} = kemss({k}, r{tag}{i}) in")
        lets.append(f"let ct{tag}{i} = encap({k}, r{tag}{i}) in")
    fr = f"frame({pls[n - 1]}, zero, padding(q{tag}0))"
    pads = [f"padding(q{tag}{i})" for i in range(1, npads)]
    rhos = [f"rho(ss{tag}{i})" for i in range(1, n)]
    args = ", ".join([f"rho(ss{tag}{n})", fr] + pads + rhos)
    lets.append(f"let b{tag}{n} = last{n}({args}) in")
    lets.append(f"let h{tag}{n} = pmac(mu(ss{tag}{n}), ver, ct{tag}{n}, "
                f"b{tag}{n}, ad) in")
    for i in range(n - 1, 0, -1):
        lets.append(f"let b{tag}{i} = wrap(rho(ss{tag}{i}), "
                    f"frame({pls[i - 1]}, h{tag}{i + 1}, ct{tag}{i + 1}), "
                    f"b{tag}{i + 1}) in")
        lets.append(f"let h{tag}{i} = pmac(mu(ss{tag}{i}), ver, ct{tag}{i}, "
                    f"b{tag}{i}, ad) in")
    for i in range(1, n + 1):
        lets.append(f"let o{tag}{i} = (ver, ct{tag}{i}, b{tag}{i}, "
                    f"h{tag}{i}) in")
    return names, lets


def hops(keys):
    return ", ".join("H" if k == "H" else f"P{k}" for k in keys)


def game(kind, n, j):
    keys = ["H" if p == j else str(p) for p in range(1, n + 1)]
    pls = ["plH" if p == j else f"pl{p}" for p in range(1, n + 1)]
    names, lets = onion("A", keys, pls)
    if kind == "lu":
        # The other onion shares the route up to and including H, ends
        # there, and carries a fresh name as H's payload.
        n2, l2 = onion("B", keys[:j], pls[:j - 1] + ["mX"])
        names += ["mX: bitstring"] + n2
        lets += l2
        given = "choice[oA1, oB1]"
        chal = f"(choice[oA{j}, oB{j}], ad)"
        chss = f"choice[ssA{j}, ssB{j}]"
        if j < n:
            mapped = f"oA{j + 1}"
            other = (f"the onion for the route {hops(keys[:j])}, on which H "
                     f"is the final hop and its payload is a fresh name")
            answer = (f"In both worlds the hop answers the challenge with the "
                      f"packet H forwards in the real onion, oA{j + 1}.")
        else:
            mapped = "final"
            other = ("an onion for the same route with a fresh name as H's "
                     "payload")
            answer = ("H is the final hop in both worlds, so the game "
                      "answers the challenge with the constant final.")
        paras = [
            f"Layer unlinkability, a route of {n} hops with the honest hop H "
            f"at position {j}: {hops(keys)}.",
            f"Left world: the adversary is given the real onion oA1. Right "
            f"world: it is given oB1, {other}. {answer} Every other key, "
            f"every other payload and the associated data are the "
            f"adversary's, and the same in both worlds.",
        ]
    else:
        # The other onion is built from H's successor to the end, with the
        # same keys and payloads.
        n2, l2 = onion("B", keys[j:], pls[j:])
        names += n2
        lets += l2
        given = "oA1"
        chal = f"(oA{j}, ad)"
        chss = f"ssA{j}"
        mapped = f"choice[oA{j + 1}, oB1]"
        paras = [
            f"Tail indistinguishability, a route of {n} hops with the honest "
            f"hop H at position {j}: {hops(keys)}. The final hop is corrupt.",
            f"Both worlds give the adversary the real onion oA1. When the "
            f"challenge oA{j} reaches H, the left world answers with the "
            f"packet H really forwards, oA{j + 1}, and the right world with "
            f"oB1, a fresh onion for the rest of the route, "
            f"{hops(keys[j:])}, with the same payloads. Every other key, "
            f"every other payload and the associated data are the "
            f"adversary's.",
        ]
    paras.append("Written by gen-games.py; see README.md.")

    head = []
    for i, p in enumerate(paras):
        txt = ("(* " if i == 0 else "   ") + p
        if i == len(paras) - 1:
            txt += " *)"
        head += textwrap.wrap(txt, 76, subsequent_indent="   ")
        if i != len(paras) - 1:
            head.append("")

    corrupt = [f"sk{p}: skey" for p in range(1, n + 1) if p != j]
    payl = [f"{p}: bitstring" for p in pls]
    inputs = ", ".join(corrupt + payl + ["ad: bitstring"])

    body = ["process", "    out(c, pk(skH)) |", "    ("]
    body += [f"        new {nm};" for nm in names]
    body.append(f"        in(c, ({inputs})) [precise];")
    body += ["        " + line for line in lets]
    body += [
        "        out(logtok, fresh0) |",
        f"        out(c, {given}) |",
        f"        !Hop({chal}, {chss}, {mapped})",
        "    )",
    ]
    wrapped = []
    for line in body:
        if len(line) <= 78:
            wrapped.append(line)
            continue
        ind = len(line) - len(line.lstrip())
        wrapped += textwrap.wrap(
            line.strip(), 78 - ind, initial_indent=" " * ind,
            subsequent_indent=" " * (ind + 4), break_long_words=False,
            break_on_hyphens=False)
    return "\n".join(head) + "\n\n" + "\n".join(wrapped) + "\n"


for kind, n, j in GAMES:
    with open(f"{kind}{n}{j}.pv", "w") as f:
        f.write(game(kind, n, j))
