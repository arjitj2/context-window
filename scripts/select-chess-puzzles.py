#!/usr/bin/env python3
"""Picks the chess puzzles Context Window ships, from the Lichess puzzle database.

The Lichess puzzle database is public domain (CC0): https://database.lichess.org/#puzzles

Usage (streams the ~250 MB download, never saves it):
    curl -sL https://database.lichess.org/lichess_db_puzzle.csv.zst \
      | zstd -dc | python3 -I scripts/select-chess-puzzles.py > Resources/chess-puzzles.txt

Keeps well-liked, much-played puzzles with 2-8 moves (the opponent's first move
included), and draws PER_LEVEL of them at random (fixed seed) for each level:
easy below 1200, medium 1200-1699, hard 1700-2199. Writes one puzzle per line:
    level,PuzzleId,FEN,Moves,Rating
sorted by level, then id.
"""
import csv
import random
import sys

PER_LEVEL = 1000
MIN_POPULARITY = 85
MIN_PLAYS = 500
BANDS = [("easy", 0, 1200), ("medium", 1200, 1700), ("hard", 1700, 2200)]


def band(rating):
    for name, lo, hi in BANDS:
        if lo <= rating < hi:
            return name
    return None


def main():
    pools = {name: [] for name, _, _ in BANDS}
    reader = csv.reader(sys.stdin)
    header = next(reader)
    col = {name: i for i, name in enumerate(header)}
    for row in reader:
        try:
            rating = int(row[col["Rating"]])
            popularity = int(row[col["Popularity"]])
            plays = int(row[col["NbPlays"]])
        except (ValueError, IndexError):
            continue
        moves = row[col["Moves"]].split()
        if popularity < MIN_POPULARITY or plays < MIN_PLAYS or not 2 <= len(moves) <= 8:
            continue
        level = band(rating)
        if level:
            pools[level].append((row[col["PuzzleId"]], row[col["FEN"]], " ".join(moves), rating))

    rng = random.Random(20261204)
    out = sys.stdout
    out.write("# Chess puzzles for Context Window, from the Lichess puzzle database\n")
    out.write("# (https://database.lichess.org/#puzzles), released under CC0 (public domain).\n")
    out.write("# Rebuild with scripts/select-chess-puzzles.py.\n")
    out.write("# level,PuzzleId,FEN,Moves,Rating. The first move in Moves is the opponent's.\n")
    for name, _, _ in BANDS:
        pool = sorted(pools[name])
        picked = sorted(rng.sample(pool, min(PER_LEVEL, len(pool))))
        print(f"{name}: {len(picked)} of {len(pool)}", file=sys.stderr)
        for pid, fen, moves, rating in picked:
            out.write(f"{name},{pid},{fen},{moves},{rating}\n")


if __name__ == "__main__":
    main()
