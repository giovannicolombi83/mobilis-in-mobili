-- ---------------------------------------------------------------- pulsanti sugli oggetti
local E = MIM
local CH = E.CH
local BTN_N = 0
local function xmlEsc(s) s = tostring(s); s = s:gsub("&", "e"):gsub("<", "＜"):gsub(">", "＞"):gsub('"', "''"); return s end
local function T(b) if type(b) ~= "table" then return tostring(b) end return b[UIS.lang] or b.en or b.it end
local function L(it, en, sv) return T({ it = it, en = en, sv = sv or en }) end

local function bind(fn)
  BTN_N = BTN_N + 1
  local name = "mimB_" .. BTN_N
  _G[name] = function(obj, color, alt) fn(color, alt) end
  return name
end
-- pulsante sopra un punto del tavolo, appoggiato all'oggetto host
local function addButton(host, world, label, fn, o)
  if not host then return end
  o = o or {}
  local lp = host.positionToLocal(Vector(world.x, world.y + 0.08, world.z))
  lp.x = -lp.x   -- in TTS l'asse X dei pulsanti è specchiato
  local s = host.getScale()
  host.createButton({
    click_function = fn and bind(fn) or "mimNoop", function_owner = Global,
    label = label, tooltip = o.tip or "", position = lp, rotation = { 0, 0, 0 },
    scale = { 1 / s.x, 1 / s.y, 1 / s.z },
    width = (o.w or 1600) * 1.5, height = (o.h or 420) * 1.5, font_size = (o.fs or 220) * 1.5,
    color = o.color or { 0.11, 0.16, 0.23, 0.95 }, hover_color = o.hover or { 0.25, 0.36, 0.5, 1 },
    press_color = { 0.45, 0.10, 0.10, 1 }, font_color = o.fc or { 0.93, 0.85, 0.55 },
  })
end
function mimNoop() end

local function host(k) return getObjectFromGUID(({ naut = "b0a001", eq = "b0a002", sea = "b0a003" })[k]) end
local GOLD = { 0.78, 0.6, 0.2, 0.97 }
local GREEN = { 0.15, 0.45, 0.22, 0.97 }

local function human()
  local S = E.getState()
  return S and S.phase == "PLAY" and not E.player().ai and not UIS.busy
end

-- ---------------------------------------------------------------- azioni
local refresh
local function after(sow)
  local S = E.getState()
  local path = nil
  for _, f in ipairs(S.fx) do if f.t == "sow" then path = f.path end end
  -- messaggi
  for i = lastLog + 1, #S.log do
    local l = S.log[i]
    local col = (l.c == "bad") and { 1, 0.45, 0.4 } or ((l.c == "gold") and { 1, 0.85, 0.4 } or { 0.8, 0.88, 1 })
    printToAll(T(l.m), col)
  end
  lastLog = #S.log
  for _, f in ipairs(S.fx) do
    if f.t == "meltdown" then broadcastToAll(L("MELTDOWN! La mente di Nemo crolla.", "MELTDOWN! Nemo's mind collapses.", "MELTDOWN! Nemos sinne kollapsar."), { 1, 0.3, 0.3 })
    elseif f.t == "maelstrom" then broadcastToAll(L("Un Maelstrom emerge in fondo al fiume!", "A Maelstrom emerges at the end of the River!", "En Maelstrom dyker upp i slutet av Floden!"), { 0.6, 0.85, 1 })
    elseif f.t == "turn" and S.mode ~= "solo" then broadcastToAll(L("Tocca a ", "Turn: ", "Tur: ") .. E.who(E.player()), { 1, 0.85, 0.45 }) end
  end
  S.fx = {}
  UIS.sel = nil
  syncTable(path)
  refresh()
end

local function doAct(a)
  if E.act(a) then after() else broadcastToAll(L("Mossa non valida.", "Invalid move.", "Ogiltigt drag."), { 1, 0.5, 0.4 }) end
end
local function doChoose(v) if E.choose(v) then after() end end

-- ---------------------------------------------------------------- AI
local aiScheduled = false
local function aiTick()
  aiScheduled = false
  local S = E.getState()
  if not S or S.phase ~= "PLAY" or not E.player().ai then return end
  UIS.busy = true
  MIM_AI.maxDepth = UIS.strongAI and 3 or 2
  local d = MIM_AI.decide()
  if d.type == "choose" then E.choose(d.v) else E.act(d.a) end
  UIS.busy = false
  after()
end
local function scheduleAI()
  local S = E.getState()
  if aiScheduled or not S or S.phase ~= "PLAY" or not E.player().ai then return end
  aiScheduled = true
  Wait.time(aiTick, 1.4)
end

-- ---------------------------------------------------------------- pulsanti di gioco
local function refreshButtons()
  for _, k in ipairs({ "naut", "eq", "sea" }) do local h = host(k); if h then h.clearButtons() end end
  BTN_N = 0
  local S = E.getState()
  if not S or not GEO.ready then return end
  local nb, eb, sb = host("naut"), host("eq"), host("sea")
  local R = GEO.naut.w * 0.072
  local P = S.pending
  local hum = human()
  -- un pulsante sopra la scritta di ogni camera; cliccandolo si aprono le azioni di quella camera
  local LABEL = { INNOVATE = { 0.250, 0.130 }, ATTACK = { 0.752, 0.130 }, NAVIGATE = { 0.104, 0.870 }, EXPLORE = { 0.637, 0.872 }, REVOLUTION = { 0.893, 0.870 } }
  local function bp(f) return { x = GEO.naut.cx + (f[1] - 0.5) * GEO.naut.w, z = GEO.naut.cz - (f[2] - 0.5) * GEO.naut.h, y = GEO.naut.top + 0.35 } end
  local DARK = { color = { 0.06, 0.08, 0.1, 0.85 }, fc = { 0.75, 0.7, 0.55 }, w = 1500 }
  if UIS.chMenu and (not hum or P or UIS.sel) then UIS.chMenu = nil end
  for _, c in ipairs(CH) do
    local at = bp(LABEL[c])
    local pw = E.power(c)
    if hum and P and (P.kind == "BULB" or P.kind == "ADD_SAILOR" or P.kind == "LOSE_SAILOR") and E.contains(P.options, c) then
      local lab = (P.kind == "BULB") and L("+ LAMPADINA", "+ LIGHT BULB", "+ GLÖDLAMPA") or ((P.kind == "ADD_SAILOR") and L("+ MARINAIO", "+ SAILOR", "+ SJÖMAN") or L("- MARINAIO", "- SAILOR", "- SJÖMAN"))
      addButton(nb, at, lab, function() doChoose(c) end, { color = GOLD, fc = { 0.1, 0.07, 0.02 }, w = 1500 })
    elseif hum and not P and not UIS.sel then
      local open = (UIS.chMenu == c)
      addButton(nb, at, c .. " · " .. pw, function() UIS.chMenu = (UIS.chMenu ~= c) and c or nil; refresh() end,
        { color = open and GOLD or { 0.11, 0.16, 0.23, 0.95 }, fc = open and { 0.1, 0.07, 0.02 } or nil, w = 1500,
          tip = L("Azioni della camera ", "Actions of the chamber ", "Kammarens handlingar ") .. c })
      if open then
        -- voci del menu, verso il centro della plancia
        local dir = (LABEL[c][2] < 0.5) and -1 or 1          -- in alto: verso il basso; in basso: verso l'alto
        local items = {}
        local S2 = S
        if c == "NAVIGATE" then
          local ok = (S2.mode == "solo") and #E.navStepTargets({ { S2.naut.r, S2.naut.c } }) > 0 or #E.navTargets() > 0
          items[#items + 1] = { L("NAVIGA", "NAVIGATE", "NAVIGERA") .. " (" .. pw .. ")", ok and function() UIS.chMenu = nil; mimNav() end }
        end
        if c == "ATTACK" then
          local at2 = E.attackTargets()
          items[#items + 1] = { L("ATTACCA", "ATTACK", "ATTACKERA") .. " (" .. pw .. " vs " .. E.shield() .. ")", (#at2 > 0) and function() UIS.chMenu = nil; mimAttack() end }
        end
        local id = E.cardAt(S2.naut.r, S2.naut.c)
        if id and E.card(id).type == c then
          local k = E.reclaimCheck()
          items[#items + 1] = { L("RECLAMA ", "RECLAIM ", "ÅTERTA ") .. pw .. "/" .. E.requirement(S2.naut.r, S2.naut.c), k.ok and function() UIS.chMenu = nil; doAct({ t = "RECLAIM" }) end, (not k.ok) and T(k.why) or nil }
        end
        if S2.ch[c].s > 0 then
          items[#items + 1] = { L("RIPOSA (ridistribuisci)", "REST (redistribute)", "VILA (omfördela)"), function() UIS.chMenu = nil; doAct({ t = "REST", ch = c }) end }
        end
        items[#items + 1] = { "✕", function() UIS.chMenu = nil; refresh() end }
        for i, it in ipairs(items) do
          local p = { x = at.x, z = at.z + dir * 1.35 * i, y = at.y }
          if it[2] then addButton(nb, p, it[1], it[2], { color = GREEN, fc = { 1, 1, 1 }, w = 1900, tip = it[3] })
          else addButton(nb, p, it[1], nil, { color = { 0.25, 0.25, 0.25, 0.9 }, fc = { 0.7, 0.7, 0.7 }, w = 1900, tip = it[3] }) end
        end
      end
    else
      addButton(nb, at, c .. " · " .. pw, nil, DARK)
    end
  end
  if not hum then return end
  if P and P.kind == "QUADRANT" then
    for _, q in ipairs(P.options) do
      local a = math.rad(({ NE = -45, SE = 45, SW = 135, NW = -135 })[q]); local r = 0.0804 * GEO.eq.w
      local c = { x = GEO.eq.cx + (0.4955 - 0.5) * GEO.eq.w, z = GEO.eq.cz - (0.4318 - 0.5) * GEO.eq.h, y = GEO.eq.top }
      addButton(eb, { x = c.x + r * math.cos(a), z = c.z - r * math.sin(a), y = c.y + 0.3 }, q, function() doChoose(q) end, { tip = ({ NE = "Revenge", SE = "Revolution", SW = "Technology", NW = "Voyage" })[q], color = GOLD, fc = { 0.1, 0.07, 0.02 }, w = 700, h = 500, fs = 260 })
    end
  elseif P and P.kind == "NEM_SINK" then
    for _, o in ipairs(P.options) do
      addButton(sb, { x = -0.24 + 5.92 * o[2], z = (o[1] == "N") and 8.35 or 0.8, y = GEO.sea.top + 1.1 }, L("AFFONDA", "SINK", "SÄNK"), function() doChoose(o) end, { color = GOLD, fc = { 0.1, 0.07, 0.02 }, w = 1100 })
    end
  elseif not P and UIS.sel == "NAV" then
    for _, t in ipairs(E.navTargets()) do
      addButton(sb, { x = -3.2 + 5.92 * t.c, z = ({ 12.1, 4.6, -3.0 })[t.r + 1] + 0.6, y = GEO.sea.top + 0.9 }, "GO " .. t.d, function() doAct({ t = "NAV", r = t.r, c = t.c }) end, { color = GREEN, fc = { 1, 1, 1 }, w = 1000, h = 520, fs = 280 })
    end
  elseif not P and type(UIS.sel) == "table" and UIS.sel.kind == "PATH" then
    local ARW = { N = "▲", E = "▶", S = "▼", W = "◀" }
    for _, t in ipairs(E.navStepTargets(UIS.sel.path)) do
      addButton(sb, { x = -3.2 + 5.92 * t.c, z = ({ 12.1, 4.6, -3.0 })[t.r + 1] + 0.6, y = GEO.sea.top + 0.9 }, ARW[t.dir] or t.dir, function()
        table.insert(UIS.sel.path, { t.r, t.c }); refresh()
      end, { color = GREEN, fc = { 1, 1, 1 }, w = 700, h = 560, fs = 360 })
    end
    -- numeri dei passi già scelti
    for i = 2, #UIS.sel.path do
      local p = UIS.sel.path[i]
      addButton(sb, { x = -3.2 + 5.92 * p[2] - 1.2, z = ({ 12.1, 4.6, -3.0 })[p[1] + 1] - 1.6, y = GEO.sea.top + 0.9 }, tostring(i - 1), nil, { color = { 0.5, 0.3, 0.7, 0.95 }, fc = { 1, 1, 1 }, w = 380, h = 380, fs = 260 })
    end
  elseif not P and UIS.sel == "ATTACK" then
    for _, o in ipairs(E.attackTargets()) do
      addButton(sb, { x = -0.24 + 5.92 * o[2], z = (o[1] == "N") and 8.35 or 0.8, y = GEO.sea.top + 1.1 }, L("ATTACCA", "ATTACK", "ATTACKERA"), function() UIS.sel = nil; doAct({ t = "ATTACK", route = o[1], s = o[2] }) end, { color = { 0.6, 0.12, 0.1, 0.97 }, fc = { 1, 1, 1 }, w = 1200 })
    end
  end
end

-- ---------------------------------------------------------------- pannello (XML)
local function btn(id, text, onClick, o)
  o = o or {}
  return string.format('<Button id="%s" onClick="%s" interactable="%s" fontSize="%d" preferredHeight="%d" flexibleHeight="0" color="%s" textColor="%s" tooltip="%s" tooltipPosition="Left">%s</Button>',
    id, onClick, o.off and "false" or "true", o.fs or 15, o.h or 30, o.off and "#26282b" or (o.color or "#1c2a3a"), o.off and "#77736a" or (o.tc or "#efd98c"), xmlEsc(o.tip or ""), xmlEsc(text))
end
local function txt(s, o)
  o = o or {}
  return string.format('<Text fontSize="%d" color="%s" alignment="%s" fontStyle="%s" flexibleHeight="0">%s</Text>', o.fs or 14, o.color or "#e8e2cc", o.align or "MiddleLeft", o.style or "Normal", xmlEsc(s))
end
local CHAR_NAME = { ARONNAX = "Dr. Aronnax", NED = "Ned Land", CONSEIL = "Conseil", EGO = "Nemo's Ego" }

local function setupXml()
  local s = UIS.setup
  local h = {}
  h[#h + 1] = txt(L("NUOVA PARTITA", "NEW GAME", "NYTT SPEL"), { fs = 16, style = "Bold", color = "#efd98c" })
  h[#h + 1] = '<HorizontalLayout spacing="4" preferredHeight="32" flexibleHeight="0">' ..
    btn("m1", L("2-3 giocatori", "2-3 players", "2-3 spelare"), "mimMode(multi)", { color = s.mode == "multi" and "#7a5a1a" or nil }) ..
    btn("m2", L("4 a squadre", "4 in teams", "4 i lag"), "mimMode(team)", { color = s.mode == "team" and "#7a5a1a" or nil }) ..
    btn("m3", L("Solitario", "Solo", "Solo"), "mimMode(solo)", { color = s.mode == "solo" and "#7a5a1a" or nil }) .. '</HorizontalLayout>'
  if s.mode == "solo" then
    h[#h + 1] = txt(L("Sei Nemo contro la sua Nemesis: si vince solo nel Maelstrom, con più simboli Fate. Un Meltdown è la sconfitta.",
      "You are Nemo against his Nemesis: you can only win in the Maelstrom, with more Fate symbols. A Meltdown means defeat.",
      "Du är Nemo mot sin Nemesis: du kan bara vinna i Maelstrom, med fler Ödessymboler. En Meltdown betyder nederlag."), { fs = 13 })
  else
    for _, c in ipairs(E.CHAR_ORDER) do
      local v = s.seats[c]
      if s.mode == "team" and v == "off" then v = "ai"; s.seats[c] = "ai" end
      local lab = (v == "human") and L("Umano", "Human", "Människa") or ((v == "ai") and "AI" or L("— fuori —", "— out —", "— ute —"))
      local team = ""
      if s.mode == "team" then team = (c == "ARONNAX" or c == "CONSEIL") and "  [A]" or "  [B]" end
      h[#h + 1] = '<HorizontalLayout spacing="4" preferredHeight="30" flexibleHeight="0">' .. txt(CHAR_NAME[c] .. team, { fs = 14 }) ..
        btn("s" .. c, lab, "mimSeat(" .. c .. ")", { color = (v == "human") and "#245a33" or ((v == "ai") and "#2a3a5a" or "#333333") }) .. '</HorizontalLayout>'
    end
    if s.mode == "team" then h[#h + 1] = txt(L("Squadra A: Aronnax + Conseil · Squadra B: Ned + Ego", "Team A: Aronnax + Conseil · Team B: Ned + Ego", "Lag A: Aronnax + Conseil · Lag B: Ned + Ego"), { fs = 12, color = "#b8b09a" }) end
  end
  h[#h + 1] = '<HorizontalLayout spacing="4" preferredHeight="30" flexibleHeight="0">' ..
    btn("ai", UIS.strongAI and L("AI forte (più lenta)", "Strong AI (slower)", "Stark AI (långsammare)") or L("AI normale", "Normal AI", "Normal AI"), "mimToggleAI", { color = "#2a3a5a" }) .. '</HorizontalLayout>'
  h[#h + 1] = btn("start", L("INIZIA", "START", "STARTA"), "mimStart", { color = "#7a5a1a", h = 38, fs = 18 })
  return table.concat(h, "\n")
end

local function condLine(p)
  local ch = E.CHARS[p.char]; local parts = {}
  for _, c in ipairs(ch.conds) do parts[#parts + 1] = (E.condMet(c) and "✓ " or "✗ ") .. string.sub(c, 1, 1) .. string.lower(string.sub(c, 2, 3)) end
  parts[#parts + 1] = (E.inHalf(ch.half) and "✓ " or "✗ ") .. "Eq " .. ch.half
  return table.concat(parts, "  ")
end

local function gameXml()
  local S = E.getState(); local h = {}
  local cmp = function(a, b) return a .. ((a > b) and " > " or ((a < b) and " < " or " = ")) .. b end
  if S.phase == "END" then
    local r = S.result; local msg
    if r.solo then
      if r.win == "tie" then msg = L("Pareggio.", "A tie.", "Oavgjort.")
      elseif r.win then msg = L("Vittoria! Nemo domina il suo passato.", "Victory! Nemo masters his past.", "Seger! Nemo bemästrar sitt förflutna.")
      else msg = (r.why == "Meltdown") and L("Sconfitta: Meltdown.", "Defeat: Meltdown.", "Nederlag: Meltdown.") or L("Vince la Nemesis.", "The Nemesis wins.", "Nemesis vinner.") end
      if r.maelstrom then msg = msg .. "  " .. L("Fate: Nemo ", "Fate: Nemo ", "Öde: Nemo ") .. r.me .. " – Nemesis " .. r.nem end
    else
      local names = {}; for _, i in ipairs(r.winners) do names[#names + 1] = E.who(S.players[i + 1]) end
      msg = L("Vince ", "Winner: ", "Vinnare: ") .. table.concat(names, " + ") .. (r.declare and L(" (vittoria dichiarata)", " (declared victory)", " (utropad seger)") or " (Maelstrom)")
      if r.maelstrom then
        local tt = (r.type == "K") and "⌘" or ((r.type == "A") and "Ⓐ" or L("tutti i simboli", "all symbols", "alla symboler"))
        msg = msg .. "\n" .. L("Conta: ", "Count: ", "Räkning: ") .. tt
        for _, x in ipairs(r.table) do
          local nm = {}; for _, m in ipairs(x.members) do nm[#nm + 1] = E.who(S.players[m + 1]) end
          msg = msg .. "\n  " .. table.concat(nm, " + ") .. ": Fate " .. x.fate .. ", " .. L("memorie ", "memories ", "minnen ") .. x.n
        end
      end
    end
    h[#h + 1] = txt(L("FINE PARTITA", "GAME OVER", "SPELET ÄR SLUT"), { fs = 17, style = "Bold", color = "#efd98c" })
    h[#h + 1] = txt(msg, { fs = 14 })
    h[#h + 1] = btn("again", L("Nuova partita", "New game", "Nytt spel"), "mimNewSetup", { color = "#7a5a1a", h = 34 })
    return table.concat(h, "\n")
  end
  local p = E.player()
  local dots = string.rep("●", S.actions) .. string.rep("○", 3 - S.actions)
  h[#h + 1] = txt(L("Round ", "Round ", "Runda ") .. S.round .. " · " .. E.who(p) .. (p.ai and " (AI)" or "") .. "  " .. dots, { fs = 16, style = "Bold", color = "#efd98c" })
  if S.mode ~= "solo" then
    for _, q in ipairs(S.players) do
      local mark = (q == p) and "▶ " or "   "
      local team = (S.mode == "team") and (((q.team == 0) and " [A]" or " [B]")) or ""
      h[#h + 1] = txt(mark .. E.who(q) .. team .. " · " .. #q.cards .. L(" mem.", " mem.", " minn.") .. "   " .. condLine(q), { fs = 12, color = E.canWin(q) and "#9be08f" or "#d8d2bc" })
    end
  else
    h[#h + 1] = txt(L("Memorie: Nemo ", "Memories: Nemo ", "Minnen: Nemo ") .. #S.players[1].cards .. " · Nemesis " .. #S.nemLoot, { fs = 12 })
  end
  h[#h + 1] = txt("Voyage " .. cmp(S.chest, E.shipsAfloat()) .. " · Revenge " .. cmp(S.wrecks, E.totalBulbs()) .. " · Technology " .. cmp(E.totalBulbs(), S.wrecks) .. " · Revolution " .. cmp(E.uprising(), E.shipsAfloat()), { fs = 12, color = "#b8b09a" })
  h[#h + 1] = txt(L("Scudo navi ", "Warship shield ", "Sköld ") .. E.shield() .. " · Mind " .. (S.mind.q and (S.mind.q .. " " .. S.mind.ring) or L("centro", "centre", "mitten")) .. ((S.mind.ring == 3) and L("  ⚠ bordo!", "  ⚠ edge!", "  ⚠ kanten!") or ""), { fs = 12, color = "#b8b09a" })
  -- comandi
  local P = S.pending
  if p.ai then
    h[#h + 1] = txt(L("L'AI sta pensando…", "The AI is thinking…", "AI:n tänker…"), { fs = 14, color = "#9fc3ff" })
  elseif P then
    local q = {
      BULB = L("Scegli la camera per la lampadina (pulsanti sul Nautilus).", "Choose the chamber for the Light Bulb (buttons on the Nautilus).", "Välj kammare för glödlampan (knappar på Nautilus)."),
      ADD_SAILOR = L("Scegli dove aggiungere un marinaio.", "Choose where to add a Sailor.", "Välj var en sjöman läggs till."),
      LOSE_SAILOR = L("Scegli da quale camera perdere un marinaio.", "Choose which chamber loses a Sailor.", "Välj vilken kammare som förlorar en sjöman."),
      QUADRANT = L("Il Mind token è al centro: scegli il quadrante (pulsanti sull'Equilibrio).", "The Mind token is in the centre: choose the quadrant (buttons on the Equilibrium).", "Mind-token är i mitten: välj kvadrant (knappar på Jämvikten)."),
      ROUTE = L("Su quale rotta entra la nave?", "Which route does the Warship enter?", "Vilken rutt går krigsskeppet in på?"),
      NEM_SINK = L("La Nemesis affonda una nave: scegli quale.", "The Nemesis sinks a Warship: choose which.", "Nemesis sänker ett krigsskepp: välj vilket."),
    }
    h[#h + 1] = txt(q[P.kind] or P.kind, { fs = 14, color = "#ffd27a" })
    if P.kind == "ROUTE" then
      h[#h + 1] = '<HorizontalLayout spacing="4" preferredHeight="32" flexibleHeight="0">' .. btn("rN", L("Rotta nord", "North route", "Norra rutten"), "mimRoute(N)", { color = "#7a5a1a" }) .. btn("rS", L("Rotta sud", "South route", "Södra rutten"), "mimRoute(S)", { color = "#7a5a1a" }) .. '</HorizontalLayout>'
    end
  elseif UIS.sel then
    local m = (UIS.sel == "NAV") and L("Scegli la destinazione: pulsanti GO sulle carte.", "Choose the destination: GO buttons on the cards.", "Välj mål: GO-knappar på korten.")
      or ((UIS.sel == "ATTACK") and L("Scegli la nave da attaccare.", "Choose the Warship to attack.", "Välj krigsskepp att attackera.")
      or L("Percorso passo per passo con le frecce, poi «Fermati qui». Passi: ", "Pick the route step by step with the arrows, then “Stop here”. Steps: ", "Välj rutten steg för steg med pilarna, sedan ”Stanna här”. Steg: ") .. (#UIS.sel.path - 1) .. "/" .. E.power("NAVIGATE"))
    h[#h + 1] = txt(m, { fs = 14, color = "#ffd27a" })
    local row = '<HorizontalLayout spacing="4" preferredHeight="32" flexibleHeight="0">'
    if type(UIS.sel) == "table" then row = row .. btn("stop", L("Fermati qui", "Stop here", "Stanna här"), "mimStop", { color = "#245a33", off = #UIS.sel.path < 2 }) .. btn("back", L("Indietro", "Back", "Tillbaka"), "mimStepBack", { off = #UIS.sel.path < 2 }) end
    h[#h + 1] = row .. btn("cancel", L("Annulla", "Cancel", "Avbryt"), "mimCancel", { color = "#5a2a2a" }) .. '</HorizontalLayout>'
  else
    h[#h + 1] = txt(L("Clicca il nome di una camera sulla plancia del Nautilus per le sue azioni (Naviga, Attacca, Reclama, Riposa).", "Click a chamber name on the Nautilus board for its actions (Navigate, Attack, Reclaim, Rest).", "Klicka på en kammares namn på Nautilus-plancen för dess handlingar."), { fs = 12, color = "#ffd27a" })
    if E.canDeclare() then h[#h + 1] = btn("dec", L("DICHIARA VITTORIA", "DECLARE VICTORY", "UTROPA SEGER"), "mimDeclare", { color = "#7a5a1a", h = 36, fs = 17 }) end
  end
  if UIS.showLog then
    local lines = {}
    for i = math.max(1, #S.log - 5), #S.log do lines[#lines + 1] = "· " .. T(S.log[i].m) end
    h[#h + 1] = txt(table.concat(lines, "\n"), { fs = 11, color = "#a9b4c2", align = "UpperLeft" })
  end
  h[#h + 1] = '<HorizontalLayout spacing="4" preferredHeight="28" flexibleHeight="0">' .. btn("ng", L("Nuova partita", "New game", "Nytt spel"), "mimNewSetup", { fs = 12, h = 26 }) .. btn("lg", L("Registro", "Log", "Logg"), "mimToggleLog", { fs = 12, h = 26 }) .. '</HorizontalLayout>'
  return table.concat(h, "\n")
end

function refresh()
  local S = E.getState()
  local body
  if UIS.collapsed then body = ""
  elseif not S or UIS.inSetup then body = setupXml()
  else body = gameXml() end
  local head = '<HorizontalLayout spacing="3" preferredHeight="30" flexibleHeight="0">' ..
    txt("MOBILIS IN MOBILI", { fs = 15, style = "Bold", color = "#efd98c" }) ..
    btn("lit", "IT", "mimLang(it)", { fs = 12, h = 26, color = UIS.lang == "it" and "#7a5a1a" or nil }) ..
    btn("len", "EN", "mimLang(en)", { fs = 12, h = 26, color = UIS.lang == "en" and "#7a5a1a" or nil }) ..
    btn("lsv", "SV", "mimLang(sv)", { fs = 12, h = 26, color = UIS.lang == "sv" and "#7a5a1a" or nil }) ..
    btn("col", UIS.collapsed and "+" or "–", "mimCollapse", { fs = 14, h = 26 }) .. '</HorizontalLayout>'
  local xml = string.format([[
<Panel id="mimPanel" rectAlignment="MiddleRight" offsetXY="-10 20" width="400" height="%d" color="rgba(0.04,0.06,0.08,0.92)" outline="#c9a45c" outlineSize="1 1" allowDragging="true" returnToOriginalPositionWhenReleased="false">
  <VerticalLayout padding="8 8 8 8" spacing="5" childForceExpandHeight="false" childForceExpandWidth="true">
%s
%s
    <Panel flexibleHeight="1"></Panel>
  </VerticalLayout>
</Panel>]], UIS.collapsed and 46 or 540, head, body)
  UI.setXml(xml)
  refreshButtons()
  scheduleAI()
end

-- ---------------------------------------------------------------- callback del pannello
function mimLang(p, v) UIS.lang = v; refresh() end
function mimCollapse() UIS.collapsed = not UIS.collapsed; refresh() end
function mimToggleLog() UIS.showLog = not UIS.showLog; refresh() end
function mimToggleAI() UIS.strongAI = not UIS.strongAI; refresh() end
function mimMode(p, v) UIS.setup.mode = v; refresh() end
function mimSeat(p, c)
  local s = UIS.setup.seats; local order = { human = "ai", ai = "off", off = "human" }
  if UIS.setup.mode == "team" then order = { human = "ai", ai = "human", off = "human" } end
  s[c] = order[s[c]] or "human"; refresh()
end
function mimNewSetup() UIS.inSetup = true; UIS.sel = nil; refresh() end
function mimStart(player)
  local s = UIS.setup; local players = {}
  if s.mode ~= "solo" then
    for _, c in ipairs(E.CHAR_ORDER) do if s.seats[c] ~= "off" then players[#players + 1] = { char = c, ai = (s.seats[c] == "ai") } end end
    local hum = false; for _, p in ipairs(players) do if not p.ai then hum = true end end
    if s.mode == "team" and #players ~= 4 then broadcastToAll(L("Le squadre servono 4 personaggi.", "Teams need 4 characters.", "Lag behöver 4 karaktärer."), { 1, 0.5, 0.4 }); return end
    if s.mode == "multi" and (#players < 2 or #players > 3) then broadcastToAll(L("Scegli 2 o 3 personaggi (per 4 usa le squadre).", "Choose 2 or 3 characters (for 4 use teams).", "Välj 2 eller 3 karaktärer (för 4, använd lag)."), { 1, 0.5, 0.4 }); return end
    if not hum then broadcastToAll(L("Almeno un giocatore deve essere umano.", "At least one player must be human.", "Minst en spelare måste vara människa."), { 1, 0.5, 0.4 }); return end
  end
  UIS.inSetup = false; UIS.sel = nil
  clearPieces()
  math.randomseed(os.time())
  E.newGame({ mode = s.mode, players = players })
  lastLog = 0
  Wait.frames(function() after() end, 2)
end
function mimNav()
  local S = E.getState(); if not human() then return end
  if S.mode == "solo" then UIS.sel = { kind = "PATH", path = { { S.naut.r, S.naut.c } } } else UIS.sel = "NAV" end
  refresh()
end
function mimStop() if type(UIS.sel) == "table" and #UIS.sel.path >= 2 then local p = UIS.sel.path; UIS.sel = nil; doAct({ t = "NAVPATH", path = p }) end end
function mimStepBack() if type(UIS.sel) == "table" and #UIS.sel.path >= 2 then table.remove(UIS.sel.path); refresh() end end
function mimCancel() UIS.sel = nil; refresh() end
function mimReclaim() if human() then doAct({ t = "RECLAIM" }) end end
function mimAttack()
  if not human() then return end
  local at = E.attackTargets()
  if #at == 1 then doAct({ t = "ATTACK", route = at[1][1], s = at[1][2] }) elseif #at > 1 then UIS.sel = "ATTACK"; refresh() end
end
function mimDeclare() if human() then doAct({ t = "DECLARE" }) end end
function mimRoute(p, v) if human() then doChoose(v) end end

-- ---------------------------------------------------------------- salvataggio
function onSave()
  local S = E.getState()
  local keep = nil
  if S then
    keep = E.clone(S); keep.fx = {}
    local lg = {}; for i = math.max(1, #S.log - 30), #S.log do lg[#lg + 1] = S.log[i] end
    keep.log = lg
  end
  return JSON.encode({ v = 1, S = keep, ui = { lang = UIS.lang, setup = UIS.setup, strongAI = UIS.strongAI, collapsed = UIS.collapsed } })
end

-- JSON di TTS: tabelle vuote e chiavi numeriche tornano come liste; ricompone lo stato
local function fixState(S)
  if not S then return nil end
  S.players = S.players or {}
  for _, p in ipairs(S.players) do p.cards = p.cards or {} end
  S.queue = S.queue or {}; S.log = S.log or {}; S.fx = {}; S.nemLoot = S.nemLoot or {}; S.discard = S.discard or {}
  for _, r in ipairs(S.rows) do r.cards = r.cards or {}; r.stack = r.stack or {} end
  S.mind = S.mind or { ring = 0 }
  return S
end

function onLoad(saved)
  local data = nil
  if saved and saved ~= "" then pcall(function() data = JSON.decode(saved) end) end
  if data and data.ui then
    UIS.lang = data.ui.lang or UIS.lang; UIS.setup = data.ui.setup or UIS.setup; UIS.strongAI = data.ui.strongAI or false; UIS.collapsed = data.ui.collapsed or false
  end
  if data and data.S then E.setState(fixState(data.S)); lastLog = #E.getState().log else UIS.inSetup = true end
  rescan()
  fitBoards(function()
    if E.getState() then syncTable() end
    refresh()
  end)
  refresh()
end
