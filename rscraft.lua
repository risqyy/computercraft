-- ============================================================
--  RS Crafting - Bestand & Dauer-Crafting AN/AUS
--  CC:Tweaked + Advanced Peripherals (RS Bridge) + Refined Storage
--
--  Solange eine Zeile auf AN steht, startet das Programm im
--  Refined Storage einen Crafting-Auftrag (z.B. 1000 Stueck).
--  Ist er fertig, kommt sofort der naechste - bis AUS.
-- ============================================================

-- ---------- Fluessigkeiten ----------
-- Redstone-Ausgang (per Wired Modem / am Computer):
--   rs = { side = "back" }                                  -> Seite am Computer
--   rs = { side = "back", color = colors.red }              -> Bundled Cable, Farbe
--   rs = { relay = "redstone_relay_0" }                     -> Redstone Relay (alle Seiten)
--   rs = { relay = "redstone_relay_0", side = "top" }       -> Redstone Relay, nur eine Seite
--   rs = { relay = "redstoneIntegrator_0", side = "top" }   -> Redstone Integrator (gleich)
--
-- Autocraft statt Redstone:
--   craft = 5   -> solange AN: 5 Buckets anfordern, wenn fertig erneut
--                  (bestellt nur, wenn alle depends ueber ihrem min liegen)
--   craftItem = { name = "...", label = "Sodium", count = 8 }
--                -> statt der Fluessigkeit dieses Item bestellen (Fluessigkeit ist Nebenprodukt)
--
-- Ohne rs und ohne craft: nur Bestand anzeigen, keine Buttons.
-- item = true  -> Item statt Fluessigkeit (Anzeige in Stueck)
--
-- depends = Zutaten in der Spalte "Depends" (eine oder mehrere):
--   { name = "...", label = "Salz", item = true, min = 64 }
--   item = true fuer Items, sonst Fluessigkeit. min = darunter wird es rot.
--   hidden = true -> nicht anzeigen, nur fuer die Wartepruefung nutzen
-- on = true -> beim allerersten Start schon AN (danach zaehlt der gespeicherte Zustand)
local FLUIDS = {
  -- Alle: immer 1000 Stueck pro Auftrag, solange AN.
  -- Ohne min: fehlt Essenz, meldet RS "fehlende Zutaten" -> Zeile wird orange und
  -- versucht es alle 10 s erneut. Mit min wartet sie schon vorher.
  -- Gold: 8 Essenz -> 4 Ingots, also 2000 Essenz pro 1000 Gold.
  { name = "minecraft:gold_ingot", label = "Gold Ingot", item = true, on = true,
    craftItem = { name = "minecraft:gold_ingot", label = "Gold Ingot", count = 1000 },
    depends = { { name = "mysticalagriculture:gold_essence", label = "Ess.", item = true, min = 2000 } } },
  { name = "minecraft:iron_ingot", label = "Iron Ingot", item = true, on = true,
    craftItem = { name = "minecraft:iron_ingot", label = "Iron Ingot", count = 1000 },
    depends = { { name = "mysticalagriculture:iron_essence", label = "Ess.", item = true } } },
  { name = "alltheores:steel_ingot", label = "Steel Ingot", item = true, on = true,
    craftItem = { name = "alltheores:steel_ingot", label = "Steel Ingot", count = 1000 },
    depends = { { name = "mysticalagriculture:steel_essence", label = "Ess.", item = true } } },
  { name = "alltheores:lead_ingot", label = "Lead Ingot", item = true, on = true,
    craftItem = { name = "alltheores:lead_ingot", label = "Lead Ingot", count = 1000 },
    depends = { { name = "mysticalagriculture:lead_essence", label = "Ess.", item = true } } },
  { name = "minecraft:diamond", label = "Diamond", item = true, on = true,
    craftItem = { name = "minecraft:diamond", label = "Diamond", count = 1000 },
    depends = { { name = "mysticalagriculture:diamond_essence", label = "Ess.", item = true } } },
  { name = "minecraft:redstone", label = "Redstone", item = true, on = true,
    craftItem = { name = "minecraft:redstone", label = "Redstone", count = 1000 },
    depends = { { name = "mysticalagriculture:redstone_essence", label = "Ess.", item = true } } },
  { name = "minecraft:glowstone_dust", label = "Glowstone Dust", item = true, on = true,
    craftItem = { name = "minecraft:glowstone_dust", label = "Glowstone Dust", count = 1000 },
    depends = { { name = "mysticalagriculture:glowstone_essence", label = "Ess.", item = true } } },
  { name = "minecraft:coal", label = "Coal", item = true, on = true,
    craftItem = { name = "minecraft:coal", label = "Coal", count = 1000 },
    depends = { { name = "mysticalagriculture:coal_essence", label = "Ess.", item = true } } },
}

local PROTOCOL = "rsctl"

-- ---------- Einstellungen ----------
local MONITOR_SIDE  = nil    -- nil = Monitor suchen; ohne Monitor laeuft alles im Computer-Bildschirm
local TEXT_SCALE    = nil    -- 0.5 bis 5 in 0.5er-Schritten, nil = automatisch
local MB_PER_BUCKET = 1000   -- Forge/NeoForge: 1000 mB. (Fabric: 81000)
local REFRESH       = 2      -- Sekunden zwischen Updates
local INVERT        = false  -- true = Signal AUS bedeutet Produktion AN
local STATE_FILE    = "rscraft.state"
local CRAFT_GRACE   = 5      -- Sek. nach einer Anforderung, bis "fertig" geprueft wird
local CRAFT_RETRY   = 10     -- Sek. Wartezeit nach einem Fehler

-- ---------- Peripherie ----------
local mon = MONITOR_SIDE and peripheral.wrap(MONITOR_SIDE) or peripheral.find("monitor")
local headless = false
if mon then
  MONITOR_SIDE = peripheral.getName(mon)
else
  -- kein Monitor: Tabelle im Computer selbst anzeigen, Klick mit der Maus
  mon, headless = term.current(), true
end

local bridge = peripheral.find("rsBridge") or peripheral.find("rs_bridge")
if not bridge then error("Keine RS Bridge gefunden (am Computer oder per Wired Modem anschliessen)", 0) end

-- Wireless Modem ist optional (nur fuer receiver.lua noetig)
local wireless = peripheral.find("modem", function(_, m) return m.isWireless() end)
if wireless then rednet.open(peripheral.getName(wireless)) end

for _, f in ipairs(FLUIDS) do
  local rname = f.rs and (f.rs.relay or f.rs.integrator)
  if rname then
    f.integ = peripheral.wrap(rname)
    if not f.integ then error("'" .. rname .. "' nicht gefunden (Wired Modem aktiviert?)", 0) end
  end
end

-- ---------- Layout ----------
local MIN_W = 40
local function autoScale()
  if headless then return end
  if TEXT_SCALE then mon.setTextScale(TEXT_SCALE); return end
  local need = #FLUIDS + 5
  for _, s in ipairs({ 2, 1.5, 1, 0.5 }) do
    mon.setTextScale(s)
    local w, h = mon.getSize()
    if w >= MIN_W and h >= need then return end
  end
end
autoScale()

-- ---------- Zustand ----------
local state = {}  -- [name] = true/false

local function loadState()
  if fs.exists(STATE_FILE) then
    local f = fs.open(STATE_FILE, "r")
    local t = textutils.unserialize(f.readAll())
    f.close()
    if type(t) == "table" then state = t end
  end
  for _, f in ipairs(FLUIDS) do
    if state[f.name] == nil and f.on then state[f.name] = true end
  end
end

local function saveState()
  local f = fs.open(STATE_FILE, "w")
  f.write(textutils.serialize(state))
  f.close()
end

-- Status an alle Empfaenger senden
local function broadcast()
  if not wireless then return end
  local msg = {}
  for _, f in ipairs(FLUIDS) do msg[f.name] = state[f.name] == true end
  rednet.broadcast(msg, PROTOCOL)
end

-- alle Redstone-Ausgaenge setzen (Bundled-Farben pro Seite zusammenfassen)
local function applyOutputs()
  broadcast()
  local bundled = {}
  for _, f in ipairs(FLUIDS) do
    local on = state[f.name] == true
    if INVERT then on = not on end
    if not f.rs then
      -- nur per Funk
    elseif f.integ then
      if f.rs.side then
        f.integ.setOutput(f.rs.side, on)
      else
        for _, side in ipairs(redstone.getSides()) do f.integ.setOutput(side, on) end
      end
    elseif f.rs.color then
      bundled[f.rs.side] = bundled[f.rs.side] or 0
      if on then bundled[f.rs.side] = colors.combine(bundled[f.rs.side], f.rs.color) end
    else
      redstone.setOutput(f.rs.side, on)
    end
  end
  for side, mask in pairs(bundled) do
    redstone.setBundledOutput(side, mask)
  end
end

local function setRunning(f, on)
  state[f.name] = on
  saveState()
  applyOutputs()
end

local amounts, connected = {}, false  -- ME-Bestaende

-- ---------- Log im Computer-Terminal ----------
local LOG_FILE = "rscraft.log"
local function log(text)
  local line = "[" .. textutils.formatTime(os.time(), true) .. "] " .. text
  if headless then
    -- Bildschirm zeigt die Tabelle, Log geht in eine Datei
    local f = fs.open(LOG_FILE, fs.exists(LOG_FILE) and "a" or "w")
    f.writeLine(line)
    f.close()
  else
    print(line)
  end
end

-- ---------- ME-Autocraft ----------
local function isCrafting(f)
  if not bridge.isFluidCrafting then return nil end
  local ok, r = pcall(bridge.isFluidCrafting, { name = f.name })
  if ok then return r == true end
  return nil
end

local function jobCall(job, fn)
  if type(job) ~= "table" or not job[fn] then return nil end
  local ok, r = pcall(job[fn])
  if ok then return r end
  return nil
end

local function handleCraft(f)
  if not (f.craft or f.craftItem) then return end
  local now = os.clock()
  if state[f.name] ~= true then
    f.busy, f.err, f.waiting = false, nil, false
    return
  end

  -- laufenden Auftrag ueberwachen (AP 0.8+: craftFluid liefert ein Job-Objekt)
  if f.job then
    local msg = jobCall(f.job, "getDebugMessage")
    if msg and msg ~= f.lastMsg then
      log(f.label .. ": " .. tostring(msg))
      f.lastMsg = msg
    end
    if jobCall(f.job, "hasErrorOccurred") or jobCall(f.job, "isCalculationNotSuccessful") then
      f.job, f.busy = nil, false
      f.nextTry = now + CRAFT_RETRY
      if tostring(msg):upper():find("MISSING") then
        -- nicht genug Zutaten: kein Fehler, einfach spaeter nochmal (orange)
        f.waiting, f.err = true, nil
      else
        f.err = tostring(msg or "Fehler")
      end
      return
    end
    if jobCall(f.job, "isDone") or jobCall(f.job, "isCanceled") then
      log(f.label .. ": Auftrag fertig")
      f.job, f.busy, f.err = nil, false, nil
      -- weiter unten sofort neu anfordern
    else
      f.busy = true
      return
    end
  elseif f.legacy then
    -- alte AP-Version ohne Job-Objekt: isFluidCrafting oder feste Wartezeit
    local crafting = isCrafting(f)
    if crafting == nil then crafting = f.lastReq ~= nil and now - f.lastReq < 60 end
    f.busy = crafting
    if crafting or (f.lastReq and now - f.lastReq < CRAFT_GRACE) then return end
  end

  if f.nextTry and now < f.nextTry then return end

  -- nur bestellen, wenn alle Zutaten ueber ihrem Minimum liegen
  for _, d in ipairs(f.depends or {}) do
    local n = amounts[d.name]
    if n == nil and not d.item and connected then n = 0 end
    if n ~= nil and d.min then
      local have = d.item and n or n / MB_PER_BUCKET
      if have < d.min then
        if not f.waiting then log(f.label .. ": wartet auf " .. d.label) end
        f.waiting, f.busy = true, false
        return
      end
    end
  end
  f.waiting = false

  -- was wird bestellt? Fluessigkeit selbst oder ein Item (z.B. Hauptprodukt)
  local fnName, req, what
  if f.craftItem then
    fnName = "craftItem"
    req  = { name = f.craftItem.name, count = f.craftItem.count, amount = f.craftItem.count }
    what = f.craftItem.count .. "x " .. (f.craftItem.label or f.craftItem.name)
  else
    fnName = "craftFluid"
    req  = { name = f.name, amount = f.craft * MB_PER_BUCKET, count = f.craft * MB_PER_BUCKET }
    what = f.craft .. " B"
  end
  if not bridge[fnName] then
    f.err = fnName .. " fehlt"
    log("FEHLER: RS Bridge hat keine Funktion " .. fnName)
    f.nextTry = now + 60
    return
  end
  local ok, res, err = pcall(bridge[fnName], req)
  if ok and type(res) == "table" then
    log(f.label .. ": " .. what .. " angefordert")
    f.job, f.lastMsg, f.legacy = res, nil, false
    f.lastReq, f.err, f.busy = now, nil, true
  elseif ok and res then
    log(f.label .. ": " .. what .. " angefordert (alte API)")
    f.legacy, f.lastReq, f.err, f.busy = true, now, nil, true
  else
    f.err = tostring(ok and (err or "keine CPU/Muster") or res)
    log(f.label .. ": FEHLER " .. f.err)
    f.nextTry = now + CRAFT_RETRY
  end
end

-- ---------- ME-Abfrage ----------

local function updateItems()
  local track = {}
  for _, f in ipairs(FLUIDS) do
    if f.item then track[#track + 1] = f end
    for _, d in ipairs(f.depends or {}) do
      if d.item then track[#track + 1] = d end
    end
  end
  for _, f in ipairs(track) do
    do
      local n
      if bridge.getItem then
        local ok, r = pcall(bridge.getItem, { name = f.name })
        if ok then
          n = type(r) == "table" and (r.count or r.amount or 0) or 0
          connected = true
        end
      end
      if n == nil then
        local lister = bridge.listItems or bridge.getItems
        if lister then
          local ok, list = pcall(lister)
          if ok and type(list) == "table" then
            n, connected = 0, true
            for _, it in pairs(list) do
              if it.name == f.name then n = n + (it.count or it.amount or 0) end
            end
          end
        end
      end
      amounts[f.name] = n
    end
  end
end

local function update()
  amounts, connected = {}, false
  local lister = bridge.listFluids or bridge.listFluid or bridge.getFluids
  if lister then
    local ok, list = pcall(lister)
    if ok and type(list) == "table" then
      connected = true
      for _, fl in pairs(list) do
        amounts[fl.name] = (amounts[fl.name] or 0) + (fl.amount or fl.count or 0)
      end
      return
    end
  end
  if bridge.getFluid then
    for _, f in ipairs(FLUIDS) do
      local ok, r = pcall(bridge.getFluid, { name = f.name })
      if ok then
        connected = true
        amounts[f.name] = type(r) == "table" and (r.amount or r.count or 0) or 0
      end
    end
  end
end

-- ---------- Zeichnen ----------
local function fill(x1, y1, x2, y2, bg)
  mon.setBackgroundColor(bg)
  local line = string.rep(" ", x2 - x1 + 1)
  for y = y1, y2 do mon.setCursorPos(x1, y); mon.write(line) end
end

local function put(x, y, text, fg, bg)
  mon.setCursorPos(x, y)
  mon.setTextColor(fg or colors.white)
  mon.setBackgroundColor(bg or colors.black)
  mon.write(text)
end

-- kurze Zahl ab 1000: 950 | 1,2k | 45,6M | 789G | 1,5T
local SUFFIX = { { 1e12, "T" }, { 1e9, "G" }, { 1e6, "M" }, { 1e3, "k" } }
local function short(n, dec)
  for _, s in ipairs(SUFFIX) do
    if n >= s[1] then
      local v = n / s[1]
      local txt = v >= 100 and string.format("%.0f", v) or string.format("%.1f", v)
      return (txt:gsub("%.", ",")) .. s[2]
    end
  end
  if dec then return (string.format("%.1f", n):gsub("%.", ",")) end
  return tostring(math.floor(n))
end

-- Fluessigkeit in Buckets: 42,5 B | 1,2k B | 3,4M B
local function fmt(mb)
  return short(mb / MB_PER_BUCKET, true) .. " B"
end

local buttons = {}


local function depText(d)
  local n = amounts[d.name]
  if n == nil and not d.item and connected then n = 0 end
  if n == nil then return d.label .. " ?", colors.red end
  local val = d.item and short(n) or (short(n / MB_PER_BUCKET) .. "B")
  local amountForMin = d.item and n or n / MB_PER_BUCKET
  local col = (d.min and amountForMin < d.min) and colors.red or colors.lightGray
  return d.label .. " " .. val, col
end

local function draw()
  local w, h = mon.getSize()
  mon.setBackgroundColor(colors.black)
  mon.clear()
  buttons = {}

  -- Kopf
  fill(1, 1, w, 1, colors.gray)
  local title = "RS Crafting"
  put(math.floor((w - #title) / 2) + 1, 1, title, colors.white, colors.gray)

  -- Spalten
  local btnW   = 4
  local offX   = w - btnW            -- AUS-Button
  local onX    = offX - btnW - 1     -- AN-Button
  local nameW  = 17
  local amtEnd = 2 + nameW + 10      -- Bestand rechtsbuendig bis hier
  local depX   = amtEnd + 3          -- Spalte Depends
  local depW   = onX - 2 - depX + 1

  put(2, 3, "Item", colors.lightGray)
  put(amtEnd - 6, 3, "Bestand", colors.lightGray)
  put(depX, 3, "Depends", colors.lightGray)
  put(onX, 3, "Prod.", colors.lightGray)
  put(2, 4, string.rep("-", w - 2), colors.gray)

  -- Zeilen (mit Leerzeile dazwischen, wenn Platz ist)
  local stride = (h - 6 >= #FLUIDS * 2) and 2 or 1
  for i, f in ipairs(FLUIDS) do
    local y = 5 + (i - 1) * stride
    if y > h - 2 then break end
    local on = state[f.name] == true

    -- Name: gelb = Auftrag laeuft, rot = Fehler beim Anfordern
    local nameCol = colors.white
    if (f.craft or f.craftItem) and on then
      nameCol = f.err and colors.red or (f.waiting and colors.orange)
        or (f.busy and colors.yellow or colors.white)
    end
    put(2, y, f.label:sub(1, nameW), nameCol)
    local amt
    if f.item then
      local n = amounts[f.name]
      amt = n and (short(n) .. " x") or "?"
    else
      amt = connected and fmt(amounts[f.name] or 0) or "?"
    end
    put(amtEnd - #amt + 1, y, amt, colors.white)

    -- Depends: mehrere Zutaten hintereinander
    local dx = depX
    for _, d in ipairs(f.depends or {}) do
      if not d.hidden then
        local t, col = depText(d)
        local room = depX + depW - dx
        if room <= 0 then break end
        put(dx, y, t:sub(1, room), col)
        dx = dx + #t + 2
      end
    end

    if f.craft or f.craftItem or f.rs then
    local onBg  = on and colors.lime or colors.gray
    local offBg = on and colors.gray or colors.red
    fill(onX, y, onX + btnW - 1, y, onBg)
    put(onX + 1, y, "AN", on and colors.black or colors.lightGray, onBg)
    fill(offX, y, offX + btnW - 1, y, offBg)
    put(offX, y, "AUS", on and colors.lightGray or colors.white, offBg)

    table.insert(buttons, { f = f, on = true,  x1 = onX,  x2 = onX + btnW - 1,  y = y })
    table.insert(buttons, { f = f, on = false, x1 = offX, x2 = offX + btnW - 1, y = y })
    else
      put(onX + 4, y, "-", colors.gray)
    end
  end

  -- Fusszeile
  fill(1, h, w, h, colors.gray)
  if w >= 52 then -- Legende nur, wenn Platz ist
    mon.setCursorPos(2, h); mon.setBackgroundColor(colors.gray)
    mon.setTextColor(colors.yellow); mon.write("gelb=craftet ")
    mon.setTextColor(colors.orange); mon.write("orange=wartet ")
    mon.setTextColor(colors.red); mon.write("rot=Fehler")
  end
  local st = connected and "RS verbunden" or "RS getrennt"
  put(w - #st, h, st, connected and colors.lime or colors.red, colors.gray)
end

-- ---------- Start ----------
loadState()
applyOutputs()

if not headless then
  term.clear()
  term.setCursorPos(1, 1)
  print("RS-Crafter v5 laeuft (" .. #FLUIDS .. " Eintraege).")
  print("Strg+T zum Beenden.")
end
log("RS-Crafter v5 gestartet")

local timer = os.startTimer(0)
while true do
  local ev, a, b, c = os.pullEvent()
  if ev == "timer" and a == timer then
    update()
    updateItems()
    for _, f in ipairs(FLUIDS) do handleCraft(f) end
    draw()
    broadcast() -- regelmaessig senden, damit neu gestartete Empfaenger den Status bekommen
    timer = os.startTimer(REFRESH)
  elseif (ev == "monitor_touch" and a == MONITOR_SIDE) or (ev == "mouse_click" and headless) then
    for _, btn in ipairs(buttons) do
      if c == btn.y and b >= btn.x1 and b <= btn.x2 then
        if (state[btn.f.name] == true) ~= btn.on then
          log(btn.f.label .. ": " .. (btn.on and "AN" or "AUS"))
          setRunning(btn.f, btn.on)
          handleCraft(btn.f)
          draw()
        end
        break
      end
    end
  elseif ev == "me_crafting" or ev == "crafting" then
    for _, f in ipairs(FLUIDS) do handleCraft(f) end
    draw()
  elseif ev == "rednet_message" and c == PROTOCOL and b == "get" then
    broadcast() -- Empfaenger fragt nach dem aktuellen Status
  elseif (ev == "monitor_resize" and a == MONITOR_SIDE) or (ev == "term_resize" and headless) then
    autoScale()
    draw()
  end
end
