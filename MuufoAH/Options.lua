-- The options panel: Options -> AddOns -> Muufo Moolah, or /muuopt.
local _, ns = ...

local panel = CreateFrame("Frame")
panel.name = ns.name
panel:Hide() -- shown by the settings or by /muuopt; it is built the first time it shows
local category

local function title(parent, text, x, y)
  local fs = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetTextColor(0.68, 0.70, 0.73)
  fs:SetText(text)
  return fs
end

local function check(parent, text, x, y, get, set)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", x, y)
  cb:SetSize(24, 24)
  local label = cb.Text or cb.text or cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  label:ClearAllPoints()
  label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
  label:SetFontObject(GameFontHighlight)
  label:SetTextColor(0.89, 0.9, 0.92)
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
  sub:SetText("/muuah  ·  /muucraft  ·  /muuopt")

  local L, R = 16, 300
  -- left column
  title(panel, "Font", L, -70)
  -- a drop-down where every font's name is written in that font
  local function edge(f, r, g, b)
    if f.SetBackdrop then
      f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
      f:SetBackdropColor(r, g, b, 1)
      f:SetBackdropBorderColor(0.35, 0.28, 0.12, 1)
    end
  end
  local fontBtn = CreateFrame("Button", nil, panel, "BackdropTemplate")
  fontBtn:SetSize(240, 24)
  fontBtn:SetPoint("TOPLEFT", L, -90)
  edge(fontBtn, 0.1, 0.1, 0.11)
  fontBtn.text = fontBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  fontBtn.text:SetPoint("LEFT", 8, 0)
  fontBtn.text:SetPoint("RIGHT", -22, 0)
  fontBtn.text:SetJustifyH("LEFT")
  fontBtn.text:SetWordWrap(false)
  fontBtn.arrow = fontBtn:CreateTexture(nil, "OVERLAY")
  fontBtn.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
  fontBtn.arrow:SetRotation(-math.pi / 2)
  fontBtn.arrow:SetSize(14, 14)
  fontBtn.arrow:SetPoint("RIGHT", -6, 0)
  fontBtn:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  fontBtn:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)

  local ROWS_SHOWN = 12
  local drop = CreateFrame("Frame", nil, fontBtn, "BackdropTemplate")
  drop:SetPoint("TOPLEFT", fontBtn, "BOTTOMLEFT", 0, -2)
  drop:SetSize(240, ROWS_SHOWN * 22 + 6)
  drop:SetFrameStrata("FULLSCREEN_DIALOG")
  edge(drop, 0.07, 0.07, 0.08)
  drop:Hide()
  drop.offset = 0
  drop.rows = {}
  for i = 1, ROWS_SHOWN do
    local r = CreateFrame("Button", nil, drop)
    r:SetHeight(22)
    r:SetPoint("TOPLEFT", 3, -3 - (i - 1) * 22)
    r:SetPoint("TOPRIGHT", -3, -3 - (i - 1) * 22)
    r:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(0.165, 0.137, 0.086, 1)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.text:SetPoint("LEFT", 6, 0)
    r.text:SetPoint("RIGHT", -6, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
      o().font = self.path
      drop:Hide()
      refreshAll()
    end)
    drop.rows[i] = r
  end
  local function fill()
    local list = ns.Fonts()
    drop.offset = math.max(0, math.min(drop.offset, #list - ROWS_SHOWN))
    local _, size, flags = GameFontHighlight:GetFont()
    for i, r in ipairs(drop.rows) do
      local f = list[drop.offset + i]
      if f then
        r.path = f.path
        local ok = pcall(r.text.SetFont, r.text, f.path or (GameTooltipText:GetFont()), 14, flags)
        if not ok then r.text:SetFontObject(GameFontHighlight) end
        r.text:SetText(f.name)
        r.sel:SetShown(f.path == o().font)
        r:Show()
      else
        r:Hide()
      end
    end
  end
  drop:EnableMouseWheel(true)
  drop:SetScript("OnMouseWheel", function(_, delta) drop.offset = drop.offset - delta * 3 fill() end)
  fontBtn:SetScript("OnClick", function()
    if drop:IsShown() then drop:Hide() return end
    local list = ns.Fonts()
    drop.offset = 0
    for i, f in ipairs(list) do if f.path == o().font then drop.offset = math.max(0, i - 4) end end
    fill()
    drop:Show()
  end)
  panel:HookScript("OnHide", function() drop:Hide() end)
  fontBtn.refresh = function()
    local name, path = "Tooltip default", nil
    for _, f in ipairs(ns.Fonts()) do if f.path == o().font then name, path = f.name, f.path end end
    local _, _, flags = GameFontHighlight:GetFont()
    if not pcall(fontBtn.text.SetFont, fontBtn.text, path or (GameTooltipText:GetFont()), 14, flags) then fontBtn.text:SetFontObject(GameFontHighlight) end
    fontBtn.text:SetText(name)
  end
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
    { "AH price", "ah" }, { "Price history", "history" }, { "Disenchant value", "disenchant" },
    { "Vendor price", "vendor" }, { "Best choice", "best" },
  }
  for i, r in ipairs(rows) do
    controls[#controls + 1] = check(panel, r[1], L, -196 - (i - 1) * 24,
      function() return o().lines[r[2]] end, function(v) o().lines[r[2]] = v end)
  end

  controls[#controls + 1] = check(panel, "Slot arrows on the Character tab", L, -324,
    function() return o().gearArrows end, function(v) o().gearArrows = v if ns.GearArrows then ns.GearArrows() end end)
  if select(2, UnitClass("player")) == "SHAMAN" then
    controls[#controls + 1] = check(panel, "Lightning Bolt glows at 5 Maelstrom", L, -348,
      function() return o().boltGlow end, function(v) o().boltGlow = v if ns.BoltGlow then ns.BoltGlow() end end)
    controls[#controls + 1] = check(panel, "Big icon at 5 Maelstrom (/muumael moves it)", L, -372,
      function() return o().maelstromIcon end, function(v) o().maelstromIcon = v if ns.BoltGlow then ns.BoltGlow() end end)
    controls[#controls + 1] = check(panel, "Windfury Weapon runs out (/muuimbue moves it)", L, -396,
      function() return o().imbueIcon end, function(v) o().imbueIcon = v if ns.Imbue then ns.Imbue() end end)
  end

  -- right column
  title(panel, "Profession window", R, -70)
  controls[#controls + 1] = check(panel, "Alert when a cooldown is ready", R, -86,
    function() return o().window.cooldownAlert end, function(v) o().window.cooldownAlert = v end)
  controls[#controls + 1] = check(panel, "Alert when a favorite is below average", R, -110,
    function() return o().window.favAlert end, function(v) o().window.favAlert = v end)

  -- how far below its average a favorite has to be: 5% to 50%
  local pct = CreateFrame("Slider", nil, panel, "BackdropTemplate")
  pct:SetOrientation("HORIZONTAL")
  pct:SetSize(140, 16)
  pct:SetPoint("TOPLEFT", R + 70, -140)
  pct:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  if pct.SetBackdrop then
    pct:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
      tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
  end
  pct:SetMinMaxValues(5, 50)
  pct:SetValueStep(5)
  if pct.SetObeyStepOnDrag then pct:SetObeyStepOnDrag(true) end
  local pctLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  pctLabel:SetPoint("RIGHT", pct, "LEFT", -6, 0)
  pctLabel:SetText("At least")
  local pctValue = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  pctValue:SetPoint("LEFT", pct, "RIGHT", 8, 0)
  pct.refresh = function()
    local v = o().window.favAlertPct or 15
    pct:SetValue(v)
    pctValue:SetText(v .. "% below")
  end
  pct:SetScript("OnValueChanged", function(_, v)
    v = math.floor(v / 5 + 0.5) * 5
    if v ~= o().window.favAlertPct then o().window.favAlertPct = v pctValue:SetText(v .. "% below") end
  end)
  controls[#controls + 1] = pct

  title(panel, "Money", R, -218)
  local coins = check(panel, "Coins", R, -234, function() return o().money == "coins" end,
    function() o().money = "coins" refreshAll() end)
  local letters = check(panel, "Letters: 1g 24s", R, -258, function() return o().money == "letters" end,
    function() o().money = "letters" refreshAll() end)
  controls[#controls + 1] = coins
  controls[#controls + 1] = letters

  title(panel, "Price data", R, -294)
  local dataText = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  dataText:SetPoint("TOPLEFT", R, -312)
  dataText:SetJustifyH("LEFT")
  dataText.refresh = function()
    local d = MuufoAH_PriceData
    local n = 0
    if d and d.p then for _ in pairs(d.p) do n = n + 1 end end
    if not d then
      dataText:SetText("|cffff4d4dNo prices yet.|r Run StartMe.bat in the addon folder,\nthen /reload.")
    else
      dataText:SetText(("House: %s\nLast update: %s\nItems priced: %d"):format(d.house or "?", ns.AgeText() or "?", n))
    end
  end
  controls[#controls + 1] = dataText

  local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  reset:SetSize(140, 22)
  reset:SetPoint("TOPLEFT", L, -430)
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

-- /muuopt and the gear open the options in a window of our own: the game's settings panel refuses to be
-- opened by an addon in this client (ADDON_ACTION_BLOCKED). Options -> AddOns -> Muufo Moolah still works.
local optWin
function ns.OpenOptions()
  if InCombatLockdown() then
    print("|cffd9a63aMuufo Moolah|r: the options open after combat.")
    return
  end
  if not optWin then
    optWin = CreateFrame("Frame", "MuufoAHOptions", UIParent, "BackdropTemplate")
    optWin:SetSize(620, 470)
    optWin:SetPoint("CENTER")
    optWin:SetFrameStrata("HIGH")
    optWin:SetClampedToScreen(true)
    optWin:SetMovable(true)
    optWin:EnableMouse(true)
    optWin:RegisterForDrag("LeftButton")
    optWin:SetScript("OnDragStart", optWin.StartMoving)
    optWin:SetScript("OnDragStop", optWin.StopMovingOrSizing)
    if optWin.SetBackdrop then
      optWin:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
      optWin:SetBackdropColor(0.082, 0.086, 0.102, 1)
      optWin:SetBackdropBorderColor(0.165, 0.176, 0.2, 1)
    end
    tinsert(UISpecialFrames, "MuufoAHOptions")
    local close = CreateFrame("Button", nil, optWin)
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -10, -10)
    local t = close:CreateTexture(nil, "ARTWORK")
    t:SetAllPoints()
    t:SetTexture("Interface\\Buttons\\UI-StopButton")
    t:SetDesaturated(true)
    t:SetVertexColor(0.75, 0.77, 0.8)
    close:SetScript("OnClick", function() optWin:Hide() end)
    optWin:SetScript("OnHide", function() panel:Hide() end)
  end
  panel:SetParent(optWin)
  panel:ClearAllPoints()
  panel:SetAllPoints(optWin)
  -- built here too: a panel already shown gets no OnShow, and the window would stay empty
  if not panel.built then build() panel.built = true end
  panel:Show()
  refreshAll()
  optWin:Show()
end
