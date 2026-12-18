-- The lines Muufo Moolah adds under an item's tooltip.
local _, ns = ...

-- the colours of the Muufo Moolah window
local GREEN, RED, GREY, WHITE, BLUE = "|cff5fd068", "|cffef6b5f", "|cff8b9099", "|cffe4e6ea", "|cff5b95ec"
-- each way to sell in its own colour: disenchanting purple as enchanting, the vendor gold as coins
local PURPLE, GOLD = "|cffb48cf2", "|cffe2b53a"
-- the ids shown with Shift
local ORANGE = "|cffff9f40"
-- the addon's logo before its name
local LOGO = "|TInterface\\AddOns\\MuufoAH\\Media\\Logo:14:14:0:0|t "
local R = "|r"
-- the game's fonts have no arrow glyphs: the arrow textures, tinted
local DOWN = "|TInterface\\Buttons\\Arrow-Down-Up:11:11:0:-2:32:32:0:32:0:32:95:208:104|t "
local UP = "|TInterface\\Buttons\\Arrow-Up-Up:11:11:0:2:32:32:0:32:0:32:239:107:95|t "
-- a thin rule after the label, as on the window's cards
local RULE = "  |TInterface\\Buttons\\WHITE8x8:1:110:0:4:8:8:0:8:0:8:59:62:69|t"

local touched = {} -- [fontString] = true for the lines whose font we changed

local function fontFor(small)
  local o = ns.Opt()
  local base = small and GameTooltipTextSmall or GameTooltipText
  local path, size, flags = base:GetFont()
  return o.font or path, (o.fontSize or size) - (small and 2 or 0), flags
end

local function styleLast(tip, small)
  local n = tip:NumLines()
  local name = tip:GetName()
  if not name then return end
  local path, size, flags = fontFor(small)
  for _, side in ipairs({ "Left", "Right" }) do
    local fs = _G[name .. "Text" .. side .. n]
    if fs then
      fs:SetFont(path, size, flags)
      touched[fs] = true
    end
  end
end

local function line(tip, left, right, small)
  tip:AddDoubleLine(left or " ", right or " ")
  styleLast(tip, small)
end

local function note(tip, text) -- a small grey line, right-aligned
  tip:AddDoubleLine(" ", GREY .. text .. R)
  styleLast(tip, true)
end

-- how many are in the stack the mouse is over (a bag slot, a bank slot), or 1
local function stackCount(tip)
  local owner = tip.GetOwner and tip:GetOwner()
  if not owner then return 1 end
  if owner.GetBagID and owner.GetID and C_Container and C_Container.GetContainerItemInfo then
    local ok, info = pcall(C_Container.GetContainerItemInfo, owner:GetBagID(), owner:GetID())
    if ok and info and info.stackCount then return info.stackCount end
  end
  if type(owner.count) == "number" then return owner.count end
  local name = owner.GetName and owner:GetName()
  local fs = owner.Count or (name and _G[name .. "Count"])
  local n = fs and fs.GetText and tonumber(fs:GetText() or "")
  return n or 1
end

local function inProfessionWindow(tip)
  local owner = tip.GetOwner and tip:GetOwner()
  local pf, tf = _G.ProfessionsFrame, _G.TradeSkillFrame
  while owner do
    if owner == pf or owner == tf then return true end
    owner = owner.GetParent and owner:GetParent()
  end
  return false
end

local function itemIDOf(tip, data)
  if data and data.id and type(data.id) == "number" then return data.id end
  local _, link = tip:GetItem()
  return link and tonumber(link:match("item:(%d+)"))
end

local function dedupe(list)
  local seen, out = {}, {}
  for _, e in ipairs(list) do
    local k = e.r.out or e.r.name
    if not seen[k] then seen[k] = true out[#out + 1] = e end
  end
  return out
end

local function add(tip, data)
  if not MuufoAHDB or tip.muufoDone then return end
  local id = itemIDOf(tip, data)
  if not id then return end
  tip.muufoDone = true
  local o = ns.Opt()
  local shift = IsShiftKeyDown()
  local ah = ns.AH(id)
  local de, deParts = ns.Disenchant(id)
  local vendor = ns.VendorSell(id)
  local making = dedupe(ns.RecipesMaking(id))
  local compact = inProfessionWindow(tip) and #making > 0 and not shift

  -- which of the three pays most: the auction after its cut, disenchanting (its materials sold on the auction,
  -- after the same cut) or the vendor
  local best, bestLabel = nil, nil
  local options = { { ah and ns.Net(ah), "Sell on AH", "ah" }, { de and ns.Net(de), "Disenchant", "de" }, { vendor, "Vendor", "vendor" } }
  local known = 0
  for _, c in ipairs(options) do
    if c[1] then
      known = known + 1
      if not best or c[1] > best[1] then best = c end
    end
  end
  if known < 2 then best = nil end
  -- the best of the three gets a green BEST after its name
  local function label(text, key, color)
    local tag = (o.lines.best and best and best[3] == key) and ("  " .. GREEN .. "BEST" .. R) or ""
    return color .. text .. R .. tag
  end

  local count = shift and stackCount(tip) or 1 -- the whole stack's worth shows with Shift

  local first = true
  -- before the first line: a gap, then the logo and MUUFO MOOLAH small in capitals with a rule
  local function sep()
    if not first then return end
    first = false
    tip:AddLine(" ")
    tip:AddLine(LOGO .. WHITE .. "MUUFO MOOLAH" .. R .. RULE)
    styleLast(tip, true)
  end

  if not compact then
    if o.lines.ah and ah then
      sep()
      line(tip, label("AH", "ah", BLUE), WHITE .. ns.Money(ah) .. R)
      if count > 1 then line(tip, GREY .. "All " .. count .. R, WHITE .. ns.Money(ah * count) .. R) end
      if shift then
        local age = ns.AgeText(id)
        if age then note(tip, age) end
      end
    end
    local usual, low, high, sellTime, buyTime = ns.History(id)
    if o.lines.history and usual then
      -- the usual price and the rest of the week show with Shift; without it only the note below, when it matters
      if shift then
        sep()
        line(tip, GREY .. ns.HistoryLabel() .. R, WHITE .. ns.Money(usual) .. R)
        line(tip, GREEN .. "  lowest" .. R, GREY .. ns.Money(low) .. R, true)
        line(tip, RED .. "  highest" .. R, GREY .. ns.Money(high) .. R, true)
        if sellTime then line(tip, GREY .. "  best time to sell" .. R, GREY .. sellTime .. R, true) end
        if buyTime then line(tip, GREY .. "  best time to buy" .. R, GREY .. buyTime .. R, true) end
      end
      -- the market price now against the usual one, when it is at least 10% away
      local market = ns.Market(id)
      if market and usual > 0 then
        local diff = math.floor((market - usual) / usual * 100 + 0.5)
        if diff <= -10 then
          note(tip, DOWN .. GREEN .. (-diff) .. "% below average" .. R)
        elseif diff >= 10 then
          note(tip, UP .. RED .. diff .. "% above average" .. R)
        end
      end
    end
    if o.lines.disenchant and de then
      sep()
      line(tip, label("Disenchant", "de", PURPLE), WHITE .. ns.Money(de) .. R)
      if deParts and shift then
        for _, part in ipairs(deParts) do
          tip:AddDoubleLine(GREY .. "  " .. part[1] .. R, GREY .. math.floor(part[2] + 0.5) .. "%" .. R)
          styleLast(tip, true)
        end
      end
    end
    if o.lines.vendor and vendor then
      sep()
      line(tip, label("Vendor", "vendor", GOLD), WHITE .. ns.Money(vendor) .. R)
      if count > 1 then line(tip, GREY .. "All " .. count .. R, WHITE .. ns.Money(vendor * count) .. R) end
    end
  end

  -- an item one of your characters can make: what the craft earns
  local m = making[1]
  if m then
    local c = m.c
    if c.sellable and c.net then
      if shift then
        sep()
        note(tip, "after 5% cut: " .. ns.Money(c.net))
        for _, re in ipairs(m.r.r or {}) do
          local name = ((C_Item and C_Item.GetItemNameByID) or GetItemInfo)(re[1]) or ("item " .. re[1])
          local each = ns.CostOf(re[1])
          line(tip, WHITE .. re[2] .. "  " .. name .. R, each and (WHITE .. ns.Money(each * re[2]) .. R) or (GREY .. "?" .. R))
        end
      end
      if c.profit then
        sep()
        line(tip, (c.profit >= 0 and GREEN or RED) .. "Profit" .. R, (c.profit >= 0 and GREEN or RED) .. ns.Money(c.profit, true) .. R)
      end
    elseif c.cost then
      sep()
      line(tip, WHITE .. "Cost to make" .. R, WHITE .. ns.Money(c.cost) .. R)
    end
  end

  -- with Shift: where it drops in the dungeons and raids (the Journal), then the item's id and its icon's id
  if shift then
    sep()
    local from = ns.ItemSources and ns.ItemSources(id)
    if from then
      line(tip, GREY .. "Drops from" .. R, " ", true)
      for i, f in ipairs(from) do
        if i > 3 then
          line(tip, GREY .. "  and " .. (#from - 3) .. " more in the Journal" .. R, " ", true)
          break
        end
        line(tip, WHITE .. "  " .. f[1] .. R .. GREY .. "  " .. f[2] .. R, " ", true)
      end
    end
    line(tip, ORANGE .. "Item ID" .. R, WHITE .. id .. R, true)
    local icon = ((C_Item and C_Item.GetItemIconByID) or GetItemIcon)(id)
    if icon then line(tip, ORANGE .. "Icon ID" .. R, WHITE .. icon .. R, true) end
  end

  tip:Show()
end

-- a spell's tooltip, with Shift: its id and its icon's id
local function spellIDs(tip, data)
  if not IsShiftKeyDown() or not data or type(data.id) ~= "number" then return end
  if issecretvalue and issecretvalue(data.id) then return end
  line(tip, ORANGE .. "Spell ID" .. R, WHITE .. data.id .. R, true)
  local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(data.id)
  if icon and not (issecretvalue and issecretvalue(icon)) then line(tip, ORANGE .. "Icon ID" .. R, WHITE .. icon .. R, true) end
  tip:Show()
end

local function cleared(tip)
  tip.muufoDone = nil
  for fs in pairs(touched) do
    if fs:GetParent() == tip then fs:SetFontObject(GameTooltipText) touched[fs] = nil end
  end
end

local hooked = {}
local function hookTip(tip)
  if not tip or hooked[tip] then return end
  hooked[tip] = true
  tip:HookScript("OnTooltipCleared", cleared)
  if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall) then
    pcall(tip.HookScript, tip, "OnTooltipSetItem", function(t) add(t) end)
  end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
    if tip == GameTooltip or tip == ItemRefTooltip then add(tip, data) end
  end)
  if Enum.TooltipDataType.Spell then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, function(tip, data)
      if tip == GameTooltip then spellIDs(tip, data) end
    end)
  end
end
hookTip(GameTooltip)
hookTip(ItemRefTooltip)

-- Shift pressed or let go while a tooltip is open: draw it again
local f = CreateFrame("Frame")
f:RegisterEvent("MODIFIER_STATE_CHANGED")
f:SetScript("OnEvent", function(_, _, key)
  if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
  if not GameTooltip:IsShown() then return end
  local owner = GameTooltip:GetOwner()
  local onEnter = owner and owner.GetScript and owner:GetScript("OnEnter")
  if onEnter then pcall(onEnter, owner) end
end)
