
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Fenryr", 1477, 1487)
if not mod then return end
mod:RegisterEnableMob(95674, 99868) -- Phase 1 Fenryr, Phase 2 Fenryr
mod.engageId = 1807

local LeapCount = 1
local RavenousLeapCount = 1
local RavenousLeapIconCount = 0
local fakedebuff = 0
local scentMissedTimer = nil

-- Tauri: Fenryr can't start an ability while casting another one, the ability is
-- then cast right after the blocking cast ends, see LittleWigs/CastQueue.lua
local timers = ns.NewCastQueue(mod, {
	{196543, cast = 1.6, delays = {[196512] = 4.7}}, -- Unnerving Howl, Tauri: 1.6 cast, no Claw Frenzy for 4.7s after the cast start
	{197556, cast = 3.3}, -- Ravenous Leap, Tauri: 3.15 cast + jump
	{196512, cast = 2}, -- Claw Frenzy, Tauri: Howl/Leap come 2.0-2.1s after it
	-- Scent of Blood, Tauri: 3.1 cast + 6s channel, then nothing for another ~9s (next ability 18.2s after the cast start).
	-- Uncertain: a cast can be skipped (see ClawFrenzy), so only its real cast pushes the other bars.
	{196838, cast = 18.1, uncertain = true},
})
--------------------------------------------------------------------------------
-- Initialization
--
local RavenousLeapMarker = mod:AddMarkerOption(true, "player", 1, 197556, 1, 2, 3, 4, 5, 6) --Ravenous Leap
function mod:GetOptions()
	return {
		"stages",
		196543, -- Unnerving Howl
		{197556, "SAY", "PROXIMITY", "FLASH"}, -- Ravenous Leap
		RavenousLeapMarker,
		196512, -- Claw Frenzy
		{196838, "SAY", "ICON"}, -- Scent of Blood
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_AURA_APPLIED", "Stealth", 196567)
	self:Log("SPELL_CAST_START", "UnnervingHowl", 196543)
	self:Log("SPELL_AURA_APPLIED", "RavenousLeap", 197556)
	self:Log("SPELL_AURA_REMOVED", "RavenousLeapRemoved", 197556)
	self:Log("SPELL_CAST_SUCCESS", "ClawFrenzy", 196512)
	self:Log("SPELL_CAST_START", "ScentOfBlood", 196838)
	self:Log("SPELL_AURA_REMOVED", "ScentOfBloodRemoved", 196838)
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
	self:Death("FenryrDead", 95674, 99868)
end

function mod:OnEngage()
	RavenousLeapCount = 1
	RavenousLeapIconCount = 0
	LeapCount = 1
	scentMissedTimer = nil
	timers:Reset()
	-- Tauri: phase 2 is a new encounter (ENCOUNTER_START) with a different npc (99868)
	if self:MobId(UnitGUID("boss1")) == 99868 then
		timers:Start(196543, 3.9) -- Unnerving Howl, Tauri: 4.0
		timers:Start(197556, 13.9) -- Ravenous Leap, Tauri: 14.0
		self:StartScentOfBlood(22.9) -- Tauri: 23.0
		-- Claw Frenzy: first one after Scent of Blood (and the next Howl), its bar starts with Scent of Blood
	else
		timers:Start(197556, 6.5) -- Ravenous Leap, Tauri: 6.6
		timers:Start(196512, 15) -- Claw Frenzy, Tauri: 15.1
		timers:Start(196543, 22) -- Unnerving Howl, Tauri: 22.1
	end
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:FenryrDead(args)
	fakedebuff = 1
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 197560 then
		self:Message(197556, "Attention", "Sonar", CL.count:format(self:SpellName(197556), LeapCount))
		LeapCount = LeapCount + 1
	end
end

function mod:Stealth(args)
	self:Message("stages", "Neutral", nil, CL.stage:format(2), false)
	-- Prevent the module wiping when moving to phase 2 and ENCOUNTER_END fires.
	self:ScheduleTimer("Reboot", 0.5) -- Delay a little
	self:ScheduleTimer("notfakedebuff", 0.6)
	timers:Pause() -- stop all bars, phase 2 starts its own on the next ENCOUNTER_START
	fakedebuff = 1
end

function mod:UnnervingHowl(args)
	self:Message(args.spellId, "Urgent", "Alert", CL.casting:format(args.spellName))
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 34.9) -- Tauri: 35.0 (37 when delayed by Claw Frenzy / Scent of Blood)
end

function mod:notfakedebuff()
	fakedebuff = 1
end

do
	local list = mod:NewTargetList()
	function mod:RavenousLeap(args)
		--"pull:10.1, 36.0" p2
		list[#list+1] = args.destName
		if #list == 1 then
			self:ScheduleTimer("TargetMessage", 0.3, args.spellId, list, "Attention", "Info", nil, nil, true)
			-- Tauri: a Claw Frenzy that comes due during the leap is not cast after it,
			-- its cooldown restarts instead (next one 13.3s after the leap started).
			-- Use the cooldown end, not the bar end: the bar may already be pushed to the end of the leap.
			local clawDue = timers.due[196512]
			local left = clawDue and clawDue - GetTime()
			timers:CastStart(args.spellId)
			timers:Start(args.spellId, 34.8) -- Tauri: 34.9-35.1 (35.5 when delayed by Claw Frenzy)
			self:CastBar(args.spellId, 2.9)
			if left and left < 3.3 then
				timers:Start(196512, 13.2)
			end
		end
		if self:Me(args.destGUID) then
			fakedebuff = 0
			self:ScheduleTimer("notfakedebuff", 7.8)
			self:OpenProximity(args.spellId, 10)
			self:Say(args.spellId)
			self:SayCountdown(197556, 3, 7, 2)
		end
		if self:GetOption(RavenousLeapMarker) then
			local icon = (RavenousLeapIconCount % 6) + 1
			SetRaidTarget(args.destName, icon)
			RavenousLeapIconCount = RavenousLeapIconCount + 1
		end
	end

	function mod:RavenousLeapRemoved(args)
		if self:Me(args.destGUID) then
			if fakedebuff == 0 then
				self:Flash(197556)
				self:Message(197556, "Personal", "Bam", CL.you:format(self:SpellName(197556)))
				SendChatMessage("{rt8}{rt8}{rt8}" ,"SAY" ,nil ,nil)
			end
			self:CloseProximity(args.spellId)
		end
		if self:GetOption(RavenousLeapMarker) then
			SetRaidTarget(args.destName, 0)
		end
	end
end

function mod:ClawFrenzy(args)
	self:Message(args.spellId, "Important")
	local scentDue = timers.due[196838]
	local left = scentDue and scentDue - GetTime()
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 10) -- Tauri: 10.0-10.2
	-- Tauri: a Scent of Blood that comes due during Claw Frenzy (2.0s) is not cast after it,
	-- the next one comes a full cycle later (70.0s gap, seen once): show that one right away.
	if left and left < 2 then
		self:StartScentOfBlood(left + 35)
	end
	LeapCount = 1
end

do
	local function printTarget(self, player, guid)
		self:PrimaryIcon(196838, player)
		if self:Me(guid) then
			self:Say(196838)
			self:SayCountdown(196838, 9, 8, 3)
			self:Message(196838, "Personal", "Bike Horn", CL.you:format(self:SpellName(196838)))
		else
			self:TargetMessage(196838, player, "Urgent", "Warning")
		end
	end
	function mod:StartScentOfBlood(length)
		timers:Start(196838, length)
		if scentMissedTimer then
			self:CancelTimer(scentMissedTimer)
		end
		scentMissedTimer = self:ScheduleTimer("ScentOfBloodMissed", length + 3.5)
	end
	-- Skipped for another reason: its bar ran out 3.5s ago without a cast, show the next cycle
	function mod:ScentOfBloodMissed()
		scentMissedTimer = nil
		self:StartScentOfBlood(31.5)
	end
	function mod:ScentOfBlood(args)
		self:GetBossTarget(printTarget, 0.4, args.sourceGUID)
		timers:CastStart(args.spellId) -- pushes Howl/Leap/Claw Frenzy that come due in the next 18.1s
		self:StartScentOfBlood(34.7) -- Tauri: 34.8-35.0
		timers:Start(196512, 18.1) -- Claw Frenzy, Tauri: 18.2 after Scent of Blood (or after the next Howl)
	end
	function mod:ScentOfBloodRemoved(args)
		self:PrimaryIcon(args.spellId)
		if self:Me(args.destGUID) then
			self:CancelSayCountdown(196838)
		end
	end
end
