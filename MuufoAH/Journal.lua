-- The Journal tab of the Muufo Moolah window: what drops where in the dungeons and raids that are in WoW Forever now,
-- and the recipes that drop there. /muuj. The loot comes from JournalData.lua (made from AtlasLoot Forever's tables
-- by tools/journal_db.py); what drops from a boss and is not in it yet is kept here the first time it is looted.
-- It is built inside the Best crafts window (Crafts.lua), which hands it its helpers through ns.UI.
local _, ns = ...

local GREEN, GREY, WHITE = "|cff5fd068", "|cff8b9099", "|cffe4e6ea"
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t" -- the game's font has no check mark
local CELL_H = 38
local MAX_CELLS = 40
local RECIPE_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
local QUEST_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
local QUESTS = "Quests" -- the row under Trash that holds a dungeon's quest items
local RECIPES = "Recipes" -- the row under Trash with every recipe that drops in the dungeon (they stay at their boss)
local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local J                        -- the tab's frame
local mode = "d"               -- "d" dungeons, "r" raids, "recipes"
local query = ""
local view = {}                -- what the search leaves of the chosen mode, see buildView
local sel = { d = {}, r = {}, recipes = {} } -- per mode: inst / boss, or prof / recipe
local off = { a = 0, b = 0, c = 0 }

-- The data ---------------------------------------------------------------------------------------------------

local function seen() MuufoAHDB.journalSeen = MuufoAHDB.journalSeen or {} return MuufoAHDB.journalSeen end

-- a boss's drops: the list's, then what the list lacks and was looted from this boss: an epic that binds when
-- picked up at once (that is his own loot), anything else after two of his kills (a random drop seldom comes twice
-- from the same boss; his own loot does)
local function dropsOf(inst, boss)
  local extra = seen()[inst[1] .. "|" .. boss[1]]
  if not extra then return boss[3] end
  local out, have = {}, {}
  for _, id in ipairs(boss[3]) do out[#out + 1] = id have[id] = true end
  for id, v in pairs(extra) do
    if not have[id] and type(v) == "table" and (v.sure or (v.n or 0) >= 2) then out[#out + 1] = id end
  end
  return out
end

local function nameOf(id) return ns.ItemName(id) or ("item " .. id) end

local function colorOf(id)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[ns.ItemQuality(id)]
  return c and c.hex or WHITE
end

-- the profession of a recipe item, or nil for any other item
local function recipeProf(id)
  if not instant then return nil end
  local _, _, subType, _, _, classID = instant(id)
  if classID == RECIPE_CLASS then return subType end
end

local function isQuest(id)
  return instant and select(6, instant(id)) == QUEST_CLASS
end

-- "Plans: Protector's Gloves" -> "Protector's Gloves"
local function recipeTarget(id)
  local n = nameOf(id)
  return n:match("^[^:]+:%s*(.+)$") or n
end

-- the item a recipe makes, by its name (nil for an enchant, which makes none)
local byName
local function madeBy(id)
  if not byName then
    byName = {}
    local function add(list)
      for item, e in pairs(list or {}) do
        local n = e:sub(2):lower()
        if not n:find(":") and not byName[n] then byName[n] = item end
      end
    end
    add(ns.ITEM_NAMES)
    add(MuufoAHDB.names)
  end
  return byName[recipeTarget(id):lower()]
end

-- the characters that know a recipe, by the name of what it teaches
local function knownBy(id)
  local want = recipeTarget(id):lower()
  local out = {}
  for char, profs in pairs(MuufoAHDB.recipes or {}) do
    local found
    for _, list in pairs(profs) do
      for _, r in pairs(list) do
        if r.name and r.name:lower() == want then found = true break end
      end
      if found then break end
    end
    if found then out[#out + 1] = char:match("^[^-]+") end
  end
  table.sort(out)
  return out
end

-- every recipe that drops, by profession: { prof = { { id, sources = { "Boss · Dungeon", ... } } } }
local recipes, recipeByID
local function buildRecipes()
  recipes = {}
  local byID = {}
  recipeByID = byID
  for _, inst in ipairs(ns.JOURNAL or {}) do
    for _, boss in ipairs(inst[5]) do
      for _, id in ipairs(dropsOf(inst, boss)) do
        local prof = recipeProf(id)
        if prof then
          local e = byID[id]
          if not e then
            e = { id = id, sources = {} }
            byID[id] = e
            recipes[prof] = recipes[prof] or {}
            table.insert(recipes[prof], e)
          end
          e.sources[#e.sources + 1] = boss[1] .. " · " .. inst[2]
        end
      end
    end
  end
  -- and those from no dungeon or raid (a quest, a reputation): where they come from instead of a boss
  for id, from in pairs(ns.JOURNAL_OTHER or {}) do
    local prof = recipeProf(id)
    if prof and not byID[id] then
      byID[id] = { id = id, sources = { from } }
      recipes[prof] = recipes[prof] or {}
      table.insert(recipes[prof], byID[id])
    end
  end
  for _, list in pairs(recipes) do
    table.sort(list, function(a, b) return nameOf(a.id) < nameOf(b.id) end)
  end
end

-- where a recipe comes from ("Boss · Dungeon", or a quest or reputation), for the Prices tab; nil when the Journal
-- has it from nowhere
function ns.RecipeSources(id)
  if not recipes then buildRecipes() end
  local e = recipeByID and recipeByID[id]
  return e and e.sources
end

-- the recipe that makes an item, and where that recipe comes from, for the Prices tab; nil when the Journal has
-- no recipe for it (a trainer's, or a world drop)
local recipeOf, recipeByName
function ns.RecipeFor(made)
  if not recipes then buildRecipes() end
  if not recipeOf then
    recipeOf = {}
    for id, e in pairs(recipeByID or {}) do
      local m = madeBy(id)
      if m and not recipeOf[m] then recipeOf[m] = e end
    end
  end
  local e = recipeOf[made]
  if e then return e.id, e.sources end
  -- not from the Journal: the game's recipe item of that name, its source unknown here
  if not recipeByName then
    recipeByName = {}
    for item, n in pairs(ns.ITEM_NAMES or {}) do
      local target = n:sub(2):match("^%a+:%s*(.+)$")
      if target and n:sub(2):match("^(%a+):") ~= "Quest" then recipeByName[target:lower()] = recipeByName[target:lower()] or item end
    end
  end
  local name = ns.ItemName and ns.ItemName(made)
  local rid = name and recipeByName[name:lower()]
  if rid and recipeProf(rid) then return rid, nil end
end

-- where an item drops, for the tooltip with Shift: { { boss, dungeon or raid }, ... } (bosses first, then trash),
-- from the Journal's lists and what was seen dropping; nil when it drops in none
local dropIndex
function ns.ItemSources(id)
  if not dropIndex then
    dropIndex = {}
    for _, inst in ipairs(ns.JOURNAL or {}) do
      for _, boss in ipairs(inst[5]) do
        for _, item in ipairs(dropsOf(inst, boss)) do
          local list = dropIndex[item]
          if not list then list = {} dropIndex[item] = list end
          local trash = boss[1] == "Trash" or boss[1] == "Boss unknown"
          table.insert(list, trash and #list + 1 or 1, { boss[1], inst[2], trash })
        end
      end
    end
    -- what drops is learnt while playing: the index is built again after a while
    C_Timer.After(300, function() dropIndex = nil end)
  end
  return dropIndex[id]
end

-- The search -------------------------------------------------------------------------------------------------

local function low(s) return (s or ""):lower() end

local function itemHit(id, q)
  if low(nameOf(id)):find(q, 1, true) then return true end
  if ns.KindMatch(id, q) then return true end
  if recipeProf(id) then
    local made = madeBy(id)
    if made and ns.KindMatch(made, q) then return true end
  end
  return false
end

-- Dungeons and raids: { { inst, bosses = { { boss, items = { ids } } } } }; a search keeps a whole dungeon when
-- its name has the text, a whole boss when his does, else the items that have it in their name or kind. The quest
-- items of a dungeon leave its bosses and trash for one row of their own, Quests, under Trash.
-- Recipes: { { prof, items = { entries } } }
local function buildView()
  local q = low(query):gsub("^%s+", ""):gsub("%s+$", "")
  view = {}
  if mode == "recipes" then
    if not recipes then buildRecipes() end
    local profs = {}
    for prof in pairs(recipes) do profs[#profs + 1] = prof end
    table.sort(profs)
    for _, prof in ipairs(profs) do
      local items = {}
      local whole = q == "" or low(prof):find(q, 1, true)
      for _, e in ipairs(recipes[prof]) do
        if whole or itemHit(e.id, q) then items[#items + 1] = e end
      end
      if #items > 0 then view[#view + 1] = { prof = prof, items = items } end
    end
    return
  end
  for _, inst in ipairs(ns.JOURNAL or {}) do
    if inst[3] == mode then
      local bosses, questIDs, questHits, recipeIDs, recipeHits = {}, {}, {}, {}, {}
      local wholeInst = q == "" or low(inst[2]):find(q, 1, true)
      local wholeQuests = wholeInst or low(QUESTS):find(q, 1, true)
      local wholeRecipes = wholeInst or low(RECIPES):find(q, 1, true)
      for _, boss in ipairs(inst[5]) do
        local drops = {}
        local wholeBoss = wholeInst or low(boss[1]):find(q, 1, true)
        for _, id in ipairs(dropsOf(inst, boss)) do
          if recipeProf(id) and not recipeIDs[id] then
            recipeIDs[id] = true
            if wholeRecipes or wholeBoss or itemHit(id, q) then recipeHits[#recipeHits + 1] = id end
          end
          if isQuest(id) then
            -- below, under Quests
          elseif boss[1] == "Trash" and recipeProf(id) then
            -- Trash's recipes are only under Recipes
          else
            drops[#drops + 1] = id
          end
          if isQuest(id) and not questIDs[id] then
            questIDs[id] = true
            if wholeQuests or wholeBoss or itemHit(id, q) then questHits[#questHits + 1] = id end
          end
        end
        if #drops == 0 then -- only quest items or trash recipes: under Quests and Recipes
        elseif wholeBoss then
          bosses[#bosses + 1] = { boss = boss, items = drops }
        else
          local items = {}
          for _, id in ipairs(drops) do if itemHit(id, q) then items[#items + 1] = id end end
          if #items > 0 then bosses[#bosses + 1] = { boss = boss, items = items } end
        end
      end
      -- the bosses first, in AtlasLoot's order; then the drops of no known boss, the quest rewards, Trash, Recipes,
      -- Quests
      local function rank(name)
        if name == "Trash" then return 4 end
        if name == "Boss unknown" then return 2 end
        if name:lower():find("quest") then return 3 end
        return 1
      end
      for i, b in ipairs(bosses) do b.order = rank(b.boss[1]) * 1000 + i end
      table.sort(bosses, function(x, y) return x.order < y.order end)
      if #recipeHits > 0 then bosses[#bosses + 1] = { boss = { RECIPES, 0, recipeHits }, items = recipeHits } end
      if #questHits > 0 then bosses[#bosses + 1] = { boss = { QUESTS, 0, questHits }, items = questHits } end
      if #bosses > 0 then view[#view + 1] = { inst = inst, bosses = bosses } end
    end
  end
end

-- what is chosen, kept when the search still shows it, else the first
local function chosen()
  local s = sel[mode]
  local a
  for _, v in ipairs(view) do
    if (v.inst and v.inst[1] == s.a) or (v.prof and v.prof == s.a) then a = v break end
  end
  a = a or view[1]
  s.a = a and (a.inst and a.inst[1] or a.prof) or nil
  if not a then return nil end
  local list = a.bosses or a.items
  local b
  for _, v in ipairs(list) do
    if (v.boss and v.boss[1] == s.b) or (v.id and v.id == s.b) then b = v break end
  end
  b = b or list[1]
  s.b = b and (b.boss and b.boss[1] or b.id) or nil
  return a, b
end

-- AH price: only for what can be sold there; blank for what binds when picked up
local function priceText(id)
  local unit = ns.AH(id)
  if unit then return WHITE .. ns.Money(unit) .. "|r" end
  local bind = select(14, ns.ItemInfo(id))
  if bind == nil or bind == 1 then return "" end
  return GREY .. "-|r"
end

local function itemLink(id)
  local _, l = ns.ItemInfo(id)
  if l then return l end
  return colorOf(id) .. "|Hitem:" .. id .. "::::::::::::|h[" .. nameOf(id) .. "]|h|r"
end

-- a click on an item: Shift searches it on the AH (or links it in chat), Ctrl tries it on
local function itemClick(id)
  if not id then return end
  if IsShiftKeyDown() then ns.SearchOnAH(id) return end
  if IsControlKeyDown() and DressUpItemLink then DressUpItemLink(itemLink(id)) end
end

local function tooltip(self)
  if not self.id then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(self.id)
  GameTooltip:Show()
end

-- names, icons and binds of every item in the journal, asked once a session a few at a time, so the search and
-- the prices know them
local asked
local function askAll()
  if asked or not (C_Item and C_Item.RequestLoadItemDataByID) then return end
  asked = true
  local todo = {}
  for _, inst in ipairs(ns.JOURNAL or {}) do
    for _, boss in ipairs(inst[5]) do
      for _, id in ipairs(boss[3]) do todo[#todo + 1] = id end
    end
  end
  local i = 0
  local ticker
  ticker = C_Timer.NewTicker(0.2, function()
    for _ = 1, 40 do
      i = i + 1
      if not todo[i] then ticker:Cancel() return end
      C_Item.RequestLoadItemDataByID(todo[i])
    end
  end)
end

-- The tab ----------------------------------------------------------------------------------------------------

local function header(pane, left, right)
  local U = ns.UI
  U.font(pane.hName, true) U.font(pane.hRight, true)
  pane.hName:SetText(GREY .. left .. "|r")
  pane.hRight:SetText(GREY .. (right or "") .. "|r")
end

local function pane(parent, onWheel)
  local U = ns.UI
  local p = U.box(parent, 0.102, 0.11, 0.125)
  p.hName = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  p.hName:SetPoint("TOPLEFT", 12, -8)
  p.hRight = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  p.hRight:SetPoint("TOPRIGHT", -12, -8)
  local line = p:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(0.137, 0.149, 0.169, 1)
  line:SetPoint("TOPLEFT", 1, -26)
  line:SetPoint("TOPRIGHT", -1, -26)
  line:SetHeight(1)
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(_, delta) onWheel(delta) end)
  p.rows = {}
  p.empty = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  p.empty:SetPoint("TOP", 0, -48)
  p.empty:SetWidth(200)
  return p
end

-- the Enchants tab (Enchants.lua) is made of the same panes
ns.UI.pane, ns.UI.header = pane, header

local function scroll(key, delta, total, visible)
  off[key] = math.max(0, math.min(off[key] - delta * 3, math.max(0, total - visible)))
  ns.JournalRefresh()
end

-- one item in the loot grid: icon, name, its slot and kind under it, the AH price right
local function makeCell(parent)
  local c = CreateFrame("Button", nil, parent)
  c:SetHeight(CELL_H)
  c:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  c:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.07)
  c.div = c:CreateTexture(nil, "BACKGROUND")
  c.div:SetPoint("BOTTOMLEFT", 6, 0)
  c.div:SetPoint("BOTTOMRIGHT", -6, 0)
  c.div:SetHeight(1)
  c.div:SetColorTexture(1, 1, 1, 0.06)
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetSize(26, 26)
  c.icon:SetPoint("LEFT", 8, 0)
  c.price = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  c.price:SetPoint("RIGHT", -8, 0)
  c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 1)
  c.name:SetPoint("RIGHT", c.price, "LEFT", -6, 0)
  c.name:SetJustifyH("LEFT")
  c.name:SetWordWrap(false)
  c.kind = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  c.kind:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 8, -1)
  c.kind:SetPoint("RIGHT", c.price, "LEFT", -6, 0)
  c.kind:SetJustifyH("LEFT")
  c.kind:SetWordWrap(false)
  c:SetScript("OnClick", function(self) itemClick(self.id) end)
  c:SetScript("OnEnter", tooltip)
  c:SetScript("OnLeave", function() GameTooltip:Hide() end)
  c:Hide()
  return c
end

function ns.JournalBuild(win)
  local U = ns.UI
  J = CreateFrame("Frame", nil, win)
  J:SetPoint("TOPLEFT", 16, -68)
  J:SetPoint("BOTTOMRIGHT", -16, 16)

  -- the chips: Dungeons, Raids, Recipes
  J.chips = {}
  for i, c in ipairs({ { "d", "Dungeons" }, { "r", "Raids" }, { "recipes", "Recipes" } }) do
    local b = U.flat(J, 92, c[2])
    b:SetPoint("TOPLEFT", (i - 1) * 98, 0)
    b.key, b.label = c[1], c[2]
    b:SetScript("OnClick", function(self)
      mode = self.key
      off.a, off.b, off.c = 0, 0, 0
      buildView()
      ns.JournalRefresh()
    end)
    J.chips[i] = b
  end

  J.a = pane(J, function(d) scroll("a", d, #view, J.a.visible or 1) end)
  J.a:SetPoint("TOPLEFT", 0, -36)
  J.a:SetPoint("BOTTOMLEFT")
  J.b = pane(J, function(d) scroll("b", d, J.b.total or 0, J.b.visible or 1) end)
  J.b:SetPoint("TOPLEFT", J.a, "TOPRIGHT", 12, 0)
  J.b:SetPoint("BOTTOMLEFT", J.a, "BOTTOMRIGHT", 12, 0)
  J.c = pane(J, function(d) scroll("c", d * 2, J.c.total or 0, J.c.visible or 1) end)
  J.c:SetPoint("TOPLEFT", J.b, "TOPRIGHT", 12, 0)
  J.c:SetPoint("BOTTOMRIGHT")

  for i = 1, U.MAX_ROWS do
    local a = U.row(J.a, i)
    a:SetScript("OnClick", function(self)
      if not self.key then return end
      sel[mode].a, sel[mode].b, off.b, off.c = self.key, nil, 0, 0
      ns.JournalRefresh()
    end)
    J.a.rows[i] = a
    local b = U.row(J.b, i)
    b:SetScript("OnClick", function(self)
      if not self.key then return end
      if self.id and (IsShiftKeyDown() or IsControlKeyDown()) then itemClick(self.id) return end
      sel[mode].b, off.c = self.key, 0
      ns.JournalRefresh()
    end)
    b:SetScript("OnEnter", tooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    J.b.rows[i] = b
  end
  J.cells = {}
  for i = 1, MAX_CELLS do J.cells[i] = makeCell(J.c) end

  -- the recipe chosen in Recipes
  local d = CreateFrame("Frame", nil, J.c)
  d:SetAllPoints()
  J.recipe = d
  d.icon = d:CreateTexture(nil, "ARTWORK")
  d.icon:SetSize(34, 34)
  d.icon:SetPoint("TOPLEFT", 12, -38)
  d.name = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 10, -1)
  d.name:SetPoint("RIGHT", -12, 0)
  d.name:SetJustifyH("LEFT")
  d.name:SetWordWrap(false)
  d.info = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  d.info:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -3)
  d.info:SetPoint("RIGHT", -12, 0)
  d.info:SetJustifyH("LEFT")
  -- the item the recipe makes, under the mouse: its own tooltip; Shift+click searches it on the AH
  d.hover = CreateFrame("Button", nil, d)
  d.hover:SetPoint("TOPLEFT", d.icon, "TOPLEFT")
  d.hover:SetPoint("BOTTOMRIGHT", d.icon, "BOTTOMRIGHT", 260, 0)
  d.hover:SetScript("OnEnter", function(self)
    if not d.shown then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(d.shown)
    GameTooltip:Show()
  end)
  d.hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
  d.hover:SetScript("OnClick", function() if d.shown and IsShiftKeyDown() then ns.SearchOnAH(d.shown) end end)
  d.info:SetWordWrap(false)
  -- where it comes from in a card, its AH price and who knows it in a box
  d.src = U.lineCard(d, 8)
  d.stats = U.stats(d, 2)
  d.ahButton = U.flat(d, 130, "Search on AH")
  d.ahButton:SetPoint("BOTTOMLEFT", 12, 34)
  d.ahButton:SetScript("OnClick", function() if d.id then ns.SearchOnAH(d.id) end end)
  d.chatButton = U.flat(d, 130, "Link in chat")
  d.chatButton:SetPoint("LEFT", d.ahButton, "RIGHT", 8, 0)
  d.chatButton:SetScript("OnClick", function()
    local l = d.id and itemLink(d.id)
    if l and ChatEdit_InsertLink and not ChatEdit_InsertLink(l) and ChatFrame_OpenChat then ChatFrame_OpenChat(l) end
  end)

  J.hint = J.c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  J.hint:SetPoint("BOTTOMLEFT", 12, 10)
  J.hint:SetPoint("RIGHT", -12, 0)
  J.hint:SetJustifyH("LEFT")
  J.hint:SetWordWrap(false)

  J:Hide()
  return J
end

function ns.JournalLayout(w, h)
  if not J then return end
  local U = ns.UI
  local inner = w - 32
  local aw = mode == "recipes" and 170 or 200
  local bw = mode == "recipes" and math.floor((inner - aw - 24) * 0.45) or 210
  J.a:SetWidth(aw)
  J.b:SetWidth(bw)
  local rows = math.max(1, math.min(U.MAX_ROWS, math.floor((h - 68 - 16 - 36 - 34) / U.ROW_H)))
  J.a.visible, J.b.visible = rows, rows
  local cw = inner - aw - bw - 24
  J.c.cols = cw >= 440 and 2 or 1
  J.c.cellW = math.floor((cw - 10 - (J.c.cols - 1) * 6) / J.c.cols)
  J.c.visible = math.max(1, math.min(MAX_CELLS, J.c.cols * math.floor((h - 68 - 16 - 36 - 30 - 30) / CELL_H)))
end

function ns.JournalSetQuery(text)
  query = text or ""
  off.a, off.b, off.c = 0, 0, 0
  buildView()
  ns.JournalRefresh()
end

function ns.JournalShown(shown)
  if not J then return end
  J:SetShown(shown)
  if shown then
    askAll()
    if ns.JournalAskLooks then ns.JournalAskLooks() end
    buildView()
  end
end

-- an icon, a picture by file id ({ file = id, crop = { left, right, top, bottom } }: a loading screen or the
-- dungeon journal's picture of a boss, a square from its middle) or a creature's portrait ({ display = id }: its
-- look in the game); a picture the game does not have falls back
local SCREEN_CROP = { 0.18, 0.82, 0.04, 0.96 }
local BOSS_CROP = { 0.25, 0.75, 0, 1 }
local function setIcon(tex, icon)
  tex:SetTexCoord(0, 1, 0, 1)
  if type(icon) == "table" then
    if icon.file and tex:SetTexture(icon.file) ~= false then
      local c = icon.crop or SCREEN_CROP
      tex:SetTexCoord(c[1], c[2], c[3], c[4])
      return
    end
    if icon.display and SetPortraitTextureFromCreatureDisplayID
      and pcall(SetPortraitTextureFromCreatureDisplayID, tex, icon.display) then
      return
    end
    return setIcon(tex, icon.fallback)
  end
  tex:SetTexture(icon)
end

-- a list row: icon, a name, a grey or white value right
local function fillRow(b, icon, text, right, on)
  local U = ns.UI
  U.undoHeader(b)
  U.font(b.name) U.font(b.profit, true)
  setIcon(b.icon, icon)
  b.name:SetText(text)
  b.profit:SetText(right or "")
  b.sel:SetShown(on)
  b.bar:SetShown(on)
  b:Show()
end

local INST_ICON = { d = "Interface\\Icons\\INV_Misc_Key_10", r = "Interface\\Icons\\INV_Misc_Head_Dragon_Black" }
local BOSS_ICON = "Interface\\Icons\\Achievement_Boss_General_01"
local TRASH_ICON = "Interface\\Icons\\INV_Misc_Bag_10"
local QUEST_ICON = "Interface\\GossipFrame\\AvailableQuestIcon" -- the yellow ! of the game
local RECIPE_ICON = "Interface\\Icons\\INV_Scroll_03"

-- a boss's portrait, a dungeon's is its last boss's (the game has no pictures of its own for Forever's dungeons).
-- AtlasLoot has no look for Forever's own bosses: their dungeons get an icon of their own here, and Onyxia her look.
local DISPLAY = { Onyxia = 8570 }
local INST_FALLBACK = {
  BarrowDeepsRaid = "Interface\\Icons\\Spell_Shadow_RaiseDead",
  MountHyjal = "Interface\\Icons\\Spell_Nature_Tranquility",
  OnyxiasLairNew = "Interface\\Icons\\INV_Misc_Head_Dragon_Black",
  TheHallOfThanes = "Interface\\Icons\\INV_Misc_Head_Dwarf_01",
  TheRuinsOfLordaeron = "Interface\\Icons\\Spell_Shadow_AnimateDead",
  ExcavationSiteWetlands = "Interface\\Icons\\Trade_Mining",
  TheCityOfDalaran = "Interface\\Icons\\Spell_Holy_MagicalSentry",
  TheDrownedCity = "Interface\\Icons\\Spell_Frost_SummonWaterElemental",
  TheKrolDokStronghold = "Interface\\Icons\\Ability_Warrior_DefensiveStance",
  TheAlcazPrison = "Interface\\Icons\\INV_Misc_Key_03",
  TheBlackmawHold = "Interface\\Icons\\Ability_Druid_Maul",
  ShapersTerrace = "Interface\\Icons\\Ability_Hunter_Pet_Raptor",
}
-- the look learnt in the game (see "The bosses' looks" below), by boss name
local function looks() MuufoAHDB.bossLook = MuufoAHDB.bossLook or {} return MuufoAHDB.bossLook end
local function displayOf(boss)
  local d = boss[4] or 0
  if d > 0 then return d end
  return DISPLAY[boss[1]] or looks()[boss[1]]
end
local function bossIcon(boss)
  local d = displayOf(boss)
  local icon = d and { display = d, fallback = BOSS_ICON } or BOSS_ICON
  if (boss[5] or 0) > 0 then return { file = boss[5], crop = BOSS_CROP, fallback = icon } end
  return icon
end
-- each dungeon's loading screen, by the game's file id (the community listfile of WoW's files)
local LOADSCREEN = {
  Ragefire = 131862, WailingCaverns = 131882, TheDeadmines = 131833, TheHallOfThanes = 7963781,
  TheRuinsOfLordaeron = 7963782, ShadowfangKeep = 131869, BlackfathomDeeps = 131823, TheStockade = 131870,
  ExcavationSiteWetlands = 7963777, Gnomeregan = 131841, TheCityOfDalaran = 7963775, RazorfenKraul = 131865,
  ScarletMonasteryGraveyard = 131852, ScarletMonasteryLibrary = 131852, ScarletMonasteryArmory = 131852,
  ScarletMonasteryCathedral = 131852, TheDrownedCity = 7963741, RazorfenDowns = 131864, Uldaman = 131876,
  TheKrolDokStronghold = 7963780, ["Zul'Farrak"] = 131885, Maraudon = 131850, TheAlcazPrison = 7963734,
  ["TheTempleOfAtal'Hakkar"] = 131872, BlackrockDepths = 131824, TheBlackmawHold = 7963784,
  LowerBlackrockSpire = 131825, UpperBlackrockSpire = 131825, DireMaulEast = 131835, DireMaulWest = 131835,
  DireMaulNorth = 131835, Scholomance = 131868, Stratholme = 131871, ShapersTerrace = 7963783,
  BarrowDeepsRaid = 7963774, MountHyjal = 7963778,
}
local function instIcon(inst)
  local own = INST_FALLBACK[inst[1]] or INST_ICON[inst[3]]
  for i = #inst[5], 1, -1 do
    local d = displayOf(inst[5][i])
    if d then own = { display = d, fallback = own } break end
  end
  if LOADSCREEN[inst[1]] then return { file = LOADSCREEN[inst[1]], fallback = own } end
  return own
end
local PROF_ICON = {
  Alchemy = "Interface\\Icons\\Trade_Alchemy", Blacksmithing = "Interface\\Icons\\Trade_BlackSmithing",
  Engineering = "Interface\\Icons\\Trade_Engineering", Tailoring = "Interface\\Icons\\Trade_Tailoring",
  Leatherworking = "Interface\\Icons\\Trade_LeatherWorking", Enchanting = "Interface\\Icons\\Trade_Engraving",
  Cooking = "Interface\\Icons\\INV_Misc_Food_15", ["First Aid"] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
  Fishing = "Interface\\Icons\\Trade_Fishing", Jewelcrafting = "Interface\\Icons\\INV_Misc_Gem_01",
  Book = "Interface\\Icons\\INV_Misc_Book_09", -- tomes and librams
}

function ns.JournalRefresh()
  if not (J and J:IsShown()) then return end
  local U = ns.UI
  local font = U.font
  local w, h = J:GetParent():GetWidth(), J:GetParent():GetHeight()
  ns.JournalLayout(w, h)

  for _, c in ipairs(J.chips) do
    local on = c.key == mode
    if on then U.paint(c, 0.118, 0.165, 0.251, U.ACCENT[1], U.ACCENT[2], U.ACCENT[3])
    else U.paint(c, 0.137, 0.145, 0.165, 0.231, 0.243, 0.271) end
    font(c.text)
    c.text:SetText((on and "|cffffffff" or "|cff9aa0aa") .. c.label .. "|r")
  end

  local a, b = chosen()
  local recipesMode = mode == "recipes"

  -- the first pane: dungeons, raids or professions
  header(J.a, recipesMode and "Profession" or (mode == "r" and "Raid" or "Dungeon"),
    recipesMode and "" or (mode == "r" and "Players" or "Level"))
  off.a = math.max(0, math.min(off.a, math.max(0, #view - J.a.visible)))
  for i = 1, U.MAX_ROWS do
    local row, v = J.a.rows[i], (i <= J.a.visible) and view[off.a + i] or nil
    if v then
      row.key = v.inst and v.inst[1] or v.prof
      if v.inst then
        fillRow(row, instIcon(v.inst), WHITE .. v.inst[2] .. "|r", GREY .. v.inst[4] .. "|r", v == a)
      else
        fillRow(row, (MuufoAHDB.profIcons and MuufoAHDB.profIcons[v.prof]) or PROF_ICON[v.prof] or 134400,
          WHITE .. v.prof .. "|r", GREY .. #v.items .. "|r", v == a)
      end
    else
      row.key = nil
      row:Hide()
    end
  end
  font(J.a.empty)
  J.a.empty:SetText(GREY .. (query ~= "" and "Nothing here has that in its name or kind." or "No data.") .. "|r")
  J.a.empty:SetShown(#view == 0)

  -- the second pane: bosses, or the recipes of the profession
  local list = a and (a.bosses or a.items) or {}
  J.b.total = #list
  header(J.b, recipesMode and "Recipe" or "Boss", recipesMode and "AH price" or "")
  off.b = math.max(0, math.min(off.b, math.max(0, #list - J.b.visible)))
  for i = 1, U.MAX_ROWS do
    local row, v = J.b.rows[i], (i <= J.b.visible) and list[off.b + i] or nil
    if v and v.boss then
      row.key, row.id = v.boss[1], nil
      local name = v.boss[1]
      local trash = name == "Trash" or name == QUESTS or name == RECIPES or name == "Boss unknown"
      local icon = name == QUESTS and QUEST_ICON or name == RECIPES and RECIPE_ICON or trash and TRASH_ICON
        or bossIcon(v.boss)
      fillRow(row, icon, (trash and GREY or WHITE) .. v.boss[1] .. "|r",
        GREY .. #v.items .. "|r", v == b)
    elseif v then
      row.key, row.id = v.id, v.id
      local known = #knownBy(v.id) > 0
      fillRow(row, U.itemIcon(v.id), colorOf(v.id) .. nameOf(v.id) .. "|r" .. (known and (" " .. TICK) or ""),
        priceText(v.id), v == b)
    else
      row.key, row.id = nil, nil
      row:Hide()
    end
  end
  J.b.empty:SetShown(false)

  -- the third pane: the boss's loot, or the chosen recipe
  local d = J.recipe
  font(J.hint, true)
  if recipesMode then
    for _, c in ipairs(J.cells) do c:Hide() end
    header(J.c, "Recipe", "")
    d:Show()
    local id = b and b.id
    d.id = id
    for _, child in ipairs({ d.icon, d.name, d.info, d.hover, d.ahButton, d.chatButton }) do child:SetShown(id ~= nil) end
    d.src:Hide() d.stats:Hide()
    J.hint:SetText(TICK .. GREY .. " one of your characters knows it · Shift+click: search on the AH|r")
    if not id then return end
    -- the finished item on top (the recipe is the row on the left); an enchant makes none: the recipe then
    local made = madeBy(id)
    d.shown = made or id
    d.icon:SetTexture(U.itemIcon(d.shown))
    font(d.name, false, true)
    d.name:SetText(colorOf(d.shown) .. nameOf(d.shown) .. "|r")
    font(d.info, true)
    d.info:SetText(GREY .. (made and (nameOf(id) .. " · ") or "") .. (a.prof or "") .. "|r")
    local lines, quest = {}, false
    for _, src in ipairs(b.sources) do
      local boss, inst = src:match("^(.-) · (.+)$")
      if src:find("^Quest") then quest = true end
      lines[#lines + 1] = { boss or src, inst }
    end
    d.src:ClearAllPoints()
    d.src:SetPoint("TOPLEFT", 12, -88) d.src:SetPoint("TOPRIGHT", -12, -88)
    local h = d.src:Put({ title = quest and "Comes from" or "Drops from", lines = lines, tone = "blue" })
    local price = priceText(id)
    local bop = select(14, ns.ItemInfo(id)) == 1
    local who = knownBy(id)
    d.stats:ClearAllPoints()
    d.stats:SetPoint("TOPLEFT", 12, -88 - h - 10) d.stats:SetPoint("TOPRIGHT", -12, -88 - h - 10)
    d.stats:Put({
      { "Recipe on the AH", price ~= "" and price or (GREY .. (bop and "binds when picked up" or "-") .. "|r") },
      { "Known by", #who > 0 and (GREEN .. table.concat(who, ", ") .. "|r") or (GREY .. "no one yet|r") },
    })
    return
  end

  d:Hide()
  local items = b and b.items or {}
  J.c.total = #items
  header(J.c, b and b.boss[1] or "Loot", "AH price")
  J.hint:SetText(GREY .. "Shift+click: search on the AH · Ctrl+click: try it on|r")
  local cols, cw = J.c.cols or 2, J.c.cellW or 200
  off.c = math.max(0, math.min(off.c, math.max(0, #items - J.c.visible)))
  off.c = off.c - off.c % cols
  for i, c in ipairs(J.cells) do
    local id = (i <= J.c.visible) and items[off.c + i] or nil
    if id then
      local col, line = (i - 1) % cols, math.floor((i - 1) / cols)
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", 5 + col * (cw + 6), -30 - line * CELL_H)
      c:SetWidth(cw)
      c.id = id
      c.icon:SetTexture(U.itemIcon(id))
      font(c.name) font(c.kind, true) font(c.price, true)
      -- a recipe one of your characters knows has the tick here too
      local known = recipeProf(id) and #knownBy(id) > 0
      c.name:SetText(colorOf(id) .. nameOf(id) .. "|r" .. (known and (" " .. TICK) or ""))
      c.kind:SetText(GREY .. ns.KindLabel(id) .. "|r")
      c.price:SetText(priceText(id))
      c:Show()
    else
      c.id = nil
      c:Hide()
    end
  end
end

-- What drops from a boss and is not in the list yet ----------------------------------------------------------
-- A boss is known by his GUID once he is seen as boss1-5 in a fight, or as the target or mouseover (the combat log
-- is closed to addons in this client); a loot window then tells from which creature each item came. Only green and
-- better are counted, never what any list already has under another boss or trash; when it shows under the boss is
-- dropsOf's. A recipe from any creature in a raid or dungeon goes to its Trash at once: recipes are no random loot.

local bossByName, listed, instByName
local function bosses()
  if bossByName then return bossByName end
  bossByName, listed, instByName = {}, {}, {}
  for _, inst in ipairs(ns.JOURNAL or {}) do
    instByName[low(inst[2]):gsub("^the ", "")] = inst
    for _, boss in ipairs(inst[5]) do
      bossByName[boss[1]] = bossByName[boss[1]] or { inst, boss }
      for _, id in ipairs(boss[3]) do listed[id] = true end
    end
  end
  return bossByName
end

local bossGUID = {}
-- The bosses' looks ------------------------------------------------------------------------------------------
-- AtlasLoot has no look for Forever's own bosses. The game draws a creature by its NPC id (Wowhead's npc=...),
-- through a hidden model (the ids, boss[2], from tools/boss_npcs.json): its look is read once and kept. A boss seen as the target, the mouseover or boss1-5
-- gives his look straight from the unit. Either way his portrait shows in the Journal from then on.
local reading = {}
local function readLook(name, set)
  if looks()[name] or reading[name] then return end
  -- a model of its own for each, 1 pixel off the screen's corner, gone when done
  local ok, model = pcall(CreateFrame, "PlayerModel", nil, UIParent)
  if not ok or not model then return end
  model:SetSize(1, 1)
  model:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
  if not pcall(set, model) then model:Hide() return end
  reading[name] = true
  -- the look comes once the model has loaded: asked a few times
  local tries = 0
  local function ask()
    tries = tries + 1
    local got, d = pcall(model.GetDisplayInfo, model)
    if got and type(d) == "number" and d > 0 and not (issecretvalue and issecretvalue(d)) then
      looks()[name] = d
      if J and J:IsShown() then ns.JournalRefresh() end
    elseif tries < 10 then
      C_Timer.After(0.5, ask)
      return
    end
    reading[name] = nil
    pcall(model.ClearModel, model)
    model:Hide()
  end
  C_Timer.After(0.3, ask)
end

local function note(unit)
  local ok, guid, name = pcall(function() return UnitGUID(unit), UnitName(unit) end)
  if not ok or type(guid) ~= "string" or type(name) ~= "string" then return end
  if issecretvalue and (issecretvalue(guid) or issecretvalue(name)) then return end
  if not bosses()[name] then return end
  bossGUID[guid] = name
  if not looks()[name] and (bosses()[name][2][4] or 0) == 0 then
    readLook(name, function(m) m:SetUnit(unit) end)
  end
end

-- the known NPC ids, a few a second after the Journal is first opened
local asking
local function askLooks()
  if asking then return end
  asking = true
  local todo, seenName = {}, {}
  for _, inst in ipairs(ns.JOURNAL or {}) do
    for _, boss in ipairs(inst[5]) do
      local name, npc = boss[1], boss[2] or 0
      if npc > 0 and (boss[4] or 0) == 0 and (boss[5] or 0) == 0 and not looks()[name] and not seenName[name] then
        seenName[name] = true
        todo[#todo + 1] = { name, npc }
      end
    end
  end
  local i = 0
  local function nextOne()
    i = i + 1
    local t = todo[i]
    if not t then return end
    readLook(t[1], function(m) m:SetCreature(t[2]) end)
    C_Timer.After(1.5, nextOne)
  end
  nextOne()
end
ns.JournalAskLooks = askLooks

-- the Journal's dungeon or raid the player is in now, by its name
local function hereInst()
  local name, kind = GetInstanceInfo()
  if kind ~= "party" and kind ~= "raid" or type(name) ~= "string" then return nil end
  bosses()
  name = low(name):gsub("^the ", "")
  return instByName[name]
end

local function count(key, id, source, sure)
  local s = seen()
  s[key] = s[key] or {}
  local v = s[key][id]
  if type(v) ~= "table" then v = { n = 0 } s[key][id] = v end
  local changed
  -- one kill counts once, however often its loot window opens
  if v.last ~= source then
    v.n, v.last = v.n + 1, source
    changed = v.n == 2
  end
  if sure and not v.sure then v.sure, changed = true, true end
  return changed
end

-- Bosses whose loot comes from a chest or another NPC (wowhead.com/forever object= and npc= pages, 18 Dec 2026)
local LOOT_FROM = {
  [665113] = "Del'lynar Songwood",    -- Del'lynar's Effects
  [651023] = "Sonya Darkhallow",      -- Cache of the Warden
  [673725] = "Nythus the Dreambound", -- Dreambound Cache
  [250079] = "The Wild King",         -- Valdrus Blackthorne
}
local npcName
-- the boss a loot source belongs to: one seen as a unit, a chest or NPC above, or a boss by his NPC id
local function sourceBoss(guid)
  if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return nil end
  if bossGUID[guid] then return bossGUID[guid] end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
  id = tonumber(id)
  if not id then return nil end
  if LOOT_FROM[id] then return LOOT_FROM[id] end
  if kind ~= "Creature" then return nil end
  if not npcName then
    npcName = {}
    for _, inst in ipairs(ns.JOURNAL or {}) do
      for _, boss in ipairs(inst[5]) do
        if (boss[2] or 0) > 0 then npcName[boss[2]] = boss[1] end
      end
    end
  end
  return npcName[id]
end

local watch = CreateFrame("Frame")
for _, ev in ipairs({ "LOOT_OPENED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "INSTANCE_ENCOUNTER_ENGAGE_UNIT" }) do
  pcall(watch.RegisterEvent, watch, ev)
end
watch:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_TARGET_CHANGED" then note("target") return end
  if event == "UPDATE_MOUSEOVER_UNIT" then note("mouseover") return end
  if event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then for i = 1, 5 do note("boss" .. i) end return end
  if not (GetNumLootItems and GetLootSourceInfo) then return end
  local here = hereInst()
  local changed
  for slot = 1, GetNumLootItems() do
    local link = GetLootSlotLink(slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    local quality = select(5, GetLootSlotInfo(slot))
    if id and (quality or 0) >= 2 and not listed[id] then
      local src = { GetLootSourceInfo(slot) }
      for k = 1, #src, 2 do
        local who = sourceBoss(src[k])
        local hit = who and bosses()[who]
        if hit then
          -- an epic that binds when picked up is the boss's own
          local sure = (quality or 0) >= 4 and select(14, ns.ItemInfo(link)) == 1 or recipeProf(id) ~= nil
          changed = count(hit[1][1] .. "|" .. hit[2][1], id, src[k], sure) or changed
        elseif here and recipeProf(id) then
          changed = count(here[1] .. "|Trash", id, src[k], true) or changed
        end
      end
    end
  end
  if changed then
    recipes = nil
    if J and J:IsShown() then buildView() ns.JournalRefresh() end
  end
end)
