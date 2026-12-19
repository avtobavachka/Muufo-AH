-- The recipes every character of this account knows, read when a profession window opens, and what
-- each one earns at the auction house after its cut.
local _, ns = ...

local byOutput, byReagent = {}, {}

local function me() return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?") end

local function reindex()
  wipe(byOutput) wipe(byReagent)
  for char, profs in pairs(MuufoAHDB.recipes) do
    for prof, list in pairs(profs) do
      for _, r in pairs(list) do
        r.char, r.prof = char, prof
        if r.out then
          byOutput[r.out] = byOutput[r.out] or {}
          table.insert(byOutput[r.out], r)
        end
        for _, re in ipairs(r.r or {}) do
          byReagent[re[1]] = byReagent[re[1]] or {}
          table.insert(byReagent[re[1]], r)
        end
      end
    end
  end
end
ns.Reindex = reindex

local function readModern()
  local T = C_TradeSkillUI
  if not (T and T.GetAllRecipeIDs and T.GetRecipeSchematic and T.GetBaseProfessionInfo) then return nil end
  local info = T.GetBaseProfessionInfo()
  local prof = info and info.professionName
  if type(prof) ~= "string" or prof == "" then return nil end
  local list = {}
  for _, recipeID in ipairs(T.GetAllRecipeIDs() or {}) do
    local ri = T.GetRecipeInfo and T.GetRecipeInfo(recipeID)
    if ri and ri.learned and not ri.isDummyRecipe then
      local sch = T.GetRecipeSchematic(recipeID, false)
      if sch and sch.outputItemID then
        local reagents = {}
        local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
        for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
          if (not basic or slot.reagentType == basic) and slot.reagents and slot.reagents[1] and slot.reagents[1].itemID then
            reagents[#reagents + 1] = { slot.reagents[1].itemID, slot.quantityRequired or 1 }
          end
        end
        list[recipeID] = { name = ri.name, out = sch.outputItemID, made = ((sch.quantityMin or 1) + (sch.quantityMax or sch.quantityMin or 1)) / 2, r = reagents, id = recipeID }
        -- a recipe on cooldown (a transmute): when it is ready again, as a time
        local left = T.GetRecipeCooldown and T.GetRecipeCooldown(recipeID)
        if type(left) == "number" and left > 0 then list[recipeID].cd = time() + left end
      end
    end
  end
  return prof, list
end

local function readClassic()
  if not (GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo) then return nil end
  local prof = GetTradeSkillLine()
  if type(prof) ~= "string" or prof == "" or prof == "UNKNOWN" then return nil end
  local list = {}
  for i = 1, GetNumTradeSkills() do
    local name, kind = GetTradeSkillInfo(i)
    if name and kind ~= "header" and kind ~= "subheader" then
      local link = GetTradeSkillItemLink(i)
      local out = link and tonumber(link:match("item:(%d+)"))
      local reagents = {}
      for n = 1, (GetTradeSkillNumReagents(i) or 0) do
        local _, _, count = GetTradeSkillReagentInfo(i, n)
        local rl = GetTradeSkillReagentItemLink(i, n)
        local id = rl and tonumber(rl:match("item:(%d+)"))
        if id then reagents[#reagents + 1] = { id, count or 1 } end
      end
      local lo, hi = GetTradeSkillNumMade(i)
      if out then
        list[name] = { name = name, out = out, made = ((lo or 1) + (hi or lo or 1)) / 2, r = reagents, index = i }
        local left = GetTradeSkillCooldown and GetTradeSkillCooldown(i)
        if type(left) == "number" and left > 0 then list[name].cd = time() + left end
      end
    end
  end
  return prof, list
end

local function linked()
  local T = C_TradeSkillUI
  local function yes(fn) if not fn then return false end local ok, v = pcall(fn) return ok and v and true or false end
  if T and (yes(T.IsTradeSkillLinked) or yes(T.IsTradeSkillGuild) or yes(T.IsNPCCrafting)) then return true end
  return yes(_G.IsTradeSkillLinked)
end

function ns.ReadOpenProfession()
  if linked() then return end
  local ok, prof, list = pcall(readModern)
  if not (ok and prof) then ok, prof, list = pcall(readClassic) end
  if not (ok and prof and list and next(list)) then return end
  local char = me()
  MuufoAHDB.profIcons = MuufoAHDB.profIcons or {}
  if GetProfessions and GetProfessionInfo then
    for _, idx in pairs({ GetProfessions() }) do
      local name, icon = GetProfessionInfo(idx)
      if name and icon then MuufoAHDB.profIcons[name] = icon end
    end
  end
  MuufoAHDB.recipes[char] = MuufoAHDB.recipes[char] or {}
  MuufoAHDB.recipes[char][prof] = list
  reindex()
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_UPDATE" }) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function() C_Timer.After(0.2, ns.ReadOpenProfession) end)

local oldReady = ns.OnReady
ns.OnReady = function() if oldReady then oldReady() end reindex() end

-- Profit -------------------------------------------------------------------

local function boundOnPickup(itemID)
  local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local bind = select(14, info(itemID))
  return bind == 1
end

-- { profit, net, cost, ahPrice, sellable } for one craft; cost is nil when a reagent has no known price
function ns.Craft(r)
  local cost = 0
  for _, re in ipairs(r.r or {}) do
    local c = ns.CostOf(re[1])
    if not c then cost = nil break end
    cost = cost + c * re[2]
  end
  local ah = ns.AH(r.out)
  local sellable = not boundOnPickup(r.out)
  local net = (ah and sellable) and ns.Net(ah) * (r.made or 1) or nil
  local profit = (net and cost) and (net - cost) or nil
  return { profit = profit, net = net, cost = cost, ah = ah, sellable = sellable }
end

-- the recipes that make an item, and those that use it, best profit first
local function byProfit(list)
  local out = {}
  for _, r in ipairs(list or {}) do out[#out + 1] = { r = r, c = ns.Craft(r) } end
  table.sort(out, function(a, b) return (a.c.profit or -math.huge) > (b.c.profit or -math.huge) end)
  return out
end
function ns.RecipesMaking(itemID) return byProfit(byOutput[itemID]) end
function ns.RecipesUsing(itemID) return byProfit(byReagent[itemID]) end

function ns.RecipeByID(recipeID)
  for _, profs in pairs(MuufoAHDB.recipes) do
    for _, list in pairs(profs) do
      local r = list[recipeID]
      if r then return r end
    end
  end
end

-- What one costs to make, every material at its cheaper price of the AH and a vendor (vials, thread), by the
-- cheapest recipe of the game (RecipeData.lua) or one your characters know: cost of one, the materials of one
-- craft ({ id, count }) and how many a craft makes. The cost is nil when no recipe makes it or a material has no
-- price; the materials of the game's first recipe still come back then, so you see what it takes. Tools such as
-- an anvil are no materials.
function ns.CraftCost(id)
  local cheapest, bestMats, bestMade
  for _, e in ipairs(ns.RecipesMaking(id)) do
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
  if not bestMats then
    local r = ns.ALL_RECIPES and ns.ALL_RECIPES[id] and ns.ALL_RECIPES[id][1]
    if r then
      bestMats, bestMade = {}, r[1]
      for k = 2, #r, 2 do bestMats[#bestMats + 1] = { r[k], r[k + 1] } end
    end
  end
  return cheapest and math.floor(cheapest + 0.5), bestMats, bestMade
end
