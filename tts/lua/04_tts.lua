--[[ =====================================================================
  MOBILIS IN MOBILI - tavolo automatico per Tabletop Simulator
  Gallinello Games · game design Giovanni Colombi

  Le regole sono quelle dell'app (motore MIM, regolamento del 30 ottobre 2026
  + solitario di dicembre 2026). Il tavolo mostra lo stato: lo script sposta
  carte, cubi e segnalini. I giocatori agiscono con i pulsanti:
    - REDISTRIBUTE sulle camere del Nautilus  = azione Riposa (Rest)
    - pannello a destra: Navigate, Reclaim, Attack, Dichiara vittoria
    - pulsanti GO / frecce sulle carte, sulle navi e sull'Equilibrio
  Pezzi gestiti dallo script: GM Notes "mim:<tipo>:<n>".
======================================================================== ]]

local E = MIM
local CH = E.CH

-- ---------------------------------------------------------------- costanti
local SURF = 1.44                       -- piano del Flex Table
local G = {                             -- oggetti fissi del salvataggio
  naut = "b0a001", eq = "b0a002", sea = "b0a003",
  ARONNAX = "b0a011", NED = "b0a012", CONSEIL = "b0a013", EGO = "b0a014",
  nautcard = "b0a031", nemcard = "b0a032",
}
-- misure volute (unità del tavolo) per le plance: lo script le adatta al caricamento
local FIT = {
  naut = { w = 28, h = 28 * 1158 / 1512, x = -26.2, z = 20.4 },
  eq   = { w = 21, h = 21 * 894 / 896,  x = -26.2, z = -1.6 },
  sea  = { w = 42, h = 22,              x = 9.4,   z = 4.6 },
  ARONNAX = { w = 6.4, h = 9.6, x = 42.7,  z = -25 },
  NED     = { w = 6.4, h = 9.6, x = 13.8,  z = -25 },
  EGO     = { w = 6.4, h = 9.6, x = -13.7, z = -25 },
  CONSEIL = { w = 6.4, h = 9.6, x = -42.0, z = -25 },
}
-- geometria delle immagini, dall'app (frazioni dell'immagine)
local CHAMBER_POS = { INNOVATE = { 0.3474, 0.2349 }, ATTACK = { 0.6521, 0.2327 }, REVOLUTION = { 0.7915, 0.7594 }, EXPLORE = { 0.4994, 0.8097 }, NAVIGATE = { 0.2036, 0.7586 } }
local CHAMBER_R = 0.072                 -- raggio camera, frazione della larghezza
local CHEST_POS = { 0.115, 0.145 }       -- gemma (Scrigno)
local GRAVE_POS = { 0.865, 0.20 }        -- Abyssal Graveyard
local EQ_C, EQ_R = { 0.4955, 0.4318 }, { 0, 0.0804, 0.136, 0.192 }
local QANG = { NE = -45, SE = 45, SW = 135, NW = -135 }
-- mare delle memorie
local function colX(c) return -3.2 + 5.92 * c end
local ROWZ = { 12.1, 4.6, -3.0 }
local function rowZ(r) return ROWZ[r + 1] end
local ROUTEZ = { N = 8.35, S = 0.8 }
local function shipX(s) return -0.24 + 5.92 * s end
local DISCARD = { x = 32.6, z = 4.6 }
local AREA_X = { CONSEIL = -42.0, EGO = -13.7, NED = 13.8, ARONNAX = 42.7 }
local SUPPLY = {
  sailor = { x = -4.0, z = -11.6 }, uprising = { x = -1.2, z = -11.6 }, bulb = { x = 1.8, z = -11.6 },
  treasure = { x = 4.6, z = -11.6 }, warship = { x = 8.2, z = -11.6 }, wreck = { x = 12.0, z = -11.6 },
}
local POOLS = { sailor = 14, uprising = 6, bulb = 14, treasure = 14, warship = 12, wreck = 12 }
local POOL_ORDER = { "sailor", "uprising", "bulb", "treasure", "warship", "wreck" }
local FACE_UP, FACE_DOWN = { 0, 180, 0 }, { 0, 180, 180 }

-- ---------------------------------------------------------------- stato dell'interfaccia
UIS = { lang = "it", collapsed = false, setup = { mode = "multi", seats = { ARONNAX = "human", NED = "ai", CONSEIL = "off", EGO = "off" } },
        sel = nil, busy = false, strongAI = false, showLog = true }
local OBJ = {}          -- chiave -> oggetto
local ZONE = {}         -- chiave -> { zone, slot }
local GEO = {}          -- misure delle plance dopo l'adattamento
local lastLog = 0

local function ik(n) return tostring(math.floor(n + 0.5)) end
local function T(b) if type(b) ~= "table" then return tostring(b) end return b[UIS.lang] or b.en or b.it end
local function L(it, en, sv) return T({ it = it, en = en, sv = sv or en }) end
local CHN = function(c) return E.CH_N[c] end

-- ---------------------------------------------------------------- geometria
local function boardPoint(key, fx, fy)
  local g = GEO[key]
  return { x = g.cx + (fx - 0.5) * g.w, z = g.cz - (fy - 0.5) * g.h, y = g.top }
end
local function chamberCenter(c) local p = CHAMBER_POS[c]; return boardPoint("naut", p[1], p[2]) end
local function chamberR() return CHAMBER_R * GEO.naut.w end
local function mindPoint(ring, q)
  if ring == 0 or not q then return boardPoint("eq", EQ_C[1], EQ_C[2]) end
  local a = math.rad(QANG[q]); local r = EQ_R[ring + 1]
  -- r è una frazione della larghezza; in verticale la stessa distanza in unità del tavolo
  local c = boardPoint("eq", EQ_C[1], EQ_C[2]); local w = GEO.eq.w
  return { x = c.x + r * w * math.cos(a), z = c.z - r * w * math.sin(a), y = c.y }
end
local function seaTop() return GEO.sea and GEO.sea.top or SURF + 0.05 end
local function gridPos(r, c) return { x = colX(c), z = rowZ(r), y = seaTop() + 0.3 } end

-- ---------------------------------------------------------------- disposizione dello stato
-- restituisce: posti[chiave] = { pos=, rot= } per carte e pezzi singoli; zone dei pool
local SAILOR_SLOTS = { { 0.68, 0.68 }, { -0.68, 0.68 }, { 0.68, -0.68 }, { -0.68, -0.68 }, { 0, 0.98 }, { 0, -0.98 }, { 0.98, 0 }, { -0.98, 0 } }
local function zonePos(pool, zone, k)        -- k = 0-based nello slot
  if zone == "supply" then
    -- riserva distesa in griglia (i pezzi sono liberi: niente pile che cadono)
    local G2 = { sailor = { -6.4, 4, 0.95 }, uprising = { -2.5, 3, 0.95 }, bulb = { 0.8, 4, 1.25 }, treasure = { 6.2, 4, 1.35 }, warship = { 12.2, 3, 2.0 }, wreck = { 19.0, 3, 2.0 } }
    local g = G2[pool]; local col, row = k % g[2], math.floor(k / g[2])
    return { x = g[1] + col * g[3], z = -9.8 - row * g[3], y = SURF + 0.3 }
  elseif zone == "box" then
    return { x = 60 + k * 0.1, z = -60, y = -8 }
  elseif string.sub(zone, 1, 3) == "ch:" then
    local c = chamberCenter(string.sub(zone, 4)); local s = chamberR() / 1.73
    if pool == "sailor" then
      local sl = SAILOR_SLOTS[(k % 8) + 1]; local lay = math.floor(k / 8)
      return { x = c.x + sl[1] * s, z = c.z + sl[2] * s, y = c.y + 0.35 + lay * 0.62 }
    elseif pool == "bulb" then
      return { x = c.x - 0.3 * s + (k % 3) * 0.3 * s, z = c.z + 0.22 * s, y = c.y + 0.15 + math.floor(k / 3) * 0.15 }
    else -- uprising nella camera Attack
      return { x = c.x - 0.3 * s + (k % 3) * 0.3 * s, z = c.z - 0.3 * s, y = c.y + 0.35 + math.floor(k / 3) * 0.62 }
    end
  elseif zone == "chest" then
    local p = boardPoint("naut", CHEST_POS[1], CHEST_POS[2])
    return { x = p.x - 1.2 + (k % 4) * 0.8, z = p.z + 0.6 - math.floor(k / 4) % 3 * 0.8, y = p.y + 0.15 + math.floor(k / 12) * 0.15 }
  elseif zone == "grave" then
    local p = boardPoint("naut", GRAVE_POS[1], GRAVE_POS[2])
    return { x = p.x - 1.3 + (k % 3) * 1.3, z = p.z + 0.4 - math.floor(k / 3) % 2 * 1.3, y = p.y + 0.15 + math.floor(k / 6) * 0.15 }
  else -- rotte: N0..S3
    local R, s = string.sub(zone, 1, 1), tonumber(string.sub(zone, 2))
    return { x = shipX(s), z = ROUTEZ[R], y = seaTop() + 0.4 }
  end
end

local function poolZones(S)
  local Z = {}
  local function add(pool, zone, n) if n > 0 then table.insert(Z[pool], { zone = zone, n = n }) end end
  for _, p in ipairs(POOL_ORDER) do Z[p] = {} end
  local s = 0
  for _, c in ipairs(CH) do add("sailor", "ch:" .. c, S.ch[c].s); s = s + S.ch[c].s end
  add("sailor", "supply", POOLS.sailor - s)
  local b = 0
  for _, c in ipairs(CH) do add("bulb", "ch:" .. c, S.ch[c].b); b = b + S.ch[c].b end
  add("bulb", "supply", POOLS.bulb - b)
  add("uprising", "ch:ATTACK", S.ch.ATTACK.u); add("uprising", "supply", POOLS.uprising - S.ch.ATTACK.u)
  add("treasure", "chest", S.chest); add("treasure", "supply", POOLS.treasure - S.chest)
  local w = 0
  for _, R in ipairs({ "N", "S" }) do for i = 0, 3 do if S.routes[R][i + 1] == 1 then add("warship", R .. i, 1); w = w + 1 end end end
  add("warship", "supply", S.supply.warship); add("warship", "box", POOLS.warship - w - S.supply.warship)
  add("wreck", "grave", S.wrecks); add("wreck", "box", POOLS.wreck - S.wrecks)
  return Z
end

local function cardPlaces(S)
  local P = {}
  for r = 0, 2 do
    local row = S.rows[r + 1]
    for c = 0, #row.cards - 1 do
      local id = row.cards[c + 1]
      if id ~= false then local p = gridPos(r, c); P["card:" .. ik(id)] = { pos = p, rot = FACE_UP } end
    end
    local sp = gridPos(r, 5)
    for k, id in ipairs(row.stack) do P["card:" .. ik(id)] = { pos = { x = sp.x, z = sp.z, y = sp.y + 0.05 + k * 0.03 }, rot = FACE_DOWN } end
    if #row.stack > 0 then P["mael:" .. ik(r)] = { pos = { x = sp.x, z = sp.z, y = sp.y }, rot = FACE_UP }
    else P["mael:" .. ik(r)] = { pos = gridPos(r, #row.cards), rot = FACE_UP } end
  end
  for k, id in ipairs(S.discard or {}) do P["card:" .. ik(id)] = { pos = { x = DISCARD.x, z = DISCARD.z, y = SURF + 0.05 + k * 0.03 }, rot = FACE_DOWN } end
  local function area(list, ax)
    for k, id in ipairs(list) do
      local i = k - 1; local col = i % 6; local row = math.floor(i / 6) % 2; local lay = math.floor(i / 12)
      P["card:" .. ik(id)] = { pos = { x = ax + 5.0 + col * 3.1, z = -22.9 - row * 4.3, y = SURF + 0.05 + lay * 0.05 }, rot = FACE_UP, scale = 1.25 }
    end
  end
  if S.mode == "solo" then
    area(S.players[1].cards, AREA_X.EGO); area(S.nemLoot, AREA_X.NED)
  else
    for _, p in ipairs(S.players) do area(p.cards, AREA_X[p.char]) end
  end
  return P
end

local function piecePlaces(S)
  local P = {}
  local n = gridPos(S.naut.r, S.naut.c)
  P["naut:1"] = { pos = { x = n.x, z = n.z - 1.55, y = n.y + 0.25 }, rot = { 0, 180, 0 } }
  if S.nemesis then
    local m = gridPos(S.nemesis.r, S.nemesis.c)
    P["nemesis:1"] = { pos = { x = m.x + 0.9, z = m.z + 0.9, y = m.y + 0.3 }, rot = { 0, 0, 0 } }
  else
    P["nemesis:1"] = { pos = zonePos("x", "box", 0), rot = { 0, 0, 0 }, lock = true }
  end
  local mp = mindPoint(S.mind.ring, S.mind.q)
  P["mind:1"] = { pos = { x = mp.x, z = mp.z, y = mp.y + 0.15 }, rot = { 0, 180, 0 } }
  return P
end

-- ---------------------------------------------------------------- oggetti
local function keyOf(o) local g = o.getGMNotes(); if g and string.sub(g, 1, 4) == "mim:" then return string.sub(g, 5) end return nil end
local function rescan()
  OBJ = {}
  for _, o in ipairs(getObjects()) do local k = keyOf(o); if k then OBJ[k] = o end end
end

local function effText(f)
  local M = { ["+T"] = { "+ tesoro nello Scrigno", "+ Treasure to the Chest" }, ["-T"] = { "consuma un tesoro", "spend a Treasure" },
    ["-W"] = { "consuma un relitto", "consume a Wreck" }, ["+B"] = { "+ lampadina in una camera", "+ Light Bulb in a chamber" },
    ["+U"] = { "+ Uprising in Attack", "+ Uprising in Attack" }, ["+S"] = { "+ marinaio in una camera", "+ Sailor in a chamber" },
    ["-S"] = { "perdi un marinaio", "lose a Sailor" } }
  if M[f] then return M[f] end
  local d = string.sub(f, 3)
  return { "squilibrio " .. d, "imbalance " .. d }
end
local function cardDescription(cd)
  local it, en = {}, {}
  for _, f in ipairs(cd.fx) do local t = effText(f); it[#it + 1] = t[1]; en[#en + 1] = t[2] end
  if cd.ship then it[#it + 1] = "evoca una nave"; en[#en + 1] = "summon a Warship" end
  local fate = cd.fate == "K" and "  [⌘ Bowen]" or (cd.fate == "A" and "  [Ⓐ Anarchy]" or "")
  return cd.type .. " " .. cd.req .. fate .. "\n" .. table.concat(en, " · ") .. "\n" .. table.concat(it, " · ") ..
    "\n\n" .. (cd.fl_en or "") .. "\n\n" .. (cd.fl_it or "")
end

local function spawnKey(key, place)
  local kind, n = string.match(key, "^(%a+):(%d+)$")
  local data
  if kind == "card" then
    local id = tonumber(n)
    data = E.clone(MIM_TPL.card)
    local sheet = (id < 30) and "245" or "246"
    data.CardID = tonumber(sheet) * 100 + ((id < 30) and id or (id - 30))
    data.CustomDeck = { [sheet] = MIM_SHEETS[sheet] }
    local cd = E.card(id)
    data.Nickname = cd.title; data.Description = cardDescription(cd)
  elseif kind == "mael" then data = E.clone(MIM_TPL.mael)
  else data = E.clone(MIM_TPL[kind]) end
  data.GMNotes = "mim:" .. key
  data.Locked = (place and place.lock) and true or false
  local sc = place and place.scale
  if sc then data.Transform.scaleX = sc; data.Transform.scaleZ = sc end
  local pos = place and place.pos or { x = 0, y = 3, z = 0 }
  local o = spawnObjectData({ data = data, position = { pos.x, pos.y, pos.z }, rotation = place and place.rot or { 0, 180, 0 } })
  OBJ[key] = o
  return o
end

local function moveTo(o, place, delay)
  if not o then return end
  local f = function()
    if o == nil or (o.isDestroyed and o.isDestroyed()) then return end
    o.setLock(place.lock and true or false)
    o.setPositionSmooth({ place.pos.x, place.pos.y, place.pos.z }, false, false)
    o.setRotationSmooth(place.rot, false, false)
    local sc = place.scale or ((string.sub(keyOf(o) or "", 1, 5) == "card:") and 1.7 or nil)
    if sc then local s = o.getScale(); if math.abs(s.x - sc) > 0.01 then o.setScale({ sc, 1, sc }) end end
  end
  if delay and delay > 0 then Wait.time(f, delay) else f() end
end
local function samePlace(o, place)
  local p = o.getPosition()
  return math.abs(p.x - place.pos.x) < 0.05 and math.abs(p.z - place.pos.z) < 0.05 and math.abs(p.y - place.pos.y) < 0.3
end

-- assegnazione dei pezzi uguali (cubi, segnalini): chi è già nella zona giusta resta fermo
local function assignPool(pool, zones, sowPath)
  local want = {}; local order = {}
  for _, z in ipairs(zones) do want[z.zone] = z.n; order[#order + 1] = z.zone end
  local used = {}; local keep = {}; local free = {}
  for i = 1, POOLS[pool] do
    local k = pool .. ":" .. ik(i); local zs = ZONE[k]
    if zs and (want[zs.zone] or 0) > (used[zs.zone] or 0) then used[zs.zone] = (used[zs.zone] or 0) + 1; keep[k] = true
    else free[#free + 1] = k end
  end
  local moved = {}
  for _, z in ipairs(order) do
    while (used[z] or 0) < want[z] and #free > 0 do
      local k = table.remove(free, 1); ZONE[k] = { zone = z, slot = -1 }; used[z] = (used[z] or 0) + 1; moved[#moved + 1] = k
    end
  end
  -- numeri di posto: i pezzi fermi conservano il loro se ancora valido
  local taken = {}
  for i = 1, POOLS[pool] do
    local k = pool .. ":" .. ik(i); local zs = ZONE[k]
    if zs and keep[k] and zs.slot >= 0 and zs.slot < want[zs.zone] and not (taken[zs.zone] and taken[zs.zone][zs.slot]) then
      taken[zs.zone] = taken[zs.zone] or {}; taken[zs.zone][zs.slot] = true
    elseif zs then zs.slot = -1 end
  end
  local delays = {}
  if sowPath and pool == "sailor" then
    local pending = {}; for _, k in ipairs(moved) do pending[#pending + 1] = k end
    for i, ch in ipairs(sowPath) do
      for j, k in ipairs(pending) do if ZONE[k].zone == "ch:" .. ch then delays[k] = (i - 1) * 0.3; table.remove(pending, j); break end end
    end
  end
  for i = 1, POOLS[pool] do
    local k = pool .. ":" .. ik(i); local zs = ZONE[k]
    if zs and zs.slot < 0 then
      taken[zs.zone] = taken[zs.zone] or {}
      local s = 0; while taken[zs.zone][s] do s = s + 1 end
      taken[zs.zone][s] = true; zs.slot = s
    end
    if zs then
      local place = { pos = zonePos(pool, zs.zone, zs.slot), rot = { 0, 180, 0 }, lock = (zs.zone == "box") }
      local o = OBJ[k]
      if not o then spawnKey(k, place)
      elseif not samePlace(o, place) then moveTo(o, place, delays[k]) end
    end
  end
end

function syncTable(sowPath)
  local S = E.getState(); if not S or not GEO.ready then return end
  local P = cardPlaces(S)
  for k, v in pairs(piecePlaces(S)) do P[k] = v end
  local d = 0
  local function alive(o) if o == nil then return false end local ok, d = pcall(function() return o.isDestroyed() end) return ok and not d end
  for k, o in pairs(OBJ) do if not alive(o) then OBJ[k] = nil end end
  for k, place in pairs(P) do
    local o = OBJ[k]
    if not o then spawnKey(k, place)
    elseif not samePlace(o, place) or (o.is_face_down ~= (place.rot[3] == 180)) then moveTo(o, place, 0) end
  end
  local Z = poolZones(S)
  for _, pool in ipairs(POOL_ORDER) do assignPool(pool, Z[pool], sowPath) end
  -- carte del solitario
  local nc, mc = getObjectFromGUID(G.nautcard), getObjectFromGUID(G.nemcard)
  if nc and mc then
    if S.mode == "solo" then
      nc.setPositionSmooth({ AREA_X.EGO, (GEO.EGO and GEO.EGO.top or SURF) + 0.2, -25 }, false, false)
      mc.setPositionSmooth({ AREA_X.NED, (GEO.NED and GEO.NED.top or SURF) + 0.2, -25 }, false, false)
    else
      nc.setPositionSmooth({ 37.5, SURF + 0.1, -2.5 }, false, false)
      mc.setPositionSmooth({ 37.5, SURF + 0.1, -9.0 }, false, false)
    end
  end
end

local function clearPieces()
  for _, o in ipairs(getObjects()) do if keyOf(o) then destroyObject(o) end end
  OBJ = {}; ZONE = {}
end

-- ---------------------------------------------------------------- plance: adattamento
local function fitBoards(done)
  local keys = { "naut", "eq", "sea", "ARONNAX", "NED", "CONSEIL", "EGO" }
  local objs = {}
  for _, k in ipairs(keys) do objs[k] = getObjectFromGUID(G[k]) end
  Wait.condition(function()
    for _, k in ipairs(keys) do
      local o, f = objs[k], FIT[k]
      if o then
        o.setLock(true)
        o.setRotation({ 0, 180, 0 })
        local b = o.getBounds(); local s = o.getScale()
        if b.size.x > 0.1 and b.size.z > 0.1 then
          local nx, nz = s.x * f.w / b.size.x, s.z * f.h / b.size.z
          if math.abs(nx - s.x) / s.x > 0.01 or math.abs(nz - s.z) / s.z > 0.01 then o.setScale({ nx, s.y, nz }) end
        end
      end
    end
    Wait.frames(function()
      for _, k in ipairs(keys) do
        local o, f = objs[k], FIT[k]
        if o then
          local b = o.getBounds()
          local top = (k == "sea") and (SURF + 0.04) or (SURF + 0.1)
          o.setPosition({ f.x, top - b.size.y / 2, f.z })
          GEO[k] = { cx = f.x, cz = f.z, w = b.size.x, h = b.size.z, top = top }
        else
          GEO[k] = { cx = f.x, cz = f.z, w = f.w, h = f.h, top = SURF + 0.1 }
        end
      end
      GEO.ready = true
      if done then done() end
    end, 3)
  end, function()
    for _, k in ipairs(keys) do local o = objs[k]; if o and o.loading_custom then return false end end
    return true
  end, 20, function() GEO.ready = true; for _, k in ipairs(keys) do local f = FIT[k]; GEO[k] = GEO[k] or { cx = f.x, cz = f.z, w = f.w, h = f.h, top = SURF + 0.1 } end; if done then done() end end)
end

-- per il banco di prova
function mimDebug() return { GEO = GEO, ZONE = ZONE, chamberCenter = chamberCenter } end
