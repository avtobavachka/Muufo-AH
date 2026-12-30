-- A weapon that has lost its imbue (Windfury Weapon and the like; not the totem's), seen in a fight too (the owner,
-- 30 Dec 2026: Blizzard's Cooldown Manager lists the totem alone, and EllesmereUI's reminder shows out of combat only).
-- An icon a hand, glowing while the imbue is missing; out of a fight also for its last five minutes, with the time left.
-- Shamans only, in dungeons and raids; /muuimbue shows the icons to be dragged and sized with the wheel.
-- In a fight the game may hide weapon buffs from addons or answer that there are none, so there only a "yes" is
-- believed and the rest is counted from the end read before it.
local _, ns = ...

local WINDFURY, FLAMETONGUE = 8232, 8024
local LASTS, SOON = 3600, 300 -- how long an imbue lasts, and when to warn
local TOTEM = 20              -- what comes with less than this is a totem's, renewed every few seconds, not his own
local BUTTON = 2              -- Action Button Glow in EllesmereUI.Glows
local SIZE, MIN, MAX, GAP = 48, 24, 160, 8
local IMBUES = { 8017, 8024, 8033, 8232 } -- rank one of Rockbiter, Flametongue, Frostbrand, Windfury

local hands = {
  { slot = 16, ws = "MainHand", label = "Main hand", spell = WINDFURY },
  { slot = 17, ws = "OffHand", label = "Off hand", spell = FLAMETONGUE },
}
local host, moving
local fighting = false

local function on() return not (MuufoAHDB and MuufoAHDB.options and MuufoAHDB.options.imbueIcon == false) end
local function say(text) print("|cffd9a63aMuufo Moolah|r: " .. text) end
local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function db()
  MuufoAHDB.imbue = MuufoAHDB.imbue or { x = 0, y = 120, size = SIZE }
  return MuufoAHDB.imbue
end

local function inFight()
  return fighting or InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player"))
    or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) or false
end

-- the weapon in the hand, nil for none, a shield, a held thing or a fishing pole
local function weapon(slot)
  local id = GetInventoryItemID("player", slot)
  if secret(id) or not id then return end
  local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
  if class == 2 and sub ~= 20 then return id end
end

-- seconds the hand's imbue has left; nil for none; false while the game hides it. A stone or an oil is no imbue.
local function read(hand)
  if not (C_Item.GetWeaponEnchantInfo and Enum.WeaponSlot and Enum.ItemEnchantType) then return false end
  local ok, list = pcall(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot[hand.ws])
  if not ok or secret(list) then return false end
  for _, e in ipairs(type(list) == "table" and list or {}) do
    if secret(e.hasEnchant) or secret(e.enchantType) or secret(e.timeLeft) then return false end
    if e.hasEnchant and e.enchantType == Enum.ItemEnchantType.Imbue and (e.timeLeft or 0) > 0 then
      return e.timeLeft / 1000
    end
  end
end

-- what the hand needs: "missing", "soon" or nil. hand.ends is when its imbue ends, 0 for none, nil for not known.
local function state(hand)
  local now, id = GetTime(), weapon(hand.slot)
  if id ~= hand.item then hand.item, hand.ends, hand.empty = id, nil, nil end -- another weapon: nothing known of it
  if not id then return end
  local left, fight = read(hand), inFight()
  if left and left < TOTEM and (hand.ends or 0) < now + left - 5 then left = nil end
  if left then
    local fresh = not hand.ends or now + left > hand.ends + 30
    if fresh and ns.imbueCast and now - ns.imbueCast.at < 5 then
      hand.spell = ns.imbueCast.spell
      db()[hand.slot] = hand.spell
    end
    hand.ends, hand.empty = now + left, nil
  elseif left == nil and not fight then
    -- twice in a row, so that a moment's empty answer as a fight begins is no loss
    if hand.empty and now - hand.empty >= 0.9 then hand.ends = 0 else hand.empty = hand.empty or now end
  end
  if not hand.ends then return end
  if hand.ends <= now then return "missing" end
  if not fight and hand.ends - now <= SOON then return "soon" end
end

local function place()
  local d = db()
  host:SetSize(d.size * 2 + GAP, d.size)
  host:ClearAllPoints()
  host:SetPoint("CENTER", UIParent, "CENTER", d.x, d.y)
  for _, hand in ipairs(hands) do
    hand.icon:SetSize(d.size, d.size)
    hand.icon.time:SetFont(STANDARD_TEXT_FONT, math.floor(d.size * 0.36), "OUTLINE")
  end
end

local function build()
  host = CreateFrame("Frame", "MuufoImbue", UIParent)
  host:SetFrameStrata("HIGH")
  host:SetClampedToScreen(true)
  host:SetMovable(true)
  for _, hand in ipairs(hands) do
    local icon = CreateFrame("Frame", nil, host)
    icon:Hide()
    local edge = icon:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    edge:SetColorTexture(0, 0, 0, 1)
    icon.tex = icon:CreateTexture(nil, "ARTWORK")
    icon.tex:SetPoint("TOPLEFT", 1, -1)
    icon.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.glow = CreateFrame("Frame", nil, icon)
    icon.glow:SetAllPoints()
    local over = CreateFrame("Frame", nil, icon) -- above the glow
    over:SetAllPoints()
    over:SetFrameLevel(icon:GetFrameLevel() + 20)
    icon.time = over:CreateFontString(nil, "OVERLAY")
    icon.time:SetPoint("CENTER")
    icon.label = over:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    icon.label:SetPoint("TOP", icon, "BOTTOM", 0, -4)
    icon.label:SetText(hand.label)
    hand.icon = icon
  end
  host.hint = host:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  host.hint:SetPoint("TOP", host, "BOTTOM", 0, -22)
  host.hint:SetText("Drag to move, wheel to size, /muuimbue when done")
  host.hint:Hide()
  host:RegisterForDrag("LeftButton")
  host:SetScript("OnDragStart", host.StartMoving)
  host:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local d = db()
    d.x, d.y = math.floor(x - ux + 0.5), math.floor(y - uy + 0.5)
    place()
  end)
  host:SetScript("OnMouseWheel", function(_, delta)
    local d = db()
    d.size = math.max(MIN, math.min(MAX, d.size + delta * 4))
    place()
    ns.Imbue()
  end)
  host:EnableMouse(false) -- never in the way of a click while it is not being placed
  host:EnableMouseWheel(false)
  place()
end

local function glow(icon, lit)
  local G = EllesmereUI and EllesmereUI.Glows
  if not (G and G.StartGlow and G.StopGlow) then return end
  local sign = lit and db().size or nil
  if icon.lit == sign then return end
  icon.lit = sign
  if lit then G.StartGlow(icon.glow, BUTTON, db().size, 1, 0.788, 0.137) else G.StopGlow(icon.glow) end
end

local function here()
  local _, kind = IsInInstance()
  return (kind == "party" or kind == "raid") and not UnitIsDeadOrGhost("player")
end

local function draw()
  local wants, any = {}, false
  local show = on() and here()
  for i, hand in ipairs(hands) do
    local s = state(hand) -- read everywhere, so that the end is known when the fight comes
    wants[i] = moving and "missing" or show and s or nil
    any = any or wants[i] ~= nil
  end
  if not any and not host then return end
  if not host then build() end
  local shown = {}
  for i, hand in ipairs(hands) do
    local icon, want = hand.icon, wants[i]
    icon:SetShown(want ~= nil)
    glow(icon, want == "missing")
    if want then
      shown[#shown + 1] = icon
      icon.tex:SetTexture(C_Spell.GetSpellTexture(hand.spell) or 136018)
      icon.time:SetText(want == "soon" and math.ceil((hand.ends - GetTime()) / 60) .. "m" or "")
    end
  end
  local size = db().size
  for i, icon in ipairs(shown) do
    icon:ClearAllPoints()
    icon:SetPoint("CENTER", host, "CENTER", (i - (#shown + 1) / 2) * (size + GAP), 0)
  end
end
ns.Imbue = draw

-- an imbue cast: out of a fight the next reading tells its hand; while the game hides it, it goes to the hand in
-- greatest need, as the game itself does not say which
local function cast(id)
  if secret(id) or not id then return end
  local name = C_Spell.GetSpellName(id)
  if secret(name) or not name then return end
  for _, rank1 in ipairs(IMBUES) do
    if C_Spell.GetSpellName(rank1) == name then
      ns.imbueCast = { spell = rank1, at = GetTime() }
      if inFight() then
        local worst
        for _, hand in ipairs(hands) do
          if hand.item and hand.ends and (not worst or hand.ends < worst.ends) then worst = hand end
        end
        if worst and not read(worst) then worst.ends = GetTime() + LASTS end
      end
      return true
    end
  end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, ev, _, _, id)
  if ev == "PLAYER_LOGIN" then
    if select(2, UnitClass("player")) ~= "SHAMAN" then return end
    for _, hand in ipairs(hands) do hand.spell = db()[hand.slot] or hand.spell end
    self:RegisterEvent("PLAYER_REGEN_DISABLED")
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    C_Timer.NewTicker(1, draw)
    return
  elseif ev == "PLAYER_REGEN_DISABLED" then fighting = true
  elseif ev == "PLAYER_REGEN_ENABLED" then fighting = false
  elseif ev == "UNIT_SPELLCAST_SUCCEEDED" and not cast(id) then return end
  draw()
end)

SLASH_MUUIMBUE1 = "/muuimbue"
SlashCmdList.MUUIMBUE = function()
  if select(2, UnitClass("player")) ~= "SHAMAN" then say("the weapon imbue icons are for shamans.") return end
  moving = not moving or nil
  if not host then build() end
  host:EnableMouse(moving or false)
  host:EnableMouseWheel(moving or false)
  host.hint:SetShown(moving or false)
  draw()
  say(moving and "drag the icons, the wheel sizes them, /muuimbue again when done."
    or "the icons wait for a missing imbue now, in dungeons and raids.")
  for _, hand in ipairs(hands) do
    local left = hand.ends and hand.ends - GetTime()
    say(hand.label .. ": " .. (not hand.item and "no weapon" or not left and "not known yet"
      or left <= 0 and "no imbue" or ("imbue for " .. math.ceil(left / 60) .. " min")))
  end
end
