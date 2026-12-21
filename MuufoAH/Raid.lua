-- Raid planner (the owner, 21 Dec 2026): eight groups of five, as Wowhead's raid composition tool, and under them
-- what the plan brings in WoW Forever - buffs, party buffs, raid auras and totems, debuffs and utility; what nobody
-- brings is grey. "From raid" fills the groups from the raid you are in, each player's spec remembered by name; a click on a
-- slot picks a class and a spec or changes one; a slot dragged onto another moves or swaps; "Apply to raid" moves
-- the real raid's players into the planned groups (a leader or an assistant, out of combat); "Text" gives the plan
-- as text to copy for Discord and loads one pasted in; "Picture" takes a screenshot of the plan alone.
-- /muuraid opens it.

local _, ns = ...

local PAD, GW, GAP, SLOT_H, HEAD_H, LINE_H = 12, 164, 8, 20, 18, 17
local GOLD, GREY, WHITE = "|cffe2b53a", "|cff8b9099", "|cfff3f4f6"
local GREEN, YELLOW = "|cff5fd068", "|cffffd24a"
local W = PAD * 2 + 4 * GW + 3 * GAP

local CLASSES = { "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "DRUID", "SHAMAN", "PALADIN" }
local CLASS_NAME = {
  WARRIOR = "Warrior", ROGUE = "Rogue", HUNTER = "Hunter", MAGE = "Mage", WARLOCK = "Warlock",
  PRIEST = "Priest", DRUID = "Druid", SHAMAN = "Shaman", PALADIN = "Paladin",
}
local SPECS = {
  WARRIOR = { { "arms", "Arms" }, { "fury", "Fury" }, { "prot", "Protection" } },
  ROGUE = { { "assa", "Assassination" }, { "combat", "Combat" }, { "sub", "Subtlety" } },
  HUNTER = { { "bm", "Beast Mastery" }, { "mm", "Marksmanship" }, { "surv", "Survival" } },
  MAGE = { { "arcane", "Arcane" }, { "fire", "Fire" }, { "frost", "Frost" } },
  WARLOCK = { { "affli", "Affliction" }, { "demo", "Demonology" }, { "destro", "Destruction" } },
  PRIEST = { { "disc", "Discipline" }, { "holy", "Holy" }, { "shadow", "Shadow" } },
  DRUID = { { "balance", "Balance" }, { "feral", "Feral" }, { "resto", "Restoration" } },
  SHAMAN = { { "ele", "Elemental" }, { "enh", "Enhancement" }, { "resto", "Restoration" } },
  PALADIN = { { "holy", "Holy" }, { "prot", "Protection" }, { "ret", "Retribution" } },
}

-- what a plan can bring in WoW Forever (not Classic: the owner, 21 Dec): the spell whose icon it shows (and whose
-- name /muuraid check compares), and who brings it - a class, or a class with the spec whose talent it is. From
-- Blizzard's class deep dives and the beta notes of 15 Oct to 17 Dec 2026: shouts, auras and most totems reach the
-- whole raid; Kings and Divine Spirit are baseline, Fear Ward every priest's; Salvation, Light, Sanctuary, Sanctity
-- Aura, Curse of Shadow and Tranquil Air are gone; Shadow Weaving helps only its priest; Expose Armor stacks with
-- Sunder; paladins and shamans on both factions. col: the column it is drawn in.
local SECTIONS = {
  { title = "Buffs", col = 1, list = {
    { "Arcane Intellect", 23028, "Arcane Brilliance", { { "MAGE" } } },
    { "Fortitude", 21562, "Prayer of Fortitude", { { "PRIEST" } } },
    { "Divine Spirit", 14752, "Divine Spirit", { { "PRIEST" } }, "Baseline in Forever" },
    { "Shadow Protection", 976, "Shadow Protection", { { "PRIEST" } } },
    { "Mark of the Wild", 21849, "Gift of the Wild", { { "DRUID" } } },
    { "Blessing of Kings", 20217, "Blessing of Kings", { { "PALADIN" } }, "Baseline in Forever; one blessing on a player" },
    { "Blessing of Might", 19740, "Blessing of Might", { { "PALADIN" } }, "One blessing on a player" },
    { "Blessing of Wisdom", 19742, "Blessing of Wisdom", { { "PALADIN" } }, "One blessing on a player" },
    { "Power Infusion", 10060, "Power Infusion", { { "PRIEST", "disc" } } },
    { "Innervate", 29166, "Innervate", { { "DRUID" } } },
    { "Soulstone", 20707, "Soulstone Resurrection", { { "WARLOCK" } } },
  } },
  { title = "Group buffs", col = 1, party = true, list = {
    { "Blood Pact", 6307, "Blood Pact", { { "WARLOCK" } }, "The imp's" },
    { "Aspect of the Wild", 20043, "Aspect of the Wild", { { "HUNTER" } } },
    { "Dark Inspiration", "Interface\\Icons\\Spell_Shadow_ShadowWordPain", nil, { { "PRIEST", "shadow" } }, "Spirit for the priest's party" },
    { "Mana Spring", 5675, "Mana Spring Totem", { { "SHAMAN" } }, "One water totem per shaman" },
    { "Mana Tide", 16190, "Mana Tide Totem", { { "SHAMAN", "resto" } } },
    { "Tremor Totem", 8143, "Tremor Totem", { { "SHAMAN" } }, "One earth totem per shaman" },
    { "Frost/nature resist", 8181, "Frost Resistance Totem", { { "SHAMAN" } }, "Frost Resistance or Nature Resistance Totem" },
  } },
  { title = "Raid auras", col = 2, list = {
    { "Battle Shout", 6673, "Battle Shout", { { "WARRIOR" } } },
    { "Trueshot Aura", 19506, "Trueshot Aura", { { "HUNTER", "mm" } } },
    { "Leader of the Pack", 17007, "Leader of the Pack", { { "DRUID", "feral" } }, "Melee and ranged crit" },
    { "Moonkin Aura", 24907, "Moonkin Aura", { { "DRUID", "balance" } }, "Spell crit" },
    { "Devotion Aura", 465, "Devotion Aura", { { "PALADIN" } }, "One aura per paladin" },
    { "Retribution Aura", 7294, "Retribution Aura", { { "PALADIN" } }, "One aura per paladin" },
    { "Concentration Aura", 19746, "Concentration Aura", { { "PALADIN" } }, "One aura per paladin" },
    { "Resistance auras", 19891, "Fire Resistance Aura", { { "PALADIN" } }, "Fire, frost or shadow; one aura per paladin" },
    { "Strength of Earth", 8075, "Strength of Earth Totem", { { "SHAMAN" } }, "One earth totem per shaman" },
    { "Grace of Air", 8835, "Grace of Air Totem", { { "SHAMAN" } }, "One air totem per shaman" },
    { "Windfury Totem", 8512, "Windfury Totem", { { "SHAMAN" } }, "Not together with Flametongue Totem" },
    { "Flametongue Totem", 8227, "Flametongue Totem", { { "SHAMAN" } }, "Not together with Windfury Totem" },
    { "Fire Resistance Totem", 8184, "Fire Resistance Totem", { { "SHAMAN" } }, "One water totem per shaman" },
  } },
  { title = "Debuffs", col = 3, list = {
    { "Sunder Armor", 7386, "Sunder Armor", { { "WARRIOR" } } },
    { "Expose Armor", 8647, "Expose Armor", { { "ROGUE" } }, "Stacks with Sunder Armor in Forever" },
    { "Faerie Fire", 770, "Faerie Fire", { { "DRUID" } } },
    { "Curse of Recklessness", 704, "Curse of Recklessness", { { "WARLOCK" } }, "One curse per warlock" },
    { "Curse of the Elements", 1490, "Curse of the Elements", { { "WARLOCK" } }, "Every magic school in Forever; one curse per warlock" },
    { "Improved Shadow Bolt", 17793, "Improved Shadow Bolt", { { "WARLOCK", "destro" } } },
    { "Improved Scorch", 11095, "Improved Scorch", { { "MAGE", "fire" } } },
    { "Winter's Chill", 11180, "Winter's Chill", { { "MAGE", "frost" } } },
    { "Judgement of Wisdom", 20186, "Judgement of Wisdom", { { "PALADIN" } } },
    { "Judgement of Light", 20185, "Judgement of Light", { { "PALADIN" } } },
    { "Judgement of the Crusader", 21082, "Seal of the Crusader", { { "PALADIN" } } },
    { "Hunter's Mark", 1130, "Hunter's Mark", { { "HUNTER" } } },
    { "Stormstrike", 17364, "Stormstrike", { { "SHAMAN", "enh" } } },
    { "Demoralizing Shout", 1160, "Demoralizing Shout", { { "WARRIOR" }, { "DRUID", "feral" } }, "Or the bear's Demoralizing Roar" },
    { "Thunder Clap", 6343, "Thunder Clap", { { "WARRIOR" } } },
    { "Mortal Strike", 12294, "Mortal Strike", { { "WARRIOR", "arms" } } },
    { "Insect Swarm", 5570, "Insect Swarm", { { "DRUID", "balance" } } },
  } },
  { title = "Utility", col = 4, list = {
    { "Interrupt", 1766, "Kick", { { "WARRIOR" }, { "ROGUE" }, { "MAGE" }, { "SHAMAN" } } },
    { "Remove Magic", 527, "Dispel Magic", { { "PRIEST" }, { "PALADIN" } } },
    { "Remove Curse", 475, "Remove Lesser Curse", { { "MAGE" }, { "DRUID" } } },
    { "Cure Poison", 8946, "Cure Poison", { { "DRUID" }, { "SHAMAN" }, { "PALADIN" } } },
    { "Cure Disease", 528, "Cure Disease", { { "PRIEST" }, { "SHAMAN" }, { "PALADIN" } } },
    { "Fear Ward", 6346, "Fear Ward", { { "PRIEST" } }, "Every priest in Forever" },
    { "Tranquilizing Shot", 19801, "Tranquilizing Shot", { { "HUNTER" } } },
    { "Battle resurrection", 20484, "Rebirth", { { "DRUID" } } },
    { "Summoning", 698, "Ritual of Summoning", { { "WARLOCK" } } },
    { "Healthstone", 6201, "Create Healthstone (Minor)", { { "WARLOCK" } } },
  } },
}

local function db()
  MuufoAHDB.raidPlan = MuufoAHDB.raidPlan or {}
  local d = MuufoAHDB.raidPlan
  d.groups = d.groups or {}
  for g = 1, 8 do d.groups[g] = d.groups[g] or {} end
  d.specs = d.specs or {}
  return d
end

local function classColor(c)
  local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
  if cc and cc.colorStr then return "|c" .. cc.colorStr end
  if cc then return string.format("|cff%02x%02x%02x", cc.r * 255, cc.g * 255, cc.b * 255) end
  return WHITE
end

local function classRGB(c)
  local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
  if cc then return cc.r, cc.g, cc.b end
  return 0.6, 0.6, 0.6
end

local function specName(c, s)
  for _, e in ipairs(SPECS[c] or {}) do if e[1] == s then return e[2] end end
end

local function spellIcon(id)
  if type(id) == "string" then return id end
  local t = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id))
    or (GetSpellTexture and GetSpellTexture(id))
  return t or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- who in the plan brings an effect: sure (the class, and the spec if it needs one), or maybe (the spec not set);
-- for a group buff, which groups
local function bring(eff, party)
  local sure, maybe, groups = {}, {}, {}
  for g = 1, 8 do
    for s = 1, 5 do
      local p = db().groups[g][s]
      if p then
        for _, f in ipairs(eff[4]) do
          if p.c == f[1] then
            if not f[2] or p.s == f[2] then
              sure[#sure + 1] = p
              if party then groups[g] = "sure" end
              break
            elseif not p.s then
              maybe[#maybe + 1] = p
              if party and not groups[g] then groups[g] = "maybe" end
              break
            end
          end
        end
      end
    end
  end
  return sure, maybe, groups
end

local function usedGroups()
  local n = 0
  for g = 1, 8 do if next(db().groups[g]) then n = n + 1 end end
  return n
end

local function label(p)
  return classColor(p.c) .. (p.n or CLASS_NAME[p.c]) .. "|r" .. (p.s and (GREY .. " " .. specName(p.c, p.s) .. "|r") or "")
end

local win, slots, lines, menu, nameBox
local draw

---------------------------------------------------------------- the menu

local function hideMenu() if menu then menu:Hide() end end

-- items: { text, onClick } or { text } for a heading
local function openMenu(anchor, items)
  local U = ns.UI
  if not menu then
    menu = U.box(UIParent, 0.086, 0.102, 0.133, 0.227, 0.255, 0.322)
    _G.MuufoRaidPlannerMenu = menu
    tinsert(UISpecialFrames, "MuufoRaidPlannerMenu")
    menu:SetFrameStrata("DIALOG")
    menu:SetWidth(170)
    menu.rows = {}
    menu:SetScript("OnUpdate", function(self)
      if (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) and not self:IsMouseOver()
        and not (self.anchor and self.anchor:IsMouseOver()) then self:Hide() end
    end)
  end
  for i, it in ipairs(items) do
    local r = menu.rows[i]
    if not r then
      r = CreateFrame("Button", nil, menu)
      r:SetHeight(20)
      r:SetPoint("TOPLEFT", 1, -4 - (i - 1) * 20)
      r:SetPoint("TOPRIGHT", -1, -4 - (i - 1) * 20)
      r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      r.text:SetPoint("LEFT", 10, 0)
      r:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
      r:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
      menu.rows[i] = r
    end
    U.font(r.text)
    r.text:SetText(it[2] and it[1] or (GOLD .. it[1] .. "|r"))
    r:SetScript("OnClick", it[2])
    r:EnableMouse(it[2] ~= nil)
    r:Show()
  end
  for i = #items + 1, #menu.rows do menu.rows[i]:Hide() end
  menu:SetHeight(8 + #items * 20)
  menu.anchor = anchor
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  menu:Show()
end

---------------------------------------------------------------- the slots

local function setSpec(g, s, spec)
  local p = db().groups[g][s]
  if not p then return end
  p.s = spec
  if p.n then db().specs[p.n] = spec end
end

local function specItems(g, s, c, fresh)
  local items = { { CLASS_NAME[c] } }
  for _, e in ipairs(SPECS[c]) do
    items[#items + 1] = { "   " .. e[2], function()
      if fresh then db().groups[g][s] = { c = c } end
      setSpec(g, s, e[1])
      hideMenu()
      draw()
    end }
  end
  return items
end

local function classMenu(anchor, g, s)
  local items = { { "Class" } }
  for _, c in ipairs(CLASSES) do
    items[#items + 1] = { "   " .. classColor(c) .. CLASS_NAME[c] .. "|r", function()
      openMenu(anchor, specItems(g, s, c, true))
    end }
  end
  openMenu(anchor, items)
end

local function rename(slot)
  local p = db().groups[slot.g][slot.s]
  if not p then return end
  if not nameBox then
    nameBox = CreateFrame("EditBox", nil, win, "BackdropTemplate")
    if nameBox.SetBackdrop then
      nameBox:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
      nameBox:SetBackdropColor(0.055, 0.063, 0.082, 1)
      nameBox:SetBackdropBorderColor(0.357, 0.584, 0.925, 1)
    end
    nameBox:SetAutoFocus(false)
    nameBox:SetFontObject(GameFontHighlightSmall)
    nameBox:SetTextInsets(6, 6, 0, 0)
    nameBox:SetMaxLetters(24)
    nameBox:SetFrameLevel(win:GetFrameLevel() + 20)
    nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() self:Hide() end)
    nameBox:SetScript("OnEditFocusLost", function(self) self:Hide() end)
    nameBox:SetScript("OnEnterPressed", function(self)
      local q = self.slot and db().groups[self.slot.g][self.slot.s]
      if q then
        local t = strtrim and strtrim(self:GetText()) or self:GetText()
        q.n = (t ~= "") and t or nil
        if q.n and q.s then db().specs[q.n] = q.s end
        if q.n and not q.s then q.s = db().specs[q.n] end
      end
      self:ClearFocus()
      self:Hide()
      draw()
    end)
  end
  nameBox.slot = slot
  nameBox:ClearAllPoints()
  nameBox:SetAllPoints(slot)
  nameBox:SetText(p.n or "")
  nameBox:Show()
  nameBox:SetFocus()
  nameBox:HighlightText()
end

local function slotMenu(slot)
  local g, s = slot.g, slot.s
  local p = db().groups[g][s]
  if not p then classMenu(slot, g, s) return end
  local items = specItems(g, s, p.c, false)
  items[1] = { label(p) }
  items[#items + 1] = { WHITE .. "Name…|r", function() hideMenu() rename(slot) end }
  items[#items + 1] = { WHITE .. "Change class|r", function() classMenu(slot, g, s) end }
  items[#items + 1] = { "|cffef6b5fRemove|r", function() db().groups[g][s] = nil hideMenu() draw() end }
  openMenu(slot, items)
end

local function gives(p)
  local out = {}
  for _, sec in ipairs(SECTIONS) do
    for _, eff in ipairs(sec.list) do
      for _, f in ipairs(eff[4]) do
        if p.c == f[1] and (not f[2] or p.s == f[2]) then out[#out + 1] = eff[1] break end
      end
    end
  end
  return out
end

local dragFrom

local function makeSlot(g, s)
  local U = ns.UI
  local b = CreateFrame("Button", nil, win)
  b.g, b.s = g, s
  b:SetSize(GW - 8, SLOT_H - 2)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.strip = b:CreateTexture(nil, "ARTWORK")
  b.strip:SetPoint("TOPLEFT") b.strip:SetPoint("BOTTOMLEFT")
  b.strip:SetWidth(3)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.text:SetPoint("LEFT", 8, 0)
  b.text:SetPoint("RIGHT", -4, 0)
  b.text:SetJustifyH("LEFT")
  b.text:SetWordWrap(false)
  U.font(b.text, true)
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(self) slotMenu(self) end)
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function(self)
    if not db().groups[self.g][self.s] then return end
    dragFrom = self
    self:SetAlpha(0.4)
    hideMenu()
  end)
  b:SetScript("OnDragStop", function(self)
    self:SetAlpha(1)
    local from = dragFrom
    dragFrom = nil
    if not from then return end
    for _, t in ipairs(slots) do
      if t ~= from and t:IsMouseOver() then
        local G = db().groups
        G[from.g][from.s], G[t.g][t.s] = G[t.g][t.s], G[from.g][from.s]
        break
      end
    end
    draw()
  end)
  b:SetScript("OnEnter", function(self)
    local p = db().groups[self.g][self.s]
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not p then
      GameTooltip:SetText("Empty")
      GameTooltip:AddLine("Click: pick a class and a spec", 1, 1, 1)
    else
      GameTooltip:SetText(label(p))
      if not p.s then GameTooltip:AddLine(YELLOW .. "Spec not set: click to set it|r") end
      local list = gives(p)
      if #list > 0 then GameTooltip:AddLine(GREY .. "Brings: |r" .. WHITE .. table.concat(list, ", ") .. "|r", 1, 1, 1, true) end
      GameTooltip:AddLine(GREY .. "Click: spec, name, remove · drag: move|r")
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

---------------------------------------------------------------- the effects

local function effectLine(parent)
  local U = ns.UI
  local l = CreateFrame("Frame", nil, parent)
  l:SetSize(GW, LINE_H)
  l:EnableMouse(true)
  l.icon = l:CreateTexture(nil, "ARTWORK")
  l.icon:SetSize(LINE_H - 3, LINE_H - 3)
  l.icon:SetPoint("LEFT", 0, 0)
  l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  l.groups = l:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  l.groups:SetPoint("RIGHT", -2, 0)
  U.font(l.groups, true)
  l.text = l:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  l.text:SetPoint("LEFT", l.icon, "RIGHT", 5, 0)
  l.text:SetPoint("RIGHT", l.groups, "LEFT", -3, 0)
  l.text:SetJustifyH("LEFT")
  l.text:SetWordWrap(false)
  U.font(l.text, true)
  l:SetScript("OnEnter", function(self)
    local eff, party = self.eff, self.party
    if not eff then return end
    local sure, maybe, groups = bring(eff, party)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(eff[1])
    if eff[5] then GameTooltip:AddLine(eff[5], 0.8, 0.8, 0.8, true) end
    local names = {}
    for _, p in ipairs(sure) do names[#names + 1] = label(p) end
    if #names > 0 then GameTooltip:AddLine(GREEN .. "From: |r" .. table.concat(names, ", "), 1, 1, 1, true) end
    names = {}
    for _, p in ipairs(maybe) do names[#names + 1] = label(p) end
    if #names > 0 then GameTooltip:AddLine(YELLOW .. "If the spec fits: |r" .. table.concat(names, ", "), 1, 1, 1, true) end
    if party and next(groups) then
      local gs = {}
      for g = 1, 8 do if groups[g] then gs[#gs + 1] = (groups[g] == "sure" and WHITE or YELLOW) .. g .. "|r" end end
      GameTooltip:AddLine(GREY .. "Groups: |r" .. table.concat(gs, " "), 1, 1, 1)
    end
    if #sure == 0 then
      local who = {}
      for _, f in ipairs(eff[4]) do
        who[#who + 1] = classColor(f[1]) .. CLASS_NAME[f[1]] .. "|r" .. (f[2] and (GREY .. " (" .. specName(f[1], f[2]) .. ")|r") or "")
      end
      GameTooltip:AddLine(GREY .. "Brought by: |r" .. table.concat(who, ", "), 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  l:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return l
end

---------------------------------------------------------------- the real raid

-- fill the plan from the raid (or the party) you are in; each player's spec as last set for that name
local function fromRaid()
  local d = db()
  for g = 1, 8 do d.groups[g] = {} end
  local function put(g, name, class)
    if not (name and class) then return end
    local grp = d.groups[g]
    for s = 1, 5 do
      if not grp[s] then grp[s] = { n = name, c = class, s = d.specs[name] } return end
    end
  end
  if IsInRaid and IsInRaid() then
    for i = 1, (GetNumGroupMembers() or 0) do
      local name, _, sub, _, _, class = GetRaidRosterInfo(i)
      if name then put(sub or 1, (Ambiguate and Ambiguate(name, "none")) or name, class) end
    end
  else
    put(1, UnitName("player"), select(2, UnitClass("player")))
    for i = 1, 4 do
      if UnitExists("party" .. i) then put(1, UnitName("party" .. i), select(2, UnitClass("party" .. i))) end
    end
  end
  draw()
end

-- one move of the real raid toward the plan: a player into his planned group, or swapped with one who is not
-- planned there; the next move after the roster has changed
local applying, lastMove = false, 0

-- the game says nothing when a move is refused: with no change of the roster for 3 seconds, stop
local function moved()
  lastMove = GetTime()
  C_Timer.After(3, function()
    if applying and GetTime() - lastMove >= 3 then
      applying = false
      print(GOLD .. "Muufo:|r stopped: the raid did not change.")
    end
  end)
end

local function rosterNow()
  local where, byGroup = {}, {}
  for g = 1, 8 do byGroup[g] = {} end
  for i = 1, (GetNumGroupMembers() or 0) do
    local name, _, sub = GetRaidRosterInfo(i)
    if name then
      name = (Ambiguate and Ambiguate(name, "none")) or name
      where[name] = { i = i, g = sub }
      table.insert(byGroup[sub], name)
    end
  end
  return where, byGroup
end

local function plannedGroup()
  local out = {}
  for g = 1, 8 do
    for s = 1, 5 do
      local p = db().groups[g][s]
      if p and p.n then out[p.n] = g end
    end
  end
  return out
end

local function stepApply()
  if not applying then return end
  if InCombatLockdown() then applying = false print(GOLD .. "Muufo:|r stopped: in combat.") return end
  local where, byGroup = rosterNow()
  local plan = plannedGroup()
  for name, g in pairs(plan) do
    local w = where[name]
    if w and w.g ~= g then
      if #byGroup[g] < 5 then
        SetRaidSubgroup(w.i, g)
        moved()
        return
      end
      -- the target group is full: swap with one there who is not planned for it
      for _, other in ipairs(byGroup[g]) do
        if plan[other] ~= g then
          SwapRaidSubgroup(w.i, where[other].i)
          moved()
          return
        end
      end
    end
  end
  applying = false
  print(GOLD .. "Muufo:|r the raid's groups are as planned.")
end

local function applyToRaid()
  if not (IsInRaid and IsInRaid()) then print(GOLD .. "Muufo:|r you are not in a raid.") return end
  local lead = (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))
  if not lead then print(GOLD .. "Muufo:|r only the leader or an assistant can move players.") return end
  if InCombatLockdown() then print(GOLD .. "Muufo:|r not in combat.") return end
  applying = true
  stepApply()
end

local events = CreateFrame("Frame")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function()
  -- a moment's pause, so the roster read is the new one
  if applying then C_Timer.After(0.2, stepApply) end
end)

---------------------------------------------------------------- the window

local function smallButton(parent, w, text, onClick, tip)
  local U = ns.UI
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 20)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.bg:SetColorTexture(0.137, 0.157, 0.22, 1)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.text:SetPoint("CENTER")
  U.font(b.text, true)
  b.text:SetText(WHITE .. text .. "|r")
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.12)
  b:SetScript("OnClick", onClick)
  if tip then
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  return b
end

---------------------------------------------------------------- the plan as text, for Discord

-- "**Group 1:** :crossed_swords: Aitas (Warrior Fury) · :snowflake: - (Mage Frost)" a line for each group with
-- players, then what nobody brings (the owner, 21 Dec: to share it in Discord, with an icon for each class). The
-- icons are Discord's own emoji names, which Discord turns into pictures when the text is sent.
local EMOJI = {
  WARRIOR = ":crossed_swords:", ROGUE = ":dagger:", HUNTER = ":bow_and_arrow:", MAGE = ":snowflake:",
  WARLOCK = ":skull:", PRIEST = ":sparkles:", DRUID = ":bear:", SHAMAN = ":zap:", PALADIN = ":shield:",
}

local function toText()
  local out = { "**Raid plan** (Muufo Moolah)" }
  for g = 1, 8 do
    local list = {}
    for s = 1, 5 do
      local p = db().groups[g][s]
      if p then
        local sp = p.s and specName(p.c, p.s)
        list[#list + 1] = EMOJI[p.c] .. " " .. (p.n or "-") .. " (" .. CLASS_NAME[p.c] .. (sp and (" " .. sp) or "") .. ")"
      end
    end
    if #list > 0 then out[#out + 1] = "**Group " .. g .. ":** " .. table.concat(list, " \194\183 ") end
  end
  local missing = {}
  for _, sec in ipairs(SECTIONS) do
    for _, eff in ipairs(sec.list) do
      if #(bring(eff, sec.party)) == 0 then missing[#missing + 1] = eff[1] end
    end
  end
  if #missing > 0 then out[#out + 1] = ":x: **Missing:** " .. table.concat(missing, ", ") end
  return table.concat(out, "\n")
end

local function trim(t) return (t:gsub("^%s+", ""):gsub("%s+$", "")) end

-- one player: "Name (Class Spec)"; nil when it does not read
local function readPlayer(t)
  local name, inside = t:match("^(.-)%s*%((.-)%)%s*$")
  if not inside then return end
  -- the class icon before the name: its :name: here, the emoji itself once Discord has sent it
  name = trim(name):gsub("^:[%w_]+:%s*", "")
  repeat
    local before = name
    name = trim(name:gsub("^[\226-\244][\128-\191]*", ""))
  until name == before
  inside = trim(inside):lower()
  for _, c in ipairs(CLASSES) do
    local cn = CLASS_NAME[c]:lower()
    if inside:sub(1, #cn) == cn then
      local rest = trim(inside:sub(#cn + 1))
      local spec
      for _, e in ipairs(SPECS[c]) do if e[2]:lower() == rest then spec = e[1] end end
      return { n = (name ~= "" and name ~= "-") and name or nil, c = c, s = spec }
    end
  end
end

-- the plan from text; how many players it read (0: nothing changed)
local function fromText(text)
  local groups, n = {}, 0
  for g = 1, 8 do groups[g] = {} end
  for raw in (text or ""):gmatch("[^\r\n]+") do
    local line = raw:gsub("%*", ""):gsub("\194\183", ",")
    local g, rest = line:match("^%s*[Gg]roup%s+(%d)%s*:%s*(.*)$")
    g = tonumber(g)
    if g and g >= 1 and g <= 8 then
      for part in rest:gmatch("[^,]+") do
        local p = readPlayer(trim(part))
        if p and #groups[g] < 5 then
          groups[g][#groups[g] + 1] = p
          n = n + 1
        end
      end
    end
  end
  if n == 0 then return 0 end
  local d = db()
  d.groups = groups
  for g = 1, 8 do
    for _, p in ipairs(groups[g]) do
      if p.n and p.s then d.specs[p.n] = p.s end
      if p.n and not p.s then p.s = d.specs[p.n] end
    end
  end
  return n
end

local textBox

local function showText()
  local U = ns.UI
  if not textBox then
    textBox = U.box(win, 0.071, 0.082, 0.106, 0.357, 0.584, 0.925)
    textBox:SetFrameLevel(win:GetFrameLevel() + 30)
    textBox:SetPoint("TOPLEFT", PAD, -(PAD + 30))
    textBox:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    textBox:EnableMouse(true)
    local tip = textBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tip:SetPoint("TOPLEFT", 10, -8)
    tip:SetPoint("RIGHT", -10, 0)
    tip:SetJustifyH("LEFT")
    U.font(tip, true)
    tip:SetText(GREY .. "Ctrl+C copies the selected text for Discord. To load a plan, paste its text here (Ctrl+V) and click Load.|r")
    local sf = CreateFrame("ScrollFrame", nil, textBox, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 10, -30)
    sf:SetPoint("BOTTOMRIGHT", -30, 40)
    local eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject(GameFontHighlightSmall)
    eb:SetWidth(W - 2 * PAD - 50)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    sf:SetScrollChild(eb)
    sf:EnableMouse(true)
    sf:SetScript("OnMouseDown", function() eb:SetFocus() end)
    textBox.edit = eb
    local close = smallButton(textBox, 70, "Close", function() textBox:Hide() end)
    close:SetPoint("BOTTOMRIGHT", -10, 10)
    local load = smallButton(textBox, 70, "Load", function()
      local n = fromText(eb:GetText())
      if n == 0 then
        print(GOLD .. "Muufo:|r no line like \"Group 1: Name (Class Spec), ...\" in the text.")
        return
      end
      print(GOLD .. "Muufo:|r plan loaded, " .. n .. " players.")
      textBox:Hide()
      draw()
    end)
    load:SetPoint("RIGHT", close, "LEFT", -8, 0)
    local again = smallButton(textBox, 90, "Plan as text", function()
      eb:SetText(toText()) eb:SetFocus() eb:HighlightText()
    end)
    again:SetPoint("RIGHT", load, "LEFT", -8, 0)
  end
  textBox:Show()
  textBox.edit:SetText(toText())
  textBox.edit:SetFocus()
  textBox.edit:HighlightText()
end

---------------------------------------------------------------- a picture of the plan

-- the owner, 21 Dec: a picture for Discord with a button. The game hides its interface, shows only the planner on a
-- dark screen, takes a screenshot (it goes to the game's Screenshots folder) and puts everything back.
local shade, shooting

local function placeWin()
  win:ClearAllPoints()
  local p = db().pos
  if p then win:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0) else win:SetPoint("CENTER") end
end

local function endPicture()
  if not shooting then return end
  shooting = false
  if shade then shade:Hide() end
  win:SetParent(UIParent)
  win:SetFrameStrata("HIGH")
  win:SetScale(db().scale or 1)
  placeWin()
  if SetUIVisibility then SetUIVisibility(true) else UIParent:Show() end
end

local function takePicture()
  if shooting then return end
  if InCombatLockdown() then print(GOLD .. "Muufo:|r not in combat.") return end
  shooting = true
  hideMenu()
  if nameBox then nameBox:Hide() end
  local scale = win:GetEffectiveScale()
  if not shade then
    shade = CreateFrame("Frame", nil, WorldFrame)
    shade:SetAllPoints(WorldFrame)
    shade:SetFrameStrata("LOW")
    local t = shade:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(0.04, 0.045, 0.06, 1)
  end
  shade:Show()
  win:SetParent(WorldFrame)
  win:SetFrameStrata("HIGH")
  win:SetScale(scale / WorldFrame:GetEffectiveScale())
  win:ClearAllPoints()
  win:SetPoint("CENTER", WorldFrame, "CENTER")
  if SetUIVisibility then SetUIVisibility(false) else UIParent:Hide() end
  C_Timer.After(0.2, function()
    Screenshot()
    -- back after the shot, or after 3 seconds if the game says nothing
    C_Timer.After(3, endPicture)
  end)
end

local shots = CreateFrame("Frame")
shots:RegisterEvent("SCREENSHOT_SUCCEEDED")
shots:RegisterEvent("SCREENSHOT_FAILED")
shots:SetScript("OnEvent", function(_, event)
  if not shooting then return end
  C_Timer.After(0.1, endPicture)
  if event == "SCREENSHOT_SUCCEEDED" then
    print(GOLD .. "Muufo:|r picture saved in the game's Screenshots folder; drag it into Discord.")
  else
    print(GOLD .. "Muufo:|r the picture failed.")
  end
end)

local GROUPS_TOP = PAD + 26 + 8
local GROUP_H = HEAD_H + 5 * SLOT_H + 10
local EFFECTS_TOP = GROUPS_TOP + 2 * GROUP_H + 6

local function build()
  local U = ns.UI
  win = U.box(UIParent, 0.086, 0.102, 0.133, 0.165, 0.188, 0.251)
  _G.MuufoRaidPlanner = win
  tinsert(UISpecialFrames, "MuufoRaidPlanner")
  win:SetWidth(W)
  win:SetFrameStrata("HIGH")
  win:SetClampedToScreen(true)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:SetScale(db().scale or 1)
  win:EnableMouseWheel(true)
  win:SetScript("OnMouseWheel", function(self, delta)
    if not IsControlKeyDown() then return end
    local v = math.max(0.7, math.min(1.6, (db().scale or 1) + delta * 0.05))
    db().scale = v
    self:SetScale(v)
  end)
  win:SetScript("OnHide", function() hideMenu() if nameBox then nameBox:Hide() end if textBox then textBox:Hide() end end)
  local p = db().pos
  if p then win:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0) else win:SetPoint("CENTER") end
  win:Hide()

  local head = CreateFrame("Frame", nil, win)
  head:SetPoint("TOPLEFT", PAD, -PAD) head:SetPoint("TOPRIGHT", -PAD, -PAD)
  head:SetHeight(26)
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() win:StartMoving() end)
  head:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    local point, _, rel, x, y = win:GetPoint()
    db().pos = { point, rel, x, y }
  end)
  win.title = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.title:SetPoint("LEFT", 0, 0)
  U.font(win.title, false, true)
  win.count = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.count:SetPoint("LEFT", win.title, "RIGHT", 10, -1)
  U.font(win.count, true)
  local close = smallButton(head, 22, "x", function() win:Hide() end, "Close")
  close:SetPoint("RIGHT", 0, 0)
  local clear = smallButton(head, 56, "Clear", function()
    for g = 1, 8 do db().groups[g] = {} end
    draw()
  end, "Empty every group")
  clear:SetPoint("RIGHT", close, "LEFT", -8, 0)
  local apply = smallButton(head, 104, "Apply to raid", applyToRaid,
    "Move the raid's players into the planned groups. The leader or an assistant, out of combat; players not in the plan stay where they are.")
  apply:SetPoint("RIGHT", clear, "LEFT", -8, 0)
  local from = smallButton(head, 84, "From raid", fromRaid,
    "Fill the groups from the raid (or party) you are in. Each player's spec is remembered by name.")
  from:SetPoint("RIGHT", apply, "LEFT", -8, 0)
  local text = smallButton(head, 48, "Text", showText,
    "The plan as text to copy for Discord, or paste one in to load it.")
  text:SetPoint("RIGHT", from, "LEFT", -8, 0)
  local pic = smallButton(head, 60, "Picture", takePicture,
    "A screenshot of the plan alone, for Discord: it is saved in the game's Screenshots folder.")
  pic:SetPoint("RIGHT", text, "LEFT", -8, 0)

  -- the groups, four in a row
  slots = {}
  win.groupTitles = {}
  for g = 1, 8 do
    local col, row = (g - 1) % 4, math.floor((g - 1) / 4)
    local x, y = PAD + col * (GW + GAP), GROUPS_TOP + row * GROUP_H
    local box = U.box(win, 0.071, 0.082, 0.106, 0.137, 0.149, 0.188)
    box:SetPoint("TOPLEFT", x, -y)
    box:SetSize(GW, GROUP_H - 6)
    local t = box:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOPLEFT", 6, -4)
    U.font(t, true)
    t:SetText(GOLD .. "Group " .. g .. "|r")
    win.groupTitles[g] = t
    for s = 1, 5 do
      local b = makeSlot(g, s)
      b:SetPoint("TOPLEFT", x + 4, -(y + HEAD_H + (s - 1) * SLOT_H))
      b:SetFrameLevel(box:GetFrameLevel() + 2)
      slots[#slots + 1] = b
    end
  end

  -- what the plan brings: four columns, a section under another where they share one
  lines = {}
  local colY = {}
  for i, sec in ipairs(SECTIONS) do
    local x = PAD + (sec.col - 1) * (GW + GAP)
    local y = colY[sec.col] or EFFECTS_TOP
    local t = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOPLEFT", x, -y)
    U.font(t)
    t:SetText(GOLD .. sec.title .. "|r" .. (sec.party and (GREY .. "  party|r") or ""))
    lines[i] = {}
    for j = 1, #sec.list do
      local l = effectLine(win)
      l:SetPoint("TOPLEFT", x, -(y + 20 + (j - 1) * LINE_H))
      lines[i][j] = l
    end
    colY[sec.col] = y + 20 + #sec.list * LINE_H + 10
  end
  win.effectsBottom = EFFECTS_TOP
  for _, y in pairs(colY) do win.effectsBottom = math.max(win.effectsBottom, y) end
  win.hint = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.hint:SetJustifyH("LEFT")
  U.font(win.hint, true)
end

draw = function()
  if not (win and win:IsShown()) then return end
  local n = 0
  for g = 1, 8 do
    for s = 1, 5 do
      local b = slots[(g - 1) * 5 + s]
      local p = db().groups[g][s]
      if p then
        n = n + 1
        local r, gg, bb = classRGB(p.c)
        b.bg:SetColorTexture(r, gg, bb, 0.16)
        b.strip:SetColorTexture(r, gg, bb, 1)
        b.strip:Show()
        b.text:SetText(label(p) .. (p.s and "" or (YELLOW .. " ?|r")))
      else
        b.bg:SetColorTexture(1, 1, 1, 0.025)
        b.strip:Hide()
        b.text:SetText("|cff4d5360+|r")
      end
    end
  end
  win.title:SetText(WHITE .. "Raid planner|r")
  win.count:SetText(GREY .. n .. " players|r")
  local used = usedGroups()
  for i, sec in ipairs(SECTIONS) do
    for j, eff in ipairs(sec.list) do
      local l = lines[i][j]
      local sure, maybe, groups = bring(eff, sec.party)
      l.eff, l.party = eff, sec.party
      l.icon:SetTexture(spellIcon(eff[2]))
      local on = #sure > 0
      l.icon:SetDesaturated(not on)
      l.icon:SetAlpha(on and 1 or (#maybe > 0 and 0.8 or 0.45))
      l.text:SetText((on and WHITE or (#maybe > 0 and YELLOW or GREY)) .. eff[1] .. "|r")
      if sec.party and used > 0 and (on or #maybe > 0) then
        local have = 0
        for g = 1, 8 do if groups[g] == "sure" then have = have + 1 end end
        l.groups:SetText((have >= used and GREEN or GREY) .. have .. "/" .. used .. "|r")
      else
        l.groups:SetText("")
      end
    end
  end
  local bottom = win.effectsBottom
  win.hint:ClearAllPoints()
  win.hint:SetPoint("TOPLEFT", PAD, -bottom)
  win.hint:SetPoint("RIGHT", -PAD, 0)
  win.hint:SetText(GREY .. "Click a slot to pick a class and a spec, a player to change his spec, name or remove him; "
    .. "drag a player to move him. Yellow: it comes if the spec fits. Group buffs reach only their party: groups that have it / groups used. "
    .. "Ctrl+wheel: size.|r")
  win:SetHeight(bottom + (win.hint:GetStringHeight() or 14) + PAD + 4)
end

function ns.RaidPlannerToggle()
  if not win then build() end
  if win:IsShown() then win:Hide() else win:Show() draw() end
end

-- /muuraid check: each effect's spell as this client names it, where it is not the expected one
local function check()
  local bad = 0
  for _, sec in ipairs(SECTIONS) do
    for _, eff in ipairs(sec.list) do
      local name = type(eff[2]) == "number" and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(eff[2])
      if eff[3] and name ~= eff[3] then
        bad = bad + 1
        print(GOLD .. "Muufo:|r " .. eff[1] .. ": spell " .. eff[2] .. " is " .. tostring(name) .. ", expected " .. eff[3])
      end
    end
  end
  print(GOLD .. "Muufo:|r " .. (bad == 0 and "every spell as expected." or (bad .. " not as expected.")))
end

SLASH_MUUFORAID1 = "/muuraid"
SlashCmdList.MUUFORAID = function(msg)
  if (msg or ""):lower():match("^%s*check") then check() return end
  ns.RaidPlannerToggle()
end
