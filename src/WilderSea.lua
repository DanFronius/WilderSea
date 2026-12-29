-- WilderSea for Mudlet (Achaea) -- a live sea and wilderness map, with auto-walk.
-- Map by Khaseem: the world map, terrain and harbour data are from his nexWorld
-- (https://nexusunleashed.github.io/nexWorld4/), converted for Mudlet. Go and look at the real thing -- it plots courses too.
-- How it knows where you are: at sea, every time the game draws the overhead map this reads that ASCII window and finds
-- it on nexWorld's world map (1000 x 1584 cells, the same characters). In the wilderness your room number is your
-- position, so it's exact.
-- A "WilderSea" window shows the world around you in nexWorld's colours, you marked @, the sea / region you're in,
-- the prevailing wind band, your ship's status line and the three nearest harbours (distance, direction, fee, food).
--   seamap            on / off
--   seamap gag        the game's own map lines in the main window: hidden (default) / shown
--   seamap where      your position, with a link that opens nexWorld right there
--   seamap show       open the window now (it opens by itself at sea)
--   wildersea         this help (the README), also: seamap help
--   seamap reload     read the map files again
--   seamap autoconfig sends CONFIG MAPSHOW WILDERNESS on each login: on (default) / off
-- Wilderness, on foot or flying (your room number there IS your position, so it's exact):
--   walkto            a window of every way in from the wilderness, nearest first: click one to walk there
--   walkto <name>     walk to a place by (part of) its name        walkto <x> <y>   walk to those coordinates
--   walkstop          stop                                         walkspeed <s>    pause between steps (default 1)
--   walkfly on|off    on (default): fewest rooms. off: go round mountains, swamp, rivers... for walking on foot
-- Needs: Mudlet 4.10+. It turns the game's wilderness map on for you (CONFIG MAPSHOW WILDERNESS, on login).
WilderSea = WilderSea or {}
local S = WilderSea
local function winOk(name)
  if windowType then local ok, t = pcall(windowType, name); if ok then return t ~= nil and t ~= false end end
  local ok, c = pcall(getColumnCount, name)
  return ok and tonumber(c) ~= nil
end
S.DIR = getMudletHomeDir() .. "/WilderSea/"
S.WIN = "WilderSeaMap"
if S.on == nil then S.on = true end
if S.gag == nil then S.gag = true end
S.TOL = 3            -- cells of a window that may differ (other ships, a player marker)

-- ---------------------------------------------------------------------------------------------- data
local function readJson(name)
  local f = io.open(S.DIR .. name, "r")
  if not f then return nil end
  local t = f:read("*a"); f:close()
  local ok, v = pcall(yajl.to_value, t)
  return ok and v or nil
end
function S.load()
  S.loaded = false
  local okT, tiles = pcall(dofile, S.DIR .. "tiles.lua")
  if not okT or type(tiles) ~= "table" then S.err = "tiles.lua missing"; return false end
  S.tiles = tiles
  local map = {}
  S.isMapChar = { ["="] = true, ["@"] = true, ["?"] = true, [" "] = true }
  for i, t in ipairs(tiles) do map[string.char(47 + i)] = t.c; S.isMapChar[t.c] = true end
  local f = io.open(S.DIR .. "grid.txt", "r")
  if not f then S.err = "grid.txt missing"; return false end
  S.idx, S.ch = {}, {}
  for l in f:lines() do
    S.idx[#S.idx + 1] = l
    S.ch[#S.ch + 1] = (l:gsub(".", map))
  end
  f:close()
  S.H, S.W = #S.ch, #(S.ch[1] or "")
  S.places = readJson("places.json") or {}
  S.areas = readJson("areas.json")
  -- terrain of each tile ("fg.bg.char" -> terrain id), for the walking route
  S.terrainOf = {}
  local tj = readJson("terrain.json")
  for i, t in ipairs(tiles) do
    S.terrainOf[i] = (tj and tj.assign and tj.assign[t.fg .. "." .. t.bg .. "." .. t.c]) or "unclassified"
  end
  S.loaded = true
  return true
end

-- ---------------------------------------------------------------------------------------------- locating
function S.fit(win, x0, y0)
  local bad = 0
  for r, l in ipairs(win) do
    local row = S.ch[y0 + r]
    if not row then return 999 end
    for c = 1, #l do
      local ch = l:sub(c, c)
      if ch ~= "=" and ch ~= "@" then
        local gx = x0 + c
        local g = (gx >= 1) and row:sub(gx, gx) or ""
        if g ~= ch then
          bad = bad + 1
          if bad > S.TOL then return bad end
        end
      end
    end
  end
  return bad
end
function S.locate(win)
  if S.last then
    local best
    for d = 0, 4 do
      for dy = -d, d do
        for dx = -d, d do
          if math.max(math.abs(dx), math.abs(dy)) == d then
            local b = S.fit(win, S.last.x0 + dx, S.last.y0 + dy)
            if b <= S.TOL and (not best or b < best.b) then best = { x0 = S.last.x0 + dx, y0 = S.last.y0 + dy, b = b } end
          end
        end
      end
      if best and best.b == 0 then break end
    end
    if best then return best end
  end
  -- whole world: the most telling row, found as plain text in every world row, then the whole window checked
  local ar, seg, lead
  for r, l in ipairs(win) do
    if not l:find("[=@]") then
      local s, e = l:find("%S.*%S")
      if s and (not seg or (e - s) > #seg) then ar, seg, lead = r, l:sub(s, e), s - 1 end
    end
  end
  if not seg or #seg < 6 then return nil end
  local best
  for y = 1, S.H do
    local from = 1
    while true do
      local p = S.ch[y]:find(seg, from, true)
      if not p then break end
      local x0, y0 = p - 1 - lead, (y - 1) - (ar - 1)
      local b = S.fit(win, x0, y0)
      if b <= S.TOL and (not best or b < best.b) then best = { x0 = x0, y0 = y0, b = b } end
      from = p + 1
    end
  end
  return best
end

-- ---------------------------------------------------------------------------------------------- the panel
local ANSI = {
  [0] = "0,0,0", "170,0,0", "0,170,0", "170,85,0", "0,0,170", "170,0,170", "0,170,170", "170,170,170",
  "85,85,85", "255,85,85", "85,255,85", "255,255,85", "85,85,255", "255,85,255", "85,255,255", "255,255,255",
}
local DIRS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
local function bearing(dx, dy)
  if dx == 0 and dy == 0 then return "here" end
  local a = math.deg(math.atan2(dx, -dy)) % 360
  return DIRS[math.floor((a + 22.5) / 45) % 8 + 1]
end
function S.windAt(y)
  local wb = S.areas and S.areas.windBoundaries
  if type(wb) ~= "table" then return nil end
  table.sort(wb, function(a, b) return a.rows[1] < b.rows[1] end)
  local w = wb[1] and wb[1].north
  for _, b in ipairs(wb) do if y >= b.rows[2] then w = b.south end end
  return w
end
function S.placeName(x, y)
  local best, bd
  for _, l in ipairs((S.places and S.places.labels) or {}) do
    local cx, cy = l.at[1] + (l.size and l.size[1] or 0) / 2, l.at[2] + (l.size and l.size[2] or 0) / 2
    local d = (cx - x) ^ 2 + (cy - y) ^ 2
    if not bd or d < bd then best, bd = l.text, d end
  end
  return best
end
function S.render()
  if not (S.pos and winOk(S.WIN)) then return end
  local okc, cols = pcall(getColumnCount, S.WIN)
  local okr, rows = pcall(getRowCount, S.WIN)
  cols = (okc and tonumber(cols) and cols > 10) and cols - 1 or 60
  rows = (okr and tonumber(rows) and rows > 10) and rows or 30
  local mapRows = rows - 5
  local px, py = S.pos.x, S.pos.y
  local left, top = px - math.floor(cols / 2), py - math.floor(mapRows / 2)
  clearWindow(S.WIN)
  local wind = S.windAt(py)
  local age = getEpoch() - (S.pos.at or 0)
  cecho(S.WIN, string.format("<gold>%s<reset> <DimGrey>(%d, %d)%s%s<reset>\n", S.placeName(px, py) or "?", px, py,
    wind and ("  <cyan>wind from the " .. wind) or "",
    age > 30 and string.format("  <orange>last fix %d min ago -- it updates on the next move", math.floor(age / 60 + 0.5)) or ""))
  for r = 0, mapRows - 1 do
    local y = top + r
    local row = S.idx[y + 1]
    local parts, cur = {}, nil
    for c = 0, cols - 1 do
      local x = left + c
      local ch, tag
      if x == px and y == py then
        ch, tag = "@", "<255,255,0:170,0,0>"
      elseif S.routeSet and S.routeSet[y * 1000 + x] then
        ch, tag = "*", "<255,255,0:40,40,0>"
      elseif row and x >= 0 and x < S.W then
        local t = S.tiles[row:byte(x + 1) - 47]
        if t then ch, tag = t.c, "<" .. (ANSI[t.fg] or "170,170,170") .. ":" .. (ANSI[t.bg] or "0,0,0") .. ">"
        else ch, tag = " ", "<0,0,0:0,0,0>" end
      else
        ch, tag = " ", "<0,0,0:0,0,0>"
      end
      if tag ~= cur then parts[#parts + 1] = tag; cur = tag end
      parts[#parts + 1] = (ch == "<" and "(") or (ch == ">" and ")") or ch
    end
    decho(S.WIN, table.concat(parts) .. "<r>\n")
  end
  if S.status then cecho(S.WIN, "<DimGrey>" .. S.status:gsub("<", "("):gsub(">", ")") .. "<reset>\n") end
  -- the nearest harbours
  local hs = {}
  for _, h in ipairs((S.places and S.places.harbours) or {}) do
    local dx, dy = h.dock[1] - px, h.dock[2] - py
    hs[#hs + 1] = { h = h, d = math.floor(math.sqrt(dx * dx + dy * dy) + 0.5), b = bearing(dx, dy) }
  end
  table.sort(hs, function(a, b) return a.d < b.d end)
  local out = {}
  for i = 1, math.min(3, #hs) do
    local h = hs[i]
    out[#out + 1] = string.format("<white>%s<DimGrey> %d %s%s%s", h.h.name, h.d, h.b,
      (h.h.fee and h.h.fee > 0) and (" fee " .. h.h.fee) or "", h.h.food and " food" or "")
  end
  cecho(S.WIN, "<DimGrey>harbours: " .. table.concat(out, "<DimGrey>  |  ") .. "<reset>")
end
-- a smaller font in the panel so it holds a real piece of the sea (70+ columns), once per session
function S.fitFont()
  if S.fontSet or not winOk(S.WIN) then return end
  for size = 11, 7, -1 do
    pcall(setFontSize, S.WIN, size)
    local ok, c = pcall(getColumnCount, S.WIN)
    if ok and tonumber(c) and c >= 70 then break end
  end
  S.fontSet = true
end
-- the "WilderSea" window: a dockable Mudlet window (drag it, dock it, close it)
function S.ensureWin()
  if not S.box then
    S.box = Geyser.UserWindow:new({ name = S.WIN, titleText = "WilderSea  (map by Khaseem / nexWorld)", docked = true, dockPosition = "right",
      width = 640, height = 560 })
    pcall(setBackgroundColor, S.WIN, 0, 0, 0)
    S.fontSet = nil
  end
  return true
end
function S.showPanel(on)
  if on then
    S.ensureWin()
    S.box:show()
    S.shown = true
  else
    if S.box then S.box:hide() end
    S.shown = false
  end
end
function S.show()
  if not S.on then return end
  S.showPanel(true)
  pcall(S.fitFont)
  pcall(S.render)
end

-- ---------------------------------------------------------------------------------------------- reading the game's map
function S.process()
  local block = S.cap or {}
  S.cap = nil
  -- the last run of map-shaped lines
  local win, run = nil, {}
  for _, l in ipairs(block) do
    if S.isMapLine(l) then run[#run + 1] = l else if #run >= 5 then win = run end; run = {} end
  end
  if #run >= 5 then win = run end
  if not win then return end
  if not S.loaded and not S.load() then return end
  local fit = S.locate(win)
  if not fit then S.lost = (S.lost or 0) + 1; S.last = nil; return end
  -- the ship: the '=' / '@' nearest the middle of the window
  local mr, mc = math.ceil(#win / 2), 19
  local best, bd
  for r, l in ipairs(win) do
    local from = 1
    while true do
      local p = l:find("[=@]", from)
      if not p then break end
      local d = (r - mr) ^ 2 + (p - mc) ^ 2
      if not bd or d < bd then best, bd = { r = r, c = p }, d end
      from = p + 1
    end
  end
  best = best or { r = mr, c = mc }
  S.last = { x0 = fit.x0, y0 = fit.y0 }
  S.pos = { x = fit.x0 + best.c - 1, y = fit.y0 + best.r - 1, at = getEpoch() }
  raiseEvent("WilderSea position", S.pos.x, S.pos.y)
  S.show()
end
function S.isMapLine(l)
  if #l > 80 then return false end
  if not S.isMapChar then
    if not S.loaded and not S.load() then return false end
  end
  for i = 1, #l do if not S.isMapChar[l:sub(i, i)] then return false end end
  return true
end

for _, id in ipairs(S.handlers or {}) do pcall(killAnonymousEventHandler, id) end
S.handlers = {
  registerAnonymousEventHandler("gmcp.IRE.Display.Ohmap", function()
    if not S.on then return end
    local o = gmcp.IRE and gmcp.IRE.Display and gmcp.IRE.Display.Ohmap
    if o == "start" then S.cap = {} end
  end),
  -- back on land the window closes; on a ship (or in the wilderness) it stays
  registerAnonymousEventHandler("gmcp.Room.Info", function()
    local ri = gmcp.Room and gmcp.Room.Info or {}
    if ri.environment == "Vessel" or ri.num == -2 then tempTimer(0.05, function() if S.pos then S.show() end end)
    elseif S.shown and not ri.ohmap and not S.posFromNum(ri.num) then S.showPanel(false) end
  end),
}
for _, id in ipairs(S.trigs or {}) do pcall(killTrigger, id) end
S.trigs = {
  tempRegexTrigger("^", function()
    if not S.cap then return end
    if isPrompt and isPrompt() then S.process(); return end
    local l = line
    if #S.cap < 60 then S.cap[#S.cap + 1] = l end
    if S.gag and S.isMapLine(l) and #l > 0 then deleteLine() end
  end),
  -- the ship's status line: "= S--@h82,H65,W<-SE@8kts,C/S->W@11,III,[Rw]"
  -- (docked it reads "@h++,H++" -- not only numbers)
  tempRegexTrigger([[^= S\S*@h[^,]+,H[^,]+,W<-]], function()
    S.status = line
    local ri = gmcp.Room and gmcp.Room.Info or {}
    if S.pos and (ri.environment == "Vessel" or ri.num == -2) then S.show() end
  end),
}

-- ---------------------------------------------------------------------------------------------- on foot: the room number
-- 250 to a row (10076152 = chunk 10, 076, 152 -> 326, 652, the cell nexWorld calls Thraasi). No window matching needed.
function S.posFromNum(num)
  num = tonumber(num)
  if not num or num < 1000000 then return nil end
  local chunk, x, y = math.floor(num / 1000000), math.floor(num / 1000) % 1000, num % 1000
  return ((chunk - 1) % 4) * 250 + x, math.floor((chunk - 1) / 4) * 250 + y
end

-- ---------------------------------------------------------------------------------------------- walkto
--   walkto <x> <y>       walk (or fly) there        walkto <harbour>   to that harbour's dock     walkstop   stop
-- The route avoids water and the impassable cells (from nexWorld's terrain), and costs slow ground a little more.
-- One step at a time: the next goes when the game says you've arrived (the room number). A step the game won't take
-- -- the direction isn't among the room's exits, or nothing happens in 3 s -- marks that cell blocked and the route is
-- worked out again from where you are. It stops at the target, on walkstop, after 6 refusals, or if your health
-- drops under 70%.
S.BLOCK = { ["impassable"] = true, ["impassable-mountains"] = true, ["open-sea"] = true, ["corrupted-sea"] = true,
  ["roughs"] = true, ["chops"] = true, ["corrupted-chops"] = true, ["shoreline"] = true, ["corrupted-shoreline"] = true,
  ["freshwater"] = true }
S.SLOW = { ["mountains"] = 2, ["low-mountains"] = 2, ["swamp"] = 2, ["jungle"] = 2, ["dunes"] = 2, ["river"] = 3, ["polar"] = 2 }
S.learned = S.learned or {}           -- cells the game refused this session
local DIR8 = { { "n", 0, -1 }, { "ne", 1, -1 }, { "e", 1, 0 }, { "se", 1, 1 }, { "s", 0, 1 }, { "sw", -1, 1 }, { "w", -1, 0 }, { "nw", -1, -1 } }
function S.cost(x, y)
  if x < 0 or y < 0 or x >= S.W or y >= S.H then return nil end
  if S.learned[y * 1000 + x] then return nil end
  local i = S.idx[y + 1]:byte(x + 1) - 47
  local t = S.terrainOf and S.terrainOf[i] or "unclassified"
  if S.BLOCK[t] then return nil end
    -- is the fewest rooms. walkfly off brings the slow-ground costs back for walking on foot.
  if S.fly ~= false then return 1 end
  return S.SLOW[t] or 1
end
-- A* on the cell grid, 8 directions, a binary heap
function S.route(sx, sy, tx, ty)
  local key = function(x, y) return y * 1000 + x end
  local g, from, heap = { [key(sx, sy)] = 0 }, {}, {}
  local function h(x, y) return math.max(math.abs(tx - x), math.abs(ty - y)) end
  local function push(f, k)
    heap[#heap + 1] = { f, k }
    local i = #heap
    while i > 1 do
      local p = math.floor(i / 2)
      if heap[p][1] <= heap[i][1] then break end
      heap[p], heap[i] = heap[i], heap[p]; i = p
    end
  end
  local function pop()
    local top = heap[1]
    local last = table.remove(heap)
    if #heap > 0 then
      heap[1] = last
      local i = 1
      while true do
        local l, r, m = i * 2, i * 2 + 1, i
        if heap[l] and heap[l][1] < heap[m][1] then m = l end
        if heap[r] and heap[r][1] < heap[m][1] then m = r end
        if m == i then break end
        heap[m], heap[i] = heap[i], heap[m]; i = m
      end
    end
    return top
  end
  push(h(sx, sy), key(sx, sy))
  local goal, n = key(tx, ty), 0
  while #heap > 0 do
    local cur = pop()
    local k = cur[2]
    if k == goal then break end
    n = n + 1
    if n > 400000 then return nil, "too far / no way found" end
    local x, y = k % 1000, math.floor(k / 1000)
    local gk = g[k]
    for _, d in ipairs(DIR8) do
      local nx, ny = x + d[2], y + d[3]
      local c = S.cost(nx, ny)
      if c or (nx == tx and ny == ty) then
        local nk = key(nx, ny)
        local ng = gk + (c or 1)
        if not g[nk] or ng < g[nk] then
          g[nk], from[nk] = ng, { k, d[1] }
          push(ng + h(nx, ny), nk)
        end
      end
    end
  end
  if not from[goal] and goal ~= key(sx, sy) then return nil, "no way found" end
  local steps, k = {}, goal
  while from[k] do table.insert(steps, 1, { dir = from[k][2], k = k }); k = from[k][1] end
  return steps
end
S.walk = S.walk or nil
S.SPEED_FILE = getMudletHomeDir() .. "/WilderSea_walk_speed.lua"
do
  local t = {}
  if io.exists and io.exists(S.SPEED_FILE) and pcall(table.load, S.SPEED_FILE, t) and tonumber(t.delay) then S.walkDelay = tonumber(t.delay) end
  S.walkDelay = S.walkDelay or 1
end
function S.walkStop(why)
  if S.walk and S.walk.timer then pcall(killTimer, S.walk.timer) end
  S.walk, S.routeSet = nil, nil
  if why then cecho("\n<SteelBlue>[walk]<reset> " .. why) end
  if S.pos then pcall(S.render) end
end
function S.walkPlan()
  local w = S.walk
  local steps, err = S.route(S.pos.x, S.pos.y, w.tx, w.ty)
  if not steps then return S.walkStop("<red>" .. tostring(err)) end
  w.steps, w.i = steps, 1
  S.routeSet = {}
  for _, st in ipairs(steps) do S.routeSet[st.k] = true end
  return true
end
function S.walkNext()
  local w = S.walk
  if not w then return end
  if S.pos.x == w.tx and S.pos.y == w.ty then return S.walkStop("<green>arrived<reset> at " .. w.label) end
  local v = gmcp.Char and gmcp.Char.Vitals
  if v and tonumber(v.hp) and tonumber(v.maxhp) and tonumber(v.hp) < 0.7 * tonumber(v.maxhp) then
    return S.walkStop("<red>stopped: health under 70%")
  end
  local st = w.steps and w.steps[w.i]
  if not st then if not S.walkPlan() then return end st = w.steps[1] end
  -- the room's exits are the game's word on what this step can do
  local ex = gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.exits
  if type(ex) == "table" and next(ex) and not ex[st.dir] then
    S.learned[st.k] = true
    w.fails = w.fails + 1
    if w.fails > 6 then return S.walkStop("<red>stopped: the way keeps being blocked") end
    if not S.walkPlan() then return end
    return S.walkNext()
  end
  w.expect, w.sentAt = st.k, getEpoch()
  send(st.dir, false)
  if w.timer then pcall(killTimer, w.timer) end
  w.timer = tempTimer(3, function()
    if S.walk ~= w then return end
    -- no move: that cell is refused
    S.learned[w.expect] = true
    w.fails = w.fails + 1
    if w.fails > 6 then return S.walkStop("<red>stopped: the way keeps being blocked") end
    if S.walkPlan() then S.walkNext() end
  end)
end
function S.onMoved()
  local w = S.walk
  if not w then return end
  if w.timer then pcall(killTimer, w.timer); w.timer = nil end
  local here = S.pos.y * 1000 + S.pos.x
  if here == w.expect then
    w.i = w.i + 1
    w.fails = 0                             else
    if not S.walkPlan() then return end   -- somewhere else (a road bends, you were moved): plan again from here
  end
    local left = math.max(0, #w.steps - w.i + 1)
  if left > 0 then
    w.total = math.max(w.total or 0, left)
    cecho(string.format("\n<SteelBlue>[walk]<reset> <white>%d/%d<reset> rooms left to %s", left, w.total, w.label))
  end
  tempTimer(S.walkDelay or 1, function() if S.walk == w then S.walkNext() end end)
end
function S.walkTo(tx, ty, label)
  if not S.loaded and not S.load() then return cecho("\n<red>[walk] map data not loaded") end
  local num = gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num
  local x, y = S.posFromNum(num)
  if not x then return cecho("\n<SteelBlue>[walk]<reset> only in the wilderness (your room number isn't a wilderness one)") end
  S.pos = { x = x, y = y, at = getEpoch() }
  S.walkStop()
  S.walk = { tx = tx, ty = ty, label = label or (tx .. ", " .. ty), fails = 0 }
  if not S.walkPlan() then return end
  S.walk.total = #S.walk.steps
  cecho(string.format("\n<SteelBlue>[walk]<reset> to <white>%s<reset>: %d steps (walkstop to stop)", S.walk.label, #S.walk.steps))
  S.show()
  S.walkNext()
end

-- ---------------------------------------------------------------------------------------------- places to walk to
--   walkto           the list: every way in from the wilderness, nearest first. Click one to walk there.
--   walkto <name>    straight there by name (any part of the name), e.g. walkto rheodad
-- The ways in are the '?' cells of the wilderness map (the game draws an area's entrance as '?'). Their names:
--   1. the area, where nexWorld knows the entrance's room (27 of them; the area name is from your Mudlet map)
--   2. the area you actually walked into from that cell -- learned as you go, kept in WilderSea_walk_names.lua in your profile folder
--   3. otherwise "near <the closest place name on the map>"
-- '?' cells out on the water (ship-only ways in) aren't listed. Walking onto an entrance takes you into the area,
-- which ends the walk as "arrived".
S.NAMES_FILE = getMudletHomeDir() .. "/WilderSea_walk_names.lua"   -- outside the package folder, so an update keeps it
function S.loadNames()
  S.names = {}
  if io.exists and io.exists(S.NAMES_FILE) then pcall(table.load, S.NAMES_FILE, S.names) end
end
function S.saveNames() pcall(table.save, S.NAMES_FILE, S.names) end
function S.buildDest()
  if not S.loaded and not S.load() then return nil end
  if not S.names then S.loadNames() end
  local known = {}
  for _, e in ipairs((S.places and S.places.entrances) or {}) do
    local a = getRoomArea and getRoomArea(e.roomId)
    local an = a and getRoomAreaName and getRoomAreaName(a)
    if type(an) == "string" and an ~= "" then known[e.at[2] * 1000 + e.at[1]] = an end
  end
  local list = {}
  for y = 0, S.H - 1 do
    local row = S.ch[y + 1]
    local from = 1
    while true do
      local x = row:find("?", from, true)
      if not x then break end
      from = x + 1
      local cx = x - 1
      local t = S.tiles[S.idx[y + 1]:byte(x) - 47]
      if t and t.bg ~= 4 then             -- bg 4 = sea blue: a ship-only way in
        local k = y * 1000 + cx
        local name, src = S.names[k], "learned"
        if not name then name, src = known[k], "nexWorld" end
        if not name then name, src = "near " .. (S.placeName(cx, y) or "?"), "guess" end
        list[#list + 1] = { x = cx, y = y, k = k, name = name, src = src }
      end
    end
  end
  S.dest = list
  return list
end
function S.findDest(want)
  want = want:lower()
  local best
  for _, d in ipairs(S.buildDest() or {}) do
    if d.src ~= "guess" and d.name:lower():find(want, 1, true) then
      if not best or (S.pos and (d.x - S.pos.x) ^ 2 + (d.y - S.pos.y) ^ 2 < (best.x - S.pos.x) ^ 2 + (best.y - S.pos.y) ^ 2) then best = d end
    end
  end
  if best then return best end
  for _, d in ipairs(S.dest or {}) do if d.name:lower():find(want, 1, true) then return d end end
end
S.LISTWIN = "WilderSeaWalk"
function S.drawDest()
  local w = S.LISTWIN
  clearWindow(w)
  local num = gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num
  local px, py = S.posFromNum(num)
  if not px and S.pos then px, py = S.pos.x, S.pos.y end
  local list = S.buildDest() or {}
  for _, d in ipairs(list) do d.dist = px and math.max(math.abs(d.x - px), math.abs(d.y - py)) or 0 end
  table.sort(list, function(a, b) return a.dist < b.dist end)
  cecho(w, "<gold>WALK TO<reset> <grey>-- click a place to walk there (walkstop stops). Nearest first.\n")
  cecho(w, "<DimGrey>white = named from the map or learned by walking in, grey = a guess from the nearest map name\n\n")
  for _, d in ipairs(list) do
    echo(w, " ")
    fg(w, d.src == "guess" and "dim_grey" or "white")
    local text = string.format("%-44s", d.name:sub(1, 44))
    echoLink(w, text, function() S.walkTo(d.x, d.y, d.name) end,
      string.format("Walk to %s (%d, %d)", d.name, d.x, d.y), true)
    resetFormat(w)
    fg(w, "dim_grey")
    echo(w, string.format(" %4d  %-2s  %d,%d\n", d.dist, px and bearing(d.x - px, d.y - py) or "", d.x, d.y))
    resetFormat(w)
  end
end
function S.openDest()
  if not S.listWin then
    S.listWin = Geyser.UserWindow:new({ name = S.LISTWIN, titleText = "WilderSea: walk to", docked = false,
      x = "25%", y = "10%", width = "40%", height = "75%" })
    setBackgroundColor(S.LISTWIN, 10, 8, 12)
    pcall(setFontSize, S.LISTWIN, 10)
  end
  S.listWin:show()
  S.listOn = true
  S.drawDest()
end
function S.closeDest()
  if S.listWin then S.listWin:hide() end
  S.listOn = false
end
-- learn an entrance's name: the room you step into from a '?' cell (or step out of onto one)
function S.markerNear(x, y)
  for dy = -1, 1 do for dx = -1, 1 do
    local row = S.ch and S.ch[y + dy + 1]
    if row and row:sub(x + dx + 1, x + dx + 1) == "?" then return (y + dy) * 1000 + (x + dx) end
  end end
end
function S.learnName(x, y, area)
  if type(area) ~= "string" or area == "" or not S.loaded then return end
  local k = S.markerNear(x, y)
  if not k then return end
  if not S.names then S.loadNames() end
  if S.names[k] ~= area then
    S.names[k] = area
    S.saveNames()
    if S.listOn then pcall(S.drawDest) end
  end
end

for _, id in ipairs(S.footHandlers or {}) do pcall(killAnonymousEventHandler, id) end
S.footHandlers = {
  registerAnonymousEventHandler("gmcp.Room.Info", function()
    local ri = gmcp.Room.Info
    local x, y = S.posFromNum(ri.num)
    if not x then
      -- stepped off the wilderness: that entrance leads into this area
      if S.wasWild then pcall(S.learnName, S.wasWild.x, S.wasWild.y, ri.area) end
      S.wasWild = nil
      S.lastArea = ri.area
      if S.walk then
        local w = S.walk
        if w.expect == w.ty * 1000 + w.tx then S.walkStop("<green>arrived<reset> at " .. w.label .. " (" .. tostring(ri.area) .. ")")
        else S.walkStop("left the wilderness (" .. tostring(ri.area) .. ")") end
      end
      return
    end
    if not S.loaded then S.load() end
    -- came out of an area onto the wilderness: that area's entrance is here
    if not S.wasWild and S.lastArea then pcall(S.learnName, x, y, S.lastArea) end
    S.wasWild = { x = x, y = y }
    S.pos = { x = x, y = y, at = getEpoch() }
    S.last = nil
    if S.on then S.show() end
    S.onMoved()
  end),
}

-- ---------------------------------------------------------------------------------------------- game setting
-- The game only sends the wilderness map if CONFIG MAPSHOW includes it: set it on every login (and once now, when
-- the package is installed while you're logged in). seamap autoconfig turns this off / on.
S.CFG_FILE = getMudletHomeDir() .. "/WilderSea_settings.lua"
do
  local t = {}
  if io.exists and io.exists(S.CFG_FILE) then pcall(table.load, S.CFG_FILE, t) end
  if t.autoConfig ~= nil then S.autoConfig = t.autoConfig end
  if S.autoConfig == nil then S.autoConfig = true end
end
function S.sendConfig()
  if S.autoConfig then send("config mapshow wilderness", false) end
end
for _, id in ipairs(S.cfgHandlers or {}) do pcall(killAnonymousEventHandler, id) end
S.cfgHandlers = { registerAnonymousEventHandler("gmcp.Char.Name", function() tempTimer(2, S.sendConfig) end) }
if not S.cfgSent and gmcp and gmcp.Char and gmcp.Char.Name then S.cfgSent = true; tempTimer(1, S.sendConfig) end

for _, id in ipairs(S.aliases or {}) do pcall(killAlias, id) end
S.aliases = {
  tempAlias("^(?:wildersea|seamap help)$", function()
    local f = io.open(S.DIR .. "README.txt", "r")
    if not f then return cecho("\n<SteelBlue>[WilderSea]<reset> README.txt not found in " .. S.DIR) end
    local t = f:read("*a"); f:close()
    echo("\n" .. t .. "\n")
  end),
  tempAlias("^seamap$", function()
    S.on = not S.on
    cecho("\n<SteelBlue>[WilderSea]<reset> sea map " .. (S.on and "<green>ON" or "<red>OFF"))
    if not S.on then S.showPanel(false) end
  end),
  tempAlias("^seamap show$", function()
    if not S.loaded then S.load() end
    S.showPanel(true); pcall(S.fitFont); pcall(S.render)
  end),
  tempAlias("^walkto (\\d+)[ ,]+(\\d+)$", function() S.walkTo(tonumber(matches[2]), tonumber(matches[3])) end),
  tempAlias("^walkto$", function() if S.listOn then S.closeDest() else S.openDest() end end),
  tempAlias("^walkto ([A-Za-z].*)$", function()
    if not S.loaded and not S.load() then return end
    local d = S.findDest(matches[2])
    if d then return S.walkTo(d.x, d.y, d.name) end
    local want = matches[2]:lower()
    for _, h in ipairs((S.places and S.places.harbours) or {}) do
      if h.name:lower():find(want, 1, true) == 1 then return S.walkTo(h.dock[1], h.dock[2], h.name) end
    end
    cecho("\n<SteelBlue>[walk]<reset> nothing called " .. matches[2] .. " -- walkto by itself lists the places")
  end),
  tempAlias("^walkstop$", function() S.walkStop("stopped") end),
  tempAlias("^walkfly(?: (on|off))?$", function()
    if matches[2] then S.fly = (matches[2] == "on") end
    cecho("\n<SteelBlue>[walk]<reset> flying: " .. (S.fly ~= false and "<green>on<reset> (fewest rooms)" or "<yellow>off<reset> (goes round mountains, swamp, rivers...)"))
    if S.walk and S.pos and S.walkPlan() then S.walk.total = #S.walk.steps end
  end),
  tempAlias("^walkspeed(?: ([\\d.]+))?$", function()
    local v = tonumber(matches[2])
    if v then
      S.walkDelay = math.max(0.1, math.min(10, v))
      pcall(table.save, S.SPEED_FILE, { delay = S.walkDelay })
    end
    cecho(string.format("\n<SteelBlue>[walk]<reset> pause between steps: <white>%.1f s<reset> (walkspeed <seconds> to change)", S.walkDelay))
  end),
  tempAlias("^seamap autoconfig$", function()
    S.autoConfig = not S.autoConfig
    pcall(table.save, S.CFG_FILE, { autoConfig = S.autoConfig })
    cecho("\n<SteelBlue>[WilderSea]<reset> CONFIG MAPSHOW WILDERNESS on login: " .. (S.autoConfig and "<green>on" or "<red>off"))
  end),
  tempAlias("^seamap gag$", function()
    S.gag = not S.gag
    cecho("\n<SteelBlue>[WilderSea]<reset> the game's map lines in the main window: " .. (S.gag and "<green>hidden" or "<yellow>shown"))
  end),
  tempAlias("^seamap reload$", function()
    S.last = nil
    cecho("\n<SteelBlue>[WilderSea]<reset> sea map data " .. (S.load() and ("<green>loaded<reset> (" .. S.W .. " x " .. S.H .. ")") or ("<red>not loaded: " .. tostring(S.err))))
  end),
  tempAlias("^seamap where$", function()
    if not S.pos then return cecho("\n<SteelBlue>[WilderSea]<reset> no fix yet -- sail a step or LOOK at sea") end
    local url = string.format("https://nexusunleashed.github.io/nexWorld4/#/?x=%d&y=%d&z=20", S.pos.x, S.pos.y)
    cecho(string.format("\n<SteelBlue>[WilderSea]<reset> you're at <white>%d, %d<reset> (%s) ", S.pos.x, S.pos.y, S.placeName(S.pos.x, S.pos.y) or "?"))
    cechoLink("<cyan>[open nexWorld here]", function() openUrl(url) end, url, true)
    echo("\n")
  end),
}
