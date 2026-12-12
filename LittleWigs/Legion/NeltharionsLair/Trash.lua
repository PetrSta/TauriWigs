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

local WormCall = 0
local Bound = 0

-- Bars started when a mob is pulled (first cast after it enters combat).
-- Keys are npc ids as strings (6th field of the GUID).
local mobList = {
	["91000"] = { cdBars = { 193505, 226296 }, cdBarDurations = { 7, 9 } }, -- Vileshard Hulk: Fracture, Piercing Shards
	["102287"] = { cdBars = { 226406, 201983 }, cdBarDurations = { 3.5, 10.5 } }, -- Emberhusk Dominator: Ember Swipe, Frenzy
	["113537"] = { cdBars = { 226406, 201983 }, cdBarDurations = { 3.5, 10.5 } }, -- Emberhusk Dominator: Ember Swipe, Frenzy
	["102232"] = { cdBars = { 193585 }, cdBarDurations = { 9.5 } }, -- Rockbound Trapper: Bound
}
local mobListActive = {}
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
	self:Log("SPELL_CAST_START", "Avalanche", 183088)
	self:Log("SPELL_CAST_START", "Frenzy", 201983)
	self:Log("SPELL_CAST_START", "EmberSwipe", 226406)
	--self:Log("SPELL_CAST_START", "WormCall", 183548)
	self:Log("SPELL_CAST_START", "BarbedTongue", 183539)
	self:Log("SPELL_CAST_START", "PiercingShards", 226296)
	self:Log("SPELL_CAST_START", "Fracture", 193505)
	self:Log("SPELL_CAST_START", "StoneGaze", 202181)
	self:Log("SPELL_CAST_START", "Bound", 193585)
	self:Log("SPELL_CAST_SUCCESS", "Metamorphosis", 193803)
	self:RegisterEvent("LEARNED_SPELL_IN_TAB")
	self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")

	-- Pull detection for the initial bars (see mobList)
	self:Log("SPELL_DAMAGE", "PullDmg", "*")
	self:Log("RANGE_DAMAGE", "PullDmg", "*")
	self:Log("SWING_DAMAGE", "PullDmg", "*")
	self:Log("SPELL_MISSED", "PullDmg", "*")
	self:Log("SWING_MISSED", "PullDmg", "*")
	self:RegisterTargetEvents("CheckPull")
	self:RegisterEvent("UNIT_COMBAT", "CheckPull")
	self:RegisterEvent("UNIT_THREAT_LIST_UPDATE", "CheckPull")
	self:RegisterEvent("UNIT_HEALTH_FREQUENT", "CheckPull")
	self:Death("PullMobDeath", 91000, 102287, 113537, 102232)
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "ResetmobListActive")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- Emberhusk Dominator: Frenzy keeps a strict 19.5s rhythm. If a cast is skipped
-- (e.g. the mob was CC'd), the next bar is still started on schedule as long as
-- a Dominator is alive; a real cast re-anchors the timer.
local FRENZY_CD = 19.5
local frenzyTimer = nil

local function dominatorActive()
	return mobListActive["102287"] or mobListActive["113537"]
end

local function stopFrenzyTimer(self)
	if frenzyTimer then
		self:CancelTimer(frenzyTimer)
		frenzyTimer = nil
	end
end

local scheduleFrenzy
local function startFrenzyBars(self)
	self:CDBar(201983, FRENZY_CD)
	self:CastBar(201983, FRENZY_CD * 2)
	scheduleFrenzy(self, FRENZY_CD)
end

local function frenzyTick(self)
	frenzyTimer = nil
	if dominatorActive() then
		startFrenzyBars(self)
	end
end

scheduleFrenzy = function(self, delay)
	stopFrenzyTimer(self)
	frenzyTimer = self:ScheduleTimer(frenzyTick, delay, self)
end

-- Pull detection
local function startPullBars(self, unitid)
	local mobData = mobList[unitid]
	if mobData and not mobListActive[unitid] then
		mobListActive[unitid] = true
		for i, spellId in ipairs(mobData.cdBars) do
			self:CDBar(spellId, mobData.cdBarDurations[i])
			if spellId == 201983 then
				scheduleFrenzy(self, mobData.cdBarDurations[i])
			end
		end
	end
end

local function stopMobBars(self, mobData)
	for _, spellId in ipairs(mobData.cdBars) do
		self:StopBar(spellId)
		self:StopBar(CL.cast:format(self:SpellName(spellId)))
	end
end

function mod:CheckPull(event, unit)
	if not unit then return end
	local guid = UnitGUID(unit)
	if not guid then return end
	local unitid = select(6, strsplit("-", guid))
	if not unitid or not mobList[unitid] or mobListActive[unitid] then return end
	local maxHp = UnitHealthMax(unit)
	if maxHp > 0 and UnitHealth(unit) / maxHp * 100 > 90 and UnitAffectingCombat(unit) and UnitCanAttack("player", unit) then
		startPullBars(self, unitid)
	end
end

function mod:PullDmg(args)
	-- MobId() returns 1 for players, so check both ends explicitly
	local unitid = tostring(self:MobId(args.destGUID))
	if not mobList[unitid] then
		unitid = tostring(self:MobId(args.sourceGUID))
	end
	startPullBars(self, unitid)
end

function mod:PullMobDeath(args)
	local unitid = tostring(args.mobId)
	local mobData = mobList[unitid]
	if mobData then
		stopMobBars(self, mobData)
		mobListActive[unitid] = false
		if not dominatorActive() then
			stopFrenzyTimer(self)
		end
	end
end

function mod:ResetmobListActive()
	local units = {"player", "party1", "party2", "party3", "party4"}
	for _, unit in ipairs(units) do
		if UnitAffectingCombat(unit) then
			return
		end
	end
	for _, mobData in pairs(mobList) do
		stopMobBars(self, mobData)
	end
	for i = 1, 8 do
		self:StopBar(CL.count:format(self:SpellName(193585), i))
	end
	wipe(mobListActive)
	stopFrenzyTimer(self)
end

do
	local prev = nil
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, spellGUID, spellId)
		if spellId == 183573 and spellGUID ~= prev then
			prev = spellGUID
			self:Message(183548, "Attention", "Info")
			if self:BarTimeLeft(CL.count:format(self:SpellName(183548), 1)) < 1 then
				self:Bar(183548, 30, CL.count:format(self:SpellName(183548), 1))
			elseif self:BarTimeLeft(CL.count:format(self:SpellName(183548), 2)) < 1 then
				self:Bar(183548, 30, CL.count:format(self:SpellName(183548), 2))
			elseif self:BarTimeLeft(CL.count:format(self:SpellName(183548), 3)) < 1 then
				self:Bar(183548, 30, CL.count:format(self:SpellName(183548), 3))
			elseif self:BarTimeLeft(CL.count:format(self:SpellName(183548), 4)) < 1 then
				self:Bar(183548, 30, CL.count:format(self:SpellName(183548), 4))
			elseif self:BarTimeLeft(CL.count:format(self:SpellName(183548), 5)) < 1 then
				self:Bar(183548, 30, CL.count:format(self:SpellName(183548), 5))
			end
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

--function mod:WormCall(args)
--	self:Message(args.spellId, "Attention", "Info")
--	if WormCall == 0 then
--		self:CDBar(args.spellId, 10)
--		WormCall = 1
--	elseif WormCall == 1 then
--		self:CastBar(args.spellId, 10)
--		WormCall = 0
--	end	
--end

-- Mightstone Breaker
function mod:Avalanche(args)
	self:Message(args.spellId, "Attention", "Long")
end

-- Vileshard Hulk
do
	local prev = 0
	function mod:PiercingShards(args)
		local t = GetTime()
		if t-prev > 13 then
			prev = t
			self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
			self:CDBar(args.spellId, 16.5)
			self:CDBar(193505, 14.5)
			self:CastBar(193505, 31.5)
			self:CastBar(226296, 33.5)
		else
			self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
		end
	end
end

do
	local prev = 0
	function mod:Fracture(args)
		local t = GetTime()
		if t-prev > 13 then
			prev = t
			self:Message(args.spellId, "Important", "Long", CL.casting:format(args.spellName))
			self:CDBar(226296, 1.3)
			self:CDBar(193505, 16.5)
			self:CastBar(226296, 29.7)
			self:CastBar(193505, 33.5)
		else
			self:Message(args.spellId, "Important", "Long", CL.casting:format(args.spellName))
		end
	end
end

-- Emberhusk Dominator
function mod:Frenzy(args)
	self:Message(args.spellId, "Urgent", "Bam", CL.casting:format(args.spellName))
	startFrenzyBars(self)
end

-- Emberhusk Dominator
function mod:EmberSwipe(args)
	self:CDBar(args.spellId, 10)
	self:CastBar(226406, 20)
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
		
		local unit = self:GetUnitIdByGUID(args.sourceGUID)
		local raidIndex = unit and GetRaidTargetIndex(unit)
		if raidIndex and raidIndex > 0 then
			self:CDBar(202181, 20.5, CL.other:format(self:SpellName(202181), mark["{rt" .. raidIndex .. "}"]), 202181)
			return
		end
		for i = 1, 8 do
			if self:BarTimeLeft(CL.count:format(self:SpellName(202181), i)) < 1 then
				self:Bar(202181, 20.5, CL.count:format(self:SpellName(202181), i))
				break
			end
		end		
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
		
		for i = 1, 8 do
			if self:BarTimeLeft(CL.count:format(self:SpellName(193585), i)) < 1 then
				self:Bar(193585, 20, CL.count:format(self:SpellName(193585), i))
				break
			end
		end
	end
end
