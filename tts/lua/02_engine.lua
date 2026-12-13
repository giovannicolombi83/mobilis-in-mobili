--[[ MOBILIS IN MOBILI - motore delle regole (porting fedele di engine.js dell'app,
     regolamento del 30 ottobre 2026 + regola solitario di dicembre 2026).
     Coordinate come nell'app: righe r = 0..2, colonne c = 0.. (0-based).
     Carte: id 0..41. Una casella vuota in un Fiume vale false. ]]

MIM = {}
local E = MIM
local CH = { "INNOVATE", "ATTACK", "REVOLUTION", "EXPLORE", "NAVIGATE" }      -- ordine orario
local CH_IDX = {}; for i, c in ipairs(CH) do CH_IDX[c] = i end
local CH_N = { INNOVATE = "Innovate", ATTACK = "Attack", REVOLUTION = "Revolution", EXPLORE = "Explore", NAVIGATE = "Navigate" }
local OPP = { NE = "SW", SW = "NE", NW = "SE", SE = "NW" }
local HALF = { N = { "NW", "NE" }, S = { "SW", "SE" }, E = { "NE", "SE" }, W = { "NW", "SW" } }
local CHARS = {
  ARONNAX = { name = "Dr. Aronnax", half = "W", conds = { "TECHNOLOGY", "VOYAGE" } },
  CONSEIL = { name = "Conseil", half = "S", conds = { "TECHNOLOGY", "REVOLUTION" } },
  NED     = { name = "Ned Land", half = "E", conds = { "REVENGE", "REVOLUTION" } },
  EGO     = { name = "Nemo's Ego", half = "N", conds = { "REVENGE", "VOYAGE" } },
}
local CHAR_ORDER = { "ARONNAX", "NED", "CONSEIL", "EGO" }
local MAX_RING = 3
E.CH, E.CH_IDX, E.CH_N, E.HALF, E.CHARS, E.CHAR_ORDER, E.MAX_RING, E.OPP = CH, CH_IDX, CH_N, HALF, CHARS, CHAR_ORDER, MAX_RING, OPP

local function B(it, en, sv) return { it = it, en = en, sv = sv or en } end
E.B = B
local function RT(r) if r == "N" then return B("nord", "north", "norra") end return B("sud", "south", "södra") end

local S = nil
function E.getState() return S end
function E.setState(s) S = s end

local function deepcopy(o)
  if type(o) ~= "table" then return o end
  local t = {}
  for k, v in pairs(o) do t[k] = (type(v) == "table") and deepcopy(v) or v end
  return t
end
E.clone = deepcopy

E.random = math.random
local function rnd(n) return E.random(n) - 1 end           -- 0..n-1
local function shuffle(a) for i = #a, 2, -1 do local j = E.random(i); a[i], a[j] = a[j], a[i] end return a end
E.shuffle = shuffle

local function log(m, c) if S.quiet then return end; table.insert(S.log, { m = m, c = c }); if #S.log > 100 then table.remove(S.log, 1) end end
local function fx(e) if not S.quiet then table.insert(S.fx, e) end end
local function card(id) return MIM_CARDS[id + 1] end
E.card = card
local function contains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
E.contains = contains
local function slice(t, i, j) local o = {}; for k = i, j or #t do o[#o + 1] = t[k] end return o end

function E.who(p) return p.char and CHARS[p.char].name or "Nemo" end
local who = E.who

-- ------------------------------------------------ preparazione
-- opts: { mode = "multi"|"team"|"solo", players = { {char=, ai=}, ... } }
function E.newGame(opts)
  local solo = opts.mode == "solo"
  local np = solo and 1 or #opts.players
  local per = (np <= 2) and 7 or (np == 3 and 8 or 9)
  local deck = {}; for i = 0, 41 do deck[#deck + 1] = i end
  shuffle(deck)
  local src = solo and { { char = nil, ai = false, name = "Nemo" } } or opts.players
  local players = {}
  for i, p in ipairs(src) do
    players[i] = { char = p.char, ai = p.ai and true or false, color = p.color, idx = i - 1, cards = {}, team = (opts.mode == "team") and ((i - 1) % 2) or (i - 1) }
  end
  S = { mode = opts.mode, phase = "PLAY", log = {}, fx = {}, quiet = false, queue = {}, pending = nil,
    players = players, turn = 0, actions = 3, round = 1, reclaimedThisTurn = false,
    ch = {}, supply = { sailor = 14 - 10, bulb = 14, treasure = 13, uprising = 6, warship = solo and 4 or 6 },
    chest = 1, wrecks = 0,
    routes = { N = solo and { 1, 1, 1, 1 } or { 1, 1, 1, 0 }, S = solo and { 1, 1, 1, 1 } or { 1, 1, 1, 0 } },
    rows = {}, naut = { r = 1, c = 0 }, nemesis = solo and { r = 1, c = -1 } or nil, nemLoot = {},
    mind = { ring = 0, q = nil }, result = nil, discard = {} }
  for _, c in ipairs(CH) do S.ch[c] = { s = 2, b = 0, u = 0 } end
  local pos = 1
  for r = 0, 2 do
    local row = { cards = {}, stack = {} }
    for k = 1, 5 do row.cards[k] = deck[pos]; pos = pos + 1 end
    for k = 1, per do row.stack[k] = deck[pos]; pos = pos + 1 end
    S.rows[r + 1] = row
  end
  for k = pos, #deck do S.discard[#S.discard + 1] = deck[k] end
  if solo then
    log(B("Partita in solitario: Nemo contro la sua Nemesis.", "Solo game: Nemo against his Nemesis.", "Solospel: Nemo mot sin Nemesis."))
  else
    local names = {}; for _, p in ipairs(players) do names[#names + 1] = CHARS[p.char].name end
    local l = table.concat(names, ", ")
    log(B("Nuova partita: " .. l .. ".", "New game: " .. l .. ".", "Nytt spel: " .. l .. "."))
  end
  return S
end

-- ------------------------------------------------ utilità di stato
local function power(c) local x = S.ch[c]; if x.s > 0 then return x.s + x.b + ((c == "ATTACK") and x.u or 0) end return 0 end
local function shipsAfloat() local n = 0; for i = 1, 4 do n = n + S.routes.N[i] + S.routes.S[i] end return n end
local function totalBulbs() local n = 0; for _, c in ipairs(CH) do n = n + S.ch[c].b end return n end
local function totalSailors() local n = 0; for _, c in ipairs(CH) do n = n + S.ch[c].s end return n end
local function uprising() return S.ch.ATTACK.u end
local function shield() return S.wrecks end
local function rowLen(r) return #S.rows[r + 1].cards end
local function maelstromAt(r) if #S.rows[r + 1].stack == 0 then return rowLen(r) end return -1 end
local function cardAt(r, c)
  local row = S.rows[r + 1]; if not row then return nil end
  if c >= 0 and c < #row.cards then local v = row.cards[c + 1]; if v == false then return nil end return v end
  return nil
end
local function isMaelstrom(r, c) return maelstromAt(r) == c end
local function validPos(r, c)
  if r < 0 or r > 2 or c < 0 then return false end
  if c < rowLen(r) then return S.mode == "solo" or cardAt(r, c) ~= nil end
  return isMaelstrom(r, c)
end
-- navi diagonalmente adiacenti a una posizione: { {route, spazio}, ... }
local function shipsNear(r, c)
  local t = {}
  local routes = (r == 0) and { "N" } or ((r == 1) and { "N", "S" } or { "S" })
  for _, R in ipairs(routes) do
    for _, s in ipairs({ c - 1, c }) do
      if s >= 0 and s <= 3 and S.routes[R][s + 1] == 1 then t[#t + 1] = { R, s } end
    end
  end
  return t
end
local function requirement(r, c) local id = cardAt(r, c); if id == nil then return 0 end return card(id).req + #shipsNear(r, c) end
local function player() return S.players[S.turn + 1] end
local function condMet(cond)
  if cond == "VOYAGE" then return S.chest > shipsAfloat() end
  if cond == "REVENGE" then return S.wrecks > totalBulbs() end
  if cond == "TECHNOLOGY" then return totalBulbs() > S.wrecks end
  if cond == "REVOLUTION" then return uprising() > shipsAfloat() end
  return false
end
local function inHalf(h) return S.mind.q ~= nil and contains(HALF[h], S.mind.q) end
local function canWin(p)
  if not p.char then return false end
  local ch = CHARS[p.char]
  for _, c in ipairs(ch.conds) do if not condMet(c) then return false end end
  return inHalf(ch.half)
end
E.power, E.shipsAfloat, E.totalBulbs, E.totalSailors, E.uprising, E.shield = power, shipsAfloat, totalBulbs, totalSailors, uprising, shield
E.rowLen, E.maelstromAt, E.cardAt, E.isMaelstrom, E.validPos, E.shipsNear, E.requirement = rowLen, maelstromAt, cardAt, isMaelstrom, validPos, shipsNear, requirement
E.player, E.condMet, E.inHalf, E.canWin = player, condMet, inHalf, canWin

-- ------------------------------------------------ mancala
local function redistribute(c)
  local n = S.ch[c].s; S.ch[c].s = 0
  local i = CH_IDX[c]; local path = {}
  while n > 0 do i = (i % 5) + 1; S.ch[CH[i]].s = S.ch[CH[i]].s + 1; n = n - 1; path[#path + 1] = CH[i] end
  fx({ t = "sow", from = c, path = path })
  return path
end
E.redistribute = redistribute

-- ------------------------------------------------ equilibrio
local meltdown
local function imbalance(dir, chosen)
  local m = S.mind
  if #dir == 2 then
    if m.ring == 0 then m.ring = 1; m.q = dir
    elseif m.q == dir then m.ring = m.ring + 1
    elseif m.q == OPP[dir] then m.ring = m.ring - 1; if m.ring == 0 then m.q = nil end
    else m.q = dir end
  else
    local h = HALF[dir]
    if m.ring == 0 then m.ring = 1; m.q = (chosen and contains(h, chosen)) and chosen or h[1]
    elseif contains(h, m.q) then m.ring = m.ring + 1
    else m.ring = m.ring - 1; if m.ring == 0 then m.q = nil end end
  end
  fx({ t = "mind" })
  if m.ring > MAX_RING then return meltdown() end
  return false
end
meltdown = function()
  S.mind = { ring = 0, q = nil }
  fx({ t = "meltdown" })
  if S.mode == "solo" then
    log(B("MELTDOWN! Nemo perde la ragione: la partita è persa.", "MELTDOWN! Nemo loses his mind: the game is lost.", "MELTDOWN! Nemo förlorar förståndet: spelet är förlorat."), "bad")
    S.phase = "END"; S.result = { solo = true, win = false, why = "Meltdown" }; S.queue = {}; S.pending = nil
    return true
  end
  local p = player()
  local n = tostring(#p.cards)
  log(B("MELTDOWN! " .. who(p) .. " scarta tutte le sue memorie (" .. n .. ").", "MELTDOWN! " .. who(p) .. " discards all their memories (" .. n .. ").", "MELTDOWN! " .. who(p) .. " kastar alla sina minnen (" .. n .. ")."), "bad")
  for _, id in ipairs(p.cards) do S.discard[#S.discard + 1] = id end
  p.cards = {}
  -- il secondo squilibrio della stessa carta non si applica
  local q = {}
  for _, it in ipairs(S.queue) do
    if not (it.t == "fx" and string.sub(it.fx, 1, 2) == "I:" and it.card == S.curCard) then q[#q + 1] = it end
  end
  S.queue = q
  return true
end
E.imbalance = imbalance

-- ------------------------------------------------ navi
local function summon(route)
  local R = S.routes[route]
  local full = R[1] == 1 and R[2] == 1 and R[3] == 1 and R[4] == 1
  if S.supply.warship <= 0 or full then
    log(B("Allerta al massimo: nessuna nave da evocare sulla rotta " .. RT(route).it .. ".", "Maximum alert: no Warship can be summoned on the " .. RT(route).en .. " route.", "Högsta beredskap: inget Krigsskepp kan kallas fram på den " .. RT(route).sv .. " rutten."))
    return
  end
  -- spinge le navi verso sinistra per liberare lo spazio più a destra
  local e = 3; while R[e + 1] == 1 do e = e - 1 end
  for i = e, 2 do R[i + 1] = R[i + 2] end
  R[4] = 1; S.supply.warship = S.supply.warship - 1
  log(B("Una nave da guerra compare sulla rotta " .. RT(route).it .. ".", "A Warship appears on the " .. RT(route).en .. " route.", "Ett Krigsskepp dyker upp på den " .. RT(route).sv .. " rutten."), "bad")
  fx({ t = "ship", route = route })
end
local function sink(route, s)
  S.routes[route][s + 1] = 0; S.wrecks = S.wrecks + 1
  fx({ t = "sink", route = route, s = s })
  log(B("Nave affondata sulla rotta " .. RT(route).it .. ": il relitto va nell'Abyssal Graveyard.", "Warship sunk on the " .. RT(route).en .. " route: the Wreck goes to the Abyssal Graveyard.", "Krigsskepp sänkt på den " .. RT(route).sv .. " rutten: Vraket hamnar i Abyssal Graveyard."), "gold")
  return imbalance("NE")     -- ogni vita tolta spinge la mente verso la Vendetta
end

-- ------------------------------------------------ azioni disponibili
local DIRS4 = { { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }
local function navTargets()
  local P = power("NAVIGATE"); if P <= 0 then return {} end
  local start = S.naut
  local key = function(r, c) return r .. "," .. c end
  local seen = { [key(start.r, start.c)] = 0 }; local prev = {}
  local q = { { start.r, start.c } }; local qi = 1; local out = {}
  while qi <= #q do
    local r, c = q[qi][1], q[qi][2]; qi = qi + 1
    local d = seen[key(r, c)]
    if d < P and not (isMaelstrom(r, c) and not (r == start.r and c == start.c)) then
      for _, dd in ipairs(DIRS4) do
        local rr, cc = r + dd[1], c + dd[2]; local k = key(rr, cc)
        if seen[k] == nil and validPos(rr, cc) and not (S.nemesis and S.nemesis.r == rr and S.nemesis.c == cc) then
          seen[k] = d + 1; prev[k] = { r, c }; q[#q + 1] = { rr, cc }
          out[#out + 1] = { r = rr, c = cc, d = d + 1 }
        end
      end
    end
  end
  for _, o in ipairs(out) do o.prev = prev[key(o.r, o.c)] end
  return out
end
-- Solitario: percorso scelto un passo alla volta; la Nemesis segue come una coda.
local DIRS_STEP = { { -1, 0, "N" }, { 0, 1, "E" }, { 1, 0, "S" }, { 0, -1, "W" } }
local function navStepTargets(path)
  local P = power("NAVIGATE")
  if P <= 0 or type(path) ~= "table" or #path == 0 then return {} end
  local steps = #path - 1; if steps >= P then return {} end
  local r, c = path[steps + 1][1], path[steps + 1][2]
  if steps > 0 and isMaelstrom(r, c) then return {} end
  local nem
  if steps > 0 then nem = path[steps] elseif S.nemesis then nem = { S.nemesis.r, S.nemesis.c } end
  local out = {}
  for _, d in ipairs(DIRS_STEP) do
    local rr, cc = r + d[1], c + d[2]
    if validPos(rr, cc) and not (nem and nem[1] == rr and nem[2] == cc) then out[#out + 1] = { r = rr, c = cc, dir = d[3] } end
  end
  return out
end
local function navPathValid(path)
  if type(path) ~= "table" or #path < 2 then return false end
  if path[1][1] ~= S.naut.r or path[1][2] ~= S.naut.c then return false end
  for i = 2, #path do
    local ok = false
    for _, o in ipairs(navStepTargets(slice(path, 1, i - 1))) do if o.r == path[i][1] and o.c == path[i][2] then ok = true end end
    if not ok then return false end
  end
  return true
end
local function reclaimCheck()
  local r, c = S.naut.r, S.naut.c; local id = cardAt(r, c)
  if id == nil then return { ok = false, why = B("Il Nautilus non è su una carta.", "The Nautilus is not on a card.", "Nautilus står inte på ett kort.") } end
  local cd = card(id); local req = requirement(r, c); local pw = power(cd.type)
  if pw < req then
    local n = CH_N[cd.type]
    return { ok = false, why = B("Serve " .. n .. " " .. req .. ", hai " .. pw .. ".", "You need " .. n .. " " .. req .. ", you have " .. pw .. ".", "Du behöver " .. n .. " " .. req .. ", du har " .. pw .. "."), req = req, pw = pw, id = id }
  end
  local need = { T = 0, W = 0, S = 0 }
  for _, f in ipairs(cd.fx) do if string.sub(f, 1, 1) == "-" then local k = string.sub(f, 2, 2); need[k] = need[k] + 1 end end
  if need.T > S.chest then return { ok = false, why = B("Serve un tesoro nello Scrigno.", "You need a Treasure in the Chest.", "Du behöver en Skatt i Skattkistan."), req = req, pw = pw, id = id } end
  if need.W > S.wrecks then return { ok = false, why = B("Serve un relitto nell'Abyssal Graveyard.", "You need a Wreck in the Abyssal Graveyard.", "Du behöver ett Vrak i Abyssal Graveyard."), req = req, pw = pw, id = id } end
  if need.S > totalSailors() then return { ok = false, why = B("Non hai marinai da perdere.", "You have no Sailors to lose.", "Du har inga Sjömän att förlora."), req = req, pw = pw, id = id } end
  return { ok = true, req = req, pw = pw, id = id }
end
local function attackTargets()
  local pw = power("ATTACK"); local sh = math.max(1, shield() + 1)
  if pw < sh then return {} end
  return shipsNear(S.naut.r, S.naut.c)
end
local function restTargets() local o = {}; for _, c in ipairs(CH) do if S.ch[c].s > 0 then o[#o + 1] = c end end return o end
local function canDeclare()
  if S.mode == "solo" or S.pending then return false end
  local t = player().team
  for _, p in ipairs(S.players) do if p.team == t and canWin(p) then return true end end
  return false
end
E.navTargets, E.navStepTargets, E.navPathValid, E.reclaimCheck, E.attackTargets, E.restTargets, E.canDeclare = navTargets, navStepTargets, navPathValid, reclaimCheck, attackTargets, restTargets, canDeclare

-- ------------------------------------------------ esecuzione
local run, maelstromEnd, endTurn, refill, nemesisReclaim
function E.act(a)
  -- a: {t="REST",ch=} | {t="NAV",r=,c=} | {t="NAVPATH",path=} | {t="RECLAIM"} | {t="ATTACK",route=,s=} | {t="DECLARE"}
  if S.phase ~= "PLAY" or S.pending then return false end
  local p = player()
  if a.t == "REST" then
    if not S.ch[a.ch] or S.ch[a.ch].s == 0 then return false end
    redistribute(a.ch)
    local n = CH_N[a.ch]
    log(B(who(p) .. " riposa: ridistribuisce " .. n .. ".", who(p) .. " rests: redistributes " .. n .. ".", who(p) .. " vilar: omfördelar " .. n .. "."), p.idx)
  elseif a.t == "NAV" then
    local t; for _, o in ipairs(navTargets()) do if o.r == a.r and o.c == a.c then t = o end end
    if not t then return false end
    local from = { r = S.naut.r, c = S.naut.c }
    redistribute("NAVIGATE")
    S.naut = { r = a.r, c = a.c }
    if S.nemesis then S.nemesis = { r = t.prev[1], c = t.prev[2] } end
    local st = (t.d == 1) and " passo." or " passi."
    log(B(who(p) .. " naviga di " .. t.d .. st, who(p) .. " navigates " .. t.d .. ((t.d == 1) and " step." or " steps."), who(p) .. " navigerar " .. t.d .. " steg."), p.idx)
    fx({ t = "nav", from = from, to = { r = a.r, c = a.c } })
    if isMaelstrom(a.r, a.c) then maelstromEnd(); return true end
  elseif a.t == "NAVPATH" then
    if S.mode ~= "solo" or not navPathValid(a.path) then return false end
    local from = { r = S.naut.r, c = S.naut.c }; local n = #a.path - 1
    local e, pv = a.path[n + 1], a.path[n]
    redistribute("NAVIGATE")
    S.naut = { r = e[1], c = e[2] }
    S.nemesis = { r = pv[1], c = pv[2] }
    log(B(who(p) .. " naviga di " .. n .. ((n == 1) and " passo." or " passi."), who(p) .. " navigates " .. n .. ((n == 1) and " step." or " steps."), who(p) .. " navigerar " .. n .. " steg."), p.idx)
    fx({ t = "nav", from = from, to = { r = e[1], c = e[2] }, path = deepcopy(a.path) })
    if isMaelstrom(e[1], e[2]) then maelstromEnd(); return true end
  elseif a.t == "RECLAIM" then
    local k = reclaimCheck(); if not k.ok then return false end
    local cd = card(k.id); local r, c = S.naut.r, S.naut.c
    redistribute(cd.type)
    S.rows[r + 1].cards[c + 1] = false; table.insert(p.cards, k.id); S.curCard = k.id; S.reclaimedThisTurn = true
    local n = CH_N[cd.type]
    log(B(who(p) .. " reclama «" .. cd.title .. "» (" .. n .. " " .. k.pw .. " su " .. k.req .. ").", who(p) .. " reclaims “" .. cd.title .. "” (" .. n .. " " .. k.pw .. " vs " .. k.req .. ").", who(p) .. " återtar ”" .. cd.title .. "” (" .. n .. " " .. k.pw .. " mot " .. k.req .. ")."), p.idx)
    fx({ t = "reclaim", id = k.id })
    for _, f in ipairs(cd.fx) do table.insert(S.queue, { t = "fx", fx = f, card = k.id, row = r }) end
    if cd.ship then table.insert(S.queue, { t = "ship", row = r, card = k.id }) end
    if S.mode == "solo" then table.insert(S.queue, { t = "nemReclaim" })
    else table.insert(S.queue, { t = "refill", r = r, c = c }) end
  elseif a.t == "ATTACK" then
    local ok = false
    for _, x in ipairs(attackTargets()) do if x[1] == a.route and x[2] == a.s then ok = true end end
    if not ok then return false end
    local pw = power("ATTACK")
    redistribute("ATTACK")
    log(B(who(p) .. " attacca una nave (forza " .. pw .. " contro scudo " .. shield() .. ").", who(p) .. " attacks a Warship (power " .. pw .. " vs shield " .. shield() .. ").", who(p) .. " attackerar ett Krigsskepp (styrka " .. pw .. " mot sköld " .. shield() .. ")."), p.idx)
    S.curCard = nil
    sink(a.route, a.s)
    if S.phase ~= "PLAY" then return true end
    if S.mode == "solo" then table.insert(S.queue, { t = "nemAttack" }) end
  elseif a.t == "DECLARE" then
    if not canDeclare() then return false end
    local w = {}; for _, q in ipairs(S.players) do if q.team == p.team then w[#w + 1] = q.idx end end
    S.phase = "END"; S.result = { declare = true, winners = w, by = p.idx }
    log(B(who(p) .. " dichiara la vittoria!", who(p) .. " declares victory!", who(p) .. " utropar seger!"), "gold")
    return true
  else return false end
  S.actions = S.actions - 1
  run()
  return true
end

-- elabora la coda degli effetti finché serve una scelta
run = function()
  while S.phase == "PLAY" and not S.pending and #S.queue > 0 do
    local q = S.queue[1]
    local advance = true
    if q.t == "fx" then
      local f = q.fx
      if f == "+T" then
        if S.supply.treasure > 0 then S.supply.treasure = S.supply.treasure - 1; S.chest = S.chest + 1; log(B("Un tesoro entra nello Scrigno.", "A Treasure enters the Chest.", "En Skatt läggs i Skattkistan.")) end
      elseif f == "-T" then
        S.chest = math.max(0, S.chest - 1); S.supply.treasure = S.supply.treasure + 1; log(B("Si consuma un tesoro dello Scrigno.", "A Treasure from the Chest is spent.", "En Skatt från Skattkistan används."))
      elseif f == "-W" then
        S.wrecks = math.max(0, S.wrecks - 1); S.supply.warship = S.supply.warship + 1; log(B("Si consuma un relitto dell'Abyssal Graveyard.", "A Wreck from the Abyssal Graveyard is consumed.", "Ett Vrak från Abyssal Graveyard förbrukas."))
      elseif f == "+U" then
        if S.supply.uprising > 0 then S.supply.uprising = S.supply.uprising - 1; S.ch.ATTACK.u = S.ch.ATTACK.u + 1; log(B("Un Uprising si unisce alla camera Attack.", "An Uprising joins the Attack chamber.", "Ett Uppror ansluter till Attack-kammaren.")) end
      elseif f == "+B" then
        if S.supply.bulb > 0 then S.pending = { kind = "BULB", options = slice(CH, 1) }; return end
      elseif f == "+S" then
        if S.supply.sailor > 0 then S.pending = { kind = "ADD_SAILOR", options = slice(CH, 1) }; return end
      elseif f == "-S" then
        local o = restTargets(); if #o > 0 then S.pending = { kind = "LOSE_SAILOR", options = o }; return end
      elseif string.sub(f, 1, 2) == "I:" then
        local d = string.sub(f, 3)
        if #d == 1 and S.mind.ring == 0 then S.pending = { kind = "QUADRANT", options = slice(HALF[d], 1), dir = d }; return end
        table.remove(S.queue, 1); imbalance(d); advance = false
      end
      if advance then table.remove(S.queue, 1) end
    elseif q.t == "ship" then
      if q.row == 0 then summon("N") elseif q.row == 2 then summon("S")
      else
        local opts = {}
        for _, R in ipairs({ "N", "S" }) do local x = S.routes[R]; if not (x[1] == 1 and x[2] == 1 and x[3] == 1 and x[4] == 1) then opts[#opts + 1] = R end end
        if S.supply.warship > 0 and #opts > 1 then S.pending = { kind = "ROUTE", options = opts }; return end
        summon(opts[1] or "N")
      end
      table.remove(S.queue, 1)
    elseif q.t == "refill" then table.remove(S.queue, 1); refill(q.r, q.c)
    elseif q.t == "nemReclaim" then table.remove(S.queue, 1); nemesisReclaim()
    elseif q.t == "nemAttack" then
      table.remove(S.queue, 1)
      local n = S.nemesis
      if n and n.c >= 0 then
        local t = shipsNear(n.r, n.c)
        if #t > 1 then S.pending = { kind = "NEM_SINK", options = t }; return end
        if #t == 1 then log(B("La Nemesis affonda una nave.", "The Nemesis sinks a Warship.", "Nemesis sänker ett Krigsskepp."), "bad"); sink(t[1][1], t[1][2]) end
      end
    else table.remove(S.queue, 1) end
  end
  if S.phase == "PLAY" and not S.pending and #S.queue == 0 and S.actions <= 0 then endTurn() end
end
E.run = run

function E.choose(v)
  local P = S.pending; if not P then return false end
  S.pending = nil
  if P.kind == "BULB" then
    S.supply.bulb = S.supply.bulb - 1; S.ch[v].b = S.ch[v].b + 1
    log(B("Lampadina nella camera " .. CH_N[v] .. ".", "Light Bulb in the " .. CH_N[v] .. " chamber.", "Glödlampa i kammaren " .. CH_N[v] .. ".")); table.remove(S.queue, 1)
  elseif P.kind == "ADD_SAILOR" then
    S.supply.sailor = S.supply.sailor - 1; S.ch[v].s = S.ch[v].s + 1
    log(B("Un marinaio si aggiunge alla camera " .. CH_N[v] .. ".", "A Sailor joins the " .. CH_N[v] .. " chamber.", "En Sjöman ansluter till kammaren " .. CH_N[v] .. ".")); table.remove(S.queue, 1)
  elseif P.kind == "LOSE_SAILOR" then
    S.ch[v].s = S.ch[v].s - 1; S.supply.sailor = S.supply.sailor + 1
    log(B("Un marinaio lascia la camera " .. CH_N[v] .. ".", "A Sailor leaves the " .. CH_N[v] .. " chamber.", "En Sjöman lämnar kammaren " .. CH_N[v] .. ".")); table.remove(S.queue, 1)
  elseif P.kind == "QUADRANT" then table.remove(S.queue, 1); imbalance(P.dir, v)
  elseif P.kind == "ROUTE" then summon(v); table.remove(S.queue, 1)
  elseif P.kind == "NEM_SINK" then log(B("La Nemesis affonda una nave.", "The Nemesis sinks a Warship.", "Nemesis sänker ett Krigsskepp."), "bad"); sink(v[1], v[2]) end
  run()
  return true
end

-- ------------------------------------------------ fiumi di memorie
refill = function(r, c)
  local row = S.rows[r + 1]
  table.remove(row.cards, c + 1)
  if #row.stack > 0 then table.insert(row.cards, table.remove(row.stack)) end
  if #row.stack == 0 then fx({ t = "maelstrom", r = r }) end
  -- il Nautilus resta nello spazio: la carta successiva gli scivola sotto
  if S.naut.r == r and S.naut.c >= rowLen(r) and isMaelstrom(r, S.naut.c) then
    log(B("Le correnti trascinano il Nautilus nel Maelstrom!", "The currents drag the Nautilus into the Maelstrom!", "Strömmarna drar Nautilus in i Maelstrom!"), "gold")
    maelstromEnd()
  end
end
nemesisReclaim = function()
  local n = S.nemesis; if not n or n.c < 0 then return end
  local id = cardAt(n.r, n.c); if id == nil then return end
  local cd = card(id)
  S.rows[n.r + 1].cards[n.c + 1] = false; table.insert(S.nemLoot, id); S.curCard = id
  log(B("La Nemesis reclama «" .. cd.title .. "».", "The Nemesis reclaims “" .. cd.title .. "”.", "Nemesis återtar ”" .. cd.title .. "”."), "bad")
  local items = {}
  for _, f in ipairs(cd.fx) do if string.sub(f, 1, 2) == "I:" then items[#items + 1] = { t = "fx", fx = f, card = id } end end
  if cd.ship then items[#items + 1] = { t = "ship", row = n.r, card = id } end
  for i = #items, 1, -1 do table.insert(S.queue, 1, items[i]) end
end
local function indexOf(t, v) for i, x in ipairs(t) do if x == v then return i - 1 end end return -1 end
local function soloRefill()
  if not S.reclaimedThisTurn then
    log(B("Oblio: nessuna memoria reclamata, la prima carta di ogni fiume va alla Nemesis.", "Oblivion: no Memory reclaimed, the first card of each River goes to the Nemesis.", "Glömska: inget minne återtogs, det första kortet i varje Flod går till Nemesis."), "bad")
    for r = 1, 3 do
      local cs = S.rows[r].cards
      for i = 1, #cs do if cs[i] ~= false then table.insert(S.nemLoot, cs[i]); cs[i] = false; break end end
    end
  end
  for r = 0, 2 do
    local row = S.rows[r + 1]
    local function track(pos)
      if pos.r ~= r or pos.c < 0 then return nil end
      return { id = cardAt(r, pos.c), c = pos.c }
    end
    local nt = track(S.naut); local mt = S.nemesis and track(S.nemesis) or nil
    local kept = {}; for _, x in ipairs(row.cards) do if x ~= false then kept[#kept + 1] = x end end
    while #kept < 5 and #row.stack > 0 do kept[#kept + 1] = table.remove(row.stack) end
    row.cards = kept
    if nt then if nt.id ~= nil then S.naut.c = indexOf(kept, nt.id) else S.naut.c = math.min(S.naut.c, #kept) end end
    if mt then if mt.id ~= nil then S.nemesis.c = indexOf(kept, mt.id) else S.nemesis.c = math.min(S.nemesis.c, #kept) end end
  end
  if isMaelstrom(S.naut.r, S.naut.c) then
    log(B("Le correnti trascinano il Nautilus nel Maelstrom!", "The currents drag the Nautilus into the Maelstrom!", "Strömmarna drar Nautilus in i Maelstrom!"), "gold")
    maelstromEnd()
  end
end

-- ------------------------------------------------ turno e fine
endTurn = function()
  if S.phase ~= "PLAY" then return end
  if S.mode == "solo" then soloRefill(); if S.phase ~= "PLAY" then return end; S.round = S.round + 1
  else S.turn = (S.turn + 1) % #S.players; if S.turn == 0 then S.round = S.round + 1 end end
  S.actions = 3; S.reclaimedThisTurn = false
  if S.mode ~= "solo" then local w = who(player()); log(B("Tocca a " .. w .. ".", w .. "’s turn.", "Det är " .. w .. "s tur.")) end
  fx({ t = "turn" })
end
E.endTurn = endTurn
local function fateType() if not S.mind.q then return nil end; if contains(HALF.W, S.mind.q) then return "K" end return "A" end
local function fateCount(cards, t)
  local n = 0
  for _, id in ipairs(cards) do local f = card(id).fate; if f and (t == nil or f == t) then n = n + 1 end end
  return n
end
E.fateType, E.fateCount = fateType, fateCount
maelstromEnd = function()
  S.phase = "END"; S.queue = {}; S.pending = nil
  local t = fateType()
  if S.mode == "solo" then
    local me, nem = fateCount(S.players[1].cards, t), fateCount(S.nemLoot, t)
    local win = me > nem
    if me == nem then
      local a, b = #S.players[1].cards, #S.nemLoot
      if a > b then win = true elseif a == b then win = "tie" else win = false end
    end
    S.result = { solo = true, maelstrom = true, type = t, me = me, nem = nem, win = win }
    local it = (win == "tie") and "Pareggio." or (win and "Nemo domina il suo passato!" or "Vince la Nemesis.")
    local en = (win == "tie") and "A tie." or (win and "Nemo masters his past!" or "The Nemesis wins.")
    local sv = (win == "tie") and "Oavgjort." or (win and "Nemo bemästrar sitt förflutna!" or "Nemesis vinner.")
    log(B("Il Maelstrom inghiotte il Nautilus. " .. it, "The Maelstrom swallows the Nautilus. " .. en, "Maelstrom slukar Nautilus. " .. sv), "gold")
    return
  end
  local teams, order = {}, {}
  for _, p in ipairs(S.players) do
    local k = p.team
    if not teams[k] then teams[k] = { team = k, cards = {}, members = {} }; order[#order + 1] = k end
    for _, id in ipairs(p.cards) do table.insert(teams[k].cards, id) end
    table.insert(teams[k].members, p.idx)
  end
  local list = {}
  for _, k in ipairs(order) do local T = teams[k]; T.fate = fateCount(T.cards, t); T.n = #T.cards; list[#list + 1] = T end
  -- ordinamento stabile come Array.sort di JS (fate desc, poi numero di carte desc)
  for i = 2, #list do
    local x = list[i]; local j = i - 1
    while j >= 1 and (list[j].fate < x.fate or (list[j].fate == x.fate and list[j].n < x.n)) do list[j + 1] = list[j]; j = j - 1 end
    list[j + 1] = x
  end
  local winners = {}
  for _, x in ipairs(list) do if x.fate == list[1].fate and x.n == list[1].n then winners[#winners + 1] = x end end
  if #winners > 1 and t == nil then
    local act = player().team
    for _, x in ipairs(winners) do if x.team == act then winners = { x }; break end end
  end
  local w = {}; for _, x in ipairs(winners) do for _, m in ipairs(x.members) do w[#w + 1] = m end end
  S.result = { maelstrom = true, type = t, table = list, winners = w }
  local names = {}; for _, i in ipairs(w) do names[#names + 1] = who(S.players[i + 1]) end
  log(B("Il Maelstrom inghiotte il Nautilus: vince " .. table.concat(names, " e ") .. ".", "The Maelstrom swallows the Nautilus: " .. table.concat(names, " and ") .. ((#w > 1) and " win." or " wins."), "Maelstrom slukar Nautilus: " .. table.concat(names, " och ") .. " vinner."), "gold")
end
