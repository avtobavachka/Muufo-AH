-- The Enchants tab of the Muufo Moolah window: every enchant of WoW Forever by the piece it goes on, the materials it
-- takes, what they cost, and buying the missing ones at the open auction house. /muuench. The list comes from
-- EnchantData.lua (tools/enchant_db.py); what an enchant does is the game's own text of its spell.
-- It is built inside the Best crafts window (Crafts.lua), which hands it its helpers through ns.UI.
local _, ns = ...

local GREY, WHITE, RED = "|cff8b9099", "|cffe4e6ea", "|cffef6b5f"
local PIECE_W = 156
local MAIL_KEEP = 3 * 86400 -- bought and not yet seen in the bags: forgotten after this long
local DEAR = 1.25           -- a price this much over the last one known is pointed out before you confirm
local ICON = {
  Weapon = "INV_Sword_04", ["2H Weapon"] = "INV_Axe_09", ["Off-Hand"] = "INV_Misc_Orb_01", Shield = "INV_Shield_04",
  Necklace = "INV_Jewelry_Necklace_01", Cloak = "INV_Misc_Cape_18", Chest = "INV_Chest_Plate04",
  Bracer = "INV_Bracer_07", Gloves = "INV_Gauntlets_04", Boots = "INV_Boots_05",
}

local E                      -- the tab's frame
local query = ""
local view = {}              -- { { piece, items = { enchant, ... } }, ... } that the search leaves
local piece, spell           -- the chosen ones
local off = { a = 0, b = 0 }
local times = 1              -- how many of the enchant the materials are for
local buy = { state = "idle" } -- idle, asked (the price is on its way), ready (the price is on the button), sent
local redraw

-- What we have ------------------------------------------------------------------------------------------------

local function me() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end
local function count(id, bank) return ((C_Item and C_Item.GetItemCount) or GetItemCount)(id, bank) or 0 end

-- the auction house sends what you buy by mail: it counts as yours until it shows in the bags, so nothing is bought twice
local function mail()
  MuufoAHDB.enchMail = MuufoAHDB.enchMail or {}
  MuufoAHDB.enchMail[me()] = MuufoAHDB.enchMail[me()] or {}
  return MuufoAHDB.enchMail[me()]
end
-- n still on their way, last: how many were in the bags and the bank when we looked last. What came in since is what
-- was taken from the mail; what went out was spent, and does not make the mail fuller
local function inMail(id)
  local m = mail()[id]
  if not m then return 0 end
  if not m.last or time() - m.t > MAIL_KEEP then mail()[id] = nil return 0 end
  local now = count(id, true)
  if now > m.last then m.n = m.n - (now - m.last) end
  m.last = now
  if m.n <= 0 then mail()[id] = nil return 0 end
  return m.n
end
local function noteBought(id, n)
  mail()[id] = { n = inMail(id) + n, last = count(id, true), t = time() }
end
-- the open mailbox knows best: no more is on its way than lies in it (a letter just bought is given a minute to come)
local function readMailbox()
  if not (next(mail()) and GetInboxNumItems and GetInboxItem) then return end
  local shown, all = GetInboxNumItems()
  if (all or 0) > (shown or 0) then return end -- more letters than the game shows at once
  local there = {}
  for i = 1, shown or 0 do
    for j = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
      local _, id, _, n = GetInboxItem(i, j)
      if id then there[id] = (there[id] or 0) + (n or 1) end
    end
  end
  for id, m in pairs(mail()) do
    if time() - m.t > 60 then
      m.n = math.min(m.n, there[id] or 0)
      if m.n <= 0 then mail()[id] = nil end
    end
  end
end
local function have(id) return count(id, true) + inMail(id) end

-- a material whose merchant asks no more than the auction house
local function atVendor(id)
  local v, a = ns.VendorBuy(id), ns.AH(id)
  return v and v > 0 and (not a or v <= a)
end

-- The list ---------------------------------------------------------------------------------------------------

-- what the enchant does, in the game's words; nil until the game has loaded its spell
local function effect(id)
  local d = C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(id)
  return d and d ~= "" and d or nil
end

local asked
local function askEffects()
  if asked or not (C_Spell and C_Spell.RequestLoadSpellData) then return end
  asked = true
  for _, p in ipairs(ns.ENCHANTS or {}) do
    for _, e in ipairs(p[2]) do C_Spell.RequestLoadSpellData(e[1]) end
  end
end

-- all the materials at today's price (the merchant's where he is cheaper), and at their usual one; nil when one has no price
local function cost(e)
  local now, usual = 0, 0
  for _, m in ipairs(e[5]) do
    local each = ns.CostOf(m[1])
    now = now and each and now + each * m[2] or nil
    local avg = atVendor(m[1]) and ns.VendorBuy(m[1]) or ns.History(m[1])
    usual = usual and avg and usual + avg * m[2] or nil
  end
  return now, usual
end

local function hit(p, e, q)
  if (p[1] .. " " .. e[2]):lower():find(q, 1, true) then return true end
  local d = effect(e[1])
  if d and d:lower():find(q, 1, true) then return true end
  for _, m in ipairs(e[5]) do
    if (ns.ItemName(m[1]) or ""):lower():find(q, 1, true) then return true end
  end
end

local function buildView()
  local q = query:lower():gsub("^%s+", ""):gsub("%s+$", "")
  view = {}
  for _, p in ipairs(ns.ENCHANTS or {}) do
    local items = {}
    for _, e in ipairs(p[2]) do if q == "" or hit(p, e, q) then items[#items + 1] = e end end
    if #items > 0 then view[#view + 1] = { piece = p[1], items = items } end
  end
end

local function chosen()
  local v
  for _, x in ipairs(view) do if x.piece == piece then v = x end end
  v = v or view[1]
  piece = v and v.piece
  local e
  for _, x in ipairs(v and v.items or {}) do if x[1] == spell then e = x end end
  e = e or (v and v.items[1])
  if spell ~= (e and e[1]) then spell, times = e and e[1], 1 end
  return v, e
end

-- Buying -----------------------------------------------------------------------------------------------------
-- One material at a time and two clicks for each: the first asks the auction house for its price, the second pays it.
-- Both have to be clicks of the player, the game allows a purchase no other way.

local function ahOpen() return _G.AuctionHouseFrame and _G.AuctionHouseFrame:IsShown() end
local function say(text) print("|cffd9a63aMuufo Moolah|r: " .. text) end

-- a purchase already sent is not dropped: its answer still tells what is in the mail
local function cancel(sentToo)
  if buy.state == "sent" and not sentToo then return end
  if (buy.state == "asked" or buy.state == "ready") and C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
    pcall(C_AuctionHouse.CancelCommoditiesPurchase)
  end
  buy = { state = "idle" }
end

-- what is still to be bought there: { { id, n }, ... }, and whether a merchant has the rest
local function missing(e)
  local out, vendor = {}, false
  for _, m in ipairs(e and e[5] or {}) do
    local n = m[2] * times - have(m[1])
    if n > 0 then
      if atVendor(m[1]) then vendor = true else out[#out + 1] = { m[1], n } end
    end
  end
  return out, vendor
end

-- in case no answer comes: the button is free again
local function giveUp(b, text)
  C_Timer.After(10, function()
    if buy ~= b or b.state == "ready" then return end
    cancel(true)
    say(text)
    redraw()
  end)
end

local function ask(id, n)
  local key = C_AuctionHouse.MakeItemKey and C_AuctionHouse.MakeItemKey(id)
  local info = key and C_AuctionHouse.GetItemKeyInfo and C_AuctionHouse.GetItemKeyInfo(key)
  if info and info.isCommodity == false then
    -- sold one auction at a time: no price for a number of them, so it is searched and bought in the game's own window
    ns.SearchOnAH(id)
    say((ns.ItemName(id) or "This") .. " is sold by single auctions, buy it in the auction window.")
    return
  end
  if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
    say("the auction house is busy, click again in a moment.")
    return
  end
  buy = { state = "asked", id = id, n = n }
  C_AuctionHouse.StartCommoditiesPurchase(id, n)
  giveUp(buy, "the auction house gave no price, try again.")
end

local function click(e)
  if not (e and ahOpen()) then return end
  if buy.state == "idle" then
    local first = missing(e)[1]
    if first then ask(first[1], first[2]) end
  elseif buy.state == "ready" and GetTime() - buy.at > 0.4 then -- the click that asked is not taken for the one that pays
    if GetMoney() < buy.total then
      say("not enough gold for " .. buy.n .. " " .. (ns.ItemName(buy.id) or "") .. ".")
      cancel()
    else
      buy.state = "sent"
      C_AuctionHouse.ConfirmCommoditiesPurchase(buy.id, buy.n)
      giveUp(buy, "no answer from the auction house: look in your mail before you buy it again.")
    end
  end
  redraw()
end

local events = CreateFrame("Frame")
for _, ev in ipairs({ "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED",
  "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "SPELL_DATA_LOAD_RESULT" }) do
  pcall(events.RegisterEvent, events, ev)
end
local waiting
events:SetScript("OnEvent", function(_, ev, unit, total)
  if ev == "SPELL_DATA_LOAD_RESULT" then
    -- 166 of them arrive together: one drawing for all
    if waiting or not (E and E:IsShown()) then return end
    waiting = true
    C_Timer.After(0.3, function() waiting = nil redraw() end)
    return
  elseif ev == "COMMODITY_PRICE_UPDATED" then
    if buy.state ~= "asked" and buy.state ~= "ready" then return end
    buy.state, buy.unit, buy.total, buy.at = "ready", unit, total, GetTime()
  elseif ev == "COMMODITY_PRICE_UNAVAILABLE" then
    if buy.state ~= "asked" and buy.state ~= "ready" then return end
    say("there are not " .. buy.n .. " " .. (ns.ItemName(buy.id) or "") .. " on the auction house now.")
    buy = { state = "idle" }
  elseif ev == "COMMODITY_PURCHASE_SUCCEEDED" then
    if buy.state ~= "sent" then return end
    noteBought(buy.id, buy.n)
    say("bought " .. buy.n .. " " .. (ns.ItemName(buy.id) or "") .. " for " .. ns.Money(buy.total) .. ", it is in your mail.")
    buy = { state = "idle" }
  elseif ev == "COMMODITY_PURCHASE_FAILED" then
    if buy.state ~= "sent" then return end
    say("the auction house refused the purchase, nothing was bought. Try again.")
    buy = { state = "idle" }
  elseif ev == "AUCTION_HOUSE_CLOSED" then
    if buy.state ~= "sent" then buy = { state = "idle" } end
  end
  redraw()
end)

-- the bags are watched with the tab closed too: what was bought, taken from the mail and spent is not waited for (the
-- owner, 28 Dec). Not in the first seconds after a loading screen, when the game still counts the bags as empty
local post, settled, reading = CreateFrame("Frame"), false, false
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do
  pcall(post.RegisterEvent, post, ev)
end
local function look()
  if not (settled and MuufoAHDB) then return end
  for id in pairs(mail()) do inMail(id) end
end
local mailOpen
post:SetScript("OnEvent", function(_, ev)
  if ev == "PLAYER_ENTERING_WORLD" then
    settled = false
    C_Timer.After(5, function() settled = true look() end)
  elseif ev == "BAG_UPDATE_DELAYED" then
    look()
  elseif ev == "MAIL_CLOSED" then
    mailOpen = false
  else
    mailOpen = true
    if reading then return end
    reading = true
    C_Timer.After(1, function()
      reading = false
      if mailOpen and settled then look() readMailbox() redraw() end
    end)
  end
end)

-- The tab ----------------------------------------------------------------------------------------------------

local function scroll(key, delta, total, visible)
  off[key] = math.max(0, math.min(off[key] - delta * 3, math.max(0, total - visible)))
  redraw()
end

local function pick(p, s)
  if s ~= spell then times = 1 end
  if p ~= piece then off.b = 0 end
  piece, spell = p, s
  cancel()
  redraw()
end

function ns.EnchantsBuild(win)
  local U = ns.UI
  E = CreateFrame("Frame", nil, win)
  E:SetPoint("TOPLEFT", 16, -68)
  E:SetPoint("BOTTOMRIGHT", -16, 16)
  E.a = U.pane(E, function(d) scroll("a", d, #view, E.a.visible or 1) end)
  E.a:SetPoint("TOPLEFT")
  E.a:SetPoint("BOTTOMLEFT")
  E.b = U.pane(E, function(d) scroll("b", d, E.b.total or 0, E.b.visible or 1) end)
  E.b:SetPoint("TOPLEFT", E.a, "TOPRIGHT", 12, 0)
  E.b:SetPoint("BOTTOMLEFT", E.a, "BOTTOMRIGHT", 12, 0)
  local d = U.box(E, 0.102, 0.11, 0.125)
  d:SetPoint("TOPLEFT", E.b, "TOPRIGHT", 12, 0)
  d:SetPoint("BOTTOMRIGHT")
  E.c = d
  for i = 1, U.MAX_ROWS do
    local a = U.row(E.a, i)
    a:SetScript("OnClick", function(self) if self.key then pick(self.key) end end)
    E.a.rows[i] = a
    local b = U.row(E.b, i)
    b:SetScript("OnClick", function(self) if self.e then pick(piece, self.e[1]) end end)
    b:SetScript("OnEnter", function(self)
      if not self.e then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(piece .. " - " .. self.e[2], 1, 1, 1)
      local text = effect(self.e[1])
      if text then GameTooltip:AddLine(text, 1, 0.82, 0, true) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    E.b.rows[i] = b
  end

  -- the chosen enchant: its name, what it does, its materials, where its formula is from
  d.icon = d:CreateTexture(nil, "ARTWORK")
  d.icon:SetSize(34, 34)
  d.icon:SetPoint("TOPLEFT", 12, -12)
  d.star = U.starButton(d, function()
    if not spell then return end
    local f = U.favs("enchants")
    f[spell] = (not f[spell]) or nil
    redraw()
  end)
  d.name = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -1)
  d.name:SetPoint("RIGHT", d.star, "LEFT", -8, 0)
  d.info = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
  d.info:SetPoint("RIGHT", -12, 0)
  d.text = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.text:SetPoint("TOPLEFT", 12, -54)
  d.text:SetPoint("RIGHT", -12, 0)
  for _, fs in ipairs({ d.name, d.info, d.text }) do fs:SetJustifyH("LEFT") fs:SetWordWrap(fs == d.text) end
  if d.text.SetMaxLines then d.text:SetMaxLines(3) end
  d.mat = U.matCard(d)
  d.src = U.lineCard(d, 4)

  -- for how many: - x1 +, then the button that buys
  d.less = U.flat(d, 24, "-")
  d.less:SetPoint("BOTTOMLEFT", 12, 12)
  d.times = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.times:SetPoint("LEFT", d.less, "RIGHT", 0, 0)
  d.times:SetWidth(34)
  d.times:SetJustifyH("CENTER")
  d.more = U.flat(d, 24, "+")
  d.more:SetPoint("LEFT", d.times, "RIGHT", 0, 0)
  local function step(by)
    times = math.max(1, math.min(20, times + by))
    cancel()
    redraw()
  end
  d.less:SetScript("OnClick", function() step(-1) end)
  d.more:SetScript("OnClick", function() step(1) end)
  d.buy = U.flat(d, 100, "")
  d.buy:SetPoint("LEFT", d.more, "RIGHT", 10, 0)
  d.buy:SetPoint("RIGHT", d, "RIGHT", -12, 0)
  d.buy.text:ClearAllPoints()
  d.buy.text:SetPoint("LEFT", 6, 0) d.buy.text:SetPoint("RIGHT", -6, 0)
  d.buy.text:SetWordWrap(false)
  d.buy:SetScript("OnClick", function() local _, e = chosen() click(e) end)
  d.buy:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Buy the missing materials", 1, 1, 1)
    GameTooltip:AddLine("One material at a time: the first click asks the auction house for the price, the second pays it. "
      .. "Right-click: leave it. What you buy comes by mail.", 0.75, 0.77, 0.8, true)
    GameTooltip:Show()
  end)
  d.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
  d.buy:SetScript("OnMouseUp", function(_, button) if button == "RightButton" and buy.state == "ready" then cancel() redraw() end end)
  E:SetScript("OnHide", function() cancel() end)
  E:Hide()
  return E
end

function ns.EnchantsLayout(w, h)
  if not E then return end
  local U = ns.UI
  E.a:SetWidth(PIECE_W)
  E.b:SetWidth(math.floor((w - 32 - PIECE_W - 24) * 0.45))
  local rows = math.max(1, math.min(U.MAX_ROWS, math.floor((h - 68 - 16 - 34) / U.ROW_H)))
  E.a.visible, E.b.visible = rows, rows
end

function ns.EnchantsSetQuery(text)
  query, off.a, off.b = text or "", 0, 0
  buildView()
  redraw()
end

function ns.EnchantsShown(on)
  if not E then return end
  E:SetShown(on)
  if on then askEffects() buildView() end
end

local function fill(b, icon, text, right, on)
  local U = ns.UI
  U.undoHeader(b)
  U.font(b.name) U.font(b.profit, true)
  b.icon:SetTexture(icon)
  b.name:SetText(text)
  b.profit:SetText(right)
  b.sel:SetShown(on)
  b.bar:SetShown(on)
  b:Show()
end

-- the button in words, and whether a click does anything
local function buyText(e)
  if buy.state == "asked" then return GREY .. "Asking for the price...|r" end
  if buy.state == "sent" then return GREY .. "Buying...|r" end
  if buy.state == "ready" then
    local known = ns.AH(buy.id)
    local dear = known and buy.unit > known * DEAR
    return WHITE .. "Pay " .. ns.Money(buy.total) .. " for " .. buy.n .. " " .. (ns.ItemName(buy.id) or "") .. "|r"
      .. (dear and (RED .. "  +" .. math.floor((buy.unit / known - 1) * 100 + 0.5) .. "%|r") or ""), true, "ready"
  end
  local list, vendor = missing(e)
  if #list == 0 then return GREY .. (vendor and "The rest is at a merchant" or "You have them all") .. "|r" end
  if not ahOpen() then return GREY .. "Open the auction house to buy|r" end
  return WHITE .. "Buy " .. list[1][2] .. " " .. (ns.ItemName(list[1][1]) or "") .. "|r"
    .. (#list > 1 and (GREY .. "  1 of " .. #list .. "|r") or ""), true
end

function ns.EnchantsRefresh()
  if not (E and E:IsShown()) then return end
  local U = ns.UI
  local font = U.font
  ns.EnchantsLayout(E:GetParent():GetWidth(), E:GetParent():GetHeight())
  local v, e = chosen()

  U.header(E.a, "Piece", "")
  off.a = math.max(0, math.min(off.a, math.max(0, #view - E.a.visible)))
  for i = 1, U.MAX_ROWS do
    local row, x = E.a.rows[i], i <= E.a.visible and view[off.a + i] or nil
    row.key = x and x.piece
    if x then fill(row, "Interface\\Icons\\" .. ICON[x.piece], WHITE .. x.piece .. "|r", GREY .. #x.items .. "|r", x == v)
    else row:Hide() end
  end
  font(E.a.empty)
  E.a.empty:SetWidth(PIECE_W - 20)
  E.a.empty:SetText(GREY .. "No enchant has that in its name, effect or materials.|r")
  E.a.empty:SetShown(#view == 0)

  U.header(E.b, "Enchant", "Materials")
  local fav = U.favs("enchants")
  local list = U.withFavorites(v and v.items or {}, function(x) return fav[x[1]] end, "All")
  E.b.total = #list
  off.b = math.max(0, math.min(off.b, math.max(0, #list - E.b.visible)))
  for i = 1, U.MAX_ROWS do
    local row, x = E.b.rows[i], i <= E.b.visible and list[off.b + i] or nil
    row.e = x and not x.header and x or nil
    if x and x.header then
      U.drawHeader(row, x)
    elseif x then
      -- the picture is its dearest material's: the enchants' own are all the same
      local top, topCost = x[5][1][1], -1
      for _, m in ipairs(x[5]) do
        local c = (ns.CostOf(m[1]) or 0) * m[2]
        if c > topCost then top, topCost = m[1], c end
      end
      local now = cost(x)
      fill(row, U.itemIcon(top), WHITE .. x[2] .. "|r", now and (WHITE .. ns.Money(now) .. "|r") or (GREY .. "?|r"), x == e)
    else
      row:Hide()
    end
  end
  E.b.empty:Hide()

  local d = E.c
  for _, child in ipairs({ d.icon, d.star, d.name, d.info, d.text, d.less, d.times, d.more, d.buy }) do child:SetShown(e ~= nil) end
  if not e then d.mat:Hide() d.src:Hide() return end
  d.icon:SetTexture("Interface\\Icons\\" .. ICON[piece])
  d.star:Set(fav[e[1]] and true or false)
  font(d.name, false, true) font(d.info, true) font(d.text) font(d.times)
  d.name:SetText(WHITE .. e[2] .. "|r")
  local now, usual = cost(e)
  d.info:SetText(GREY .. piece .. " · Enchanting " .. e[3] .. (usual and (" · usually " .. ns.Money(usual)) or "") .. "|r")
  d.text:SetText("|cffffd100" .. (effect(e[1]) or "...") .. "|r")
  d.times:SetText(WHITE .. "x" .. times .. "|r")
  local y = -54 - math.max(14, d.text:GetStringHeight() or 14) - 10

  local mats = {}
  for i, m in ipairs(e[5]) do mats[i] = { m[1], m[2] * times } end
  local tone, note = "blue", nil
  if now and usual and usual > 0 then
    local diff = math.floor((now - usual) / usual * 100 + 0.5)
    if diff <= -10 then tone, note = "green", { -diff .. "% below average", "green" }
    elseif diff >= 10 then tone, note = "red", { diff .. "% above average", "red" } end
  end
  local H = d:GetHeight()
  d.mat:ClearAllPoints()
  d.mat:SetPoint("TOPLEFT", 12, y) d.mat:SetPoint("TOPRIGHT", -12, y)
  local mh = d.mat:Put({
    mats = mats, rows = math.max(1, math.floor((H + y - 78 - 46) / 34)), tone = tone, pill = note,
    title = "Materials" .. (times > 1 and (" for " .. times) or ""),
    have = have, haveTitle = "Have", footTitle = "To buy",
    note = function(id)
      local n, bank = inMail(id), count(id, true) - count(id)
      return (n > 0 and (" · " .. n .. " in the mail") or "") .. (bank > 0 and (" · " .. bank .. " in the bank") or "")
    end,
  })
  -- the formula, when there is room for it
  y = y - mh - 10
  local lines, title = {}, "Formula"
  if e[4] == 0 then lines[1] = { "Trainer", "no formula to find" }
  elseif ns.RecipeFrom then lines, title = ns.RecipeFrom(e[4]) title = "Formula · " .. title end
  local room = math.floor((H + y - 46 - 38) / 22)
  if room >= 1 then
    while #lines > math.min(4, room) do lines[#lines] = nil end
    d.src:ClearAllPoints()
    d.src:SetPoint("TOPLEFT", 12, y) d.src:SetPoint("TOPRIGHT", -12, y)
    local p = e[4] ~= 0 and ns.AH(e[4])
    d.src:Put({ title = title, lines = lines, tone = "grey", pill = p and { "AH " .. ns.Money(p), "blue" } or nil })
  else
    d.src:Hide()
  end

  local text, on, ready = buyText(e)
  font(d.buy.text)
  d.buy.text:SetText(text)
  if ready then U.paint(d.buy, 0.13, 0.27, 0.16, 0.373, 0.816, 0.408)
  elseif on then U.paint(d.buy, 0.118, 0.165, 0.251, U.ACCENT[1], U.ACCENT[2], U.ACCENT[3])
  else U.paint(d.buy, 0.137, 0.145, 0.165, 0.231, 0.243, 0.271) end
end

redraw = function() if E and E:IsShown() then ns.EnchantsRefresh() end end

SLASH_MUUFOENCH1 = "/muuench"
SlashCmdList.MUUFOENCH = function() if ns.ToggleCrafts then ns.ToggleCrafts("enchants") end end
