-- The Run card (/muugh opens and hides it; it never opens by itself): how long you are inside a dungeon, from
-- entering to leaving, started again each time you go in (the owner's call of 18 Dec 2026); how many new dungeons
-- you entered in the last hour (the game allows 5) and when the next one is free; and a farming session you start,
-- pause, end and reset yourself from the right-click menu, with the money you looted, what the items you looted
-- sell for at a vendor, the two together and per hour. The menu also resets the dungeon and locks the card in
-- place. Built from the window's parts (Crafts.lua, ns.UI).
local _, ns = ...

local LIMIT, HOUR = 5, 3600
local W = 330

-- the card's place, whether it shows and its lock: one for the account
local function cardDb()
  MuufoAHDB.run = MuufoAHDB.run or {}
  return MuufoAHDB.run
end

local function me()
  return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- the dungeons and the session: each character's own (the owner, 22 Dec 2026). What was kept for the whole
-- account before goes to the first character that logs in after.
local function db()
  MuufoAHDB.runChars = MuufoAHDB.runChars or {}
  local r = MuufoAHDB.runChars[me()]
  if not r then
    r = {}
    local old = cardDb()
    for _, k in ipairs({ "session", "runs", "cur", "prev", "entries" }) do r[k], old[k] = old[k], nil end
    MuufoAHDB.runChars[me()] = r
  end
  -- the dungeons you went into: { e = entered, l = left }; the first ones, before this list, were bare times
  if not r.runs then
    r.runs = {}
    for _, t in ipairs(r.entries or {}) do
      local cur = r.cur and r.cur.enteredAt == t and r.cur
      r.runs[#r.runs + 1] = { e = t, l = cur and (cur.leftAt or nil) or t }
    end
    r.entries = nil
  end
  r.session = r.session or { state = "stopped", elapsed = 0, money = 0, items = 0 }
  return r
end

local function clock(s)
  s = math.max(0, math.floor(s or 0))
  local h, m, sec = math.floor(s / 3600), math.floor(s % 3600 / 60), s % 60
  if h > 0 then return string.format("%d:%02d:%02d", h, m, sec) end
  return string.format("%d:%02d", m, sec)
end

local function secret(v) return issecretvalue and issecretvalue(v) end

-- Dungeons entered ----------------------------------------------------------------------------------------------
-- Every time in is a new dungeon until the game shows it is not: the first creature you target, point at or see
-- a nameplate of carries the dungeon's own number in its id (Creature-0-server-map-NUMBER-npc-spawn), and the
-- same number as the dungeon you were last in, with no reset between, means you went back into that one; it
-- then does not count again. The game's limit of 5 counts each dungeon from when you left it (as the instance
-- trackers that check it against the game do), so one you are in still counts and frees an hour after you leave.

-- the creatures are looked at only while inside and until the dungeon's number is known: never in a city full
-- of nameplates
local seek = CreateFrame("Frame")
local function seekOn()
  for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }) do
    pcall(seek.RegisterEvent, seek, e)
  end
end
local function seekOff() seek:UnregisterAllEvents() end

local function runOf(r, enteredAt)
  for i, run in ipairs(r.runs) do if run.e == enteredAt then return run, i end end
end

-- the dungeons that count now, oldest leaving first
local function entriesThisHour()
  local r, now = db(), time()
  local keep = {}
  for _, run in ipairs(r.runs) do
    if run.l and run.l > now - HOUR then keep[#keep + 1] = run
    elseif not run.l and run.e > now - 6 * HOUR then keep[#keep + 1] = run end -- still inside
  end
  r.runs = keep
  local list = {}
  for _, run in ipairs(keep) do list[#list + 1] = run end
  table.sort(list, function(x, y) return (x.l or math.huge) < (y.l or math.huge) end)
  return list
end

local function onZone()
  local r = db()
  local name, kind, _, _, _, _, _, mapID = GetInstanceInfo()
  local inside = (kind == "party" or kind == "raid") and not secret(name)
  local cur, now = r.cur, time()
  if inside then
    if cur and not cur.leftAt and not cur.resetAt and cur.map == mapID then -- a reload inside
      if not cur.zone then seekOn() end
      return
    end
    -- the one you were last in, to find out whether this is the same
    r.prev = cur and { name = cur.name, map = cur.map, kind = cur.kind, enteredAt = cur.enteredAt, zone = cur.zone,
      resetAt = cur.resetAt } or nil
    r.cur = { name = name, map = mapID, kind = kind, enteredAt = now, visitAt = now }
    r.runs[#r.runs + 1] = { e = now }
    seekOn()
  elseif cur and not cur.leftAt then
    seekOff()
    cur.leftAt = now
    local run = runOf(r, cur.enteredAt)
    if run then run.l = now end
  end
end

-- a creature's id while you are inside: the dungeon's number, and the same dungeon as before found out
local function onUnit(unit)
  local r = db()
  local cur = r.cur
  if not cur or cur.leftAt or cur.zone or not UnitGUID then seekOff() return end
  local guid = UnitGUID(unit)
  if type(guid) ~= "string" or secret(guid) then return end
  local kind, _, _, _, zone = strsplit("-", guid)
  zone = tonumber(zone)
  if kind ~= "Creature" or not zone or zone <= 0 then return end
  local prev = r.prev
  if prev and prev.zone == zone and prev.map == cur.map and not prev.resetAt then
    -- back in the dungeon you were last in: this time in is no new one, the clock starts again
    local _, i = runOf(r, cur.enteredAt)
    if i then table.remove(r.runs, i) end
    local run = runOf(r, prev.enteredAt)
    if run then run.l = nil else r.runs[#r.runs + 1] = { e = prev.enteredAt } end
    r.cur = { name = prev.name, map = prev.map, kind = prev.kind, enteredAt = prev.enteredAt, visitAt = cur.visitAt,
      zone = zone }
    r.prev = nil
  else
    cur.zone = zone
  end
  seekOff()
end
seek:SetScript("OnEvent", function(_, event, unit)
  if not MuufoAHDB then return end
  if event == "PLAYER_TARGET_CHANGED" then onUnit("target")
  elseif event == "UPDATE_MOUSEOVER_UNIT" then onUnit("mouseover")
  elseif type(unit) == "string" then onUnit(unit) end
end)

-- "%s has been reset." from the game's own text, as a pattern
local resetPattern
local function onSystem(msg)
  if type(msg) ~= "string" or secret(msg) then return end
  if not resetPattern then
    local s = INSTANCE_RESET_SUCCESS or "%s has been reset."
    resetPattern = "^" .. s:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)") .. "$"
  end
  local which = msg:match(resetPattern)
  local cur = db().cur
  if which and cur and not cur.resetAt and which == cur.name then cur.resetAt = time() end
end

-- The session -----------------------------------------------------------------------------------------------

local function elapsed()
  local s = db().session
  return (s.elapsed or 0) + ((s.state == "running" and s.resumedAt) and (time() - s.resumedAt) or 0)
end

local function counting() return db().session.state == "running" end

local function startSession()
  local s = db().session
  if s.state == "running" then return end
  if s.state ~= "paused" then
    s.elapsed, s.money, s.items = 0, 0, 0
  end
  s.state, s.resumedAt = "running", time()
end

local function pauseSession()
  local s = db().session
  if s.state ~= "running" then return end
  s.elapsed, s.state, s.resumedAt = elapsed(), "paused", nil
end

local function endSession()
  local s = db().session
  if s.state ~= "running" and s.state ~= "paused" then return end
  s.elapsed, s.state, s.resumedAt = elapsed(), "ended", nil
end

-- back to zero and stopped: Start begins a new one (the owner's call of 19 Dec 2026)
local function resetSession()
  local s = db().session
  s.state, s.elapsed, s.money, s.items, s.resumedAt = "stopped", 0, 0, 0, nil
end

-- Loot: the money the game's money line says you looted ("You loot 18 Silver, 37 Copper", a share of a group's
-- loot too), read from its own text; only when that line is hidden from addons (a fight in a dungeon) the money
-- that came with it. And every item the game's loot line says you received ("You receive loot: ...", rolls won included;
-- not items bought, made or given by a quest) at what a vendor pays for it, cloth at its AH price after the
-- cut. The loot line and not the loot window's slots: fast auto-loot takes slots before the window has told
-- what was in them.
local lootOpen = false
local lastMoney, pending, msgAt = nil, nil, 0

local function addMoney(n)
  if counting() and n and n > 0 then db().session.money = db().session.money + n end
end

-- the game's own loot lines as patterns, the one with a count first
local LOOT_LINES = {}
for _, g in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF" }) do
  local text = _G[g]
  if type(text) == "string" then
    local pat = text:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    pat = pat:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    LOOT_LINES[#LOOT_LINES + 1] = "^" .. pat .. "$"
  end
end

-- cloth is sold on the auction house, not to a vendor: it counts at its AH price after the cut, the vendor's when
-- it has none
local CLOTH = { [2589] = true, [2592] = true, [4306] = true, [4338] = true, [14047] = true, [14256] = true }
local function isCloth(id)
  if CLOTH[id] then return true end
  local classID, subID = select(6, ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant)(id))
  return classID == 7 and subID == 5 -- Trade Goods: Cloth
end

local function worth(id)
  if isCloth(id) then
    local ah = ns.AH(id)
    if ah and ah > 0 then return ns.Net(ah) end -- what the AH pays after its 5% cut
  end
  return ns.VendorSell(id)
end

local function onLootLine(msg)
  if not counting() or type(msg) ~= "string" or secret(msg) then return end
  for _, pat in ipairs(LOOT_LINES) do
    local link, qty = msg:match(pat)
    if link then
      local id = tonumber(link:match("item:(%d+)"))
      local each = id and worth(id)
      if each then db().session.items = db().session.items + each * (tonumber(qty) or 1) end
      return
    end
  end
end

-- "18 Silver" and the like, from the game's own words
local COIN = {}
for _, g in ipairs({ { "GOLD_AMOUNT", 10000 }, { "SILVER_AMOUNT", 100 }, { "COPPER_AMOUNT", 1 } }) do
  local text = _G[g[1]]
  if type(text) == "string" then COIN[#COIN + 1] = { (text:gsub("%%d", "(%%d+)")), g[2] } end
end

local function moneyIn(msg)
  local total = 0
  for _, c in ipairs(COIN) do
    local n = tonumber(msg:match(c[1]))
    if n then total = total + n * c[2] end
  end
  return total
end

-- the money changing: counted only for a money line the game kept from addons
local function onMoney()
  local now = GetMoney()
  if secret(now) then return end
  local delta = lastMoney and (now - lastMoney) or 0
  lastMoney = now
  if delta <= 0 then return end
  if GetTime() - msgAt < 2 then addMoney(delta) msgAt = 0 else pending = { delta, GetTime() } end
end

local function onMoneyMessage(msg)
  if type(msg) == "string" and not secret(msg) then
    addMoney(moneyIn(msg))
    pending = nil
    return
  end
  -- a line addons may not read: the money that came with it, before or just after
  if pending and GetTime() - pending[2] < 2 then addMoney(pending[1]) pending = nil return end
  msgAt = GetTime()
end

-- The card ----------------------------------------------------------------------------------------------------

local card, menu
local TILES = {
  { "Gold looted", "gold" }, { "Gold items", "purple" }, { "Gold total", "blue" }, { "Gold / hour", "green" },
}
local EXTRA = { gold = { 0.886, 0.71, 0.227 }, purple = { 0.706, 0.549, 0.949 } }

local function toneRGB(t) return EXTRA[t] or ns.UI.TONE[t] or ns.UI.TONE.grey end

local function build()
  local U = ns.UI
  local f = U.box(UIParent, 0.082, 0.086, 0.102, 0.169, 0.18, 0.212)
  f:SetSize(W, 190)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) if not cardDb().locked then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint()
    cardDb().pos = { point, rel, x, y }
  end)
  f:SetScript("OnMouseUp", function(self, button) if button == "RightButton" then ns.RunMenu(self) end end)

  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(34, 34)
  f.icon:SetPoint("TOPLEFT", 12, -12)
  f.icon:SetTexture("Interface\\AddOns\\MuufoAH\\Media\\Logo")
  f.timer = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.timer:SetPoint("TOPRIGHT", -12, -10)
  f.caption = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.caption:SetPoint("TOPRIGHT", f.timer, "BOTTOMRIGHT", 0, -2)
  f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.name:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -1)
  f.name:SetPoint("RIGHT", f.timer, "LEFT", -8, 0)
  f.name:SetJustifyH("LEFT")
  f.name:SetWordWrap(false)
  f.info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.info:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
  f.info:SetJustifyH("LEFT")
  f.info:SetWordWrap(false)
  f.resets = U.pill(f)
  f.resets:SetPoint("TOPLEFT", 12, -56)
  f.tiles = {}
  local tw = (W - 24 - 6) / 2
  for i, spec in ipairs(TILES) do
    local t = U.box(f, 0.153, 0.161, 0.184, 0.231, 0.243, 0.271)
    t:SetSize(tw, 42)
    local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
    t:SetPoint("TOPLEFT", 12 + col * (tw + 6), -84 - line * 48)
    local c = toneRGB(spec[2])
    t.strip = t:CreateTexture(nil, "OVERLAY")
    t.strip:SetPoint("TOPLEFT", 1, -1)
    t.strip:SetPoint("TOPRIGHT", -1, -1)
    t.strip:SetHeight(3)
    t.strip:SetColorTexture(c[1], c[2], c[3], 1)
    t.label = U.eyebrow(t)
    t.label:SetPoint("TOPLEFT", 8, -7)
    t.value = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.value:SetPoint("TOPLEFT", 8, -22)
    t.tone = spec[2]
    t.text = spec[1]
    f.tiles[i] = t
  end
  f:Hide()
  return f
end

local function place(f)
  f:ClearAllPoints()
  local p = cardDb().pos
  if p then f:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
  else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -220) end
end

local STATE = { running = { "running", "green" }, paused = { "paused", "yellow" }, ended = { "ended", "blue" },
  stopped = { "not started", "grey" } }

local function draw()
  if not (card and card:IsShown()) then return end
  local U, r, now = ns.UI, db(), time()
  local font, hex = U.font, U.hexOf
  local cur = r.cur
  -- a reset dungeon is gone: the card waits for the next one
  if cur and cur.resetAt then cur = nil end
  -- the dungeon and its time
  font(card.name, false, true)
  font(card.timer, false, true)
  card.timer:SetFont(card.timer:GetFont(), 24, select(3, card.timer:GetFont()))
  font(card.caption, true)
  font(card.info, true)
  if cur then
    -- the clock runs while you are inside: it starts when you enter and stops when you leave
    local inside = not cur.leftAt
    local from = cur.visitAt or cur.enteredAt
    card.name:SetText("|cffe4e6ea" .. (cur.name or "?") .. "|r")
    card.timer:SetText((inside and "|cffe4e6ea" or "|cff8b9099") .. clock((cur.leftAt or now) - from) .. "|r")
    card.caption:SetText("|cff8b9099" .. (inside and "inside now" or "last time inside") .. "|r")
  else
    card.name:SetText("|cffe4e6eaNo dungeon yet|r")
    card.timer:SetText("|cff8b9099--:--|r")
    card.caption:SetText("|cff8b9099enter a dungeon|r")
  end
  local s = r.session
  local st = STATE[s.state] or STATE.stopped
  card.info:SetText("|cff8b9099Session " .. clock(elapsed()) .. " · |r" .. hex(U.TONE[st[2]]) .. st[1] .. "|r")
  -- never under the caption on the right: as wide as the room left of it, cut short beyond that
  card.info:SetWidth(math.max(40, W - 12 - 34 - 10 - math.ceil(card.caption:GetStringWidth()) - 8 - 12))
  -- the dungeons of the last hour
  local list = entriesThisHour()
  local n = #list
  local text = "Resets " .. n .. "/" .. LIMIT
  if n > 0 and list[1].l then
    text = text .. " · next free in " .. math.max(1, math.ceil((list[1].l + HOUR - now) / 60)) .. " min"
  elseif n > 0 then
    text = text .. " · next free 1 h after you leave"
  end
  card.resets:Put(text, n >= LIMIT and "red" or (n >= 3 and "yellow" or "green"))
  -- the money of the session
  local total = (s.money or 0) + (s.items or 0)
  local hours = elapsed() / 3600
  local vals = { s.money or 0, s.items or 0, total, hours >= 1 / 60 and total / hours or nil }
  for i, t in ipairs(card.tiles) do
    font(t.label, true)
    t.label:SetText(hex(toneRGB(t.tone)) .. string.upper(t.text) .. "|r")
    font(t.value)
    local v = vals[i]
    t.value:SetText(v and ((i == 4 and "|cff5fd068" or "|cffe4e6ea") .. ns.Money(math.floor(v + 0.5)) .. "|r") or "|cff8b9099-|r")
  end
end

local ticker
local function show(on)
  if on then
    card = card or build()
    place(card)
    card:Show()
    draw()
    if not ticker then ticker = C_Timer.NewTicker(1, draw) end
  else
    if card then card:Hide() end
    if menu then menu:Hide() end
    if ticker then ticker:Cancel() ticker = nil end
  end
  cardDb().shown = on and true or false
end

function ns.RunToggle() show(not (card and card:IsShown())) end

-- The right-click menu: our own dark list, the card's colours ----------------------------------------------------

local function buildMenu()
  local U = ns.UI
  local m = U.box(UIParent, 0.106, 0.11, 0.129, 0.29, 0.306, 0.345)
  m:SetFrameStrata("DIALOG")
  m:SetClampedToScreen(true)
  m:EnableMouse(true)
  m.title = U.eyebrow(m)
  m.title:SetPoint("TOPLEFT", 12, -8)
  m.rows = {}
  m:Hide()
  -- Escape closes it, and so does a click anywhere outside it: the card, the world or another window
  _G.MuufoRunMenu = m
  tinsert(UISpecialFrames, "MuufoRunMenu")
  m:SetScript("OnUpdate", function(self)
    if (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) and not self:IsMouseOver() then
      self.closedAt = GetTime()
      self:Hide()
    end
  end)
  return m
end

function ns.RunMenu(anchor)
  menu = menu or buildMenu()
  -- the right-click that just closed it (its button went down outside the menu) does not open it again
  if menu:IsShown() or (menu.closedAt and GetTime() - menu.closedAt < 0.5) then menu:Hide() return end
  local U = ns.UI
  local s = db().session
  local items = {}
  local function add(text, tone, fn, confirm) items[#items + 1] = { text = text, tone = tone, fn = fn, confirm = confirm } end
  local function line() items[#items + 1] = { line = true } end
  if s.state == "running" then
    add("Pause session", nil, pauseSession)
  else
    add(s.state == "paused" and "Resume session" or "Start session", "green", startSession)
  end
  if s.state == "running" or s.state == "paused" then add("End session", nil, endSession) end
  -- the session's numbers are lost by a slip of the mouse: it asks for a second click
  add("Reset session", nil, resetSession, "Click again to reset session")
  line()
  add("Reset dungeon", "red", function() if ResetInstances then ResetInstances() end end)
  line()
  add((cardDb().locked and "|TInterface\\Buttons\\UI-CheckBox-Check:14:14|t " or "") .. "Lock position", nil,
    function() cardDb().locked = not cardDb().locked end)
  add("Hide", nil, function() show(false) end)

  menu.title:Put("Muufo Moolah · Run")
  local y = -26
  local used = 0
  for _, it in ipairs(items) do
    used = used + 1
    local row = menu.rows[used]
    if not row then
      row = CreateFrame("Button", nil, menu)
      row:SetHeight(22)
      row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      row.text:SetPoint("LEFT", 12, 0)
      row.rule = row:CreateTexture(nil, "ARTWORK")
      row.rule:SetColorTexture(0.204, 0.216, 0.243, 1)
      row.rule:SetHeight(1)
      row.rule:SetPoint("LEFT", 1, 0)
      row.rule:SetPoint("RIGHT", -1, 0)
      row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
      row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
      menu.rows[used] = row
    end
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 1, y)
    row:SetPoint("TOPRIGHT", -1, y)
    if it.line then
      row:SetHeight(9)
      row.text:SetText("")
      row.rule:Show()
      row:EnableMouse(false)
      row:SetScript("OnClick", nil)
      y = y - 9
    else
      row:SetHeight(22)
      row.rule:Hide()
      row:EnableMouse(true)
      U.font(row.text)
      local c = it.tone and U.TONE[it.tone]
      row.text:SetText((c and U.hexOf(c) or "|cffe4e6ea") .. it.text .. "|r")
      row.armed = nil
      row:SetScript("OnClick", function(self)
        if it.confirm and not (self.armed and GetTime() - self.armed < 4) then
          self.armed = GetTime()
          self.text:SetText(U.hexOf(U.TONE.red) .. it.confirm .. "|r")
          return
        end
        menu:Hide() it.fn() draw()
      end)
      y = y - 22
    end
    row:Show()
  end
  for i = used + 1, #menu.rows do menu.rows[i]:Hide() end
  menu:SetSize(190, -y + 6)
  menu:ClearAllPoints()
  local x, cy = GetCursorPosition()
  local scale = UIParent:GetEffectiveScale()
  menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 4, cy / scale - 4)
  menu:Show()
end

-- Events ------------------------------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "CHAT_MSG_SYSTEM", "LOOT_READY", "LOOT_OPENED",
  "LOOT_CLOSED", "CHAT_MSG_LOOT", "PLAYER_MONEY", "CHAT_MSG_MONEY" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg)
  if not MuufoAHDB then return end
  if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    if lastMoney == nil then local m = GetMoney() if not secret(m) then lastMoney = m end end
    onZone()
  elseif event == "CHAT_MSG_SYSTEM" then
    onSystem(arg)
  elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
    lootOpen = true
  elseif event == "LOOT_CLOSED" then
    lootOpen = false
  elseif event == "CHAT_MSG_LOOT" then
    onLootLine(arg)
  elseif event == "PLAYER_MONEY" then
    onMoney()
  elseif event == "CHAT_MSG_MONEY" then
    onMoneyMessage(arg)
  end
  -- a new dungeon or a reset shows at once; money and loot wait for the card's own second
  if (event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "CHAT_MSG_SYSTEM")
    and card and card:IsShown() then draw() end
end)

local ready = ns.OnReady
ns.OnReady = function()
  if ready then ready() end
  if cardDb().shown then C_Timer.After(1, function() show(true) end) end
end

SLASH_MUUFOGH1 = "/muugh"
SlashCmdList.MUUFOGH = function() ns.RunToggle() end
