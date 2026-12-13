-- Ore Mover
--  * select  (drag)         : source = every resource inside the rectangle
--  * alt     (shift+click)  : source = the whole patch under the cursor
--  Once a source is chosen the cursor turns into a blueprint of the ore, so the
--  game previews exactly where it lands; placing the blueprint moves the ore.

local PLANNER = "ore-mover-planner"
local MAX_PREVIEW_SPRITES = 2500
local MAX_BLUEPRINT_ENTITIES = 3000
local MAX_UNDO = 10 -- moves remembered per player

local start_preview -- defined below; used by set_source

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

-- Drills only scan for ore when built or when their target runs out, so ore created under
-- an idle drill is never noticed ("no minable resources"). Hand the drill the new ore.
local function wake_drills(surface, ore)
  local p = ore.position
  for _, drill in pairs(surface.find_entities_filtered{
    position = p, radius = 10, type = "mining-drill",
  }) do
    local r = drill.prototype.mining_drill_radius
    if r and math.abs(drill.position.x - p.x) <= r and math.abs(drill.position.y - p.y) <= r then
      local target = drill.mining_target
      if not (target and target.valid) then
        pcall(function() drill.mining_target = ore end)
      end
    end
  end
end

-- Put one resource tile down. Same-name ore already there is merged into; anything else
-- (other ore, water, a cliff) refuses. Returns "merged" / "created" / false.
-- (create_entity alone would happily stack a second resource on the same tile.)
local function place(surface, name, x, y, amount, initial)
  local existing = surface.find_entities_filtered{
    position = { x, y }, radius = 0.25, type = "resource", limit = 1,
  }[1]
  if existing then
    if existing.name ~= name then return false end
    existing.amount = existing.amount + amount
    return "merged"
  end
  if not surface.can_place_entity{ name = name, position = { x, y } } then return false end
  if surface.count_entities_filtered{
    area = { { x - 0.5, y - 0.5 }, { x + 0.5, y + 0.5 } }, type = "cliff", limit = 1,
  } > 0 then return false end
  local ent = surface.create_entity{
    name = name, position = { x, y }, amount = amount, initial_amount = initial,
  }
  if not ent then return false end
  wake_drills(surface, ent)
  return "created"
end

-- While the destination preview is up the source ore is lifted off the map (otherwise
-- it would block its own preview). Cancelling puts it back exactly as it was.
local function restore_lifted(d)
  local src = d.source
  d.lifted = false
  local surface = src and game.get_surface(src.surface_index)
  if not surface then return end
  for _, r in ipairs(src.records) do
    if not r.gone then
      place(surface, r.name, r.x, r.y, r.amount, r.initial)
    end
  end
end

local function reset(d)
  if d.lifted then restore_lifted(d) end
  clear_preview(d)
  destroy_all(d.src_renders)
  d.src_renders = {}
  d.source = nil
  d.picked = nil
  d.previewing = false
end

local function tile_center(v) return math.floor(v) + 0.5 end

local function key(x, y) return math.floor(x) .. ":" .. math.floor(y) end

local function setting(name) return settings.global[name].value end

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

-- Records to draw when there are too many to show all of them: the exterior
-- rim of the shape (tiles with an empty 4-neighbour), thinned evenly if the
-- rim alone is still over `cap`. Holes inside a patch count as rim as well.
local function preview_subset(src, cap)
  local records = src.records
  if #records <= cap then return records end
  if not src.rim then
    local occupied = {}
    for _, r in ipairs(records) do occupied[key(r.ox, r.oy)] = true end
    local rim = {}
    for _, r in ipairs(records) do
      local x, y = r.ox, r.oy
      if not (occupied[key(x + 1, y)] and occupied[key(x - 1, y)]
          and occupied[key(x, y + 1)] and occupied[key(x, y - 1)]) then
        rim[#rim + 1] = r
      end
    end
    src.rim = rim
  end
  local rim = src.rim
  if #rim <= cap then return rim end
  local out, step = {}, #rim / cap
  for i = 0, cap - 1 do out[#out + 1] = rim[math.floor(i * step) + 1] end
  return out
end

local function highlight_source(player, d)
  destroy_all(d.src_renders)
  d.src_renders = {}
  local src = d.source
  local surface = game.get_surface(src.surface_index)
  for _, r in ipairs(preview_subset(src, MAX_PREVIEW_SPRITES)) do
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

-- Builds the source from `entities`. With `additive`, or when a Shift-selection is
-- still pending, they are added to what was already picked on this surface.
-- `start` = begin the destination preview now; otherwise keep collecting.
local function set_source(player, surface, entities, picked_patch, additive, start)
  local d = pdata(player.index)
  local prior = (d.picked and d.source and not d.previewing
                 and d.source.surface_index == surface.index) and d.picked or nil
  reset(d)

  local limit = setting("ore-mover-max-tiles")
  local list, seen = {}, {}
  local function ekey(e) return e.name .. ":" .. key(e.position.x, e.position.y) end
  local function add(e)
    if not (e.valid and e.type == "resource") then return end
    local k = ekey(e)
    if seen[k] then return end
    seen[k] = true
    list[#list + 1] = e
  end
  -- Shift-selecting only things that are already selected un-selects them.
  local unselect
  if additive and prior then
    local have = {}
    for _, e in pairs(prior) do if e.valid then have[ekey(e)] = true end end
    local n = 0
    unselect = {}
    for _, e in pairs(entities) do
      if e.valid and e.type == "resource" then
        n = n + 1
        if have[ekey(e)] then unselect[ekey(e)] = true else unselect = nil; break end
      end
    end
    if n == 0 then unselect = nil end
  end
  for _, e in pairs(prior or {}) do
    if not (unselect and e.valid and unselect[ekey(e)]) then add(e) end
  end
  if not unselect then
    for _, e in pairs(entities) do add(e) end
  end
  if #list == 0 then return end
  if #list > limit then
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
      x = e.position.x, y = e.position.y,
      ox = e.position.x - ax, oy = e.position.y - ay,
    }
  end
  d.source = src
  d.picked = list
  highlight_source(player, d)
  if start then start_preview(player, d) end
end

-- shift + click / drag: add everything selected to the pending source
script.on_event(defines.events.on_player_alt_selected_area, function(e)
  if e.item ~= PLANNER then return end
  local player = game.get_player(e.player_index)
  set_source(player, e.surface, e.entities, false, true, false)
end)

-- plain click / drag: the whole patch nearest the centre of the selection
script.on_event(defines.events.on_player_selected_area, function(e)
  if e.item ~= PLANNER then return end
  local player = game.get_player(e.player_index)
  local cx = (e.area.left_top.x + e.area.right_bottom.x) / 2
  local cy = (e.area.left_top.y + e.area.right_bottom.y) / 2

  -- A click inside the bounding box of a pending Shift-selection takes that selection
  -- as it is, instead of picking up whatever patch lies under the cursor.
  local d = pdata(e.player_index)
  local src = d.source
  if src and not d.previewing and src.surface_index == e.surface.index
     and cx >= src.ax + src.minx - 0.5 and cx <= src.ax + src.maxx + 0.5
     and cy >= src.ay + src.miny - 0.5 and cy <= src.ay + src.maxy + 0.5 then
    start_preview(player, d)
    return
  end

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
  if not seed then return end
  set_source(player, e.surface, flood_patch(e.surface, seed, setting("ore-mover-max-tiles") + 1), true, false, true)
end)

---------------------------------------------------------------------------
-- destination preview: a blueprint in the cursor
---------------------------------------------------------------------------

local function is_preview(stack)
  return stack and stack.valid_for_read and stack.is_blueprint and stack.label == "ore-mover"
end

local function give_planner(player)
  local d = pdata(player.index)
  d.switching = true
  player.clear_cursor()
  local stack = player.cursor_stack
  if stack then stack.set_stack{ name = PLANNER, count = 1 } end
  d.switching = false
end

function start_preview(player, d)
  local src = d.source
  local entities = {
    { entity_number = 1, name = "ore-mover-anchor-a", position = { 0.5, 0.5 } },
    { entity_number = 2, name = "ore-mover-anchor-b", position = { 1.5, 0.5 } },
    { entity_number = 3, name = "ore-mover-anchor-c", position = { 0.5, 1.5 } },
  }
  for _, r in ipairs(preview_subset(src, MAX_BLUEPRINT_ENTITIES)) do
    entities[#entities + 1] = {
      entity_number = #entities + 1,
      name = "ore-mover-ghost-" .. r.name,
      position = { 0.5 + r.ox, 0.5 + r.oy },
    }
  end
  d.switching = true
  player.clear_cursor()
  local stack = player.cursor_stack
  if stack then
    if not d.lifted then
      for _, r in ipairs(src.records) do
        local e = r.entity
        if e.valid then
          r.amount, r.initial = e.amount, e.initial_amount
          e.destroy()
        else
          r.gone = true
        end
      end
      d.lifted = true
    end
    stack.set_stack{ name = "blueprint" }
    stack.set_blueprint_entities(entities)
    stack.label = "ore-mover"
    player.cursor_stack_temporary = true
    d.previewing = true
  end
  d.switching = false
end

---------------------------------------------------------------------------
-- performing the move
---------------------------------------------------------------------------


-- `m` = { a = {x,y}, b = {x,y}, c = {x,y} }: where the three reference ghosts landed.
local function perform_move(player, d, m)
  local src = d.source
  local surface = game.get_surface(src.surface_index)
  if not surface then reset(d); return end

  local bx, by = m.b.x - m.a.x, m.b.y - m.a.y
  local cx, cy = m.c.x - m.a.x, m.c.y - m.a.y
  -- anchor ghost A sits on record offset (0,0); B / C give the rotated / flipped axes
  local dax, day = m.a.x, m.a.y
  local dist = math.sqrt((dax - src.ax) ^ 2 + (day - src.ay) ^ 2)
  local eff = efficiency(dist)

  -- the source was lifted off the map when the preview started (see start_preview)
  local lifted = {}
  for _, r in ipairs(src.records) do
    if not r.gone then lifted[#lifted + 1] = r end
  end

  -- Put it down at the destination. Tiles that cannot go there (a Shift-forced overlap
  -- with different ore, water, a cliff...) are discarded, not put back.
  -- Everything needed to reverse it is kept for undo (see undo_move).
  local record = { surface_index = surface.index, tiles = {} }
  for _, r in ipairs(lifted) do
    local amount = math.max(1, math.floor(r.amount * eff + 0.5))
    local initial = r.initial and math.max(1, math.floor(r.initial * eff + 0.5)) or nil
    local x = dax + r.ox * bx + r.oy * cx
    local y = day + r.ox * by + r.oy * cy
    record.tiles[#record.tiles + 1] = {
      name = r.name, sx = r.x, sy = r.y, samount = r.amount, sinitial = r.initial,
      dx = x, dy = y, dadded = amount, dplaced = place(surface, r.name, x, y, amount, initial),
    }
  end
  storage.undo = storage.undo or {}
  local history = storage.undo[player.index] or {}
  storage.undo[player.index] = history
  history[#history + 1] = record
  if #history > MAX_UNDO then table.remove(history, 1) end

  d.lifted = false -- consumed: do not restore it on reset
  reset(d)
end

-- Reverses the player's latest move: takes back what was added at the destination
-- (ore mined in the meantime is simply gone) and puts the source tiles back with their
-- original amounts, including the ones that had been discarded.
local function undo_move(player)
  local d = pdata(player.index)
  if d.source then -- a pending selection / preview is abandoned first
    d.switching = true
    if is_preview(player.cursor_stack) then player.clear_cursor() end
    reset(d)
    d.switching = false
  end
  local history = storage.undo and storage.undo[player.index]
  local record = history and table.remove(history)
  if not record then return end
  local surface = game.get_surface(record.surface_index)
  if not surface then return end
  for _, t in ipairs(record.tiles) do
    if t.dplaced then
      local e = surface.find_entities_filtered{
        position = { t.dx, t.dy }, radius = 0.25, type = "resource", name = t.name, limit = 1,
      }[1]
      if e then
        if e.amount > t.dadded then e.amount = e.amount - t.dadded else e.destroy() end
      end
    end
  end
  for _, t in ipairs(record.tiles) do
    place(surface, t.name, t.sx, t.sy, t.samount, t.sinitial)
  end
end

-- The ghosts only exist to read their positions; delete them right away.
script.on_event(defines.events.on_built_entity, function(e)
  local ghost = e.entity
  if not (ghost and ghost.valid) then return end
  local n = ghost.ghost_name and ghost.ghost_name:match("^ore%-mover%-anchor%-(%a)$")
  if n then
    local d = pdata(e.player_index)
    d.ghosts = d.ghosts or {}
    d.ghosts[n] = { x = ghost.position.x, y = ghost.position.y }
    d.ghost_surface = ghost.surface.index
    storage.builds = storage.builds or {}
    storage.builds[e.player_index] = true
    ghost.destroy()
  elseif ghost.ghost_name and ghost.ghost_name:find("^ore%-mover%-ghost%-") then
    ghost.destroy()
  end
end, { { filter = "ghost" } })

-- Next tick every ghost of that click has been created: do the move.
script.on_event(defines.events.on_tick, function()
  local builds = storage.builds
  if not builds or not next(builds) then return end
  storage.builds = {}
  for index in pairs(builds) do
    local player = game.get_player(index)
    local d = storage.players and storage.players[index]
    if player and d and d.source then
      local g = d.ghosts
      d.ghosts = nil
      if g and g.a and g.b and g.c then
        if d.ghost_surface == d.source.surface_index then
          d.previewing = false
          perform_move(player, d, g)
          give_planner(player)
        end
      end
    end
  end
end)

---------------------------------------------------------------------------
-- giving the planner / lifecycle
---------------------------------------------------------------------------

local function give_from_input(player)
  local d = pdata(player.index)
  local stack = player.cursor_stack
  -- holding the planner with a Shift-selection pending: Alt+M confirms it
  if d.source and not d.previewing and stack and stack.valid_for_read and stack.name == PLANNER then
    start_preview(player, d)
    return
  end
  give_planner(player)
end

script.on_event("ore-mover-undo", function(e)
  undo_move(game.get_player(e.player_index))
end)

script.on_event("ore-mover-give", function(e)
  give_from_input(game.get_player(e.player_index))
end)

script.on_event(defines.events.on_lua_shortcut, function(e)
  if e.prototype_name == "ore-mover-planner" then
    give_from_input(game.get_player(e.player_index))
  end
end)

-- Dropping both the planner and the preview blueprint cancels a pending move.
script.on_event(defines.events.on_player_cursor_stack_changed, function(e)
  local d = storage.players and storage.players[e.player_index]
  if not d or d.switching or not d.source then return end
  local stack = game.get_player(e.player_index).cursor_stack
  if stack and stack.valid_for_read and (stack.name == PLANNER or is_preview(stack)) then return end
  reset(d)
end)

script.on_event(defines.events.on_player_removed, function(e)
  local d = storage.players and storage.players[e.player_index]
  if storage.undo then storage.undo[e.player_index] = nil end
  if d then reset(d); storage.players[e.player_index] = nil end
end)

script.on_init(function()
  storage.players = {}
end)
script.on_configuration_changed(function()
  storage.players = storage.players or {}
end)
