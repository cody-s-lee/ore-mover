local ICON = "__base__/graphics/icons/iron-ore.png"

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
  {
    type = "selection-tool",
    name = "ore-mover-planner",
    icon = ICON,
    icon_size = 64,
    flags = { "only-in-cursor", "spawnable", "not-stackable" },
    hidden = true,
    stack_size = 1,
    -- drag: rectangle source
    select = sel("any-entity", { r = 0.2, g = 0.9, b = 0.3, a = 0.3 }, "entity"),
    -- shift + click: choose destination (shows a preview)
    alt_select = sel("nothing", { r = 1.0, g = 0.8, b = 0.2, a = 0.3 }, "copy"),
    -- ctrl + click/drag: pick a whole patch as source
    reverse_select = sel("any-entity", { r = 0.3, g = 0.7, b = 1.0, a = 0.3 }, "pair"),
  },
  {
    type = "custom-input",
    name = "ore-mover-give",
    key_sequence = "ALT + M",
    consuming = "game-only",
    action = "lua",
  },
  {
    type = "custom-input",
    name = "ore-mover-confirm",
    key_sequence = "CONTROL + ENTER",
    consuming = "none",
    action = "lua",
  },
  {
    type = "shortcut",
    name = "ore-mover-planner",
    localised_name = { "item-name.ore-mover-planner" },
    order = "m[ore-mover]",
    action = "lua",
    associated_control_input = "ore-mover-give",
    technology_to_unlock = "rocket-silo",
    icons = { { icon = ICON, icon_size = 64, scale = 1 } },
    small_icons = { { icon = ICON, icon_size = 64, scale = 1 } },
  },
})
