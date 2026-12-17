-- Muufo AH: the shared namespace, saved settings, prices and money text.
local ADDON, ns = ...
ns.name = "Muufo AH"
ns.AH_CUT = 0.05

ns.DEFAULTS = {
  font = nil,          -- nil: the tooltip's own font
  fontSize = 13,
  lines = { ah = true, history = true, disenchant = true, vendor = true, best = true },
  window = { listProfit = true, reagentPrices = true },
  money = "coins",     -- "coins" or "letters"
}

local function fill(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      fill(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

-- This client keeps some item and merchant calls only under C_Item / C_MerchantFrame: one name for each.
ns.ItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local function merchantItem(i) -- price, quantity, numAvailable, extendedCost
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local m = C_MerchantFrame.GetItemInfo(i)
    if m then return m.price, m.stackCount, m.numAvailable, m.hasExtendedCost end
    return nil
  end
  if GetMerchantItemInfo then
    local _, _, price, quantity, numAvailable, _, _, extendedCost = GetMerchantItemInfo(i)
    return price, quantity, numAvailable, extendedCost
  end
end

function ns.DB() return MuufoAHDB end
function ns.Opt() return MuufoAHDB.options end

-- Prices ------------------------------------------------------------------

-- { unitPrice, quantity, listings } for an item, or nil when it is not on the auction house.
-- The newest of: the downloaded file, the last full scan from the auction window, a search made there.
function ns.AH(itemID)
  if not itemID then return nil end
  local d = MuufoAH_PriceData
  local fileT = d and d.t or 0
  if ns.LivePrice then
    local u, q, n, isLive = ns.LivePrice(itemID, fileT)
    if isLive then return u, q, n end
  end
  local p = d and d.p and d.p[itemID]
  if p then return p[1], p[2], p[3] end
end

-- the time of the price ns.AH gives: the file's, or the scan's when the scan is newer
function ns.PriceTime(itemID)
  local d = MuufoAH_PriceData
  local t = d and d.t or nil
  local L = MuufoAHDB and MuufoAHDB.live
  if L then
    local s = L.items[itemID]
    if s and s.t > (t or 0) then t = s.t end
    if L.fullT and L.fullT > (t or 0) then t = L.fullT end
  end
  return t
end

-- An item's price over the last 14 days from the downloaded file: usual (its market price, recent days weighing
-- more), lowest, highest, and when it sells highest and when it is cheapest, as text in server time
-- ("Wed · 18-21h", "Wed", "18-21h") or nil when the market has no such habit (tools/history.py).
function ns.History(itemID)
  local d = MuufoAH_PriceData
  local h = itemID and d and d.h and d.h[itemID]
  if not h then return nil end
  return h[1], h[2], h[3], ns.WhenText(h[4]), ns.WhenText(h[5])
end

local DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

-- the realm's clock against UTC, in whole hours, read from the game (so summer time needs nothing)
function ns.ServerOffset()
  if not (GetGameTime and GetServerTime) then return 0 end
  local sh, sm = GetGameTime()
  local u = date("!*t", GetServerTime())
  local diff = (sh * 60 + sm) - (u.hour * 60 + u.min)
  if diff > 720 then diff = diff - 1440 elseif diff < -720 then diff = diff + 1440 end
  return math.floor(diff / 60 + 0.5)
end

-- day * 100 + hour + 1 in UTC (0 = none of it) as text in server time
function ns.WhenText(v)
  if not v or v <= 0 then return nil end
  local day, hour = math.floor(v / 100), v % 100 - 1
  if hour < 0 then return day > 0 and DAYS[day] or nil end
  local at = hour + ns.ServerOffset()
  local h = at % 24
  local span = h .. "-" .. ((h + 3) % 24) .. "h"
  if day == 0 then return span end
  return DAYS[(day - 1 + math.floor(at / 24)) % 7 + 1] .. " · " .. span
end

-- "14 days avg" once 14 days of snapshots are there, until then how much there is: "Avg 3 days", "Avg 9 h"
function ns.HistoryLabel()
  local d = MuufoAH_PriceData
  local span = d and d.hs and d.t and (d.t - d.hs) or 0
  if span >= 13.5 * 86400 then return "14 days avg" end
  if span >= 86400 then return "Avg " .. math.floor(span / 86400 + 0.5) .. " days" end
  return "Avg " .. math.max(1, math.floor(span / 3600 + 0.5)) .. " h"
end

function ns.Net(price) return price and math.floor(price * (1 - ns.AH_CUT) + 0.5) or nil end

function ns.DataAge(itemID)
  local t = itemID and ns.PriceTime(itemID) or (MuufoAH_PriceData and MuufoAH_PriceData.t)
  -- for the prices as a whole, a full scan at the auction house counts when it is newer than the file
  local L = not itemID and MuufoAHDB and MuufoAHDB.live
  if L and L.fullT and L.fullT > (t or 0) then t = L.fullT end
  if not t then return nil end
  return time() - t
end

function ns.AgeText(itemID)
  local age = ns.DataAge(itemID)
  if not age then return nil end
  if age < 60 then return "just now" end
  local m = math.floor(age / 60)
  if m < 60 then return m .. " min ago" end
  local h = math.floor(m / 60)
  if h < 48 then return h .. " h ago" end
  return math.floor(h / 24) .. " days ago"
end

-- What a merchant sells an item for: what you paid at a merchant you visited, else the built-in list
-- (VendorPrices.lua); nil for items no merchant sells.
function ns.VendorBuy(itemID)
  if not itemID then return nil end
  return MuufoAHDB.vendorBuy[itemID] or (ns.VENDOR_BUY and ns.VENDOR_BUY[itemID]) or nil
end

-- The cheapest known way to get one of an item: the merchant's price or the auction's.
function ns.CostOf(itemID)
  local v = ns.VendorBuy(itemID)
  local a = ns.AH(itemID)
  if v and a then return math.min(v, a) end
  return v or a
end

function ns.VendorSell(itemID)
  local sell = select(11, ns.ItemInfo(itemID))
  -- before the game has loaded the item, the list from the Battle.net API (ItemNames.lua) knows it
  if not sell and ns.ITEM_SELL then sell = ns.ITEM_SELL[itemID] end
  if sell and sell > 0 then return sell end
end

-- Money -------------------------------------------------------------------

local GOLD, SILVER = 10000, 100

function ns.Money(copper, signed)
  if not copper then return "" end
  local sign = ""
  if copper < 0 then sign = "-" copper = -copper elseif signed then sign = "+" end
  copper = math.floor(copper + 0.5)
  -- above one gold the copper changes nothing you decide: drop it
  if copper >= GOLD then copper = math.floor(copper / SILVER + 0.5) * SILVER end
  local g, sv, c = math.floor(copper / GOLD), math.floor((copper % GOLD) / SILVER), copper % SILVER
  local coins = ns.Opt().money == "coins"
  local function part(n, letter, icon)
    if coins then return n .. "|TInterface\\MoneyFrame\\" .. icon .. ":0:0:2:0|t" end
    return n .. letter
  end
  local parts = {}
  if g > 0 then parts[#parts + 1] = part(g, "g", "UI-GoldIcon") end
  if sv > 0 then parts[#parts + 1] = part(sv, "s", "UI-SilverIcon") end
  if c > 0 or #parts == 0 then parts[#parts + 1] = part(c, "c", "UI-CopperIcon") end
  return sign .. table.concat(parts, " ")
end

-- Fonts -------------------------------------------------------------------

-- The fonts to choose from: the game's own and every font another addon shared through LibSharedMedia.
function ns.Fonts()
  local list = { { name = "Tooltip default", path = nil } }
  local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
  if LSM then
    for _, name in ipairs(LSM:List("font")) do list[#list + 1] = { name = name, path = LSM:Fetch("font", name) } end
  else
    list[#list + 1] = { name = "Friz Quadrata", path = "Fonts\\FRIZQT__.TTF" }
    list[#list + 1] = { name = "Arial Narrow", path = "Fonts\\ARIALN.TTF" }
    list[#list + 1] = { name = "Morpheus", path = "Fonts\\MORPHEUS.TTF" }
    list[#list + 1] = { name = "Skurri", path = "Fonts\\SKURRI.TTF" }
  end
  return list
end

-- Start -------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("MERCHANT_SHOW")
f:SetScript("OnEvent", function(_, event, arg)
  if event == "ADDON_LOADED" and arg == ADDON then
    MuufoAHDB = MuufoAHDB or {}
    MuufoAHDB.options = MuufoAHDB.options or {}
    fill(MuufoAHDB.options, ns.DEFAULTS)
    MuufoAHDB.recipes = MuufoAHDB.recipes or {}      -- [character] = { [profession] = { [recipeID] = recipe } }
    MuufoAHDB.vendorBuy = MuufoAHDB.vendorBuy or {}  -- [itemID] = copper for one
    if ns.OnReady then ns.OnReady() end
  elseif event == "MERCHANT_SHOW" then
    -- remember what merchants sell reagents for, so a recipe's cost uses the cheaper source
    for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
      local link = GetMerchantItemLink(i)
      local id = link and tonumber(link:match("item:(%d+)"))
      local price, quantity, numAvailable, extendedCost = merchantItem(i)
      if id and price and price > 0 and not extendedCost and (numAvailable or -1) == -1 then
        MuufoAHDB.vendorBuy[id] = math.floor(price / math.max(quantity or 1, 1) + 0.5)
      end
    end
  end
end)

-- /muuopt the options, /muucraft Best crafts (/muuah still works for both: /muuah, /muuah crafts)
SLASH_MUUFOOPT1 = "/muuopt"
SlashCmdList.MUUFOOPT = function() if ns.OpenOptions then ns.OpenOptions() end end
SLASH_MUUFOCRAFT1 = "/muucraft"
SlashCmdList.MUUFOCRAFT = function() if ns.ToggleCrafts then ns.ToggleCrafts("crafts") end end
SLASH_MUUFOAH1 = "/muuah"
SlashCmdList.MUUFOAH = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "crafts" or msg == "craft" then
    if ns.ToggleCrafts then ns.ToggleCrafts("crafts") end
  elseif ns.TogglePrices then
    ns.TogglePrices()
  end
end
