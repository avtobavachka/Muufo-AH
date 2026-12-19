-- Prices taken at the auction house itself: a full scan from the Muufo Moolah button on the auction
-- window, and every search you make there, both used at once instead of waiting for the next file.
local _, ns = ...

local FULL_WAIT = 15 * 60 -- the game allows one full scan every 15 minutes
local MAX_ROWS = 800      -- rows read per frame, so the game never stutters

local function live()
  MuufoAHDB.live = MuufoAHDB.live or { items = {} }
  return MuufoAHDB.live
end

-- the newest price we have for an item: the file, the last full scan, or a search at the auction house
ns.LivePrice = function(itemID, fileT)
  local L = MuufoAHDB and MuufoAHDB.live
  if not L then return nil end
  local best, bestT
  local s = L.items[itemID]
  if s and s.t > (fileT or 0) then best, bestT = s, s.t end
  if L.full and L.fullT and L.fullT > (fileT or 0) and (not bestT or L.fullT > bestT) then
    local p = L.full[itemID]
    return p and p[1], p and p[2], p and p[3], true
  end
  if best then return best[1], best[2], best[3], true end
end

local function remember(itemID, unit, qty, listings)
  if not (itemID and unit and unit > 0) then return end
  live().items[itemID] = { math.floor(unit + 0.5), qty or 1, listings or 1, t = time() }
  if ns.PricesDirty then ns.PricesDirty() end
end

-- Full scan --------------------------------------------------------------

local function modern() return C_AuctionHouse and C_AuctionHouse.ReplicateItems and C_AuctionHouse.GetNumReplicateItems end
local function legacy() return QueryAuctionItems and GetNumAuctionItems and GetAuctionItemInfo end
local function classicWindow()
  if not legacy() then return false end
  if not modern() then return true end
  return _G.AuctionFrame ~= nil and _G.AuctionFrame:IsShown()
end

local scan
local reader = CreateFrame("Frame")
reader:Hide()

local function waitLeft()
  if classicWindow() and CanSendAuctionQuery then
    local _, all = CanSendAuctionQuery()
    if all then return 0 end
  end
  return math.max(0, (live().scanAt or 0) + FULL_WAIT - time())
end

local function finish()
  reader:Hide()
  if scan.blizzard then pcall(scan.blizzard.RegisterEvent, scan.blizzard, "AUCTION_ITEM_LIST_UPDATE") end
  local p, n = {}, 0
  for id, unit in pairs(scan.mins) do
    p[id] = { math.floor(unit + 0.5), scan.counts[id], scan.listings[id] }
    n = n + 1
  end
  local L = live()
  L.full, L.fullT, L.items = p, time(), {}
  if ns.PricesDirty then ns.PricesDirty() end
  print(("|cffd9a63aMuufo Moolah|r: scanned %d items."):format(n))
  scan = nil
  if ns.RefreshButton then ns.RefreshButton() end
end

local function readOne(i)
  local count, buyout, itemID, _
  if scan.api == "modern" then
    _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = C_AuctionHouse.GetReplicateItemInfo(i - 1)
  else
    _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
  end
  if type(itemID) == "number" and type(buyout) == "number" and buyout > 0 and type(count) == "number" and count > 0 then
    local unit = buyout / count
    if not scan.mins[itemID] or unit < scan.mins[itemID] then scan.mins[itemID] = unit end
    scan.counts[itemID] = (scan.counts[itemID] or 0) + count
    scan.listings[itemID] = (scan.listings[itemID] or 0) + 1
  end
end

reader:SetScript("OnUpdate", function()
  if not (scan and scan.total) then return end
  local stop = math.min(scan.index + MAX_ROWS - 1, scan.total)
  for i = scan.index, stop do pcall(readOne, i) end
  scan.index = stop + 1
  if ns.RefreshButton then ns.RefreshButton() end
  if scan.index > scan.total then finish() end
end)

local function startReading(total)
  scan.total, scan.index = total or 0, 1
  reader:Show()
end

function ns.FullScan()
  if scan then return end
  local left = waitLeft()
  if left > 0 then
    print(("|cffd9a63aMuufo Moolah|r: the auction house allows a full scan again in %d min."):format(math.ceil(left / 60)))
    return
  end
  scan = { mins = {}, counts = {}, listings = {} }
  local ok
  if classicWindow() then
    scan.api = "legacy"
    local browse = _G.AuctionFrameBrowse
    if browse and browse.UnregisterEvent then browse:UnregisterEvent("AUCTION_ITEM_LIST_UPDATE") scan.blizzard = browse end
    ok = pcall(QueryAuctionItems, "", nil, nil, 0, nil, nil, true, false, nil)
  elseif modern() then
    scan.api = "modern"
    ok = pcall(C_AuctionHouse.ReplicateItems)
  end
  if not ok then
    if scan.blizzard then pcall(scan.blizzard.RegisterEvent, scan.blizzard, "AUCTION_ITEM_LIST_UPDATE") end
    scan = nil
    print("|cffd9a63aMuufo Moolah|r: the scan couldn't start. Try again in a moment.")
    return
  end
  live().scanAt = time()
  if ns.RefreshButton then ns.RefreshButton() end
end

-- Searches you make at the auction house --------------------------------

local function onBrowse()
  for _, r in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
    local key = r.itemKey
    if key and key.itemID and r.minPrice and (key.itemLevel == nil or key.itemSuffix == 0 or key.itemSuffix == nil) then
      remember(key.itemID, r.minPrice, r.totalQuantity, nil)
    end
  end
end

local function onCommodity(itemID)
  local n = C_AuctionHouse.GetNumCommoditySearchResults(itemID) or 0
  local first = n > 0 and C_AuctionHouse.GetCommoditySearchResultInfo(itemID, 1)
  if first and first.unitPrice then
    local qty = 0
    for i = 1, n do local r = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i) qty = qty + ((r and r.quantity) or 0) end
    remember(itemID, first.unitPrice, qty, n)
  end
end

local function onItem(itemKey)
  if not (itemKey and itemKey.itemID) then return end
  local n = C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0
  local low, qty = nil, 0
  for i = 1, n do
    local r = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
    if r and r.buyoutAmount and (r.quantity or 0) > 0 then
      local unit = r.buyoutAmount / r.quantity
      if not low or unit < low then low = unit end
      qty = qty + r.quantity
    end
  end
  if low then remember(itemKey.itemID, low, qty, n) end
end

-- the old window: a search whose every result fits on the page you see
local function onLegacyPage()
  if scan then return end
  local batch, total = GetNumAuctionItems("list")
  if not batch or batch == 0 or (total or 0) > batch then return end
  local mins, counts, listings = {}, {}, {}
  for i = 1, batch do
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = GetAuctionItemInfo("list", i)
    if type(itemID) == "number" and type(buyout) == "number" and buyout > 0 and (count or 0) > 0 then
      local unit = buyout / count
      if not mins[itemID] or unit < mins[itemID] then mins[itemID] = unit end
      counts[itemID] = (counts[itemID] or 0) + count
      listings[itemID] = (listings[itemID] or 0) + 1
    end
  end
  for id, unit in pairs(mins) do remember(id, unit, counts[id], listings[id]) end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "REPLICATE_ITEM_LIST_UPDATE", "AUCTION_ITEM_LIST_UPDATE", "BROWSE_RESULTS_UPDATED",
  "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do
  pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event, arg)
  if event == "AUCTION_HOUSE_SHOW" then
    C_Timer.After(0, function() if ns.ShowButton then ns.ShowButton() end end)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    if scan and scan.total then finish() elseif scan then
      if scan.blizzard then pcall(scan.blizzard.RegisterEvent, scan.blizzard, "AUCTION_ITEM_LIST_UPDATE") end
      scan = nil
    end
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
    if scan and not scan.total and scan.api == "modern" then startReading(C_AuctionHouse.GetNumReplicateItems()) end
  elseif event == "AUCTION_ITEM_LIST_UPDATE" then
    if scan and not scan.total and scan.api == "legacy" then
      local batch, total = GetNumAuctionItems("list")
      if (batch or 0) > 0 and batch >= (total or 0) then startReading(batch) end
    else
      pcall(onLegacyPage)
    end
  elseif event == "BROWSE_RESULTS_UPDATED" then
    pcall(onBrowse)
  elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    pcall(onCommodity, arg)
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    pcall(onItem, arg)
  end
end)

-- The button on the auction window -----------------------------------------

local button
function ns.RefreshButton()
  if not button then return end
  button.status = nil
  if scan and scan.total then
    button.status = ("Reading %d / %d"):format(math.min(scan.index - 1, scan.total), scan.total)
  elseif scan then
    button.status = "Waiting for the server..."
  else
    local left = waitLeft()
    if left > 0 then button.status = ("Next full scan in %d min"):format(math.ceil(left / 60)) end
  end
  button.icon:SetDesaturated((scan or waitLeft() > 0) and true or false)
  if GameTooltip:IsOwned(button) then button:GetScript("OnEnter")(button) end
end

-- FojjiCore puts its own tab and Scan button beside the auction window; ours does the same work, so the two
-- are kept hidden while the auction window is open (the owner's call of 18 Dec 2026)
local function ahShown()
  local frame = _G.AuctionHouseFrame or _G.AuctionFrame
  return frame and frame:IsShown()
end
local function hideFojji()
  for _, name in ipairs({ "FojjiCoreAuctionScanButton", "FojjiCoreProfessionsTab" }) do
    local f = _G[name]
    if f and f.Hide then
      if not f.muufoHidden then
        f.muufoHidden = true
        f:HookScript("OnShow", function(self) if ahShown() then self:Hide() end end)
      end
      if ahShown() then f:Hide() end
    end
  end
end

function ns.ShowButton()
  local frame = _G.AuctionHouseFrame or _G.AuctionFrame
  if not frame then return end
  -- FojjiCore places its buttons a moment after the window opens
  for _, t in ipairs({ 0, 0.6, 1.2 }) do C_Timer.After(t, hideFojji) end
  if not button then
    button = CreateFrame("Button", nil, frame)
    button:SetSize(32, 32)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.icon:SetTexture("Interface\\AddOns\\MuufoAH\\Media\\Logo")
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetScript("OnClick", function() ns.FullScan() end)
    button:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("Scan")
      if self.status then GameTooltip:AddLine(self.status, 0.6, 0.6, 0.65) end
      GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  button:SetParent(frame)
  button:ClearAllPoints()
  button:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, -24)
  button:SetFrameStrata("HIGH")
  button:Show()
  if not button.crafts then
    local c = CreateFrame("Button", nil, button)
    c:SetSize(32, 32)
    c:SetPoint("TOP", button, "BOTTOM", 0, -6)
    local icon = c:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
    c:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    c:SetScript("OnClick", function() ns.ToggleCrafts() end)
    c:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("Best crafts")
      GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button.crafts = c
  end
  ns.RefreshButton()
end

-- the "next scan in" line counts down while the window is open
C_Timer.NewTicker(30, function() if button and button:IsVisible() then ns.RefreshButton() end end)

-- The Guild & Communities window, larger than the rest of the interface: its own size, kept in
-- MuufoAHDB.guildScale; /muuguild 90 sets it in percent, and Ctrl + mouse wheel over the window changes it.
local GUILD_DEFAULT, GUILD_MIN, GUILD_MAX, GUILD_STEP = 1.25, 0.8, 2.0, 0.05

local function guildScale()
  local s = MuufoAHDB and MuufoAHDB.guildScale or GUILD_DEFAULT
  return math.max(GUILD_MIN, math.min(GUILD_MAX, s))
end

local function sizeGuild()
  local f = CommunitiesFrame
  if not f or InCombatLockdown() then return end
  f:SetScale(guildScale())
  if f.muufoSized then return end
  f.muufoSized = true
  f:HookScript("OnShow", function(self) if not InCombatLockdown() then self:SetScale(guildScale()) end end)
  f:EnableMouseWheel(true)
  f:HookScript("OnMouseWheel", function(self, delta)
    if not IsControlKeyDown() or InCombatLockdown() then return end
    local s = guildScale() + delta * GUILD_STEP
    s = math.floor(math.max(GUILD_MIN, math.min(GUILD_MAX, s)) * 100 + 0.5) / 100
    MuufoAHDB.guildScale = s
    self:SetScale(s)
  end)
end

local guildWatch = CreateFrame("Frame")
guildWatch:RegisterEvent("ADDON_LOADED")
guildWatch:RegisterEvent("PLAYER_LOGIN")
guildWatch:SetScript("OnEvent", function(_, event, name)
  if event == "PLAYER_LOGIN" or name == "Blizzard_Communities" then sizeGuild() end
end)

SLASH_MUUFOGUILD1 = "/muuguild"
SlashCmdList.MUUFOGUILD = function(msg)
  local pct = tonumber((msg or ""):match("(%d+)"))
  if not pct then
    print("|cff5b95ecMuufo Moolah|r guild window " .. math.floor(guildScale() * 100 + 0.5) .. "% · /muuguild 90 to change it ("
      .. math.floor(GUILD_MIN * 100) .. "-" .. math.floor(GUILD_MAX * 100) .. ")")
    return
  end
  MuufoAHDB.guildScale = math.max(GUILD_MIN, math.min(GUILD_MAX, pct / 100))
  if CommunitiesFrame and not InCombatLockdown() then CommunitiesFrame:SetScale(MuufoAHDB.guildScale) end
  print("|cff5b95ecMuufo Moolah|r guild window " .. math.floor(MuufoAHDB.guildScale * 100 + 0.5) .. "%")
end
