-- ============================================================
--  Raw Synthetic Oil - ME Fuellstand & Produktion AN/AUS
--  CC:Tweaked + Advanced Peripherals (ME Bridge)
--  Schaltet die Produktion per Redstone-Signal ein/aus.
-- ============================================================

-- ---------- Einstellungen ----------
local FLUID          = "modern_industrialization:raw_synthetic_oil"
local LABEL          = "Raw Synthetic Oil"
local MONITOR_SIDE   = "left"
local MB_PER_BUCKET  = 1000   -- Forge/NeoForge: 1000 mB. (Fabric: 81000)
local TARGET_BUCKETS = 100    -- bei dieser Menge ist der Balken voll
local REFRESH        = 2      -- Sekunden zwischen Updates

-- Redstone-Ausgang
local RS_SIDE        = "back" -- Seite, auf der das Signal rausgeht
local USE_INTEGRATOR = false  -- true = Redstone Integrator (Advanced Peripherals) benutzen
local INTEGRATOR     = nil    -- Name des Integrators, nil = automatisch suchen
local INVERT         = false  -- true = Signal AUS bedeutet Produktion AN

-- Optional: automatisch stoppen ab dieser Menge (in Buckets), nil = nie
local AUTO_STOP_AT   = nil

local STATE_FILE     = "oilmon.state"

-- ---------- Peripherie ----------
local mon = peripheral.wrap(MONITOR_SIDE)
if not mon or not mon.setTextScale then
  error("Kein Monitor auf Seite '" .. MONITOR_SIDE .. "' gefunden", 0)
end

local bridge = peripheral.find("meBridge") or peripheral.find("me_bridge")
if not bridge then
  error("Keine ME Bridge gefunden", 0)
end

local rsOut
if USE_INTEGRATOR then
  local integ = INTEGRATOR and peripheral.wrap(INTEGRATOR)
    or peripheral.find("redstoneIntegrator")
    or peripheral.find("redstone_integrator")
  if not integ then error("Kein Redstone Integrator gefunden", 0) end
  rsOut = function(on) integ.setOutput(RS_SIDE, on) end
else
  rsOut = function(on) redstone.setOutput(RS_SIDE, on) end
end

local function autoScale()
  for _, s in ipairs({ 2, 1.5, 1, 0.5 }) do
    mon.setTextScale(s)
    local w, h = mon.getSize()
    if w >= 26 and h >= 18 then return end
  end
end
autoScale()

-- ---------- Zustand speichern (bleibt nach Neustart erhalten) ----------
local running = false

local function loadState()
  if fs.exists(STATE_FILE) then
    local f = fs.open(STATE_FILE, "r")
    running = f.readAll() == "on"
    f.close()
  end
end

local function saveState()
  local f = fs.open(STATE_FILE, "w")
  f.write(running and "on" or "off")
  f.close()
end

local function applyOutput()
  local signal = running
  if INVERT then signal = not signal end
  rsOut(signal)
end

local function setRunning(on)
  running = on
  saveState()
  applyOutput()
end

-- ---------- ME-Abfrage ----------
local function getAmount()
  if bridge.getFluid then
    local ok, f = pcall(bridge.getFluid, { name = FLUID })
    if ok and type(f) == "table" then return f.amount or f.count or 0 end
  end
  local lister = bridge.listFluids or bridge.listFluid or bridge.getFluids
  if lister then
    local ok, list = pcall(lister)
    if ok and type(list) == "table" then
      for _, f in pairs(list) do
        if f.name == FLUID then return f.amount or f.count or 0 end
      end
      return 0
    end
  end
  return nil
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

local function centerIn(x1, x2, y, text, fg, bg)
  text = text:sub(1, x2 - x1 + 1)
  mon.setBackgroundColor(bg or colors.black)
  mon.setTextColor(fg or colors.white)
  mon.setCursorPos(x1 + math.floor((x2 - x1 + 1 - #text) / 2), y)
  mon.write(text)
end

local function center(y, text, fg, bg)
  local w = mon.getSize()
  centerIn(1, w, y, text, fg, bg)
end

local function fmt(n)
  local int, dec = string.format("%.1f", n):match("^(%d+)%.(%d)$")
  int = int:reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")
  return int .. "," .. dec
end

-- ---------- Anzeige ----------
local amount
local btnOn, btnOff = {}, {}

local function draw()
  local w, h = mon.getSize()
  mon.setBackgroundColor(colors.black)
  mon.clear()

  fill(1, 1, w, 3, colors.gray)
  center(2, LABEL, colors.white, colors.gray)

  local y = 5
  center(y, "Bestand im ME", colors.lightGray)
  if amount then
    center(y + 2, fmt(amount / MB_PER_BUCKET) .. " Buckets", colors.white)
  else
    center(y + 2, "Keine Verbindung zum ME", colors.red)
  end

  local pct = amount and math.min(1, amount / (TARGET_BUCKETS * MB_PER_BUCKET)) or 0
  local bx1, bx2, by = 3, w - 2, y + 4
  local filled = math.floor((bx2 - bx1 + 1) * pct + 0.5)
  local barCol = (pct < 0.25 and colors.red) or (pct < 0.5 and colors.orange) or colors.lime
  fill(bx1, by, bx2, by + 1, colors.gray)
  if filled > 0 then fill(bx1, by, bx1 + filled - 1, by + 1, barCol) end
  center(by + 2, math.floor(pct * 100 + 0.5) .. "% von " .. TARGET_BUCKETS .. " B", colors.lightGray)

  local sy = by + 4
  if running then
    center(sy, "Produktion: AN", colors.lime)
  else
    center(sy, "Produktion: AUS", colors.red)
  end

  -- zwei Buttons nebeneinander
  local bh = math.max(3, math.min(5, h - sy - 2))
  local y2 = h - 1
  local y1 = y2 - bh + 1
  local mid = math.floor(w / 2)
  btnOn  = { x1 = 2,       x2 = mid - 1, y1 = y1, y2 = y2 }
  btnOff = { x1 = mid + 1, x2 = w - 1,   y1 = y1, y2 = y2 }

  -- aktiver Button leuchtet, der andere ist grau
  local onCol  = running and colors.lime or colors.gray
  local offCol = running and colors.gray or colors.red

  local ty = math.floor((y1 + y2) / 2)
  fill(btnOn.x1, y1, btnOn.x2, y2, onCol)
  centerIn(btnOn.x1, btnOn.x2, ty, "AN", colors.white, onCol)
  fill(btnOff.x1, y1, btnOff.x2, y2, offCol)
  centerIn(btnOff.x1, btnOff.x2, ty, "AUS", colors.white, offCol)
end

local function inside(b, x, y)
  return b.x1 and x >= b.x1 and x <= b.x2 and y >= b.y1 and y <= b.y2
end

local function update()
  amount = getAmount()
  if running and AUTO_STOP_AT and amount and amount >= AUTO_STOP_AT * MB_PER_BUCKET then
    setRunning(false)
  end
end

-- ---------- Start ----------
loadState()
applyOutput()

term.clear()
term.setCursorPos(1, 1)
print("Oil-Monitor laeuft. Redstone auf: " .. RS_SIDE)
print("Strg+T zum Beenden.")

local timer = os.startTimer(0)
while true do
  local ev, a, b, c = os.pullEvent()
  if ev == "timer" and a == timer then
    update()
    draw()
    timer = os.startTimer(REFRESH)
  elseif ev == "monitor_touch" and a == MONITOR_SIDE then
    if inside(btnOn, b, c) and not running then
      setRunning(true); draw()
    elseif inside(btnOff, b, c) and running then
      setRunning(false); draw()
    end
  elseif ev == "monitor_resize" and a == MONITOR_SIDE then
    autoScale()
    draw()
  end
end
