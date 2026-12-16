-- ============================================================
--  Raw Synthetic Oil - ME Fuellstand & Auto-Craft
--  CC:Tweaked + Advanced Peripherals (ME Bridge)
--  Modern Industrialization: raw_synthetic_oil
-- ============================================================

-- ---------- Einstellungen ----------
local FLUID          = "modern_industrialization:raw_synthetic_oil"
local LABEL          = "Raw Synthetic Oil"
local MONITOR_SIDE   = "left"
local MB_PER_BUCKET  = 1000   -- Forge/NeoForge: 1000 mB. (Fabric: 81000)
local CRAFT_BUCKETS  = 10     -- so viele Buckets pro Klick
local TARGET_BUCKETS = 100    -- bei dieser Menge ist der Balken voll
local REFRESH        = 2      -- Sekunden zwischen Updates

-- ---------- Peripherie ----------
local mon = peripheral.wrap(MONITOR_SIDE)
if not mon or not mon.setTextScale then
  error("Kein Monitor auf Seite '" .. MONITOR_SIDE .. "' gefunden", 0)
end

local bridge = peripheral.find("meBridge") or peripheral.find("me_bridge")
if not bridge then
  error("Keine ME Bridge gefunden (am Computer oder per Modem anschliessen)", 0)
end

-- Textgroesse passend zum Monitor waehlen
local function autoScale()
  for _, s in ipairs({ 2, 1.5, 1, 0.5 }) do
    mon.setTextScale(s)
    local w, h = mon.getSize()
    if w >= 26 and h >= 18 then return end
  end
end
autoScale()

-- ---------- ME-Abfragen (funktioniert mit alten & neuen AP-Versionen) ----------
local function getAmount()
  if bridge.getFluid then
    local ok, f = pcall(bridge.getFluid, { name = FLUID })
    if ok and type(f) == "table" then return f.amount or f.count or 0 end
  end
  local lister = bridge.listFluid or bridge.getFluids
  if lister then
    local ok, list = pcall(lister)
    if ok and type(list) == "table" then
      for _, f in pairs(list) do
        if f.name == FLUID then return f.amount or f.count or 0 end
      end
      return 0
    end
  end
  return nil -- keine Verbindung zum ME-Netz
end

local function isCrafting()
  if bridge.isFluidCrafting then
    local ok, r = pcall(bridge.isFluidCrafting, { name = FLUID })
    if ok then return r == true end
  end
  return false
end

local function startCraft()
  local ok, res, err = pcall(bridge.craftFluid, {
    name  = FLUID,
    count = CRAFT_BUCKETS * MB_PER_BUCKET,
  })
  if not ok then return false, tostring(res) end
  if not res then return false, err or "Kein Muster oder keine CPU frei" end
  return true
end

-- ---------- Zeichen-Helfer ----------
local function fill(x1, y1, x2, y2, bg)
  mon.setBackgroundColor(bg)
  local line = string.rep(" ", x2 - x1 + 1)
  for y = y1, y2 do
    mon.setCursorPos(x1, y)
    mon.write(line)
  end
end

local function center(y, text, fg, bg)
  local w = mon.getSize()
  text = text:sub(1, w)
  mon.setBackgroundColor(bg or colors.black)
  mon.setTextColor(fg or colors.white)
  mon.setCursorPos(math.floor((w - #text) / 2) + 1, y)
  mon.write(text)
end

-- 1234.5 -> "1.234,5"
local function fmt(n)
  local int, dec = string.format("%.1f", n):match("^(%d+)%.(%d)$")
  int = int:reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")
  return int .. "," .. dec
end

-- ---------- Zustand ----------
local amount, crafting = nil, false
local msg, msgCol, msgUntil = nil, colors.white, 0
local btn = { x1 = 0, y1 = 0, x2 = -1, y2 = -1 }
local lastClick = -10

local function setMsg(text, c)
  msg, msgCol, msgUntil = text, c, os.clock() + 5
end

local function update()
  amount = getAmount()
  crafting = isCrafting()
end

-- ---------- Anzeige ----------
local function draw()
  local w, h = mon.getSize()
  mon.setBackgroundColor(colors.black)
  mon.clear()

  -- Kopfzeile
  fill(1, 1, w, 3, colors.gray)
  center(2, LABEL, colors.white, colors.gray)

  -- Menge
  local y = 5
  center(y, "Bestand im ME", colors.lightGray)
  if amount then
    center(y + 2, fmt(amount / MB_PER_BUCKET) .. " Buckets", colors.white)
  else
    center(y + 2, "Keine Verbindung zum ME", colors.red)
  end

  -- Fuellstandsbalken
  local pct = amount and math.min(1, amount / (TARGET_BUCKETS * MB_PER_BUCKET)) or 0
  local bx1, bx2, by = 3, w - 2, y + 4
  local filled = math.floor((bx2 - bx1 + 1) * pct + 0.5)
  local barCol = (pct < 0.25 and colors.red) or (pct < 0.5 and colors.orange) or colors.lime
  fill(bx1, by, bx2, by + 1, colors.gray)
  if filled > 0 then fill(bx1, by, bx1 + filled - 1, by + 1, barCol) end
  center(by + 2, math.floor(pct * 100 + 0.5) .. "% von " .. TARGET_BUCKETS .. " B", colors.lightGray)

  -- Status
  local sy = by + 4
  if msg and os.clock() < msgUntil then
    center(sy, msg, msgCol)
  elseif crafting then
    center(sy, "Crafting laeuft...", colors.yellow)
  else
    center(sy, "Bereit", colors.green)
  end

  -- Button
  local bh = math.max(3, math.min(5, h - sy - 2))
  btn.x1, btn.x2 = 3, w - 2
  btn.y2 = h - 1
  btn.y1 = btn.y2 - bh + 1
  local bcol = crafting and colors.cyan or colors.blue
  fill(btn.x1, btn.y1, btn.x2, btn.y2, bcol)
  center(math.floor((btn.y1 + btn.y2) / 2), "+" .. CRAFT_BUCKETS .. " Buckets craften", colors.white, bcol)
end

-- ---------- Klick ----------
local function onTouch(x, y)
  if x < btn.x1 or x > btn.x2 or y < btn.y1 or y > btn.y2 then return end
  if os.clock() - lastClick < 1 then return end -- Doppelklick-Schutz
  lastClick = os.clock()

  local ok, err = startCraft()
  if ok then
    setMsg("Auftrag: " .. CRAFT_BUCKETS .. " Buckets", colors.lime)
  else
    setMsg("Fehler: " .. tostring(err), colors.red)
  end
  update()
  draw()
end

-- ---------- Hauptschleife ----------
term.clear()
term.setCursorPos(1, 1)
print("Oil-Monitor laeuft. Strg+T zum Beenden.")

local timer = os.startTimer(0)
while true do
  local ev, a, b, c = os.pullEvent()
  if ev == "timer" and a == timer then
    update()
    draw()
    timer = os.startTimer(REFRESH)
  elseif ev == "monitor_touch" and a == MONITOR_SIDE then
    onTouch(b, c)
  elseif ev == "monitor_resize" and a == MONITOR_SIDE then
    autoScale()
    draw()
  end
end
