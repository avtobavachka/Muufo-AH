-- Muufo Moolah: the shared namespace, saved settings, prices and money text.
local ADDON, ns = ...
ns.name = "Muufo Moolah"
ns.AH_CUT = 0.05

ns.DEFAULTS = {
  font = nil,          -- nil: the tooltip's own font
  fontSize = 13,
  lines = { ah = true, history = true, disenchant = true, vendor = true, best = true },
  window = { cooldownAlert = true, favAlert = true, favAlertPct = 15 },
  money = "coins",     -- "coins" or "letters"
  gearArrows = true,   -- the slot arrows of the Equipment tab on the Character tab too (Trinkets.lua)
  boltGlow = true,     -- Lightning Bolt on the Cooldown Manager glows at five Maelstrom Weapon (BoltGlow.lua)
  maelstromIcon = true, -- a big Maelstrom Weapon icon at five stacks alone (BoltGlow.lua, /muumael places it)
  imbueIcon = true,    -- an icon when Windfury Weapon is gone from the main hand or about to (Imbue.lua, /muuimbue places it)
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

-- Kind of item ------------------------------------------------------------
-- What an item is, as words a search can match besides its name: its slot, class and kind, with the words players
-- use for them ("helmet" for the head, "arrows" for arrows). From the game's own item table, so it works for every
-- item at once, also one this session has not seen yet.

local SLOT_WORDS = {
  INVTYPE_HEAD = "helmet helm hat", INVTYPE_NECK = "necklace amulet", INVTYPE_SHOULDER = "shoulders pauldrons",
  INVTYPE_CLOAK = "cloak cape back", INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest robe",
  INVTYPE_BODY = "shirt", INVTYPE_TABARD = "tabard", INVTYPE_WRIST = "bracers wrist",
  INVTYPE_HAND = "gloves gauntlets hands", INVTYPE_WAIST = "belt waist", INVTYPE_LEGS = "pants leggings legs",
  INVTYPE_FEET = "boots feet", INVTYPE_FINGER = "ring", INVTYPE_TRINKET = "trinket",
  INVTYPE_SHIELD = "shield", INVTYPE_HOLDABLE = "off hand offhand", INVTYPE_2HWEAPON = "2h two-hand weapon",
  INVTYPE_WEAPON = "1h one-hand weapon", INVTYPE_WEAPONMAINHAND = "1h main hand weapon",
  INVTYPE_WEAPONOFFHAND = "off hand offhand weapon", INVTYPE_RANGED = "ranged weapon",
  INVTYPE_RANGEDRIGHT = "ranged weapon", INVTYPE_THROWN = "thrown ranged weapon", INVTYPE_RELIC = "relic",
  INVTYPE_AMMO = "ammo ammunition", INVTYPE_BAG = "bag", INVTYPE_QUIVER = "quiver",
}

local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local kinds = {}

-- " head helmet helm hat armor plate " for a plate helmet: lower case, a space before and after every word
function ns.Kind(id)
  local k = kinds[id]
  if k then return k end
  k = " "
  if instant then
    local _, itemType, subType, equipLoc = instant(id)
    local words = { itemType or "", subType or "", equipLoc and _G[equipLoc] or "", SLOT_WORDS[equipLoc] or "" }
    -- "Arrow" also as "arrows", "Two-Handed Swords" also as "2h swords"
    if subType and subType ~= "" then
      words[#words + 1] = subType .. "s"
      if subType:find("Two%-Handed") then words[#words + 1] = "2h" end
      if subType:find("One%-Handed") then words[#words + 1] = "1h" end
    end
    k = " " .. table.concat(words, " "):lower():gsub("[%(%),]", " "):gsub("%s+", " ") .. " "
  end
  kinds[id] = k
  return k
end

-- the slot and kind to show under an item's name: "Head · Plate", "Recipe · Blacksmithing"
function ns.KindLabel(id)
  if not instant then return "" end
  local _, itemType, subType, equipLoc = instant(id)
  local slot = equipLoc and equipLoc ~= "" and _G[equipLoc] or nil
  if slot and subType and subType ~= "" and subType ~= "Miscellaneous" then return slot .. " · " .. subType end
  if slot then return slot end
  if itemType and subType and subType ~= "" and subType ~= itemType then return itemType .. " · " .. subType end
  return itemType or ""
end

-- does a search (lower case, three letters or more) name this kind of item: a word of it starts with the search
function ns.KindMatch(id, q)
  if not q or #q < 3 then return false end
  return ns.Kind(id):find(" " .. q, 1, true) ~= nil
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

-- the market price now: the average of the cheapest 15% of the units on the auction house (tools/fetch_prices.py),
-- the same kind of price the average is made of, so "below/above average" weighs like against like; nil when the
-- file has none (a single cheap listing does not make the market cheap)
function ns.Market(itemID)
  local p = itemID and MuufoAH_PriceData and MuufoAH_PriceData.p and MuufoAH_PriceData.p[itemID]
  return p and p[4] or nil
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
  -- the file's extremes are of the hourly market price (tools/history.py); the cheapest listing now is a price of
  -- those days too, so the lowest and highest take it in and AH now never lies below the lowest
  local low, high = h[2], h[3]
  local now = ns.AH(itemID)
  if now then
    if not low or now < low then low = now end
    if not high or now > high then high = now end
  end
  return h[1], low, high, ns.WhenText(h[4]), ns.WhenText(h[5])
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

-- "Avg 14 days" once 14 days of snapshots are there, until then how much there is: "Avg 3 days", "Avg 1 day", "Avg 9 h"
function ns.HistoryLabel()
  local d = MuufoAH_PriceData
  local span = d and d.hs and d.t and (d.t - d.hs) or 0
  if span >= 13.5 * 86400 then return "Avg 14 days" end
  if span >= 86400 then
    local days = math.floor(span / 86400 + 0.5)
    return "Avg " .. days .. (days == 1 and " day" or " days")
  end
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

-- /muuopt the options, /muucraft Best crafts, /muuj the Journal, /muucd the cooldown card (/muuah opens any: /muuah, /muuah crafts,
-- /muuah journal)
SLASH_MUUFOOPT1 = "/muuopt"
SlashCmdList.MUUFOOPT = function() if ns.OpenOptions then ns.OpenOptions() end end
SLASH_MUUFOCRAFT1 = "/muucraft"
SlashCmdList.MUUFOCRAFT = function() if ns.ToggleCrafts then ns.ToggleCrafts("crafts") end end
SLASH_MUUFOCD1 = "/muucd"
SlashCmdList.MUUFOCD = function() if ns.CooldownTest then ns.CooldownTest() end end
SLASH_MUUFOJOURNAL1 = "/muuj"
SlashCmdList.MUUFOJOURNAL = function() if ns.ToggleCrafts then ns.ToggleCrafts("journal") end end
SLASH_MUUFOAH1 = "/muuah"
SlashCmdList.MUUFOAH = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "crafts" or msg == "craft" then
    if ns.ToggleCrafts then ns.ToggleCrafts("crafts") end
  elseif msg == "journal" then
    if ns.ToggleCrafts then ns.ToggleCrafts("journal") end
  elseif ns.TogglePrices then
    ns.TogglePrices()
  end
end

-- /muuperf: which addons stall the game, by the game's own addon profiler (C_AddOnProfiler): for each loaded
-- addon how many frames it held longer than 50 ms and the longest it held one (peak), worst first. The game counts
-- from its start, a /reload does not clear it (seen 19 Dec: the same numbers after one), so /muuperf reset marks
-- now and /muuperf then counts only the stalls since; the peak cannot be split and stays the game's own.
local perfMark -- [addon] = its count of frames over 50 ms at /muuperf reset
SLASH_MUUFOPERF1 = "/muuperf"
SlashCmdList.MUUFOPERF = function(msg)
  local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
  local A = C_AddOns
  if not (P and P.GetAddOnMetric and M and A and A.GetNumAddOns) then
    print("|cff5b95ecMuufo Moolah|r this game has no addon profiler")
    return
  end
  local rows = {}
  for i = 1, A.GetNumAddOns() do
    local name = A.GetAddOnInfo(i)
    if name and A.IsAddOnLoaded(i) then
      local ok, peak = pcall(P.GetAddOnMetric, name, M.PeakTime)
      local ok2, slow = pcall(P.GetAddOnMetric, name, M.CountTimeOver50Ms)
      local ok3, avg = pcall(P.GetAddOnMetric, name, M.RecentAverageTime)
      if ok and type(peak) == "number" then
        rows[#rows + 1] = { name, peak, ok2 and type(slow) == "number" and slow or 0, ok3 and avg or 0 }
      end
    end
  end
  if (msg or ""):lower():match("reset") then
    perfMark = {}
    for _, r in ipairs(rows) do perfMark[r[1]] = r[3] end
    print("|cff5b95ecMuufo Moolah|r stalls counted from now: /muuperf later shows only those")
    return
  end
  if perfMark then
    for _, r in ipairs(rows) do r[3] = math.max(0, r[3] - (perfMark[r[1]] or 0)) end
  end
  table.sort(rows, function(a, b)
    if a[3] ~= b[3] then return a[3] > b[3] end
    return a[2] > b[2]
  end)
  print("|cff5b95ecMuufo Moolah|r addons by stalls " .. (perfMark and "since /muuperf reset" or "since the game started")
    .. " (frames over 50 ms · peak ms · recent average ms):")
  for i = 1, math.min(10, #rows) do
    local r = rows[i]
    print(string.format("  %d. %s  %d · %.0f · %.2f", i, r[1], r[3] or 0, r[2], r[4] or 0))
  end
end

-- The owner's graphics, set once (19 Dec 2026): frames capped at 240 (a 244 Hz screen) and 60 in the background;
-- in raids the heavy looks low (shadows, SSAO, detail, grass, depth and compute effects, water) and every
-- spell of the others shown. The game keeps CVars itself; this runs again only if MuufoAHDB.gfxSet is cleared.
local gfx = CreateFrame("Frame")
gfx:RegisterEvent("PLAYER_ENTERING_WORLD")
gfx:SetScript("OnEvent", function(self)
  self:UnregisterAllEvents()
  if not MuufoAHDB or MuufoAHDB.gfxSet or not SetCVar then return end
  local set = {
    maxFPS = 240, useMaxFPS = 1, maxFPSBk = 60, useMaxFPSBk = 1,
    raidGraphicsShadowQuality = 1, raidGraphicsSSAO = 0, raidGraphicsEnvironmentDetail = 1,
    raidGraphicsGroundClutter = 0, raidGraphicsDepthEffects = 0, raidGraphicsComputeEffects = 0,
    raidGraphicsLiquidDetail = 0,
  }
  for k, v in pairs(set) do pcall(SetCVar, k, v) end
  -- spell density "Everything": 5 on the six-step scale, the top of the three-step one where 5 is refused
  pcall(SetCVar, "raidGraphicsSpellDensity", 5)
  if GetCVar("raidGraphicsSpellDensity") ~= "5" then pcall(SetCVar, "raidGraphicsSpellDensity", 2) end
  MuufoAHDB.gfxSet = time()
  print("|cff5b95ecMuufo Moolah|r graphics set: frames " .. (GetCVar("maxFPS") or "?") .. ", raid shadows "
    .. (GetCVar("raidGraphicsShadowQuality") or "?") .. ", raid SSAO " .. (GetCVar("raidGraphicsSSAO") or "?")
    .. ", raid spell density " .. (GetCVar("raidGraphicsSpellDensity") or "?"))
end)

-- Faster auto loot, as Leatrix Plus does it (the owner, 19 Dec 2026: its only part he used): when the loot window is
-- ready and auto loot is on (or its key held, as the game's own setting means), every slot is taken at once, last
-- first, instead of the game's one by one; at most once in 0.3 s, Leatrix's own setting that he kept.
local LOOT_DELAY = 0.3
local lootedAt = 0
local fastLoot = CreateFrame("Frame")
fastLoot:RegisterEvent("LOOT_READY")
fastLoot:SetScript("OnEvent", function()
  if GetTime() - lootedAt < LOOT_DELAY then return end
  lootedAt = GetTime()
  if GetCVarBool("autoLootDefault") == IsModifiedClick("AUTOLOOTTOGGLE") then return end
  for i = GetNumLootItems(), 1, -1 do LootSlot(i) end
  lootedAt = GetTime()
end)
