-- Consumes: the consumables this character keeps, beside the character window (the owner, 20 Dec 2026). Each row is
-- an item, how many there are in the bags and the bank together, and how many he wants: green with enough, yellow
-- with fewer, red with none. The gear switches to editing: Shift+click an item or drop it on the panel to add it,
-- type how many you want, x removes it. A click on a row searches for it in the open auction house. A list for each character; the bank is counted at the bank and remembered.

local _, ns = ...

local ROW_H, ICON, PAD, WIDTH = 26, 22, 12, 240
local GOLD, GREY, WHITE = "|cffe2b53a", "|cff8b9099", "|cfff3f4f6"
local GREEN, YELLOW, RED = "|cff5fd068", "|cffffd24a", "|cffef6b5f"

local function count(id, bank)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  return f(id, bank) or 0
end

local function me()
  return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- { list = { {id, want}, ... }, bank = { [id] = n } } for this character
local function db()
  MuufoAHDB.consumes = MuufoAHDB.consumes or {}
  local d = MuufoAHDB.consumes[me()]
  if not d then
    d = { list = {}, bank = {} }
    MuufoAHDB.consumes[me()] = d
  end
  return d
end

local atBank = false

-- what there is: at the bank the game counts both; elsewhere the bags and the bank as last seen
local function have(id)
  if atBank then return count(id, true) end
  return count(id, false) + (db().bank[id] or 0)
end

local function rememberBank()
  if not atBank then return end
  local bank = db().bank
  for _, e in ipairs(db().list) do
    bank[e[1]] = math.max(0, count(e[1], true) - count(e[1], false))
  end
end

local function colorOf(n, want)
  if n <= 0 then return RED elseif n < want then return YELLOW end
  return GREEN
end

local panel, rows, editing = nil, {}, false
local draw

local function add(id)
  if not id then return end
  for _, e in ipairs(db().list) do if e[1] == id then return end end
  table.insert(db().list, { id, 1 })
  rememberBank()
  draw()
end

local function cursorItem()
  local kind, id = GetCursorInfo()
  if kind == "item" and id then
    ClearCursor()
    add(id)
  end
end

local function makeRow(i)
  local U = ns.UI
  local r = CreateFrame("Button", nil, panel)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", PAD, -(PAD + 30 + (i - 1) * ROW_H))
  r:SetPoint("TOPRIGHT", -PAD, -(PAD + 30 + (i - 1) * ROW_H))
  r:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.04)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(ICON, ICON)
  r.icon:SetPoint("LEFT", 0, 0)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.count = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.count:SetPoint("RIGHT", 0, 0)
  U.font(r.count)
  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
  r.name:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  U.font(r.name, true)
  -- editing: how many you want, and x to remove
  r.remove = CreateFrame("Button", nil, r)
  r.remove:SetSize(16, 16)
  r.remove:SetPoint("RIGHT", 0, 0)
  r.remove.text = r.remove:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.remove.text:SetPoint("CENTER")
  r.remove.text:SetText(RED .. "x|r")
  r.remove:SetScript("OnClick", function(self)
    table.remove(db().list, self:GetParent().index)
    draw()
  end)
  r.want = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
  r.want:SetSize(34, 18)
  r.want:SetPoint("RIGHT", r.remove, "LEFT", -6, 0)
  r.want:SetAutoFocus(false)
  r.want:SetNumeric(true)
  r.want:SetMaxLetters(3)
  r.want:SetJustifyH("CENTER")
  local function save(self)
    local e = db().list[self:GetParent().index]
    local n = tonumber(self:GetText())
    if e and n and n > 0 then e[2] = n end
    self:ClearFocus()
    draw()
  end
  r.want:SetScript("OnEnterPressed", save)
  r.want:SetScript("OnEditFocusLost", function(self)
    local e = db().list[self:GetParent().index]
    local n = tonumber(self:GetText())
    if e and n and n > 0 and n ~= e[2] then e[2] = n draw() end
  end)
  r.want:SetScript("OnEscapePressed", function(self) self:ClearFocus() draw() end)
  r:SetScript("OnEnter", function(self)
    local e = db().list[self.index]
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(e[1])
    if not editing then GameTooltip:AddLine(GREY .. "Click: search for it in the auction house|r") end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetScript("OnReceiveDrag", cursorItem)
  -- a click buys more: the item searched in the open auction house (else linked in chat); an item held is added
  r:SetScript("OnClick", function(self)
    if GetCursorInfo() then cursorItem() return end
    local e = db().list[self.index]
    if e and not editing and ns.SearchOnAH then ns.SearchOnAH(e[1]) end
  end)
  rows[i] = r
  return r
end

draw = function()
  if not (panel and panel:IsShown()) then return end
  local list = db().list
  for i, e in ipairs(list) do
    local r = rows[i] or makeRow(i)
    r.index = i
    local id, want = e[1], e[2]
    r.icon:SetTexture(ns.UI.itemIcon(id))
    local name = ns.ItemName(id)
    if not name and Item and Item.CreateFromItemID then
      Item:CreateFromItemID(id):ContinueOnItemLoad(function() draw() end)
    end
    r.name:SetText(ns.UI.qualityColor(id) .. (name or ("item " .. id)) .. "|r")
    r.want:SetShown(editing)
    r.remove:SetShown(editing)
    r.count:SetShown(not editing)
    if editing then
      if not r.want:HasFocus() then r.want:SetText(want) end
      r.name:SetPoint("RIGHT", r.want, "LEFT", -6, 0)
    else
      local n = have(id)
      r.count:SetText(colorOf(n, want) .. n .. "|r" .. GREY .. "/" .. want .. "|r")
      r.name:SetPoint("RIGHT", r.count, "LEFT", -6, 0)
    end
    r:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide() end
  local hint = (#list == 0 or editing)
  panel.hint:SetShown(hint)
  panel.hint:ClearAllPoints()
  panel.hint:SetPoint("TOPLEFT", PAD, -(PAD + 30 + #list * ROW_H + 6))
  panel.hint:SetPoint("RIGHT", -PAD, 0)
  panel.gear.on:SetShown(editing)
  panel:SetHeight(PAD * 2 + 30 + #list * ROW_H + (hint and ((panel.hint:GetStringHeight() or 0) + 12) or 0))
end

local function build()
  if panel or not CharacterFrame then return end
  local U = ns.UI
  panel = U.box(CharacterFrame, 0.086, 0.102, 0.133, 0.165, 0.188, 0.251)
  panel:SetWidth(WIDTH)
  panel:SetPoint("TOPLEFT", CharacterFrame, "TOPRIGHT", 4, 0)
  panel:EnableMouse(true)
  panel:SetScript("OnReceiveDrag", cursorItem)
  panel:SetScript("OnMouseUp", function() if GetCursorInfo() then cursorItem() end end)
  panel:SetScript("OnShow", function() rememberBank() draw() end)
  panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  panel.title:SetPoint("TOPLEFT", PAD, -PAD - 3)
  U.font(panel.title, false, true)
  panel.title:SetText(GOLD .. "Consumes|r")
  -- the gear: editing the list
  local g = CreateFrame("Button", nil, panel)
  g:SetSize(20, 20)
  g:SetPoint("TOPRIGHT", -PAD, -PAD)
  g:SetHitRectInsets(-4, -4, -4, -4)
  g.icon = g:CreateTexture(nil, "ARTWORK")
  g.icon:SetAllPoints()
  g.icon:SetTexture("Interface\\Buttons\\UI-OptionsButton")
  g.on = g:CreateTexture(nil, "BACKGROUND")
  g.on:SetPoint("TOPLEFT", -3, 3) g.on:SetPoint("BOTTOMRIGHT", 3, -3)
  g.on:SetColorTexture(0.357, 0.584, 0.925, 0.35)
  g.on:Hide()
  g:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  g:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
  g:SetScript("OnClick", function() editing = not editing draw() end)
  g:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(editing and "Done" or "Edit the list")
    GameTooltip:Show()
  end)
  g:SetScript("OnLeave", function() GameTooltip:Hide() end)
  panel.gear = g
  panel.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  panel.hint:SetJustifyH("LEFT")
  U.font(panel.hint, true)
  panel.hint:SetText(GREY .. "Shift+click an item in your bags, or drop it here, to add it. "
    .. "The number is how many you want." .. "|r")
  CharacterFrame:HookScript("OnHide", function() editing = false end)
end

-- Shift+click an item while editing adds it (the game's own modified click: nothing of it is changed)
hooksecurefunc("HandleModifiedItemClick", function(link)
  if not (editing and panel and panel:IsShown() and IsShiftKeyDown() and link) then return end
  local id = tonumber(link:match("item:(%d+)"))
  add(id)
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }) do
  ev:RegisterEvent(e)
end
ev:SetScript("OnEvent", function(_, event)
  if not MuufoAHDB then return end
  if event == "PLAYER_LOGIN" then
    build()
  elseif event == "BANKFRAME_OPENED" then
    atBank = true
    rememberBank()
    draw()
  elseif event == "BANKFRAME_CLOSED" then
    rememberBank()
    atBank = false
    draw()
  else
    rememberBank()
    draw()
  end
end)
