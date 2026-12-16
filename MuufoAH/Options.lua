-- The options panel: Options -> AddOns -> Muufo AH, or /muuah.
local _, ns = ...

local panel = CreateFrame("Frame")
panel.name = ns.name
local category

local function title(parent, text, x, y)
  local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetText(text)
  return fs
end

local function check(parent, text, x, y, get, set)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", x, y)
  cb:SetSize(24, 24)
  local label = cb.Text or cb.text or cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:ClearAllPoints()
  label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  label:SetText(text)
  cb.refresh = function() cb:SetChecked(get()) end
  cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
  return cb
end

local controls = {}
local preview

local function refreshAll()
  for _, c in ipairs(controls) do c.refresh() end
  if preview then
    local o = ns.Opt()
    local path, size, flags = GameTooltipText:GetFont()
    preview:SetFont(o.font or path, o.fontSize or size, flags)
    preview:SetText("Preview:  |cff1eff00AH|r  " .. ns.Money(12450))
  end
end

local function build()
  local o = function() return ns.Opt() end
  local logo = panel:CreateTexture(nil, "ARTWORK")
  logo:SetTexture("Interface\\AddOns\\MuufoAH\\Media\\Logo")
  logo:SetSize(40, 40)
  logo:SetPoint("TOPLEFT", 16, -14)
  local head = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  head:SetPoint("LEFT", logo, "RIGHT", 10, 6)
  head:SetText(ns.name)
  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
  sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  sub:SetText("/muuah")

  local L, R = 16, 300
  -- left column
  title(panel, "Font", L, -70)
  local fontBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  fontBtn:SetSize(200, 22)
  fontBtn:SetPoint("TOPLEFT", L, -90)
  fontBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  fontBtn.refresh = function()
    local name = "Tooltip default"
    for _, f in ipairs(ns.Fonts()) do if f.path == o().font then name = f.name end end
    fontBtn:SetText(name .. "  (click to change)")
  end
  fontBtn:SetScript("OnClick", function(_, button)
    local list = ns.Fonts()
    local at = 1
    for i, f in ipairs(list) do if f.path == o().font then at = i end end
    at = at + (button == "RightButton" and -1 or 1)
    if at > #list then at = 1 elseif at < 1 then at = #list end
    o().font = list[at].path
    refreshAll()
  end)
  controls[#controls + 1] = fontBtn

  local size = CreateFrame("Slider", nil, panel, "BackdropTemplate")
  size:SetOrientation("HORIZONTAL")
  size:SetSize(160, 16)
  size:SetPoint("TOPLEFT", L + 40, -124)
  size:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  if size.SetBackdrop then
    size:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
      tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
  end
  size:SetMinMaxValues(9, 20)
  size:SetValueStep(1)
  if size.SetObeyStepOnDrag then size:SetObeyStepOnDrag(true) end
  local sizeLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  sizeLabel:SetPoint("RIGHT", size, "LEFT", -6, 0)
  sizeLabel:SetText("Size")
  local sizeValue = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  sizeValue:SetPoint("LEFT", size, "RIGHT", 8, 0)
  size.refresh = function() size:SetValue(o().fontSize) sizeValue:SetText(o().fontSize) end
  size:SetScript("OnValueChanged", function(_, v)
    v = math.floor(v + 0.5)
    if v ~= o().fontSize then o().fontSize = v refreshAll() end
  end)
  controls[#controls + 1] = size

  preview = panel:CreateFontString(nil, "ARTWORK")
  preview:SetPoint("TOPLEFT", L, -150)

  title(panel, "Tooltip lines", L, -180)
  local rows = {
    { "AH price", "ah" }, { "Listings and age", "listings" }, { "Disenchant value", "disenchant" },
    { "Vendor price", "vendor" }, { "Best choice", "best" }, { "Crafts from this material", "crafts" },
  }
  for i, r in ipairs(rows) do
    controls[#controls + 1] = check(panel, r[1], L, -196 - (i - 1) * 24,
      function() return o().lines[r[2]] end, function(v) o().lines[r[2]] = v end)
  end

  -- right column
  title(panel, "Only with Shift", R, -70)
  controls[#controls + 1] = check(panel, "Disenchant breakdown", R, -86,
    function() return o().shift.deBreakdown end, function(v) o().shift.deBreakdown = v end)
  controls[#controls + 1] = check(panel, "Full price on recipes", R, -110,
    function() return o().shift.recipeFull end, function(v) o().shift.recipeFull = v end)

  title(panel, "Profession window", R, -146)
  controls[#controls + 1] = check(panel, "Profit in the recipe list", R, -162,
    function() return o().window.listProfit end, function(v) o().window.listProfit = v end)
  controls[#controls + 1] = check(panel, "Prices under the reagents", R, -186,
    function() return o().window.reagentPrices end, function(v) o().window.reagentPrices = v end)

  title(panel, "Money", R, -222)
  local coins = check(panel, "Coins", R, -238, function() return o().money == "coins" end,
    function() o().money = "coins" refreshAll() end)
  local letters = check(panel, "Letters: 1g 24s", R, -262, function() return o().money == "letters" end,
    function() o().money = "letters" refreshAll() end)
  controls[#controls + 1] = coins
  controls[#controls + 1] = letters

  title(panel, "Price data", R, -298)
  local dataText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  dataText:SetPoint("TOPLEFT", R, -316)
  dataText:SetJustifyH("LEFT")
  dataText.refresh = function()
    local d = MuufoAH_PriceData
    local n = 0
    if d and d.p then for _ in pairs(d.p) do n = n + 1 end end
    if not d then
      dataText:SetText("|cffff4d4dNo prices yet.|r Run Setup.bat in the addon folder,\nthen /reload.")
    else
      dataText:SetText(("House: %s\nLast update: %s\nItems priced: %d"):format(d.house or "?", ns.AgeText() or "?", n))
    end
  end
  controls[#controls + 1] = dataText

  local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  reset:SetSize(140, 22)
  reset:SetPoint("TOPLEFT", L, -360)
  reset:SetText("Reset to defaults")
  reset:SetScript("OnClick", function()
    MuufoAHDB.options = {}
    for k, v in pairs(ns.DEFAULTS) do
      if type(v) == "table" then MuufoAHDB.options[k] = CopyTable(v) else MuufoAHDB.options[k] = v end
    end
    refreshAll()
  end)
end

panel:SetScript("OnShow", function(self)
  if not self.built then build() self.built = true end
  refreshAll()
end)

local oldReady = ns.OnReady
ns.OnReady = function()
  if oldReady then oldReady() end
  if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, ns.name)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
end

function ns.OpenOptions()
  if Settings and Settings.OpenToCategory and category then
    Settings.OpenToCategory(category:GetID())
  elseif InterfaceOptionsFrame_OpenToCategory then
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
  end
end
