
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Vault of the Wardens Trash", 1493)
if not mod then return end
mod.displayName = CL.trash
mod:RegisterEnableMob(
	96587, -- Felsworn Infester
	98177, -- Glayvianna Soulrender
	96587, -- Felsworn Infester
	98954, -- Felsworn Myrmidon
	99956, -- Fel-Infused Fury
	98533, -- Foul Mother
	96657, -- Blade Dancer Illianna
	99649, -- Dreadlord Mendacius
	102566 -- Grimhorn the Enslaver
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

local tormentOnMe = false

-- Tauri: first cast after the mob entered combat (2s before its own first swing, see PullDamage)
local pullTimers = {
	[96587] = {{193069, 13.9}}, -- Felsworn Infester: Nightmares (14.0-14.1)
	[98177] = {{193607, 4.9}, {191767, 10.8}}, -- Glayvianna Soulrender: Double Strike (5.0), Swoop (10.9)
	[98954] = {{191735, 7.5}}, -- Felsworn Myrmidon: Deafening Screech (7.9, 7.7, 7.3; 8.1 from the start of combat)
	[98533] = {{194037, 12}, {194064, 27}}, -- Foul Mother: Mortar (12.1), A Mother's Love (27.1)
	[96657] = {{191527, 14}}, -- Blade Dancer Illianna: Deafening Shout (14.1; 14.7 from the start of combat)
	[99649] = {{196249, 30}}, -- Dreadlord Mendacius: Meteor (30.1)
}

-- Tauri: {cooldown, longest time the cast can come after the bar ended}
-- A table = cooldown after the mob's nth cast, `loop` after that
local cooldowns = {
	[193069] = {28, 2}, -- Nightmares (28.0-28.1)
	[193607] = {12, 2}, -- Double Strike (12.0-12.1)
	[191767] = {15, 2}, -- Swoop (15.0-15.1)
	[193610] = {12.5, 5}, -- Fel Detonation (12.5-12.7), the first one after Metamorphosis can come 4.1s after its bar
	[191735] = {13, 2}, -- Deafening Screech (12.9-13.1)
	[196796] = {24, 2}, -- Fel Gaze (23.9-24.2)
	[194037] = {7, 2}, -- Mortar (6.9-7.2)
	[194064] = {21, 2}, -- A Mother's Love (20.9-21.1)
	[191527] = {17, 2}, -- Deafening Shout (17.0-17.1)
	[196249] = {{14.8, loop = 30}, 2}, -- Meteor: two per Summon Grimguard, which restarts the count (14.8-15.0, 30.2)
}

local uniqueMobs = { -- only one of them: no number in the bar text
	[98177] = true, -- Glayvianna Soulrender
	[98533] = true, -- Foul Mother
	[96657] = true, -- Blade Dancer Illianna
	[99649] = true, -- Dreadlord Mendacius
}

local mobBars = {} -- [GUID] = {[key] = {text, due, count, missed, timer}}, exists from the pull until we leave combat
local deadMobs = {} -- [GUID] = true: the DoTs of a dead mob can tick after we left combat, they are no new pull

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.FelswornInfester = "Felsworn Infester"
	L.soulrender = "Glayvianna Soulrender"
	L.infester = "Felsworn Infester"
	L.myrmidon = "Felsworn Myrmidon"
	L.fury = "Fel-Infused Fury"
	L.mother = "Foul Mother"
	L.illianna = "Blade Dancer Illianna"
	L.mendacius = "Dreadlord Mendacius"
	L.grimhorn = "Grimhorn the Enslaver"
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		-- Felsworn Infester
		{191595, "SAY"}, -- Corrupt
		--[[ Glayvianna Soulrender ]]--
		193565, -- Glaive
		191767, -- Swoop
		{193607, "TANK"}, -- Double Strike
		193610, -- Fel Detonation

		--[[ Felsworn Infester ]]--
		{193069, "SAY"}, -- Nightmares

		--[[ Felsworn Myrmidon ]]--
		191735, -- Deafening Screech

		--[[ Fel-Infused Fury ]]--
		{196799, "FLASH"}, -- Unleash Fury
		196796, -- Fel Gaze

		--[[ Foul Mother ]]--
		210202, -- Foul Stench
		194071, -- A Mother's Love
		{194064, "SAY", "FLASH"}, -- A Mother's Love
		194074,
		194037, -- Mortar

		--[[ Blade Dancer Illianna ]]--
		191527, -- Deafening Shout
		193164, -- Gift of the Doomsayer

		--[[ Dreadlord Mendacius ]]--
		{196249, "FLASH"}, -- Meteor

		--[[ Grimhorn the Enslaver ]]--
		{202615, "SAY"}, -- Torment
		202607, -- Anguished Souls
	}, {
		[191595] = L.FelswornInfester,
		[193565] = L.soulrender,
		[193069] = L.infester,
		[191735] = L.myrmidon,
		[196799] = L.fury,
		[210202] = L.mother,
		[191527] = L.illianna,
		[196249] = L.mendacius,
		[202615] = L.grimhorn,
	}
end

function mod:OnBossEnable()
	self:RegisterMessage("BigWigs_OnBossEngage", "Disable")
	mobBars = {}
	deadMobs = {}

	-- pull detection for the first-cast bars
	self:Log("SWING_DAMAGE", "PullDamage", "*")
	self:Log("SWING_MISSED", "PullDamage", "*")
	self:Log("RANGE_DAMAGE", "PullDamage", "*")
	self:Log("RANGE_MISSED", "PullDamage", "*")
	self:Log("SPELL_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_MISSED", "PullDamage", "*")
	self:Log("SPELL_PERIODIC_DAMAGE", "PullDamage", "*")
	self:Death("MobDied", 96587, 98177, 98954, 99956, 98533, 96657, 99649)

	-- Felsworn Infester
	self:Log("SPELL_CAST_START", "Corrupt", 191595)
	
	--[[ Glayvianna Soulrender ]]--
	self:Log("SPELL_AURA_APPLIED", "Glaive", 193565)
	self:Log("SPELL_CAST_SUCCESS", "Swoop", 191765)
	self:Log("SPELL_CAST_SUCCESS", "DoubleStrike", 193607)
	self:Log("SPELL_CAST_START", "GlayviannaMetamorphosis", 193502)

	--[[ Felsworn Infester ]]--
	self:Log("SPELL_CAST_START", "NightmaresCast", 193069)
	self:Log("SPELL_AURA_APPLIED", "NightmaresApplied", 193069)

	--[[ Felsworn Myrmidon ]]--
	self:Log("SPELL_CAST_START", "DeafeningScreech", 191735)

	--[[ Fel-Infused Fury ]]--
	self:Log("SPELL_CAST_START", "UnleashFury", 196799)
	self:Log("SPELL_CAST_START", "FelGaze", 196796)
	self:Log("SPELL_CAST_START", "FuryMetamorphosis", 196787)

	--[[ Foul Mother ]]--
	self:Log("SPELL_AURA_APPLIED", "FoulStench", 210202)
	self:Log("SPELL_AURA_APPLIED", "GroundEffectDamage", 194071) -- A Mother's Love
 	self:Log("SPELL_PERIODIC_DAMAGE", "GroundEffectDamage", 210202, 194071)
 	self:Log("SPELL_PERIODIC_MISSED", "GroundEffectDamage", 210202, 194071)
	self:Log("SPELL_CAST_START", "Gravity", 194074)
	self:Log("SPELL_CAST_SUCCESS", "Mother", 194064)
	self:Log("SPELL_AURA_APPLIED", "MotherApplied", 194064) -- the cast has no target on Tauri

	--[[ Blade Dancer Illianna ]]--
	self:Log("SPELL_CAST_START", "DeafeningShout", 191527)
	self:Log("SPELL_AURA_APPLIED", "GiftOfTheDoomsayer", 193164)

	--[[ Dreadlord Mendacius ]]--
	self:Log("SPELL_CAST_START", "Meteor", 196249)
	self:Log("SPELL_CAST_START", "SummonGrimguard", 202728)

	--[[ Grimhorn the Enslaver ]]--
	self:Log("SPELL_AURA_APPLIED", "Torment", 202615)
	self:Log("SPELL_AURA_REMOVED", "TormentRemoved", 202615)
	self:Log("SPELL_AURA_APPLIED", "AnguishedSouls", 202607) -- Anguished Souls
 	self:Log("SPELL_PERIODIC_DAMAGE", "AnguishedSouls", 202607)
 	self:Log("SPELL_PERIODIC_MISSED", "AnguishedSouls", 202607)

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
		if uniqueMobs[self:MobId(guid)] then
			return spell
		end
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

	-- The mob started a cast that makes it lose an ability coming due during it, and the cooldown keeps
	-- running: the next cast comes a full cooldown after the lost one
	function mod:SkipMobBar(key, guid, castTime)
		local bar = mobBars[guid] and mobBars[guid][key]
		if bar and bar.due - GetTime() < castTime then
			local count = bar.count + 1
			self:MobBar(key, guid, bar.due + getCooldown(key, count) - GetTime(), count, bar.missed)
		end
	end

	function mod:StopMobBar(key, guid)
		local bar = mobBars[guid] and removeBar(self, guid, key)
		if bar then
			stopBar(self, key, bar.text)
		end
	end

	-- elapsed = how long the mob has been in combat already
	function mod:CheckPull(guid, elapsed)
		if not guid or mobBars[guid] or deadMobs[guid] then return end
		local timers = pullTimers[self:MobId(guid)]
		if timers then
			for i = 1, #timers do
				self:MobBar(timers[i][1], guid, timers[i][2] - (elapsed or 0))
			end
		end
	end

	function mod:MobDied(args)
		local guid = args.destGUID
		deadMobs[guid] = true
		if not mobBars[guid] then return end
		for key in next, cooldowns do
			self:StopMobBar(key, guid)
		end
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
	self:CheckPull(args.sourceGUID, 2) -- walked to its target first (first swing 2.1-2.8s after the pull)
	self:CheckPull(args.destGUID)
end

--[[ Felsworn Infester ]]--
do
	local function printTarget(self, name, guid)
		if self:Me(guid) then
			self:TargetMessage(191595, name, "Personal", "Bam")
			self:Say(191595)
		end
	end
	function mod:Corrupt(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
		self:CheckPull(args.sourceGUID, 1) -- cast 1s after the pull
		self:DelayMobBar(193069, args.sourceGUID, 3.1) -- Nightmares
	end
end

--[[ Glayvianna Soulrender ]]--
do
	local prev = 0
	function mod:Glaive(args)
		local t = GetTime()
		if t-prev > 10 then
			prev = t
			self:Message(args.spellId, "Urgent", "Warning")
		end
	end
end

function mod:Swoop(args)
	self:Message(191767, "Urgent", "Warning")
	self:MobCast(191767, args.sourceGUID)
end

function mod:DoubleStrike(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:GlayviannaMetamorphosis(args)
	self:StopMobBar(191767, args.sourceGUID) -- Swoop isn't used anymore
	-- Tauri: Double Strike keeps its cooldown, and one that comes due during the 1.2s cast is lost
	-- (66.6 -> 78.6 with Metamorphosis at 71.6; 66.0 -> 90.8 with Metamorphosis at 77.5)
	self:SkipMobBar(193607, args.sourceGUID, 1.2)
	self:MobBar(193610, args.sourceGUID, 16) -- Fel Detonation, Tauri: 16.4, 20.1 (random?)
end

do
	local prev = nil
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, unit, _, _, spellGUID, spellId)
		if spellId == 194035 and spellGUID ~= prev then -- Mortar launched, lands 1.1s later (194037)
			prev = spellGUID
			self:Message(194037, "Important", "Alarm")
			self:MobCast(194037, UnitGUID(unit))
		elseif spellId == 193615 and spellGUID ~= prev then -- Fel Seed, the traps that explode with Fel Detonation
			prev = spellGUID
			self:MobCast(193610, UnitGUID(unit))
		end
	end
end

function mod:Mother(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:MotherApplied(args)
	self:TargetMessage(args.spellId, args.destName, "Urgent", "Warning")
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		self:Flash(args.spellId)
		self:Message(args.spellId, "Personal", "Bam")
	end
end


--[[ Felsworn Infester ]]--
function mod:NightmaresCast(args)
	self:Message(args.spellId, "Attention", self:Interrupter() and "Info", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:NightmaresApplied(args)
	self:TargetMessage(args.spellId, args.destName, "Urgent", self:Healer() and "Alarm")
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
	end
end

--[[ Felsworn Myrmidon ]]--
function mod:DeafeningScreech(args)
	self:Message(args.spellId, "Important", "Alert", CL.casting:format(args.spellName)) -- everyone: it interrupts any cast
	self:MobCast(args.spellId, args.sourceGUID)
end

--[[ Fel-Infused Fury ]]--


function mod:UnleashFury(args)
	self:Message(args.spellId, "Attention", "Alarm", CL.casting:format(args.spellName))
	if self:Interrupter(args.sourceGUID) then
		self:Flash(args.spellId)
	end
	
	local unit = self:GetUnitIdByGUID(args.sourceGUID)
	local raidIndex = unit and GetRaidTargetIndex(unit)
	if raidIndex and raidIndex > 0 then
		self:CDBar(196799, 30, CL.other:format(self:SpellName(196799), mark["{rt" .. raidIndex .. "}"]), 196799)
		return
	end
	for i = 1, 8 do
		if self:BarTimeLeft(CL.count:format(self:SpellName(196799), i)) < 1 then
			self:Bar(196799, 30, CL.count:format(self:SpellName(196799), i))
			break
		end
	end
end

do
	local prev = 0
	function mod:FelGaze(args)
		local t = GetTime()
		if t-prev > 0.5 then
			prev = t
			self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
		end
		self:MobCast(args.spellId, args.sourceGUID)
	end
end

function mod:FuryMetamorphosis(args)
	self:StopMobBar(196796, args.sourceGUID) -- Fel Gaze isn't used anymore
end

--[[ Foul Mother ]]--
do
	local prev = 0
	function mod:GroundEffectDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 1.5 then
				prev = t
				self:Message(args.spellId, "Personal", "Alert", CL.underyou:format(args.spellName))
			end
		end
	end
end

function mod:FoulStench(args)
	self:CheckPull(args.sourceGUID, 0.5) -- hits 0.5s after the pull
	self:GroundEffectDamage(args)
end

function mod:Gravity(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
end

--[[ Blade Dancer Illianna ]]--
function mod:DeafeningShout(args)
	self:Message(args.spellId, "Important", "Alert", CL.casting:format(args.spellName)) -- everyone: it interrupts any cast
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:GiftOfTheDoomsayer(args)
	if self:Dispeller("magic") or self:Me(args.destGUID) then
		self:TargetMessage(args.spellId, args.destName, "Urgent", "Alarm", nil, nil, true)
	end
end

--[[ Dreadlord Mendacius ]]--
function mod:Meteor(args)
	self:Message(args.spellId, "Urgent", "Alarm", CL.incoming:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:SummonGrimguard(args)
	self:MobBar(196249, args.sourceGUID, 25) -- Meteor, Tauri: 25.0, 25.2, 25.1
end

--[[ Grimhorn the Enslaver ]]--
function mod:Torment(args)
	if self:Me(args.destGUID) then
		tormentOnMe = true
		self:Say(args.spellId)
	end
	self:TargetMessage(args.spellId, args.destName, "Urgent", "Alarm", nil, nil, true)
	self:TargetBar(args.spellId, 6, args.destName)
end

function mod:TormentRemoved(args)
	if self:Me(args.destGUID) then
		tormentOnMe = false
	end
end

do
	local prev = 0
	function mod:AnguishedSouls(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			-- Increased throttle if the player can't move due to having Torment
			if t-prev > (tormentOnMe and 6 or 1.5) then
				prev = t
				self:Message(args.spellId, "Personal", "Alert", CL.underyou:format(args.spellName))
			end
		end
	end
end
