-- Which buff items are worth using now. Pure Lua: no WoW API. BuffData says what each buff spell
-- gives; the player's buffs and weapons are passed in (see adapters/Player.lua).
--
-- Buffs of one stat do not add up in this game: only the strongest counts. So an item is "covered"
-- when its own buff is on the player, or when the player's buffs already give every stat it would
-- give, each at least as strongly.
local _, ns = ...

local Buffs = {}
ns.Buffs = Buffs

Buffs.MAIN_HAND, Buffs.OFF_HAND = 16, 17
Buffs.HANDS = { Buffs.MAIN_HAND, Buffs.OFF_HAND }

-- Stats by who wants them. A stat in neither list is for everyone (Stamina, armor, resistances).
Buffs.PHYSICAL = { strength = true, agility = true, attackPower = true, rangedAttackPower = true,
	physicalDamage = true, critChance = true, hitChance = true, haste = true, dodge = true }
Buffs.CASTER = { intellect = true, spirit = true, spellDamage = true, healingPower = true, spellCrit = true,
	spellHit = true, manaRegen = true, maxMana = true, damageHoly = true, damageFire = true, damageNature = true,
	damageFrost = true, damageShadow = true, damageArcane = true }

Buffs.ROLES = { all = true, physical = true, caster = true }
-- The role of a class that has one whatever its talents; the others ("all") depend on them.
Buffs.CLASS_ROLE = { WARRIOR = "physical", ROGUE = "physical", HUNTER = "physical",
	MAGE = "caster", WARLOCK = "caster", PRIEST = "caster" }

-- "physical", "caster" or "all" for a class (the client's token, "WARRIOR").
function Buffs.Role(class)
	return Buffs.CLASS_ROLE[class] or "all"
end

local function Record(spellID)
	return spellID and ns.BuffData[spellID] or nil
end

function Buffs.Known(spellID)
	return Record(spellID) ~= nil
end

-- The item of this spell goes on a weapon.
function Buffs.IsWeapon(spellID)
	local record = Record(spellID)
	return record ~= nil and record.enchant ~= nil
end


local NOTHING = {}

-- What using the spell gives: { { stat, amount, unit } }, with the buffs it casts in turn. Shared: do
-- not change it. Empty for an unknown spell.
function Buffs.Gives(spellID)
	local record = Record(spellID)
	return record and record.stats or NOTHING
end

local function Key(stat)
	return stat.unit and (stat.stat .. ":" .. stat.unit) or stat.stat
end

-- auras: the player's buffs, { { spellId, points } } (points: the client's amounts, optional).
-- Returns the state Covered reads: { spells, best = { [stat] = amount }, measured }. A `scaled` buff
-- counts by the client's amounts only: with them it is `measured`, else its strength stays unknown.
function Buffs.State(auras)
	local state = { spells = {}, best = {}, measured = {}, only = {} }
	for _, aura in ipairs(auras or {}) do
		local spellID = aura.spellId
		if spellID then
			state.spells[spellID] = true
			local record = Record(spellID)
			local stats = record and record.stats or NOTHING
			local allLive = #stats > 0
			if record and record.only then state.only[record.only] = true end
			for _, stat in ipairs(stats) do
				local live = aura.points and aura.points[stat.index]
				live = type(live) == "number" and live > 0 and live or nil
				allLive = allLive and live ~= nil
				local amount = live or (not record.scaled and stat.amount) or 0
				local key = Key(stat)
				if amount > (state.best[key] or 0) then state.best[key] = amount end
			end
			if allLive then state.measured[spellID] = true end
		end
	end
	return state
end

-- Using the spell's item now would add nothing: its buff (or the one it casts) is on the player, or
-- every stat it gives is already there at least as strongly. A spell that is unknown, or gives more
-- than the table knows (`partial`), is never covered by stats.
function Buffs.Covered(spellID, state)
	if not spellID then return false end
	if state.spells[spellID] then return true end
	local record = Record(spellID)
	if not record then return false end
	-- The buff it casts is on. One Well Fed spell serves weak and strong meals: when the client told
	-- how strong the one on the player is, the stats below decide; else it counts as on.
	for _, cast in ipairs(record.via or {}) do
		local buff = Record(cast)
		if state.spells[cast] and not (buff and buff.scaled and state.measured[cast]) then return true end
	end
	local list = Buffs.Gives(spellID)
	if #list == 0 or record.partial then return false end
	for _, stat in ipairs(list) do
		if (state.best[Key(stat)] or 0) < stat.amount then return false end
	end
	return true
end

local function Fits(record, subClassID)
	local mask = record.weapons
	if not mask then return true end
	return type(subClassID) == "number" and math.floor(mask / 2 ^ subClassID) % 2 == 1
end

-- An enchant of the same series that is stronger than `enchantID` ("Sharpened +3" over "+2").
local function Stronger(record, enchantID)
	local own, there = ns.BuffEnchants[record.enchant], ns.BuffEnchants[enchantID]
	return own ~= nil and there ~= nil and own[1] == there[1] and own[2] > there[2]
end

-- The weapon slot to use the spell's item on, or nil when no weapon needs it. weapons: { [slot] =
-- { subClassID, enchantID (nil: none) } } for the hands that hold a weapon. Main hand first; `anyway`
-- takes a hand that fits though it has an enchant. tests/core/buff/buffs_spec.lua shows the rules.
function Buffs.WeaponSlot(spellID, weapons, anyway)
	local record = Record(spellID)
	if not (record and record.enchant) then return nil end
	for _, slot in ipairs(Buffs.HANDS) do
		local weapon = weapons and weapons[slot]
		if weapon and Fits(record, weapon.subClassID) then
			if anyway or not weapon.enchantID or Stronger(record, weapon.enchantID) then return slot end
		end
	end
	return nil
end

-- The player of `role` ("physical", "caster", "all") has a use for the spell's item. Stats that are
-- for everyone always count; a spell that is unknown, has no stats or is `partial` is wanted.
function Buffs.Wanted(spellID, role)
	if role == "all" or not Buffs.ROLES[role] then return true end
	local record = Record(spellID)
	if not record then return true end
	if record.enchant then return record.role == nil or record.role == role end
	local list = Buffs.Gives(spellID)
	if #list == 0 or record.partial then return true end
	local mine = role == "physical" and Buffs.PHYSICAL or Buffs.CASTER
	for _, stat in ipairs(list) do
		if mine[stat.stat] or not (Buffs.PHYSICAL[stat.stat] or Buffs.CASTER[stat.stat]) then return true end
	end
	return false
end

-- What changes the answers above, as one text: the list refreshes only when this changes.
function Buffs.Signature(auras, weapons)
	local parts = {}
	for _, aura in ipairs(auras or {}) do
		if aura.spellId and Record(aura.spellId) then
			local points = aura.points and table.concat(aura.points, ",") or ""
			parts[#parts + 1] = aura.spellId .. "=" .. points
		end
	end
	table.sort(parts)
	for _, slot in ipairs(Buffs.HANDS) do
		local weapon = weapons and weapons[slot]
		parts[#parts + 1] = slot .. ":" .. tostring(weapon and weapon.subClassID) .. ":" .. tostring(weapon and weapon.enchantID)
	end
	return table.concat(parts, ";")
end

local effects = {} -- spellID -> text -> effect

-- `effect` (EffectParser's, of the item's text), or one with the stats of BuffData when the parser
-- found none in a text the table knows: the list then shows "+50 Armor" and not the whole sentence.
-- Shared: do not change the result.
function Buffs.Effect(effect, spellID)
	if not effect or effect.partial or #effect.buffs > 0 or #effect.restores > 0 then return effect end
	local list = spellID and Buffs.Gives(spellID) or {}
	if #list == 0 then return effect end
	local byText = effects[spellID]
	if not byText then byText = {}; effects[spellID] = byText end
	local made = byText[effect.text]
	if made then return made end
	made = {}
	for key, value in pairs(effect) do made[key] = value end
	made.buffs, made.other = {}, {}
	for index, stat in ipairs(list) do
		local previous = made.buffs[index - 1]
		local same = previous and previous.amount == stat.amount and previous.unit == (stat.unit or "flat")
		made.buffs[index] = { stat = stat.stat, amount = stat.amount, unit = stat.unit or "flat", sign = 1, trigger = "use",
			group = same and previous.group or index }
	end
	byText[effect.text] = made
	return made
end

local families -- family -> { spellID... }, weakest first; made once

local function Families()
	if families then return families end
	families = {}
	for spellID, record in pairs(ns.BuffData) do
		if record.family then
			families[record.family] = families[record.family] or {}
			families[record.family][record.rank] = spellID
		end
	end
	return families
end

-- The buff spells the player can cast now: of each class spell the strongest rank that knows(spellID)
-- says the player has. In a fixed order (by the spell's first rank).
function Buffs.Castable(knows)
	local out = {}
	for family, ranks in pairs(Families()) do
		local best
		for rank = 1, table.maxn(ranks) do
			local spellID = ranks[rank]
			if spellID and knows(spellID) then best = spellID end
		end
		if best then out[#out + 1] = { family = family, spellID = best } end
	end
	table.sort(out, function(a, b) return a.family < b.family end)
	for i, spell in ipairs(out) do out[i] = spell.spellID end
	return out
end

-- The player already has a buff of the spell's group (see `only` in BuffData): one blessing, one
-- armor spell. Casting this one would only swap it.
function Buffs.Taken(spellID, state)
	local record = Record(spellID)
	return record ~= nil and record.only ~= nil and state.only[record.only] == true
end
