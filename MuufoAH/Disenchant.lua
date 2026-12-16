-- What an uncommon or rare weapon or armour piece disenchants into on WoW Forever, and what that is worth
-- at the auction house. Source: wow-professions.com/forever/disenchanting-guide (by the level needed to
-- equip the item): up to that level, dust (average count), essence (average count), shard.
local _, ns = ...

local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local DE = {
  { 10, STRANGE,  1.5, 10938, 1.5, nil },   -- Lesser Magic Essence
  { 15, STRANGE,  2.5, 10939, 1.5, 10978 }, -- Greater Magic Essence, Small Glimmering Shard
  { 20, STRANGE,  5,   10998, 1.5, 10978 }, -- Lesser Astral Essence, Small Glimmering Shard
  { 25, SOUL,     1.5, 11082, 1.5, 11084 }, -- Greater Astral Essence, Large Glimmering Shard
  { 30, SOUL,     3.5, 11134, 1.5, 11138 }, -- Lesser Mystic Essence, Small Glowing Shard
  { 35, VISION,   1.5, 11135, 1.5, 11139 }, -- Greater Mystic Essence, Large Glowing Shard
  { 40, VISION,   3.5, 11174, 1.5, 11177 }, -- Lesser Nether Essence, Small Radiant Shard
  { 45, DREAM,    1.5, 11175, 1.5, 11178 }, -- Greater Nether Essence, Large Radiant Shard
  { 50, DREAM,    3.5, 16202, 1.5, 14343 }, -- Lesser Eternal Essence, Small Brilliant Shard
  { 55, ILLUSION, 1.5, 16203, 1.5, 14344 }, -- Greater Eternal Essence, Large Brilliant Shard
  { 60, ILLUSION, 3.5, 16203, 2,   14344 },
}
local NAME = {
  [10940] = "Strange Dust", [11083] = "Soul Dust", [11137] = "Vision Dust", [11176] = "Dream Dust", [16204] = "Illusion Dust",
  [10938] = "Lesser Magic Essence", [10939] = "Greater Magic Essence", [10998] = "Lesser Astral Essence",
  [11082] = "Greater Astral Essence", [11134] = "Lesser Mystic Essence", [11135] = "Greater Mystic Essence",
  [11174] = "Lesser Nether Essence", [11175] = "Greater Nether Essence", [16202] = "Lesser Eternal Essence",
  [16203] = "Greater Eternal Essence",
  [10978] = "Small Glimmering Shard", [11084] = "Large Glimmering Shard", [11138] = "Small Glowing Shard",
  [11139] = "Large Glowing Shard", [11177] = "Small Radiant Shard", [11178] = "Large Radiant Shard",
  [14343] = "Small Brilliant Shard", [14344] = "Large Brilliant Shard",
}
-- the average counts above, as the range the game drops
local RANGE = { [1.5] = "1-2", [2] = "1-3", [2.5] = "2-3", [3.5] = "2-5", [5] = "4-6" }
local NO_DE = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true }

-- value in copper and the breakdown lines { text, percent }, or nil when the item cannot be disenchanted or its parts have no price
function ns.Disenchant(itemID)
  if type(itemID) ~= "number" then return nil end
  local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local _, _, quality, ilvl, req, _, _, _, slot, _, _, classID = info(itemID)
  if quality ~= 2 and quality ~= 3 then return nil end
  if classID ~= 2 and classID ~= 4 then return nil end
  if not slot or slot == "" or NO_DE[slot] then return nil end
  local level = (req and req > 0) and req or ilvl
  if not level then return nil end
  local row
  for _, r in ipairs(DE) do if level <= r[1] then row = r break end end
  if not row then return nil end

  if quality == 3 then
    local p = row[6] and ns.AH(row[6])
    if not p then return nil end
    return p, { { NAME[row[6]] or "Shard", 100 } }
  end

  local dust, ess, shard = 0.75, 0.20, row[6] and 0.05 or 0
  if not row[6] then dust = 0.80 end
  if classID == 2 then dust, ess = ess, row[6] and 0.75 or 0.80 end
  local pd, pe, ps = ns.AH(row[2]), ns.AH(row[4]), row[6] and ns.AH(row[6])
  if not (pd and pe) then return nil end
  local total = dust * row[3] * pd + ess * row[5] * pe + (ps and shard * ps or 0)
  if total <= 0 then return nil end
  local parts = {
    { (RANGE[row[3]] or "") .. " " .. NAME[row[2]], dust * 100 },
    { (RANGE[row[5]] or "") .. " " .. NAME[row[4]], ess * 100 },
  }
  if row[6] then parts[#parts + 1] = { NAME[row[6]], shard * 100 } end
  return math.floor(total + 0.5), parts
end
