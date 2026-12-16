-- ============================================================
--  Empfaenger fuer oilmon.lua
--  Steht an der Maschine, hat ein Wireless Modem und gibt
--  Redstone aus, wenn die Produktion fuer FLUID auf AN steht.
-- ============================================================

-- ---------- Einstellungen ----------
local FLUID    = "modern_industrialization:raw_synthetic_oil"
local RS_SIDE  = "back"     -- hier geht das Signal raus
local INVERT   = false      -- true = Signal AUS bedeutet Produktion AN
local TIMEOUT  = 30         -- Sekunden ohne Nachricht -> sicherheitshalber AUS
local PROTOCOL = "fluidctl" -- muss im Hauptprogramm gleich sein

-- ---------- Start ----------
local modem = peripheral.find("modem", function(_, m) return m.isWireless() end)
if not modem then error("Kein Wireless Modem gefunden", 0) end
rednet.open(peripheral.getName(modem))

local function set(on)
  local signal = on
  if INVERT then signal = not signal end
  redstone.setOutput(RS_SIDE, signal)
  term.clear()
  term.setCursorPos(1, 1)
  print("Empfaenger: " .. FLUID)
  print("Redstone " .. RS_SIDE .. ": " .. (on and "AN" or "AUS"))
end

set(false)
rednet.broadcast("get", PROTOCOL) -- aktuellen Status anfragen

while true do
  local id, msg = rednet.receive(PROTOCOL, TIMEOUT)
  if id == nil then
    set(false) -- Hauptcomputer nicht erreichbar
  elseif type(msg) == "table" and msg[FLUID] ~= nil then
    set(msg[FLUID] == true)
  end
end
