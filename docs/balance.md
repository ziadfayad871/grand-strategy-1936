# Balance numbers

All tuning lives in `SimulationConfig`. These are design values, not historical measurements, and they are the
first thing to change when the game feels wrong.

| value | setting | why |
|---|---|---|
| tick | 1 in-game hour | a day is 24 ticks; a month 720; a year 8,640 |
| economy tick | every 720 ticks (a month) | monthly income, like a paper ledger |
| AI decision tick | every 24 ticks (a day) | every nation re-scores daily; cheap enough to catch up 3,000 ticks in seconds |
| supply recalculation | every 6 ticks | frequent enough that cutting a corridor shows up the same day |
| population | 900 per deg² of province area, clamped 40..9000 | proportional to real province size, not invented per province |
| wealth | population / 120 | one number per province, derived |
| starting army | 6 + provinces/12 thousand men | bigger nations start stronger, all from one rule |
| army upkeep | 0.35 per thousand per month | armies are a drain, so peace is affordable |
| tax | 30% default, 0.6 income per wealth point | raising taxes is a real decision |
| movement | 20 ticks per province | most of a day per province |
| combat | defender x1.25, fortification +6% per level | forts matter, attackers need numbers |
| occupation | attacker must be 50% stronger | a raid does not take a province |
| sea hop | 8 degrees, max 10 links per coast | how a metropole supplies an overseas province |
| cut supply penalty | 35 | an unsupplied army fights at about two thirds strength |
| catch-up chunk | 240 ticks (10 game days) | a 9-hour absence is about 3,000 ticks: 13 chunks |
