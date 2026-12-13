--[[ =====================================================================
  MOBILIS IN MOBILI - Tabletop Simulator table (Global script)
  Gallinello Games · game design Giovanni Colombi

  A plain table: players move the pieces. The script only helps with:
    - REDISTRIBUTE on each Nautilus chamber name: the blue Sailor Cubes of
      that chamber are sown clockwise, one per chamber, until they run out
      (INNOVATE > ATTACK > REVOLUTION > EXPLORE > NAVIGATE > INNOVATE ...).
      Red Uprising Cubes and Light Bulbs never move.
    - SETUP buttons (top right): shuffle the Memory cards, deal the three
      Rivers of Memory (5 face up each), put a face-down stack on each
      Maelstrom (7 / 8 / 9 cards for 1-2 / 3 / 4 players) and place the
      starting pieces.
    - RIVER > buttons on the left of each river: the cards of that river
      slide left to close the gaps and new cards come in from its stack.
======================================================================== ]]

-- ------------------------------------------------------------------ objects
local NAUT_GUID  = "48c49d"   -- Nautilus board
local EQ_GUID    = "ac4cd7"   -- Equilibrium board
local SEA_GUID   = "b0a003"   -- Rivers of Memory mat
local CHAR_GUIDS = { "ef7dd4", "c241e3", "dbb1c6", "487a30" }
local MIND_GUID, NAUTILUS_GUID, NEMESIS_GUID = "491ac0", "76823a", "792bbe"
local MEMORY_DECK_GUID = "8dc8dd"

local SURF = 1.44
-- board sizes on the table (the script fits the boards to these at load)
local FIT = {
  [NAUT_GUID] = { w = 28, h = 28 * 1158 / 1512, x = -26.2, z = 20.4, top = SURF + 0.1 },
  [EQ_GUID]   = { w = 21, h = 21 * 894 / 896,  x = -26.2, z = -1.6, top = SURF + 0.1 },
  [SEA_GUID]  = { w = 42, h = 22,              x = 9.4,   z = 4.6,  top = SURF + 0.04 },
  ef7dd4 = { w = 6.4, h = 9.6, x = -42.0, z = -25, top = SURF + 0.1 },
  c241e3 = { w = 6.4, h = 9.6, x = -13.7, z = -25, top = SURF + 0.1 },
  dbb1c6 = { w = 6.4, h = 9.6, x = 13.8,  z = -25, top = SURF + 0.1 },
  ["487a30"] = { w = 6.4, h = 9.6, x = 42.7, z = -25, top = SURF + 0.1 },
}

-- Nautilus board art (fractions of the image, top-left = 0,0)
local CHAMBERS = {   -- clockwise order
  { name = "INNOVATE",   c = { 0.3474, 0.2349 }, label = { 0.250, 0.130 } },
  { name = "ATTACK",     c = { 0.6521, 0.2327 }, label = { 0.752, 0.130 } },
  { name = "REVOLUTION", c = { 0.7915, 0.7594 }, label = { 0.893, 0.870 } },
  { name = "EXPLORE",    c = { 0.4994, 0.8097 }, label = { 0.637, 0.872 } },
  { name = "NAVIGATE",   c = { 0.2036, 0.7586 }, label = { 0.104, 0.870 } },
}
local CHAMBER_R = 0.072                 -- circle radius, fraction of the board width
local CHEST_POS = { 0.115, 0.145 }      -- Treasure Chest (gem)
local GRAVE_POS = { 0.865, 0.200 }      -- Abyssal Graveyard
local EQ_CENTER = { 0.4955, 0.4318 }

local CUBE_NAME = "Sailor Cubes"
local STEP = 0.35
local SLOTS = {  -- places inside a circle (fractions of its radius); the centre stays free
  { 0.45, 0.45 }, { -0.45, 0.45 }, { 0.45, -0.45 }, { -0.45, -0.45 },
  { 0, 0.62 }, { 0, -0.62 }, { 0.62, 0 }, { -0.62, 0 },
}

-- Rivers of Memory and Warship routes (table units)
local ROUTE_Z = { N = 8.35, S = 0.8 }
local function shipX(s) return -0.24 + 5.92 * s end

-- token images (part of the Steam URL)
local IMG = { bulb = "5892161F", treasure = "B86DB518", warship = "warship_front" }   -- Warship: front ship, back Wreck

local GEO = {}
local memorySet = {}
local busy, setupBusy = false, false

-- ------------------------------------------------------------------ geometry
local function boardPoint(guid, fx, fy)
  local g = GEO[guid]
  return { x = g.cx + (fx - 0.5) * g.w, z = g.cz - (fy - 0.5) * g.h, y = g.top }
end
local function chamberCenter(i) local c = CHAMBERS[i].c; return boardPoint(NAUT_GUID, c[1], c[2]) end
local function chamberR() return CHAMBER_R * GEO[NAUT_GUID].w end

local function addButton(host, world, label, fn, o)
  o = o or {}
  local lp = host.positionToLocal(Vector(world.x, world.y + 0.3, world.z))
  lp.x = -lp.x   -- TTS mirrors the X axis of button positions
  local s = host.getScale()
  host.createButton({
    click_function = fn, function_owner = Global, label = label, tooltip = o.tip or "",
    position = lp, rotation = { 0, 0, 0 }, scale = { 1 / s.x, 1 / s.y, 1 / s.z },
    width = o.w or 2400, height = o.h or 600, font_size = o.fs or 330,
    color = o.color or { 0.11, 0.16, 0.23, 0.95 }, hover_color = { 0.20, 0.30, 0.42, 1 },
    press_color = { 0.45, 0.10, 0.10, 1 }, font_color = o.fc or { 0.93, 0.85, 0.55 },
  })
end

-- ------------------------------------------------------------------ load
function onLoad(saved)
  local data = (saved and saved ~= "") and JSON.decode(saved) or nil
  if data and data.memory then
    for _, g in ipairs(data.memory) do memorySet[g] = true end
  else
    local deck = getObjectFromGUID(MEMORY_DECK_GUID)
    if deck and deck.type == "Deck" then
      for _, c in ipairs(deck.getObjects()) do memorySet[c.guid] = true end
    end
  end
  UI.setXml(SETUP_XML)
  fitBoards(makeButtons)
  Wait.time(function()
    floatNautilus()
    for _, o in ipairs(getObjects()) do if o.type == "Card" or o.type == "Deck" then o.sticky = false end end
  end, 1)
end

function onSave()
  local list = {}
  for g in pairs(memorySet) do table.insert(list, g) end
  return JSON.encode({ memory = list })
end

-- boards keep their art proportions and lie flat on the table
function fitBoards(done)
  local objs = {}
  for g in pairs(FIT) do objs[g] = getObjectFromGUID(g) end
  local function finish()
    for g, f in pairs(FIT) do
      local o = objs[g]
      if o then
        local b = o.getBounds()
        o.setPosition({ f.x, f.top - b.size.y / 2, f.z })
        GEO[g] = { cx = f.x, cz = f.z, w = b.size.x, h = b.size.z, top = f.top }
      else
        GEO[g] = { cx = f.x, cz = f.z, w = f.w, h = f.h, top = f.top }
      end
    end
    if done then done() end
  end
  Wait.condition(function()
    for g, f in pairs(FIT) do
      local o = objs[g]
      if o then
        o.setLock(true); o.setRotation({ 0, 180, 0 })
        local b, s = o.getBounds(), o.getScale()
        if b.size.x > 0.1 and b.size.z > 0.1 then
          local nx, nz = s.x * f.w / b.size.x, s.z * f.h / b.size.z
          if math.abs(nx - s.x) / s.x > 0.01 or math.abs(nz - s.z) / s.z > 0.01 then o.setScale({ nx, s.y, nz }) end
        end
      end
    end
    Wait.frames(finish, 3)
  end, function()
    for _, o in pairs(objs) do if o and o.loading_custom then return false end end
    return true
  end, 20, finish)
end

function makeButtons()
  local nb, sb = getObjectFromGUID(NAUT_GUID), getObjectFromGUID(SEA_GUID)
  if nb then
    nb.clearButtons()
    for i, ch in ipairs(CHAMBERS) do
      local fn = "mancalaSow_" .. i
      _G[fn] = function(_, color) sow(i, color) end
      addButton(nb, boardPoint(NAUT_GUID, ch.label[1], ch.label[2]), "REDISTRIBUTE", fn,
        { tip = ch.name .. ": sow the Sailor Cubes clockwise", w = 2300, h = 520, fs = 260 })
    end
  end
  if sb then
    sb.clearButtons()
    local grid = slots()
    for r = 1, 3 do
      local fn = "riverFlow_" .. r
      _G[fn] = function(_, color) riverFlow(r, color) end
      local p = grid[(r - 1) * 5 + 1]
      addButton(sb, { x = -8.6, z = p.z + 1.9, y = GEO[SEA_GUID].top }, "RIVER >", fn,
        { tip = "Slide the cards of this River left and fill it from its stack", w = 2100, h = 700, fs = 330 })
    end
  end
end

-- ------------------------------------------------------------------ mancala
local function cubesIn(i)
  local c, r, found = chamberCenter(i), chamberR() + 0.4, {}
  for _, o in ipairs(getObjects()) do
    if o.getName() == CUBE_NAME and not o.held_by_color then
      local p = o.getPosition()
      local dx, dz = p.x - c.x, p.z - c.z
      if dx * dx + dz * dz <= r * r then table.insert(found, o) end
    end
  end
  return found
end
local function slotPos(i, n)
  local c, r = chamberCenter(i), chamberR()
  local sl = SLOTS[(n % #SLOTS) + 1]; local layer = math.floor(n / #SLOTS)
  return { c.x + sl[1] * r, c.y + 0.6 + layer * 0.7, c.z + sl[2] * r }
end

function sow(i, color)
  if busy then return end
  local cubes = cubesIn(i)
  local name = CHAMBERS[i].name
  if #cubes == 0 then
    broadcastToColor(name .. ": no Sailor Cubes to redistribute.", color, { 1, 0.6, 0.4 })
    return
  end
  busy = true
  local fill = {}
  for k = 1, #CHAMBERS do fill[k] = #cubesIn(k) end
  fill[i] = 0
  local path = {}
  for k, cube in ipairs(cubes) do
    local dest = ((i - 1 + k) % #CHAMBERS) + 1
    local target = slotPos(dest, fill[dest])
    fill[dest] = fill[dest] + 1
    table.insert(path, CHAMBERS[dest].name)
    Wait.time(function()
      cube.setPositionSmooth(target, false, false)
      cube.setRotationSmooth({ 0, 180, 0 }, false, false)
    end, (k - 1) * STEP)
  end
  Wait.time(function() busy = false end, #cubes * STEP + 0.8)
  broadcastToAll(name .. " redistributes " .. #cubes .. " Sailor Cube(s): " .. table.concat(path, " > "), { 0.6, 0.8, 1 })
end

-- ------------------------------------------------------------------ setup
local STACK_SIZE = { [1] = 7, [2] = 7, [3] = 8, [4] = 9 }
local DECK_HOME  = { x = 32.6, z = 4.6 }
local FACE_UP, FACE_DOWN = { 0, 180, 0 }, { 0, 180, 180 }
local GRID_FALLBACK = {
  { -3.16, 12.06 }, { 2.63, 12.08 }, { 8.61, 12.10 }, { 14.47, 12.04 }, { 20.24, 12.13 },
  { -3.09,  4.51 }, { 2.63,  4.60 }, { 8.63,  4.64 }, { 14.53,  4.68 }, { 20.30,  4.68 },
  { -3.28, -2.87 }, { 2.56, -2.90 }, { 8.65, -2.93 }, { 14.49, -3.01 }, { 20.54, -3.09 },
}
local MAEL_FALLBACK = { { 26.28, 12.25 }, { 26.38, 4.71 }, { 26.55, -3.10 } }

SETUP_XML = [[
<Panel id="mobilisSetup" width="180" height="176" rectAlignment="UpperRight" offsetXY="-12 -70"
       color="rgba(0.05,0.07,0.10,0.92)" outline="#c9a84c" outlineSize="1 1" allowDragging="true" returnToOriginalPositionWhenReleased="false">
  <VerticalLayout padding="8 8 6 8" spacing="5" childForceExpandHeight="true">
    <Text fontSize="13" fontStyle="Bold" color="#c9a84c">NEW GAME SETUP</Text>
    <Button onClick="setupSolo"  fontSize="13" fontStyle="Bold" textColor="#e0d5bc" colors="#1c2939|#2e4766|#6e1a1a|#1c2939">SETUP SOLO</Button>
    <Button onClick="setupTwo"   fontSize="13" fontStyle="Bold" textColor="#e0d5bc" colors="#1c2939|#2e4766|#6e1a1a|#1c2939">SETUP 2 PLAYERS</Button>
    <Button onClick="setupThree" fontSize="13" fontStyle="Bold" textColor="#e0d5bc" colors="#1c2939|#2e4766|#6e1a1a|#1c2939">SETUP 3 PLAYERS</Button>
    <Button onClick="setupFour"  fontSize="13" fontStyle="Bold" textColor="#e0d5bc" colors="#1c2939|#2e4766|#6e1a1a|#1c2939">SETUP 4 PLAYERS</Button>
  </VerticalLayout>
</Panel>
]]

function setupSolo(player)  startSetup(1, player) end
function setupTwo(player)   startSetup(2, player) end
function setupThree(player) startSetup(3, player) end
function setupFour(player)  startSetup(4, player) end

local function isMemoryObj(o)
  if o.type == "Card" and memorySet[o.guid] then return true end
  if o.type == "Deck" then
    for _, c in ipairs(o.getObjects()) do if memorySet[c.guid] then return true end end
  end
  return false
end
local function findMemory()
  local found = {}
  for _, o in ipairs(getObjects()) do if isMemoryObj(o) then table.insert(found, o) end end
  return found
end
local function memoryCount(objs)
  local n = 0
  for _, o in ipairs(objs) do n = n + (o.type == "Deck" and o.getQuantity() or 1) end
  return n
end

function slots()
  local grid, mael = {}, {}
  for _, sp in ipairs(Global.getSnapPoints() or {}) do
    local p = sp.position
    if p.z > -6 and p.z < 15 and p.x > -6 and p.x < 29 then
      if p.x > 24 then table.insert(mael, p) else table.insert(grid, p) end
    end
  end
  local byRow = function(a, b)
    if math.abs(a.z - b.z) > 1 then return a.z > b.z end
    return a.x < b.x
  end
  if #grid == 15 then table.sort(grid, byRow) else
    grid = {}
    for _, v in ipairs(GRID_FALLBACK) do table.insert(grid, { x = v[1], z = v[2] }) end
  end
  if #mael == 3 then table.sort(mael, byRow) else
    mael = {}
    for _, v in ipairs(MAEL_FALLBACK) do table.insert(mael, { x = v[1], z = v[2] }) end
  end
  return grid, mael
end

function startSetup(players, player)
  if setupBusy then return end
  local color = player and player.color or "White"
  local mem = findMemory()
  local total = memoryCount(mem)
  local per = STACK_SIZE[players]
  local need = 15 + 3 * per
  if total < need then
    broadcastToColor("Need " .. need .. " Memory cards, found only " .. total .. ".", color, { 1, 0.5, 0.4 })
    return
  end
  setupBusy = true
  broadcastToAll((players == 1 and "Solo setup" or ("Setup for " .. players .. " players")) .. ": shuffling the Memory cards...", { 0.79, 0.66, 0.30 })
  for i, o in ipairs(mem) do
    o.setLock(false)
    o.setRotation(FACE_DOWN)
    o.setPosition({ DECK_HOME.x, 2 + i * 0.4, DECK_HOME.z })
  end
  placePieces(players)
  Wait.time(function()
    local objs = findMemory()
    if #objs > 1 then group(objs) end
    Wait.time(function() dealSetup(players) end, 1.2)
  end, 0.6)
end

function dealSetup(players)
  local objs = findMemory()
  local deck = nil
  for _, o in ipairs(objs) do
    if o.type == "Deck" and (deck == nil or o.getQuantity() > deck.getQuantity()) then deck = o end
  end
  if deck == nil or #objs > 1 then
    broadcastToAll("Setup stopped: could not gather the Memory cards into one deck. Please try again.", { 1, 0.5, 0.4 })
    setupBusy = false
    return
  end
  deck.setRotation(FACE_DOWN)
  deck.setPosition({ DECK_HOME.x, 2, DECK_HOME.z })
  deck.randomize()
  local grid, mael = slots()
  local per = STACK_SIZE[players]
  local leftover = nil
  local function draw(pos, rot, smooth)
    if deck ~= nil then
      local c = deck.takeObject({ position = pos, rotation = rot, smooth = smooth })
      if deck.remainder then leftover = deck.remainder; deck = nil end
      return c
    elseif leftover ~= nil then
      local c = leftover
      leftover = nil
      c.setRotation(rot)
      if smooth then c.setPositionSmooth(pos, false, false) else c.setPosition(pos) end
      return c
    end
  end
  Wait.time(function()
    for i, p in ipairs(grid) do
      Wait.time(function() draw({ p.x, 2, p.z }, FACE_UP, true) end, (i - 1) * 0.08)
    end
    Wait.time(function()
      local stacks = {}
      for m, p in ipairs(mael) do
        stacks[m] = {}
        for k = 1, per do table.insert(stacks[m], draw({ p.x, 2.5 + k * 0.25, p.z }, FACE_DOWN, false)) end
      end
      Wait.time(function()
        for m, p in ipairs(mael) do
          local made = group(stacks[m])
          local d = made and made[1]
          if d then d.setRotation(FACE_DOWN); d.setPositionSmooth({ p.x, 2, p.z }, false, false) end
        end
        for _, o in ipairs(getObjects()) do if o.type == "Card" or o.type == "Deck" then o.sticky = false end end
        broadcastToAll("Ready: 15 face-up cards and three stacks of " .. per .. " on the Maelstroms.", { 0.6, 0.8, 1 })
        setupBusy = false
      end, 1.0)
    end, 15 * 0.08 + 0.8)
  end, 0.5)
end

-- starting pieces (same set-up as the rulebook / app)
local function imgOf(o)
  local ok, c = pcall(function() return o.getCustomObject() end)
  if ok and c and c.image then return c.image end
  return ""
end
local function supplyPos(kind, k)
  local G2 = { sailor = { -6.4, 4, 0.95 }, uprising = { -2.5, 3, 0.95 }, bulb = { 0.8, 4, 1.25 },
               treasure = { 6.2, 4, 1.35 }, warship = { 12.2, 3, 2.0 }, wreck = { 19.0, 3, 2.0 } }
  local g = G2[kind]; local col, row = k % g[2], math.floor(k / g[2])
  return { g[1] + col * g[3], SURF + 0.4, -9.8 - row * g[3] }
end
function placePieces(players)
  local solo = (players == 1)
  local groups = { sailor = {}, uprising = {}, bulb = {}, treasure = {}, warship = {} }
  for _, o in ipairs(getObjects()) do
    local n, im = o.getName(), imgOf(o)
    if n == "Sailor Cubes" then table.insert(groups.sailor, o)
    elseif n == "Uprising Cubes" then table.insert(groups.uprising, o)
    else
      for k, key in pairs(IMG) do if string.find(im, key, 1, true) then table.insert(groups[k], o) end end
    end
  end
  local function put(o, pos, delay)
    o.setLock(false)
    Wait.time(function() o.setPositionSmooth(pos, false, false); o.setRotationSmooth({ 0, 180, 0 }, false, false) end, delay or 0)
  end
  -- 2 Sailors per chamber, the rest in the supply
  for k, o in ipairs(groups.sailor) do
    if k <= 10 then local ch = ((k - 1) % 5) + 1; put(o, slotPos(ch, math.floor((k - 1) / 5)))
    else put(o, supplyPos("sailor", k - 11)) end
  end
  for k, o in ipairs(groups.uprising) do put(o, supplyPos("uprising", k - 1)) end
  for k, o in ipairs(groups.bulb) do put(o, supplyPos("bulb", k - 1)) end
  -- 1 Treasure in the Chest
  for k, o in ipairs(groups.treasure) do
    if k == 1 then local p = boardPoint(NAUT_GUID, CHEST_POS[1], CHEST_POS[2]); put(o, { p.x, p.y + 0.4, p.z })
    else put(o, supplyPos("treasure", k - 2)) end
  end
  -- Warships: 3 per route on the leftmost spaces (solo: 4 per route)
  local per = solo and 4 or 3
  local k2 = 0
  for k, o in ipairs(groups.warship) do
    if k <= 2 * per then
      local R = (k <= per) and "N" or "S"; local s = (k - 1) % per
      put(o, { shipX(s), GEO[SEA_GUID].top + 0.4, ROUTE_Z[R] }, k * 0.05)
    else put(o, supplyPos("warship", k2)); k2 = k2 + 1 end
  end
  -- Mind token in the centre, Nautilus on the first card of River II, Nemesis beside it (solo)
  local grid = slots()
  local mind = getObjectFromGUID(MIND_GUID)
  if mind then local c = boardPoint(EQ_GUID, EQ_CENTER[1], EQ_CENTER[2]); put(mind, { c.x, c.y + 0.4, c.z }) end
  local naut = getObjectFromGUID(NAUTILUS_GUID)
  if naut then
    Wait.time(function() naut.setPosition({ grid[6].x, NAUT_HOVER, grid[6].z }); floatNautilus(naut) end, 4.5)
  end
  local nem = getObjectFromGUID(NEMESIS_GUID)
  if nem then
    if solo then put(nem, { grid[6].x - 5.9, 2, grid[6].z })
    else put(nem, { 37.5, 2, -14.5 }) end
  end
end

-- ------------------------------------------------------------------ Nautilus on its own level
-- The Nautilus floats just above the cards (no gravity, strong drag): cards can slide and be
-- taken from under it, it never gets pushed away, and players pick it up and move it as usual.
NAUT_HOVER = SURF + 0.7
function floatNautilus(obj)
  obj = obj or getObjectFromGUID(NAUTILUS_GUID)
  if not obj then return end
  obj.setLock(false)
  obj.use_gravity = false
  obj.drag = 50
  obj.angular_drag = 50
  obj.setVelocity({ 0, 0, 0 })
  obj.setAngularVelocity({ 0, 0, 0 })
  local p = obj.getPosition()
  obj.setRotation({ 0, 180, 0 })
  obj.setPosition({ p.x, NAUT_HOVER, p.z })
end
function onObjectDrop(color, obj)
  if obj == nil or obj.getGUID() ~= NAUTILUS_GUID then return end
  Wait.frames(function() floatNautilus(obj) end, 1)
end

-- ------------------------------------------------------------------ river flow
function riverFlow(r, color)
  if busy or setupBusy then return end
  local grid, mael = slots()
  local rowZ = grid[(r - 1) * 5 + 1].z
  local cards = {}
  for _, o in ipairs(getObjects()) do
    if o.type == "Card" and memorySet[o.guid] and not o.is_face_down and not o.held_by_color then
      local p = o.getPosition()
      if math.abs(p.z - rowZ) < 3 and p.x > -7 and p.x < 23.5 then table.insert(cards, o) end
    end
  end
  table.sort(cards, function(a, b) return a.getPosition().x < b.getPosition().x end)
  busy = true
  for i, c in ipairs(cards) do
    if i <= 5 then
      local p = grid[(r - 1) * 5 + i]
      c.setRotationSmooth(FACE_UP, false, false)
      c.setPositionSmooth({ p.x, 2, p.z }, false, false)
    end
  end
  -- the stack of this River (face-down Memory cards near its Maelstrom)
  local m = mael[r]
  local stack = nil
  for _, o in ipairs(getObjects()) do
    if isMemoryObj(o) and (o.type == "Deck" or o.is_face_down) then
      local p = o.getPosition()
      if math.abs(p.x - m.x) < 2 and math.abs(p.z - m.z) < 2.5 then stack = o end
    end
  end
  local added = 0
  for i = #cards + 1, 5 do
    local p = grid[(r - 1) * 5 + i]
    if stack == nil then break end
    if stack.type == "Deck" then
      local rem
      stack.takeObject({ position = { p.x, 2.5, p.z }, rotation = FACE_UP, smooth = true })
      if stack.remainder then rem = stack.remainder end
      if rem then stack = rem end
    else
      stack.setRotationSmooth(FACE_UP, false, false)
      stack.setPositionSmooth({ p.x, 2.5, p.z }, false, false)
      stack = nil
    end
    added = added + 1
  end
  local names = { "I", "II", "III" }
  local msg = "River " .. names[r] .. ": cards slide left"
  if added > 0 then msg = msg .. ", " .. added .. " new card(s) from the stack" end
  if stack == nil and #cards + added < 5 then msg = msg .. ". The stack is empty: the Maelstrom emerges!" end
  broadcastToAll(msg .. ".", { 0.6, 0.8, 1 })
  Wait.time(function() busy = false end, 1.0)
end
