-- Profit in Blizzard's own profession window: beside each recipe in the list, and a price block under
-- the reagents of the chosen recipe.
local _, ns = ...

local GREEN, RED, WHITE, GREY = "|cff1eff00", "|cffff4d4d", "|cffffffff", "|cff8a8a98"

local function profitText(r)
  if not r then return "" end
  local c = ns.Craft(r)
  if not c.profit then return "" end -- no price: the space stays empty
  return (c.profit >= 0 and GREEN or RED) .. ns.Money(c.profit, true) .. "|r"
end

local function setFont(fs, small)
  local o = ns.Opt()
  local path, size, flags = (small and GameFontHighlightSmall or GameFontHighlight):GetFont()
  fs:SetFont(o.font or path, (o.fontSize or size) - (small and 1 or 0), flags)
end

-- the block under the reagents ---------------------------------------------

local block
local function blockLines(r)
  local lines = {}
  if not r then return lines end
  local o = ns.Opt()
  local c = ns.Craft(r)
  if o.window.reagentPrices then
    for _, re in ipairs(r.r or {}) do
      local name = ((C_Item and C_Item.GetItemNameByID) or GetItemInfo)(re[1]) or ("item " .. re[1])
      local each = ns.CostOf(re[1])
      lines[#lines + 1] = { WHITE .. re[2] .. " × " .. name .. "|r", each and (WHITE .. ns.Money(each * re[2]) .. "|r") or (GREY .. "?|r") }
    end
  end
  if c.cost then lines[#lines + 1] = { WHITE .. "Cost|r", WHITE .. ns.Money(c.cost) .. "|r" } end
  if c.net then lines[#lines + 1] = { WHITE .. "Sells, after 5% cut|r", WHITE .. ns.Money(c.net) .. "|r" } end
  if c.profit then
    local col = c.profit >= 0 and GREEN or RED
    lines[#lines + 1] = { col .. "Profit|r", col .. ns.Money(c.profit, true) .. "|r" }
  end
  return lines
end

local function showBlock(parent, anchor, r)
  if not block then
    block = CreateFrame("Frame", nil, parent)
    block:SetSize(260, 10)
    block.rows = {}
  end
  block:SetParent(parent)
  block:ClearAllPoints()
  block:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
  local lines = blockLines(r)
  for i, l in ipairs(lines) do
    local row = block.rows[i]
    if not row then
      row = { L = block:CreateFontString(nil, "OVERLAY"), R = block:CreateFontString(nil, "OVERLAY") }
      row.L:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
      row.R:SetPoint("TOPRIGHT", 0, -(i - 1) * 16)
      block.rows[i] = row
    end
    setFont(row.L) setFont(row.R)
    row.L:SetText(l[1]) row.R:SetText(l[2])
    row.L:Show() row.R:Show()
  end
  for i = #lines + 1, #block.rows do block.rows[i].L:Hide() block.rows[i].R:Hide() end
  block:SetHeight(math.max(#lines * 16, 1))
  block:SetShown(#lines > 0)
end

-- the modern window (ProfessionsFrame) --------------------------------------

local function hookModern()
  local pf = _G.ProfessionsFrame
  local page = pf and pf.CraftingPage
  if not page or page.muufoHooked then return end
  page.muufoHooked = true

  local list = page.RecipeList and page.RecipeList.ScrollBox
  if list and ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
    ScrollUtil.AddInitializedFrameCallback(list, function(_, frame, node)
      local data = node and node.GetData and node:GetData()
      local info = data and data.recipeInfo
      if not frame.muufoProfit then
        frame.muufoProfit = frame:CreateFontString(nil, "OVERLAY")
        frame.muufoProfit:SetPoint("RIGHT", frame, "RIGHT", -6, 0)
      end
      setFont(frame.muufoProfit, true)
      local on = ns.Opt().window.listProfit and info and info.recipeID
      frame.muufoProfit:SetText(on and profitText(ns.RecipeByID(info.recipeID)) or "")
    end, ns, true)
  end

  local form = page.SchematicForm
  if form and form.Init then
    hooksecurefunc(form, "Init", function(self, recipeInfo)
      local r = recipeInfo and ns.RecipeByID(recipeInfo.recipeID)
      local anchor = self.Reagents or self
      if r then showBlock(self, anchor, r) elseif block then block:Hide() end
    end)
  end
end

-- the classic window (TradeSkillFrame) ---------------------------------------

local function classicRecipe(index)
  local name = GetTradeSkillInfo(index)
  if not name then return nil end
  local char = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
  local prof = GetTradeSkillLine()
  local list = MuufoAHDB.recipes[char] and MuufoAHDB.recipes[char][prof]
  return list and list[name]
end

local function hookClassic()
  if not _G.TradeSkillFrame or _G.TradeSkillFrame.muufoHooked then return end
  _G.TradeSkillFrame.muufoHooked = true
  if _G.TradeSkillFrame_Update then
    hooksecurefunc("TradeSkillFrame_Update", function()
      local offset = FauxScrollFrame_GetOffset and _G.TradeSkillListScrollFrame and FauxScrollFrame_GetOffset(_G.TradeSkillListScrollFrame) or 0
      for i = 1, (_G.TRADE_SKILLS_DISPLAYED or 0) do
        local button = _G["TradeSkillSkill" .. i]
        if button then
          if not button.muufoProfit then
            button.muufoProfit = button:CreateFontString(nil, "OVERLAY")
            button.muufoProfit:SetPoint("RIGHT", button, "RIGHT", -4, 0)
          end
          setFont(button.muufoProfit, true)
          local r = ns.Opt().window.listProfit and button:IsShown() and classicRecipe(i + offset)
          button.muufoProfit:SetText(r and profitText(r) or "")
        end
      end
    end)
  end
  if _G.TradeSkillFrame_SetSelection then
    hooksecurefunc("TradeSkillFrame_SetSelection", function(index)
      local anchor = _G.TradeSkillReagent8 or _G.TradeSkillReagent6 or _G.TradeSkillDetailScrollChildFrame
      local r = classicRecipe(index)
      if r and anchor then showBlock(_G.TradeSkillDetailScrollChildFrame or _G.TradeSkillFrame, anchor, r) elseif block then block:Hide() end
    end)
  end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("TRADE_SKILL_SHOW")
f:SetScript("OnEvent", function()
  pcall(hookModern)
  pcall(hookClassic)
end)
