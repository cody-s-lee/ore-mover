# Ore Mover

A from-scratch rebuild of Omnimatter Move (Factorio 2.x): a planner that moves resource patches (ores / oil).

## Use
Get the planner from the shortcut bar or with `Alt+M`.

| Input | Action |
|---|---|
| Click / drag | **Source = whole patch** nearest the cursor |
| Shift + click / drag | **Source = everything in the selection rectangle** |
| then | The cursor becomes a **blueprint preview** of the ore (R rotates, F/G flips). Left-click to place it and move the ore; Q drops it to cancel. Red markers are water. The destination may overlap the source patch; ore of a different type at the destination stays where it is and the tile is skipped. |

Yield kept is `1 / (1 + distance / tile-cost)` (default tile cost 5000, can be disabled).
Tiles that cannot be placed at the destination stay where they were. 
## Install
`./build.sh` creates `dist/ore-mover_<version>.zip` for the Factorio `mods` folder.

Note: not yet tested in-game.
