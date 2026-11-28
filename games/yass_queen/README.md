# Yass Queen

A You're a Card game for 2-4 players (you against 1-3 computer characters).

- The Queen of Hearts is you (personalized in My Cards); Diamonds is Nana Bea, Spades Juno, Clubs Amara.
- Everyone holds 10 cards. The Queens wait face down in their own pile (one deck, one of each Queen).
- **Points in a suit:** your cards of that suit count their value (2-10, J 11, K 13, A 14);
  every card of the other color costs 1.
- **Your turn:** draw two, give any one card to an opponent (into their hand), then discard
  down to 10.
- **60+ in a suit:** call a queen at any point in your turn (even right after drawing); it
  doesn't end your turn. Your own queen is crowned, or one in the Court is
  summoned, or one in a rival's land is lured away (more points in her suit than they have),
  or you draw from the Queen pile (one draw each time a suit climbs past 60: to draw again,
  reach 60 in another suit, or drop below 60 and climb back). The right queen wins. A wrong one: keep her face up (one at a time)
  or release her to the Court.

Each suit has only 92 points in the deck, so holding enough of a queen's suit makes her safe.

Scripts: `yq_state.gd` (rules and computer players), `game.gd` (the table), `main.gd` (menu),
`yq_play.gd` (opponents and difficulty), `yq_card_view.gd` (cards with the royal back).
Tests: `sim.gd` (balance, no lost cards), `ui_playthrough.gd` (whole games by tapping).
