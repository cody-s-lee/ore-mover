-- Placement-preview markers. The player's cursor becomes a blueprint of these,
-- so the game itself draws (and moves / rotates / colour-codes) the preview.

local function first_sheet(t, depth)
  if type(t) ~= "table" or depth > 4 then return nil end
  if t.filename and t.width and t.height then return t end
  if t.sheet then return first_sheet(t.sheet, depth + 1) end
  if t.layers then return first_sheet(t.layers[1], depth + 1) end
  if t.sheets then return first_sheet(t.sheets[1], depth + 1) end
  if t[1] then return first_sheet(t[1], depth + 1) end
  return nil
end

local function marker(name, mask, picture, icon, icon_size, half)
  half = half or 0.4
  return {
    {
      type = "simple-entity-with-owner",
      name = name,
      icon = icon, icon_size = icon_size,
      flags = { "placeable-neutral", "player-creation", "not-on-map" },
      hidden = true,
      collision_box = { { -half, -half }, { half, half } },
      selection_box = { { -half - 0.1, -half - 0.1 }, { half + 0.1, half + 0.1 } },
      collision_mask = { layers = mask },
      picture = picture,
      placeable_by = { item = name, count = 1 },
    },
    {
      type = "item",
      name = name,
      icon = icon, icon_size = icon_size,
      hidden = true,
      stack_size = 1,
      place_result = name,
    },
  }
end

-- Cliffs get a private collision layer so the preview markers can be blocked by them
-- without also being blocked by trees or buildings (which share every other layer).
local mask_util = require("__core__/lualib/collision-mask-util")
for _, cliff in pairs(data.raw["cliff"] or {}) do
  local mask = mask_util.get_mask(cliff)
  mask.layers.ore_mover_cliff = true
  cliff.collision_mask = mask
end

local EMPTY = { filename = "__core__/graphics/empty.png", width = 1, height = 1 }
local new = {}

for _, res in pairs(data.raw["resource"]) do
  local sheet = first_sheet(res.stages, 0)
  local picture
  if sheet then
    picture = {
      filename = sheet.filename, width = sheet.width, height = sheet.height,
      x = sheet.x or 0, y = sheet.y or 0, scale = sheet.scale or 1,
      priority = "extra-high",
    }
  else
    picture = { filename = res.icon or "__core__/graphics/empty.png",
                width = res.icon_size or 64, height = res.icon_size or 64, scale = 0.5 }
  end
  -- Big resources (oil, geysers, vents: about 3x3) get a marker as big as they are.
  local half = 0.4
  for _, c in pairs(res.collision_box or {}) do
    for _, v in pairs(c) do half = math.max(half, math.abs(v)) end
  end

  -- Blocked (red) by other ore, water / lava tiles and cliffs; not by trees or buildings,
  -- which share the water_tile layer. The source patch does not block its own preview
  -- because control.lua lifts it off the map while the preview is up.
  for _, p in pairs(marker("ore-mover-ghost-" .. res.name, { resource = true, doodad = true, ore_mover_cliff = true }, picture,
                           res.icon or "__base__/graphics/icons/iron-ore.png", res.icon_size or 64, half)) do
    new[#new + 1] = p
  end
end

-- three reference points recover the placement transform (move / rotate / flip)
for _, n in pairs({ "a", "b", "c" }) do
  for _, p in pairs(marker("ore-mover-anchor-" .. n, {}, EMPTY,
                           "__ore-mover__/graphics/icons/ore-mover.png", 64)) do
    new[#new + 1] = p
  end
end

data:extend(new)
