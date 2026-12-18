
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Shade of Xavius", 1466, 1657)
if not mod then return end
mod:RegisterEnableMob(99192)
mod.engageId = 1839

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Nightmare Bolt comes 20.2-21.9s after the previous one (20.2, 21.9, 21.4, 21.7; the others were held
-- back by Feed on the Weak or Apocalyptic Nightmare). No other cast explains the spread, so it is random:
-- the bar uses the shortest cooldown and can end up to 1.8s early, never late.
local BOLT_COOLDOWN = 20.1

local timers = ns.NewCastQueue(mod, {
	{200050, cast = 5.1}, -- Apocalyptic Nightmare (no bar in the queue, only holds the others back)
	{200238, cast = 3.1}, -- Feed on the Weak (channel of up to 5s, often ends early)
	{200289, cast = 2.6}, -- Growing Paranoia
	{200185, cast = 3.1}, -- Nightmare Bolt
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		200050, -- Apocalyptic Nightmare
		{200289, "SAY", "ICON"}, -- Growing Paranoia
		{200185, "ICON", "SAY"}, -- Nightmare Bolt
		200238, -- Feed on the Weak
		{200238, "ICON", "SAY"}, -- Feed on the Weak
		200182, -- Festering Rip
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "GrowingParanoia", 200289)
	self:Log("SPELL_AURA_REMOVED", "GrowingParanoiaRemoved", 200289)
	self:Log("SPELL_CAST_START", "NightmareBolt", 212834, 200185) -- Normal, Heroic+
	self:Log("SPELL_AURA_REMOVED", "WakingNightmareOver", 200243)
	self:Log("SPELL_CAST_SUCCESS", "FeedOnTheWeak", 200238)
	self:Log("SPELL_AURA_APPLIED", "FeedOnTheWeakApplied", 200238)
	self:Log("SPELL_AURA_APPLIED", "FesteringRip", 200182)
	--self:Log("SPELL_AURA_REMOVED", "FeedOnTheWeakRemoved", 200238)
	--self:Log("SPELL_CAST_START", "FeedOnTheWeakApplied", 200238)
end

function mod:OnEngage()
	timers:Reset()
	timers:Start(200185, 6) -- Nightmare Bolt
	timers:Start(200238, 14.8) -- Feed on the Weak
	timers:Start(200289, 22) -- Growing Paranoia
	self:RegisterUnitEvent("UNIT_HEALTH_FREQUENT", nil, "boss1")
	self:UnregisterEvent("CHAT_MSG_MONSTER_YELL")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:FesteringRip(args)
	local _, class = UnitClass("player")
	if self:Dispeller("magic") or class == "WARLOCK" then
		self:TargetMessage(args.spellId, args.destName, "Important", "Long", nil, nil, self:Dispeller("magic"))
	end
end

function mod:UNIT_HEALTH_FREQUENT(event, unit)
	if UnitHealth(unit) / UnitHealthMax(unit) <= 0.50 then
		self:UnregisterUnitEvent(event, unit)

		-- If the boss is mid-cast/channel, Apocalyptic Nightmare is delayed until it finishes
		local _, _, _, _, _, endTime = UnitCastingInfo(unit) -- Legion return order
		if not endTime then
			_, _, _, _, _, endTime = UnitChannelInfo(unit)
		end
		local castLeft = endTime and math.max(0, endTime / 1000 - GetTime()) or 0

		self:Message(200050, "Neutral", "Long", CL.custom_sec:format(self:SpellName(200050), 5 + castLeft))
		if castLeft > 0 then
			self:Bar(200050, 5 + castLeft)
			-- Feed on the Weak can end early: start over when it really ends
			self:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "ApocalypticNightmare", unit)
			self:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "ApocalypticNightmare", unit)
		else
			self:ApocalypticNightmare(nil, unit)
		end
	end
end

-- Tauri: the cast itself has no start event. The cooldowns keep running during it.
function mod:ApocalypticNightmare(_, unit)
	self:UnregisterUnitEvent("UNIT_SPELLCAST_STOP", unit)
	self:UnregisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", unit)
	self:Bar(200050, 5)
	timers:CastStart(200050)
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		self:PrimaryIcon(200289, name)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(200289, name, "Attention", "Alarm")
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(200289, name, "Attention", "Alarm")
		end
	end
	function mod:GrowingParanoia(args)
		self:GetUnitTarget(printTarget, 0.4, args.sourceGUID)
		timers:CastStart(args.spellId)
		timers:Start(args.spellId, 30) -- Tauri: 30.1
	end
	function mod:GrowingParanoiaRemoved(args)
		self:PrimaryIcon(200289, nil)
	end
end

function mod:FeedOnTheWeak(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 26) -- Tauri: 26.0
end

function mod:FeedOnTheWeakApplied(args)
	if self:Me(args.destGUID) then
		self:TargetMessage(args.spellId, args.destName, "Important", "Warning")
		self:Say(args.spellId)
	else
		self:TargetMessage(args.spellId, args.destName, "Attention", "Alarm")
	end
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		self:SecondaryIcon(200185, name)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(200185, name, "Personal", "Bam")
			self:Say(200185)
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(200185, name, "Personal", "None")
		end
	end
	function mod:NightmareBolt(args)
		self:GetUnitTarget(printTarget, 0.4, args.sourceGUID)
		timers:CastStart(200185)
		timers:Start(200185, BOLT_COOLDOWN)
	end
	function mod:WakingNightmareOver(args)
		self:SecondaryIcon(200185, nil)
	end
end
