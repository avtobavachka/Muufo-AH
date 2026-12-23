-- Kill timer (the owner, 23 Dec 2026): how long until the boss dies, and under it how long until it is at 20%.
-- WoW Forever hides an enemy's health and the size of every hit (tested on a raid boss, 23 Dec), so nothing here
-- reads them: the time left is written into a "curve" (health share -> time left) and the game itself looks the
-- hidden health up in it and puts the answer on the screen. What is not hidden is that the boss was hit, and when:
--   * the clock runs only while the boss is being hit, so a phase with no damage does not spoil it;
--   * more hits than usual lately shorten the time, fewer lengthen it (half of the change is taken).
-- It follows the boss units, never the target, so a change of target means nothing to it.

local _, ns = ...

local SIZE = 22
local EXECUTE = 0.20
local FIRST = 15     -- seconds of damage before the first number
local GAP = 3        -- the boss not hit for this long: the clock waits
local WINDOW = 15    -- "lately", in seconds
local LONGEST = 1200 -- nothing is shown above 20 minutes
local UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5" }

-- where KillClock stood on his screen
local DEFAULT = { point = "CENTER", relPoint = "CENTER", x = 193.56, y = -138.41 }

local win, main, exec
local fights = {} -- [unit] = { active, last, wounds, recent = { [second] = hits } }
local running, testing = false, false
local ticker, lastBuilt, builtUnit = nil, 0, nil
local curves

local function db()
  MuufoAHDB = MuufoAHDB or {}
  MuufoAHDB.killTimer = MuufoAHDB.killTimer or {}
  return MuufoAHDB.killTimer
end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end

-- a readable answer of the game, or nil
local function plain(f, ...)
  if not f then return nil end
  local ok, v = pcall(f, ...)
  if ok and not secret(v) then return v end
end

---------------------------------------------------------------- the boss's clock

local function hit(unit, wound)
  local now = GetTime()
  local f = fights[unit]
  if not f then
    f = { active = 0, last = now, wounds = 0, recent = {} }
    fights[unit] = f
  end
  -- once the hits themselves are seen, a mere change of health (a heal too) is not counted
  if not wound and f.wounds > 0 then return end
  f.active = f.active + math.min(math.max(now - f.last, 0), GAP)
  f.last = now
  if wound then
    f.wounds = f.wounds + 1
    local s = math.floor(f.active)
    f.recent[s] = (f.recent[s] or 0) + 1
    f.recent[s - WINDOW - 1] = nil
  end
end

local function activeTime(f) return f.active + math.min(math.max(GetTime() - f.last, 0), GAP) end

-- the seconds the damage so far would have taken at the pace of now
local function paced(f)
  local a = activeTime(f)
  if f.wounds < 30 or a < WINDOW * 2 then return a end
  local n, s = 0, math.floor(f.active)
  for i = s - WINDOW, s - 1 do n = n + (f.recent[i] or 0) end
  local ratio = (n / WINDOW) / (f.wounds / a)
  ratio = math.max(0.7, math.min(1.4, 0.5 + 0.5 * ratio))
  return a / ratio
end

---------------------------------------------------------------- health share -> time left

local SAMPLES = {}
for t = 0, 89 do SAMPLES[#SAMPLES + 1] = t end
for t = 90, 295, 5 do SAMPLES[#SAMPLES + 1] = t end
for t = 300, LONGEST, 15 do SAMPLES[#SAMPLES + 1] = t end

local function newCurve()
  local c = C_CurveUtil.CreateCurve()
  -- a value holds until the next point, so the minutes and the seconds always agree
  if c.SetType and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then c:SetType(Enum.LuaCurveType.Step) end
  return c
end

-- e = the seconds of damage so far. At an even pace a share f leaves (f - floor) * e / (1 - f) seconds to the floor
local function fill(set, e, floor)
  set.min:ClearPoints() set.sec:ClearPoints() set.alpha:ClearPoints()
  if floor > 0 then
    set.min:AddPoint(0, 0)
    set.sec:AddPoint(0, 0)
    set.alpha:AddPoint(0, 0) -- already in Execute: no second number
  end
  for _, t in ipairs(SAMPLES) do
    local x = (t + floor * e) / (e + t)
    if t % 60 == 0 then set.min:AddPoint(x, t / 60) end
    set.sec:AddPoint(x, t % 60)
  end
  set.alpha:AddPoint(floor, 1)
  set.alpha:AddPoint((LONGEST + floor * e) / (e + LONGEST), 0)
end

local function build(e)
  if not curves then
    curves = {}
    for _, k in ipairs({ "kill", "exec" }) do
      curves[k] = { min = newCurve(), sec = newCurve(), alpha = newCurve() }
    end
  end
  fill(curves.kill, e, 0)
  fill(curves.exec, e, EXECUTE)
end

local function write(fs, unit, set, format)
  local m = UnitHealthPercent(unit, true, set.min)
  local s = UnitHealthPercent(unit, true, set.sec)
  fs:SetFormattedText(format, m, s)
  -- on its own: a refused fade must not take the number away
  if not pcall(function() fs:SetAlpha(UnitHealthPercent(unit, true, set.alpha)) end) then fs:SetAlpha(1) end
end

---------------------------------------------------------------- on the screen

-- the first boss that stands; a boss without a boss unit is timed as the target
local function theBoss()
  for _, u in ipairs(UNITS) do
    if UnitExists(u) and not plain(UnitIsDeadOrGhost, u) and fights[u] then return u end
  end
  for _, u in ipairs(UNITS) do if UnitExists(u) then return nil end end
  if fights.target and UnitExists("target") and plain(UnitCanAttack, "player", "target") ~= false
    and not plain(UnitIsDeadOrGhost, "target") then
    local c = plain(UnitClassification, "target")
    if c ~= "normal" and c ~= "trivial" and c ~= "minus" then return "target" end
  end
end

local function draw()
  if testing then
    main:SetText("1:24") main:SetAlpha(1)
    exec:SetText("0:58") exec:SetAlpha(1)
    win:Show()
    return
  end
  local unit = running and theBoss()
  local f = unit and fights[unit]
  if not f or activeTime(f) < FIRST then win:Hide() return end
  local now = GetTime()
  if unit ~= builtUnit or now - lastBuilt >= 1 then
    build(paced(f))
    builtUnit, lastBuilt = unit, now
  end
  local ok, err = pcall(write, main, unit, curves.kill, "%d:%02d")
  if not ok then
    db().err = tostring(err)
    win:Hide()
    return
  end
  exec:SetShown(not db().noExecute)
  if not db().noExecute then pcall(write, exec, unit, curves.exec, "%d:%02d") end
  win:Show()
end

---------------------------------------------------------------- the fight

local listeners = {}

-- one frame a unit: the frame knows its unit, so the event's own is never looked at
local function listen(on)
  for _, u in ipairs({ "boss1", "boss2", "boss3", "boss4", "boss5", "target" }) do
    local l = listeners[u]
    if not l then
      l = CreateFrame("Frame")
      l:SetScript("OnEvent", function(_, event, _, kind)
        if event == "UNIT_HEALTH" then
          hit(u, false)
        elseif not secret(kind) and kind == "WOUND" then
          hit(u, true)
        end
      end)
      listeners[u] = l
    end
    if on then
      l:RegisterUnitEvent("UNIT_COMBAT", u)
      l:RegisterUnitEvent("UNIT_HEALTH", u)
    else
      l:UnregisterAllEvents()
    end
  end
end

local function start(saved)
  fights = saved or {}
  db().fights = fights -- kept through a /reload in the fight
  running, testing, builtUnit = true, false, nil
  listen(true)
  if ticker then ticker:Cancel() end
  ticker = C_Timer.NewTicker(0.2, draw)
end

local function stop()
  running = false
  listen(false)
  if ticker then ticker:Cancel() ticker = nil end
  fights = {}
  db().fights = nil
  draw()
end

---------------------------------------------------------------- where it stands

local function place()
  local p = db().pos or DEFAULT
  win:ClearAllPoints()
  win:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
end

local function registerEllesmere()
  local E = _G.EllesmereUI
  if not (E and E.RegisterUnlockElements and E.MakeUnlockElement) then return false end
  E:RegisterUnlockElements({
    E.MakeUnlockElement({
      key = "MuufoKillTimer",
      label = "Kill timer",
      group = "Muufo Moolah",
      order = 901,
      noResize = true,
      isHidden = function() return false end,
      getFrame = function() return win end,
      getSize = function() return win:GetWidth(), win:GetHeight() end,
      savePos = function(_, point, relPoint, x, y)
        db().pos = { point = point, relPoint = relPoint, x = x, y = y }
        place()
      end,
      loadPos = function()
        local p = db().pos
        if not p then return nil end
        return { point = p.point, relPoint = p.relPoint, x = p.x, y = p.y }
      end,
      clearPos = function() db().pos = nil place() end,
      applyPos = place,
    }),
  })
  return true
end

local function font()
  main:SetFont(STANDARD_TEXT_FONT, SIZE, "OUTLINE")
  exec:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
end

local function make()
  win = CreateFrame("Frame", "MuufoKillTimer", UIParent)
  win:SetSize(SIZE * 4, SIZE + 10) -- KillClock's own box, so its number falls on the same spot
  win:SetFrameStrata("MEDIUM")
  win:SetClampedToScreen(true)
  main = win:CreateFontString(nil, "OVERLAY")
  main:SetPoint("CENTER")
  exec = win:CreateFontString(nil, "OVERLAY")
  exec:SetPoint("TOP", main, "BOTTOM", 0, -1)
  font()
  main:SetTextColor(1, 1, 1)
  exec:SetTextColor(1, 0.5, 0.2)
  win:Hide()
  place()
  if not registerEllesmere() then
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function()
      win:StopMovingOrSizing()
      local point, _, relPoint, x, y = win:GetPoint()
      db().pos = { point = point, relPoint = relPoint, x = x, y = y }
    end)
  end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_TARGET_CHANGED" }) do
  events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, arg)
  if event == "ADDON_LOADED" then
    if arg == "MuufoAH" and not win then make() end
    return
  end
  if not win then return end
  if event == "PLAYER_ENTERING_WORLD" then
    font()
    local saved = db().fights
    if not running and plain(IsEncounterInProgress) then
      -- the game's clock runs on through a /reload; after a restart the old one would be ahead
      for _, f in pairs(saved or {}) do if f.last > GetTime() then saved = nil break end end
      if saved then start(saved) end
    elseif not running then
      db().fights = nil
    end
  elseif event == "ENCOUNTER_START" then
    start()
  elseif event == "ENCOUNTER_END" then
    stop()
  elseif event == "PLAYER_TARGET_CHANGED" and running then
    -- another target is another enemy: only the boss units keep their time
    fights.target = nil
  end
end)

---------------------------------------------------------------- /muukill

SLASH_MUUKILL1 = "/muukill"
SlashCmdList.MUUKILL = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  local gold = "|cffd9a63aMuufo Moolah|r "
  if msg == "exec" then
    db().noExecute = not db().noExecute or nil
    print(gold .. "time to 20%: " .. (db().noExecute and "off" or "on"))
  elseif msg == "why" then
    local d = db()
    print(gold .. "kill timer: " .. (running and "in a boss fight" or "no boss fight") .. " · error: " .. (d.err or "none"))
    for u, f in pairs(fights) do
      print(("  %s: %.0f s of damage, %d hits, exists: %s"):format(u, activeTime(f), f.wounds, tostring(UnitExists(u))))
    end
  else
    testing = not testing
    win:EnableMouse(testing and win:IsMovable())
    print(gold .. "kill timer: " .. (testing and "shown to look at, /muukill hides it" or "shown in boss fights")
      .. " · /muukill exec: the time to 20%")
    draw()
  end
end
