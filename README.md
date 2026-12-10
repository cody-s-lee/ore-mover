# Ore Mover

A from-scratch rebuild of Omnimatter Move (Factorio 2.x): a planner that moves resource patches (ores / oil).

## Use
Get the planner from the shortcut bar or with `Alt+M`.

| Input | Action |
|---|---|
| Click / drag | **Source = whole patch** nearest the cursor, plus anything already shift-selected. Starts the destination preview. If you have a shift-selection, a click **inside its bounding box** takes exactly that selection instead. |
| Shift + click / drag | **Adds** the ore under the cursor / in the rectangle to the selection. Repeat as often as you like; the planner stays in your hand. Shift-selecting only spots that are already selected **un-selects** them. |
| `Alt+M` with the planner in hand | Done selecting: start the destination preview with what you have |
| then | The cursor becomes a **blueprint preview** of the ore (R rotates, F/G flips). Left-click to place it and move the ore; Q drops it to cancel. The patch can overlap its own old position (it is lifted off the map while you aim). Red markers are other ore patches, water, lava or cliffs; Shift + click places it anyway. Where it overlaps other ore of the same type the amounts merge, a different type is left alone, and any tile that cannot be placed (different ore, water, cliffs) is destroyed. If you cancel (Q), the ore is put back exactly as it was. |

`Ctrl+Alt+M` undoes your latest move (the last 10 are remembered). It takes back what was added at the destination and restores the source tiles with their original amounts, including tiles that had been destroyed. Ore mined from the moved patch in the meantime is not brought back. This is the mod's own undo, separate from Factorio's `Ctrl+Z`, which mods cannot add entries to.

Works on every resource entity, including crude oil, sulfuric acid geysers, fluorine vents and lithium brine. Those are about 3x3 tiles and sparse, so a plain click only grabs wells within 10 tiles of each other; Shift-select the rest.

Yield kept is `1 / (1 + distance / tile-cost)` (default tile cost 5000, can be disabled).
Tiles that cannot be placed at the destination are destroyed. 
## Install
`./build.sh` creates `dist/ore-mover_<version>.zip` for the Factorio `mods` folder.

Note: not yet tested in-game.
