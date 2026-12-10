-- Ore Mover
--  * select  (drag)        : source = every resource inside the rectangle
--  * reverse (ctrl + drag) : source = the whole patch under the cursor
--  * alt     (shift+click) : destination; draws a preview, click the same tile
--                            again (or Ctrl+Enter) to confirm.

local PLANNER = "ore-mover-planner"
local MAX_PREVIEW_SPRITES = 2500

---------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------

local function pdata(index)
  storage.players = storage.players or {}
  local d = storage.players[index]
  if not d then
    d = { src_renders = {}, preview_renders = {} }
    storage.players[index] = d
  end
  return d
end

local function destroy_all(list)
  for _, obj in pairs(list) do
    if obj.valid then obj.destroy() end
  end
end

local function clear_preview(d)
  destroy_all(d.preview_renders)
  d.preview_renders = {}
  d.dest = nil
end

local function reset(d)
  clear_preview(d)
  destroy_all(d.src_renders)
  d.src_renders = {}
  d.source = nil
end

local function tile_center(v) return math.floor(v) + 0.5 end

local function key(x, y) return math.floor(x) .. ":" .. math.floor(y) end

local function setting(name) return settings.global[name].value end

local function planner_available(player)
  if setting("ore-mover-always-enabled") then return true end
  local tech = player.force.technologies["rocket-silo"]
  return tech ~= nil and tech.researched
end

local function efficiency(dist)
  if not setting("ore-mover-loss-enabled") then return 1 end
  return 1 / (1 + dist / setting("ore-mover-tile-cost"))
end

local sprite_cache = {}
local function sprite_for(name)
  local s = sprite_cache[name]
  if s == nil then
    local path = "entity/" .. name
    s = helpers.is_valid_sprite_path(path) and path or false
    sprite_cache[name] = s
  end
  return s
end

---------------------------------------------------------------------------
-- source selection
---------------------------------------------------------------------------

-- Flood fill every connected resource of the same name starting at `seed`.
local function flood_patch(surface, seed, limit)
  local gap = seed.prototype.infinite_resource and 10 or 2 -- oil wells are sparse
  local seen = { [key(seed.position.x, seed.position.y)] = true }
  local queue, head = { seed }, 1
  while queue[head] do
    local p = queue[head].position
    head = head + 1
    if #queue >= limit then break end
    local near = surface.find_entities_filtered{
      area = { { p.x - gap - 0.4, p.y - gap - 0.4 }, { p.x + gap + 0.4, p.y + gap + 0.4 } },
      name = seed.name,
      type = "resource",
    }
    for _, e in pairs(near) do
      local k = key(e.position.x, e.position.y)
      if not seen[k] then
        seen[k] = true
        queue[#queue + 1] = e
      end
    end
  end
  return queue
end

local function highlight_source(player, d)
  destroy_all(d.src_renders)
  d.src_renders = {}
  local src = d.source
  local surface = game.get_surface(src.surface_index)
  local step = math.max(1, math.ceil(#src.records / MAX_PREVIEW_SPRITES))
  for i = 1, #src.records, step do
    local r = src.records[i]
    d.src_renders[#d.src_renders + 1] = rendering.draw_rectangle{
      color = { r = 0.1, g = 0.6, b = 0.9, a = 0.35 },
      filled = true,
      left_top = { src.ax + r.ox - 0.5, src.ay + r.oy - 0.5 },
      right_bottom = { src.ax + r.ox + 0.5, src.ay + r.oy + 0.5 },
      surface = surface,
      players = { player },
    }
  end
  d.src_renders[#d.src_renders + 1] = rendering.draw_rectangle{
    color = { r = 0.2, g = 0.8, b = 1, a = 1 },
    width = 2,
    left_top = { src.ax + src.minx - 0.5, src.ay + src.miny - 0.5 },
    right_bottom = { src.ax + src.maxx + 0.5, src.ay + src.maxy + 0.5 },
    surface = surface,
    players = { player },
  }
end

local function set_source(player, surface, entities, picked_patch)
  local d = pdata(player.index)
  reset(d)

  local limit = setting("ore-mover-max-tiles")
  local list = {}
  for _, e in pairs(entities) do
    if e.valid and e.type == "resource" then list[#list + 1] = e end
  end
  if #list == 0 then
    player.print({ "ore-mover.nothing-selected" })
    return
  end
  if #list > limit then
    player.print({ "ore-mover.too-large", limit })
    for i = #list, limit + 1, -1 do list[i] = nil end
  end

  local minx, miny, maxx, maxy = math.huge, math.huge, -math.huge, -math.huge
  for _, e in pairs(list) do
    local p = e.position
    minx, maxx = math.min(minx, p.x), math.max(maxx, p.x)
    miny, maxy = math.min(miny, p.y), math.max(maxy, p.y)
  end
  local ax, ay = tile_center((minx + maxx) / 2), tile_center((miny + maxy) / 2)

  local src = {
    surface_index = surface.index,
    ax = ax, ay = ay,
    records = {},
    minx = minx - ax, maxx = maxx - ax, miny = miny - ay, maxy = maxy - ay,
  }
  for _, e in pairs(list) do
    src.records[#src.records + 1] = {
      entity = e, name = e.name,
      ox = e.position.x - ax, oy = e.position.y - ay,
    }
  end
  d.source = src
  highlight_source(player, d)
  player.print({ picked_patch and "ore-mover.source-patch" or "ore-mover.source-rect", #list })
end

script.on_event(defines.events.on_player_selected_area, function(e)
  if e.item ~= PLANNER then return end
  local player = game.get_player(e.player_index)
  set_source(player, e.surface, e.entities, false)
end)

script.on_event(defines.events.on_player_reverse_selected_area, function(e)
  if e.item ~= PLANNER then return end
  local player = game.get_player(e.player_index)
  local cx = (e.area.left_top.x + e.area.right_bottom.x) / 2
  local cy = (e.area.left_top.y + e.area.right_bottom.y) / 2

  local candidates = e.entities
  if not next(candidates) then -- a bare click can land between selection boxes
    candidates = e.surface.find_entities_filtered{
      area = { { e.area.left_top.x - 0.5, e.area.left_top.y - 0.5 },
               { e.area.right_bottom.x + 0.5, e.area.right_bottom.y + 0.5 } },
      type = "resource",
    }
  end
  local seed, best
  for _, ent in pairs(candidates) do
    if ent.valid and ent.type == "resource" then
      local dd = (ent.position.x - cx) ^ 2 + (ent.position.y - cy) ^ 2
      if not best or dd < best then seed, best = ent, dd end
    end
  end
  if not seed then
    player.print({ "ore-mover.nothing-selected" })
    return
  end
  set_source(player, e.surface, flood_patch(e.surface, seed, setting("ore-mover-max-tiles") + 1), true)
end)

---------------------------------------------------------------------------
-- destination preview
---------------------------------------------------------------------------

-- Returns blocked-flag per record and counts.
local function evaluate(surface, src, dx, dy)
  local own = {}
  for _, r in pairs(src.records) do
    own[key(src.ax + r.ox, src.ay + r.oy)] = true
  end
  local blocked, nblocked = {}, 0
  for i, r in ipairs(src.records) do
    local x, y = dx + r.ox, dy + r.oy
    local bad = false
    if not own[key(x, y)] then
      local existing = surface.find_entities_filtered{
        position = { x, y }, radius = 0.25, type = "resource", limit = 1,
      }[1]
      if existing then
        bad = existing.name ~= r.name
      else
        bad = not surface.can_place_entity{ name = r.name, position = { x, y } }
      end
    end
    if bad then blocked[i] = true; nblocked = nblocked + 1 end
  end
  return blocked, nblocked
end

local function draw_preview(player, d)
  destroy_all(d.preview_renders)
  d.preview_renders = {}
  local src, dest = d.source, d.dest
  local surface = game.get_surface(src.surface_index)
  local blocked, nblocked = evaluate(surface, src, dest.x, dest.y)
  local dist = math.sqrt((dest.x - src.ax) ^ 2 + (dest.y - src.ay) ^ 2)
  local eff = efficiency(dist)
  local out = d.preview_renders
  local step = math.max(1, math.ceil(#src.records / MAX_PREVIEW_SPRITES))

  for i = 1, #src.records, step do
    local r = src.records[i]
    local x, y = dest.x + r.ox, dest.y + r.oy
    if blocked[i] then
      out[#out + 1] = rendering.draw_rectangle{
        color = { r = 0.9, g = 0.1, b = 0.1, a = 0.5 }, filled = true,
        left_top = { x - 0.5, y - 0.5 }, right_bottom = { x + 0.5, y + 0.5 },
        surface = surface, players = { player },
      }
    else
      local spr = sprite_for(r.name)
      if spr then
        out[#out + 1] = rendering.draw_sprite{
          sprite = spr, target = { x, y }, surface = surface,
          x_scale = 0.5, y_scale = 0.5,
          tint = { r = 1, g = 1, b = 1, a = 0.8 }, players = { player },
        }
      else
        out[#out + 1] = rendering.draw_circle{
          color = { r = 0.9, g = 0.8, b = 0.2, a = 0.7 }, filled = true, radius = 0.35,
          target = { x, y }, surface = surface, players = { player },
        }
      end
    end
  end

  out[#out + 1] = rendering.draw_rectangle{
    color = nblocked > 0 and { r = 1, g = 0.5, b = 0.1, a = 1 } or { r = 0.3, g = 1, b = 0.3, a = 1 },
    width = 2,
    left_top = { dest.x + src.minx - 0.5, dest.y + src.miny - 0.5 },
    right_bottom = { dest.x + src.maxx + 0.5, dest.y + src.maxy + 0.5 },
    surface = surface, players = { player },
  }
  out[#out + 1] = rendering.draw_line{
    color = { r = 1, g = 1, b = 1, a = 0.6 }, width = 2, dash_length = 0.5, gap_length = 0.5,
    from = { src.ax, src.ay }, to = { dest.x, dest.y },
    surface = surface, players = { player },
  }
  out[#out + 1] = rendering.draw_text{
    text = { "ore-mover.preview-label", #src.records - nblocked, nblocked,
             string.format("%.0f", dist), string.format("%.0f", eff * 100) },
    target = { dest.x, dest.y + src.miny - 2.5 },
    surface = surface, players = { player },
    color = { r = 1, g = 1, b = 1 }, scale = 1.2, alignment = "center",
  }
end

---------------------------------------------------------------------------
-- performing the move
---------------------------------------------------------------------------

local function place(surface, name, x, y, amount, initial)
  local existing = surface.find_entities_filtered{
    position = { x, y }, radius = 0.25, type = "resource", limit = 1,
  }[1]
  if existing then
    if existing.name ~= name then return false end
    existing.amount = existing.amount + amount
    return true
  end
  if not surface.can_place_entity{ name = name, position = { x, y } } then return false end
  local ent = surface.create_entity{
    name = name, position = { x, y }, amount = amount, initial_amount = initial,
  }
  return ent ~= nil
end

local function confirm(player)
  local d = pdata(player.index)
  local src, dest = d.source, d.dest
  if not (src and dest) then
    player.print({ "ore-mover.no-source" })
    return
  end
  local surface = game.get_surface(src.surface_index)
  if not surface then reset(d); return end

  local dist = math.sqrt((dest.x - src.ax) ^ 2 + (dest.y - src.ay) ^ 2)
  local eff = efficiency(dist)

  -- phase 1: lift everything off the map
  local lifted = {}
  for _, r in ipairs(src.records) do
    local e = r.entity
    if e.valid then
      lifted[#lifted + 1] = {
        name = r.name, ox = r.ox, oy = r.oy,
        x = e.position.x, y = e.position.y,
        amount = e.amount, initial = e.initial_amount,
      }
      e.destroy()
    end
  end

  -- phase 2: put it down at the destination; put back whatever does not fit
  local moved, blocked, lost = 0, 0, 0
  for _, r in ipairs(lifted) do
    local amount = math.max(1, math.floor(r.amount * eff + 0.5))
    local initial = r.initial and math.max(1, math.floor(r.initial * eff + 0.5)) or nil
    if place(surface, r.name, dest.x + r.ox, dest.y + r.oy, amount, initial) then
      moved = moved + 1
    else
      blocked = blocked + 1
      if not place(surface, r.name, r.x, r.y, r.amount, r.initial) then
        lost = lost + 1
      end
    end
  end

  reset(d)
  player.print({ "ore-mover.moved", moved, string.format("%.1f", eff * 100), blocked, lost })
end

script.on_event(defines.events.on_player_alt_selected_area, function(e)
  if e.item ~= PLANNER then return end
  local player = game.get_player(e.player_index)
  local d = pdata(e.player_index)
  if not d.source then
    player.print({ "ore-mover.no-source" })
    return
  end
  if e.surface.index ~= d.source.surface_index then
    player.print({ "ore-mover.wrong-surface" })
    return
  end
  local x = tile_center((e.area.left_top.x + e.area.right_bottom.x) / 2)
  local y = tile_center((e.area.left_top.y + e.area.right_bottom.y) / 2)
  if d.dest and d.dest.x == x and d.dest.y == y then
    confirm(player) -- same tile twice = confirm
    return
  end
  d.dest = { x = x, y = y }
  draw_preview(player, d)
end)

script.on_event("ore-mover-confirm", function(e)
  local player = game.get_player(e.player_index)
  local stack = player.cursor_stack
  if stack and stack.valid_for_read and stack.name == PLANNER then confirm(player) end
end)

---------------------------------------------------------------------------
-- giving the planner / lifecycle
---------------------------------------------------------------------------

local function give_planner(player)
  if not planner_available(player) then
    player.print({ "ore-mover.not-available" })
    return
  end
  player.clear_cursor()
  local stack = player.cursor_stack
  if stack then stack.set_stack{ name = PLANNER, count = 1 } end
end

script.on_event("ore-mover-give", function(e)
  give_planner(game.get_player(e.player_index))
end)

script.on_event(defines.events.on_lua_shortcut, function(e)
  if e.prototype_name == "ore-mover-planner" then
    give_planner(game.get_player(e.player_index))
  end
end)

-- Dropping the planner cancels any pending move.
script.on_event(defines.events.on_player_cursor_stack_changed, function(e)
  local d = storage.players and storage.players[e.player_index]
  if not d or not d.source then return end
  local stack = game.get_player(e.player_index).cursor_stack
  if not (stack and stack.valid_for_read and stack.name == PLANNER) then reset(d) end
end)

script.on_event(defines.events.on_player_removed, function(e)
  local d = storage.players and storage.players[e.player_index]
  if d then reset(d); storage.players[e.player_index] = nil end
end)

local function refresh_shortcuts()
  for _, player in pairs(game.players) do
    player.set_shortcut_available(PLANNER, planner_available(player))
  end
end

script.on_event(defines.events.on_research_finished, refresh_shortcuts)
script.on_event(defines.events.on_player_created, refresh_shortcuts)
script.on_event(defines.events.on_technology_effects_reset, refresh_shortcuts)
script.on_event(defines.events.on_runtime_mod_setting_changed, refresh_shortcuts)

script.on_init(function()
  storage.players = {}
  refresh_shortcuts()
end)
script.on_configuration_changed(function()
  storage.players = storage.players or {}
  refresh_shortcuts()
end)
