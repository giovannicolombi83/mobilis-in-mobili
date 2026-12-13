--[[ MOBILIS IN MOBILI - personaggi AI (porting di ai.js): provano le azioni possibili su una
     copia dello stato e scelgono quella che avvicina di più la propria vittoria.
     MIM_AI.maxDepth limita la ricerca (in TTS il Lua è lento: 2 di default). ]]
MIM_AI = { maxDepth = 2 }
local E = MIM
local A = MIM_AI

local function withState(s, fn)
  local o = E.getState(); E.setState(s)
  local ok, res = pcall(fn)
  E.setState(o)
  if not ok then error(res) end
  return res
end
local function sim()
  local S = E.getState()
  local log, fx = S.log, S.fx
  S.log, S.fx = nil, nil
  local c = E.clone(S)
  S.log, S.fx = log, fx
  c.quiet = true; c.fx = {}; c.log = {}
  return c
end
A.sim = sim

local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end
local function margin(cond)
  local S = E.getState()
  if cond == "VOYAGE" then return S.chest - E.shipsAfloat() end
  if cond == "REVENGE" then return S.wrecks - E.totalBulbs() end
  if cond == "TECHNOLOGY" then return E.totalBulbs() - S.wrecks end
  if cond == "REVOLUTION" then return E.uprising() - E.shipsAfloat() end
  return 0
end
local function charValue(p)
  local S = E.getState(); local ch = E.CHARS[p.char]
  local v = 0
  for _, c in ipairs(ch.conds) do local m = margin(c); v = v + clamp(m, -6, 3) * 5 + ((m > 0) and 14 or 0) end
  if E.inHalf(ch.half) then v = v + 14 + ((S.mind.ring == 3) and -4 or 0)
  elseif S.mind.ring == 0 then v = v + 4 end
  return v
end
function A.evaluate(pi)
  local S = E.getState(); local me = S.players[pi + 1]
  if S.phase == "END" then
    local r = S.result
    if r.winners then return E.contains(r.winners, pi) and 10000 or -10000 end
    return 0
  end
  local v = 0
  local mates, foes = {}, {}
  for _, p in ipairs(S.players) do if p.team == me.team then mates[#mates + 1] = p else foes[#foes + 1] = p end end
  local any = false; for _, p in ipairs(mates) do if E.canWin(p) then any = true end end
  if any then v = v + 600 end
  for _, p in ipairs(mates) do v = v + charValue(p) * ((p == me) and 1 or 0.7) end
  for _, p in ipairs(foes) do if E.canWin(p) then v = v - 700 end; v = v - charValue(p) * 0.6 end
  local t = E.fateType()
  local function fate(ps) local n = 0; for _, p in ipairs(ps) do n = n + E.fateCount(p.cards, t) end return n end
  local function cards(ps) local n = 0; for _, p in ipairs(ps) do n = n + #p.cards end return n end
  v = v + (fate(mates) - fate(foes)) * 5 + (cards(mates) - cards(foes)) * 1.5
  if S.mind.ring == 3 and E.player().team == me.team then v = v - cards({ E.player() }) * 2 end
  v = v + math.min(E.power("NAVIGATE"), 4) * 0.4 + math.min(E.power("ATTACK"), 5) * 0.2
  return v
end
local evaluate = A.evaluate

function A.legal()
  local a = {}
  if E.canDeclare() then return { { t = "DECLARE" } } end
  if E.reclaimCheck().ok then a[#a + 1] = { t = "RECLAIM" } end
  for _, x in ipairs(E.attackTargets()) do a[#a + 1] = { t = "ATTACK", route = x[1], s = x[2] } end
  for _, t in ipairs(E.navTargets()) do a[#a + 1] = { t = "NAV", r = t.r, c = t.c } end
  for _, c in ipairs(E.restTargets()) do a[#a + 1] = { t = "REST", ch = c } end
  return a
end
local legal = A.legal

local function resolveAll()
  local g = 0
  while E.getState().pending and g < 20 do g = g + 1; E.choose(E.getState().pending.options[1]) end
end
local function bestChoiceFast(pi)
  local P = E.getState().pending; local best, bv = P.options[1], -math.huge
  for _, o in ipairs(P.options) do
    local s = sim()
    local v = withState(s, function() E.choose(o); resolveAll(); return evaluate(pi) end)
    if v > bv then bv = v; best = o end
  end
  return best
end
A.bestChoice = bestChoiceFast
local function valueOf(a, pi, depth)
  local s = sim()
  return withState(s, function()
    local t0 = s.turn
    E.act(a)
    local g = 0
    while E.getState().pending and g < 20 do g = g + 1; E.choose(bestChoiceFast(pi)) end
    local v = evaluate(pi)
    local S = E.getState()
    if depth > 1 and S.phase == "PLAY" and S.turn == t0 and S.actions > 0 then
      for _, b in ipairs(legal()) do local w = valueOf(b, pi, depth - 1); if w > v then v = w end end
    end
    return v
  end)
end

-- prossima mossa del giocatore di turno: {type="act", a=} o {type="choose", v=}
function A.decide()
  local S = E.getState(); local pi = S.turn
  if S.pending then return { type = "choose", v = bestChoiceFast(pi) } end
  local acts = legal()
  if #acts == 1 and acts[1].t == "DECLARE" then return { type = "act", a = acts[1] } end
  local best, bv = acts[1], -math.huge
  local depth = (#acts > 30) and 2 or 3
  depth = math.min(depth, A.maxDepth)
  for _, a in ipairs(acts) do
    local v = valueOf(a, pi, math.min(depth, S.actions)) + ((a.t == "REST") and -0.5 or 0) + math.random() * 0.2
    if v > bv then bv = v; best = a end
  end
  return { type = "act", a = best }
end
