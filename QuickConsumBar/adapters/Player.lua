-- Read the player through the WoW API.
local _, ns = ...

local Player = {}
ns.Player = Player

function Player.Level()
	return UnitLevel("player")
end

-- Secure frames (the clickable rows) cannot change now.
function Player.InCombat()
	return InCombatLockdown()
end

-- Player.FullColor: the text colour `full` when `resource` ("health", "mana" or "both") is full, else
-- `normal`. Health (and sometimes mana) is secret to addons, so the client picks the colour through a
-- step curve. The result can be secret too: pass it straight to SetTextColor (colour:GetRGB()).
local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0

local function Readable(v)
	return v ~= nil and not (issecretvalue and issecretvalue(v))
end

local curves = {}
local function StepCurve(normal, full)
	curves[normal] = curves[normal] or {}
	local curve = curves[normal][full]
	if not curve then
		curve = C_CurveUtil.CreateColorCurve()
		curve:SetType(Enum.LuaCurveType.Step)
		curve:AddPoint(0, normal)
		curve:AddPoint(1, full) -- only exactly 100 % reaches this point
		curves[normal][full] = curve
	end
	return curve
end

-- Mana is full: true, false, or nil when it is secret. No mana bar counts as full.
local function ManaFull()
	local current, max = UnitPower("player", MANA), UnitPowerMax("player", MANA)
	if not (Readable(current) and Readable(max)) then return nil end
	return max == 0 or current >= max
end

function Player.FullColor(resource, normal, full)
	if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and UnitHealthPercent) then return normal end
	local curve = StepCurve(normal, full)
	if resource == "health" then
		return UnitHealthPercent("player", false, curve)
	elseif resource == "mana" then
		local manaFull = ManaFull()
		if manaFull ~= nil then return manaFull and full or normal end
		return UnitPowerPercent("player", MANA, false, curve)
	elseif resource == "both" then
		if ManaFull() then return UnitHealthPercent("player", false, curve) end
	end
	return normal
end

local function Secret(v)
	return issecretvalue ~= nil and issecretvalue(v)
end

-- The player's buffs the addon can read: { { spellId, points } } (see Buffs.State). Out of combat the
-- client shows them all; a buff it keeps secret is left out.
function Player.Auras()
	local auras = {}
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return auras end
	for index = 1, 40 do
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
		if not ok or aura == nil then break end
		if not Secret(aura) and not Secret(aura.spellId) and aura.spellId then
			local points = {}
			if type(aura.points) == "table" and not Secret(aura.points) then
				for i, value in ipairs(aura.points) do points[i] = not Secret(value) and value or 0 end
			end
			auras[#auras + 1] = { spellId = aura.spellId, points = points }
		end
	end
	return auras
end

local WEAPON_CLASS = 2 -- Enum.ItemClass.Weapon
local HANDS = { 16, 17 } -- main hand, off hand

-- The temporary enchant on the weapon in `slot`, or nil.
local function EnchantID(slot)
	local read = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
	if read then
		local ok, info = pcall(read, slot)
		if ok and type(info) == "table" and not Secret(info) and not Secret(info.enchantID) then return info.enchantID end
		if ok then return nil end
	end
	if not GetWeaponEnchantInfo then return nil end
	local mainHas, _, _, mainID, offHas, _, _, offID = GetWeaponEnchantInfo()
	if Secret(mainHas) or Secret(offHas) then return nil end
	if slot == 16 then return mainHas and (mainID or 0) or nil end
	return offHas and (offID or 0) or nil
end

-- The weapons in the player's hands: { [slot] = { subClassID, enchantID } } (see Buffs.WeaponSlot). A
-- hand with a shield, another off-hand item or nothing has no entry.
function Player.Weapons()
	local weapons = {}
	if not GetInventoryItemID then return weapons end
	for _, slot in ipairs(HANDS) do
		local itemID = GetInventoryItemID("player", slot)
		if itemID and not Secret(itemID) then
			local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
			if classID == WEAPON_CLASS then weapons[slot] = { subClassID = subClassID, enchantID = EnchantID(slot) } end
		end
	end
	return weapons
end

-- The class token ("WARRIOR", see Buffs.Role), or nil when the client does not tell.
function Player.Class()
	if not UnitClass then return nil end
	local _, class = UnitClass("player")
	return class
end

-- The player has learned the spell (a class spell of BuffData) and can cast it.
function Player.KnowsSpell(spellID)
	local known = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsSpellKnown or IsPlayerSpell
	if not known then return false end
	local ok, result = pcall(known, spellID)
	return ok and not Secret(result) and result == true
end

-- A spell's name, icon and description for a list row; nil for what the client does not have yet.
function Player.SpellInfo(spellID)
	local spells = C_Spell
	if not spells then return nil, nil, nil end
	return spells.GetSpellName and spells.GetSpellName(spellID) or nil,
		spells.GetSpellTexture and spells.GetSpellTexture(spellID) or nil,
		spells.GetSpellDescription and spells.GetSpellDescription(spellID) or nil
end
