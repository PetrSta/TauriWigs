--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Neltharions Lair Trash", 1458)
if not mod then return end
mod.displayName = CL.trash
mod:RegisterEnableMob(
	92473,
	113998, -- Mightstone Breaker
	90997, -- Mightstone Breaker
	92612, -- Mightstone Breaker
	113538, -- Mightstone Breaker
	92538, -- Tarspitter Grub
	102404, -- Stoneclaw Grubmaster	
	91002, -- Rotdrool Grabber
	91000, -- Vileshard Hulk
	102287, -- Emberhusk Dominator
	113537, -- Emberhusk Dominator
	91006, -- Rockback Gnasher
	102232 -- Rockbound Trapper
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

-- Tauri: first cast after the mob is pulled (it enters combat, first damage event, or first Jagged Disc cast)
local pullTimers = {
	[113998] = {{183088, 7}}, -- Mightstone Breaker: Avalanche (7.5s after we enter combat)
	[90997] = {{183088, 7}}, -- Mightstone Breaker: Avalanche
	[92612] = {{183088, 7}}, -- Mightstone Breaker: Avalanche
	[113538] = {{183088, 7}}, -- Mightstone Breaker: Avalanche
	[102404] = {{226347, 3}, {183548, 10}}, -- Stoneclaw Grubmaster: Stone Shatter, Worm Call
	[91000] = {{193505, 7}, {226296, 9}}, -- Vileshard Hulk: Fracture, Piercing Shards (always 2s after Fracture)
	[102287] = {{226406, 3.5}, {201983, 10.5}}, -- Emberhusk Dominator: Ember Swipe, Frenzy
	[113537] = {{226406, 3.5}, {201983, 10.5}}, -- Emberhusk Dominator: Ember Swipe, Frenzy
	[102232] = {{193585, 9.5}}, -- Rockbound Trapper: Bound
}

-- Tauri: {cooldown, longest time the cast can come after the bar ended}
-- (a table = cooldown after the mob's nth cast, `loop` after that)
local cooldowns = {
	[183088] = {20, 3}, -- Avalanche (20.0-20.1; a packmate pulled later casts up to 2.8s after the pull bar)
	[193505] = {17, 3}, -- Fracture (17.0-17.1)
	[226296] = {17, 3}, -- Piercing Shards (17.0-17.1)
	[226406] = {10, 2}, -- Ember Swipe (9.9-10.1)
	[201983] = {20, 2}, -- Frenzy (20.0-20.1)
	[193585] = {20, 2.5}, -- Bound (20.4-20.9, waits for the Jagged Disc in progress)
	[202181] = {20, 2}, -- Stone Gaze (20.0)
	[183548] = {30, 2}, -- Worm Call (30.0-30.1)
	[226347] = {13, 2}, -- Stone Shatter (12.9-13.2)
}

-- These also show the cast after the next one (cast bar option)
local castBars = {
	[193505] = true, -- Fracture
	[226296] = true, -- Piercing Shards
	[226406] = true, -- Ember Swipe
	[201983] = true, -- Frenzy
}

local mobBars = {} -- [GUID] = {[key] = {text, due, count, missed, timer}}, exists from the pull until we leave combat

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.breaker = "Mightstone Breaker"
	L.hulk = "Vileshard Hulk"
	L.emberhusk = "Emberhusk Dominator"
	L.gnasher = "Rockback Gnasher"
	L.StoneclawGrubmaster = "Stoneclaw Grubmaster"
	L.trapper = "Rockbound Trapper"
	L.TarspitterGrub = "Tarspitter Grub"
	L.RotdroolGrabber = "Rotdrool Grabber"
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		--[[ Mightstone Breaker ]]--
		183088, -- Avalanche
		
		--[[Emberhusk Dominator ]]--
		201983, -- Frenzy
		226406, -- Ember Swipe

		--[[ Vileshard Hulk ]]--
		226296, -- Piercing Shards
		193505,
		
		--Tarspitter Grub--
		193803, --Metamorphosis

		--Rotdrool Grabber--
		{183539, "SAY", "FLASH"}, --Barbed Tongue
		
		--Stoneclaw Grubmaster--
		183548, --Worm Call
		226347, --Stone Shatter

		--[[ Rockback Gnasher ]]--
		{202181, "SAY"}, -- Stone Gaze

		--[[ Rockbound Trapper ]]--
		{193585, "SAY"}, -- Bound
		"stages",
	}, {
		[183088] = L.breaker,
		[201983] = L.emberhusk,
		[193803] = L.TarspitterGrub,
		[183539] = L.RotdroolGrabber,
		[183548] = L.StoneclawGrubmaster,		
		[226296] = L.hulk,
		[202181] = L.gnasher,
		[193585] = L.trapper,
	}
end

function mod:OnBossEnable()
	self:RegisterMessage("BigWigs_OnBossEngage", "Enable")
	mobBars = {}

	self:Log("SPELL_CAST_START", "Avalanche", 183088)
	self:Log("SPELL_CAST_START", "Frenzy", 201983)
	self:Log("SPELL_CAST_START", "EmberSwipe", 226406)
	self:Log("SPELL_CAST_START", "WormCall", 183548)
	self:Log("SPELL_CAST_START", "StoneShatter", 226347)
	self:Log("SPELL_CAST_START", "BarbedTongue", 183539)
	self:Log("SPELL_CAST_START", "PiercingShards", 226296)
	self:Log("SPELL_CAST_START", "Fracture", 193505)
	self:Log("SPELL_CAST_START", "StoneGaze", 202181)
	self:Log("SPELL_CAST_START", "Bound", 193585)
	self:Log("SPELL_CAST_SUCCESS", "Metamorphosis", 193803)
	self:RegisterEvent("LEARNED_SPELL_IN_TAB")
	self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")

	-- pull detection for the first-cast bars
	-- (not SPELL_PERIODIC_DAMAGE: Piercing Shards ticks for up to 8s after the Hulk died, even out of combat)
	self:Log("SPELL_DAMAGE", "PullDamage", "*")
	self:Log("RANGE_DAMAGE", "PullDamage", "*")
	self:Log("SWING_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_MISSED", "PullDamage", "*")
	self:Log("SWING_MISSED", "PullDamage", "*")
	self:Log("SPELL_CAST_START", "PullCast", 183633) -- Jagged Disc (Rockbound Trapper)
	self:RegisterTargetEvents("PullUnit")
	self:RegisterEvent("UNIT_COMBAT", "PullUnit")
	self:RegisterEvent("UNIT_THREAT_LIST_UPDATE", "PullUnit")
	self:RegisterEvent("UNIT_HEALTH_FREQUENT", "PullUnit")
	self:Death("MobDied", 113998, 90997, 92612, 113538, 91000, 102287, 113537, 102232, 91006, 102404)
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "OutOfCombat")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- Per-mob timers: "Spell {mark}" for a marked mob, otherwise "Spell (n)". Packmates casting within
-- 1s of each other share one numbered bar.
do
	local function stopBars(self, text)
		self:StopBar(text)
		self:StopBar(CL.cast:format(text))
	end

	local function stopBar(self, key, text)
		local now = GetTime()
		for _, bars in next, mobBars do
			local bar = bars[key]
			if bar and bar.text == text and bar.due > now then return end -- a packmate still uses it
		end
		stopBars(self, text)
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
			if castBars[key] and count then -- not on the pull
				self:CastBar(key, length + getCooldown(key, count + 1), text, key)
			end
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
		-- the entry stays until we leave combat: late damage of a dead mob must not count as a new pull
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
				stopBars(self, bar.text)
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

function mod:PullUnit(_, unit)
	local guid = unit and UnitGUID(unit)
	if not guid or mobBars[guid] or not pullTimers[self:MobId(guid)] then return end
	local maxHp = UnitHealthMax(unit)
	if maxHp > 0 and UnitHealth(unit) / maxHp * 100 > 90 and UnitAffectingCombat(unit) and UnitCanAttack("player", unit) then
		self:CheckPull(guid)
	end
end

do
	local prev = nil
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, spellGUID, spellId)
		if spellId == 183573 and spellGUID ~= prev then
			prev = spellGUID
			self:Message(183548, "Attention", "Info")
		end
	end
end

function mod:LEARNED_SPELL_IN_TAB(_, _, _, _, spellGUID, spellId)
	if IsSpellKnown(216486) then
		self:Message("stages", "Positive", "Info", self:SpellName(219066), 183213)
		self:Bar("stages", 11.5, self:SpellName(219066), 183213)
		self:ScheduleTimer("BarrelRide", 11.5)
	end
end

function mod:BarrelRide()
	self:Message("stages", "Neutral", "Long", CL.over:format(self:SpellName(219066)), 183213)
end

function mod:Metamorphosis(args)
	self:Message(args.spellId, "Important", "Long", CL.casting:format(self:SpellName(193803)))
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(183539, name, "Personal", "Bam")
			self:Say(183539)
			self:Flash(183539)
		elseif t-prev > 0.5 then
			prev = t
			self:TargetMessage(183539, name, "Personal", "None")
		end
	end
	function mod:BarbedTongue(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
	end
end

-- Stoneclaw Grubmaster
function mod:WormCall(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:StoneShatter(args)
	if self:MobId(args.sourceGUID) == 102404 then -- Stoneclaw Hunters cast it too (every 12s)
		local pullMissed = not mobBars[args.sourceGUID]
		self:MobCast(args.spellId, args.sourceGUID)
		if pullMissed then
			self:MobBar(183548, args.sourceGUID, 6.9) -- Worm Call (6.9-7.0 after the first Stone Shatter)
		end
	end
end

-- Mightstone Breaker
function mod:Avalanche(args)
	self:Message(args.spellId, "Attention", "Long")
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Vileshard Hulk
function mod:PiercingShards(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:Fracture(args)
	self:Message(args.spellId, "Important", "Long", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Emberhusk Dominator
function mod:Frenzy(args)
	self:Message(args.spellId, "Urgent", "Bam", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Emberhusk Dominator
function mod:EmberSwipe(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Rockback Gnasher

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(202181, name, "Personal", "Bam")
			self:Say(202181)
		elseif t-prev > 0.5 then
			prev = t
			self:TargetMessage(202181, name, "Personal", "Alarm")
		end
	end
	function mod:StoneGaze(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
		self:MobCast(args.spellId, args.sourceGUID)
	end
end

-- Rockbound Trapper

do
	local function printTarget(self, name, guid)
		if self:Me(guid) then
			self:TargetMessage(193585, name, "Personal", "Warning")
			self:Say(193585)
		else
			self:TargetMessage(193585, name, "Personal", "Alarm")
		end
	end
	function mod:Bound(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
		self:MobCast(args.spellId, args.sourceGUID)
	end
end
