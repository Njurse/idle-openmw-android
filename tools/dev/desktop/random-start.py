#!/usr/bin/env python3
"""Pick a start cell for into-world.sh --cell, from a fixed list, with a seeded rng.

    python tools/dev/desktop/random-start.py --seed 7      # prints one cell name
    python tools/dev/desktop/random-start.py --list

Use: bash tools/dev/desktop/into-world.sh --cell "$(python tools/dev/desktop/random-start.py --seed 7)"
Exterior town/village cell names only (the engine resolves an exterior name to a spot in it).
"""
import argparse
import random

CELLS = [
    "Seyda Neen", "Pelagiad", "Balmora", "Vivec", "Caldera", "Ald-ruhn", "Suran",
    "Gnaar Mok", "Hla Oad", "Ebonheart", "Sadrith Mora", "Maar Gan", "Gnisis",
    "Khuul", "Dagon Fel", "Tel Branora", "Molag Mar", "Ghostgate",
]


def pick(seed):
    return random.Random(seed).choice(CELLS)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    print("\n".join(CELLS) if a.list else pick(a.seed))
