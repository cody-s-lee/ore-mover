# Ore Mover

A from-scratch rebuild of Omnimatter Move (Factorio 2.x): a planner that moves resource patches (ores / oil).
Unlocked by the rocket silo technology (or always, via a map setting).

## Use
Get the planner from the shortcut bar or with `Alt+M`.

| Input | Action |
|---|---|
| Drag | **Source = selection rectangle** |
| Ctrl + click / drag | **Source = whole patch** under the cursor |
| Shift + click | Set the destination and **draw a preview** of where the ore lands (red = blocked) |
| Shift + click the same tile again, or `Ctrl+Enter` | Confirm the move |

Yield kept is `1 / (1 + distance / tile-cost)` (default tile cost 5000, can be disabled).
Tiles that cannot be placed at the destination stay where they were. Dropping the planner cancels a pending move.

## Install
`./build.sh` creates `dist/ore-mover_<version>.zip` for the Factorio `mods` folder.

Note: not yet tested in-game.
