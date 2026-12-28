-- Lightning Bolt on EllesmereUI's Cooldown Manager glows at five stacks of Maelstrom Weapon (the owner, 28 Dec 2026).
-- EllesmereUI shows the stacks on that icon but offers no glow for it, as it is one it draws itself. The look is that of
-- his Bar Glow for Lightning Bolt on the action bar. Shamans only; /muubolt says what it reads.
-- The game may hide stacks from addons in a fight, but never how long a spell takes: at five the bolt is instant.
local _, ns = ...

local BOLT, WEAPON, FULL = 403, 408498, 5
local DEFAULT_STYLE = 2 -- Action Button Glow, with no Bar Glow of his to follow

local glows = {}        -- EllesmereUI's icon -> our frame on it
local broken            -- EllesmereUI changed under us: said once, then quiet

local function on() return not (MuufoAHDB and MuufoAHDB.options and MuufoAHDB.options.boltGlow == false) end
local function say(text) print("|cffd9a63aMuufo Moolah|r: " .. text) end
local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function nameOf(id) return C_Spell.GetSpellName and C_Spell.GetSpellName(id) end

-- the stacks, or nil while the game hides them (or there are none)
local function stacks()
  local name = nameOf(WEAPON)
  if not (name and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return end
  local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
  if not ok or secret(aura) or type(aura) ~= "table" then return end
  local n = aura.applications
  if secret(n) or type(n) ~= "number" then return end
  return n
end

-- how long the best rank he knows takes now, in milliseconds
local function castTime()
  local name = nameOf(BOLT)
  local info = name and C_Spell.GetSpellInfo(name) or C_Spell.GetSpellInfo(BOLT)
  local t = info and info.castTime
  if secret(t) or type(t) ~= "number" then return end
  return t
end

local function ready()
  local n = stacks()
  if n then return n >= FULL end
  return castTime() == 0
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
  return DEFAULT_STYLE
end

local function stop(m, g)
  if g.lit then g.lit = nil m.StopNativeGlow(g) end
end

local function draw()
  local m = cdm()
  if not (m and m.StartNativeGlow and m.StopNativeGlow and m.cdmBarIcons) then return end
  local lit, there = on() and ready(), {}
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
    say("the Lightning Bolt glow stopped, EllesmereUI changed: " .. tostring(err))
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
  local m, t, n = cdm(), castTime(), stacks()
  say("Lightning Bolt takes " .. (t and (t / 1000 .. " s") or "?") .. ", Maelstrom Weapon stacks: "
    .. (n or "none, or hidden by the game") .. ", icons on the Cooldown Manager: "
    .. (m and m.cdmBarIcons and #icons(m) or "no EllesmereUI") .. (broken and (", stopped: " .. tostring(broken)) or "")
    .. (on() and "" or ", turned off in /muuopt"))
end
