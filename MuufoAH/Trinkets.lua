-- Trinkets (the owner, 21 Dec 2026): the two worn trinkets as buttons. Left click uses one (in a fight too), the
-- mouse over one shows the trinkets in the bags under it and a click there puts that one on (right click on the
-- worn one opens the list as well). The game refuses a change in a fight: then it waits and is made when the fight
-- ends, the waiting one shown small in the corner. With EllesmereUI the pair is an element of its Unlock Mode, moved
-- and anchored (to the player frame or anything else) with its own tools; without it, Alt+drag moves it.

local _, ns = ...

local SLOTS = { 13, 14 }

-- the names Bindings.xml's keys show in the game's Key Bindings window
BINDING_HEADER_MUUFO = "Muufo Moolah"
_G["BINDING_NAME_CLICK MuufoTrinketButton1:LeftButton"] = "Use the first trinket"
_G["BINDING_NAME_CLICK MuufoTrinketButton2:LeftButton"] = "Use the second trinket"
local GAP, MENU_BTN = 0, 32 -- no space between the two (the owner, 21 Dec)
local SIZE_MIN, SIZE_MAX = 20, 64

local win, buttons, menu = nil, {}, nil
local waiting = {} -- [slot] = item link, to put on when the fight ends

local function db()
  MuufoAHDB = MuufoAHDB or {}
  MuufoAHDB.trinkets = MuufoAHDB.trinkets or {}
  return MuufoAHDB.trinkets
end

-- the buttons' size: Ctrl+wheel over them, out of a fight (the owner, 21 Dec)
local function size() return db().size or 36 end

local function inFight() return InCombatLockdown() or UnitAffectingCombat("player") end

local function itemInfo(link)
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  return f(link)
end

-- the trinkets in the bags: { bag, slot, link, icon }
local function bagTrinkets()
  local out = {}
  for bag = 0, NUM_BAG_SLOTS or 4 do
    for s = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, s)
      if info and info.hyperlink then
        local equipLoc = select(9, itemInfo(info.hyperlink))
        if equipLoc == "INVTYPE_TRINKET" then
          out[#out + 1] = { bag = bag, slot = s, link = info.hyperlink, icon = info.iconFileID }
        end
      end
    end
  end
  return out
end

local draw

local function equip(link, slot)
  if inFight() then
    waiting[slot] = link
    draw()
    return
  end
  waiting[slot] = nil
  local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName
  f(link, slot)
end

---------------------------------------------------------------- the list of trinkets in the bags

local hideAt

local function hideMenu() if menu then menu:Hide() end end

local function menuButton(i)
  local b = CreateFrame("Button", nil, menu)
  b:SetSize(MENU_BTN, MENU_BTN)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints()
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.15)
  b:SetScript("OnClick", function(self)
    if self.link and menu.slot then equip(self.link, menu.slot) end
    hideMenu()
  end)
  b:SetScript("OnEnter", function(self)
    hideAt = nil
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetBagItem(self.bag, self.slot)
    GameTooltip:AddLine("|cff8b9099Click: put it on" .. (inFight() and " when the fight ends" or "") .. "|r")
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() hideAt = GetTime() + 0.4 end)
  menu.buttons[i] = b
  return b
end

local function showMenu(owner)
  if not menu then
    menu = ns.UI.box(UIParent, 0.086, 0.102, 0.133, 0.227, 0.255, 0.322)
    menu:SetFrameStrata("DIALOG")
    menu.buttons = {}
    menu.empty = menu:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    menu.empty:SetPoint("CENTER")
    ns.UI.font(menu.empty, true)
    menu.empty:SetText("|cff8b9099No trinket in the bags|r")
    menu:EnableMouse(true)
    menu:SetScript("OnEnter", function() hideAt = nil end)
    menu:SetScript("OnLeave", function() hideAt = GetTime() + 0.4 end)
    -- it goes a moment after the mouse has left both the trinket and the list
    menu:SetScript("OnUpdate", function(self)
      if hideAt and GetTime() >= hideAt then
        hideAt = nil
        if not (self:IsMouseOver() or (self.owner and self.owner:IsMouseOver())) then self:Hide() end
      end
    end)
  end
  local list = bagTrinkets()
  for i, t in ipairs(list) do
    local b = menu.buttons[i] or menuButton(i)
    b.link, b.bag, b.slot = t.link, t.bag, t.slot
    b.icon:SetTexture(t.icon)
    local start, dur = C_Container.GetContainerItemCooldown(t.bag, t.slot)
    if start and dur and dur > 1.5 then b.cd:SetCooldown(start, dur) else b.cd:Clear() end
    b:ClearAllPoints()
    b:SetPoint("BOTTOMLEFT", 4 + (i - 1) * (MENU_BTN + 3), 4)
    b:Show()
  end
  for i = #list + 1, #menu.buttons do menu.buttons[i]:Hide() end
  menu.empty:SetShown(#list == 0)
  menu:SetSize(#list > 0 and (8 + #list * (MENU_BTN + 3) - 3) or 160, MENU_BTN + 8)
  menu.slot, menu.owner = owner.slot, owner
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", -4, -4) -- under the trinket (the owner, 21 Dec)
  hideAt = nil
  menu:Show()
end

---------------------------------------------------------------- the two worn trinkets

-- the cooldown's numbers in EllesmereUI's font, as its cooldown manager draws them (the owner, 21 Dec)
local function cooldownFont(cd)
  local E = _G.EllesmereUI
  if not (E and E.GetFontPath and E.ApplyIconTextFont) then return end
  local fs = cd.GetCountdownFontString and cd:GetCountdownFontString()
  if not fs then
    for _, r in ipairs({ cd:GetRegions() }) do
      if r.GetObjectType and r:GetObjectType() == "FontString" then fs = r end
    end
  end
  if fs then pcall(E.ApplyIconTextFont, fs, E.GetFontPath("cdm"), math.max(10, math.floor(size() * 0.36)), "cdm") end
end

local function resize(n)
  if InCombatLockdown() then return end
  n = math.max(SIZE_MIN, math.min(SIZE_MAX, n))
  db().size = n
  win:SetSize(2 * n + GAP, n)
  for i, b in ipairs(buttons) do
    b:SetSize(n, n)
    b:ClearAllPoints()
    b:SetPoint("LEFT", (i - 1) * (n + GAP), 0)
    b.next:SetSize(math.floor(n * 0.45), math.floor(n * 0.45))
    cooldownFont(b.cd)
  end
  -- EllesmereUI keeps what is anchored to it in place
  local E = _G.EllesmereUI
  if E and E.NotifyElementResized then pcall(E.NotifyElementResized, "MuufoTrinkets") end
end

local function makeButton(i)
  local slot = SLOTS[i]
  local b = CreateFrame("Button", "MuufoTrinketButton" .. i, win, "SecureActionButtonTemplate")
  b.slot = slot
  b:SetSize(size(), size())
  b:SetPoint("LEFT", (i - 1) * (size() + GAP), 0)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type1", "macro")
  b:SetAttribute("macrotext1", "/use " .. slot)
  b.edge = b:CreateTexture(nil, "BACKGROUND")
  b.edge:SetAllPoints()
  b.edge:SetColorTexture(0, 0, 0, 1)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1) b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetPoint("TOPLEFT", 1, -1) b.cd:SetPoint("BOTTOMRIGHT", -1, 1)
  cooldownFont(b.cd)
  -- the one waiting for the fight to end, small in the corner
  b.next = b:CreateTexture(nil, "OVERLAY")
  b.next:SetSize(math.floor(size() * 0.45), math.floor(size() * 0.45))
  b.next:SetPoint("TOPRIGHT", 4, 4)
  b.next:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.15)
  b:HookScript("OnClick", function(self, button, down)
    if button == "RightButton" and not down then
      if menu and menu:IsShown() and menu.owner == self then hideMenu() else showMenu(self) end
    end
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetInventoryItem("player", self.slot)
    GameTooltip:AddLine("|cff8b9099Left click: use · the list below: change · Ctrl+wheel: size|r")
    if waiting[self.slot] then GameTooltip:AddLine("|cffffd24aAfter the fight: |r" .. waiting[self.slot]) end
    GameTooltip:Show()
    showMenu(self)
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() hideAt = GetTime() + 0.4 end)
  b:EnableMouseWheel(true)
  b:SetScript("OnMouseWheel", function(_, delta)
    if IsControlKeyDown() then resize(size() + delta * 2) end
  end)
  buttons[i] = b
  return b
end

draw = function()
  if not win then return end
  -- EllesmereUI's fonts are all set up by the time the world shows
  if event == "PLAYER_ENTERING_WORLD" then for _, b in ipairs(buttons) do cooldownFont(b.cd) end end
  for _, b in ipairs(buttons) do
    local tex = GetInventoryItemTexture("player", b.slot)
    b.icon:SetTexture(tex or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket")
    b.icon:SetDesaturated(tex == nil)
    local start, dur, on = GetInventoryItemCooldown("player", b.slot)
    if start and dur and dur > 1.5 and on ~= 0 then b.cd:SetCooldown(start, dur) else b.cd:Clear() end
    local w = waiting[b.slot]
    if w then
      b.next:SetTexture(select(10, itemInfo(w)) or "Interface\\Icons\\INV_Misc_QuestionMark")
      b.next:Show()
    else
      b.next:Hide()
    end
  end
end

---------------------------------------------------------------- where it stands

local DEFAULT = { point = "CENTER", relPoint = "CENTER", x = 0, y = -200 }
local placeLater = false

local function place()
  if not win then return end
  -- EllesmereUI's fonts are all set up by the time the world shows
  if event == "PLAYER_ENTERING_WORLD" then for _, b in ipairs(buttons) do cooldownFont(b.cd) end end
  if InCombatLockdown() then placeLater = true return end
  local p = db().pos or DEFAULT
  win:ClearAllPoints()
  win:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
end

-- an element of EllesmereUI's Unlock Mode: moved, and anchored to its player frame or another, with its tools
local function registerEllesmere()
  local E = _G.EllesmereUI
  if not (E and E.RegisterUnlockElements and E.MakeUnlockElement) then return false end
  E:RegisterUnlockElements({
    E.MakeUnlockElement({
      key = "MuufoTrinkets",
      label = "Trinkets",
      group = "Muufo Moolah",
      order = 900,
      noResize = true,
      isHidden = function() return false end,
      getFrame = function() return win end,
      getSize = function() return 2 * size() + GAP, size() end,
      savePos = function(_, point, relPoint, x, y)
        db().pos = { point = point, relPoint = relPoint, x = x, y = y }
        place()
      end,
      loadPos = function()
        local p = db().pos
        if not p then return nil end
        return { point = p.point, relPoint = p.relPoint, x = p.x, y = p.y }
      end,
      clearPos = function() db().pos = nil place() end,
      applyPos = place,
    }),
  })
  return true
end

local function build()
  win = CreateFrame("Frame", "MuufoTrinkets", UIParent)
  win:SetSize(2 * size() + GAP, size())
  -- above the unit frames and bars around the screen's middle, not hidden under them (the owner, 21 Dec)
  win:SetFrameStrata("HIGH")
  win:SetFrameLevel(50)
  win:SetClampedToScreen(true)
  for i = 1, #SLOTS do makeButton(i) end
  place()
  if not registerEllesmere() then
    -- without EllesmereUI: Alt+drag moves it
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    for _, b in ipairs(buttons) do b:RegisterForDrag("LeftButton") end
    local function start() if IsAltKeyDown() and not InCombatLockdown() then win:StartMoving() end end
    local function stop()
      win:StopMovingOrSizing()
      local point, _, relPoint, x, y = win:GetPoint()
      db().pos = { point = point, relPoint = relPoint, x = x, y = y }
    end
    win:SetScript("OnDragStart", start) win:SetScript("OnDragStop", stop)
    for _, b in ipairs(buttons) do b:SetScript("OnDragStart", start) b:SetScript("OnDragStop", stop) end
  end
  draw()
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED",
  "SPELL_UPDATE_COOLDOWN", "PLAYER_REGEN_ENABLED", "GET_ITEM_INFO_RECEIVED", "PLAYER_ENTERING_WORLD" }) do
  events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, arg)
  -- made as this addon loads, after EllesmereUI (OptionalDeps), so its Unlock Mode places it with the others
  if event == "ADDON_LOADED" then
    if arg == "MuufoAH" and not win then build() end
    return
  end
  if not win then return end
  -- EllesmereUI's fonts are all set up by the time the world shows
  if event == "PLAYER_ENTERING_WORLD" then for _, b in ipairs(buttons) do cooldownFont(b.cd) end end
  if event == "PLAYER_REGEN_ENABLED" then
    if placeLater then placeLater = false place() end
    -- what waited for the fight to end goes on now
    for slot, link in pairs(waiting) do
      waiting[slot] = nil
      equip(link, slot)
    end
  end
  draw()
end)

-- The slot arrows on the Character tab (the owner, 26 Dec 2026: the Equipment tab's, without leaving the stats) ---------
-- The game shows the arrows that swap a slot's item only while the Equipment tab's pane is shown, and EllesmereUI
-- dresses them (and fades the text they sit on) by the same pane. So on the Character tab that pane is kept shown too,
-- far off the screen, with no set chosen in it; picking the Equipment tab puts it back in its place first.

local AWAY = 6000
local ghost, places, chosenSet = false, nil, nil

local function gearPane() return PaperDollFrame and PaperDollFrame.EquipmentManagerPane end
local function wanted() return not (MuufoAHDB and MuufoAHDB.options and MuufoAHDB.options.gearArrows == false) end

local function putBack()
  local pane = gearPane()
  if not ghost then return end
  ghost = false
  pane:ClearAllPoints()
  for _, p in ipairs(places) do pane:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
  pane.selectedSetID, chosenSet = chosenSet, nil
end

-- the set chosen on the Equipment tab is kept for it; here one would mark its ignored slots and offer to ignore more
local function noSet()
  local pane = gearPane()
  if not (ghost and pane.selectedSetID) then return end
  chosenSet, pane.selectedSetID = pane.selectedSetID, nil
  PaperDollFrame_ClearIgnoredSlots()
end

local function sync()
  local pane = gearPane()
  if pane:IsProtected() and InCombatLockdown() then return end
  local stats = CharacterFrame:GetStatsPane()
  if not (wanted() and stats:IsShown() and PaperDollFrame.currentSideBar == stats) then
    if ghost and stats:IsShown() then pane:Hide() end -- turned off in the options
    putBack()
    return
  end
  if not ghost then
    places = {}
    for i = 1, pane:GetNumPoints() do places[i] = { pane:GetPoint(i) } end
    ghost = true
    pane:ClearAllPoints()
    for _, p in ipairs(places) do pane:SetPoint(p[1], p[2], p[3], (p[4] or 0) + AWAY, p[5]) end
    noSet()
  end
  pane:Show()
  -- the game takes a shown pane for the chosen tab
  PaperDollSidebarTab2:SetChecked(false)
  PaperDollFrame.selectedTab = 1
end

function ns.GearArrows() if gearPane() and PaperDollFrame:IsShown() then sync() end end

if gearPane() and PaperDollFrame_SetSidebar and PaperDollFrame_UpdateSidebarTabs and PaperDollSidebarTab2
  and CharacterFrame.GetStatsPane then
  hooksecurefunc("PaperDollFrame_UpdateSidebarTabs", sync)
  hooksecurefunc("PaperDollEquipmentManagerPane_Update", noSet)
  -- the game does nothing when the pane of the tab picked is shown already
  hooksecurefunc("PaperDollFrame_SetSidebar", function(self, index)
    if index ~= 2 or not ghost then return end
    gearPane():Hide()
    putBack()
    PaperDollFrame_SetSidebar(self, 2)
  end)
  -- at the first opening EllesmereUI may dress the window after the pane is shown: shown to it once more
  local first = true
  PaperDollFrame:HookScript("OnShow", function()
    if not first then return end
    first = false
    C_Timer.After(0, function()
      if not (ghost and gearPane():IsVisible()) then return end
      gearPane():Hide()
      sync()
    end)
  end)
end
