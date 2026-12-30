-- Lightning Bolt on EllesmereUI's Cooldown Manager glows at five stacks of Maelstrom Weapon (the owner, 28 Dec 2026).
-- EllesmereUI shows the stacks on that icon but offers no glow for it, as it is one it draws itself. The look is that of
-- his Bar Glow for Lightning Bolt on the action bar. Shamans only; /muubolt says what it reads.
-- And a big Maelstrom Weapon icon of our own, seen at five stacks alone, with the Action Button Glow in that Bar Glow's
-- color and the seconds the buff has left in its middle (the owner, 29 Dec): /muumael shows it
-- to be dragged and sized with the wheel, and puts it back to waiting.
-- The game may hide stacks from addons in a fight, but never how long a spell takes: at five the bolt is instant.
local _, ns = ...

local BOLT, WEAPON, FULL = 403, 408498, 5
-- Action Button Glow, which has two numbers: the Cooldown Manager counts the styles its own way
local CDM_BUTTON, BUTTON = 3, 2

local glows = {}        -- EllesmereUI's icon -> our frame on it
local broken            -- EllesmereUI changed under us: said once, then quiet

local function on() return not (MuufoAHDB and MuufoAHDB.options and MuufoAHDB.options.boltGlow == false) end
local function say(text) print("|cffd9a63aMuufo Moolah|r: " .. text) end
local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function nameOf(id) return C_Spell.GetSpellName and C_Spell.GetSpellName(id) end

-- the stacks, when they end and how long they last; nil while the game hides them (or there are none)
local function stacks()
  local name = nameOf(WEAPON)
  if not (name and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return end
  local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
  if not ok or secret(aura) or type(aura) ~= "table" then return end
  local n = aura.applications
  if secret(n) or type(n) ~= "number" then return end
  local ends, lasts = aura.expirationTime, aura.duration
  if secret(ends) or secret(lasts) or type(ends) ~= "number" or type(lasts) ~= "number" or lasts <= 0 then return n end
  return n, ends, lasts
end

-- how long the best rank he knows takes now, in milliseconds
local function castTime()
  local name = nameOf(BOLT)
  local info = name and C_Spell.GetSpellInfo(name) or C_Spell.GetSpellInfo(BOLT)
  local t = info and info.castTime
  if secret(t) or type(t) ~= "number" then return end
  return t
end

-- When the five end. Read from the buff while the game shows it; while it hides it, counted from the moment the fifth
-- came: a stack won after that begins the buff again, so the true end can only be later, never sooner.
local LASTS = 30 -- until his own buff has told how long it lasts
local ends, guessed

local function ready()
  local n, e, lasts = stacks()
  if n then
    if lasts then MuufoAHDB.maelstromLasts = lasts end
    if n < FULL then ends, guessed = nil, nil return false end
    ends, guessed = e, nil
    return true
  end
  if castTime() ~= 0 then ends, guessed = nil, nil return false end
  if not ends then ends, guessed = GetTime() + (MuufoAHDB.maelstromLasts or LASTS), true end
  return true
end

local function cdm() return EllesmereUI and EllesmereUI._ModuleNS and EllesmereUI._ModuleNS.EllesmereUICooldownManager end

-- every Lightning Bolt icon EllesmereUI drew itself on its bars
local function icons(m)
  local out, name = {}, nameOf(BOLT)
  for _, list in pairs(m.cdmBarIcons or {}) do
    for _, icon in ipairs(list) do
      local own = icon._isCustomSpellFrame and m._ecmeFC and m._ecmeFC[icon]
      local id = own and own.spellID
      if id and not secret(id) and (id == BOLT or nameOf(id) == name) then out[#out + 1] = icon end
    end
  end
  return out
end

-- the look of his Bar Glow for Lightning Bolt: style and color
local function look(m)
  local name = nameOf(BOLT)
  local bars = m.GetBarGlows and m.GetBarGlows()
  for key, list in pairs(bars and bars.assignments or {}) do
    local id = tonumber(tostring(key):match("^spell_(%d+)$"))
    if id and nameOf(id) == name then
      for _, e in ipairs(list) do
        if e.stackEnabled then
          local c
          if e.colorMode == "class" and EllesmereUI.GetClassColor then c = EllesmereUI.GetClassColor("SHAMAN")
          elseif e.colorMode == "custom" then c = e.glowColor end
          return e.glowStyle or 1, c and c.r, c and c.g, c and c.b
        end
      end
    end
  end
  return CDM_BUTTON -- with no Bar Glow of his to follow
end

local function stop(m, g)
  if g.lit then g.lit = nil m.StopNativeGlow(g) end
end

-- The icon at five -------------------------------------------------------------------------------------------

-- X and Y under an icon being placed, from the middle of the screen: typed, or a point at a time with the wheel (the
-- owner, 30 Dec: by mouse it never lands on the middle). Imbue.lua's icon has them too.
function ns.PlaceBoxes(icon, get, place)
  local p = CreateFrame("Frame", nil, icon)
  p:SetSize(170, 24)
  p:SetPoint("TOP", icon, "BOTTOM", 0, -30)
  p:EnableMouse(true)
  local all = {}
  for i, key in ipairs({ "x", "y" }) do
    local box = CreateFrame("EditBox", nil, p, "BackdropTemplate")
    if box.SetBackdrop then
      box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
      box:SetBackdropColor(0.055, 0.063, 0.082, 1)
      box:SetBackdropBorderColor(0.18, 0.21, 0.27, 1)
    end
    box:SetSize(56, 22)
    box:SetPoint("LEFT", p, "LEFT", 22 + (i - 1) * 88, 0)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlight)
    box:SetJustifyH("CENTER")
    local label = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("RIGHT", box, "LEFT", -6, 0)
    label:SetText(key:upper())
    local function put(v)
      if v then get()[key] = math.max(-3000, math.min(3000, math.floor(v + 0.5))) place() end
      p.Refresh()
    end
    box:SetScript("OnEnterPressed", function(self) put(tonumber(self:GetText())) self:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function(self) put(tonumber(self:GetText())) end)
    box:SetScript("OnEscapePressed", function(self) p.Refresh() self:ClearFocus() end)
    box:SetScript("OnTabPressed", function() all[3 - i]:SetFocus() end)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta) put(get()[key] + delta) end)
    all[i] = box
  end
  function p.Refresh()
    all[1]:SetText(tostring(get().x))
    all[2]:SetText(tostring(get().y))
  end
  p.boxes = all
  p.Refresh()
  p:Hide()
  return p
end

-- both icons to the middle once, as he asked; from then on they stand where he puts them
local function centerOnce(d)
  if not d.centered then d.x, d.centered = 0, true end
  return d
end
ns.CenterOnce = centerOnce

local SIZE, MIN, MAX = 64, 24, 200
local big, moving -- the icon, and whether it is shown to be placed

local function bigOn() return not (MuufoAHDB and MuufoAHDB.options and MuufoAHDB.options.maelstromIcon == false) end
local function bigDb()
  MuufoAHDB.maelstrom = MuufoAHDB.maelstrom or { x = 0, y = -60, size = SIZE }
  return centerOnce(MuufoAHDB.maelstrom)
end

local function place()
  local d = bigDb()
  big:SetSize(d.size, d.size)
  big.time:SetFont(STANDARD_TEXT_FONT, math.floor(d.size * 0.45), "OUTLINE")
  big:ClearAllPoints()
  big:SetPoint("CENTER", UIParent, "CENTER", d.x, d.y)
end

local function build()
  big = CreateFrame("Frame", "MuufoMaelstrom", UIParent)
  big:Hide()
  big:SetFrameStrata("HIGH")
  big:SetClampedToScreen(true)
  big:SetMovable(true)
  local edge = big:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(0, 0, 0, 1)
  local tex = big:CreateTexture(nil, "ARTWORK")
  tex:SetPoint("TOPLEFT", 1, -1)
  tex:SetPoint("BOTTOMRIGHT", -1, 1)
  tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  tex:SetTexture(C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(WEAPON) or 136099)
  big.glow = CreateFrame("Frame", nil, big)
  big.glow:SetAllPoints()
  local over = CreateFrame("Frame", nil, big) -- above the glow
  over:SetAllPoints()
  over:SetFrameLevel(big:GetFrameLevel() + 20)
  big.time = over:CreateFontString(nil, "OVERLAY")
  big.time:SetPoint("CENTER")
  local since = 0
  big:SetScript("OnUpdate", function(_, passed)
    since = since + passed
    if since < 0.1 then return end
    since = 0
    ns.MaelstromTime()
  end)
  big.hint = big:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  big.hint:SetPoint("TOP", big, "BOTTOM", 0, -10)
  big.hint:SetText("Drag to move, wheel to size, /muumael when done")
  big.hint:Hide()
  big.xy = ns.PlaceBoxes(big, bigDb, place)
  big:RegisterForDrag("LeftButton")
  big:SetScript("OnDragStart", big.StartMoving)
  big:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y = self:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local d = bigDb()
    d.x, d.y = math.floor(x - ux + 0.5), math.floor(y - uy + 0.5)
    place()
    self.xy.Refresh()
  end)
  big:SetScript("OnMouseWheel", function(_, delta)
    local d = bigDb()
    d.size = math.max(MIN, math.min(MAX, d.size + delta * 4))
    place()
    ns.BoltGlow()
  end)
  big:EnableMouse(false) -- never in the way of a click while it is not being placed
  big:EnableMouseWheel(false)
  place()
end

-- the seconds left, red for the last five
function ns.MaelstromTime()
  local left = ends and ends - GetTime() or moving and LASTS or 0
  if left > 0 then
    if left <= 5 then big.time:SetTextColor(1, 0.3, 0.25) else big.time:SetTextColor(1, 1, 1) end
    big.time:SetText(tostring(math.ceil(left)))
  else
    big.time:SetText("")
  end
end

local function drawBig(lit)
  lit = moving or (lit and bigOn())
  if not lit then
    if big and big:IsShown() then big:Hide() end
    return
  end
  if not big then build() end
  big:Show()
  ns.MaelstromTime()
  local G = EllesmereUI and EllesmereUI.Glows
  if not (G and G.StartGlow) then return end
  local m = cdm()
  local r, g, b, _
  if m then _, r, g, b = look(m) end
  r, g, b = r or 1, g or 0.788, b or 0.137
  local sign = table.concat({ r, g, b, bigDb().size }, " ")
  if big.sign ~= sign then
    big.sign = sign
    G.StartGlow(big.glow, BUTTON, bigDb().size, r, g, b)
  end
end

local function draw()
  local five = ready()
  drawBig(five)
  local m = cdm()
  if not (m and m.StartNativeGlow and m.StopNativeGlow and m.cdmBarIcons) then return end
  local lit, there = on() and five, {}
  if lit then
    local style, r, g, b = look(m)
    for _, icon in ipairs(icons(m)) do
      there[icon] = true
      local f = glows[icon]
      if not f then
        f = CreateFrame("Frame", nil, icon)
        f:SetAllPoints(icon)
        glows[icon] = f
      end
      f:SetFrameLevel(icon:GetFrameLevel() + 15)
      -- begun again only when the look or the icon's size is another
      local sign = table.concat({ style, r or "", g or "", b or "", math.floor((icon:GetWidth() or 0) + 0.5) }, " ")
      if f.lit ~= sign then
        m.StartNativeGlow(f, style, r, g, b)
        f.lit = sign
      end
    end
  end
  for icon, f in pairs(glows) do if not there[icon] then stop(m, f) end end
end

local function check()
  if broken then return end
  local ok, err = pcall(draw)
  if not ok then
    broken = err
    say("the Maelstrom glow stopped, EllesmereUI changed: " .. tostring(err))
  end
end
ns.BoltGlow = check

local events, soon = CreateFrame("Frame"), false
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, ev)
  if ev == "PLAYER_LOGIN" then
    if select(2, UnitClass("player")) ~= "SHAMAN" then return end
    self:RegisterUnitEvent("UNIT_AURA", "player")
    self:RegisterEvent("SPELL_UPDATE_USABLE")
    self:RegisterEvent("SPELLS_CHANGED")
    -- the icons may be drawn anew without a word to us
    C_Timer.NewTicker(1, check)
    return
  end
  if soon then return end
  soon = true
  C_Timer.After(0.05, function() soon = false check() end)
end)

SLASH_MUUBOLT1 = "/muubolt"
SlashCmdList.MUUBOLT = function()
  local m, t = cdm(), castTime()
  local n = stacks()
  say("Lightning Bolt takes " .. (t and (t / 1000 .. " s") or "?") .. ", Maelstrom Weapon stacks: "
    .. (n or "none, or hidden by the game")
    .. (ends and ends > GetTime() and (", " .. math.ceil(ends - GetTime()) .. " s left" .. (guessed and " (counted by us)" or "")) or "") .. ", icons on the Cooldown Manager: "
    .. (m and m.cdmBarIcons and #icons(m) or "no EllesmereUI") .. (broken and (", stopped: " .. tostring(broken)) or "")
    .. (on() and "" or ", turned off in /muuopt"))
end

SLASH_MUUMAEL1 = "/muumael"
SlashCmdList.MUUMAEL = function()
  if select(2, UnitClass("player")) ~= "SHAMAN" then say("the Maelstrom Weapon icon is for shamans.") return end
  moving = not moving or nil
  if not big then build() end
  big:EnableMouse(moving or false)
  big:EnableMouseWheel(moving or false)
  big.hint:SetShown(moving or false)
  big.xy:SetShown(moving or false)
  check()
  say(moving and "drag the Maelstrom Weapon icon or type its X and Y, the wheel sizes it, /muumael again when done."
    or "the Maelstrom Weapon icon waits for five stacks now.")
end
