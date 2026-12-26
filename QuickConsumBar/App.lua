-- Use cases: open, close and refresh the wheel. No WoW API; the view is passed in.
--
-- View: { Render(entries, category), Show(), Hide(), HideNow(), IsShown(): boolean }
-- The view's rows are secure buttons: a left-click uses the item. They cannot change in combat, so
-- the list never opens in combat (food cannot be eaten in combat anyway).
local _, ns = ...

local App = {}
ns.App = App

App.category = ns.Categories.FOOD

-- onBlocked (optional): called when the list cannot open because of combat.
-- later (optional): later(fn) runs fn once on the next frame. With it, many refresh reasons in one
-- frame while the list is open (a burst of item data) make one refresh; without it each runs at once.
function App.Init(view, onBlocked, later)
	App.view, App.onBlocked, App.later = view, onBlocked, later
end

-- How many refreshes in one open may find an item's Use text missing before the list stops
-- waiting for it: some food has no Use text at all, and the list must not wait for it forever.
App.MAX_TRIES = 3

-- itemID -> true for each item whose data the list still waits for. App.waiting: any.
App.waitingFor = {}
-- itemID -> refreshes in this open that found its Use text missing.
local tries = {}
-- itemID -> its Use text, once read whole.
local texts = {}

local function Wait(itemID)
	App.waitingFor[itemID] = true
	App.waiting = true
end

local function InCategory(slot)
	return ns.Categories.Matches(App.category, slot)
end

-- Usable items in the category, strongest first, with the fields of Effect.Fill (`detail` is only to
-- show). Sets App.waiting while data may still arrive, and App.waitingFor to the items it is for.
-- With the debug option debugEffectTexts: App.samples (or all of EffectSamples) instead of the bags.
local function BagEntries()
	local slots = ns.Bags.Scan(InCategory)
	for _, slot in ipairs(slots) do
		if slot.itemLevel == nil and InCategory(slot) then Wait(slot.itemID) end
	end
	local subClass = {}
	for _, slot in ipairs(slots) do subClass[slot.itemID] = slot.subClassID end
	local entries = ns.Inventory.Collect(slots, App.category, ns.Player.Level())
	for _, entry in ipairs(entries) do entry.subClassID = subClass[entry.itemID] end
	return entries
end

-- Debug option: how many samples one open shows, so the list does not fill the screen.
App.SAMPLES_MIN = 3
App.SAMPLES_MAX = 12
App.random = math.random

-- SAMPLES_MIN to SAMPLES_MAX samples, each picked at random, in EffectSamples order.
local function PickSamples()
	local all = ns.EffectSamples
	local order = {}
	for i = 1, #all do order[i] = i end
	local count = App.random(math.min(App.SAMPLES_MIN, #all), math.min(App.SAMPLES_MAX, #all))
	for i = 1, count do
		local j = App.random(i, #all)
		order[i], order[j] = order[j], order[i]
	end
	local picked = {}
	for i = 1, count do picked[i] = order[i] end
	table.sort(picked)
	local samples = {}
	for i, index in ipairs(picked) do samples[i] = all[index] end
	return samples
end

-- Debug option: the sample Use texts instead of the bags, each with its own text.
local function SampleEntries()
	local entries = {}
	for i, sample in ipairs(App.samples or ns.EffectSamples) do
		entries[i] = { itemID = sample.itemID, count = 1, name = sample.name, quality = 1,
			icon = ns.Items.Icon(sample.itemID), effectText = sample.text }
	end
	return entries
end

-- Whose buffs to list (Options "buffRole"): the choice, or with "auto" the role of the player's class.
function App.Role()
	local choice = ns.Options.Get("buffRole")
	if choice ~= "auto" then return choice end
	return ns.Buffs.Role(ns.Player.Class())
end

-- A sample has no subclass: it is food or drink.
local function Kind(entry, effect, spellID)
	if entry.subClassID == nil then return ns.Groups.Kind(effect) end
	return ns.Groups.KindOf(entry.subClassID, effect,
		{ weapon = ns.Buffs.IsWeapon(spellID), known = #ns.Buffs.Gives(spellID) > 0 })
end

-- The player's own buff spells worth casting now, as entries with `spell` in place of an itemID: the
-- strongest rank known of each, for the player's role, left out while covered or while another buff
-- of its group is on (hide: Options "hideActiveBuffs").
local function SpellEntries(state, role, hide)
	local out = {}
	local full, dim = ns.Options.Get("fullEffectText"), ns.Options.Get("dimWhenFull")
	for _, spellID in ipairs(ns.Buffs.Castable(ns.Player.KnowsSpell)) do
		local on = hide and (ns.Buffs.Covered(spellID, state) or ns.Buffs.Taken(spellID, state))
		if ns.Buffs.Wanted(spellID, role) and not on then
			local name, icon, text = ns.Player.SpellInfo(spellID)
			local entry = { spell = spellID, spellID = spellID, name = name or tostring(spellID), icon = icon, count = 1,
				quality = 1, unit = "player", stay = true }
			local shown = { text = text ~= nil and text ~= "" and text or entry.name, restores = {}, buffs = {}, procs = {}, other = {} }
			ns.Effect.Fill(entry, ns.Buffs.Effect(shown, spellID), full)
			entry.kind, entry.dimWhenFull = "spell", dim
			out[#out + 1] = entry
		end
	end
	return out
end

-- Of all consumables, those worth showing now, missing buffs first (Groups.Sort). Left out: items of
-- no kind, buffs of another role, and (Options "hideActiveBuffs") what the player's buffs or weapon
-- enchants already cover. A weapon item gets `targetSlot`, the hand it goes on.
local function Missing(entries)
	local auras, weapons = ns.Player.Auras(), ns.Player.Weapons()
	App.buffKey = ns.Buffs.Signature(auras, weapons)
	local state, role = ns.Buffs.State(auras), App.Role()
	local hide, potions = ns.Options.Get("hideActiveBuffs"), ns.Options.Get("potions")
	local out = {}
	for _, entry in ipairs(entries) do
		local kind, spellID, keep = entry.kind, entry.spellID, false
		if kind == "potion" then
			keep = potions
		elseif kind == "weapon" then
			entry.targetSlot = ns.Buffs.Wanted(spellID, role) and ns.Buffs.WeaponSlot(spellID, weapons, not hide) or nil
			keep = entry.targetSlot ~= nil
		elseif kind == "food" or kind == "drink" then
			keep = not (hide and ns.Buffs.Covered(spellID, state))
		elseif kind then
			keep = ns.Buffs.Wanted(spellID, role) and not (hide and ns.Buffs.Covered(spellID, state))
			entry.unit = "player" -- a scroll goes on the player, not on a friendly target
		end
		entry.stay = ns.Groups.BUFF_KINDS[kind] or nil -- the list stays open for the next buff
		if keep then out[#out + 1] = entry end
	end
	if ns.Options.Get("classSpells") then
		for _, entry in ipairs(SpellEntries(state, role, hide)) do out[#out + 1] = entry end
	end
	return ns.Groups.Sort(out)
end

function App.Entries()
	App.category = ns.Options.Get("buffItems") and ns.Categories.CONSUMABLES or ns.Categories.FOOD
	App.waiting, App.waitingFor = false, {}
	local entries = ns.Options.Get("debugEffectTexts") and SampleEntries() or BagEntries()
	local full, dim = ns.Options.Get("fullEffectText"), ns.Options.Get("dimWhenFull")
	for _, entry in ipairs(entries) do
		local id = entry.itemID
		local text = entry.effectText or texts[id] or ns.Items.EffectText(id)
		local effect = ns.Effect.Read(text, not entry.effectText and ns.Items.SpellID(id) or nil)
		-- A partly loaded text would show half an effect, so show none and wait. A missing text may still
		-- be loading, or may not exist: wait only MAX_TRIES times. So too for a stale effect, which can
		-- show the client's own text meanwhile.
		local known = effect
		if effect and effect.partial and effect.stale then
			tries[id] = (tries[id] or 0) + 1
			if tries[id] <= App.MAX_TRIES then Wait(id) end
		elseif effect and effect.partial then
			Wait(id)
			known = nil
		elseif effect == nil then
			tries[id] = (tries[id] or 0) + 1
			if tries[id] <= App.MAX_TRIES then Wait(id) end
		elseif not entry.effectText then
			texts[id] = text
		end
		local spellID = not entry.effectText and ns.Items.SpellID(id) or nil
		ns.Effect.Fill(entry, ns.Buffs.Effect(known, spellID), full)
		entry.spellID = spellID
		entry.kind = Kind(entry, effect, spellID)
		entry.dimWhenFull = dim -- the view greys name and icon while `resource` is full
	end
	if not ns.Options.Get("buffItems") then return entries end
	return Missing(entries)
end


function App.Refresh()
	App.queued = false
	App.view:Render(App.Entries(), App.category)
end

-- Refresh the open list: on the next frame when Init got `later`, so many calls in one frame make
-- one refresh.
local function RefreshSoon()
	if not App.later then
		App.Refresh()
		return
	end
	if App.queued then return end
	App.queued = true
	App.later(function()
		if App.queued and App.view:IsShown() then App.Refresh() end
		App.queued = false
	end)
end

-- opts (optional): { anchor (see ActionBar.Anchor), press (stay open like Key behaviour Press once) }.
function App.Open(opts)
	if ns.Player.InCombat() then
		if App.onBlocked then App.onBlocked() end
		return
	end
	-- A new pick on each open only: a refresh while the list is open keeps the same samples.
	if ns.Options.Get("debugEffectTexts") then App.samples = PickSamples() end
	tries = {}
	App.Refresh()
	App.view:Show(opts)
end

-- A button that opens the list next to itself, or closes it: the minimap button with its `anchor`
-- (see ActionBar.AnchorFor), or without one the action bar button (macro "/qcb toggle"). The list
-- stays open until closed, as with Key behaviour Press once: a slot cannot tell press from release.
function App.Toggle(anchor)
	if App.view:IsShown() then
		App.Close()
		return
	end
	if not anchor then
		-- Without its button (an error in another addon's frame), the list still opens, by the cursor.
		local ok, found = pcall(ns.ActionBar.Anchor)
		anchor = ok and found or nil
	end
	App.Open({ anchor = anchor, press = true })
end

function App.Close()
	App.view:Hide()
end

-- Key behaviour (Options "keyMode"): "hold" shows the list while the key is held; "press" opens it
-- on one press and closes it on the next.
function App.OnBinding(keystate)
	if ns.Options.Get("keyMode") == "press" then
		if keystate == "up" then return end
		if App.view:IsShown() then App.Close() else App.Open() end
	elseif keystate == "up" then
		App.Close()
	else
		App.Open()
	end
end

function App.OnBagsChanged()
	if App.view:IsShown() then RefreshSoon() end
end

-- The player's buffs or weapon enchants may have changed (UNIT_AURA, UNIT_INVENTORY_CHANGED). Refresh
-- an open list only when what it reads of them did: these events come often.
function App.OnBuffsChanged()
	if not (App.view:IsShown() and ns.Options.Get("buffItems")) then return end
	if ns.Buffs.Signature(ns.Player.Auras(), ns.Player.Weapons()) == App.buffKey then return end
	RefreshSoon()
end

-- Data of `itemID` arrived (GET_ITEM_INFO_RECEIVED). Refresh only an open list that waits for that
-- item: the client loads other items in bursts of hundreds (login, vendors, loot), and those must
-- not redraw the list. itemID nil: any item.
function App.OnItemDataLoaded(itemID)
	if not (App.waiting and App.view:IsShown()) then return end
	if itemID ~= nil and not App.waitingFor[itemID] then return end
	RefreshSoon()
end

-- Combat is about to start. Close at once: secure rows cannot be hidden in combat.
function App.OnCombatStart()
	App.view:HideNow()
end
