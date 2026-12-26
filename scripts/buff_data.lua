-- Make QuickConsumBar/core/buff/BuffData.lua from the game's public data tables (wago.tools CSV exports,
-- downloaded by scripts/buff_data.sh into a folder). Run by that script; Lua 5.1.
-- Usage: lua5.1 scripts/buff_data.lua <folder with the CSV files> <output file> [report]
--   report: print what could not be mapped (aura types without a stat) instead of writing the file.
local folder, output, mode = arg[1], arg[2], arg[3]
assert(folder and output, "usage: buff_data.lua <csv folder> <output file> [report]")

-- CSV ----------------------------------------------------------------------------------------------

-- Rows of a CSV file as { [column name] = text }, for the columns in `keep` only. Quoted fields may
-- hold commas, line breaks and doubled quotes.
local function Read(name, keep)
	local file = assert(io.open(folder .. "/" .. name .. ".csv", "rb"), "missing " .. name .. ".csv")
	local text = file:read("*a")
	file:close()
	local rows, fields, pos, length = {}, {}, 1, #text
	local header, wanted
	local function EndRow()
		if not header then
			header, wanted = fields, {}
			for index, column in ipairs(header) do
				if keep[column] then wanted[index] = column end
			end
		else
			local row = {}
			for index, column in pairs(wanted) do row[column] = fields[index] end
			rows[#rows + 1] = row
		end
		fields = {}
	end
	while pos <= length do
		local char = text:sub(pos, pos)
		if char == '"' then
			local value, from = {}, pos + 1
			while true do
				local quote = text:find('"', from, true)
				if text:sub(quote + 1, quote + 1) == '"' then
					value[#value + 1] = text:sub(from, quote)
					from = quote + 2
				else
					value[#value + 1] = text:sub(from, quote - 1)
					pos = quote + 1
					break
				end
			end
			fields[#fields + 1] = table.concat(value)
		else
			local stop = text:find("[,\r\n]", pos) or length + 1
			fields[#fields + 1] = text:sub(pos, stop - 1)
			pos = stop
		end
		local separator = text:sub(pos, pos)
		if separator == "," then
			pos = pos + 1
			if pos > length or text:find("^[\r\n]", pos) then fields[#fields + 1] = "" end
		end
		if text:find("^[\r\n]", pos) or pos > length then
			EndRow()
			pos = text:find("[^\r\n]", pos) or length + 1
		end
	end
	return rows
end

local function Keep(...)
	local keep = {}
	for _, column in ipairs({ ... }) do keep[column] = true end
	return keep
end

-- Game rules ---------------------------------------------------------------------------------------

local CONSUMABLE = 0
local ON_USE = 0 -- ItemEffect.TriggerType
local ENCHANT_ITEM_TEMPORARY = 54 -- SpellEffect.Effect
local APPLY_AURA = { [6] = true, [35] = true, [27] = true, [65] = true, [119] = true, [128] = true, [129] = true }
local TRIGGER_SPELL = { [64] = true, [32] = true, [140] = true, [151] = true }
local TRIGGER_WITH_VALUE = 227 -- casts EffectTriggerSpell with this effect's points as its amount
local PERIODIC_TRIGGER = { [23] = true, [42] = true, [TRIGGER_WITH_VALUE] = true } -- aura types that cast EffectTriggerSpell
local CLASS_SKILLS = 7 -- SkillLine.CategoryID
local MIN_SECONDS = 120 -- shorter stat auras are procs and cooldowns, not buffs to keep up

local STATS = { [0] = "strength", [1] = "agility", [2] = "stamina", [3] = "intellect", [4] = "spirit" }
local ALL_STATS = { "strength", "agility", "stamina", "intellect", "spirit" }
local SCHOOLS = { [2] = "holy", [4] = "fire", [8] = "nature", [16] = "frost", [32] = "shadow", [64] = "arcane" }
local ARMOR, ALL_MAGIC = 1, 126

local function Schools(mask, prefix, all)
	if mask % 128 == ALL_MAGIC or mask % 128 == 127 then return { all } end
	local out = {}
	for bit, school in pairs(SCHOOLS) do
		if math.floor(mask / bit) % 2 == 1 then out[#out + 1] = prefix .. school:sub(1, 1):upper() .. school:sub(2) end
	end
	table.sort(out)
	return out
end

-- Aura type -> function(misc) returning the stat keys it changes (nil: none), and the unit.
local AURAS = {
	[29] = { function(misc) return misc == -1 and ALL_STATS or STATS[misc] and { STATS[misc] } end },
	[22] = { function(misc)
		local out = Schools(misc - misc % 2, "resist", "resistAll")
		if misc % 2 == ARMOR then table.insert(out, 1, "armor") end
		return out
	end },
	[83] = { function(misc) return misc % 2 == ARMOR and { "armor" } or nil end },
	[674] = { function(misc) return misc % 2 == ARMOR and { "armor" } or nil end },
	[99] = { function() return { "attackPower" } end },
	[124] = { function() return { "rangedAttackPower" } end },
	[13] = { function(misc)
		local out = Schools(misc - misc % 2, "damage", "spellDamage")
		if misc % 2 == 1 then table.insert(out, 1, "physicalDamage") end
		return out
	end },
	[135] = { function() return { "healingPower" } end },
	[34] = { function() return { "health" } end },
	[230] = { function() return { "health" } end },
	[35] = { function(misc) return misc == 0 and { "maxMana" } or nil end },
	[85] = { function(misc) return misc == 0 and { "manaRegen" } or nil end, "per5" },
	[84] = { function() return { "healthRegen" } end, "per5" },
	[52] = { function() return { "critChance" } end, "percent" },
	[57] = { function() return { "spellCrit" } end, "percent" },
	[71] = { function() return { "spellCrit" } end, "percent" },
	[54] = { function() return { "hitChance" } end, "percent" },
	[55] = { function() return { "spellHit" } end, "percent" },
	[31] = { function() return { "movementSpeed" } end, "percent" },
	[137] = { function(misc) return misc == -1 and ALL_STATS or STATS[misc] and { STATS[misc] } end, "percent" },
	[49] = { function() return { "dodge" } end, "percent" },
	[161] = { function() return { "healthRegen" } end, "per5" },
	[24] = { function(misc) return misc == 0 and { "manaRegen" } or nil end, "per5" },
	[15] = { function() return { "thorns" } end },
	[290] = { function() return { "critChance" } end, "percent" },
	[193] = { function() return { "haste" } end, "percent" },
}

-- Tables -------------------------------------------------------------------------------------------

local items = {} -- itemID -> { classID, subClassID }
for _, row in ipairs(Read("Item.enUS", Keep("ID", "ClassID", "SubclassID"))) do
	items[tonumber(row.ID)] = { classID = tonumber(row.ClassID), subClassID = tonumber(row.SubclassID) }
end

local itemNames = {}
for _, row in ipairs(Read("ItemSparse.enUS", Keep("ID", "Display_lang"))) do itemNames[tonumber(row.ID)] = row.Display_lang end

local itemEffects = {} -- ItemEffect ID -> spellID, for Use effects
for _, row in ipairs(Read("ItemEffect.enUS", Keep("ID", "TriggerType", "SpellID"))) do
	if tonumber(row.TriggerType) == ON_USE and tonumber(row.SpellID) > 0 then itemEffects[tonumber(row.ID)] = tonumber(row.SpellID) end
end

local itemSpells = {} -- spellID -> { itemID... }: the consumables that cast it
for _, row in ipairs(Read("ItemXItemEffect.enUS", Keep("ItemEffectID", "ItemID"))) do
	local itemID, spellID = tonumber(row.ItemID), itemEffects[tonumber(row.ItemEffectID)]
	local item = items[itemID]
	if spellID and item and item.classID == CONSUMABLE and itemNames[itemID] then
		itemSpells[spellID] = itemSpells[spellID] or {}
		table.insert(itemSpells[spellID], itemID)
	end
end

local effects = {} -- spellID -> { effect rows, by index }
for _, row in ipairs(Read("SpellEffect.enUS", Keep("SpellID", "EffectIndex", "Effect", "EffectAura", "EffectBasePointsF",
	"EffectMiscValue_0", "EffectTriggerSpell", "DifficultyID"))) do
	if tonumber(row.DifficultyID) == 0 then
		local spellID = tonumber(row.SpellID)
		effects[spellID] = effects[spellID] or {}
		table.insert(effects[spellID], { index = tonumber(row.EffectIndex) + 1, effect = tonumber(row.Effect),
			aura = tonumber(row.EffectAura), points = tonumber(row.EffectBasePointsF), misc = tonumber(row.EffectMiscValue_0),
			trigger = tonumber(row.EffectTriggerSpell) })
	end
end
for _, list in pairs(effects) do table.sort(list, function(a, b) return a.index < b.index end) end

local durations = {}
for _, row in ipairs(Read("SpellDuration.enUS", Keep("ID", "Duration"))) do durations[tonumber(row.ID)] = tonumber(row.Duration) / 1000 end
local seconds = {} -- spellID -> seconds, nil for no duration
local passive = {} -- spellID -> true: a talent or trait, not a spell to cast
local PASSIVE = 64 -- SpellMisc.Attributes_0 bit
for _, row in ipairs(Read("SpellMisc.enUS", Keep("SpellID", "DurationIndex", "DifficultyID", "Attributes_0"))) do
	if tonumber(row.DifficultyID) == 0 then
		local spellID = tonumber(row.SpellID)
		seconds[spellID] = durations[tonumber(row.DurationIndex)]
		passive[spellID] = math.floor((tonumber(row.Attributes_0) % 2 ^ 32) / PASSIVE) % 2 == 1 or nil
	end
end

local spellNames = {}
for _, row in ipairs(Read("SpellName.enUS", Keep("ID", "Name_lang"))) do spellNames[tonumber(row.ID)] = row.Name_lang end

local auraTexts = {}
for _, row in ipairs(Read("Spell.enUS", Keep("ID", "Description_lang", "AuraDescription_lang"))) do
	auraTexts[tonumber(row.ID)] = { use = row.Description_lang, aura = row.AuraDescription_lang }
end

local classSkill = {}
for _, row in ipairs(Read("SkillLine.enUS", Keep("ID", "CategoryID"))) do
	if tonumber(row.CategoryID) == CLASS_SKILLS then classSkill[tonumber(row.ID)] = true end
end
local classSpells = {}
for _, row in ipairs(Read("SkillLineAbility.enUS", Keep("SkillLine", "Spell"))) do
	if classSkill[tonumber(row.SkillLine)] then classSpells[tonumber(row.Spell)] = true end
end

local enchants = {} -- enchantID -> { name, amount }
for _, row in ipairs(Read("SpellItemEnchantment.enUS", Keep("ID", "Name_lang", "Effect_0", "EffectArg_0"))) do
	enchants[tonumber(row.ID)] = { name = row.Name_lang, effect = tonumber(row.Effect_0), arg = tonumber(row.EffectArg_0) }
end

local reagents = {} -- spellID -> true when casting it uses up an item
for _, row in ipairs(Read("SpellReagents.enUS", Keep("SpellID", "Reagent_0"))) do
	if tonumber(row.Reagent_0) > 0 then reagents[tonumber(row.SpellID)] = true end
end

local weaponMasks = {} -- spellID -> mask of the weapon subclasses it can be used on
for _, row in ipairs(Read("SpellEquippedItems.enUS", Keep("SpellID", "EquippedItemClass", "EquippedItemSubclass"))) do
	if tonumber(row.EquippedItemClass) == 2 then weaponMasks[tonumber(row.SpellID)] = tonumber(row.EquippedItemSubclass) end
end

-- Records ------------------------------------------------------------------------------------------

local unmapped = {} -- aura type -> { count, example }

-- The stat changes of one spell's own auras: { { stat, amount, unit, index } }.
-- Second result: true when the spell also has an aura no stat is known for, so the list is not all it gives.
local function OwnStats(spellID, anyDuration)
	local out, partial = {}, false
	if not anyDuration and (seconds[spellID] or 0) < MIN_SECONDS then return out, false end -- eating, drinking, procs
	for _, effect in ipairs(effects[spellID] or {}) do
		if APPLY_AURA[effect.effect] and effect.aura > 0 and effect.points > 0 then
			local map = AURAS[effect.aura]
			local stats = map and map[1](effect.misc)
			if stats then
				for _, stat in ipairs(stats) do
					out[#out + 1] = { stat = stat, amount = effect.points, unit = map[2], index = effect.index }
				end
			elseif not map and not PERIODIC_TRIGGER[effect.aura] then
				local seen = unmapped[effect.aura] or { count = 0, spellID = spellID }
				seen.count = seen.count + 1
				unmapped[effect.aura] = seen
				partial = true
			end
		end
	end
	return out, partial
end

-- The spells a spell casts in turn (a meal casts its Well Fed buff): { { spell, value } }. value: the
-- amount the cast spell gets from this one (one Well Fed spell serves many meals, each with its own
-- amount); nil when the cast spell has its own.
local function Triggered(spellID)
	local out = {}
	for _, effect in ipairs(effects[spellID] or {}) do
		local aura = APPLY_AURA[effect.effect] and PERIODIC_TRIGGER[effect.aura]
		if (TRIGGER_SPELL[effect.effect] or aura) and effect.trigger > 0 and effect.trigger ~= spellID then
			local value = aura and effect.aura == TRIGGER_WITH_VALUE and effect.points > 0 and effect.points or nil
			out[#out + 1] = { spell = effect.trigger, value = value }
		end
	end
	return out
end

local function Enchant(spellID)
	for _, effect in ipairs(effects[spellID] or {}) do
		if effect.effect == ENCHANT_ITEM_TEMPORARY and effect.misc > 0 then return effect.misc end
	end
end

local CASTER = { intellect = true, spirit = true, spellDamage = true, healingPower = true, spellCrit = true,
	spellHit = true, manaRegen = true, maxMana = true }
local ENCHANT_DAMAGE, ENCHANT_PROC, ENCHANT_EQUIP_SPELL = 2, 1, 3 -- SpellItemEnchantment.Effect

-- Who a temporary weapon enchant is for: "physical" (more weapon damage, a proc on hit), "caster" (it
-- gives caster stats), or nil (anyone: a fishing lure).
local function EnchantRole(enchantID)
	local enchant = enchants[enchantID]
	if not enchant then return nil end
	if enchant.effect == ENCHANT_DAMAGE or enchant.effect == ENCHANT_PROC then return "physical" end
	if enchant.effect ~= ENCHANT_EQUIP_SPELL then return nil end
	local stats = OwnStats(enchant.arg, true)
	if #stats == 0 then return nil end
	for _, stat in ipairs(stats) do
		if not (CASTER[stat.stat] or stat.stat:find("^damage%u")) then return "physical" end
	end
	return "caster"
end

local records = {} -- spellID -> record

-- A buff spell of its own: a class spell, or the spell a consumable casts in turn.
-- scaled: its amounts come from the spell that casts it, so the table's own are placeholders.
local function AuraRecord(spellID, scaled, anyDuration)
	local record = records[spellID]
	if not record then
		local stats, partial = OwnStats(spellID, anyDuration)
		if #stats == 0 then return nil end
		record = { stats = stats, partial = partial or nil, name = spellNames[spellID] }
		records[spellID] = record
	end
	if scaled then record.scaled = true end
	return record
end

local itemRecords = {}
for spellID, itemIDs in pairs(itemSpells) do
	table.sort(itemIDs)
	local stats, partial = OwnStats(spellID)
	local record = { stats = stats, partial = partial or nil, name = itemNames[itemIDs[1]], item = itemIDs[1], via = {} }
	local function Cast(cast)
		local buff = AuraRecord(cast.spell, cast.value ~= nil)
		if not buff then return end
		record.via[#record.via + 1] = cast.spell
		record.partial = record.partial or buff.partial
		for _, stat in ipairs(buff.stats) do
			record.stats[#record.stats + 1] = { stat = stat.stat, amount = cast.value or stat.amount, unit = stat.unit, index = stat.index }
		end
	end
	for _, cast in ipairs(Triggered(spellID)) do
		Cast(cast)
		for _, deeper in ipairs(Triggered(cast.spell)) do Cast(deeper) end
	end
	local enchantID = Enchant(spellID)
	if enchantID then
		record.enchant, record.weapons, record.role = enchantID, weaponMasks[spellID], EnchantRole(enchantID)

	end
	local timed = (seconds[spellID] or 0) >= MIN_SECONDS or #record.via > 0 or enchantID
	if timed and (#record.stats > 0 or #record.via > 0 or enchantID) then itemRecords[spellID] = record end
end
-- After all of them, so a spell both cast by an item and cast in turn keeps what the casting found.
for spellID, record in pairs(itemRecords) do
	local own = records[spellID]
	if own then
		record.scaled = own.scaled
		if #record.stats == 0 then record.stats = own.stats end
	end
	records[spellID] = record
end

-- Class spells: a buff that lasts (or an aura with no end), cast without a reagent. Spells of one name
-- are one `family` (its lowest spell ID), `rank` 1 the weakest. `only`: the player can have one buff of
-- that group at a time (one blessing per paladin, one armor spell, one aura).
local ONLY = { { "^Blessing of ", "blessing" }, { " Armor$", "armor" }, { "^Demon Skin$", "armor" }, { " Aura$", "aura" },
	{ "^Aspect of ", "aspect" } }
local function Only(name)
	for _, rule in ipairs(ONLY) do
		if name:find(rule[1]) then return rule[2] end
	end
end
local families = {} -- name -> { spellID... }
for spellID in pairs(classSpells) do
	local length = seconds[spellID]
	local name = spellNames[spellID] or ""
	-- Without an end only what the player switches between (an aura, an aspect): the rest are forms and traits.
	local lasts = length and (length >= MIN_SECONDS or (length < 0 and Only(name)))
	if lasts and not passive[spellID] and not reagents[spellID] and not itemRecords[spellID] then
		local record = records[spellID] or AuraRecord(spellID, false, true)
		if record and name ~= "" then
			families[name] = families[name] or {}
			table.insert(families[name], spellID)
		end
	end
end
for name, ids in pairs(families) do
	table.sort(ids, function(a, b)
		local amountA, amountB = records[a].stats[1].amount, records[b].stats[1].amount
		if amountA ~= amountB then return amountA < amountB end
		return a < b
	end)
	local family = math.huge
	for _, spellID in ipairs(ids) do family = math.min(family, spellID) end
	for rank, spellID in ipairs(ids) do
		local record = records[spellID]
		record.family, record.rank, record.only = family, rank, Only(name)
	end
end

-- Output -------------------------------------------------------------------------------------------

if mode == "report" then
	local types = {}
	for aura in pairs(unmapped) do types[#types + 1] = aura end
	table.sort(types, function(a, b) return unmapped[a].count > unmapped[b].count end)
	for _, aura in ipairs(types) do
		local seen = unmapped[aura]
		local texts = auraTexts[seen.spellID] or {}
		print(string.format("aura %d x%d  e.g. %d %s | %s | %s", aura, seen.count, seen.spellID,
			tostring(spellNames[seen.spellID]), tostring(texts.use), tostring(texts.aura)))
	end
	local count = 0
	for _ in pairs(records) do count = count + 1 end
	print(count .. " records")
	return
end

local function Stat(stat)
	local text = string.format('{ stat = "%s", amount = %s, index = %d', stat.stat, tostring(stat.amount), stat.index)
	if stat.unit then text = text .. string.format(', unit = "%s"', stat.unit) end
	return text .. " }"
end

local function Line(spellID, record)
	local parts = {}
	if #record.stats > 0 then
		local stats = {}
		for i, stat in ipairs(record.stats) do stats[i] = Stat(stat) end
		parts[#parts + 1] = "stats = { " .. table.concat(stats, ", ") .. " }"
	end
	if record.via and #record.via > 0 then parts[#parts + 1] = "via = { " .. table.concat(record.via, ", ") .. " }" end
	if record.enchant then
		parts[#parts + 1] = "enchant = " .. record.enchant
		if record.weapons and record.weapons > 0 then parts[#parts + 1] = "weapons = " .. record.weapons end
		if record.role then parts[#parts + 1] = 'role = "' .. record.role .. '"' end
	end
	if record.family then
		parts[#parts + 1] = "family = " .. record.family
		parts[#parts + 1] = "rank = " .. record.rank
	end
	if record.only then parts[#parts + 1] = 'only = "' .. record.only .. '"' end
	if record.scaled then parts[#parts + 1] = "scaled = true" end
	if record.partial then parts[#parts + 1] = "partial = true" end
	local note = record.item and (record.item .. " " .. tostring(record.name)) or tostring(record.name)
	return string.format("\t[%d] = { %s }, -- %s", spellID, table.concat(parts, ", "), note)
end

local ids = {}
for spellID in pairs(records) do ids[#ids + 1] = spellID end
table.sort(ids)

local enchantIDs, seenEnchant = {}, {}
for _, spellID in ipairs(ids) do
	local enchantID = records[spellID].enchant
	if enchantID and not seenEnchant[enchantID] then
		seenEnchant[enchantID] = true
		enchantIDs[#enchantIDs + 1] = enchantID
	end
end
table.sort(enchantIDs)

local out = assert(io.open(output, "wb"))
out:write([[
-- What each buff spell gives, for Buffs. Generated by scripts/buff_data.sh from the game's data tables:
-- do not edit by hand, run the script again. Pure Lua: data only.
-- Per spell: `stats` (stat key, amount, and `index`, the place of that amount in the client's aura
-- points; for an item's spell also what the buffs it casts give), `via` (the buff spells it casts in
-- turn, as a meal casts Well Fed), `scaled` (a buff whose amounts come from the spell that casts it:
-- the ones here are placeholders), `partial` (it also gives something no stat is known for), for a
-- class spell its `family` (the spells of one name), `rank` in it (1 the weakest) and `only` (a group
-- the player has one buff of at a time: one blessing, one armor spell), and for a weapon
-- item its temporary `enchant` and the `weapons` it fits (a bit per weapon subclass; none: any
-- weapon) and whose it is (`role`: "physical" or "caster"; none: anyone's). The comment names the first
-- consumable that casts the spell; without one it is a class spell.
local _, ns = ...

ns.BuffData = {
]])
for _, spellID in ipairs(ids) do out:write(Line(spellID, records[spellID]), "\n") end
out:write("}\n\n-- Temporary weapon enchants that come in strengths (\"Sharpened +2\"): { series, strength }. A stronger\n-- one of the same series is worth putting over a weaker one.\nns.BuffEnchants = {\n")
for _, enchantID in ipairs(enchantIDs) do
	local name = enchants[enchantID] and enchants[enchantID].name or ""
	local series, strength = name:match("^(.-) %+(%d+)$")
	if series then out:write(string.format('\t[%d] = { "%s", %s },\n', enchantID, series, strength)) end
end
out:write("}\n")
out:close()
print(#ids .. " spells, " .. #enchantIDs .. " weapon enchants -> " .. output)
