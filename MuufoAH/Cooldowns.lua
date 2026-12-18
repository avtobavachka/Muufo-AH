-- When a recipe's cooldown (a transmute, Mooncloth) is over, for this character or any other of the account: a card
-- near the top of the screen, READY TO CRAFT, a row for each, with the raid warning sound, and one line in chat. Once
-- per cooldown; at login also what got ready while you were away. It waits for the end of a fight. Left click opens
-- Best crafts on that recipe, right click closes it. The cooldowns themselves are read in Recipes.lua.
-- The same card says when newer auction prices are surely on disk (they load only with /reload): see the end.
local _, ns = ...

local ACCENT = { 0.239, 0.482, 0.851 }
local PAD, EDGE, ICON, ROW, TOP, MAX = 14, 3, 34, 44, 30, 6
local Y = -260 -- from the top of the screen
local STAY = 6.4

local function me() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end

local function font(fs, size)
  local o = ns.Opt and ns.Opt() or {}
  local path, _, flags = GameFontHighlight:GetFont()
  fs:SetFont(o.font or path, size, flags)
end

-- a character's name in its class colour (the class is kept at each login)
local function whoText(char)
  local name = char:match("^[^-]+") or char
  local class = MuufoAHDB.classes and MuufoAHDB.classes[char]
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  local hex = c and c.colorStr or "ffaeb3bb"
  return "|c" .. hex .. name .. "|r"
end

-- The card -------------------------------------------------------------------------------------------------------

local banner

local function place(f, rise)
  f:ClearAllPoints()
  f:SetPoint("TOP", UIParent, "TOP", 0, Y + rise)
end

local function tick(f, dt)
  dt = math.min(dt or 0, 0.05)
  local busy = false
  if f.tIn then
    f.tIn = f.tIn + dt
    local p = math.min(1, f.tIn / 0.32)
    local e = 1 - (1 - p) ^ 3
    if not f.tOut then f:SetAlpha(e) end
    place(f, (1 - e) * 16)
    -- the blue rim flashes as it arrives and fades
    local q = math.min(1, f.tIn / 0.95)
    f.flash:SetAlpha((1 - q) * 0.9)
    if q >= 1 then f.tIn = nil else busy = true end
  end
  if f.tOut then
    f.tOut = f.tOut + dt
    local p = math.min(1, f.tOut / 0.5)
    f:SetAlpha(1 - p)
    if p >= 1 then
      f.tOut, f.tIn, f.list = nil, nil, nil
      f:Hide()
    else
      busy = true
    end
  end
  if not busy then f:SetScript("OnUpdate", nil) end
end

local function leave(f, after)
  if f.timer then f.timer:Cancel() end
  f.timer = C_Timer.NewTimer(after, function()
    f.timer = nil
    if f.over or not f:IsShown() then return end
    f.tOut = 0
    f:SetScript("OnUpdate", tick)
  end)
end

local function close(f)
  if f.timer then f.timer:Cancel() f.timer = nil end
  f.tOut, f.tIn, f.list = nil, nil, nil
  f:SetScript("OnUpdate", nil)
  f:Hide()
end

local function row(f, i)
  if f.rows[i] then return f.rows[i] end
  local r = {}
  r.icon = f:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(ICON, ICON)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.icon:SetPoint("TOPLEFT", PAD + EDGE, -(TOP + (i - 1) * ROW))
  r.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 11, -1)
  r.who = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.who:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 11, 2)
  f.rows[i] = r
  return r
end

local function build()
  local f = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
  f:SetFrameStrata("HIGH")
  f:SetFrameLevel(40)
  f:SetClampedToScreen(true)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(0.082, 0.086, 0.102, 0.96)
    f:SetBackdropBorderColor(0.169, 0.18, 0.212, 1)
  end
  f.edge = f:CreateTexture(nil, "ARTWORK", nil, 2)
  f.edge:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
  f.edge:SetPoint("TOPLEFT")
  f.edge:SetPoint("BOTTOMLEFT")
  f.edge:SetWidth(EDGE)
  f.eyebrow = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.eyebrow:SetPoint("TOPLEFT", PAD + EDGE, -11)
  f.brand = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.brand:SetPoint("TOPRIGHT", -PAD, -11)
  f.more = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.more:SetPoint("BOTTOMLEFT", PAD + EDGE, 10)
  f.flash = CreateFrame("Frame", nil, f, "BackdropTemplate")
  f.flash:SetAllPoints()
  if f.flash.SetBackdrop then
    f.flash:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f.flash:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
  end
  f.flash:SetAlpha(0)
  f.rows = {}
  f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  f:SetScript("OnClick", function(self, button)
    local first, kind = self.list and self.list[1], self.kind
    close(self)
    if button == "RightButton" or not first then return end
    if kind and kind.click then kind.click(first) return end
    if ns.CraftsGoTo and ns.ToggleCrafts then
      ns.ToggleCrafts("crafts")
      if first.prof and first.out then ns.CraftsGoTo(first.prof, first.out) end
    end
  end)
  f:SetScript("OnEnter", function(self)
    self.over = true
    if self.timer then self.timer:Cancel() self.timer = nil end
    if self.tOut then self.tOut = nil self:SetAlpha(1) end
  end)
  f:SetScript("OnLeave", function(self)
    self.over = false
    leave(self, 2.5)
  end)
  f:Hide()
  -- ReloadUI() from an addon's click is not allowed here: a card that reloads is covered by a secure macro button
  -- (/reload), which the game runs on the player's own click. It hides before a fight, when it may not be touched.
  local s = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
  s:SetFrameStrata("HIGH")
  s:SetFrameLevel(60)
  s:RegisterForClicks("AnyUp", "AnyDown")
  s:SetAttribute("type1", "macro")
  s:SetScript("PostClick", function(_, button, down)
    if not down or button == "RightButton" then close(f) end
  end)
  s:SetScript("OnEnter", function() f:GetScript("OnEnter")(f) end)
  s:SetScript("OnLeave", function() f:GetScript("OnLeave")(f) end)
  s:Hide()
  f.secure = s
  local guard = CreateFrame("Frame")
  guard:RegisterEvent("PLAYER_REGEN_DISABLED")
  guard:SetScript("OnEvent", function() s:Hide() end)
  f:HookScript("OnHide", function() if not InCombatLockdown() then s:Hide() end end)
  return f
end

-- entries: { name, char or sub, icon, prof, out }; ones of the same kind that come while it is up join the rows
-- already there. kind: { eyebrow, click(entry) } (nil: the cooldowns)
local function show(entries, kind)
  banner = banner or build()
  local f = banner
  local list = (f:IsShown() and not f.tOut and f.kind == kind and f.list) or {}
  for _, e in ipairs(entries) do list[#list + 1] = e end
  f.list, f.kind = list, kind
  if not InCombatLockdown() then
    if kind and kind.macro then
      f.secure:SetAttribute("macrotext1", kind.macro)
      f.secure:ClearAllPoints()
      f.secure:SetAllPoints(f)
      f.secure:Show()
    else
      f.secure:Hide()
    end
  end
  font(f.eyebrow, 10) font(f.brand, 10) font(f.more, 11)
  f.eyebrow:SetText("|cff5b95ec" .. (kind and kind.eyebrow or "READY TO CRAFT") .. "|r")
  f.brand:SetText("|cff6b7280Muufo Moolah|r")
  local n = math.min(#list, MAX)
  local wide = f.eyebrow:GetStringWidth() + f.brand:GetStringWidth() + 24
  for i = 1, n do
    local e, r = list[i], row(f, i)
    font(r.name, 15) font(r.who, 12)
    r.icon:SetTexture(e.icon or 134400)
    r.name:SetText("|cfff3f4f6" .. e.name .. "|r")
    r.who:SetText(e.sub and ("|cff8b9099" .. e.sub .. "|r") or whoText(e.char))
    r.icon:Show() r.name:Show() r.who:Show()
    wide = math.max(wide, ICON + 11 + math.max(r.name:GetStringWidth(), r.who:GetStringWidth()))
  end
  for i = n + 1, #f.rows do
    local r = f.rows[i]
    r.icon:Hide() r.name:Hide() r.who:Hide()
  end
  local extra = #list - n
  f.more:SetText(extra > 0 and ("|cff8b9099+" .. extra .. " more|r") or "")
  f.more:SetShown(extra > 0)
  f:SetSize(math.max(280, EDGE + PAD * 2 + wide + 6), TOP + n * ROW + (extra > 0 and 18 or 0) + 2)
  place(f, 16)
  f.tOut, f.tIn, f.over = nil, 0, f:IsShown() and f:IsMouseOver() or false
  f:SetAlpha(0)
  f:Show()
  f:SetScript("OnUpdate", tick)
  if not f.over then leave(f, STAY) end
end

-- The card, the sound and the chat line; in a fight they wait for its end ------------------------------------

local held = {}

local function sayNow(entries)
  if #entries == 0 then return end
  table.sort(entries, function(a, b)
    if a.char ~= b.char then return a.char < b.char end
    return a.name < b.name
  end)
  if not pcall(show, entries) and RaidNotice_AddMessage and RaidWarningFrame then
    RaidNotice_AddMessage(RaidWarningFrame, "Ready to craft: " .. entries[1].name, { r = 1, g = 0.82, b = 0.3 })
  end
  if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING, "Master") end
  local bits = {}
  for _, e in ipairs(entries) do
    bits[#bits + 1] = "|T" .. tostring(e.icon or 134400) .. ":14:14:0:0:64:64:5:59:5:59|t |cffffd27a" .. e.name
      .. "|r |cff8a8f98(|r" .. whoText(e.char) .. "|cff8a8f98)|r"
  end
  print("|cffd9a63aMuufo Moolah|r Ready to craft: " .. table.concat(bits, ", "))
end

local function say(entries)
  if InCombatLockdown and InCombatLockdown() then
    for _, e in ipairs(entries) do held[#held + 1] = e end
  else
    sayNow(entries)
  end
end

-- What is ready and not told yet. Recipes that share one cooldown (all transmutes) end at the same second: they
-- are one row, named after the one that earns most.
local function check()
  local o = ns.Opt and ns.Opt()
  if not (MuufoAHDB and MuufoAHDB.recipes and o and o.window and o.window.cooldownAlert) then return end
  local now, groups, order = time(), {}, {}
  for char, profs in pairs(MuufoAHDB.recipes) do
    for prof, list in pairs(profs) do
      for _, r in pairs(list) do
        if r.cd and r.cd <= now and r.cdTold ~= r.cd then
          r.cdTold = r.cd
          local key = char .. "|" .. prof .. "|" .. math.floor(r.cd / 5)
          if not groups[key] then groups[key] = { char = char, prof = prof, recipes = {} } order[#order + 1] = key end
          table.insert(groups[key].recipes, r)
        end
      end
    end
  end
  local entries = {}
  for _, key in ipairs(order) do
    local g = groups[key]
    local best, bestProfit
    for _, r in ipairs(g.recipes) do
      local ok, c = pcall(ns.Craft, r)
      local p = ok and c and c.profit or -math.huge
      if not best or p > bestProfit or (p == bestProfit and (r.name or "") < (best.name or "")) then best, bestProfit = r, p end
    end
    local icon = best.out and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(best.out)
    entries[#entries + 1] = { name = best.name or "?", char = g.char, icon = icon, prof = g.prof, out = best.out }
  end
  say(entries)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function()
  if #held == 0 then return end
  local list = held
  held = {}
  sayNow(list)
end)

local readyAgain = ns.OnReady
ns.OnReady = function()
  if readyAgain then readyAgain() end
  MuufoAHDB.classes = MuufoAHDB.classes or {}
  MuufoAHDB.classes[me()] = select(2, UnitClass("player"))
  C_Timer.After(10, check)
  C_Timer.NewTicker(30, check)
end

-- /muucd: the card as it looks, with the recipes of the account that have a cooldown (one per character and
-- profession), whether ready or not; with none recorded yet, an example
function ns.CooldownTest()
  local list, seen = {}, {}
  for char, profs in pairs(MuufoAHDB.recipes or {}) do
    for prof, recipes in pairs(profs) do
      for _, r in pairs(recipes) do
        if r.cd and r.out and not seen[char .. prof] then
          seen[char .. prof] = true
          list[#list + 1] = { name = r.name or "?", char = char, prof = prof, out = r.out,
            icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.out) }
        end
      end
    end
  end
  if #list == 0 then list[1] = { name = "Transmute: Arcanite", char = me(), icon = 134400 } end
  say(list)
end

-- New prices --------------------------------------------------------------------------------------------------
-- The game loads the price file only at login and /reload, and an addon cannot look at the disk. But the
-- auction house's prices change every hour and the Windows task fetches them within minutes: so once the loaded
-- prices are more than 70 minutes old, newer ones are surely waiting. The card says so at most once an hour,
-- never in a fight or a dungeon or raid: then right after it, or on leaving. A click reloads.

local STALE, AGAIN = 70 * 60, 60 * 60
local PRICES = { eyebrow = "NEW AH PRICES", macro = "/reload", click = function() end }
local lastPricesCard, loginT = 0, time()
local pricesWaiting

local function busy()
  if InCombatLockdown and InCombatLockdown() then return true end
  local _, kind = IsInInstance()
  return kind == "party" or kind == "raid"
end

local function checkPrices()
  local d = MuufoAH_PriceData
  if not (d and d.t) then return end
  local now = time()
  -- in the first minutes after a login or a /reload the task may still be fetching: nothing to reload yet
  if now - d.t < STALE or now - lastPricesCard < AGAIN or now - loginT < 10 * 60 then pricesWaiting = false return end
  if busy() then pricesWaiting = true return end
  pricesWaiting = false
  lastPricesCard = now
  local h = math.floor((now - d.t) / 3600)
  local loaded = h >= 1 and (h .. " h old") or (math.floor((now - d.t) / 60) .. " min old")
  pcall(show, { { name = "Newer prices are waiting", sub = "Click to /reload · the loaded ones are " .. loaded,
    icon = "Interface\\AddOns\\MuufoAH\\Media\\Logo" } }, PRICES)
end

local p = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do p:RegisterEvent(ev) end
p:SetScript("OnEvent", function() if pricesWaiting then C_Timer.After(2, checkPrices) end end)

local pricesReady = ns.OnReady
ns.OnReady = function()
  if pricesReady then pricesReady() end
  loginT = time()
  C_Timer.NewTicker(60, checkPrices)
end

-- Favorites below average ------------------------------------------------------------------------------------
-- When a favorite of the Prices tab sells at least the chosen percent (/muuopt) below its average: the card, once
-- per price (a new, lower price tells again). Looked at 15 s after a login or /reload and after each AH scan; in a
-- fight or a dungeon or raid it waits. A click opens Prices on the item.

local FAVS = { eyebrow = "FAVORITES BELOW AVERAGE", click = function(e)
  if ns.ToggleCrafts then ns.ToggleCrafts("prices") end
  if ns.PricesSelect and e.out then ns.PricesSelect(e.out) end
end }
local favsWaiting

local function checkFavs()
  local o = ns.Opt and ns.Opt()
  local list = MuufoAHDB and MuufoAHDB.fav and MuufoAHDB.fav.items
  if not (o and o.window and o.window.favAlert and list) then return end
  if busy() then favsWaiting = true return end
  favsWaiting = false
  local pct = o.window.favAlertPct or 15
  MuufoAHDB.favTold = MuufoAHDB.favTold or {}
  local told, entries = MuufoAHDB.favTold, {}
  for id in pairs(list) do
    -- the market price now against the average (like against like); the card shows the price you pay now
    local ah, market, usual = ns.AH(id), ns.Market(id), ns.History(id)
    if ah and market and usual and usual > 0 then
      local below = math.floor((usual - market) / usual * 100 + 0.5)
      if below < pct then
        told[id] = nil
      elseif not told[id] or ah < told[id] then
        told[id] = ah
        entries[#entries + 1] = { name = (ns.ItemName and ns.ItemName(id)) or ("item " .. id), out = id,
          sub = ns.Money(ah) .. "  ·  " .. below .. "% below average",
          icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) }
      end
    end
  end
  if #entries == 0 then return end
  table.sort(entries, function(a, b) return a.name < b.name end)
  pcall(show, entries, FAVS)
  if PlaySound and SOUNDKIT and SOUNDKIT.AUCTION_WINDOW_OPEN then pcall(PlaySound, SOUNDKIT.AUCTION_WINDOW_OPEN, "Master") end
end

local fw = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do fw:RegisterEvent(ev) end
fw:SetScript("OnEvent", function() if favsWaiting then C_Timer.After(3, checkFavs) end end)

local favsReady = ns.OnReady
ns.OnReady = function()
  if favsReady then favsReady() end
  C_Timer.After(15, checkFavs)
  -- after an AH scan the prices change: look again a moment later
  local dirty = ns.PricesDirty
  if dirty then
    local timer
    ns.PricesDirty = function(...)
      dirty(...)
      if timer then timer:Cancel() end
      timer = C_Timer.NewTimer(5, function() timer = nil checkFavs() end)
    end
  end
end
