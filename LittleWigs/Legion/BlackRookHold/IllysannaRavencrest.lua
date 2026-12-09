--------------------------------------------------------------------------------
-- Module Declaration
--

--TO do List Eye beam is completely missing in transcriptor logs in any means ??
--Dark Rush and Eye beam Say's should be Tested
--Arcane blitz warning message could be changed into "Interrupt (sourceGuid)"
local mod, CL = BigWigs:NewBoss("Illysanna Ravencrest", 1501, 1653)
if not mod then return end
mod:RegisterEnableMob(98696)

local DarkRushIconCount = 0
local EyeBeamCount = 0
local firstStage = true
local onLedge = false
local EyeBeam = {}
-- Expected cast time (GetTime) of each pending bar, nil when the bar was stopped.
-- Unlike BarTimeLeft this stays known (negative) once a bar ran out and the cast is late.
local nextCast = {}
local groundAbilities = {197546, 197418, 197478} -- Brutal Glaive, Vengeful Shear, Dark Rush

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.leap_trigger = "Guards! Hold them off!"
end

--------------------------------------------------------------------------------
-- Initialization
--
local DarkRushMarker = mod:AddMarkerOption(true, "player", 1, 197478, 1, 2, 3, 4, 5, 6)
function mod:GetOptions()
	return {
		DarkRushMarker,
		"stages",
		{197418, "TANK"}, -- Vengeful Shear
		{197478, "SAY"}, -- Dark Rush
		{197546, "SAY", "ICON"}, -- Brutal Glaive
		{197674, "FLASH", "SAY", "ICON"}, -- Eye Beam
		197797, -- Arcane Blitz
		197974, -- Bonecrushing Strike
	}, {
		[197797] = CL.adds,
		[197418] = -12277, -- Stage One: Vengeance
		[197674] = -12281, -- Stage Two: Fury
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "BrutalGlaive", 197546)
	self:Log("SPELL_CAST_SUCCESS", "BrutalGlaiveSuccess", 197546)
	self:Log("SPELL_CAST_START", "VengefulShear", 197418)
	self:Log("SPELL_CAST_START", "ArcaneBlitz", 197797)
	self:Log("SPELL_CAST_START", "BonecrushingStrike", 197974)
	self:Log("SPELL_CAST_SUCCESS", "DarkRush", 197478)
	self:Log("SPELL_AURA_APPLIED", "DarkRushApplied", 197478)
	self:Log("SPELL_AURA_REMOVED", "DarkRushRemoved", 197478)
	self:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", "CheckBossStatus")
	self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	self:RegisterEvent("RAID_BOSS_WHISPER")
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL")
	self:Death("Win", 98696)
	
	self:RegisterEvent("UNIT_AURA")
end

function mod:OnEngage()
	wipe(nextCast)
	self:AbilityBar(197546, 5.4) -- Brutal Glaive -- Tauri: 5.6, 5.6, 5.4, 5.5
	self:AbilityBar(197418, 8.1) -- Vengeful Shear -- Tauri: 8.4, 8.1, 8.4, 8.1
	self:AbilityBar(197478, 12) -- Dark Rush -- Tauri: 12.2, 12.2, 12.0, 12.2
	-- Energy starts at 50 and gains 1/s, she jumps ~5s after reaching 100. Tauri: 55.7, 54.9, 55.6, 55.4
	-- Corrected by the "Guards!" yell, see CHAT_MSG_MONSTER_YELL
	self:CDBar("stages", 54.5, -12281, 131347)
	DarkRushIconCount = 0
	EyeBeamCount = 0
	firstStage = true
	onLedge = false
	self:ScheduleTimer("StopTimer", 1)
end

--------------------------------------------------------------------------------
-- Timer helpers
--

function mod:AbilityBar(key, length)
	nextCast[key] = GetTime() + length
	self:CDBar(key, length)
end

function mod:StopAbilityBar(key)
	nextCast[key] = nil
	self:StopBar(key)
end

-- Seconds until the ability is expected; negative when it is late, nil when its bar was stopped.
function mod:AbilityTimeLeft(key)
	local t = nextCast[key]
	return t and t - GetTime()
end

-- She can't start a cast while casting another one: when a pending (or late) ability
-- would come during the cast that just started, move its bar to the end of that cast.
function mod:PushBack(key, castEnd)
	local left = self:AbilityTimeLeft(key)
	if left and left < castEnd then
		self:AbilityBar(key, castEnd)
	end
end

--------------------------------------------------------------------------------
-- Event Handlers
--

do
	function mod:UNIT_AURA(_, unit)
		local name = self:UnitDebuff(unit, 197687)
		local n = self:UnitName(unit)
		if EyeBeam[n] and not name then
			EyeBeam[n] = nil
		elseif name and not EyeBeam[n] then
			guid = UnitGUID(n)
			if not self:Me(guid) then
				self:TargetMessage(197674, n, "Positive", "Long", 197674)
			end
			self:PrimaryIcon(197674, n)
			self:ScheduleTimer("BeamTimer", 13)
			EyeBeam[n] = true
		end
	end
end

function mod:BeamTimer()
	self:PrimaryIcon(197674, nil)
end

-- Drop bars that would only end right before the leap (she doesn't cast them).
-- Tauri: last cast before the leap is ~7s before it (Shear), a Glaive due ~1s before it never came.
function mod:StopTimer()
	local stageTimeLeft = self:BarTimeLeft(-12281)
	if stageTimeLeft > 0 then
		for _, key in next, groundAbilities do
			local left = self:AbilityTimeLeft(key)
			if left and left > stageTimeLeft - 3 then
				self:StopAbilityBar(key)
			end
		end
	end
	self:ScheduleTimer("StopTimer", 1)
end


do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		self:PrimaryIcon(197546, name)
		if self:Me(guid) and self:Melee() then
			prev = t
			self:TargetMessage(197546, name, "Personal", "Bam")
			self:Say(197546)
		elseif self:Me(guid) and t-prev > 1.5 then
			prev = t
			self:TargetMessage(197546, name, "Personal", "Bam")
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(197546, name, "Personal", "None")
		end
	end
	function mod:BrutalGlaive(args)
		-- Tauri: 15.0 when nothing else is cast in between, otherwise pushed back by Shear and Dark Rush
		self:AbilityBar(args.spellId, 15)
		-- Shear can't come sooner than right after the 2s Glaive cast. Tauri: 2.2 - 2.9
		self:PushBack(197418, 2.2)
		self:GetUnitTarget(printTarget, 0.3, args.sourceGUID)
	end
	function mod:BrutalGlaiveSuccess(args)
		self:PrimaryIcon(197546, nil)
	end
end

do
	local list = mod:NewTargetList()
	function mod:DarkRushApplied(args)
		list[#list+1] = args.destName
		if #list == 1 then
			self:ScheduleTimer("TargetMessage", 0.1, args.spellId, list, "Attention", "Info")
		end
		if self:GetOption(DarkRushMarker) then
			local icon = (DarkRushIconCount % 6) + 1
			SetRaidTarget(args.destName, icon)
			DarkRushIconCount = DarkRushIconCount + 1
		end
		if self:Me(args.destGUID) then
			self:SayCountdown(args.spellId, 6, 4, 3)
			self:Say(args.spellId)
		end
	end
	function mod:DarkRushRemoved(args)
		if self:GetOption(DarkRushMarker) then
			SetRaidTarget(args.destName, 0)
		end
	end
end

function mod:VengefulShear(args)
	-- Tauri: 11.1 when nothing else is cast in between, otherwise pushed back (17.7, 21.3, 16.5, 19.0)
	self:AbilityBar(args.spellId, 11)
	self:Message(args.spellId, "Important", "Warning")
	-- Glaive can't come sooner than right after the 2.5s Shear cast. Tauri: 2.5, 2.5, 2.5
	self:PushBack(197546, 2.5)
end

function mod:DarkRush(args)
	-- Nothing else is cast for 11s after Dark Rush. Tauri: 11.0 - 11.3 after it
	local glaive = math.max(self:AbilityTimeLeft(197546) or 0, 11)
	local shear = math.max(self:AbilityTimeLeft(197418) or 0, 11)
	-- Both can't come at once: the second one waits for the first cast to finish.
	-- When both are due right away Glaive goes first. Tauri: Shear 2.2 - 2.9 after Glaive (6x)
	if shear >= glaive and shear < glaive + 2.2 then
		shear = glaive + 2.2
	elseif glaive > shear and glaive < shear + 2.5 then
		glaive = shear + 2.5 -- Tauri: 2.5
	end
	if glaive ~= self:AbilityTimeLeft(197546) then
		self:AbilityBar(197546, glaive)
	end
	if shear ~= self:AbilityTimeLeft(197418) then
		self:AbilityBar(197418, shear)
	end
	-- Only one Dark Rush before the first leap. Later Tauri: 30.1, 30.1, 30.0, 30.1, 30.1
	if not firstStage then
		self:AbilityBar(args.spellId, 30)
	end
end

function mod:RAID_BOSS_WHISPER(_, msg, sender)
	if msg:find("197674", nil, true) then
		self:Message(197674, "Attention", "Bike Horn", msg, false)
		self:Flash(197674)
		self:Say(197674)
		self:SayCountdown(197674, 12, 8, 3)
	end
end

do
	local prev = 0
	local preva = 0
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, unit, _, _, spellGUID, spellId)
		local t = GetTime()
		if spellId == 197674 and t-prev > 11 then -- Eye Beams
			prev = t
			EyeBeamCount = EyeBeamCount + 1
			-- Only 3 Eye Beams per Stage Two on Tauri. Tauri: 14.0, 14.0
			if EyeBeamCount < 3 then
				self:CDBar(197674, 14, CL.count:format(self:SpellName(197674), EyeBeamCount + 1))
			else
				-- Lands after the 12s channel of the 3rd beam. Tauri: 15.3, 15.4, 15.8 after it
				self:CDBar("stages", 15.3, -12277, 210055)
			end
		elseif spellId == 197394 and unit == "boss1" and onLedge then -- Periodic Energize, back on the ground
			-- Tauri: she lands ~3.3s after the 3rd Eye Beam ends; there is no 4th Eye Beam
			onLedge = false
			self:Message("stages", "Neutral", "Long", -12277, 210055)
			-- Energy 0 -> 100 at 1/s + ~5s. Tauri: 105.1; corrected by the "Guards!" yell
			self:CDBar("stages", 105, -12281, 131347)
			self:AbilityBar(197546, 7.1) -- Brutal Glaive -- Tauri: 7.1, 7.1, 7.1, 7.1
			self:AbilityBar(197418, 14.1) -- Vengeful Shear -- Tauri: 14.1, 14.1, 14.1
			self:AbilityBar(197478, 21.8) -- Dark Rush -- Tauri: 21.9, 21.9, 22.2
		elseif spellId == 197622 and t-preva > 1 then -- Phase 2 Jump
			preva = t
			firstStage = false
			onLedge = true
			EyeBeamCount = 0
			for _, key in next, groundAbilities do
				self:StopAbilityBar(key)
			end
			self:Bar(197674, 1.6, CL.count:format(self:SpellName(197674), 1)) -- Tauri: 1.9, 1.7, 1.8
			self:Message("stages", "Neutral", "Long", -12281, 131347)
			-- Tauri: 45.3, 38.7 (wipe, 3rd beam ended early), 45.4, 45.9; corrected at the 3rd beam
			self:CDBar("stages", 45, -12277, 210055)
		end
	end
end

function mod:CHAT_MSG_MONSTER_YELL(_, msg)
	if msg == L.leap_trigger then
		-- Tauri: she leaps 3.1, 3.1, 3.2, 3.2, 3.1 after this yell
		self:CDBar("stages", 3, -12281, 131347)
	end
end

function mod:ArcaneBlitz(args)
	self:TargetMessage(args.spellId, args.sourceName, "Attention", "Alarm")
end

function mod:BonecrushingStrike(args)
	self:Message(args.spellId, "Important", "Alarm", CL.incoming:format(args.spellName))
end
