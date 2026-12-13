# Mobilis in Mobili: automated Tabletop Simulator table

This is an automated Tabletop Simulator table for **Mobilis in Mobili: Captain Nemo, A Journey Within** (Gallinello Games, game design by Giovanni Colombi).
The rules engine is the same one used by the phone and web app in this repository. It follows the rulebook of 30 October 2026 and the December 2026 solo rule.

## Files

| File | What it is |
|---|---|
| `TS_Save_Mobilis_auto.json` + `.png` | The TTS save. Copy both files into your TTS `Saves` folder and load "Mobilis in Mobili - Automatico". |
| `mobilis_tts.lua` | The complete Global script, the same one that is inside the save. |
| `lua/` | The same script split by topic (see below). `mobilis_tts.lua` is these files concatenated in order. |
| `img/` | New board images (Nautilus, Equilibrium, character cards, Rivers of Memory mat). The Memory cards and tokens still use the original Steam Cloud images. |

## How the table works

- **Right panel:** choose the mode (2–3 players, 4 in teams, solo) and who is Human or AI, then press START. The panel shows whose turn it is, the actions left, each character's conditions (✓/✗) and the last log lines. The full log is in chat.
- **Actions are on the Nautilus board:** each chamber name (INNOVATE, ATTACK, REVOLUTION, EXPLORE, NAVIGATE) has a button showing its power. Click it to open that chamber's actions: Navigate (NAVIGATE), Attack (ATTACK), Reclaim (the chamber of the card under the Nautilus) and Rest (redistribute). Navigate then shows `GO n` on the reachable cards; in solo you pick the route step by step with arrows and press "Stop here" in the panel. Declare victory appears in the panel when it is possible.
- **Choices** appear where they happen: Light Bulb and Sailor on the chambers, quadrant on the Equilibrium, ship on the routes, and route north/south in the panel.
- The script moves every card, cube and token after each action. Pieces are not locked: players can pick them up and move them, but the script keeps its own game state and puts pieces back in their place at the next action. Do not merge cards into a deck by hand.
- Language: IT / EN / SV in the panel header. The notebook has the quick rules.

## Script layout (`lua/`)

| File | Content |
|---|---|
| `00_templates.lua` | Object templates (image URLs, colours) taken from the original TTS table |
| `01_cards.lua` | The 42 Memory cards: type, requirement, Fate symbol, Warship icon, effects, flavor text |
| `02_engine.lua` | The rules engine (a line-by-line port of the app's `engine.js`) |
| `03_ai.lua` | AI opponents (a port of `ai.js`; search depth 2, or 3 with "Strong AI") |
| `04_tts.lua` | Table layout: where each piece goes, and how the boards are measured and fitted at load |
| `05_ui.lua` | Buttons, side panel, AI turns, save/load |

**Tuning positions:** the main constants are at the top of `04_tts.lua`:

- `FIT` sets board sizes and positions.
- `CHAMBER_POS`, `CHEST_POS`, `GRAVE_POS`, `EQ_C`, `EQ_R` are image fractions that place pieces on the board art.
- `colX`, `ROWZ`, `ROUTEZ` and `shipX` set the memory grid and the routes.
- `SUPPLY` and `AREA_X` place the supply piles and the player areas.

If a board image changes, update its fractions.

**Rules changes:** edit `02_engine.lua`. It is kept identical in behaviour to `engine.js`. 1,600 random games (2p, 3p, teams, solo) were replayed on both engines and gave the same state after every move.

Pieces created by the script carry `mim:<kind>:<n>` in their GM Notes. "New game" removes and recreates them.
