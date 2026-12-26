-- The Muufo Moolah window. Its Best crafts tab: every recipe your characters know, one box per profession, sorted by
-- what it earns when every material is bought on the auction house (/muucraft, the button on the AH). Its Prices
-- tab lives in Prices.lua (/muuah, the minimap button), its Journal tab in Journal.lua (/muuj), its Enchants tab in Enchants.lua (/muuench).
local _, ns = ...

local GREEN, RED, GREY, WHITE = "|cff5fd068", "|cffef6b5f", "|cff8b9099", "|cffe4e6ea"
local ROW_H = 28
local FALLBACK_ICON = {
  Alchemy = "Interface\\Icons\\Trade_Alchemy", Blacksmithing = "Interface\\Icons\\Trade_BlackSmithing",
  Engineering = "Interface\\Icons\\Trade_Engineering", Tailoring = "Interface\\Icons\\Trade_Tailoring",
  Leatherworking = "Interface\\Icons\\Trade_LeatherWorking", Enchanting = "Interface\\Icons\\Trade_Engraving",
  Cooking = "Interface\\Icons\\INV_Misc_Food_15", ["First Aid"] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
  Jewelcrafting = "Interface\\Icons\\INV_Misc_Gem_01",
}

local win, current, selected, selectedOut, offset = nil, nil, nil, nil, 0
local list = {}

local function itemName(id, fallback)
  local n = ((C_Item and C_Item.GetItemNameByID) or GetItemInfo)(id)
  if not n then
    -- the game hasn't seen this item yet: load it and draw the window again once it arrives
    if Item and Item.CreateFromItemID then
      local item = Item:CreateFromItemID(id)
      if not item:IsItemEmpty() then
        item:ContinueOnItemLoad(function() if ns.CraftsRefresh then C_Timer.After(0.05, ns.CraftsRefresh) end end)
      end
    elseif C_Item and C_Item.RequestLoadItemDataByID then
      C_Item.RequestLoadItemDataByID(id)
    end
    n = ns.ItemInfo(id)
  end
  return n or fallback or ("item " .. id)
end
local function itemIcon(id) return ((C_Item and C_Item.GetItemIconByID) or GetItemIcon)(id) or 134400 end
local function qualityColor(id)
  local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and c.hex or WHITE
end
local function bagCount(id) return ((C_Item and C_Item.GetItemCount) or GetItemCount)(id) or 0 end

local function font(fs, small, big)
  local o = ns.Opt()
  local path, size, flags = GameFontHighlight:GetFont()
  fs:SetFont(o.font or path, (o.fontSize or size) + (big and 2 or 0) - (small and 2 or 0), flags)
end

-- the professions any character knows, and that profession's recipes, best profit first
local function professions()
  local seen, out = {}, {}
  for _, profs in pairs(MuufoAHDB.recipes) do
    for prof in pairs(profs) do if not seen[prof] then seen[prof] = true out[#out + 1] = prof end end
  end
  table.sort(out)
  return out
end

-- how long until a time, short: "1d 19h", "3h 20m", "12m"
local function timeLeft(at)
  local s = math.max(0, at - time())
  local d, h, m = math.floor(s / 86400), math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60)
  if d > 0 then return d .. "d " .. h .. "h" end
  if h > 0 then return h .. "h " .. m .. "m" end
  return math.max(1, m) .. "m"
end

local function recipesOf(prof)
  local byOut, out = {}, {}
  local now = time()
  for char, profs in pairs(MuufoAHDB.recipes) do
    for _, r in pairs(profs[prof] or {}) do
      if r.out then
        local e = byOut[r.out]
        if e then
          e.char = e.char .. ", " .. char:match("^[^-]+")
        else
          e = { r = r, c = ns.Craft(r), char = char:match("^[^-]+") }
          byOut[r.out] = e
          out[#out + 1] = e
        end
        -- on cooldown only while every character that knows it waits: then the soonest one
        if r.cd and r.cd > now then
          if e.cd ~= false then e.cd = math.min(e.cd or r.cd, r.cd) end
        else
          e.cd = false
        end
      end
    end
  end
  for _, e in ipairs(out) do if not e.cd then e.cd = nil end end
  table.sort(out, function(a, b)
    local pa, pb = a.c.profit, b.c.profit
    if pa and pb then return pa > pb end
    if pa or pb then return pa ~= nil end
    return (a.r.name or "") < (b.r.name or "")
  end)
  return out
end

-- Crafting from the window --------------------------------------------------
-- The game crafts only while that profession's window is open, and only from a click. So the first click on
-- Create opens the profession (a secure click that casts it) and the window is kept invisible; the next click
-- crafts. The profession closes again with Best crafts.

local craftBar
local hiddenProf      -- true while we keep the profession window open and invisible
local wantHidden      -- the next profession window that opens is ours to hide

-- the profession window this client shows: the modern one or the classic one, whichever is open
local function profFrame()
  local pf, tf = _G.ProfessionsFrame, _G.TradeSkillFrame
  if pf and pf:IsShown() then return pf end
  if tf and tf:IsShown() then return tf end
  return tf or pf
end

local function openProfession()
  local T = C_TradeSkillUI
  local info = T and T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
  if info and info.professionName and (not T.IsTradeSkillReady or T.IsTradeSkillReady()) then return info.professionName end
  if GetTradeSkillLine then
    local name = GetTradeSkillLine()
    if name and name ~= "UNKNOWN" and profFrame() and profFrame():IsShown() then return name end
  end
end

local function hideProfession()
  local f = profFrame()
  if not f then return end
  -- invisible first: that is never refused; moving it away and making it ignore the mouse can be refused while
  -- the game is in the middle of its own secure opening, and then they wait for the next try
  f:SetAlpha(0)
  hiddenProf = true
  pcall(function()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 4000, -4000)
    f:EnableMouse(false)
  end)
end

local releaseLater = CreateFrame("Frame")
local function releaseProfession()
  if not hiddenProf then return end
  if InCombatLockdown() then
    -- panels can't be closed in combat: close it as soon as the fight ends
    releaseLater:RegisterEvent("PLAYER_REGEN_ENABLED")
    releaseLater:SetScript("OnEvent", function(self) self:UnregisterAllEvents() releaseProfession() end)
    return
  end
  hiddenProf = nil
  local f = profFrame()
  if C_TradeSkillUI and C_TradeSkillUI.CloseTradeSkill then pcall(C_TradeSkillUI.CloseTradeSkill) elseif CloseTradeSkill then pcall(CloseTradeSkill) end
  if f then
    if f:IsShown() then HideUIPanel(f) end
    f:SetAlpha(1)
    f:EnableMouse(true)
  end
end

-- the spell that opens a profession's window, where it isn't the profession's own name
local OPENS = { Mining = "Smelting" }
local NO_WINDOW = { Fishing = true, Herbalism = true, Skinning = true }

local function canMake(r)
  local n = math.huge
  for _, re in ipairs(r.r or {}) do n = math.min(n, math.floor(bagCount(re[1]) / re[2])) end
  if n == math.huge then n = 0 end
  return n
end

local progress = { total = 0, done = 0 }

local function craft(r, count)
  if not r or count < 1 then return end
  progress.total, progress.done, progress.name, progress.stopped = count, 0, itemName(r.out, r.name), nil
  if craftBar and craftBar.cast then craftBar.cast:Show() end
  local T = C_TradeSkillUI
  if T and T.CraftRecipe and r.id then
    T.CraftRecipe(r.id, count)
    return
  end
  if DoTradeSkill and GetNumTradeSkills then
    for i = 1, GetNumTradeSkills() do
      if GetTradeSkillInfo(i) == r.name then DoTradeSkill(i, count) return end
    end
  end
end

local function flat(parent, w, text)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w, 26)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    b:SetBackdropColor(0.137, 0.145, 0.165, 1)
    b:SetBackdropBorderColor(0.231, 0.243, 0.271, 1)
  end
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.text:SetPoint("CENTER")
  b.text:SetText(text or "")
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
  return b
end

local function buildCraftBar(d)
  local bar = CreateFrame("Frame", nil, d)
  bar:SetHeight(26)
  bar:SetPoint("BOTTOMLEFT", 12, 34)
  bar:SetPoint("BOTTOMRIGHT", -12, 34)
  craftBar = bar

  bar.all = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate,BackdropTemplate")
  bar.all:SetSize(120, 26)
  bar.all:SetPoint("LEFT")
  if bar.all.SetBackdrop then
    bar.all:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    bar.all:SetBackdropColor(0.137, 0.145, 0.165, 1)
    bar.all:SetBackdropBorderColor(0.231, 0.243, 0.271, 1)
  end
  bar.all.text = bar.all:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  bar.all.text:SetPoint("CENTER")
  bar.all:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  bar.all:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
  bar.all:RegisterForClicks("AnyUp", "AnyDown")

  bar.count = CreateFrame("EditBox", nil, bar, "BackdropTemplate")
  bar.count:SetSize(44, 26)
  bar.count:SetPoint("CENTER", -10, 0)
  if bar.count.SetBackdrop then
    bar.count:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    bar.count:SetBackdropColor(0.07, 0.075, 0.09, 1)
    bar.count:SetBackdropBorderColor(0.231, 0.243, 0.271, 1)
  end
  bar.count:SetFontObject(GameFontHighlight)
  bar.count:SetJustifyH("CENTER")
  bar.count:SetNumeric(true)
  bar.count:SetAutoFocus(false)
  bar.count:SetMaxLetters(3)
  bar.count:SetNumber(1)
  bar.count:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  bar.count:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  bar.minus = flat(bar, 26, "<")
  bar.minus:SetPoint("RIGHT", bar.count, "LEFT", -4, 0)
  bar.minus:SetScript("OnClick", function() bar.count:SetNumber(math.max(1, bar.count:GetNumber() - 1)) end)
  bar.plus = flat(bar, 26, ">")
  bar.plus:SetPoint("LEFT", bar.count, "RIGHT", 4, 0)
  bar.plus:SetScript("OnClick", function() bar.count:SetNumber(math.min(999, bar.count:GetNumber() + 1)) end)

  -- Create is a secure button: while the profession is closed its click casts the profession to open it
  bar.create = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate,BackdropTemplate")
  bar.create:SetSize(110, 26)
  bar.create:SetPoint("RIGHT")
  if bar.create.SetBackdrop then
    bar.create:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    bar.create:SetBackdropColor(0.122, 0.165, 0.22, 1)
    bar.create:SetBackdropBorderColor(0.239, 0.482, 0.851, 1)
  end
  bar.create.text = bar.create:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  bar.create.text:SetPoint("CENTER")
  bar.create:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  bar.create:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
  bar.create:RegisterForClicks("AnyUp", "AnyDown")
  -- the window to hide is marked before the click casts the profession: with "cast on key down" the profession
  -- opens on the press, before any OnClick of the release
  local function markHidden(self) if bar.create.mode ~= "craft" then wantHidden = true end end
  bar.create:HookScript("PreClick", markHidden)
  bar.all:HookScript("PreClick", markHidden)
  bar.create:HookScript("OnClick", function(self, _, down)
    if down then return end
    if self.mode == "craft" then craft(self.recipe, math.max(1, bar.count:GetNumber())) end
  end)
  bar.all:HookScript("OnClick", function(self, _, down)
    if down then return end
    if bar.create.mode == "craft" then
      local n = canMake(bar.create.recipe)
      if n > 0 then bar.count:SetNumber(n) craft(bar.create.recipe, n) end
    end
  end)

  bar.note = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  bar.note:SetPoint("CENTER")

  -- the cast bar: how far the current craft is, and how many of the batch are done
  local cast = CreateFrame("StatusBar", nil, bar, "BackdropTemplate")
  cast:SetHeight(20)
  cast:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 10)
  cast:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 10)
  cast:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  cast:SetStatusBarColor(0.239, 0.482, 0.851, 1)
  cast:SetMinMaxValues(0, 1)
  cast:SetValue(0)
  if cast.SetBackdrop then
    cast:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    cast:SetBackdropColor(0.07, 0.075, 0.09, 1)
    cast:SetBackdropBorderColor(0.231, 0.243, 0.271, 1)
  end
  cast.text = cast:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  cast.text:SetPoint("LEFT", 8, 0)
  cast.timer = cast:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  cast.timer:SetPoint("RIGHT", -8, 0)
  cast:Hide()
  cast:SetScript("OnUpdate", function(self)
    local name, _, _, startMS, endMS = UnitCastingInfo("player")
    local timer = ""
    if name and startMS and endMS and endMS > startMS then
      local now = GetTime() * 1000
      self:SetValue(math.min(1, (now - startMS) / (endMS - startMS)))
      -- this craft's seconds left, and the whole batch's
      local left = math.max(0, (endMS - now) / 1000)
      local after = math.max(0, progress.total - progress.done - 1) * (endMS - startMS) / 1000
      timer = ("%.1fs"):format(left)
      if after > 0 then
        local all = left + after
        timer = timer .. GREY .. "  ·  all " .. (all >= 60 and ("%d:%02d"):format(all / 60, all % 60) or ("%ds"):format(all)) .. "|r"
      end
    elseif progress.done >= progress.total and progress.total > 0 then
      self:SetValue(1)
    end
    font(self.timer, true)
    self.timer:SetText(timer)
    font(self.text, true)
    local label = progress.stopped and (RED .. "Stopped|r  ") or ""
    self.text:SetText(label .. (progress.name or "") .. "   " .. progress.done .. " / " .. progress.total)
  end)
  bar.cast = cast
end

-- what the bar offers for the chosen recipe; attributes change only out of combat
local function updateCraftBar(e, prof)
  local bar = craftBar
  if not bar then return end
  local me = UnitName("player")
  local mine = e and e.char and (", " .. e.char .. ","):find(", " .. me .. ",", 1, true)
  local show = e and mine and not NO_WINDOW[prof]
  bar.all:SetShown(show) bar.count:SetShown(show) bar.minus:SetShown(show) bar.plus:SetShown(show) bar.create:SetShown(show)
  font(bar.note, true)
  if not e then bar.note:SetText("") return end
  if not mine then
    bar.note:SetText(GREY .. "Log in as " .. (e.char or "?") .. " to craft this.|r")
    return
  end
  bar.note:SetText("")
  bar.create.recipe = e.r
  local open = openProfession()
  local n = canMake(e.r)
  font(bar.all.text) font(bar.create.text) font(bar.minus.text) font(bar.plus.text)
  bar.all.text:SetText("Create All [" .. n .. "]")
  if InCombatLockdown() then return end
  if open == prof then
    bar.create.mode = "craft"
    for _, b in ipairs({ bar.create, bar.all }) do b:SetAttribute("type", nil) end
    bar.create.text:SetText("Create")
  else
    -- either button's first click opens the profession out of sight
    bar.create.mode = "open"
    for _, b in ipairs({ bar.create, bar.all }) do
      b:SetAttribute("type", "spell")
      b:SetAttribute("spell", OPENS[prof] or prof)
    end
    bar.create.text:SetText("Open " .. prof)
  end
  -- the button grows with its text ("Open Blacksmithing" is wider than "Create")
  bar.create:SetWidth(math.max(110, math.ceil(bar.create.text:GetStringWidth()) + 24))
end

local castEvents = CreateFrame("Frame")
castEvents:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
castEvents:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
castEvents:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
castEvents:SetScript("OnEvent", function(_, ev)
  if progress.total == 0 or progress.done >= progress.total then return end
  if ev == "UNIT_SPELLCAST_SUCCEEDED" then
    progress.done = progress.done + 1
    if progress.done >= progress.total and craftBar and craftBar.cast then
      C_Timer.After(2, function() if progress.done >= progress.total then craftBar.cast:Hide() end end)
    end
  else
    progress.stopped = true
    progress.total = progress.done
    if craftBar and craftBar.cast then C_Timer.After(3, function() craftBar.cast:Hide() end) end
  end
end)

local tradeEvents = CreateFrame("Frame")
for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE", "BAG_UPDATE_DELAYED" }) do pcall(tradeEvents.RegisterEvent, tradeEvents, ev) end
tradeEvents:SetScript("OnEvent", function(_, ev)
  if ev == "TRADE_SKILL_SHOW" and wantHidden then
    wantHidden = nil
    -- hide it at once and again a moment later, after the game has placed its panels
    hideProfession()
    C_Timer.After(0, hideProfession)
    C_Timer.After(0.2, hideProfession)
    C_Timer.After(0.6, hideProfession)
  elseif ev == "TRADE_SKILL_CLOSE" and hiddenProf then
    -- the window we kept invisible closed: seen again at once, the mouse back when no fight forbids it
    hiddenProf = nil
    local f = profFrame()
    if f then
      f:SetAlpha(1)
      if InCombatLockdown() then
        releaseLater:RegisterEvent("PLAYER_REGEN_ENABLED")
        releaseLater:SetScript("OnEvent", function(self) self:UnregisterAllEvents() f:EnableMouse(true) end)
      else
        f:EnableMouse(true)
      end
    end
  end
  if ns.CraftsRefresh then C_Timer.After(0.1, ns.CraftsRefresh) end
end)

-- Building the window ---------------------------------------------------------

local ACCENT = { 0.239, 0.482, 0.851 }
local MIN_W = 810 -- the four tabs and a search box that still holds a word
local MAX_ROWS = 40

local function box(parent, r, g, b, er, eg, eb)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(r, g, b, 1)
    f:SetBackdropBorderColor(er or 0.137, eg or 0.149, eb or 0.169, 1)
  end
  return f
end

local function paint(f, r, g, b, er, eg, eb)
  if f.SetBackdropColor then f:SetBackdropColor(r, g, b, 1) f:SetBackdropBorderColor(er, eg, eb, 1) end
end

local refresh, layout

-- one row of a list: zebra, a faint line under it, a blue box with a bar when chosen, icon, name, a number right
local function makeRow(parent, i)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(ROW_H)
  b:SetPoint("TOPLEFT", 5, -30 - (i - 1) * ROW_H)
  b:SetPoint("TOPRIGHT", -5, -30 - (i - 1) * ROW_H)
  -- every other row a shade lighter, so the rows don't run together
  b.zebra = b:CreateTexture(nil, "BACKGROUND", nil, -2)
  b.zebra:SetAllPoints()
  b.zebra:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.03 or 0)
  -- a faint line under each row
  b.div = b:CreateTexture(nil, "BACKGROUND", nil, -1)
  b.div:SetPoint("BOTTOMLEFT", 6, 0)
  b.div:SetPoint("BOTTOMRIGHT", -6, 0)
  b.div:SetHeight(1)
  b.div:SetColorTexture(1, 1, 1, 0.06)
  -- the chosen row: a clear blue box with a bar on its left
  b.sel = b:CreateTexture(nil, "BACKGROUND", nil, -1)
  b.sel:SetAllPoints()
  b.sel:SetColorTexture(0.165, 0.267, 0.388, 1)
  b.bar = b:CreateTexture(nil, "ARTWORK")
  b.bar:SetPoint("TOPLEFT")
  b.bar:SetPoint("BOTTOMLEFT")
  b.bar:SetWidth(3)
  b.bar:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.07)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(22, 22)
  b.icon:SetPoint("LEFT", 10, 0)
  b.profit = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.profit:SetPoint("RIGHT", -10, 0)
  b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.name:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
  b.name:SetPoint("RIGHT", b.profit, "LEFT", -6, 0)
  b.name:SetJustifyH("LEFT")
  b.name:SetWordWrap(false)
  b:Hide()
  return b
end

-- Favorites -----------------------------------------------------------------------------------------------------
-- kept for the account: items in Prices, recipes (by what they make) in Best crafts

local function favs(kind)
  MuufoAHDB.fav = MuufoAHDB.fav or { items = {}, crafts = {} }
  MuufoAHDB.fav[kind] = MuufoAHDB.fav[kind] or {}
  return MuufoAHDB.fav[kind]
end

-- the list as shown: the favorites under a Favorites header first, then the rest under its own header;
-- with no favorite among them, the list as it is
local function withFavorites(entries, isFav, restLabel)
  local top, rest = {}, {}
  for _, e in ipairs(entries) do if isFav(e) then top[#top + 1] = e else rest[#rest + 1] = e end end
  if #top == 0 then return entries end
  local out = { { header = "Favorites", star = true } }
  for _, e in ipairs(top) do out[#out + 1] = e end
  if #rest > 0 then
    out[#out + 1] = { header = restLabel }
    for _, e in ipairs(rest) do out[#out + 1] = e end
  end
  return out
end

-- the game's own favorite star where this client has it, else the reputation star
local function setStar(tex, on)
  if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("auctionhouse-icon-favorite") then
    tex:SetAtlas(on and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off")
    tex:SetDesaturated(false)
    tex:SetVertexColor(1, 1, 1)
  else
    tex:SetTexture("Interface\\Common\\ReputationStar")
    tex:SetTexCoord(0, 0.5, 0, 0.5)
    tex:SetDesaturated(not on)
    tex:SetVertexColor(on and 1 or 0.5, on and 1 or 0.5, on and 1 or 0.5)
  end
end

-- the star button right of a detail pane's name
local function starButton(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(22, 22)
  b:SetPoint("TOPRIGHT", -12, -14)
  b.tex = b:CreateTexture(nil, "ARTWORK")
  b.tex:SetAllPoints()
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(self.on and "Remove from favorites" or "Add to favorites")
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  function b:Set(on) self.on = on setStar(self.tex, on) end
  return b
end

-- a list row drawn as a group header: a small grey label, a star for Favorites, nothing to click
local function drawHeader(b, e)
  b.entry, b.id = nil, nil
  b.header = true
  font(b.name, true)
  b.name:SetText("|cffaeb3bb" .. e.header .. "|r")
  b.profit:SetText("")
  if e.star then b.icon:Show() setStar(b.icon, true) else b.icon:Hide() end
  b.icon:SetSize(14, 14)
  b.sel:Hide()
  b.bar:Hide()
  b:Show()
end

-- a row back to an item row after it was a header
local function undoHeader(b)
  if not b.header then return end
  b.header = nil
  b.icon:Show()
  b.icon:SetSize(22, 22)
  b.icon:SetTexCoord(0, 1, 0, 1)
  b.icon:SetDesaturated(false)
  b.icon:SetVertexColor(1, 1, 1)
end

-- The card look of the detail panes (shared by Best crafts, Prices and Journal) --------------------------------
local BOX, EDGE_C, DEEP = { 0.153, 0.161, 0.184 }, { 0.231, 0.243, 0.271 }, { 0.110, 0.114, 0.133 }
local TONE = {
  green = { 0.373, 0.816, 0.408 }, red = { 0.937, 0.42, 0.373 }, grey = { 0.545, 0.565, 0.6 },
  blue = { 0.357, 0.584, 0.925 }, yellow = { 1, 0.824, 0.29 },
}
local function hexOf(c) return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end

-- a small label in capitals over a value
local function eyebrow(parent)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  function fs:Put(text, tone)
    font(self, true)
    self:SetText((tone and hexOf(TONE[tone] or TONE.grey) or "|cff8b9099") .. string.upper(text or "") .. "|r")
  end
  return fs
end

-- a pill: tinted ground, tinted rim, its text in the same tone. :Put(text, tone) or :Put(nil) to hide it
local function pill(parent)
  local f = box(parent, 0, 0, 0)
  f:SetHeight(18)
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.text:SetPoint("CENTER", 0, 0)
  function f:Put(text, tone)
    if not text then self:Hide() return end
    local c = TONE[tone or "grey"] or TONE.grey
    font(self.text, true)
    self.text:SetText(hexOf(c) .. text .. "|r")
    if self.SetBackdropColor then
      self:SetBackdropColor(c[1], c[2], c[3], 0.13)
      self:SetBackdropBorderColor(c[1], c[2], c[3], 0.4)
    end
    self:SetWidth(math.floor(self.text:GetStringWidth() + 18))
    self:Show()
  end
  f:Hide()
  return f
end

-- the game's fonts have no arrow glyphs: the arrow textures, tinted
local ARROW_DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-2:32:32:0:32:0:32:95:208:104|t"
local ARROW_UP = "|TInterface\\Buttons\\Arrow-Up-Up:12:12:0:2:32:32:0:32:0:32:239:107:95|t"

-- the price against its average as a pill: green with an arrow down below it, red with an arrow up above it
local function avgPill(p, now, avg, suffix)
  if not (now and avg and avg > 0) then p:Put(nil) return false end
  local diff = math.floor((now - avg) / avg * 100 + 0.5)
  if diff <= -10 then p:Put(ARROW_DOWN .. " " .. (-diff) .. "% below average" .. (suffix or ""), "green") return true end
  if diff >= 10 then p:Put(ARROW_UP .. " " .. diff .. "% above average" .. (suffix or ""), "red") return true end
  p:Put(nil)
  return false
end

-- a box of small figures, three a line: :Put({ { label, value }, ... }) gives back its height
local function stats(parent, max)
  local f = box(parent, BOX[1], BOX[2], BOX[3], EDGE_C[1], EDGE_C[2], EDGE_C[3])
  f.cells = {}
  for i = 1, max do
    local c = { label = eyebrow(f), value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight") }
    c.value:SetJustifyH("LEFT")
    c.value:SetWordWrap(false)
    c.sep = f:CreateTexture(nil, "ARTWORK")
    c.sep:SetColorTexture(EDGE_C[1], EDGE_C[2], EDGE_C[3], 1)
    c.sep:SetWidth(1)
    f.cells[i] = c
  end
  f.rule = {}
  function f:Put(list)
    local n = math.min(#list, #self.cells)
    if n == 0 then self:Hide() return 0 end
    local per = math.min(3, n)
    local w = (math.max(self:GetWidth(), 300) - 2) / per
    local lines = math.ceil(n / per)
    for i, c in ipairs(self.cells) do
      local l = list[i]
      if i <= n then
        local col, line = (i - 1) % per, math.floor((i - 1) / per)
        local x, y = 1 + col * w, -line * 44
        c.label:Put(l[1], l[3])
        c.label:ClearAllPoints() c.label:SetPoint("TOPLEFT", x + 10, y - 7) c.label:SetWidth(w - 16)
        font(c.value)
        c.value:SetText(l[2])
        c.value:ClearAllPoints() c.value:SetPoint("TOPLEFT", x + 10, y - 22) c.value:SetWidth(w - 16)
        c.sep:ClearAllPoints()
        c.sep:SetPoint("TOPLEFT", x, y - 1) c.sep:SetHeight(42)
        c.sep:SetShown(col > 0)
        c.label:Show() c.value:Show()
      else
        c.label:Hide() c.value:Hide() c.sep:Hide()
      end
    end
    for i = 1, lines - 1 do
      local r = self.rule[i]
      if not r then
        r = self:CreateTexture(nil, "ARTWORK")
        r:SetColorTexture(EDGE_C[1], EDGE_C[2], EDGE_C[3], 1)
        r:SetHeight(1)
        self.rule[i] = r
      end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 1, -i * 44) r:SetPoint("TOPRIGHT", -1, -i * 44)
      r:Show()
    end
    for i = lines, #self.rule do self.rule[i]:Hide() end
    self:SetHeight(lines * 44)
    self:Show()
    return lines * 44
  end
  return f
end

-- a card: a coloured edge on its left, a label in capitals, a pill top right
local function card(parent)
  local f = box(parent, BOX[1], BOX[2], BOX[3], EDGE_C[1], EDGE_C[2], EDGE_C[3])
  f.edge = f:CreateTexture(nil, "ARTWORK")
  f.edge:SetPoint("TOPLEFT", 1, -1)
  f.edge:SetPoint("BOTTOMLEFT", 1, 1)
  f.edge:SetWidth(3)
  f.title = eyebrow(f)
  f.title:SetPoint("TOPLEFT", 14, -9)
  f.pill = pill(f)
  f.pill:SetPoint("TOPRIGHT", -10, -6)
  function f:Tone(tone)
    local c = TONE[tone or "grey"] or TONE.grey
    self.edge:SetColorTexture(c[1], c[2], c[3], 1)
  end
  return f
end

-- the materials card: each material a row (icon in its quality's rim, name, where it is cheaper and its price
-- each, a pill of in bags of what it takes, the price), then a darker band with what is left to buy.
-- :Put{ mats = { { id, need }, ... }, title, pill = { text, tone }, tone, rows } gives back its height; with have(id)
-- it counts by that instead of the bags (haveTitle, footTitle name it so), note(id) adds to the line under the name
local function matCard(parent)
  local f = card(parent)
  f.hHave, f.hPrice = eyebrow(f), eyebrow(f)
  f.hHave:SetJustifyH("CENTER") f.hPrice:SetJustifyH("RIGHT")
  f.rows = {}
  for i = 1, 8 do
    local m = CreateFrame("Button", nil, f)
    m:SetHeight(34)
    m.line = m:CreateTexture(nil, "BACKGROUND")
    m.line:SetColorTexture(0.192, 0.204, 0.231, 1)
    m.line:SetPoint("TOPLEFT") m.line:SetPoint("TOPRIGHT")
    m.line:SetHeight(1)
    m.rim = box(m, 0, 0, 0)
    m.rim:SetSize(22, 22)
    m.rim:SetPoint("LEFT", 0, 0)
    m.icon = m.rim:CreateTexture(nil, "ARTWORK")
    m.icon:SetPoint("TOPLEFT", 1, -1) m.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    m.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    m.name = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.name:SetPoint("TOPLEFT", m.rim, "TOPRIGHT", 8, 2)
    m.name:SetJustifyH("LEFT") m.name:SetWordWrap(false)
    m.sub = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.sub:SetPoint("TOPLEFT", m.name, "BOTTOMLEFT", 0, -2)
    m.sub:SetJustifyH("LEFT") m.sub:SetWordWrap(false)
    m.have = pill(m)
    m.price = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.price:SetPoint("RIGHT", 0, 0)
    m.price:SetJustifyH("RIGHT")
    m:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    m:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.04)
    m:SetScript("OnEnter", function(self)
      if not self.itemID then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.itemID)
      GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Shift+click: search it on the open auction house
    m:SetScript("OnClick", function(self) if self.itemID and IsShiftKeyDown() then ns.SearchOnAH(self.itemID) end end)
    m:Hide()
    f.rows[i] = m
  end
  f.foot = f:CreateTexture(nil, "ARTWORK")
  f.foot:SetColorTexture(DEEP[1], DEEP[2], DEEP[3], 1)
  f.footLine = f:CreateTexture(nil, "ARTWORK", nil, 1)
  f.footLine:SetColorTexture(EDGE_C[1], EDGE_C[2], EDGE_C[3], 1)
  f.footLine:SetHeight(1)
  f.footLabel = eyebrow(f)
  f.footValue = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.footValue:SetJustifyH("RIGHT")

  function f:Put(o)
    local mats = o.mats or {}
    local n = math.min(#mats, #self.rows, o.rows or #self.rows)
    self:Tone(o.tone)
    self.title:Put(o.title or "Materials")
    if o.pill then self.pill:Put(o.pill[1], o.pill[2]) else self.pill:Put(nil) end
    local right = 12
    self.hPrice:Put("Price")
    self.hPrice:ClearAllPoints() self.hPrice:SetPoint("TOPRIGHT", -right, -30)
    self.hHave:Put(o.haveTitle or "In bags")
    self.hHave:ClearAllPoints() self.hHave:SetPoint("TOP", self, "TOPRIGHT", -right - 110 - 26, -30)
    local toBuy, unknown = 0, false
    for i, m in ipairs(self.rows) do
      local mat = i <= n and mats[i]
      if mat then
        local id, need = mat[1], mat[2]
        local each, have = ns.CostOf(id), (o.have or bagCount)(id)
        local v, a = ns.VendorBuy(id), ns.AH(id)
        local fromVendor = v and v > 0 and (not a or v <= a)
        m.itemID = id
        m:ClearAllPoints()
        m:SetPoint("TOPLEFT", 14, -46 - (i - 1) * 34)
        m:SetPoint("TOPRIGHT", -right, -46 - (i - 1) * 34)
        m.icon:SetTexture(itemIcon(id))
        local q = ns.ItemQuality and ns.ItemQuality(id)
        local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        paint(m.rim, 0, 0, 0, qc and qc.r or 0.4, qc and qc.g or 0.4, qc and qc.b or 0.4)
        font(m.name) font(m.sub, true) font(m.price)
        m.name:SetText(WHITE .. itemName(id) .. "|r" .. (fromVendor and "  |cff8b9099[VENDOR]|r" or ""))
        m.name:SetPoint("RIGHT", m, "RIGHT", -170, 0)
        m.sub:SetText(each and ("|cff8b9099" .. (fromVendor and "Vendor" or "AH") .. " · " .. ns.Money(each) .. " each" .. (o.note and o.note(id) or "") .. "|r")
          or "|cff8b9099no price" .. (o.note and o.note(id) or "") .. "|r")
        m.sub:SetPoint("RIGHT", m, "RIGHT", -170, 0)
        m.have:Put(have .. "/" .. need, (have >= need) and "green" or (have > 0 and "yellow" or "grey"))
        m.have:ClearAllPoints() m.have:SetPoint("CENTER", m, "RIGHT", -110 - 26, 0)
        m.price:SetText(each and (WHITE .. ns.Money(each * need) .. "|r") or "|cff8b9099?|r")
        local missing = math.max(0, need - have)
        if missing > 0 then
          if each then toBuy = toBuy + each * missing else unknown = true end
        end
        m:Show()
      else
        m.itemID = nil
        m:Hide()
      end
    end
    local y = -46 - n * 34
    self.footLine:ClearAllPoints()
    self.footLine:SetPoint("TOPLEFT", 4, y) self.footLine:SetPoint("TOPRIGHT", -1, y)
    self.foot:ClearAllPoints()
    self.foot:SetPoint("TOPLEFT", 4, y) self.foot:SetPoint("BOTTOMRIGHT", -1, 1)
    self.footLabel:Put(o.footTitle or "To buy · not in your bags")
    self.footLabel:ClearAllPoints() self.footLabel:SetPoint("TOPLEFT", 14, y - 11)
    font(self.footValue, false, true)
    self.footValue:SetText(unknown and "|cff8b9099?|r" or (WHITE .. ns.Money(toBuy) .. "|r"))
    self.footValue:ClearAllPoints() self.footValue:SetPoint("TOPRIGHT", -right, y - 8)
    local h = -y + 32
    self:SetHeight(h)
    self:Show()
    return h
  end
  return f
end

-- a card of lines: a label in capitals, then each line a white text and a grey one after it.
-- :Put{ title, lines = { { text, grey }, ... }, tone, pill = { text, tone } } gives back its height
local function lineCard(parent, max)
  local f = card(parent)
  f.lines = {}
  for i = 1, max do
    local l = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    l:SetJustifyH("LEFT") l:SetWordWrap(false)
    f.lines[i] = l
  end
  function f:Put(o)
    self:Tone(o.tone)
    self.title:Put(o.title)
    if o.pill then self.pill:Put(o.pill[1], o.pill[2]) else self.pill:Put(nil) end
    local n = math.min(#(o.lines or {}), #self.lines)
    for i, l in ipairs(self.lines) do
      local t = i <= n and o.lines[i]
      if t then
        font(l)
        l:SetText(WHITE .. t[1] .. "|r" .. (t[2] and ("  |cff8b9099" .. t[2] .. "|r") or ""))
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", 14, -30 - (i - 1) * 22)
        l:SetPoint("RIGHT", -12, 0)
        l:Show()
      else
        l:Hide()
      end
    end
    local h = 30 + n * 22 + 8
    self:SetHeight(h)
    self:Show()
    return h
  end
  return f
end

-- what the Prices tab builds with: the same boxes, rows, buttons and fonts as this tab
ns.UI = {
  eyebrow = eyebrow, pill = pill, avgPill = avgPill, stats = stats, card = card, matCard = matCard, lineCard = lineCard,
  TONE = TONE, hexOf = hexOf,
  box = box, paint = paint, font = font, flat = flat, row = makeRow,
  favs = favs, withFavorites = withFavorites, starButton = starButton, drawHeader = drawHeader, undoHeader = undoHeader,
  itemIcon = itemIcon, qualityColor = qualityColor, bagCount = bagCount,
  ACCENT = ACCENT, ROW_H = ROW_H, MAX_ROWS = MAX_ROWS,
}

-- put an item's name in the open auction house's search and run it; with the auction house closed, link it in chat
function ns.SearchOnAH(id)
  local name, link = ns.ItemInfo(id)
  name = name or (ns.ItemName and ns.ItemName(id))
  if not name then return end
  local ah = _G.AuctionHouseFrame
  if ah and ah:IsShown() and ah.SearchBar then
    local bar = ah.SearchBar
    if bar.SearchBox then bar.SearchBox:SetText(name) end
    if bar.StartSearch then bar:StartSearch() end
  elseif _G.AuctionFrame and _G.AuctionFrame:IsShown() and _G.BrowseName then
    _G.BrowseName:SetText(name)
    if _G.AuctionFrameBrowse_Search then _G.AuctionFrameBrowse_Search() end
  elseif link and ChatEdit_InsertLink then
    ChatEdit_InsertLink(link)
  end
end

-- which tab shows: its panes and the search's behaviour
local function showTab()
  if win.tab ~= "prices" and win.tab ~= "journal" and win.tab ~= "enchants" then win.tab = "crafts" end
  local crafts = win.tab == "crafts"
  win.cardBar:SetShown(crafts)
  win.listPane:SetShown(crafts)
  win.detail:SetShown(crafts)
  if ns.EnchantsShown then ns.EnchantsShown(win.tab == "enchants") end
  if ns.PricesShown then ns.PricesShown(win.tab == "prices") end
  if ns.JournalShown then ns.JournalShown(win.tab == "journal") end
  for _, t in ipairs(win.tabs) do
    local on = t.key == win.tab
    if on then paint(t, 0.122, 0.165, 0.22, 0.122, 0.165, 0.22) else paint(t, 0.082, 0.086, 0.102, 0.082, 0.086, 0.102) end
    t.line:SetShown(on)
    font(t.text)
    t.text:SetText((on and "|cffffffff" or "|cff9aa0aa") .. t.label .. "|r")
  end
  local hints = { crafts = "Search recipes", prices = "Search items", journal = "Search loot, bosses, dungeons",
    enchants = "Search enchants, materials" }
  win.hint:SetText(GREY .. hints[win.tab] .. "|r")
  win.results:Hide()
  if win.tab == "prices" and ns.PricesSetQuery then ns.PricesSetQuery(win.search:GetText()) end
  if win.tab == "journal" and ns.JournalSetQuery then ns.JournalSetQuery(win.search:GetText()) end
  if win.tab == "enchants" and ns.EnchantsSetQuery then ns.EnchantsSetQuery(win.search:GetText()) end
end

local function build()
  local saved = MuufoAHDB.craftsWin or {}
  win = box(UIParent, 0.082, 0.086, 0.102, 0.165, 0.176, 0.2)
  _G.MuufoAHCrafts = win
  win:SetSize(math.max(saved.w or 760, MIN_W), saved.h or 500)
  if saved.x then win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.x, saved.y) else win:SetPoint("CENTER") end
  win:SetFrameStrata("HIGH")
  win:SetClampedToScreen(true)
  win:SetMovable(true)
  win:SetResizable(true)
  if win.SetResizeBounds then win:SetResizeBounds(MIN_W, 420, 1400, 1000) elseif win.SetMinResize then win:SetMinResize(MIN_W, 420) end
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  local function save()
    MuufoAHDB.craftsWin = { w = win:GetWidth(), h = win:GetHeight(), x = win:GetLeft(), y = win:GetTop() }
  end
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function() win:StopMovingOrSizing() save() end)
  tinsert(UISpecialFrames, "MuufoAHCrafts")

  -- the header
  local head = box(win, 0.082, 0.086, 0.102, 0.082, 0.086, 0.102)
  head:SetPoint("TOPLEFT", 1, -1)
  head:SetPoint("TOPRIGHT", -1, -1)
  head:SetHeight(54)
  local headLine = head:CreateTexture(nil, "ARTWORK")
  headLine:SetColorTexture(0.137, 0.149, 0.169, 1)
  headLine:SetPoint("BOTTOMLEFT")
  headLine:SetPoint("BOTTOMRIGHT")
  headLine:SetHeight(1)
  local logo = head:CreateTexture(nil, "ARTWORK")
  logo:SetTexture("Interface\\AddOns\\MuufoAH\\Media\\Logo")
  logo:SetSize(32, 32)
  logo:SetPoint("LEFT", 14, 0)
  win.title = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -1)
  win.sub = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -3)
  win.sub:SetWidth(170)
  -- the four tabs: Prices, Best crafts, Journal, Enchants
  win.tabs = {}
  for i, t in ipairs({ { "prices", "Prices" }, { "crafts", "Best crafts" }, { "journal", "Journal" }, { "enchants", "Enchants" } }) do
    local b = CreateFrame("Button", nil, head, "BackdropTemplate")
    if b.SetBackdrop then b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }) end
    b:SetSize(84, 26)
    b:SetPoint("LEFT", head, "LEFT", 238 + (i - 1) * 88, 0)
    b.key, b.label = t[1], t[2]
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.text:SetPoint("CENTER", 0, 1)
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    b.line:SetPoint("BOTTOMLEFT")
    b.line:SetPoint("BOTTOMRIGHT")
    b.line:SetHeight(2)
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.05)
    b:SetScript("OnClick", function(self) win.tab = self.key showTab() layout() refresh() end)
    win.tabs[i] = b
  end
  local function flatButton(texture, tip, onClick)
    local bt = box(head, 0.122, 0.129, 0.149, 0.122, 0.129, 0.149)
    bt:SetSize(24, 24)
    bt:EnableMouse(true)
    local ic = bt:CreateTexture(nil, "ARTWORK")
    ic:SetSize(14, 14)
    ic:SetPoint("CENTER")
    ic:SetTexture(texture)
    ic:SetDesaturated(true)
    ic:SetVertexColor(0.75, 0.77, 0.8)
    bt:SetScript("OnMouseUp", onClick)
    bt:SetScript("OnEnter", function(self)
      paint(self, 0.165, 0.176, 0.2, 0.165, 0.176, 0.2)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText(tip)
      GameTooltip:Show()
    end)
    bt:SetScript("OnLeave", function(self)
      paint(self, 0.122, 0.129, 0.149, 0.122, 0.129, 0.149)
      GameTooltip:Hide()
    end)
    return bt
  end
  local close = flatButton("Interface\\Buttons\\UI-StopButton", "Close", function() win:Hide() end)
  close:SetPoint("RIGHT", -12, 0)
  local gear = flatButton("Interface\\Buttons\\UI-OptionsButton", "Options", function() win:Hide() ns.OpenOptions() end)
  gear:SetPoint("RIGHT", close, "LEFT", -6, 0)

  -- the search: any part of a name is enough; picking a result opens its profession with it chosen
  local sb = box(head, 0.122, 0.129, 0.149, 0.2, 0.212, 0.239)
  sb:SetHeight(26)
  sb:SetPoint("LEFT", win.tabs[#win.tabs], "RIGHT", 16, 0)
  sb:SetPoint("RIGHT", gear, "LEFT", -12, 0)
  local mag = sb:CreateTexture(nil, "ARTWORK")
  mag:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  mag:SetSize(14, 14)
  mag:SetPoint("LEFT", 8, -1)
  mag:SetVertexColor(0.6, 0.62, 0.66)
  local eb = CreateFrame("EditBox", nil, sb)
  eb:SetPoint("LEFT", mag, "RIGHT", 6, 1)
  eb:SetPoint("RIGHT", -26, 0)
  -- a small x that empties the search
  local clear = CreateFrame("Button", nil, sb)
  clear:SetSize(16, 16)
  clear:SetPoint("RIGHT", -6, 0)
  clear.tex = clear:CreateTexture(nil, "ARTWORK")
  clear.tex:SetAllPoints()
  clear.tex:SetTexture("Interface\\Buttons\\UI-StopButton")
  clear.tex:SetDesaturated(true)
  clear.tex:SetVertexColor(0.6, 0.62, 0.66)
  clear:SetScript("OnEnter", function(self) self.tex:SetVertexColor(0.95, 0.95, 0.97) end)
  clear:SetScript("OnLeave", function(self) self.tex:SetVertexColor(0.6, 0.62, 0.66) end)
  clear:Hide()
  eb:SetHeight(20)
  eb:SetAutoFocus(false)
  eb:SetFontObject(GameFontHighlight)
  eb:SetTextInsets(0, 0, 0, 0)
  local hint = eb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  hint:SetPoint("LEFT", 0, 0)
  hint:SetText(GREY .. "Search recipes|r")
  win.search = eb
  win.hint = hint
  win.sub:SetJustifyH("LEFT")
  win.sub:SetWordWrap(false)

  local res = box(win, 0.098, 0.106, 0.122, 0.231, 0.243, 0.271)
  res:SetPoint("TOPRIGHT", sb, "BOTTOMRIGHT", 0, -2)
  res:SetWidth(300)
  res:SetFrameStrata("DIALOG")
  res:Hide()
  res.rows = {}
  for i = 1, 10 do
    local r = CreateFrame("Button", nil, res)
    r:SetHeight(26)
    r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 26)
    r:SetPoint("TOPRIGHT", -3, -3 - (i - 1) * 26)
    r:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    r.first = r:CreateTexture(nil, "BACKGROUND")
    r.first:SetAllPoints()
    r.first:SetColorTexture(0.165, 0.267, 0.388, 1)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 6, 0)
    r.prof = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.prof:SetPoint("RIGHT", -8, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r.prof, "LEFT", -6, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r:SetScript("OnClick", function(self) ns.CraftsGoTo(self.hitProf, self.hitOut) end)
    res.rows[i] = r
  end
  win.results = res

  local function search(text)
    local q = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local hits, seen = {}, {}
    if q == "" then return hits end
    for _, profs in pairs(MuufoAHDB.recipes) do
      for prof, rs in pairs(profs) do
        for _, r in pairs(rs) do
          local name = r.out and itemName(r.out, r.name) or r.name or ""
          local at = name:lower():find(q, 1, true)
          -- or what it makes is of that kind ("bullets", "helmet"): after the names
          local kind = not at and r.out and ns.KindMatch(r.out, q)
          if (at or kind) and not seen[r.out] then
            seen[r.out] = true
            hits[#hits + 1] = { prof = prof, out = r.out, name = name, starts = (at == 1), byName = at ~= nil }
          end
        end
      end
    end
    -- names that start with the text first, then the rest, each alphabetically
    table.sort(hits, function(a, b)
      if a.byName ~= b.byName then return a.byName end
      if a.starts ~= b.starts then return a.starts end
      return a.name < b.name
    end)
    return hits
  end

  local function showResults()
    local hits = search(eb:GetText())
    local n = math.min(#hits, #res.rows)
    for i, r in ipairs(res.rows) do
      local h = hits[i]
      if h and i <= n then
        r.hitProf, r.hitOut = h.prof, h.out
        r.icon:SetTexture(itemIcon(h.out))
        font(r.name) font(r.prof, true)
        r.name:SetText(qualityColor(h.out) .. h.name .. "|r")
        r.prof:SetText(GREY .. h.prof .. "|r")
        r.first:SetShown(i == 1)
        r:Show()
      else
        r:Hide()
      end
    end
    res:SetHeight(n * 26 + 6)
    res:SetShown(n > 0)
    res.first = hits[1]
  end

  clear:SetScript("OnClick", function()
    eb:SetText("")
    eb:ClearFocus()
    res:Hide()
  end)
  -- on the Prices tab Enter only leaves the search; the first hit is already chosen
  eb:SetScript("OnTextChanged", function(self)
    hint:SetShown(self:GetText() == "")
    clear:SetShown(self:GetText() ~= "")
    if win.tab ~= "crafts" then
      -- the Enchants, Prices and Journal tabs filter their own lists as you type
      local ok, err = pcall(win.tab == "prices" and ns.PricesSetQuery
        or win.tab == "enchants" and ns.EnchantsSetQuery or ns.JournalSetQuery, self:GetText())
      if not ok then print("|cffd9a63aMuufo Moolah|r search: " .. tostring(err)) end
      return
    end
    local ok, err = pcall(showResults)
    if not ok then print("|cffd9a63aMuufo Moolah|r search: " .. tostring(err)) end
  end)
  eb:SetScript("OnEnterPressed", function(self)
    if win.tab ~= "crafts" then self:ClearFocus() return end
    if res.first then ns.CraftsGoTo(res.first.prof, res.first.out) end
  end)
  -- Escape only leaves the search, the text and what it found stay (the owner, 22 Dec: to write in chat meanwhile);
  -- the x empties it
  eb:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    if win.tab == "crafts" then res:Hide() end
  end)
  eb:SetScript("OnEditFocusGained", function() if win.tab == "crafts" then showResults() end end)
  sb:EnableMouse(true)
  sb:SetScript("OnMouseDown", function() eb:SetFocus() end)

  -- the professions, each in its own box
  win.cards = {}
  win.cardBar = CreateFrame("Frame", nil, win)
  win.cardBar:SetPoint("TOPLEFT", 16, -68)
  win.cardBar:SetPoint("TOPRIGHT", -16, -68)
  win.cardBar:SetHeight(50)

  -- the recipe list, in its own box
  local lp = box(win, 0.102, 0.11, 0.125)
  lp:SetPoint("TOPLEFT", 16, -130)
  lp:SetPoint("BOTTOMLEFT", 16, 16)
  win.listPane = lp
  lp:EnableMouseWheel(true)
  lp:SetScript("OnMouseWheel", function(_, delta)
    offset = math.max(0, math.min(offset - delta * 3, math.max(0, #list - (win.visibleRows or 1))))
    refresh()
  end)
  lp.hName = lp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lp.hName:SetPoint("TOPLEFT", 12, -8)
  lp.hProfit = lp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lp.hProfit:SetPoint("TOPRIGHT", -12, -8)
  local lpLine = lp:CreateTexture(nil, "ARTWORK")
  lpLine:SetColorTexture(0.137, 0.149, 0.169, 1)
  lpLine:SetPoint("TOPLEFT", 1, -26)
  lpLine:SetPoint("TOPRIGHT", -1, -26)
  lpLine:SetHeight(1)
  win.rows = {}
  for i = 1, MAX_ROWS do
    local b = makeRow(lp, i)
    b:SetScript("OnClick", function(self) if self.entry then selectedOut = self.entry.r.out refresh() end end)
    win.rows[i] = b
  end

  -- the chosen recipe, in its own box
  local d = box(win, 0.102, 0.11, 0.125)
  d:SetPoint("TOPLEFT", lp, "TOPRIGHT", 12, 0)
  d:SetPoint("BOTTOMRIGHT", -16, 16)
  win.detail = d
  d.icon = d:CreateTexture(nil, "ARTWORK")
  d.icon:SetSize(34, 34)
  d.icon:SetPoint("TOPLEFT", 12, -12)
  d.name = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -1)
  d.star = starButton(d, function()
    local out = selected and selected.r.out
    if not out then return end
    local f = favs("crafts")
    f[out] = (not f[out]) or nil
    refresh()
  end)
  d.name:SetPoint("RIGHT", d.star, "LEFT", -8, 0)
  -- the item's own tooltip over its icon and name; Shift+click links it (the owner, 20 Dec)
  d.hover = CreateFrame("Frame", nil, d)
  d.hover:SetPoint("TOPLEFT", d.icon, "TOPLEFT")
  d.hover:SetPoint("BOTTOM", d.icon, "BOTTOM")
  d.hover:SetPoint("RIGHT", d.name, "RIGHT")
  d.hover:EnableMouse(true)
  d.hover:SetScript("OnEnter", function(self)
    local id = selected and selected.r.out
    if not id then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetItemByID(id)
    GameTooltip:Show()
  end)
  d.hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
  d.hover:SetScript("OnMouseUp", function()
    local id = selected and selected.r.out
    local link = id and select(2, GetItemInfo(id))
    if link and IsModifiedClick() then HandleModifiedItemClick(link) end
  end)
  d.name:SetJustifyH("LEFT")
  d.name:SetWordWrap(false)
  d.info = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
  d.tiles = {}
  for i = 1, 4 do
    local t = box(d, 0.153, 0.161, 0.184, 0.231, 0.243, 0.271)
    t:SetHeight(42)
    t.label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.label:SetPoint("TOPLEFT", 8, -6)
    t.value = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.value:SetPoint("TOPLEFT", 8, -22)
    -- a strip along the top, coloured in the refresh (Cost has none)
    t.strip = t:CreateTexture(nil, "OVERLAY")
    t.strip:SetPoint("TOPLEFT", 1, -1)
    t.strip:SetPoint("TOPRIGHT", -1, -1)
    t.strip:SetHeight(3)
    t.strip:Hide()
    d.tiles[i] = t
  end
  -- under the tiles: the price now against its average as a pill, then the materials in a card
  d.avgPill = pill(d)
  d.avgPill:SetPoint("TOPLEFT", 12, -106)
  d.mat = matCard(d)
  d.hint = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.hint:SetPoint("BOTTOMLEFT", 12, 10)
  buildCraftBar(d)
  if ns.PricesBuild then ns.PricesBuild(win) end
  if ns.JournalBuild then ns.JournalBuild(win) end
  if ns.EnchantsBuild then ns.EnchantsBuild(win) end

  -- the grip in the corner that resizes the window
  local grip = CreateFrame("Button", nil, win)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function() win:StopMovingOrSizing() save() end)
  win:SetScript("OnSizeChanged", function() layout() refresh() end)

  win:SetScript("OnShow", function() showTab() layout() refresh() end)
  win:HookScript("OnHide", function()
    win.results:Hide()
    win.search:ClearFocus()
    -- the next opening starts with an empty search
    win.search:SetText("")
    releaseProfession()
  end)
  win:Hide()
end

-- sizes that follow the window: the list's share of the width, how many rows fit, the tiles' width
layout = function()
  if not win then return end
  local w, h = win:GetWidth(), win:GetHeight()
  if ns.PricesLayout then ns.PricesLayout(w, h) end
  if ns.JournalLayout then ns.JournalLayout(w, h) end
  if ns.EnchantsLayout then ns.EnchantsLayout(w, h) end
  win.listPane:SetWidth(math.floor((w - 44) * 0.45))
  win.visibleRows = math.max(1, math.min(MAX_ROWS, math.floor((h - 130 - 16 - 34) / ROW_H)))
  local dw = w - 44 - math.floor((w - 44) * 0.45)
  local tw = math.floor((dw - 24 - 18) / 4)
  for i, t in ipairs(win.detail.tiles) do
    t:SetWidth(tw)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", 12 + (i - 1) * (tw + 6), -56)
  end
end

local function setCards()
  local profs = professions()
  if not current or not tContains(profs, current) then current = profs[1] end
  local counts, owners = {}, {}
  for char, ps in pairs(MuufoAHDB.recipes) do
    for prof, rs in pairs(ps) do
      local n = 0
      for _ in pairs(rs) do n = n + 1 end
      counts[prof] = (counts[prof] or 0) + n
      owners[prof] = owners[prof] or {}
      table.insert(owners[prof], { name = char:match("^[^-]+"), n = n })
    end
  end
  -- the boxes share the window's width, so they never run past its edge
  local gap = 10
  local cw = math.floor((win.cardBar:GetWidth() - gap * (#profs - 1)) / math.max(#profs, 1))
  cw = math.max(90, math.min(186, cw))
  local x = 0
  for i, prof in ipairs(profs) do
    local c = win.cards[i]
    if not c then
      c = CreateFrame("Button", nil, win.cardBar, "BackdropTemplate")
      if c.SetBackdrop then c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }) end
      c:SetSize(176, 50)
      c.icon = c:CreateTexture(nil, "ARTWORK")
      c.icon:SetSize(34, 34)
      c.icon:SetPoint("LEFT", 8, 0)
      c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 10, -2)
      c.sub = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
      c.sub:SetPoint("RIGHT", -8, 0)
      c.sub:SetJustifyH("LEFT")
      c.sub:SetWordWrap(false)
      c:SetScript("OnClick", function(self) current, selectedOut, offset = self.prof, nil, 0 refresh() end)
      c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self.prof)
        for _, w in ipairs(self.who or {}) do GameTooltip:AddDoubleLine(w.name, w.n .. " recipes", 1, 1, 1, 0.6, 0.62, 0.66) end
        GameTooltip:Show()
      end)
      c:SetScript("OnLeave", function() GameTooltip:Hide() end)
      win.cards[i] = c
    end
    c.prof = prof
    local on = prof == current
    if on then paint(c, 0.122, 0.165, 0.22, ACCENT[1], ACCENT[2], ACCENT[3])
    else paint(c, 0.11, 0.118, 0.133, 0.145, 0.157, 0.176) end
    c.icon:SetTexture((MuufoAHDB.profIcons and MuufoAHDB.profIcons[prof]) or FALLBACK_ICON[prof] or 134400)
    font(c.name) font(c.sub, true)
    c.name:SetText((on and "|cffffffff" or "|cffdfe2e6") .. prof .. "|r")
    -- one character: its name; more: how many, and the names in the box's tooltip
    local who = owners[prof] or {}
    table.sort(who, function(a, b) return a.name < b.name end)
    c.who = who
    local label = (#who == 1) and who[1].name or (#who .. " characters")
    c.sub:SetText(GREY .. label .. " · " .. (counts[prof] or 0) .. " recipes|r")
    c:SetWidth(cw)
    c.name:SetPoint("RIGHT", c, "RIGHT", -6, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", x, 0)
    x = x + cw + gap
    c:Show()
  end
  for i = #profs + 1, #win.cards do win.cards[i]:Hide() end
  return #profs > 0
end

refresh = function()
  if not (win and win:IsShown()) then return end
  font(win.title, false, true)
  win.title:SetText("|cfff3f4f6Muufo Moolah|r")
  font(win.sub, true)
  win.sub:SetWordWrap(false)
  win.sub:SetText(GREY .. "Prices " .. (ns.AgeText() or "not loaded")
    .. (ns.PricedCount and (" · " .. (BreakUpLargeNumbers or tostring)(ns.PricedCount()) .. " items") or "") .. "|r")
  if win.tab == "prices" then
    if ns.PricesRefresh then ns.PricesRefresh() end
    return
  end
  if win.tab == "journal" then
    if ns.JournalRefresh then ns.JournalRefresh() end
    return
  end
  if win.tab == "enchants" then
    if ns.EnchantsRefresh then ns.EnchantsRefresh() end
    return
  end
  font(win.listPane.hName, true) font(win.listPane.hProfit, true)
  win.listPane.hName:SetText(GREY .. "Recipe|r")
  win.listPane.hProfit:SetText(GREY .. "Profit|r")

  if not setCards() then
    list = {}
    for _, b in ipairs(win.rows) do b:Hide() end
    win.detail:Hide()
    win.listPane:Show()
    win.listPane.hName:SetText(GREY .. "Open a profession window once on each character to learn its recipes.|r")
    win.listPane.hProfit:SetText("")
    return
  end
  local rows = win.visibleRows or 14
  local fav = favs("crafts")
  list = withFavorites(recipesOf(current), function(e) return fav[e.r.out] end, "All recipes")
  offset = math.max(0, math.min(offset, math.max(0, #list - rows)))
  -- the same recipe stays chosen across refreshes, found again by what it makes
  selected = nil
  for _, e in ipairs(list) do if e.r and e.r.out == selectedOut then selected = e end end
  if not selected then
    for _, e in ipairs(list) do if e.r then selected = e break end end
    selectedOut = selected and selected.r.out
  end
  for i = 1, MAX_ROWS do
    local b, e = win.rows[i], (i <= rows) and list[offset + i] or nil
    if e and e.header then
      drawHeader(b, e)
    elseif e then
      undoHeader(b)
      b.entry = e
      font(b.name) font(b.profit)
      b.icon:SetTexture(itemIcon(e.r.out))
      local priced = e.c.profit ~= nil
      -- like the game's own list: how many your bags make now, in brackets
      local n = canMake(e.r)
      -- on cooldown: how long it waits, instead of how many the bags make
      local tail = e.cd and (" |cffef6b5f(" .. timeLeft(e.cd) .. ")|r") or (n > 0 and (" |cffaeb3bb[" .. n .. "]|r") or "")
      b.name:SetText((priced and qualityColor(e.r.out) or "|cff777777") .. itemName(e.r.out, e.r.name) .. "|r" .. tail)
      b.profit:SetText(priced and ((e.c.profit >= 0 and GREEN or RED) .. ns.Money(e.c.profit, true) .. "|r") or "")
      b.sel:SetShown(e == selected)
      b.bar:SetShown(e == selected)
      b:Show()
    else
      b.entry = nil
      b:Hide()
    end
  end

  local d, e = win.detail, selected
  d:Show()
  for _, child in ipairs({ d.icon, d.name, d.info, d.star, d.hint }) do child:SetShown(e ~= nil) end
  for _, t in ipairs(d.tiles) do t:SetShown(e ~= nil) end
  if not e then d.avgPill:Hide() d.mat:Hide() updateCraftBar(nil) return end
  local r, c = e.r, e.c
  d.icon:SetTexture(itemIcon(r.out))
  font(d.name, false, true)
  d.name:SetText(qualityColor(r.out) .. itemName(r.out, r.name) .. "|r")
  font(d.info, true)
  local _, _, listings = ns.AH(r.out)
  d.info:SetText(GREY .. current .. " · " .. (e.char or "?") .. (listings and (" · " .. listings .. " on the AH") or " · not on the AH") .. "|r"
    .. (e.cd and (" |cffef6b5f· cooldown " .. timeLeft(e.cd) .. "|r") or ""))
  d.star:Set(favs("crafts")[r.out] and true or false)
  local avg = ns.History(r.out)
  -- Cost, After AH cut and Profit are of one craft: a craft that makes several (arrows, bandages) shows the
  -- average of as many, so the four tiles add up
  local made = r.made or 1
  local vals = {
    c.cost and (WHITE .. ns.Money(c.cost) .. "|r") or (GREY .. "-|r"),
    c.net and (WHITE .. ns.Money(c.net) .. "|r") or (GREY .. "-|r"),
    avg and (WHITE .. ns.Money(avg * made) .. "|r") or (GREY .. "-|r"),
    c.profit and ((c.profit >= 0 and GREEN or RED) .. ns.Money(c.profit, true) .. "|r") or (GREY .. "-|r"),
  }
  -- the colours of the Prices tab: Cost grey, After AH cut blue as the AH, the average yellow with how long it is
  -- over, Profit green or red
  local tone = { nil, "blue", "yellow", c.profit and (c.profit >= 0 and "green" or "red") or nil }
  local label = { "Cost", "After AH cut", ns.HistoryLabel(), "Profit" }
  if made ~= 1 then label[3] = label[3] .. " x" .. (made % 1 == 0 and string.format("%d", made) or string.format("%.1f", made)) end
  for i, t in ipairs(d.tiles) do
    font(t.label, true) font(t.value)
    local tc = tone[i] and TONE[tone[i]]
    t.label:SetText((tc and hexOf(tc) or GREY) .. label[i] .. "|r")
    t.value:SetText(vals[i])
    if tc then t.strip:SetColorTexture(tc[1], tc[2], tc[3], 1) t.strip:Show() else t.strip:Hide() end
  end
  -- the AH price now against the average, when it is 10% or more away: a pill under the tiles
  local top = avgPill(d.avgPill, ns.Market(r.out), avg, " now") and -132 or -106
  font(d.hint, true)
  d.hint:SetText(GREY .. "Shift+click a material to search it on the AH.|r")
  -- the materials in a card, its edge green when the recipe earns, red when it loses; room above the craft bar
  local room = math.max(1, math.floor((d:GetHeight() + top - 70 - 78) / 34))
  d.mat:ClearAllPoints()
  d.mat:SetPoint("TOPLEFT", 12, top) d.mat:SetPoint("TOPRIGHT", -12, top)
  d.mat:Put({
    mats = r.r or {}, rows = room, title = "Materials" .. ((r.made or 1) > 1 and (" for " .. r.made) or ""),
    tone = c.profit and (c.profit >= 0 and "green" or "red") or "grey",
  })
  updateCraftBar(e, current)
end

-- open a profession's tab with one recipe chosen and scrolled into view
function ns.CraftsGoTo(prof, out)
  if not win then return end
  current, selectedOut = prof, out
  local fav = favs("crafts")
  local entries = withFavorites(recipesOf(prof), function(e) return fav[e.r.out] end, "All recipes")
  local rows = win.visibleRows or 14
  for i, e in ipairs(entries) do
    if e.r and e.r.out == out then offset = math.max(0, i - math.ceil(rows / 2)) end
  end
  win.search:SetText("")
  win.search:ClearFocus()
  win.results:Hide()
  refresh()
end

-- open the window on a tab ("enchants", "prices", "crafts" or "journal"); the same tab again closes it, another switches to it
function ns.ToggleCrafts(tab)
  if InCombatLockdown() then
    print("|cffd9a63aMuufo Moolah|r: the window opens after combat.")
    return
  end
  if not win then build() end
  tab = tab or "crafts"
  if win:IsShown() and win.tab == tab then win:Hide() return end
  win.tab = tab
  if win:IsShown() then showTab() layout() refresh() else win:Show() end
end
function ns.TogglePrices() ns.ToggleCrafts("prices") end

-- names and icons arrive late for items the game has not seen this session: draw again then
local pending
local f = CreateFrame("Frame")
f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:SetScript("OnEvent", function()
  if pending or not (win and win:IsShown()) then return end
  pending = true
  C_Timer.After(0.3, function() pending = nil refresh() end)
end)

-- the window closes when combat starts: nothing in it is any use in a fight
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:SetScript("OnEvent", function() if win and win:IsShown() then win:Hide() end end)

ns.CraftsRefresh = function() if refresh then refresh() end end
