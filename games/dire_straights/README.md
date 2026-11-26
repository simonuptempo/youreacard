# Dire Straights

The fourth You're a Card game. Dodge straights; pass your trouble to the left.

- Everyone starts with 20 cards. Each turn: **take** (face-down pile or top face-up card) →
  **pass** one card face down to the left → **discard** one face up.
- After 10 rounds: the **final pass** (everyone passes one card left at once), then reveal.
- A straight is 3+ values in a row, suits don't matter, Ace low (A-2-3) or high (Q-K-A),
  no wrap (K-A-2). Points: 3 → 3, 4 → 6, 5 → 10, 6 → 15… Your best 3- or 4-of-a-kind
  cancels one straight of the same length. Lowest score wins.
- Ties: **sudden death**. Everyone plays another round and final pass; only the tied
  players can win. Repeat (up to 10) until someone is ahead.

Uses See Saw's character deck (SSCards / SSCardView, the same My Cards faces); only the
card back and logo (CardGameEmblem "dire_straights") are its own.

- `scripts/ds_state.gd`: rules + computer players (no UI). `scripts/game.gd`: the table.
  `scripts/main.gd`: menu + How to Play. `scripts/ds_play.gd`: opponents and difficulty.
- Tests: `tests/sim.gd` (rules), `tests/ui_playthrough.gd` (the table), `tests/home_and_cards.gd`.
