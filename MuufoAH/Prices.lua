-- The Prices tab of the Muufo Moolah window: find any item by any part of its name and see what it sells for on the
-- auction house, its week, the vendor and your bags. /muuah, or the left click on the minimap button.
-- It is built inside the Best crafts window (Crafts.lua), which hands it its helpers through ns.UI.
local _, ns = ...

local GREEN, RED, GREY, WHITE = "|cff5fd068", "|cffef6b5f", "|cff8b9099", "|cffe4e6ea"
local MAX_RESULTS = 500

-- Names ------------------------------------------------------------------------------------------------------

-- an item's name: what this client knows, else the built-in list (ItemNames.lua), else what was learned before
function ns.ItemName(id)
  local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if n then return n end
  local e = (ns.ITEM_NAMES and ns.ITEM_NAMES[id]) or (MuufoAHDB.names and MuufoAHDB.names[id])
  return e and e:sub(2) or nil
end

function ns.ItemQuality(id)
  local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
  if q then return q end
  local e = (ns.ITEM_NAMES and ns.ITEM_NAMES[id]) or (MuufoAHDB.names and MuufoAHDB.names[id])
  return e and tonumber(e:sub(1, 1)) or 1
end

local function colorOf(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and c.hex or WHITE
end

-- every item with a price, the file's and the ones seen at the auction house since
local function pricedIDs()
  local ids = {}
  local d = MuufoAH_PriceData
  if d and d.p then for id in pairs(d.p) do ids[id] = true end end
  local L = MuufoAHDB.live
  if L then
    for id in pairs(L.items or {}) do ids[id] = true end
    for id in pairs(L.full or {}) do ids[id] = true end
  end
  return ids
end

-- Items the built-in list (ItemNames.lua) lacks, mostly WoW Forever's own: their names are kept in
-- MuufoAHDB.names the first time the game gives them, so they are found later too, also after a relog, when the
-- game knows nothing yet, and once they have left the auction house. The game is asked a few at a time.
local index, indexDirty = nil, true

local function keep(id)
  if ns.ITEM_NAMES and ns.ITEM_NAMES[id] then return true end
  if MuufoAHDB.names[id] then return true end
  local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not n then return false end
  MuufoAHDB.names[id] = (C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id) or 1) .. n
  indexDirty = true
  return true
end

local asking
local function learnNames()
  if asking or not (C_Item and C_Item.RequestLoadItemDataByID) then return end
  MuufoAHDB.names = MuufoAHDB.names or {}
  local todo = {}
  for id in pairs(pricedIDs()) do
    if not keep(id) then todo[#todo + 1] = id end
  end
  if #todo == 0 then return end
  asking = true
  local i = 0
  local ticker
  ticker = C_Timer.NewTicker(0.2, function()
    for _ = 1, 40 do
      i = i + 1
      local id = todo[i]
      if not id then
        ticker:Cancel()
        asking = false
        -- whatever answered without an event is kept now
        for _, left in ipairs(todo) do keep(left) end
        return
      end
      C_Item.RequestLoadItemDataByID(id)
    end
  end)
end

-- a price seen at the auction house (a search or a full scan) puts its item in the list at once
-- (a full scan gives thousands at once: the list is rebuilt once, a second after the last)
local dirtyTimer
function ns.PricesDirty()
  indexDirty = true
  if dirtyTimer then dirtyTimer:Cancel() end
  dirtyTimer = C_Timer.NewTimer(1, function() dirtyTimer = nil if ns.PricesRefresh then ns.PricesRefresh() end end)
end

local learn = CreateFrame("Frame")
learn:RegisterEvent("GET_ITEM_INFO_RECEIVED")
learn:SetScript("OnEvent", function(_, _, id, ok)
  if ok and id and MuufoAHDB and MuufoAHDB.names then keep(id) end
end)

-- one entry per named item: { id, name, lower name, on the AH }
local function buildIndex()
  MuufoAHDB.names = MuufoAHDB.names or {}
  local priced = pricedIDs()
  for id in pairs(priced) do keep(id) end
  local seen, out = {}, {}
  local function add(id)
    if seen[id] then return end
    local n = ns.ItemName(id)
    if not n then return end
    seen[id] = true
    out[#out + 1] = { id = id, name = n, low = n:lower(), ah = priced[id] or false }
  end
  for id in pairs(priced) do add(id) end
  for id in pairs(ns.ITEM_NAMES or {}) do add(id) end
  for id in pairs(MuufoAHDB.names or {}) do add(id) end
  table.sort(out, function(a, b) return a.low < b.low end)
  index, indexDirty = out, false
end

-- what the search shows: on the AH first, then names that start with the text, then the rest, A to Z,
-- an empty search lists everything on the AH
local function find(text)
  if indexDirty or not index then buildIndex() end
  local q = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local hits = {}
  if q == "" then
    for _, e in ipairs(index) do if e.ah then hits[#hits + 1] = e end end
    return hits
  end
  -- then the items of that kind ("helmet", "arrows"), on the AH first
  local a, b, c, d, ka, kb = {}, {}, {}, {}, {}, {}
  for _, e in ipairs(index) do
    local at = e.low:find(q, 1, true)
    if at then
      local t = e.ah and (at == 1 and a or b) or (at == 1 and c or d)
      t[#t + 1] = e
    elseif ns.KindMatch(e.id, q) then
      local t = e.ah and ka or kb
      t[#t + 1] = e
    end
  end
  for _, t in ipairs({ a, b, c, d, ka, kb }) do
    for _, e in ipairs(t) do
      if #hits >= MAX_RESULTS then return hits end
      hits[#hits + 1] = e
    end
  end
  return hits
end

-- The tab ----------------------------------------------------------------------------------------------------

local P, hits, offset, selectedID, query = nil, {}, 0, nil, ""

-- the list as shown: the favorites first under their header (Crafts.lua's helpers, through ns.UI)
local function shown(q)
  local fav = ns.UI.favs("items")
  return ns.UI.withFavorites(find(q), function(e) return fav[e.id] end, "All items")
end
local function firstID()
  for _, e in ipairs(hits) do if e.id then return e.id end end
end

local function link(id)
  local _, l = ns.ItemInfo(id)
  if l then return l end
  local n = ns.ItemName(id)
  if not n then return nil end
  return colorOf(ns.ItemQuality(id)) .. "|Hitem:" .. id .. "::::::::::::|h[" .. n .. "]|h|r"
end

local function ahOpen()
  return (_G.AuctionHouseFrame and _G.AuctionHouseFrame:IsShown()) or (_G.AuctionFrame and _G.AuctionFrame:IsShown())
end

function ns.PricesBuild(win)
  local U = ns.UI
  P = CreateFrame("Frame", nil, win)
  P:SetPoint("TOPLEFT", 16, -68)
  P:SetPoint("BOTTOMRIGHT", -16, 16)

  -- the list
  local lp = U.box(P, 0.102, 0.11, 0.125)
  lp:SetPoint("TOPLEFT")
  lp:SetPoint("BOTTOMLEFT")
  P.list = lp
  lp:EnableMouseWheel(true)
  lp:SetScript("OnMouseWheel", function(_, delta)
    offset = math.max(0, math.min(offset - delta * 3, math.max(0, #hits - (P.visibleRows or 1))))
    ns.PricesRefresh()
  end)
  lp.hName = lp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lp.hName:SetPoint("TOPLEFT", 12, -8)
  lp.hPrice = lp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lp.hPrice:SetPoint("TOPRIGHT", -12, -8)
  local line = lp:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(0.137, 0.149, 0.169, 1)
  line:SetPoint("TOPLEFT", 1, -26)
  line:SetPoint("TOPRIGHT", -1, -26)
  line:SetHeight(1)
  P.rows = {}
  for i = 1, U.MAX_ROWS do
    local b = U.row(lp, i)
    b:SetScript("OnClick", function(self)
      if not self.id then return end
      if IsShiftKeyDown() then ns.SearchOnAH(self.id) return end
      selectedID = self.id
      ns.PricesRefresh()
    end)
    b:SetScript("OnEnter", function(self)
      if not self.id then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetItemByID(self.id)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    P.rows[i] = b
  end
  lp.empty = lp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  lp.empty:SetPoint("TOP", 0, -48)

  -- the chosen item
  local d = U.box(P, 0.102, 0.11, 0.125)
  d:SetPoint("TOPLEFT", lp, "TOPRIGHT", 12, 0)
  d:SetPoint("BOTTOMRIGHT")
  P.detail = d
  d.icon = d:CreateTexture(nil, "ARTWORK")
  d.icon:SetSize(34, 34)
  d.icon:SetPoint("TOPLEFT", 12, -12)
  d.name = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -1)
  d.star = U.starButton(d, function()
    if not selectedID then return end
    local f = U.favs("items")
    f[selectedID] = (not f[selectedID]) or nil
    hits = shown(query)
    ns.PricesRefresh()
  end)
  d.name:SetPoint("RIGHT", d.star, "LEFT", -8, 0)
  d.name:SetJustifyH("LEFT")
  d.name:SetWordWrap(false)
  d.info = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
  d.tiles = {}
  for i = 1, 4 do
    local t = U.box(d, 0.153, 0.161, 0.184, 0.231, 0.243, 0.271)
    t:SetHeight(42)
    t.label = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.label:SetPoint("TOPLEFT", 8, -6)
    t.value = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.value:SetPoint("TOPLEFT", 8, -22)
    -- a strip along the top: AH now blue, the average yellow, Craft cost green or red against buying it (set in the refresh)
    local c = (i == 1 and { 0.239, 0.482, 0.851 }) or (i == 2 and { 1, 0.824, 0.29 }) or (i == 4 and { 0.545, 0.565, 0.6 }) or nil
    if c then
      t.strip = t:CreateTexture(nil, "OVERLAY")
      t.strip:SetColorTexture(c[1], c[2], c[3], 1)
      t.strip:SetPoint("TOPLEFT", 1, -1)
      t.strip:SetPoint("TOPRIGHT", -1, -1)
      t.strip:SetHeight(3)
    end
    d.tiles[i] = t
  end
  -- under the tiles: the price against its average as a pill, the figures in a box, the materials in a card
  d.note = U.pill(d)
  d.note:SetPoint("TOPLEFT", 12, -106)
  d.stats = U.stats(d, 6)
  d.mat = U.matCard(d)
  d.src = U.lineCard(d, 6)
  d.recipe = U.lineCard(d, 4)
  d.ahButton = U.flat(d, 130, "Search on AH")
  d.ahButton:SetPoint("BOTTOMLEFT", 12, 34)
  d.ahButton:SetScript("OnClick", function() if selectedID and ahOpen() then ns.SearchOnAH(selectedID) end end)
  d.chatButton = U.flat(d, 130, "Link in chat")
  d.chatButton:SetPoint("LEFT", d.ahButton, "RIGHT", 8, 0)
  d.chatButton:SetScript("OnClick", function()
    local l = selectedID and link(selectedID)
    if l and ChatEdit_InsertLink and not ChatEdit_InsertLink(l) and ChatFrame_OpenChat then ChatFrame_OpenChat(l) end
  end)
  d.hint = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.hint:SetPoint("BOTTOMLEFT", 12, 10)

  P:Hide()
  return P
end

function ns.PricesLayout(w, h)
  if not P then return end
  local U = ns.UI
  P.list:SetWidth(math.floor((w - 44) * 0.5))
  P.visibleRows = math.max(1, math.min(U.MAX_ROWS, math.floor((h - 68 - 16 - 34) / U.ROW_H)))
  local dw = w - 44 - math.floor((w - 44) * 0.5)
  local tw = math.floor((dw - 24 - 18) / 4)
  for i, t in ipairs(P.detail.tiles) do
    t:SetWidth(tw)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", 12 + (i - 1) * (tw + 6), -56)
  end
end

function ns.PricesSetQuery(text)
  query = text or ""
  offset = 0
  hits = shown(query)
  selectedID = firstID()
  ns.PricesRefresh()
end

-- choose an item (the favorites card does): its row is brought into view when the list has it
function ns.PricesSelect(id)
  selectedID = id
  for i, e in ipairs(hits) do
    if e.id == id then offset = math.max(0, i - 3) break end
  end
  ns.PricesRefresh()
end

-- Enter in the search: the first hit is already chosen; it stays so
function ns.PricesFirst() return firstID() end

function ns.PricesShown(on)
  if not P then return end
  P:SetShown(on)
  if on then
    learnNames()
    if indexDirty or not index then hits = shown(query) end
    if not selectedID then selectedID = firstID() end
  end
end

-- the number of items with a price, for the window's subtitle
function ns.PricedCount()
  local n = 0
  for _ in pairs(pricedIDs()) do n = n + 1 end
  return n
end

-- where a recipe item comes from, as card lines: the Journal's bosses, quests and reputations first, else Wowhead's
-- sources in RecipeData.lua (ns.RECIPE_FROM), and a vendor's price where we have one. Gives the lines and the title.
local function recipeFrom(rid)
  local lines, drop = {}, false
  for _, src in ipairs(ns.RecipeSources and ns.RecipeSources(rid) or {}) do
    local boss, inst = src:match("^(.-) · (.+)$")
    if boss and not src:find("^Quest") then drop = true end
    lines[#lines + 1] = { boss or src, inst }
  end
  if #lines == 0 then
    for _, l in ipairs(ns.RECIPE_FROM and ns.RECIPE_FROM[rid] or {}) do lines[#lines + 1] = { l[1], l[2] } end
  end
  local v = ns.VendorBuy(rid)
  if v and v > 0 then lines[#lines + 1] = { "A vendor", "sells it for " .. ns.Money(v) } end
  if #lines == 0 then lines[1] = { "Not known", "a trainer, or no one has seen it drop" } end
  return lines, drop and "Drops from" or "Comes from"
end

function ns.PricesRefresh()
  if not (P and P:IsShown()) then return end
  local U = ns.UI
  local font = U.font
  if indexDirty then
    hits = shown(query)
  end
  local lp = P.list
  font(lp.hName, true) font(lp.hPrice, true)
  lp.hName:SetText(GREY .. "Item|r")
  lp.hPrice:SetText(GREY .. "AH price|r")
  local rows = P.visibleRows or 14
  offset = math.max(0, math.min(offset, math.max(0, #hits - rows)))
  for i = 1, U.MAX_ROWS do
    local b, e = P.rows[i], (i <= rows) and hits[offset + i] or nil
    if e and e.header then
      U.drawHeader(b, e)
    elseif e then
      U.undoHeader(b)
      b.id = e.id
      font(b.name) font(b.profit)
      b.icon:SetTexture(U.itemIcon(e.id))
      b.name:SetText(colorOf(ns.ItemQuality(e.id)) .. e.name .. "|r")
      local unit = ns.AH(e.id)
      b.profit:SetText(unit and (WHITE .. ns.Money(unit) .. "|r") or (GREY .. "not on AH|r"))
      b.sel:SetShown(e.id == selectedID)
      b.bar:SetShown(e.id == selectedID)
      b:Show()
    else
      b.id = nil
      b:Hide()
    end
  end
  font(lp.empty)
  lp.empty:SetText(GREY .. "No item has that in its name or kind.|r")
  lp.empty:SetShown(#hits == 0)

  local d, id = P.detail, selectedID
  local has = id ~= nil
  for _, child in ipairs({ d.icon, d.name, d.info, d.star, d.ahButton, d.chatButton }) do child:SetShown(has) end
  for _, t in ipairs(d.tiles) do t:SetShown(has) end
  d.note:Hide() d.stats:Hide() d.mat:Hide() d.src:Hide() d.recipe:Hide()
  font(d.hint, true)
  d.hint:SetText(GREY .. "Type a name or a kind (helmet, arrows) · Shift+click: search on the AH|r")
  if not has then return end

  local unit, qty, listings = ns.AH(id)
  d.icon:SetTexture(U.itemIcon(id))
  d.star:Set(U.favs("items")[id] and true or false)
  font(d.name, false, true)
  d.name:SetText(colorOf(ns.ItemQuality(id)) .. (ns.ItemName(id) or ("item " .. id)) .. "|r")
  font(d.info, true)
  if unit then
    local age = ns.AgeText(id)
    d.info:SetText(GREY .. (listings or 0) .. (listings == 1 and " listing" or " listings") .. " · " .. (qty or 0)
      .. " on the AH" .. (age and (" · " .. age) or "") .. "|r")
  else
    d.info:SetText(GREY .. "not on the AH in the last snapshot|r")
  end

  local usual, low, high, sellTime, buyTime = ns.History(id)
  local vendor = ns.VendorSell(id)
  local vals = {
    { "AH now", unit and (WHITE .. ns.Money(unit) .. "|r") or (GREY .. "-|r") },
    { usual and ns.HistoryLabel() or "Average", usual and (WHITE .. ns.Money(usual) .. "|r") or (GREY .. "-|r") },
    { "Vendor", vendor and vendor > 0 and (WHITE .. ns.Money(vendor) .. "|r") or (GREY .. "-|r") },
    { "Craft cost", GREY .. "-|r" },
  }
  -- what one costs to make, every material at its cheaper price of the AH and a vendor (vials, thread), by the
  -- cheapest recipe of the game (RecipeData.lua) or one your characters know; "-" when no recipe makes it or a
  -- material has no price. Tools such as an anvil are no materials.
  local cheapest, bestMats, bestMade
  for _, e in ipairs(ns.RecipesMaking and ns.RecipesMaking(id) or {}) do
    local each = e.c.cost and e.c.cost / (e.r.made or 1)
    if each and (not cheapest or each < cheapest) then cheapest, bestMats, bestMade = each, e.r.r, e.r.made or 1 end
  end
  for _, r in ipairs(ns.ALL_RECIPES and ns.ALL_RECIPES[id] or {}) do
    local cost, mats = 0, {}
    for k = 2, #r, 2 do
      local c = ns.CostOf(r[k])
      if not c then cost = nil break end
      cost = cost + c * r[k + 1]
      mats[#mats + 1] = { r[k], r[k + 1] }
    end
    local each = cost and cost / r[1]
    if each and (not cheapest or each < cheapest) then cheapest, bestMats, bestMade = each, mats, r[1] end
  end
  -- with no price for a material, still the materials of the first recipe, so you see what it takes
  if not bestMats then
    local r = ns.ALL_RECIPES and ns.ALL_RECIPES[id] and ns.ALL_RECIPES[id][1]
    if r then
      bestMats, bestMade = {}, r[1]
      for k = 2, #r, 2 do bestMats[#bestMats + 1] = { r[k], r[k + 1] } end
    end
  end
  if cheapest then vals[4][2] = WHITE .. ns.Money(math.floor(cheapest + 0.5)) .. "|r" end
  -- crafting against buying: green when making it costs no more than the AH now (else its average), red when more
  local buy = unit or usual
  local craftTone = "grey"
  if cheapest and buy and buy > 0 then craftTone = cheapest <= buy and "green" or "red" end
  local tc = U.TONE[craftTone]
  d.tiles[4].strip:SetColorTexture(tc[1], tc[2], tc[3], 1)
  local LABEL = { [1] = "|cff5b95ec", [2] = "|cffffd24a", [4] = U.hexOf(tc) }
  -- a recipe is not made by a recipe: no Craft cost tile, the other three share its room
  local classID = select(6, ((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant)(id))
  local nTiles = (classID == 9) and 3 or 4
  local tw = math.floor((d:GetWidth() - 24 - 6 * (nTiles - 1)) / nTiles)
  for i, t in ipairs(d.tiles) do
    font(t.label, true) font(t.value)
    t.label:SetText((LABEL[i] or GREY) .. vals[i][1] .. "|r")
    t.value:SetText(vals[i][2])
    if tw > 40 then
      t:SetWidth(tw)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", 12 + (i - 1) * (tw + 6), -56)
    end
    t:SetShown(i <= nTiles)
  end

  -- the price now against its average, as a pill under the tiles
  local top = U.avgPill(d.note, ns.Market(id), usual) and -132 or -106

  -- the figures in one box, three a line
  local lines = {}
  if low then lines[#lines + 1] = { "Lowest", WHITE .. ns.Money(low) .. "|r", "green" } end
  if high then lines[#lines + 1] = { "Highest", WHITE .. ns.Money(high) .. "|r", "red" } end
  if sellTime then lines[#lines + 1] = { "Best time to sell", WHITE .. sellTime .. "|r" } end
  if buyTime then lines[#lines + 1] = { "Best time to buy", WHITE .. buyTime .. "|r" } end
  lines[#lines + 1] = { "In your bags", WHITE .. tostring(U.bagCount(id)) .. "|r" }
  d.stats:ClearAllPoints()
  d.stats:SetPoint("TOPLEFT", 12, top) d.stats:SetPoint("TOPRIGHT", -12, top)
  local below = top - d.stats:Put(lines) - 10

  -- a recipe: where it comes from, in a card (the Journal's dungeons and raids, quests and reputations)
  if nTiles == 3 then
    local lines, title = recipeFrom(id)
    if #lines > 6 then
      local more = #lines - 5
      for i = #lines, 6, -1 do lines[i] = nil end
      lines[6] = { "and " .. more .. " more", nil }
    end
    d.src:ClearAllPoints()
    d.src:SetPoint("TOPLEFT", 12, below) d.src:SetPoint("TOPRIGHT", -12, below)
    d.src:Put({ title = title, lines = lines, tone = "blue" })
  end

  -- the materials in a card: its edge as the Craft cost tile, who of yours knows the recipe top right
  if bestMats and nTiles == 4 then
    local who = {}
    for char, profs in pairs(MuufoAHDB.recipes or {}) do
      for _, list in pairs(profs) do
        for _, r in pairs(list) do if r.out == id then who[#who + 1] = char:match("^[^-]+") break end end
      end
    end
    table.sort(who)
    local room = math.max(1, math.floor((d:GetHeight() + below - 64 - 78) / 34))
    d.mat:ClearAllPoints()
    d.mat:SetPoint("TOPLEFT", 12, below) d.mat:SetPoint("TOPRIGHT", -12, below)
    -- the recipe it is made by and where that comes from, in a card under the materials
    local rid, rsrc = nil, nil
    if ns.RecipeFor then rid, rsrc = ns.RecipeFor(id) end
    if rid then room = math.max(1, room - 3) end
    local h = d.mat:Put({
      mats = bestMats, rows = room, tone = craftTone,
      title = "Materials" .. (bestMade > 1 and (" for " .. bestMade) or ""),
      pill = #who > 0 and { "Known by " .. table.concat(who, ", "), "green" } or { "No character of yours knows it", "grey" },
    })
    if rid then
      local lines, title = recipeFrom(rid)
      local more = #lines > 3 and (#lines - 2) or 0
      if more > 0 then
        for i = #lines, 3, -1 do lines[i] = nil end
        lines[3] = { "and " .. more .. " more", nil }
      end
      d.recipe:ClearAllPoints()
      d.recipe:SetPoint("TOPLEFT", 12, below - h - 8) d.recipe:SetPoint("TOPRIGHT", -12, below - h - 8)
      d.recipe:Put({ title = (ns.ItemName(rid) or "Recipe") .. " · " .. title:lower(), lines = lines, tone = "blue" })
    end
  end

  -- Search on AH works only while the auction house is open
  local open = ahOpen()
  d.ahButton:SetAlpha(open and 1 or 0.4)
  d.ahButton:EnableMouse(open and true or false)
end

-- the Search on AH button follows the auction house opening and closing
local ahEvents = CreateFrame("Frame")
for _, ev in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do pcall(ahEvents.RegisterEvent, ahEvents, ev) end
ahEvents:SetScript("OnEvent", function() C_Timer.After(0.1, ns.PricesRefresh) end)
