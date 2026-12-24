--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Darkheart Thicket Trash", 1466)
if not mod then return end
mod.displayName = CL.trash
mod:RegisterEnableMob(
	95771, -- Dreadsoul Ruiner
	99359, -- Rotheart Keeper
	99358, -- Rotheart Dryad
	101679, -- Dreadsoul Poisoner
	95772, -- Frenzied Nightclaw
	95766, -- Crazed Razorbeak
	95779, -- Festerhide Grizzly
	100531, -- Bloodtainted Fury
	113398, -- Bloodtainted Fury
	100527, -- Dreadfire Imp
	101991 -- Nightmare Dweller
)

local mark = {
  ["{rt1}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t",
  ["{rt2}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_2:0|t",
  ["{rt3}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:0|t",
  ["{rt4}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_4:0|t",
  ["{rt5}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_5:0|t",
  ["{rt6}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_6:0|t",
  ["{rt7}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:0|t",
  ["{rt8}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t"
}
--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: first cast after the mob is pulled (first damage event, or first Throw Spear / Firebolt cast)
local pullTimers = {
	[101679] = {{200684, 11.5}}, -- Dreadsoul Poisoner: Nightmare Toxin (12.1, 11.6)
	[95772] = {{225484, 6.6}}, -- Frenzied Nightclaw: Grievous Rip (6.7, 7.5, 7.4)
	[95779] = {{200580, 5.6}, {218755, 9.7}}, -- Festerhide Grizzly: Maddening Roar (5.9, 5.9, 5.7), Spew Corruption (10.0, 10.0, 9.8)
	[99358] = {{198904, 9.8}}, -- Rotheart Dryad: Poison Spear (9.9, 10.0, 9.9, 9.8)
	[99359] = {{198916, 9.8}}, -- Rotheart Keeper: Vile Burst (9.9, 9.9, 9.9)
	[101991] = {{204243, 7.1}}, -- Nightmare Dweller: Tormenting Eye (7.4, 7.2, 7.4, 7.8; sooner when it was pulled before its first hit)
	[100527] = {{201399, 12.9}}, -- Dreadfire Imp: Dread Inferno (14.1, 13.0)
}

-- Tauri: {cooldown, longest time the cast can come after the bar ended}
-- A table = cooldown after the mob's nth cast, `loop` after that: these vary with no other cast to explain it
local cooldowns = {
	[200684] = {{12.4, 11.3, 12.8, 14.8, 13.7, 11.2, loop = 11.2}, 4}, -- Nightmare Toxin
	[225484] = {15.9, 2}, -- Grievous Rip (15.9-16.4)
	[200580] = {24, 2}, -- Maddening Roar (24.0-24.1)
	[218755] = {30, 2}, -- Spew Corruption (30.0-30.1)
	[198904] = {20, 2}, -- Poison Spear (20.0-20.2)
	[198916] = {{15.1, 16.7, 16.1, 16.4, 18, 16.4, loop = 16.1}, 2.5}, -- Vile Burst
	[204243] = {18, 2}, -- Tormenting Eye (18.0-18.1)
	[201399] = {20, 2.5}, -- Dread Inferno (20.0-20.2, later when a Firebolt is in progress)
}

local mobBars = {} -- [GUID] = {[key] = {text, due, count, missed, timer}}, exists from the pull until we leave combat

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.ruiner = "Dreadsoul Ruiner"
	L.Rotheart = "Rotheart Keeper"
	L.Dryad = "Rotheart Dryad"
	L.poisoner = "Dreadsoul Poisoner"
	L.nightclaw = "Frenzied Nightclaw"
	L.razorbeak = "Crazed Razorbeak"
	L.grizzly = "Festerhide Grizzly"
	L.fury = "Bloodtainted Fury"
	L.imp = "Dreadfire Imp"
	L.dweller = "Nightmare Dweller"
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		--[[ Dreadsoul Ruiner ]]--
		200658, -- Star Shower
		
		--[[ Rotheart Keeper ]]--
		198916, -- Vile Mushroom
		
		--[[ Rotheart Dryad ]]--
		{198904, "SAY"}, -- Poison Spear

		--[[ Dreadsoul Poisoner ]]--
		{200684, "SAY"}, -- Nightmare Toxin

		--[[ Frenzied Nightclaw ]]--
		225484, -- Grievous Rip

		--[[ Crazed Razorbeak ]]--
		200768, -- Propelling Charge

		--[[ Festerhide Grizzly ]]--
		200580, -- Maddening Roar
		218759, -- Corruption Pool
		198408, -- Corruption Pool
		218755, -- Spew Corruption

		--[[ Bloodtainted Fury ]]--
		201226, -- Blood Assault
		201272, -- Blood Bomb
		225562, -- Blood Metamorphosis

		--[[ Dreadfire Imp ]]--
		201399, -- Dread Inferno

		--[[ Nightmare Dweller ]]--
		204243, -- Tormenting Eye
	}, {
		[200658] = L.ruiner,
		[198904] = L.Dryad,
		[198916] = L.Rotheart,
		[200684] = L.poisoner,
		[225484] = L.nightclaw,
		[200768] = L.razorbeak,
		[200580] = L.grizzly,
		[201226] = L.fury,
		[201399] = L.imp,
		[204243] = L.dweller,
	}
end

function mod:OnBossEnable()
	self:RegisterMessage("BigWigs_OnBossEngage", "Disable")
	mobBars = {}

	-- pull detection for the first-cast bars
	self:Log("SWING_DAMAGE", "PullDamage", "*")
	self:Log("SWING_MISSED", "PullDamage", "*")
	self:Log("RANGE_DAMAGE", "PullDamage", "*")
	self:Log("RANGE_MISSED", "PullDamage", "*")
	self:Log("SPELL_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_MISSED", "PullDamage", "*")
	self:Log("SPELL_PERIODIC_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_CAST_START", "PullCast", 198723) -- Throw Spear (Rotheart Dryad)
	self:Death("MobDied", 101679, 95772, 95779, 99358, 99359, 101991, 100527)

	--[[ Dreadsoul Ruiner ]]--
	self:Log("SPELL_CAST_START", "Interrupts", 200658) -- Star Shower

	--[[ Dreadfire Imp ]]--
	self:Log("SPELL_CAST_START", "DreadInferno", 201399)
	self:Log("SPELL_CAST_START", "Firebolt", 201411)

	--[[ Nightmare Dweller ]]--
	self:Log("SPELL_CAST_SUCCESS", "TormentingEye", 204243)

	--[[ Frenzied Nightclaw ]]--
	self:Log("SPELL_DAMAGE", "GrievousRip", 225484) -- no SPELL_CAST_SUCCESS on Tauri
	self:Log("SPELL_MISSED", "GrievousRip", 225484)

	--[[ Dreadsoul Poisoner ]]--
	self:Log("SPELL_CAST_SUCCESS", "NightmareToxin", 200684)
	self:Log("SPELL_AURA_APPLIED", "NightmareToxinApplied", 200684)
	self:Log("SPELL_AURA_REMOVED", "NightmareToxinRemoved", 200684)
	
	--[[ Rotheart Dryad ]]--
	self:Log("SPELL_CAST_START", "PoisonSpear", 198904)
	self:Log("SPELL_AURA_APPLIED", "PoisonSpearApplied", 198904)
	self:Log("SPELL_AURA_REMOVED", "PoisonSpearRemoved", 198904)

	--[[ Crazed Razorbeak, Festerhide Grizzly ]]--
	self:Log("SPELL_CAST_START", "Casts", 200768, 201226, 225562) -- Propelling Charge, Blood Assault, Blood Metamorphosis
	self:Log("SPELL_CAST_START", "MaddeningRoar", 200580) --Maddening Roar
	self:Log("SPELL_CAST_SUCCESS", "SpewCorruption", 218755) --Spew Corruption
	
	--[[ Bloodtainted Fury ]]--
	self:Log("SPELL_CAST_SUCCESS", "BloodBomb", 201272)

	--[[ Festerhide Grizzly ]]--
	self:Log("SPELL_AURA_APPLIED", "CorruptionPool", 218759)
	self:Log("SPELL_PERIODIC_DAMAGE", "CorruptionPool", 218759)
	self:Log("SPELL_PERIODIC_MISSED", "CorruptionPool", 218759)
	self:Log("SPELL_AURA_APPLIED", "CorruptionPool", 198408)
	self:Log("SPELL_PERIODIC_DAMAGE", "CorruptionPool", 198408)
	self:Log("SPELL_PERIODIC_MISSED", "CorruptionPool", 198408)
	
	self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "OutOfCombat")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- Per-mob timers: "Spell {mark}" for a marked mob, otherwise "Spell (n)". Packmates casting within
-- 1s of each other share one numbered bar.
do
	local function stopBar(self, key, text)
		local now = GetTime()
		for _, bars in next, mobBars do
			local bar = bars[key]
			if bar and bar.text == text and bar.due > now then return end -- a packmate still uses it
		end
		self:StopBar(text)
	end

	local function removeBar(self, guid, key)
		local bar = mobBars[guid][key]
		if bar then
			self:CancelTimer(bar.timer)
			mobBars[guid][key] = nil
		end
		return bar
	end

	-- returns the bar text and true when a packmate's bar already shows this cast
	local function getText(self, guid, key, due, ownText)
		local spell = self:SpellName(key)
		local unit = self:GetUnitIdByGUID(guid)
		local raidIndex = unit and GetRaidTargetIndex(unit)
		if raidIndex and raidIndex > 0 then
			return CL.other:format(spell, mark["{rt" .. raidIndex .. "}"])
		end

		local used = {} -- [text] = when the bar of a packmate ends
		for _, bars in next, mobBars do
			local bar = bars[key] -- our own bar was removed already
			if bar then
				used[bar.text] = math.max(bar.due, used[bar.text] or 0)
			end
		end
		local free
		for i = 1, 8 do
			local text = CL.count:format(spell, i)
			if used[text] and math.abs(used[text] - due) < 1 then
				return text, true
			elseif not used[text] or used[text] - GetTime() < 1 then -- unused or about to end
				if not free or text == ownText then
					free = text
				end
			end
		end
		return free or CL.count:format(spell, 1)
	end

	local function getCooldown(key, count)
		local cd = cooldowns[key][1]
		return type(cd) == "table" and (cd[count] or cd.loop) or cd
	end

	-- count = casts of this mob so far (lost ones included), missed = casts lost in a row
	function mod:MobBar(key, guid, length, count, missed)
		if not mobBars[guid] then mobBars[guid] = {} end
		local old = removeBar(self, guid, key)
		local due = GetTime() + length
		local text, shared = getText(self, guid, key, due, old and old.text)
		if old and old.text ~= text then
			stopBar(self, key, old.text)
		end
		mobBars[guid][key] = {
			text = text,
			due = due,
			count = count or 0,
			missed = missed or 0,
			timer = self:ScheduleTimer("MobCastMissed", length + cooldowns[key][2], guid, key),
		}
		if not shared then
			self:CDBar(key, length, text, key)
		end
	end

	-- A cast that comes due while the mob is stunned (or silenced, ...) is lost, but the cooldown keeps
	-- running: the next cast comes a full cooldown after the lost one. No cast seen = show that one.
	function mod:MobCastMissed(guid, key)
		local bar = mobBars[guid] and mobBars[guid][key]
		if not bar then return end
		if bar.missed < 3 then
			local count = bar.count + 1
			self:MobBar(key, guid, bar.due + getCooldown(key, count) - GetTime(), count, bar.missed + 1)
		else -- probably not fighting anymore
			removeBar(self, guid, key)
		end
	end

	function mod:MobCast(key, guid)
		local bar = mobBars[guid] and mobBars[guid][key]
		local count = (bar and bar.count or 0) + 1
		self:MobBar(key, guid, getCooldown(key, count), count)
	end

	-- The mob started another cast: an ability that comes due during it is cast right after it
	function mod:DelayMobBar(key, guid, castTime)
		local bar = mobBars[guid] and mobBars[guid][key]
		local left = bar and bar.due - GetTime()
		if left and left > 0 and left < castTime then
			self:MobBar(key, guid, castTime, bar.count, bar.missed)
		end
	end

	function mod:CheckPull(guid)
		if not guid or mobBars[guid] then return end
		local timers = pullTimers[self:MobId(guid)]
		if timers then
			for i = 1, #timers do
				self:MobBar(timers[i][1], guid, timers[i][2])
			end
		end
	end

	function mod:MobDied(args)
		local guid = args.destGUID
		if not mobBars[guid] then return end
		for key in next, cooldowns do
			local bar = removeBar(self, guid, key)
			if bar then
				stopBar(self, key, bar.text)
			end
		end
		-- the entry stays until we leave combat: DoTs of a dead mob must not count as a new pull
	end

	function mod:OutOfCombat()
		if UnitAffectingCombat("player") then return end -- fires again when we leave combat
		for i = 1, 4 do
			if UnitAffectingCombat("party" .. i) then -- we died or dropped combat: wait for the group
				self:ScheduleTimer("OutOfCombat", 2)
				return
			end
		end
		for _, bars in next, mobBars do
			for _, bar in next, bars do
				self:CancelTimer(bar.timer)
				self:StopBar(bar.text)
			end
		end
		mobBars = {}
	end
end

function mod:PullDamage(args)
	self:CheckPull(args.sourceGUID)
	self:CheckPull(args.destGUID)
end

function mod:PullCast(args)
	self:CheckPull(args.sourceGUID)
end

do
	local prev = nil
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, unit, _, _, spellGUID, spellId)
		if spellId == 198799 and spellGUID ~= prev then
			prev = spellGUID
			self:Message(198916, "Important", "Long")
			self:MobCast(198916, UnitGUID(unit))
		end	
	end
end

-- Rotheart Dryad

function mod:PoisonSpear(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:PoisonSpearApplied(args)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
	end
	self:TargetMessage(args.spellId, args.destName, "Important", "Alert", nil, nil, self:Dispeller("poison"))
	self:TargetBar(args.spellId, 12, args.destName)
end

function mod:PoisonSpearRemoved(args)
	if self:Me(args.destGUID) then
		self:Message(args.spellId, "Positive", "Info", CL.removed:format(args.spellName))
	end
	self:StopBar(args.spellId, args.destName)
end

do
	local prevTable = {}
	-- Dreadsoul Ruiner (and Dreadfire Imp through DreadInferno)
	function mod:Interrupts(args)
		local t = GetTime()
		if t - (prevTable[args.spellId] or 0) > 1 then
			prevTable[args.spellId] = t
			self:Message(args.spellId, "Attention", self:Interrupter() and "Alarm", CL.casting:format(args.spellName))
		end
	end

	-- Crazed Razorbeak, Bloodtainted Fury
	function mod:Casts(args)
		local t = GetTime()
		if t - (prevTable[args.spellId] or 0) > 1 then
			prevTable[args.spellId] = t
			self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
		end
	end
end

-- Dreadfire Imp
function mod:Firebolt(args)
	self:CheckPull(args.sourceGUID)
	self:DelayMobBar(201399, args.sourceGUID, 1.5) -- Dread Inferno
end

function mod:DreadInferno(args)
	self:Interrupts(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:TormentingEye(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:GrievousRip(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:MaddeningRoar(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:SpewCorruption(args)
	self:Message(args.spellId, "Attention", "Alarm", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:NightmareToxin(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:NightmareToxinApplied(args)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		self:SayCountdown(args.spellId, 3, 8, 2)
	end
	self:TargetMessage(args.spellId, args.destName, "Important", "Alert", nil, nil, self:Dispeller("poison"))
	self:TargetBar(args.spellId, 3, args.destName)
end

function mod:NightmareToxinRemoved(args)
	if self:Me(args.destGUID) then
		self:CancelSayCountdown(args.spellId)
		self:Message(args.spellId, "Positive", "Info", CL.removed:format(args.spellName))
	end
	self:StopBar(args.spellId, args.destName)
end

-- Festerhide Grizzly
do
	local prev = 0
	function mod:CorruptionPool(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 1.5 then
				prev = t
				self:Message(args.spellId, "Personal", "Warning", CL.underyou:format(args.spellName))
			end
		end
	end
end

-- Bloodtainted Fury
function mod:BloodBomb(args)
	self:Message(args.spellId, "Urgent", "Alert")
end
