-- The Best crafts window: every recipe your characters know, one tab per profession, sorted by what it
-- earns when every material is bought on the auction house. /muuah crafts, or the button on the AH.
local _, ns = ...

local GREEN, RED, GREY, WHITE = "|cff1eff00", "|cffff4d4d", "|cff8a8a98", "|cffffffff"
local ROWS, ROW_H = 14, 22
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

local function recipesOf(prof)
  local byOut, out = {}, {}
  for char, profs in pairs(MuufoAHDB.recipes) do
    for _, r in pairs(profs[prof] or {}) do
      if r.out and not byOut[r.out] then
        byOut[r.out] = true
        out[#out + 1] = { r = r, c = ns.Craft(r), char = char:match("^[^-]+") }
      end
    end
  end
  table.sort(out, function(a, b)
    local pa, pb = a.c.profit, b.c.profit
    if pa and pb then return pa > pb end
    if pa or pb then return pa ~= nil end
    return (a.r.name or "") < (b.r.name or "")
  end)
  return out
end

-- Building the window ---------------------------------------------------------

local function backdrop(f, r, g, b, a)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(r, g, b, a or 1)
    f:SetBackdropBorderColor(0.23, 0.18, 0.1, 1)
  end
end

local refresh

local function build()
  win = CreateFrame("Frame", "MuufoAHCrafts", UIParent, "BackdropTemplate")
  win:SetSize(680, 470)
  win:SetPoint("CENTER")
  win:SetFrameStrata("HIGH")
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  backdrop(win, 0.08, 0.08, 0.08, 0.97)
  tinsert(UISpecialFrames, "MuufoAHCrafts")

  local logo = win:CreateTexture(nil, "ARTWORK")
  logo:SetTexture("Interface\\AddOns\\MuufoAH\\Media\\Logo")
  logo:SetSize(28, 28)
  logo:SetPoint("TOPLEFT", 12, -10)
  win.title = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 8, 0)
  win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -2)
  local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() win:Hide() end)

  win.tabs = {}
  win.tabBar = CreateFrame("Frame", nil, win)
  win.tabBar:SetPoint("TOPLEFT", 10, -46)
  win.tabBar:SetPoint("TOPRIGHT", -10, -46)
  win.tabBar:SetHeight(28)
  local line = win:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(0.17, 0.17, 0.17, 1)
  line:SetPoint("TOPLEFT", 0, -76)
  line:SetPoint("TOPRIGHT", 0, -76)
  line:SetHeight(1)

  -- left: the recipe list
  win.listFrame = CreateFrame("Frame", nil, win)
  win.listFrame:SetPoint("TOPLEFT", 0, -80)
  win.listFrame:SetSize(300, ROWS * ROW_H)
  win.listFrame:EnableMouseWheel(true)
  win.listFrame:SetScript("OnMouseWheel", function(_, delta)
    offset = math.max(0, math.min(offset - delta * 3, math.max(0, #list - ROWS)))
    refresh()
  end)
  local split = win:CreateTexture(nil, "ARTWORK")
  split:SetColorTexture(0.17, 0.17, 0.17, 1)
  split:SetPoint("TOPLEFT", 300, -77)
  split:SetPoint("BOTTOMLEFT", 300, 0)
  split:SetWidth(1)
  win.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, win.listFrame)
    b:SetSize(300, ROW_H)
    b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    b.sel = b:CreateTexture(nil, "BACKGROUND")
    b.sel:SetAllPoints()
    b.sel:SetColorTexture(0.16, 0.14, 0.07, 1)
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.05)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", 12, 0)
    b.profit = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.profit:SetPoint("RIGHT", -10, 0)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
    b.name:SetPoint("RIGHT", b.profit, "LEFT", -6, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b:SetScript("OnClick", function(self) if self.entry then selectedOut = self.entry.r.out refresh() end end)
    win.rows[i] = b
  end

  -- right: the chosen recipe
  local d = CreateFrame("Frame", nil, win)
  d:SetPoint("TOPLEFT", 312, -88)
  d:SetPoint("BOTTOMRIGHT", -12, 10)
  win.detail = d
  d.icon = d:CreateTexture(nil, "ARTWORK")
  d.icon:SetSize(32, 32)
  d.icon:SetPoint("TOPLEFT")
  d.name = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 8, -1)
  d.info = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -2)
  d.tiles = {}
  for i, label in ipairs({ "Cost", "Sells, -5%", "Profit" }) do
    local t = CreateFrame("Frame", nil, d, "BackdropTemplate")
    t:SetSize(110, 40)
    t:SetPoint("TOPLEFT", (i - 1) * 116, -44)
    backdrop(t, 0.12, 0.12, 0.12, 1)
    if t.SetBackdropBorderColor then t:SetBackdropBorderColor(0.12, 0.12, 0.12, 1) end
    t.label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.label:SetPoint("TOPLEFT", 7, -5)
    t.label:SetText(GREY .. label .. "|r")
    t.value = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.value:SetPoint("TOPLEFT", 7, -20)
    d.tiles[i] = t
  end
  d.matHead = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.matHead:SetPoint("TOPLEFT", 0, -96)
  d.matHead:SetText("|cffffd100Materials|r")
  d.bagHead = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.bagHead:SetPoint("TOPRIGHT", -70, -96)
  d.bagHead:SetText(GREY .. "in bags|r")
  d.mats = {}
  for i = 1, 8 do
    local m = CreateFrame("Button", nil, d)
    m:SetSize(350, 22)
    m:SetPoint("TOPLEFT", 0, -112 - (i - 1) * 24)
    m.icon = m:CreateTexture(nil, "ARTWORK")
    m.icon:SetSize(18, 18)
    m.icon:SetPoint("LEFT")
    m.price = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.price:SetPoint("RIGHT", 0, 0)
    m.have = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.have:SetPoint("RIGHT", -70, 0)
    m.name = m:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    m.name:SetPoint("LEFT", m.icon, "RIGHT", 6, 0)
    m.name:SetPoint("RIGHT", m.have, "LEFT", -6, 0)
    m.name:SetJustifyH("LEFT")
    m.name:SetWordWrap(false)
    m:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    m:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.05)
    m:SetScript("OnEnter", function(self)
      if not self.itemID then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.itemID)
      GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() GameTooltip:Hide() end)
    m:SetScript("OnClick", function(self)
      local _, link = GetItemInfo(self.itemID)
      if link and IsModifiedClick() then HandleModifiedItemClick(link) end
    end)
    d.mats[i] = m
  end
  d.toBuy = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.toBuyValue = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.hint = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.hint:SetPoint("BOTTOMLEFT", 0, 0)
  d.hint:SetText(GREY .. "Shift+click a material to search it on the AH.|r")

  win:SetScript("OnShow", function() refresh() end)
  win:Hide()
end

local function setTabs()
  local profs = professions()
  if not current or not tContains(profs, current) then current = profs[1] end
  local x = 0
  for i, prof in ipairs(profs) do
    local t = win.tabs[i]
    if not t then
      t = CreateFrame("Button", nil, win.tabBar)
      t:SetHeight(26)
      t.icon = t:CreateTexture(nil, "ARTWORK")
      t.icon:SetSize(18, 18)
      t.icon:SetPoint("LEFT", 8, 0)
      t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      t.text:SetPoint("LEFT", t.icon, "RIGHT", 6, 0)
      t.line = t:CreateTexture(nil, "OVERLAY")
      t.line:SetColorTexture(0.85, 0.65, 0.23, 1)
      t.line:SetPoint("BOTTOMLEFT")
      t.line:SetPoint("BOTTOMRIGHT")
      t.line:SetHeight(2)
      t:SetScript("OnClick", function(self) current, selectedOut, offset = self.prof, nil, 0 refresh() end)
      win.tabs[i] = t
    end
    t.prof = prof
    font(t.text)
    t.icon:SetTexture((MuufoAHDB.profIcons and MuufoAHDB.profIcons[prof]) or FALLBACK_ICON[prof] or 134400)
    t.text:SetText((prof == current and "|cffffd100" or "|cff9a9a9a") .. prof .. "|r")
    t.line:SetShown(prof == current)
    t:SetWidth(t.text:GetStringWidth() + 42)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", x, 0)
    x = x + t:GetWidth() + 4
    t:Show()
  end
  for i = #profs + 1, #win.tabs do win.tabs[i]:Hide() end
  return #profs > 0
end

refresh = function()
  if not (win and win:IsShown()) then return end
  font(win.title, false, true)
  win.title:SetText("|cffffffffBest crafts|r")
  font(win.sub, true)
  win.sub:SetText(GREY .. "Buy the materials on the AH, craft, sell · prices " .. (ns.AgeText() or "not loaded") .. "|r")

  if not setTabs() then
    list = {}
    for _, b in ipairs(win.rows) do b:Hide() end
    win.detail:Hide()
    win.sub:SetText(GREY .. "Open a profession window once on each character to learn its recipes.|r")
    return
  end
  list = recipesOf(current)
  offset = math.max(0, math.min(offset, math.max(0, #list - ROWS)))
  -- the same recipe stays chosen across refreshes, found again by what it makes
  selected = nil
  for _, e in ipairs(list) do if e.r.out == selectedOut then selected = e end end
  if not selected then selected = list[1] selectedOut = selected and selected.r.out end
  for i = 1, ROWS do
    local b, e = win.rows[i], list[offset + i]
    if e then
      b.entry = e
      font(b.name) font(b.profit)
      b.icon:SetTexture(itemIcon(e.r.out))
      local priced = e.c.profit ~= nil
      b.name:SetText((priced and qualityColor(e.r.out) or "|cff777777") .. itemName(e.r.out, e.r.name) .. "|r")
      b.profit:SetText(priced and ((e.c.profit >= 0 and GREEN or RED) .. ns.Money(e.c.profit, true) .. "|r") or "")
      b.sel:SetShown(e == selected)
      b:Show()
    else
      b:Hide()
    end
  end

  local d, e = win.detail, selected
  if not e then d:Hide() return end
  d:Show()
  local r, c = e.r, e.c
  d.icon:SetTexture(itemIcon(r.out))
  font(d.name, false, true)
  d.name:SetText(qualityColor(r.out) .. itemName(r.out, r.name) .. "|r")
  font(d.info, true)
  local _, _, listings = ns.AH(r.out)
  d.info:SetText(GREY .. current .. " · " .. (e.char or "?") .. (listings and (" · " .. listings .. " on the AH") or " · not on the AH") .. "|r")
  local vals = {
    c.cost and (WHITE .. ns.Money(c.cost) .. "|r") or (GREY .. "-|r"),
    c.net and (WHITE .. ns.Money(c.net) .. "|r") or (GREY .. "-|r"),
    c.profit and ((c.profit >= 0 and GREEN or RED) .. ns.Money(c.profit, true) .. "|r") or (GREY .. "-|r"),
  }
  for i, t in ipairs(d.tiles) do font(t.label, true) font(t.value) t.value:SetText(vals[i]) t.label:SetText(GREY .. ({ "Cost", "Sells, -5%", "Profit" })[i] .. "|r") end

  local toBuy, unknown = 0, false
  for i, m in ipairs(d.mats) do
    local re = r.r and r.r[i]
    if re then
      local id, need = re[1], re[2]
      local each = ns.CostOf(id)
      local have = bagCount(id)
      m.itemID = id
      m.icon:SetTexture(itemIcon(id))
      font(m.name) font(m.have, true) font(m.price)
      m.name:SetText(WHITE .. itemName(id) .. " ×" .. need .. "|r")
      m.have:SetText((have >= need and GREEN or GREY) .. math.min(have, need) .. "/" .. need .. "|r")
      m.price:SetText(each and (WHITE .. ns.Money(each * need) .. "|r") or (GREY .. "?|r"))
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
  local n = r.r and #r.r or 0
  d.toBuy:ClearAllPoints()
  d.toBuy:SetPoint("TOPLEFT", 0, -112 - n * 24 - 4)
  d.toBuyValue:ClearAllPoints()
  d.toBuyValue:SetPoint("TOPRIGHT", d, "TOPLEFT", 350, -112 - n * 24 - 4)
  font(d.toBuy) font(d.toBuyValue) font(d.hint, true)
  d.toBuy:SetText(WHITE .. "Still to buy|r")
  d.toBuyValue:SetText(unknown and (GREY .. "?|r") or (WHITE .. ns.Money(toBuy) .. "|r"))
end

function ns.ToggleCrafts()
  if not win then build() end
  if win:IsShown() then win:Hide() else win:Show() end
end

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
