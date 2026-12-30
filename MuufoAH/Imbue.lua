-- Windfury Weapon gone from a shaman's main hand (his own, not the totem's), seen in a fight too (the owner, 30 Dec
-- 2026: Blizzard's Cooldown Manager lists the totem alone, and EllesmereUI's reminder shows out of combat only).
-- A glowing icon while it is missing or is another imbue, and for its last five minutes with the time in its middle.
-- The last five minutes show everywhere, a missing one everywhere but in cities and inns (the owner, 30 Dec: at first
-- it was in dungeons and raids alone, and he took it for broken); /muuimbue shows the icon to be dragged and sized with the wheel.
-- In a fight the game may hide weapon buffs from addons or answer that there are none, so there only a "yes" is
-- believed and the rest is counted from the end read before it.
local _, ns = ...

local WINDFURY = 8232
local LASTS, SOON = 3600, 300 -- how long an imbue lasts, and when to warn
local TOTEM = 20              -- what comes with less than this is a totem's, renewed every few seconds, not his own
local BUTTON = 2              -- Action Button Glow in EllesmereUI.Glows
local SIZE, MIN, MAX = 56, 24, 160
local IMBUES = { 8017, 8024, 8033, WINDFURY } -- rank one of Rockbiter, Flametongue, Frostbrand, Windfury
local MAIN = 16

local icon, moving
local fighting = false
local item, ends, empty -- the weapon held; when its imbue ends, 0 for none, nil for not known; since when it reads none
local last              -- the imbue cast last and when

local function on() return not (MuufoAHDB and MuufoAHDB.options and MuufoAHDB.options.imbueIcon == false) end
local function say(text) print("|cffd9a63aMuufo Moolah|r: " .. text) end
local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function db()
  MuufoAHDB.imbue = MuufoAHDB.imbue or { x = 0, y = 120, size = SIZE }
  return ns.CenterOnce(MuufoAHDB.imbue)
end

local function inFight()
  return fighting or InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player"))
    or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) or false
end

-- the weapon in the main hand, nil for none or a fishing pole
local function weapon()
  local id = GetInventoryItemID("player", MAIN)
  if secret(id) or not id then return end
  local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
  if class == 2 and sub ~= 20 then return id end
end

-- seconds the imbue has left; nil for none; false while the game hides it. A stone or an oil is no imbue.
local function read()
  if not (C_Item.GetWeaponEnchantInfo and Enum.WeaponSlot and Enum.ItemEnchantType) then return false end
  local ok, list = pcall(C_Item.GetWeaponEnchantInfo, Enum.WeaponSlot.MainHand)
  if not ok or secret(list) then return false end
  for _, e in ipairs(type(list) == "table" and list or {}) do
    if secret(e.hasEnchant) or secret(e.enchantType) or secret(e.timeLeft) then return false end
    if e.hasEnchant and e.enchantType == Enum.ItemEnchantType.Imbue and (e.timeLeft or 0) > 0 then
      return e.timeLeft / 1000
    end
  end
end

-- the seconds left when the icon is due, 0 for missing; nil when all is well or not known
local function due()
  local now, id = GetTime(), weapon()
  if id ~= item then item, ends, empty = id, nil, nil end -- another weapon: nothing known of it
  if not id then return end
  local left = read()
  if left and left < TOTEM and (ends or 0) < now + left - 5 then left = nil end
  if left then
    -- put on anew: which imbue, the game does not say, but the cast does
    if (not ends or now + left > ends + 2) and last and now - last.at < 5 then db().other = not last.windfury or nil end
    ends, empty = now + left, nil
  elseif left == nil and not inFight() then
    -- twice in a row, so that a moment's empty answer as a fight begins is no loss
    if empty and now - empty >= 0.9 then ends = 0 else empty = empty or now end
  end
  if not ends then return end
  if ends <= now or db().other then return 0 end
  if ends - now <= SOON then return ends - now end
end

local function place()
  local d = db()
  icon:SetSize(d.size, d.size)
  icon.time:SetFont(STANDARD_TEXT_FONT, math.floor(d.size * 0.36), "OUTLINE")
  icon:ClearAllPoints()
  icon:SetPoint("CENTER", UIParent, "CENTER", d.x, d.y)
end

local function build()
  icon = CreateFrame("Frame", "MuufoImbue", UIParent)
  icon:Hide()
  icon:SetFrameStrata("HIGH")
  icon:SetClampedToScreen(true)
  icon:SetMovable(true)
  local edge = icon:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(0, 0, 0, 1)
  icon.tex = icon:CreateTexture(nil, "ARTWORK")
  icon.tex:SetPoint("TOPLEFT", 1, -1)
  icon.tex:SetPoint("BOTTOMRIGHT", -1, 1)
  icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon.tex:SetTexture(C_Spell.GetSpellTexture(WINDFURY) or 136018)
  icon.glow = CreateFrame("Frame", nil, icon)
  icon.glow:SetAllPoints()
  local over = CreateFrame("Frame", nil, icon) -- above the glow
  over:SetAllPoints()
  over:SetFrameLevel(icon:GetFrameLevel() + 20)
  icon.time = over:CreateFontString(nil, "OVERLAY")
  icon.time:SetPoint("CENTER")
  icon.hint = icon:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  icon.hint:SetPoint("TOP", icon, "BOTTOM", 0, -10)
  icon.hint:SetText("Drag to move, wheel to size, /muuimbue when done")
  icon.hint:Hide()
  icon.xy = ns.PlaceBoxes(icon, db, place)
  icon:RegisterForDrag("LeftButton")
  icon:SetScript("OnDragStart", icon.StartMoving)
  icon:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local d = db()
    d.x, d.y = math.floor(x - ux + 0.5), math.floor(y - uy + 0.5)
    place()
    self.xy.Refresh()
  end)
  icon:SetScript("OnMouseWheel", function(_, delta)
    local d = db()
    d.size = math.max(MIN, math.min(MAX, d.size + delta * 4))
    place()
    ns.Imbue()
  end)
  icon:EnableMouse(false) -- never in the way of a click while it is not being placed
  icon:EnableMouseWheel(false)
  place()
end

local function here(left)
  if UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return false end
  return left and left > 0 or not IsResting()
end

local function draw()
  local left = due() -- read everywhere, so that the end is known when the fight comes
  if moving then left = SOON - 1 elseif not (on() and here(left)) then left = nil end
  if not left then
    if icon then icon:Hide() end
    return
  end
  if not icon then build() end
  icon:Show()
  local secs = math.ceil(left)
  icon.time:SetText(secs > 0 and ("%d:%02d"):format(math.floor(secs / 60), secs % 60) or "")
  if secs <= 60 then icon.time:SetTextColor(1, 0.3, 0.25) else icon.time:SetTextColor(1, 1, 1) end
  local G = EllesmereUI and EllesmereUI.Glows
  if G and G.StartGlow and icon.lit ~= db().size then
    icon.lit = db().size
    G.StartGlow(icon.glow, BUTTON, db().size, 1, 0.788, 0.137)
  end
end
ns.Imbue = draw

-- an imbue cast: out of a fight the next reading tells whether it went on the main hand; while the game hides it,
-- Windfury is taken to
local function cast(id)
  if secret(id) or not id then return end
  local name = C_Spell.GetSpellName(id)
  if secret(name) or not name then return end
  for _, rank1 in ipairs(IMBUES) do
    if C_Spell.GetSpellName(rank1) == name then
      last = { windfury = rank1 == WINDFURY, at = GetTime() }
      if last.windfury and item and inFight() and not read() then
        ends, db().other = GetTime() + LASTS, nil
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
  if select(2, UnitClass("player")) ~= "SHAMAN" then say("the Windfury Weapon icon is for shamans.") return end
  moving = not moving or nil
  if not icon then build() end
  icon:EnableMouse(moving or false)
  icon:EnableMouseWheel(moving or false)
  icon.hint:SetShown(moving or false)
  icon.xy:SetShown(moving or false)
  draw()
  local left = ends and ends - GetTime()
  say(moving and "drag the icon or type its X and Y, the wheel sizes it, /muuimbue again when done."
    or "the icon waits for Windfury Weapon to run out now.")
  say("Main hand: " .. (not item and "no weapon" or not left and "not known yet" or left <= 0 and "no imbue"
    or ((db().other and "another imbue" or "Windfury Weapon") .. " for " .. math.ceil(left / 60) .. " min")))
end
