-- Muufo bags: every bag in one window (the owner's design of 19 Dec 2026, after BetterBags' look). Recent Items on
-- top for two minutes, then Consumables, Quest, Weapons, Armor, Materials, Recipes, Other and Junk; Keys hidden until
-- their line is clicked; free space of the bags and of the reagent bag, and your money. The broom sorts the bags
-- (stacks merge) and empties Recent Items; the bag button shows the real bags at the side and the window bag by
-- bag, each slot where it is. A search box dims every item whose name does not hold the text.
--
-- The bank is the same window over the bank's tabs (the owner, 19 Dec 2026: "the bank the same"), with a button to buy
-- the next tab. The game's own bank window stays open behind it, unseen, so a right-click still puts an item in the
-- bank and takes it out; nothing of the game's bank is touched but where it hangs (BetterBags' notes: touching its
-- panel spoils every use of an item afterwards). /muubags bank off brings the game's bank back.
--
-- Built not to stutter (BetterBags held the game 0.6 s when a merchant opened it): a button per slot is made
-- once, out of combat; a closed window draws nothing; a change in the bags redraws once, a moment later; the
-- items are sorted into groups from the game's item class alone (no item data asked of the server).
local _, ns = ...

local SLOT, GAP = 32, 4          -- a slot and the space between slots
local STEP = SLOT + GAP
local PAD = 12                   -- the window's inner margin
local COLS = 8                   -- slots across the window
local HALF = 4                   -- slots across a half-width group
local RECENT = 120               -- seconds an item stays in Recent Items
local GOLD, GREY, WHITE = "|cffe2b53a", "|cff8b9099", "|cfff3f4f6"

local C = C_Container
local REAGENT_BAG = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
local KEYRING = (Enum and Enum.BagIndex and Enum.BagIndex.Keyring) or KEYRING_CONTAINER -- WoW Forever keeps keys there

local function db()
  MuufoAHDB.bags = MuufoAHDB.bags or {}
  return MuufoAHDB.bags
end

-- the bags you carry: the backpack, the four bag slots, the reagent bag and the keyring when you have them
local function carried()
  local ids = {}
  for bag = 0, (NUM_BAG_SLOTS or 4) do ids[#ids + 1] = bag end
  if REAGENT_BAG and C.GetContainerNumSlots(REAGENT_BAG) > 0 then ids[#ids + 1] = REAGENT_BAG end
  if KEYRING and C.GetContainerNumSlots(KEYRING) > 0 then ids[#ids + 1] = KEYRING end
  return ids
end

-- the slots to show of a bag: the keyring answers with all 32 it can ever have, it is open by level, four at a time
-- (EllesmereUIBags' notes); never fewer than the last key in it
local function slotsShown(bag)
  local n = C.GetContainerNumSlots(bag) or 0
  if bag ~= KEYRING or not GetKeyRingSize then return n end
  local open = math.min(GetKeyRingSize() or n, n)
  for slot = n, open + 1, -1 do
    if C.GetContainerItemInfo(bag, slot) then return slot end
  end
  return open
end

local BANK_CHAR = Enum and Enum.BankType and Enum.BankType.Character

-- the bank's tabs you bought, in order; an older bank: the bank and its bag slots
local function bankTabs()
  if C_Bank and C_Bank.FetchPurchasedBankTabData and BANK_CHAR then
    local tabs = {}
    for _, t in ipairs(C_Bank.FetchPurchasedBankTabData(BANK_CHAR) or {}) do tabs[#tabs + 1] = t end
    table.sort(tabs, function(a, b) return a.ID < b.ID end)
    return tabs
  end
end

local function bankBags()
  local ids = {}
  local tabs = bankTabs()
  if tabs then
    for _, t in ipairs(tabs) do ids[#ids + 1] = t.ID end
  else
    ids[1] = BANK_CONTAINER or -1
    local first = (NUM_BAG_SLOTS or 4) + 1
    for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do
      if C.GetContainerNumSlots(bag) > 0 then ids[#ids + 1] = bag end
    end
  end
  return ids
end

local function key(bag, slot) return (bag + 10) * 1000 + slot end

-- Groups -----------------------------------------------------------------------------------------------------

-- in order; half = shares a line with the next half-width group when both are small
local GROUPS = {
  { id = "consumables", title = "Consumables" },
  { id = "quest", title = "Quest" },
  { id = "weapons", title = "Weapons", half = true },
  { id = "armor", title = "Armor", half = true },
  { id = "materials", title = "Materials", half = true },
  { id = "recipes", title = "Recipes", half = true },
  { id = "other", title = "Other", half = true },
  { id = "junk", title = "Junk", half = true },
  { id = "keys", title = "Keys", half = true },
}

local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local function groupOf(info, bag, slot)
  if bag == KEYRING then return "keys" end
  if info.quality == 0 then return "junk" end
  local classID = select(6, instant(info.itemID))
  local q = C.GetContainerItemQuestInfo and C.GetContainerItemQuestInfo(bag, slot)
  if classID == 12 or (q and (q.isQuestItem or q.questID)) then return "quest" end
  if classID == 0 then return "consumables" end
  if classID == 2 then return "weapons" end
  if classID == 4 then return "armor" end
  if classID == 7 or classID == 5 then return "materials" end
  if classID == 9 then return "recipes" end
  if classID == 13 then return "keys" end
  return "other"
end

local function nameOf(info)
  local link = info.hyperlink
  return (type(link) == "string" and link:match("%[(.-)%]")) or (C_Item and C_Item.GetItemNameByID and
    C_Item.GetItemNameByID(info.itemID)) or ""
end

-- the window's size: 125% at first, Ctrl + mouse wheel over it or /muubags 110 changes it, 80% to 200%
local SIZE_MIN, SIZE_MAX = 0.8, 2.0
local windows = {} -- the bag window and the bank window: one size for both

local function size()
  return math.max(SIZE_MIN, math.min(SIZE_MAX, db().scale or 1.25))
end
local function setSize(s)
  if InCombatLockdown() then return end
  db().scale = math.floor(math.max(SIZE_MIN, math.min(SIZE_MAX, s)) * 100 + 0.5) / 100
  for _, w in ipairs(windows) do if w.frame() then w.frame():SetScale(db().scale) end end
end

-- A window over a list of bags. o: name, title, db, bags, bagName, bagIcon, bagTip, sort, sortTip, bagsTip, pos,
-- recent, keyring, reagent, and optional built(win, foot), drawn(win), closed() and hidden()
local function Window(o)
  local function db() return o.db() end

  -- Recent Items: a slot whose item grew in number while the bags as a whole gained that item --------------------

  local snap, recent = {}, {} -- [key] = { id, count }; [key] = { at, id }
  local sortedAt = 0

  local function scan()
    local now, before, after, fresh = time(), {}, {}, {}
    for _, s in pairs(snap) do before[s[1]] = (before[s[1]] or 0) + s[2] end
    for _, bag in ipairs(o.bags()) do
      for slot = 1, C.GetContainerNumSlots(bag) do
        local info = C.GetContainerItemInfo(bag, slot)
        if info and info.itemID then
          fresh[key(bag, slot)] = { info.itemID, info.stackCount or 1 }
          after[info.itemID] = (after[info.itemID] or 0) + (info.stackCount or 1)
        end
      end
    end
    -- not on the first look, and not while the broom's sort moves things
    if o.recent and next(snap) and GetTime() - sortedAt > 3 then
      for k, s in pairs(fresh) do
        local old = snap[k]
        local grew = not old or old[1] ~= s[1] or old[2] < s[2]
        if grew and (after[s[1]] or 0) > (before[s[1]] or 0) then recent[k] = { now, s[1] } end
      end
    end
    for k, r in pairs(recent) do
      if not fresh[k] or fresh[k][1] ~= r[2] or now - r[1] >= RECENT then recent[k] = nil end
    end
    snap = fresh
  end

  local function isRecent(k, id)
    local r = recent[k]
    return r and r[2] == id and time() - r[1] < RECENT
  end

  -- Buttons: one per slot, the game's own item button, so a click uses, sells, picks up or drops as usual ----------

  local win, content, side, redraw
  local buttons = {} -- [key] = button
  local spare = CreateFrame("Frame")
  spare:Hide()

  local function buttonFor(bag, slot)
    local k = key(bag, slot)
    local b = buttons[k]
    if b or InCombatLockdown() or not content then return b end
    -- the game's button reads its bag from its parent's id and its slot from its own
    local holder = CreateFrame("Frame", nil, content)
    holder:SetSize(SLOT, SLOT)
    holder:SetID(bag)
    holder.bg = holder:CreateTexture(nil, "BACKGROUND")
    holder.bg:SetAllPoints()
    holder.bg:SetColorTexture(0.17, 0.19, 0.25, 0.55)
    b = CreateFrame("ItemButton", o.name .. "Slot" .. bag .. "_" .. slot, holder, "ContainerFrameItemButtonTemplate")
    b:SetID(slot)
    b:SetScale(SLOT / 37)
    b:SetPoint("CENTER", holder, "CENTER", 0, 0)
    b.holder = holder
    b:EnableMouseWheel(false) -- the wheel goes to the window: Ctrl + wheel sizes it
    for _, t in ipairs({ b.NewItemTexture, b.BattlepayItemTexture }) do if t then t:SetAlpha(0) end end
    buttons[k] = b
    holder:Hide()
    return b
  end

  -- a few buttons a frame, never all at once: the bank's hundreds of slots made at its first opening held the game
  -- 0.2 s (/muuperf, 19 Dec); the window fills in over a few frames instead
  local BATCH = 24
  local making
  local function makeButtons()
    if making or InCombatLockdown() or not content then return end
    local made = 0
    for _, bag in ipairs(o.bags()) do
      for slot = 1, C.GetContainerNumSlots(bag) do
        if not buttons[key(bag, slot)] then
          if made >= BATCH then
            making = true
            C_Timer.After(0, function() making = nil makeButtons() redraw() end)
            return
          end
          buttonFor(bag, slot)
          made = made + 1
        end
      end
    end
  end

  local function paint(b, bag, slot, info)
    SetItemButtonTexture(b, info and info.iconFileID)
    SetItemButtonCount(b, info and info.stackCount or 0)
    SetItemButtonDesaturated(b, info and info.isLocked)
    if SetItemButtonQuality then SetItemButtonQuality(b, info and info.quality, info and info.hyperlink) end
    local qt = b.IconQuestTexture or _G[b:GetName() .. "IconQuestTexture"]
    if qt then
      local q = info and C.GetContainerItemQuestInfo and C.GetContainerItemQuestInfo(bag, slot)
      if q and q.questID and not q.isActive then
        qt:SetTexture(TEXTURE_ITEM_QUEST_BANG) qt:Show()
      elseif q and (q.questID or q.isQuestItem) then
        qt:SetTexture(TEXTURE_ITEM_QUEST_BORDER) qt:Show()
      else
        qt:Hide()
      end
    end
    if b.JunkIcon then b.JunkIcon:Hide() end
    local cd = b.Cooldown or _G[b:GetName() .. "Cooldown"]
    if cd and C.GetContainerItemCooldown and info then
      local start, duration, enable = C.GetContainerItemCooldown(bag, slot)
      CooldownFrame_Set(cd, start, duration, enable)
    elseif cd then
      cd:Hide()
    end
    b.holder.bg:SetShown(not info)
  end

  -- The window ---------------------------------------------------------------------------------------------------

  local labels, used = {}, 0 -- group titles, made as needed
  local function label()
    used = used + 1
    local l = labels[used]
    if not l then
      l = CreateFrame("Frame", nil, content)
      l:SetHeight(16)
      l.text = l:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      l.text:SetPoint("LEFT", 0, 0)
      l.rule = l:CreateTexture(nil, "ARTWORK")
      l.rule:SetColorTexture(0.18, 0.21, 0.27, 1)
      l.rule:SetHeight(1)
      l.rule:SetPoint("LEFT", l.text, "RIGHT", 6, 0)
      l.rule:SetPoint("RIGHT", 0, 0)
      l:EnableMouse(false)
      labels[used] = l
    end
    ns.UI.font(l.text, true)
    l:Show()
    return l
  end

  local function place(f, x, y)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
  end

  -- slots in a block of `across` columns from (x, y); returns the block's height
  local function block(list, x, y, across)
    for i, it in ipairs(list) do
      local b = buttons[it.k]
      if b then
        local col, row = (i - 1) % across, math.floor((i - 1) / across)
        place(b.holder, x + col * STEP, y + row * STEP)
        paint(b, it.bag, it.slot, it.info)
        -- an item the search does not match stays in its place, dimmed; junk a little faded, so it does not catch
        -- the eye (the owner, 19 Dec)
        local junk = it.info and it.info.quality == 0
        b.holder:SetAlpha(it.show == false and 0.2 or junk and 0.5 or 1)
        b.holder:Show()
        b:Show() -- the game's item button starts hidden; its holder alone decides now
      end
    end
    return math.ceil(#list / across) * STEP
  end

  local function titled(text, count, x, y, width)
    local l = label()
    l:SetWidth(width)
    place(l, x, y)
    l.text:SetText(GOLD .. text .. "|r" .. (count and (" " .. GREY .. count .. "|r") or ""))
    return 20
  end

  local function byQualityName(a, b)
    if a.info.quality ~= b.info.quality then return (a.info.quality or 0) > (b.info.quality or 0) end
    local na, nb = a.name, b.name
    if na ~= nb then return na < nb end
    return (a.info.stackCount or 0) > (b.info.stackCount or 0)
  end

  -- the window's bags with their slots, and the items matching the search
  local function gather()
    local items, free, freeReagent = {}, 0, 0
    local search = win.search:GetText():lower()
    for _, bag in ipairs(o.bags()) do
      for slot = 1, C.GetContainerNumSlots(bag) do
        local info = C.GetContainerItemInfo(bag, slot)
        local k = key(bag, slot)
        if info and info.itemID then
          local it = { k = k, bag = bag, slot = slot, info = info, name = nameOf(info) }
          it.show = search == "" or it.name:lower():find(search, 1, true) ~= nil
          items[#items + 1] = it
        elseif bag == REAGENT_BAG then
          freeReagent = freeReagent + 1
        elseif bag ~= KEYRING then -- the keyring holds only keys: its room is no free space
          free = free + 1
        end
      end
    end
    return items, free, freeReagent
  end

  local function hideAll()
    for _, b in pairs(buttons) do b.holder:Hide() end
    if win.freeTiles then win.freeTiles.bags:Hide() win.freeTiles.reagent:Hide() end
    for i = 1, used do labels[i]:Hide() end
    used = 0
  end

  local HALF_W = HALF * STEP - GAP
  local COL_GAP = 16              -- between two groups on one line
  local FULL = 2 * HALF_W + COL_GAP
  local HALF_X = HALF_W + COL_GAP
  local AFTER = 12                -- below a group, before the next title

  -- the groups: full-width ones across, half-width ones two to a line when each fits in four columns
  -- the free space as the last group: a button for the bags and one for the reagent bag, the icon and the number on
  -- one line (the owner's pick of 19 Dec, picture 2), the number green, yellow at five or fewer, red when full; an
  -- item dropped on a button goes to the first free slot of its kind
  local TILE_W = 60
  local function freeColor(n)
    if n == 0 then return "|cffef6b5f" elseif n <= 5 then return "|cffffd24a" end
    return "|cff5fd068" -- green while there is room (the owner kept the colour, 19 Dec)
  end

  local function drawFree(free, freeReagent, y)
    local hasReagent = o.reagent and REAGENT_BAG and C.GetContainerNumSlots(REAGENT_BAG) > 0
    y = y + titled("Free Space", free + (hasReagent and freeReagent or 0), 0, y, FULL)
    local tiles = win.freeTiles
    place(tiles.bags, 0, y)
    tiles.bags.count:SetText(freeColor(free) .. free .. "|r")
    tiles.bags.n = free
    tiles.bags:Show()
    if hasReagent then
      place(tiles.reagent, TILE_W + 6, y)
      tiles.reagent.count:SetText(freeColor(freeReagent) .. freeReagent .. "|r")
      tiles.reagent.n = freeReagent
      tiles.reagent:Show()
    else
      tiles.reagent:Hide()
    end
    return y + STEP
  end

  local function drawGroups(items, free, freeReagent)
    local lists = {}
    local recentList = {}
    -- every item keeps its place while searching; block() dims those the search does not match (the owner, 19 Dec)
    for _, it in ipairs(items) do
      if isRecent(it.k, it.info.itemID) then
        recentList[#recentList + 1] = it
      else
        local g = groupOf(it.info, it.bag, it.slot)
        lists[g] = lists[g] or {}
        table.insert(lists[g], it)
      end
    end
    local y = 0
    if #recentList > 0 then
      y = y + titled("Recent Items", #recentList, 0, y, FULL)
      y = y + block(recentList, 0, y, COLS) + AFTER
    end
    local pending -- a half-width group waiting for a partner on its line
    local keysHidden = o.keyring and not db().showKeys
    local keyCount = lists.keys and #lists.keys or 0
    local function flush()
      if not pending then return end
      y = y + titled(pending.title, #pending.list, 0, y, FULL)
      y = y + block(pending.list, 0, y, COLS) + AFTER
      pending = nil
    end
    for _, g in ipairs(GROUPS) do
      local list = lists[g.id]
      if g.id == "keys" and keysHidden then list = nil end
      if list and #list > 0 then
        table.sort(list, byQualityName)
        if g.half and #list <= HALF * 2 then
          if pending then
            -- two half-width groups side by side
            titled(pending.title, #pending.list, 0, y, HALF_W)
            titled(g.title, #list, HALF_X, y, HALF_W)
            local h1 = block(pending.list, 0, y + 20, HALF)
            local h2 = block(list, HALF_X, y + 20, HALF)
            y = y + 20 + math.max(h1, h2) + AFTER
            pending = nil
          else
            pending = { title = g.title, list = list }
          end
        else
          flush()
          y = y + titled(g.title, #list, 0, y, FULL)
          y = y + block(list, 0, y, COLS) + AFTER
        end
      end
    end
    flush()
    y = drawFree(free, freeReagent, y)
    return y, keyCount
  end

  -- the bags one by one, each slot where it is (the bag button)
  local function drawBags(items)
    local byKey = {}
    for _, it in ipairs(items) do byKey[it.k] = it end
    local names, seen = {}, {}
    for _, bag in ipairs(o.bags()) do
      local name = o.bagName(bag)
      names[bag] = name
      seen[name] = (seen[name] or 0) + 1
    end
    local count = {}
    local y = 0
    for _, bag in ipairs(o.bags()) do
      local name = names[bag]
      if seen[name] > 1 then
        count[name] = (count[name] or 0) + 1
        name = name .. " #" .. count[name]
      end
      local slots, list, freeHere = slotsShown(bag), {}, 0
      for slot = 1, slots do
        local it = byKey[key(bag, slot)]
        if not it then
          freeHere = freeHere + 1
          it = { k = key(bag, slot), bag = bag, slot = slot }
        end
        list[#list + 1] = it
      end
      local l = label()
      l:SetWidth(FULL)
      place(l, 0, y)
      l.text:SetText(GOLD .. name .. "|r " .. GREY .. slots .. " slots · " .. freeHere .. " free|r")
      y = y + 20
      y = y + block(list, 0, y, COLS) + AFTER
    end
    return y
  end

  local function drawSide()
    if not side then return end
    side:SetShown(db().byBag)
    if not db().byBag then return end
    local y = 8
    for i, bag in ipairs(o.bags()) do
      local b = side.bags[i]
      if not b then
        b = CreateFrame("Button", nil, side)
        b:SetSize(SLOT + 2, SLOT + 2)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.num = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.num:SetPoint("BOTTOMRIGHT", -2, 2)
        b:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_LEFT")
          o.bagTip(self.bag)
          GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- a bag is taken off by dragging it or clicking it, and one held is put on by dropping it or clicking (the
        -- owner, 19 Dec: the bags could not be taken off); the game itself refuses a bag that is not empty
        if o.bagPick then
          b:RegisterForDrag("LeftButton")
          local function take(self) if not InCombatLockdown() then o.bagPick(self.bag) end end
          b:SetScript("OnClick", take)
          b:SetScript("OnDragStart", take)
          b:SetScript("OnReceiveDrag", take)
        end
        side.bags[i] = b
      end
      b.bag = bag
      b.icon:SetTexture(o.bagIcon(bag) or 134400)
      b.num:SetText(slotsShown(bag))
      b:ClearAllPoints()
      b:SetPoint("TOP", side, "TOP", 0, -y)
      b:Show()
      y = y + SLOT + 8
    end
    for i = #o.bags() + 1, #side.bags do side.bags[i]:Hide() end
    side:SetHeight(y)
  end

  local function draw()
    if not (win and win:IsShown()) then return end
    makeButtons()
    hideAll()
    local items, free, freeReagent = gather()
    local h, keyCount
    if db().byBag then
      h, keyCount = drawBags(items), 0
    else
      h, keyCount = drawGroups(items, free, freeReagent)
    end
    drawSide()
    -- the key: grey with the number of keys while they are hidden, lit while they show in the bags
    local f = win.foot
    if o.keyring then
      local k, on = win.keysButton, db().showKeys and true or false
      if on then k.icon:SetVertexColor(0.85, 0.87, 0.9) else k.icon:SetVertexColor(0.5, 0.52, 0.56) end
      k.lit:SetShown(on)
      k.count:SetText(keyCount > 0 and keyCount or "")
    end
    ns.UI.font(f.money, true)
    f.money:SetText(WHITE .. ns.Money(GetMoney()) .. "|r")
    content:SetHeight(math.max(h, 10))
    -- margin, title, search, the groups, the foot
    win:SetHeight(PAD + 26 + 8 + 24 + 10 + h + 10 + 30)
    win.bagsButton.on:SetShown(db().byBag)
    if o.drawn then o.drawn(win) end
  end

  -- a change while the window is open redraws once, a moment later
  local queued
  redraw = function()
    if queued or not (win and win:IsShown()) then return end
    queued = true
    C_Timer.After(0.05, function() queued = nil draw() end)
  end

  -- the first free slot of a kind, for an item dropped on the free space line
  local function dropIntoFree(reagent)
    if not CursorHasItem() then return end
    for _, bag in ipairs(o.bags()) do
      if (bag == REAGENT_BAG) == (reagent and true or false) then
        for slot = 1, C.GetContainerNumSlots(bag) do
          if not C.GetContainerItemInfo(bag, slot) then C.PickupContainerItem(bag, slot) return end
        end
      end
    end
  end

  -- the title line's icons: large enough and far enough apart to hit easily (the owner, 19 Dec)
  local ICON, ICON_GAP = 22, 14
  local function iconButton(parent, texture, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ICON, ICON)
    b:SetHitRectInsets(-4, -4, -4, -4)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture(texture)
    b.icon:SetVertexColor(0.85, 0.87, 0.9)
    b.on = b:CreateTexture(nil, "BACKGROUND")
    b.on:SetPoint("TOPLEFT", -3, 3) b.on:SetPoint("BOTTOMRIGHT", 3, -3)
    b.on:SetColorTexture(0.357, 0.584, 0.925, 0.35)
    b.on:Hide()
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(tip)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
  end

  local function sortBags()
    for k in pairs(recent) do recent[k] = nil end
    sortedAt = GetTime()
    o.sort()
    redraw()
  end

  local menu
  local function showMenu()
    if not menu then
      menu = CreateFrame("Frame", o.name .. "Menu", UIParent, "BackdropTemplate")
      menu:SetFrameStrata("DIALOG")
      if menu.SetBackdrop then
        menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        menu:SetBackdropColor(0.106, 0.11, 0.129, 1)
        menu:SetBackdropBorderColor(0.29, 0.306, 0.345, 1)
      end
      menu:SetSize(160, 30)
      menu.row = CreateFrame("Button", nil, menu)
      menu.row:SetPoint("TOPLEFT", 1, -4) menu.row:SetPoint("TOPRIGHT", -1, -4)
      menu.row:SetHeight(22)
      menu.row.text = menu.row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      menu.row.text:SetPoint("LEFT", 10, 0)
      menu.row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
      menu.row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
      menu.row:SetScript("OnClick", function() db().locked = not db().locked menu:Hide() end)
      menu:SetScript("OnUpdate", function(self)
        if (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) and not self:IsMouseOver() then self:Hide() end
      end)
      tinsert(UISpecialFrames, o.name .. "Menu")
    end
    ns.UI.font(menu.row.text)
    menu.row.text:SetText((db().locked and "|TInterface\\Buttons\\UI-CheckBox-Check:14:14|t " or "") .. "Lock position")
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s + 4, y / s - 4)
    menu:Show()
  end

  local function build()
    local U = ns.UI
    win = U.box(UIParent, 0.086, 0.102, 0.133, 0.165, 0.188, 0.251)
    _G[o.name] = win
    tinsert(UISpecialFrames, o.name)
    win:SetWidth(PAD * 2 + FULL)
    win:SetScale(size())
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta) if IsControlKeyDown() then setSize(size() + delta * 0.05) end end)
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:Hide()
    local p = db().pos
    if p then win:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
    else win:SetPoint(o.pos[1], UIParent, o.pos[1], o.pos[2], o.pos[3]) end

    -- the title line: drag it to move the window, right-click it to lock it
    local head = CreateFrame("Frame", nil, win)
    head:SetPoint("TOPLEFT", PAD, -PAD) head:SetPoint("TOPRIGHT", -PAD, -PAD)
    head:SetHeight(26)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() if not db().locked then win:StartMoving() end end)
    head:SetScript("OnDragStop", function()
      win:StopMovingOrSizing()
      local point, _, rel, x, y = win:GetPoint()
      db().pos = { point, rel, x, y }
    end)
    head:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then showMenu() end end)
    win.title = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    win.title:SetPoint("LEFT", 0, 0)
    U.font(win.title, false, true)
    win.title:SetText(WHITE .. o.title .. "|r")
    -- the bag and close icons are BetterBags' own (MIT, Media/Bags/LICENSE-BetterBags.txt), the sort arrows Tabler's
    -- (MIT, sort.png) and the old key Lucide's (ISC, key.png), the owner's picks of 19 Dec: one size, one stroke
    -- and one colour
    local ICONS = "Interface\\AddOns\\MuufoAH\\Media\\Bags\\"
    win.close = iconButton(head, ICONS .. "close.png", "Close", function() win:Hide() if o.closed then o.closed() end end)
    win.close:SetPoint("RIGHT", 0, 0)
    win.bagsButton = iconButton(head, ICONS .. "bags.png", o.bagsTip,
      function() db().byBag = not db().byBag draw() end)
    win.bagsButton:SetPoint("RIGHT", win.close, "LEFT", -ICON_GAP, 0)
    -- the keys: a key with their number beside the broom (the owner, 19 Dec: an icon in place of the grey line,
    -- then up here); a click shows them or hides them
    local k = CreateFrame("Button", nil, head)
    k:SetSize(ICON, ICON)
    k:SetHitRectInsets(-4, -4, -4, -4)
    k.lit = k:CreateTexture(nil, "BACKGROUND")
    k.lit:SetPoint("TOPLEFT", -2, 2) k.lit:SetPoint("BOTTOMRIGHT", 2, -2)
    k.lit:SetColorTexture(0.357, 0.584, 0.925, 0.35)
    k.icon = k:CreateTexture(nil, "ARTWORK")
    k.icon:SetAllPoints()
    k.icon:SetTexture(ICONS .. "key.png")
    k.count = k:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    k.count:SetPoint("BOTTOMRIGHT", 3, -1)
    local kpath = GameFontHighlight:GetFont()
    k.count:SetFont(ns.Opt().font or kpath, 11, "THICKOUTLINE")
    k:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    k:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
    k:SetScript("OnClick", function() db().showKeys = not db().showKeys draw() end)
    k:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(db().showKeys and "Keys: shown · click to hide" or "Keys: hidden · click to show")
      GameTooltip:Show()
    end)
    k:SetScript("OnLeave", function() GameTooltip:Hide() end)
    k:SetShown(o.keyring)
    win.keysButton = k
    k:SetPoint("RIGHT", win.bagsButton, "LEFT", -ICON_GAP, 0)
    -- the broom first of the icons (the owner, 19 Dec)
    win.broom = iconButton(head, ICONS .. "sort.png", o.sortTip, sortBags)
    win.broom:SetPoint("RIGHT", o.keyring and k or win.bagsButton, "LEFT", -ICON_GAP, 0)

    -- the search box
    local search = CreateFrame("EditBox", nil, win, "BackdropTemplate")
    if search.SetBackdrop then
      search:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
      search:SetBackdropColor(0.055, 0.063, 0.082, 1)
      search:SetBackdropBorderColor(0.18, 0.21, 0.27, 1)
    end
    search:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
    search:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -8)
    search:SetHeight(24)
    search:SetAutoFocus(false)
    search:SetFontObject(GameFontHighlightSmall)
    search:SetTextInsets(24, 26, 0, 0)
    local glass = search:CreateTexture(nil, "OVERLAY")
    glass:SetSize(14, 14)
    glass:SetPoint("LEFT", 6, 0)
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    search.hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    search.hint:SetPoint("LEFT", 24, 0)
    search.hint:SetText("Search")
    -- a small x that empties the search, as in the main window
    local clear = CreateFrame("Button", nil, search)
    clear:SetSize(16, 16)
    clear:SetPoint("RIGHT", -6, 0)
    clear.tex = clear:CreateTexture(nil, "ARTWORK")
    clear.tex:SetAllPoints()
    clear.tex:SetTexture("Interface\\Buttons\\UI-StopButton")
    clear.tex:SetDesaturated(true)
    clear.tex:SetVertexColor(0.6, 0.62, 0.66)
    clear:SetScript("OnEnter", function(self) self.tex:SetVertexColor(0.95, 0.95, 0.97) end)
    clear:SetScript("OnLeave", function(self) self.tex:SetVertexColor(0.6, 0.62, 0.66) end)
    clear:SetScript("OnClick", function() search:SetText("") search:ClearFocus() end)
    clear:Hide()
    search.clear = clear
    search:SetScript("OnTextChanged", function(self)
      self.hint:SetShown(self:GetText() == "")
      self.clear:SetShown(self:GetText() ~= "")
      redraw()
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    win.search = search

    content = CreateFrame("Frame", nil, win)
    content:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -10)
    content:SetWidth(FULL)
    content:SetHeight(10)

    -- the free space squares
    local function freeTile(reagent)
      local t = CreateFrame("Button", nil, content, "BackdropTemplate")
      t:SetSize(TILE_W, SLOT)
      if t.SetBackdrop then
        t:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        t:SetBackdropColor(0.137, 0.157, 0.22, 1)
        t:SetBackdropBorderColor(0.227, 0.255, 0.322, 1)
      end
      t:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
      t:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
      t.icon = t:CreateTexture(nil, "ARTWORK")
      t.icon:SetSize(16, 16)
      t.icon:SetPoint("LEFT", 9, 0)
      t.icon:SetTexture(ICONS .. (reagent and "reagentbag.png" or "bags.png"))
      t.icon:SetVertexColor(0.55, 0.565, 0.6)
      -- the number in the addon's font, beside the icon
      t.count = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      t.count:SetPoint("LEFT", t.icon, "RIGHT", 6, 0)
      local path, _, _ = GameFontHighlight:GetFont()
      t.count:SetFont(ns.Opt().font or path, 14, "THICKOUTLINE")
      local function drop() dropIntoFree(reagent) end
      t:SetScript("OnClick", drop)
      t:SetScript("OnReceiveDrag", drop)
      t:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText((reagent and "Reagent bag" or o.title) .. ": " .. (self.n or 0) .. " free")
        GameTooltip:AddLine("Drop an item here to put it in the first free slot.", 0.55, 0.56, 0.6, true)
        GameTooltip:Show()
      end)
      t:SetScript("OnLeave", function() GameTooltip:Hide() end)
      t:Hide()
      return t
    end
    win.freeTiles = { bags = freeTile(false), reagent = freeTile(true) }

    -- the foot: money
    local foot = CreateFrame("Frame", nil, win)
    foot:SetPoint("BOTTOMLEFT", PAD, 8) foot:SetPoint("BOTTOMRIGHT", -PAD, 8)
    foot:SetHeight(22)
    local line = foot:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.165, 0.188, 0.251, 1)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, 0) line:SetPoint("TOPRIGHT", 0, 0)
    foot.money = foot:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    foot.money:SetPoint("BOTTOMRIGHT", 0, 2)
    win.foot = foot
    if o.built then o.built(win, foot) end

    -- the real bags at the side, while the bag button is on
    side = U.box(win, 0.086, 0.102, 0.133, 0.165, 0.188, 0.251)
    side:SetWidth(SLOT + 14)
    side:SetPoint("TOPRIGHT", win, "TOPLEFT", -4, 0)
    side.bags = {}
    side:Hide()

    win:SetScript("OnShow", function() scan() draw() end)
    win:SetScript("OnHide", function()
      win.search:ClearFocus()
      if menu then menu:Hide() end
      if o.hidden then o.hidden() end
    end)
    makeButtons()
  end

  local function open() if not win then build() end win:Show() end
  local function close() if win then win:Hide() end end
  local W = {
    open = open, close = close, scan = scan, redraw = redraw, makeButtons = makeButtons, build = build,
    frame = function() return win end,
    shown = function() return win and win:IsShown() end,
    -- a recent item leaves Recent Items after two minutes even with nothing else happening
    tick = function()
      if not (win and win:IsShown()) or db().byBag then return end
      for _, r in pairs(recent) do
        if time() - r[1] >= RECENT then redraw() return end
      end
    end,
  }
  windows[#windows + 1] = W
  return W
end

-- The bags --------------------------------------------------------------------------------------------------------

-- A warlock's soul shards at the foot of the bags, on the left (the owner, 31 Dec 2026): yellow at three or fewer,
-- red with none. Nothing of it for any other class.
local SHARD, FEW_SHARDS = 6265, 3
local function drawShards(win)
  local s = win.shards
  if not s then return end
  local n = ((C_Item and C_Item.GetItemCount) or GetItemCount)(SHARD) or 0
  ns.UI.font(s.count, true)
  s.count:SetText((n == 0 and "|cffef6b5f" or n <= FEW_SHARDS and "|cffffd24a" or WHITE) .. n .. "|r")
end

local bags = Window({
  name = "MuufoBags", title = "Bags", db = db, bags = carried, recent = true, keyring = true, reagent = true,
  pos = { "BOTTOMRIGHT", -90, 110 }, sortTip = "Sort the bags", bagsTip = "Show the bags",
  sort = function()
    local sort = (C and C.SortBags) or SortBags
    if sort then sort() end
  end,
  bagName = function(bag)
    return bag == 0 and (BACKPACK_TOOLTIP or "Backpack") or (bag == KEYRING and "Keyring")
      or (C.GetBagName and C.GetBagName(bag)) or ("Bag " .. bag)
  end,
  built = function(win, foot)
    if select(2, UnitClass("player")) ~= "WARLOCK" then return end
    local f = CreateFrame("Frame", nil, foot)
    f:SetSize(60, 18)
    f:SetPoint("BOTTOMLEFT", 0, 0)
    f:EnableMouse(true)
    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(SHARD)
      or "Interface\\Icons\\INV_Misc_Gem_Amethyst_02")
    f.count = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.count:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    f:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
      GameTooltip:SetText("Soul Shards in your bags")
      GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.shards = f
  end,
  drawn = drawShards,
  bagIcon = function(bag)
    return bag == 0 and "Interface\\Buttons\\Button-Backpack-Up"
      or bag == KEYRING and "Interface\\Icons\\INV_Misc_Key_03"
      or (C.ContainerIDToInventoryID and GetInventoryItemTexture("player", C.ContainerIDToInventoryID(bag)))
      or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag" -- an empty bag slot
  end,
  -- a bag taken off or put on by its slot among what you wear: not the backpack or the keyring
  bagPick = function(bag)
    if bag == 0 or bag == KEYRING or not C.ContainerIDToInventoryID then return end
    local inv = C.ContainerIDToInventoryID(bag)
    if CursorHasItem() then PutItemInBag(inv) else PickupBagFromSlot(inv) end
  end,
  bagTip = function(bag)
    if bag == 0 then
      GameTooltip:SetText(BACKPACK_TOOLTIP or "Backpack")
    elseif bag == KEYRING then
      GameTooltip:SetText("Keyring")
    elseif C.ContainerIDToInventoryID then
      GameTooltip:SetInventoryItem("player", C.ContainerIDToInventoryID(bag))
    end
  end,
})

-- The bank ---------------------------------------------------------------------------------------------------------

local function bankDb()
  MuufoAHDB.bank = MuufoAHDB.bank or {}
  return MuufoAHDB.bank
end

-- WoW Forever's bank tabs are bag slots (EllesmereUIBags' notes): the first tab is the bank itself, every other
-- holds the bag put in it, kept as an item in the container Characterbanktab at the tab's place; a tab bought and
-- left empty has no room
local BAG_HOLDER = Enum and Enum.BagIndex and Enum.BagIndex.Characterbanktab
local FIRST_TAB = Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1
local function tabPlace(bag)
  if BAG_HOLDER and FIRST_TAB and bag >= FIRST_TAB then return bag - FIRST_TAB + 1 end
end
local function bankBag(bag) -- the bag in a tab, or nil (the bank itself, an empty tab)
  local place = tabPlace(bag)
  if place and place >= 2 then return C.GetContainerItemInfo(BAG_HOLDER, place), place end
end

local function tabOf(bag)
  for i, t in ipairs(bankTabs() or {}) do
    if t.ID == bag then return t, i end
  end
end

-- the next tab to buy and its price, while there is one
local function nextTab()
  if not (C_Bank and C_Bank.FetchNextPurchasableBankTabData and BANK_CHAR) then return end
  local ok, data = pcall(C_Bank.FetchNextPurchasableBankTabData, BANK_CHAR)
  if ok then return data end
end

local function closeBank()
  if C_Bank and C_Bank.CloseBankFrame then C_Bank.CloseBankFrame() elseif CloseBankFrame then CloseBankFrame() end
end

local bank
local atBank = false -- between the bank opening and closing, whether our window shows or not

-- our bank window hidden (its X, Escape) ends the visit, as closing the game's bank does: else the bank stays open
-- unseen and a right-click in the bags puts the item back in it. A moment later, never inside the hiding itself
-- (Escape hides it from the game's own code: BetterBags' notes)
local function leaveBank()
  if not atBank then return end
  C_Timer.After(0, function() if atBank then closeBank() end end)
end

local function updateBuy(win)
  local buy = win.buy
  if not buy then return end
  local data = nextTab()
  if not InCombatLockdown() then buy:SetShown(data ~= nil) end
  if data then
    local cost = data.tabCost or data.cost
    buy:SetText("Buy a bank tab" .. (cost and ("  " .. ns.Money(cost)) or ""))
    if not InCombatLockdown() then buy:SetWidth(buy:GetTextWidth() + 30) end
  end
  win.foot.allTabs:SetShown(data == nil)
end

bank = Window({
  name = "MuufoBank", title = "Bank", db = bankDb, bags = bankBags, recent = false, keyring = false, reagent = false,
  pos = { "TOPLEFT", 60, -120 }, sortTip = "Sort the bank", bagsTip = "Show the bank tabs",
  sort = function()
    if C.SortBank and BANK_CHAR then C.SortBank(BANK_CHAR)
    elseif C.SortBankBags then C.SortBankBags()
    elseif SortBankBags then SortBankBags() end
  end,
  bagName = function(bag)
    local place = tabPlace(bag)
    if place == 1 then return "Bank" end
    local info = bankBag(bag)
    if info then return nameOf(info) end
    if place then return "Empty bag slot" end
    local t, i = tabOf(bag)
    if t then return (t.name and t.name ~= "" and t.name) or ("Tab " .. i) end
    return bag == (BANK_CONTAINER or -1) and "Bank" or (C.GetBagName and C.GetBagName(bag)) or ("Bag " .. bag)
  end,
  bagIcon = function(bag)
    local place = tabPlace(bag)
    if place == 1 then return "Interface\\Icons\\INV_Misc_Bag_10_Blue" end
    local info = bankBag(bag)
    if info then return info.iconFileID end
    if place then return "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag" end
    local t = tabOf(bag)
    if t then return t.icon end
    return bag == (BANK_CONTAINER or -1) and "Interface\\Icons\\INV_Misc_Bag_10"
      or (C.ContainerIDToInventoryID and GetInventoryItemTexture("player", C.ContainerIDToInventoryID(bag)))
  end,
  bagTip = function(bag)
    local info, place = bankBag(bag)
    if info then GameTooltip:SetBagItem(BAG_HOLDER, place) return end
    local place1 = tabPlace(bag)
    GameTooltip:SetText(place1 == 1 and "Bank" or place1 and "Empty bag slot: drop a bag here" or "Bank")
  end,
  -- a bag taken out of its tab or put in one, as the game's own bank does (the owner, 19 Dec: where are my bags)
  bagPick = function(bag)
    local place = tabPlace(bag)
    if place and place >= 2 then C.PickupContainerItem(BAG_HOLDER, place) end
  end,
  -- buying a tab is the game's own button (a purchase only the game may start): it asks before it buys
  built = function(win, foot)
    foot.allTabs = foot:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    foot.allTabs:SetPoint("BOTTOMLEFT", 0, 2)
    ns.UI.font(foot.allTabs, true)
    foot.allTabs:SetText(GREY .. "Every bank tab bought|r")
    foot.allTabs:Hide()
    if not (BANK_CHAR and C_Bank) then return end
    local ok, buy = pcall(CreateFrame, "Button", "MuufoBankBuy", foot,
      "BankPanelPurchaseButtonScriptTemplate, UIPanelButtonTemplate")
    if not ok or not buy then return end
    buy:SetAttribute("overrideBankType", BANK_CHAR)
    buy:SetHeight(22)
    buy:SetPoint("BOTTOMLEFT", 0, 0)
    buy:Hide()
    win.buy = buy
  end,
  drawn = updateBuy,
  hidden = leaveBank,
})

-- the game's own bank window stays open behind ours, unseen: its panel keeps telling the game where a
-- right-clicked item goes
local hiddenParent = CreateFrame("Frame")
hiddenParent:Hide()
local function hideGameBank()
  if bankDb().off or not BankFrame or InCombatLockdown() then return end
  BankFrame:SetParent(hiddenParent)
end

-- Opening and closing ----------------------------------------------------------------------------------------------

local lastToggle
local function toggle()
  -- the game can ask twice in one keypress (all bags, then the backpack): once is enough
  local now = GetTime()
  if lastToggle == now then return end
  lastToggle = now
  if bags.shown() then bags.close() else bags.open() end
end
ns.BagsToggle = toggle

-- the game's own bag windows stay hidden; its bank bags are left alone
local function hideGameBags()
  if ContainerFrameCombinedBags then ContainerFrameCombinedBags:SetParent(hiddenParent) end
  local mine = {}
  for _, bag in ipairs(carried()) do mine[bag] = true end
  if REAGENT_BAG then mine[REAGENT_BAG] = true end
  for i = 1, (NUM_CONTAINER_FRAMES or 13) do
    local f = _G["ContainerFrame" .. i]
    if f and not f.muufoHooked then
      f.muufoHooked = true
      f:HookScript("OnShow", function(self) if mine[self:GetID()] then self:Hide() end end)
    end
  end
end

-- opening a merchant, the bank, the mail, the auction house or a trade opens the bags; closing it closes them
-- a banker who opens the bank with no talk first is a CharacterBanker (BetterBags' notes, WoW Forever)
local OPENS, BANKERS = {}, {}
if Enum and Enum.PlayerInteractionType then
  for _, name in ipairs({ "Merchant", "Banker", "CharacterBanker", "MailInfo", "Auctioneer", "TradePartner",
    "GuildBanker" }) do
    local t = Enum.PlayerInteractionType[name]
    if t then OPENS[t] = true end
  end
  for _, name in ipairs({ "Banker", "CharacterBanker" }) do
    local t = Enum.PlayerInteractionType[name]
    if t then BANKERS[t] = true end
  end
end

-- what the bank holds, { [item] = how many }, read from its own slots; nil away from it or before the game has it
function ns.BankCounts()
  if not atBank then return end
  local out, slots = {}, 0
  for _, bag in ipairs(bankBags()) do
    local n = C.GetContainerNumSlots(bag) or 0
    slots = slots + n
    for slot = 1, n do
      local info = C.GetContainerItemInfo(bag, slot)
      if info and info.itemID then out[info.itemID] = (out[info.itemID] or 0) + (info.stackCount or 1) end
    end
  end
  if slots > 0 then return out end
end
local function bankSeen() if atBank and ns.BankSeen then ns.BankSeen() end end

local function bankOpen()
  atBank = true
  bankSeen()
  C_Timer.After(0.5, bankSeen) -- the slots may come a moment after the bank
  if bankDb().off then return end
  bank.scan()
  bank.open()
end

local function bankClosed()
  atBank = false
  bank.close()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("ITEM_LOCK_CHANGED")
ev:RegisterEvent("BAG_UPDATE_COOLDOWN")
ev:RegisterEvent("PLAYER_MONEY")
ev:RegisterEvent("QUEST_ACCEPTED")
ev:RegisterEvent("QUEST_REMOVED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
for _, e in ipairs({ "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
  "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BANK_TABS_CHANGED", "BANK_TAB_SETTINGS_UPDATED",
  "PLAYERBANKSLOTS_CHANGED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg)
  if not MuufoAHDB then return end
  if event == "PLAYER_LOGIN" then
    hideGameBags()
    hideGameBank()
    hooksecurefunc("ToggleAllBags", toggle)
    if ToggleBackpack then hooksecurefunc("ToggleBackpack", toggle) end
    if MainMenuBarBackpackButton then MainMenuBarBackpackButton:SetScript("OnClick", toggle) end
    bags.build()
    bank.build()
    bags.scan()
  elseif event == "BAG_UPDATE_DELAYED" then
    bags.scan()
    bags.redraw()
    bank.redraw()
    bankSeen()
  elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
    if OPENS[arg] then bags.open() end
    if BANKERS[arg] then bankOpen() end
  elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
    if OPENS[arg] then bags.close() end
    if BANKERS[arg] then bankClosed() end
  elseif event == "BANKFRAME_OPENED" then
    bags.open() -- whichever way the bank opened, the game says so here too
    bankOpen()
  elseif event == "BANKFRAME_CLOSED" then
    bankClosed()
  elseif event == "PLAYER_REGEN_ENABLED" then
    bags.makeButtons() -- slots of a bag put on during a fight
    bags.redraw()
    bank.redraw()
  else
    bags.redraw()
    bank.redraw()
    if event == "PLAYERBANKSLOTS_CHANGED" or event == "BANK_TABS_CHANGED" then bankSeen() end
  end
end)

C_Timer.NewTicker(10, function() bags.tick() end)

SLASH_MUUFOBAGS1 = "/muubags"
SlashCmdList.MUUFOBAGS = function(msg)
  msg = (msg or ""):lower()
  local onOff = msg:match("^bank%s+(%a+)")
  if onOff == "off" or onOff == "on" then
    bankDb().off = onOff == "off" or nil
    print("|cff5b95ecMuufo Moolah|r bank: " .. (bankDb().off and "the game's own bank after /reload"
      or "Muufo's bank after /reload"))
    return
  end
  local pct = tonumber(msg:match("(%d+)"))
  if pct then
    setSize(pct / 100)
    print("|cff5b95ecMuufo Moolah|r bags " .. math.floor(size() * 100 + 0.5) .. "%")
  else
    -- as /muuguild: the size now and how to change it (B opens the bags)
    print("|cff5b95ecMuufo Moolah|r bags " .. math.floor(size() * 100 + 0.5) .. "% · /muubags 110 to change it ("
      .. math.floor(SIZE_MIN * 100) .. "-" .. math.floor(SIZE_MAX * 100) .. ") · /muubags bank off: the game's bank")
  end
end
