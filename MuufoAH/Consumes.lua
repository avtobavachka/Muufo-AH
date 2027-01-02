-- Consumes: the consumables this character keeps, beside the character window (the owner, 20 Dec 2026). Each row is
-- an item, how many there are in the bags and the bank together of how many you want, and under it how many of them the
-- bank has: green with enough, yellow with fewer, red with none (the owner, 28 Dec; the raid bar counts the bags alone). The gear switches to editing: Ctrl+click an item or drop it on the panel to add it,
-- - and + (or the wheel) set how many you want, x removes it, a row dragged moves. A click on a row searches for it in the open auction house. A list for each character; the bank is counted at the bank and remembered.

local _, ns = ...

local ROW_H, ICON, PAD = 42, 30, 12
local WIDTH, EDIT_WIDTH = 270, 390 -- wider while editing, so the names still read (the owner, 20 Dec)
local GOLD, GREY, WHITE = "|cffe2b53a", "|cff8b9099", "|cfff3f4f6"
local GREEN, YELLOW, RED = "|cff5fd068", "|cffffd24a", "|cffef6b5f"

local function count(id) -- in the bags alone
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  return f(id) or 0
end

-- WoW Forever's names are a first name and a surname, UnitName's two answers: characters of one first name are apart
-- by the surname. The second answer is what they shared before (until 2 Jan 2027).
local function me()
  local first, surname = UnitName("player")
  local realm = "-" .. (GetRealmName() or "?")
  first = first or "?"
  if surname and surname ~= "" then return first .. " " .. surname .. realm, first .. realm end
  return first .. realm
end

local function copy(t)
  local out = {}
  for k, v in pairs(t) do out[k] = type(v) == "table" and copy(v) or v end
  return out
end

-- { list = { {id, want}, ... }, bank = { [id] = n }, nil until the bank is seen } for this character; a new one starts
-- from the list and the bar it shared, never from that bank: whose it was nobody knows
local function db()
  MuufoAHDB.consumes = MuufoAHDB.consumes or {}
  local all = MuufoAHDB.consumes
  local key, shared = me()
  local d = all[key]
  if not d then
    local old = shared and all[shared]
    d = { list = old and copy(old.list) or {}, bar = old and old.bar and copy(old.bar) or nil }
    all[key] = d
  end
  return d
end

-- the raid bar's settings, shared with the list's editing below: each character's own (the owner, 22 Dec 2026),
-- a new one starting from what the account had before
local function barDb()
  local d = db()
  if not d.bar then
    d.bar = {}
    for k, v in pairs(MuufoAHDB.consumeBar or {}) do
      d.bar[k] = type(v) == "table" and { unpack(v) } or v
    end
  end
  return d.bar
end
local function soonMinutes() return barDb().soon or 5 end
local updateBar -- the raid bar's, at the end
local testBar = false -- the bar shown outside a raid, with every item, to move it

-- on you and in the bank apart (the owner, 22 Dec: which is which); the bank as last seen, nil while never seen. Its
-- own slots are read at it (Bags.lua): the game's count with the bank wrote noughts over it
local function split(id)
  local bank = db().bank
  return count(id), bank and (bank[id] or 0)
end

local function colorOf(n, want)
  if n <= 0 then return RED elseif n < want then return YELLOW end
  return GREEN
end

local panel, rows, editing = nil, {}, false
local draw
local isWeapon -- the raid bar's: whether an item goes on a weapon
local onBar    -- the raid bar's: whether an entry is on it
local NEXT_HAND = { mh = "oh", oh = "both", both = "mh" }
local HAND_TEXT = { mh = "MH", oh = "OH", both = "MH+OH" }

local function add(id)
  if not id then return end
  for _, e in ipairs(db().list) do if e[1] == id then return end end
  table.insert(db().list, { id, 1 })
  draw()
end

local function cursorItem()
  local kind, id = GetCursorInfo()
  if kind == "item" and id then
    ClearCursor()
    add(id)
  end
end

-- a small flat button with a text
local function textButton(parent, w, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 18)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.bg:SetColorTexture(0.137, 0.157, 0.22, 1)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.text:SetPoint("CENTER")
  ns.UI.font(b.text, true)
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
  b:SetScript("OnClick", onClick)
  return b
end

local function makeRow(i)
  local U = ns.UI
  local r = CreateFrame("Button", nil, panel)
  r:SetHeight(ROW_H)
  r:SetPoint("TOPLEFT", PAD, -(PAD + 30 + (i - 1) * ROW_H))
  r:SetPoint("TOPRIGHT", -PAD, -(PAD + 30 + (i - 1) * ROW_H))
  -- a faint line under each; the ground shows only on the row being dragged
  r.zebra = r:CreateTexture(nil, "BACKGROUND", nil, -2)
  r.zebra:SetAllPoints()
  r.zebra:SetColorTexture(1, 1, 1, 0)
  r.div = r:CreateTexture(nil, "BACKGROUND", nil, -1)
  r.div:SetPoint("BOTTOMLEFT", 4, 0)
  r.div:SetPoint("BOTTOMRIGHT", -4, 0)
  r.div:SetHeight(1)
  r.div:SetColorTexture(1, 1, 1, 0.07)
  r:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.07)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(ICON, ICON)
  r.icon:SetPoint("LEFT", 4, 0)
  -- a quiet grey line around it, the same for all (the owner, 26 Dec: no coloured rims)
  r.rim = r:CreateTexture(nil, "BORDER")
  r.rim:SetPoint("TOPLEFT", r.icon, "TOPLEFT", -1, 1)
  r.rim:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 1, -1)
  r.rim:SetColorTexture(0.29, 0.31, 0.35, 1)
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.count = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  U.font(r.count, false, true)
  r.bank = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.bank:SetPoint("BOTTOMRIGHT", -4, 6)
  U.font(r.bank, true)
  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
  r.name:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  U.font(r.name, true)
  -- editing: how many you want, and x to remove
  r.remove = CreateFrame("Button", nil, r)
  r.remove:SetSize(16, 16)
  r.remove:SetPoint("RIGHT", -4, 0)
  r.remove.text = r.remove:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.remove.text:SetPoint("CENTER")
  r.remove.text:SetText(RED .. "x|r")
  r.remove:SetScript("OnClick", function(self)
    table.remove(db().list, self:GetParent().index)
    draw()
  end)
  -- a stone or an oil: which hand it goes on (the owner, 20 Dec: a stone on the off-hand too)
  r.hand = textButton(r, 54)
  r.hand:SetScript("OnClick", function(self)
    local e = db().list[self:GetParent().index]
    if not e then return end
    e[3] = NEXT_HAND[e[3] or "mh"]
    draw()
  end)
  r.hand:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Which weapon it goes on")
    GameTooltip:AddLine("Click: main hand, off hand, both", 1, 1, 1)
    GameTooltip:Show()
  end)
  r.hand:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- how many you want: - and +, or the mouse wheel over the row (Shift: by 5); typing did not reach a box here
  local function change(self, by)
    local e = db().list[self:GetParent().index]
    if not e then return end
    if IsShiftKeyDown() then by = by * 5 end
    e[2] = math.max(1, math.min(999, e[2] + by))
    draw()
  end
  r.plus = textButton(r, 18, function(self) change(self, 1) end)
  r.plus.text:SetText(WHITE .. "+|r")
  r.plus:SetPoint("RIGHT", r.remove, "LEFT", -6, 0)
  r.want = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  r.want:SetWidth(30)
  r.want:SetJustifyH("CENTER")
  r.want:SetPoint("RIGHT", r.plus, "LEFT", -2, 0)
  U.font(r.want)
  r.minus = textButton(r, 18, function(self) change(self, -1) end)
  r.minus.text:SetText(WHITE .. "-|r")
  r.minus:SetPoint("RIGHT", r.want, "LEFT", -2, 0)
  -- on the raid bar or not (bombs and potions are not at first: they give no lasting buff)
  r.bar = textButton(r, 36, function(self)
    local e = db().list[self:GetParent().index]
    if not e then return end
    e[4] = not onBar(e)
    if updateBar then updateBar() end
    draw()
  end)
  r.bar:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("On the raid bar")
    GameTooltip:AddLine("Click: on or off", 1, 1, 1)
    GameTooltip:Show()
  end)
  r.bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:EnableMouseWheel(true)
  r:SetScript("OnMouseWheel", function(self, delta)
    if not editing or IsControlKeyDown() then -- the panel's size
      local f = panel:GetScript("OnMouseWheel")
      if f then f(panel, delta) end
      return
    end
    local e = db().list[self.index]
    if not e then return end
    local by = delta * (IsShiftKeyDown() and 5 or 1)
    e[2] = math.max(1, math.min(999, e[2] + by))
    draw()
  end)
  r:SetScript("OnEnter", function(self)
    local e = db().list[self.index]
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(e[1])
    local bags, bank = split(e[1])
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("On you", tostring(bags), 0.9, 0.9, 0.9, 1, 1, 1)
    if bank then
      GameTooltip:AddDoubleLine("In the bank", tostring(bank), 0.9, 0.9, 0.9, 1, 1, 1)
    else
      GameTooltip:AddLine(GREY .. "The bank: not seen yet, open it once|r")
    end
    if not editing then GameTooltip:AddLine(GREY .. "Click: search for it in the auction house|r") end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetScript("OnReceiveDrag", cursorItem)
  -- while editing, a row is dragged to its new place (the owner, 20 Dec: to order them); a gold line shows where
  r:RegisterForDrag("LeftButton")
  r:SetScript("OnDragStart", function(self)
    if not editing then return end
    panel.dragFrom = self.index
    self.zebra:SetColorTexture(0.357, 0.584, 0.925, 0.25)
    panel:SetScript("OnUpdate", function()
      local over
      for _, row in ipairs(rows) do
        if row:IsShown() and row:IsMouseOver() then over = row end
      end
      panel.mark:SetShown(over ~= nil and over.index ~= panel.dragFrom)
      if over then
        panel.mark:ClearAllPoints()
        local below = over.index > panel.dragFrom
        panel.mark:SetPoint(below and "BOTTOMLEFT" or "TOPLEFT", over, below and "BOTTOMLEFT" or "TOPLEFT", 0, 0)
        panel.mark:SetPoint(below and "BOTTOMRIGHT" or "TOPRIGHT", over, below and "BOTTOMRIGHT" or "TOPRIGHT", 0, 0)
      end
    end)
  end)
  r:SetScript("OnDragStop", function()
    panel:SetScript("OnUpdate", nil)
    panel.mark:Hide()
    local from = panel.dragFrom
    panel.dragFrom = nil
    if not from then return end
    local to
    for _, row in ipairs(rows) do
      if row:IsShown() and row:IsMouseOver() then to = row.index end
    end
    local list = db().list
    if to and to ~= from and list[from] then
      local e = table.remove(list, from)
      table.insert(list, to, e)
    end
    draw()
  end)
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
  local wide = WIDTH -- as wide as the longest name asks, so none is cut
  for i, e in ipairs(list) do
    local r = rows[i] or makeRow(i)
    r.index = i
    r.zebra:SetColorTexture(1, 1, 1, 0)
    local id, want = e[1], e[2]
    r.icon:SetTexture(ns.UI.itemIcon(id))
    local name = ns.ItemName(id)
    if not name and Item and Item.CreateFromItemID then
      Item:CreateFromItemID(id):ContinueOnItemLoad(function() draw() end)
    end
    r.name:SetText(ns.UI.qualityColor(id) .. (name or ("item " .. id)) .. "|r")
    r.want:SetShown(editing)
    r.plus:SetShown(editing)
    r.minus:SetShown(editing)
    r.remove:SetShown(editing)
    local weapon = editing and isWeapon and isWeapon(id)
    r.hand:SetShown(weapon and true or false)
    r.bar:SetShown(editing)
    r.bar.text:SetText(onBar(e) and (GREEN .. "Bar|r") or (GREY .. "Bar|r"))
    r.bar.bg:SetColorTexture(onBar(e) and 0.11 or 0.137, onBar(e) and 0.25 or 0.157, onBar(e) and 0.14 or 0.22, 1)
    r.bar:ClearAllPoints()
    if weapon then
      r.hand.text:SetText(GOLD .. HAND_TEXT[e[3] or "mh"] .. "|r")
      r.hand:ClearAllPoints()
      r.hand:SetPoint("RIGHT", r.minus, "LEFT", -6, 0)
      r.bar:SetPoint("RIGHT", r.hand, "LEFT", -4, 0)
    else
      r.bar:SetPoint("RIGHT", r.minus, "LEFT", -6, 0)
    end
    r.count:SetShown(not editing)
    r.bank:SetShown(not editing)
    if editing then
      r.want:SetText(WHITE .. want .. "|r")
      r.name:SetPoint("RIGHT", r.bar, "LEFT", -6, 0)
    else
      local bags, bank = split(id)
      local inBank = (bank or 0) > 0
      local n = bags + (bank or 0)
      r.count:SetText(colorOf(n, want) .. n .. "|r" .. GREY .. "/" .. want .. "|r")
      r.count:ClearAllPoints()
      if inBank then r.count:SetPoint("TOPRIGHT", -4, -6) else r.count:SetPoint("RIGHT", -4, 0) end
      r.bank:SetText(inBank and (GREY .. "bank " .. bank .. "|r") or "")
      -- the name ends where the wider of the two begins, and sits in the middle of the row
      local right = math.max(r.count:GetStringWidth() or 0, r.bank:GetStringWidth() or 0)
      r.name:SetPoint("RIGHT", r, "RIGHT", -(4 + right + 10), 0)
      local name = r.name.GetUnboundedStringWidth and r.name:GetUnboundedStringWidth() or r.name:GetStringWidth() or 0
      wide = math.max(wide, math.ceil(PAD * 2 + 4 + ICON + 10 + name + 10 + right + 4 + 2))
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
  panel:SetWidth(editing and EDIT_WIDTH or math.min(wide, 420))
  local h = PAD * 2 + 30 + #list * ROW_H + (hint and ((panel.hint:GetStringHeight() or 0) + 12) or 0)
  -- the raid bar's options, while editing
  local o = panel.opts
  o:SetShown(editing)
  if editing then
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", PAD, -(h - PAD + 4))
    o:SetPoint("RIGHT", -PAD, 0)
    o.test.text:SetText(testBar and (GOLD .. "Hide the test bar|r") or (WHITE .. "Show to move|r"))
    o.lock.text:SetText(WHITE .. (barDb().locked and "Unlock" or "Lock") .. "|r")
    o.soon:SetText(WHITE .. soonMinutes() .. " min|r")
    h = h + 64
  end
  panel:SetHeight(h)
end

local function build()
  if panel or not CharacterFrame then return end
  local U = ns.UI
  panel = U.box(CharacterFrame, 0.086, 0.102, 0.133, 0.165, 0.188, 0.251)
  panel:SetWidth(WIDTH)
  panel:SetPoint("TOPLEFT", CharacterFrame, "TOPRIGHT", 4, 0)
  -- its size: Ctrl+wheel over it, as the bags (the owner, 20 Dec)
  panel:SetScale(barDb().listScale or 1.15)
  panel:EnableMouseWheel(true)
  panel:SetScript("OnMouseWheel", function(self, delta)
    if not IsControlKeyDown() then return end
    local v = math.max(0.8, math.min(1.8, (barDb().listScale or 1.15) + delta * 0.05))
    barDb().listScale = v
    self:SetScale(v)
  end)
  panel:EnableMouse(true)
  panel:SetScript("OnReceiveDrag", cursorItem)
  panel:SetScript("OnMouseUp", function() if GetCursorInfo() then cursorItem() end end)
  -- the size again at every opening, in case the character window's skin set it back
  panel:SetScript("OnShow", function(self)
    self:SetScale(barDb().listScale or 1.15)
    draw()
  end)
  panel.mark = panel:CreateTexture(nil, "OVERLAY")
  panel.mark:SetHeight(2)
  panel.mark:SetColorTexture(0.886, 0.71, 0.227, 1)
  panel.mark:Hide()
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
  panel.hint:SetText(GREY .. "Ctrl+click an item in your bags, or drop it here, to add it. "
    .. "The number is how many you want: - and +, or the mouse wheel (Shift: by 5). "
    .. "Drag a row to move it." .. "|r")
  -- the raid bar's options: show it here to move it, lock it, and how early it warns
  local o = CreateFrame("Frame", nil, panel)
  o:SetHeight(56)
  o.title = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  o.title:SetPoint("TOPLEFT", 0, 0)
  U.font(o.title)
  o.title:SetText(GOLD .. "Raid bar|r")
  o.test = textButton(o, 118, function()
    testBar = not testBar
    if updateBar then updateBar() end
    draw()
  end)
  o.test:SetPoint("TOPLEFT", 0, -20)
  o.lock = textButton(o, 60, function()
    barDb().locked = not barDb().locked or nil
    draw()
  end)
  o.lock:SetPoint("LEFT", o.test, "RIGHT", 6, 0)
  o.warn = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  o.warn:SetPoint("TOPLEFT", 0, -44)
  U.font(o.warn, true)
  o.warn:SetText(GREY .. "Warn when less than|r")
  o.minus = textButton(o, 18, function()
    barDb().soon = math.max(1, soonMinutes() - 1)
    if updateBar then updateBar() end
    draw()
  end)
  o.minus.text:SetText(WHITE .. "-|r")
  o.minus:SetPoint("LEFT", o.warn, "RIGHT", 8, 0)
  o.soon = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  o.soon:SetWidth(46)
  o.soon:SetJustifyH("CENTER")
  o.soon:SetPoint("LEFT", o.minus, "RIGHT", 2, 0)
  U.font(o.soon, true)
  o.plus = textButton(o, 18, function()
    barDb().soon = math.min(30, soonMinutes() + 1)
    if updateBar then updateBar() end
    draw()
  end)
  o.plus.text:SetText(WHITE .. "+|r")
  o.plus:SetPoint("LEFT", o.soon, "RIGHT", 2, 0)
  o:Hide()
  panel.opts = o
  CharacterFrame:HookScript("OnHide", function() editing = false end)
end

-- Ctrl+click an item while editing adds it (Shift+click links it, the owner, 20 Dec; the game's own modified click,
-- nothing of it is changed)
hooksecurefunc("HandleModifiedItemClick", function(link)
  if not (editing and panel and panel:IsShown() and IsControlKeyDown() and link) then return end
  local id = tonumber(link:match("item:(%d+)"))
  add(id)
end)

-- called by the bank (Bags.lua) while it is open: as it opens and at each change
function ns.BankSeen()
  local seen = ns.BankCounts()
  if not seen then return end
  db().bank = seen
  draw()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED" }) do
  ev:RegisterEvent(e)
end
ev:SetScript("OnEvent", function(_, event)
  if not MuufoAHDB then return end
  if event == "PLAYER_LOGIN" then
    build()
  else
    draw()
  end
end)

-- The raid bar ------------------------------------------------------------------------------------------------------
-- In a raid, the consumables of the list whose buff is missing or runs out within five minutes, as buttons: a click
-- uses the item (a stone or an oil on the weapon chosen in the list: main hand, off hand or both), and the button
-- pulses, yellow while the buff runs out, red when it is gone; the item's cooldown sweeps over it, and over the
-- food while you eat, the meal's time left. The owner, 20 Dec 2026. In a fight inside an instance
-- the game hides buffs from addons and forbids showing or hiding such buttons (NovaConsumesHelper's notes too), so
-- the bar holds still in a fight, and whenever the game hides buffs (in a raid from the group's pull), and catches
-- up after. Items that give no buff (a healing potion) are not on it.
-- Its options are under the list while editing it: show it anywhere to move it, lock it, and how many minutes left
-- count as running out (5 at first).

local BTN, BTN_GAP, BAR_PAD = 40, 6, 6
local WEAPON_WORDS = { "Sharpen", "Weight", "Weapon", "Oil", "Poison" }

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end

-- what the item does: its spell, and whether it goes on the weapon or is food
local function useOf(id)
  local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
  local name, spellID = getSpell(id)
  if not name then return nil end
  for _, w in ipairs(WEAPON_WORDS) do
    if name:find(w) then return { weapon = true, name = name } end
  end
  -- food: by its spell's name, or by the item's own kind (Food & Drink), whatever the spell is called
  local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(id)
  if name == "Food" or name == "Food & Drink" or name:find("^Eat") or (classID == 0 and subID == 5) then
    return { food = true, name = name }
  end
  return { name = name, spellID = spellID }
end

isWeapon = function(id) local u = useOf(id) return u and u.weapon end

-- on the bar at first: what lasts as a buff, an elixir, a flask, a scroll, food or what goes on a weapon; a potion,
-- a bomb and the rest only when switched on in the list (the owner, 20 Dec: no bombs on the bar)
local LASTING = { [2] = true, [3] = true, [4] = true, [5] = true, [6] = true }
local function lasting(id)
  local u = useOf(id)
  if not u then return false end
  if u.weapon or u.food then return true end
  local _, _, _, _, _, classID, subID = C_Item.GetItemInfoInstant(id)
  return classID == 0 and LASTING[subID] or false
end
onBar = function(e)
  if e[4] ~= nil then return e[4] end
  return lasting(e[1]) and true or false
end

-- seconds the item's buff has left: nil = none, math.huge = no end; false = the game hides it now; slot 16 or 17
-- for a weapon's
local function left(u, slot)
  if u.weapon then
    local mh, mhMs, _, _, oh, ohMs = GetWeaponEnchantInfo()
    local has, ms = mh, mhMs
    if slot == 17 then has, ms = oh, ohMs end
    if secret(has) then return false end
    return has and (ms or 0) / 1000 or nil
  end
  local A = C_UnitAuras
  local data
  if u.food then
    data = A and A.GetAuraDataBySpellName and A.GetAuraDataBySpellName("player", "Well Fed")
  else
    data = u.spellID and A and A.GetPlayerAuraBySpellID and A.GetPlayerAuraBySpellID(u.spellID)
    if not data and A and A.GetAuraDataBySpellName then data = A.GetAuraDataBySpellName("player", u.name) end
  end
  if secret(data) then return false end
  if not data then return nil end
  local exp = data.expirationTime
  if secret(exp) then return false end
  if not exp or exp == 0 then return math.huge end
  return exp - GetTime()
end

local bar, buttons = nil, {}
-- in a fight from the game's first word of it (PLAYER_REGEN_DISABLED) to its last: the bar holds still all along,
-- since the buffs read empty in a fight before the lock even begins (the owner, 20 Dec: in a fight it showed
-- everything missing)
local fighting = false
-- whether the game hides buffs from addons now: in a raid it starts before your own fight (the group's pull), and
-- then the buffs read empty and the bar came up full (the owner, 20 Dec). The game's own question first, else a
-- probe that fails while hidden (EllesmereUI's AuraKit asks the same way)
local function aurasHidden()
  if C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() then return true end
  local A = C_UnitAuras
  if A and A.GetAuraDataByIndex and not pcall(A.GetAuraDataByIndex, "player", 1, "HELPFUL") then return true end
  return false
end

local function inFight()
  return fighting or InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) or aurasHidden()
end
local updateCooldowns -- below the bar's update

local function inRaid()
  local _, kind = IsInInstance()
  return kind == "raid"
end

local function makeButton(i)
  local b = CreateFrame("Button", "MuufoConsumeButton" .. i, bar, "SecureActionButtonTemplate")
  b:SetSize(BTN, BTN)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type", "macro")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1) b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.edge = b:CreateTexture(nil, "BACKGROUND")
  b.edge:SetAllPoints()
  -- the glow: a pulsing halo around the button, so it is seen (the owner, 20 Dec)
  b.glow = b:CreateTexture(nil, "BACKGROUND", nil, -1)
  b.glow:SetPoint("TOPLEFT", -5, 5) b.glow:SetPoint("BOTTOMRIGHT", 5, -5)
  b.glow:SetTexture("Interface\\Buttons\\WHITE8x8")
  local pulse = b.glow:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local a = pulse:CreateAnimation("Alpha")
  a:SetFromAlpha(0.15) a:SetToAlpha(0.85) a:SetDuration(0.6)
  b.pulse = pulse
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.15)
  local path = GameFontHighlight:GetFont()
  b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.time:SetPoint("TOP", 0, -2)
  b.time:SetFont(ns.Opt().font or path, 11, "THICKOUTLINE")
  -- the item's cooldown, and while eating the meal's time left, as the game's own sweep with its numbers
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints(b.icon)
  b.cd:SetDrawEdge(false)
  if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(false) end
  b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b.count:SetFont(ns.Opt().font or path, 12, "THICKOUTLINE")
  b:SetScript("OnEnter", function(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  buttons[i] = b
  return b
end

updateBar = function()
  if not bar or inFight() then return end
  local want = {}
  local soon = soonMinutes() * 60
  if inRaid() or testBar then
    for _, e in ipairs(db().list) do
      local u = onBar(e) and useOf(e[1])
      if u then
        local slots = { false }
        if u.weapon then
          local hand = e[3] or "mh"
          slots = hand == "both" and { 16, 17 } or { hand == "oh" and 17 or 16 }
        end
        for _, slot in ipairs(slots) do
          local t = left(u, slot or nil)
          if t == false then return end -- hidden by the game: hold still
          if testBar or not t or t < soon then
            want[#want + 1] = { id = e[1], u = u, t = t, slot = slot, ok = t and t >= soon }
          end
        end
      end
    end
  end
  for i, w in ipairs(want) do
    local b = buttons[i] or makeButton(i)
    b.itemID = w.id
    b:SetAttribute("macrotext", "/use item:" .. w.id .. (w.slot and ("\n/use " .. w.slot) or ""))
    b.slot = w.slot
    b.food = w.u.food
    b.icon:SetTexture(ns.UI.itemIcon(w.id))
    local n = count(w.id) -- on you alone: what the bank has cannot be used here (the owner, 27 Dec)
    b.icon:SetDesaturated(n == 0)
    b.count:SetText(n)
    if w.ok then -- the test bar: a buff with time enough, plain
      b.edge:SetColorTexture(0.29, 0.32, 0.4, 1)
      b.glow:SetVertexColor(0, 0, 0)
      b.time:SetText(w.t == math.huge and "" or (GREY .. math.floor(w.t / 60) .. "m|r"))
    elseif w.t then
      b.edge:SetColorTexture(1, 0.824, 0.29, 1)
      b.glow:SetVertexColor(1, 0.824, 0.29)
      b.time:SetText(YELLOW .. math.max(1, math.ceil(w.t / 60)) .. "m|r")
    else
      b.edge:SetColorTexture(0.937, 0.42, 0.373, 1)
      b.glow:SetVertexColor(0.937, 0.42, 0.373)
      b.time:SetText(w.slot and (GREY .. (w.slot == 17 and "OH" or "MH") .. "|r") or "")
    end
    if w.t and w.slot and not w.ok then
      b.time:SetText(YELLOW .. math.max(1, math.ceil(w.t / 60)) .. "m " .. (w.slot == 17 and "OH" or "MH") .. "|r")
    end
    if w.ok then b.pulse:Stop() b.glow:SetAlpha(0) elseif not b.pulse:IsPlaying() then b.pulse:Play() end
    b:ClearAllPoints()
    b:SetPoint("LEFT", BAR_PAD + 4 + (i - 1) * (BTN + BTN_GAP + 4), 0)
    b:Show()
  end
  for i = #want + 1, #buttons do buttons[i]:Hide() end
  bar:SetWidth(BAR_PAD * 2 + 8 + math.max(1, #want) * (BTN + BTN_GAP + 4) - BTN_GAP - 4)
  bar:SetShown(#want > 0 or testBar)
  updateCooldowns()
end

-- the cooldown or the meal on each shown button; it only paints, so it may run in a fight too
local function itemCooldown(id)
  local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  if not f then return end
  local start, dur = f(id)
  if secret(start) or secret(dur) then return end
  return start, dur
end

local function eating()
  local A = C_UnitAuras
  if not (A and A.GetAuraDataBySpellName) then return end
  for _, name in ipairs({ "Food", "Food & Drink" }) do
    local d = A.GetAuraDataBySpellName("player", name)
    if secret(d) then return end
    if d and not secret(d.expirationTime) and (d.expirationTime or 0) > 0 then
      return d.expirationTime - (d.duration or 0), d.duration
    end
  end
end

updateCooldowns = function()
  for _, b in ipairs(buttons) do
    if b:IsShown() and b.itemID then
      local start, dur
      if b.food then start, dur = eating() end
      if not start then start, dur = itemCooldown(b.itemID) end
      if start and dur and dur > 1.5 then b.cd:SetCooldown(start, dur) else b.cd:Clear() end
    end
  end
end

local function buildBar()
  if bar then return end
  bar = ns.UI.box(UIParent, 0.086, 0.102, 0.133, 0.165, 0.188, 0.251)
  bar:SetHeight(BTN + BAR_PAD * 2 + 8)
  bar:SetFrameStrata("MEDIUM")
  bar:SetClampedToScreen(true)
  bar:SetMovable(true)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  -- drag the bar's edge to move it, out of a fight; right-click locks it
  bar:SetScript("OnDragStart", function(self)
    if not barDb().locked and not InCombatLockdown() then self:StartMoving() end
  end)
  bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint()
    barDb().pos = { point, rel, x, y }
  end)
  bar:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then
      barDb().locked = not barDb().locked or nil
      print("|cff5b95ecMuufo Moolah|r consumes bar " .. (barDb().locked and "locked" or "unlocked: drag its edge"))
    end
  end)
  local p = barDb().pos
  if p then bar:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
  else bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220) end
  bar:Hide()
end

local barEv = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED",
  "PLAYER_REGEN_DISABLED", "BAG_UPDATE_DELAYED", "UNIT_INVENTORY_CHANGED", "BAG_UPDATE_COOLDOWN",
  "SPELL_UPDATE_COOLDOWN" }) do
  barEv:RegisterEvent(e)
end
pcall(barEv.RegisterEvent, barEv, "ADDON_RESTRICTION_STATE_CHANGED") -- buffs hidden or shown again
barEv:RegisterUnitEvent("UNIT_AURA", "player")
barEv:SetScript("OnEvent", function(_, event)
  if not MuufoAHDB then return end
  if event == "PLAYER_LOGIN" then buildBar() end
  if event == "PLAYER_REGEN_DISABLED" then fighting = true return end
  if event == "PLAYER_REGEN_ENABLED" then
    fighting = false
    -- a moment after the fight, when the buffs read again
    C_Timer.After(1, function() if not inFight() then updateBar() end end)
    return
  end
  if event == "BAG_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then updateCooldowns() return end
  if inFight() then updateCooldowns() return end
  updateBar()
end)
C_Timer.NewTicker(5, function() if MuufoAHDB then updateBar() end end)

SLASH_MUUFOCONSUMES1 = "/muucons"
SlashCmdList.MUUFOCONSUMES = function(msg)
  -- /muucons why: what the game tells of each buff right now, and whether the bar thinks it is in a fight
  if (msg or ""):lower():match("why") then
    print("|cff5b95ecMuufo Moolah|r fight: regen " .. tostring(fighting) .. " · lock " .. tostring(InCombatLockdown())
      .. " · combat " .. tostring(UnitAffectingCombat("player")) .. " · buffs hidden " .. tostring(aurasHidden())
      .. " · raid " .. tostring(inRaid()))
    for _, e in ipairs(db().list) do
      local u = onBar(e) and useOf(e[1])
      if u then
        local t = left(u, u.weapon and ((e[3] == "oh") and 17 or 16) or nil)
        local said = t == false and "hidden by the game" or t == nil and "none" or t == math.huge and "no end"
          or (math.floor(t) .. " s")
        print("  " .. (ns.ItemName(e[1]) or e[1]) .. ": " .. said)
      end
    end
    return
  end
  testBar = not testBar
  print("|cff5b95ecMuufo Moolah|r consumes bar " .. (testBar and "shown to move it (/muucons again to hide)"
    or "only in a raid again"))
  if draw then draw() end
  updateBar()
end
