-- The Muufo Moolah button on the minimap: left click opens the Prices tab, right click the options.
local _, ns = ...

local ICON = "Interface\\AddOns\\MuufoAH\\Media\\Logo"

local function onClick(_, button)
  if button == "RightButton" then ns.OpenOptions() else ns.TogglePrices() end
end
local function onTooltip(tip)
  tip:AddLine("Muufo Moolah")
  tip:AddLine("|cffffffffClick:|r Prices", 0.6, 0.6, 0.65)
  tip:AddLine("|cffffffffRight-click:|r options", 0.6, 0.6, 0.65)
end

-- with LibDataBroker and LibDBIcon (shipped inside many addons) the button behaves like every other one,
-- and minimap button collectors pick it up
local function viaLibrary()
  local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
  local DBI = LibStub and LibStub("LibDBIcon-1.0", true)
  if not (LDB and DBI) then return false end
  local obj = LDB:NewDataObject("MuufoAH", { type = "launcher", text = "Muufo Moolah", icon = ICON, OnClick = onClick, OnTooltipShow = onTooltip })
  MuufoAHDB.minimap = MuufoAHDB.minimap or {}
  DBI:Register("MuufoAH", obj, MuufoAHDB.minimap)
  return true
end

-- otherwise a plain button that can be dragged around the minimap's edge
local function plain()
  MuufoAHDB.minimapAngle = MuufoAHDB.minimapAngle or 200
  local b = CreateFrame("Button", "MuufoAHMinimapButton", Minimap)
  b:SetSize(28, 28)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetSize(22, 22)
  icon:SetPoint("CENTER")
  icon:SetTexture(ICON)
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local function place()
    local a = math.rad(MuufoAHDB.minimapAngle)
    local r = (Minimap:GetWidth() / 2) + 6
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
  end
  place()
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnClick", onClick)
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local s = Minimap:GetEffectiveScale()
      MuufoAHDB.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
      place()
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    onTooltip(GameTooltip)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local oldReady = ns.OnReady
ns.OnReady = function()
  if oldReady then oldReady() end
  C_Timer.After(1, function() if not viaLibrary() then plain() end end)
end
