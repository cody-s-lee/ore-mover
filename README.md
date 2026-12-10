# Ore Mover

A from-scratch rebuild of Omnimatter Move (Factorio 2.x): a planner that moves resource patches (ores / oil).
Unlocked by the rocket silo technology (or always, via a map setting).

## Use
Get the planner from the shortcut bar or with `Alt+M`.

| Input | Action |
|---|---|
| Drag | **Source = selection rectangle** |
| Shift + click / drag | **Source = whole patch** under the cursor |
| then | The cursor becomes a **blueprint preview** of the ore (R rotates, F/G flips). Left-click to place it and move the ore; Q drops it to cancel. Red markers are blocked tiles. |

Yield kept is `1 / (1 + distance / tile-cost)` (default tile cost 5000, can be disabled).
Tiles that cannot be placed at the destination stay where they were. 
## Install
`./build.sh` creates `dist/ore-mover_<version>.zip` for the Factorio `mods` folder.

Note: not yet tested in-game.
