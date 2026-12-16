-- The lines Muufo AH adds under an item's tooltip.
local _, ns = ...

local GREEN, YELLOW, RED, GREY, WHITE = "|cff1eff00", "|cffffd100", "|cffff4d4d", "|cff8a8a98", "|cffffffff"
local R = "|r"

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

local function noteLeft(tip, text)
  tip:AddLine(GREY .. text .. R)
  styleLast(tip, true)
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
  local ah, _, listings = ns.AH(id)
  local de, deParts = ns.Disenchant(id)
  local vendor = ns.VendorSell(id)
  local making = dedupe(ns.RecipesMaking(id))
  local using = dedupe(ns.RecipesUsing(id))
  local compact = inProfessionWindow(tip) and #making > 0 and not shift

  -- which of the three pays most: the auction after its cut, disenchanting or the vendor
  local best, bestLabel = nil, nil
  local options = { { ah and ns.Net(ah), "Sell on AH", "ah" }, { de, "Disenchant", "de" }, { vendor, "Vendor", "vendor" } }
  local known = 0
  for _, c in ipairs(options) do
    if c[1] then
      known = known + 1
      if not best or c[1] > best[1] then best = c end
    end
  end
  if known < 2 then best = nil end
  local function label(text, key) return ((best and best[3] == key) and GREEN or YELLOW) .. text .. R end

  local first = true
  local function sep() if first then tip:AddLine(" ") first = false end end

  if not compact then
    if o.lines.ah and ah then
      sep()
      line(tip, label("AH", "ah"), WHITE .. ns.Money(ah) .. R)
      if o.lines.listings and listings then
        local age = ns.AgeText()
        note(tip, listings .. (listings == 1 and " listing" or " listings") .. (age and (" · " .. age) or ""))
      end
    end
    if o.lines.disenchant and de then
      sep()
      line(tip, label("Disenchant", "de"), WHITE .. ns.Money(de) .. R)
      if deParts and (shift or not o.shift.deBreakdown) then note(tip, deParts) end
    end
    if o.lines.vendor and vendor then
      sep()
      line(tip, label("Vendor", "vendor"), WHITE .. ns.Money(vendor) .. R)
    end
    if o.lines.best and best then
      line(tip, GREEN .. "Best" .. R, GREEN .. best[2] .. R)
    end
  end

  -- an item one of your characters can make: what the craft earns
  local m = making[1]
  if m then
    local c = m.c
    if c.sellable and c.net then
      local full = shift or not o.shift.recipeFull
      if full then
        sep()
        note(tip, "after 5% cut: " .. ns.Money(c.net))
        for _, re in ipairs(m.r.r or {}) do
          local name = ((C_Item and C_Item.GetItemNameByID) or GetItemInfo)(re[1]) or ("item " .. re[1])
          local each = ns.CostOf(re[1])
          line(tip, WHITE .. name .. " ×" .. re[2] .. R, each and (WHITE .. ns.Money(each * re[2]) .. R) or (GREY .. "?" .. R))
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

  -- a material: what it fetches when crafted into something, after the cut
  if o.lines.crafts and #using > 0 and not compact then
    local shown = 0
    for _, e in ipairs(using) do
      if e.c.net and shown < 3 then
        if shown == 0 then sep() noteLeft(tip, "Craft, after 5% cut:") end
        local col = (e.c.profit == nil) and WHITE or (e.c.profit >= 0 and GREEN or RED)
        line(tip, col .. (e.r.name or "?") .. R, col .. ns.Money(e.c.net) .. R)
        shown = shown + 1
      end
    end
  end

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
