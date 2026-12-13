# Mobilis in Mobili: plain Tabletop Simulator table

This is the table to use for playtests. Players move every piece by hand. The script does three things only:

- **SETUP SOLO / 2 / 3 / 4 PLAYERS** (panel at the top right): it shuffles the Memory cards and deals the three Rivers of Memory, 5 face-up cards each. It puts a face-down stack of 7 / 8 / 9 cards on each Maelstrom and places the starting pieces:
  - 2 Sailors per chamber;
  - 1 Treasure in the Chest;
  - 3 Warships per route, or 4 in solo (Warship tokens are two-sided: flip one with F to get the Wreck);
  - the Mind token in the centre;
  - the Nautilus on the first card of River II;
  - the Nemesis next to it in solo.
- **REDISTRIBUTE** (on each chamber name of the Nautilus board): the blue Sailor Cubes of that chamber move clockwise, one per chamber, until they run out. Red Uprising Cubes and Light Bulbs never move.
- **RIVER >** (left of each River): the cards of that River slide left to close the gaps, and new face-up cards come in from its stack.

The **Nautilus** floats just above the cards, with no gravity. It stays where you put it, cards can be taken or slide from under it, and you pick it up and move it as usual. Cards do not carry along objects lying on them.

Files:
- `TS_Save_Mobilis_simple.json` + `.png`: the save. Copy both files into the TTS Saves folder.
- `mobilis_simple.lua`: the Global script.

The board positions and the chamber, Chest and Graveyard fractions are at the top of the script.
The `../` folder holds a fully automated version (rules engine, AI). It is not the one used for playtests.
