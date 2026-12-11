# Open questions

Written down instead of guessed at, as the prompt requires.

1. **1936 borders vs modern admin-1 geometry.** The provinces are real, the nation assignment is a table. A
   handful of units straddle a 1936 border (Upper Silesia, Transylvania, the Polish corridor, Bessarabia,
   the Banat). Options: accept the modern unit boundary, or add a hand-cut border overlay for those units.
   Current build accepts the modern boundary and says so in the data pipeline doc.
2. **Colonies folded into the metropole.** French Algeria, the Dutch East Indies and the British Raj are one
   nation each with the metropole. That matches the 1936 world politically but means a colonial war is a war
   with Paris. Option: give major colonies dominion status with their own weights.
3. **Sea supply distance.** 8 degrees and 10 links per coast is a design choice that makes the Mediterranean
   and the Channel workable and the Atlantic crossing expensive. It needs playtesting, not more data.
4. **Speed of a campaign.** At one tick per in-game hour, a 1936-1945 campaign is about 79,000 ticks. The
   client decides how many ticks a real second is worth; that number is not settled yet.
5. **Free hosting and long absences.** Catch-up is chunked and deterministic, but a two-week absence is about
   1.2 million ticks: that will not finish inside a free-tier request. Option: cap catch-up at a maximum span
   and tell the player the world advanced as far as the host allowed.
6. **Multiplayer tick ownership.** One shared world advanced on demand is settled; who is allowed to advance it
   (any connected player, or only the host) is not.
7. **Gemini flavour text.** Not used anywhere yet. If it is ever used it stays server-side, flavour only, with a
   non-Gemini fallback, and the game must play identically with it switched off.
