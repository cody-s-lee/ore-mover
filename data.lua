-- Layered like the first-party planners: a coloured tile with a dashed border,
-- the vanilla ore sprite, and a "move" arrow on top.
local ICONS = {
  { icon = "__ore-mover__/graphics/icons/tile.png", icon_size = 64 },
  { icon = "__base__/graphics/icons/iron-ore.png", icon_size = 64, scale = 0.4, shift = { -3, 3 } },
  { icon = "__ore-mover__/graphics/icons/arrow.png", icon_size = 64 },
}

local function sel(modes, color, box)
  return {
    mode = modes,
    border_color = color,
    cursor_box_type = box,
    entity_type_filters = (modes ~= "nothing") and { "resource" } or nil,
    entity_filter_mode = (modes ~= "nothing") and "whitelist" or nil,
  }
end

data:extend({
  { type = "collision-layer", name = "ore_mover_cliff" },
  {
    type = "selection-tool",
    name = "ore-mover-planner",
    icons = ICONS,
    flags = { "only-in-cursor", "spawnable", "not-stackable" },
    hidden = true,
    stack_size = 1,
    -- click / drag: pick the whole patch under the cursor as source
    select = sel("any-entity", { r = 0.3, g = 0.7, b = 1.0, a = 0.3 }, "pair"),
    -- shift + click/drag: rectangle source
    alt_select = sel("any-entity", { r = 0.2, g = 0.9, b = 0.3, a = 0.3 }, "entity"),
  },
  {
    type = "custom-input",
    name = "ore-mover-undo",
    key_sequence = "CONTROL + ALT + M",
    consuming = "game-only",
    action = "lua",
  },
  {
    type = "custom-input",
    name = "ore-mover-give",
    key_sequence = "ALT + M",
    consuming = "game-only",
    action = "lua",
  },
  {
    type = "shortcut",
    name = "ore-mover-planner",
    localised_name = { "item-name.ore-mover-planner" },
    order = "m[ore-mover]",
    action = "lua",
    associated_control_input = "ore-mover-give",
    icons = ICONS,
    small_icons = ICONS,
  },
})
