
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Corstilax", 1516, 1498)
if not mod then return end
mod:RegisterEnableMob(98205)
mod.engageId = 1825

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: an ability that comes due while Corstilax is casting another one is cast
-- right after that cast (or channel) ends, so all four share a cast queue.
-- Sometimes the delayed cast shows no cast events at all: a Cleansing Force due
-- during Destabilized Orb (only its 196088 trigger is seen), an Orb due during
-- Quarantine (nothing is seen, only the Nightwell Energy burst ~3s later).
local timers = ns.NewCastQueue(mod, {
	{196068, cast = 7.1}, -- Suppression Protocol (2s cast + 5s channel)
	{195804, cast = 2}, -- Quarantine
	{196115, cast = 10.3}, -- Cleansing Force (2s cast + 8s channel)
	{220481, cast = 2.1}, -- Destabilized Orb
})

-- Tauri cooldowns, cast start to cast start (later when another cast delayed it)
local cooldowns = {
	[196068] = 46, -- Suppression Protocol (46.0-46.2)
	[195804] = 47, -- Quarantine (47.0-47.2)
	[196115] = 47, -- Cleansing Force (46.9-47.2, from the 196088 trigger)
	[220481] = 27, -- Destabilized Orb (27.0-27.1)
}

local lastCast = {}

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		195804, -- Quarantine
		{196068, "ICON", "SAY"}, -- Suppression Protocol
		196115, -- Cleansing Force
		{220481, "FLASH"}, -- Destabilized Orb
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "QuarantineStart", 195791)
	self:Log("SPELL_AURA_APPLIED", "Quarantine", 195804)
	self:Log("SPELL_CAST_START", "SuppressionProtocolStart", 196070)
	self:Log("SPELL_AURA_APPLIED", "SuppressionProtocol", 196068)
	self:Log("SPELL_AURA_REMOVED", "SuppressionProtocolRemoved", 196068)
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1") -- Cleansing Force trigger (196088)
	self:Log("SPELL_CAST_START", "DestabilizedOrbStart", 220481)
	self:Log("SPELL_CAST_SUCCESS", "DestabilizedOrb", 220481)
	self:Log("SPELL_AURA_APPLIED", "DestabilizedOrbDamage", 220500)
	self:Log("SPELL_PERIODIC_DAMAGE", "DestabilizedOrbDamage", 220500)
end

function mod:OnEngage()
	wipe(lastCast)
	timers:Reset()
	timers:Start(196068, 5.5) -- Suppression Protocol (5.6)
	if self:Mythic() then
		timers:Start(220481, 13) -- Destabilized Orb (13.0)
		self:ScheduleRepeatingTimer("OrbCheck", 0.5)
	end
	timers:Start(195804, 20) -- Quarantine (20.1)
	timers:Start(196115, 30) -- Cleansing Force (30.1)
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- A cast of an ability, seen by any of its events: restart its cooldown.
-- `ago` is the time since the cast started (some events come at its end).
local function castSeen(key, ago)
	local t = GetTime() - ago
	if lastCast[key] and t - lastCast[key] < 5 then return end -- already seen
	lastCast[key] = t
	if ago == 0 then
		timers:CastStart(key)
	end
	timers:Start(key, cooldowns[key] - ago)
	return true
end

function mod:QuarantineStart()
	castSeen(195804, 0)
end

function mod:Quarantine(args)
	self:TargetMessage(args.spellId, args.destName, "Attention", "Info", nil, nil, true)
	castSeen(args.spellId, 2) -- applied at the end of the 2s cast
end

function mod:SuppressionProtocolStart()
	castSeen(196068, 0)
end

function mod:SuppressionProtocol(args)
	castSeen(args.spellId, 0) -- applied at the cast start
	self:TargetMessage(args.spellId, args.destName, "Urgent", "Alarm")
	self:TargetBar(args.spellId, 8, args.destName)
	self:PrimaryIcon(args.spellId, args.destName)
	self:ScheduleTimer("PrimaryIcon", 8, args.spellId, nil)
	if self:Me(args.destGUID) then
		self:SayCountdown(args.spellId, 8, nil, 3)
		self:Say(args.spellId)
	end
end

function mod:SuppressionProtocolRemoved(args)
	self:PrimaryIcon(args.spellId, nil)
end

-- Tauri: 196088 comes with every Cleansing Force cast start, and also when the
-- Cleansing Force has no cast bar (it came due during a Destabilized Orb cast).
function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 196088 and castSeen(196115, 0) then
		self:Message(196115, "Urgent", "Alert")
		self:Bar(196115, 10, CL.cast:format(self:SpellName(196115)))
	end
end

function mod:DestabilizedOrbStart(args)
	castSeen(args.spellId, 0)
end

function mod:DestabilizedOrb(args)
	castSeen(args.spellId, 2.1)
	self:Message(args.spellId, "Attention")
end

-- Tauri: an Orb due during Quarantine is cast right after it without any cast
-- events, and its cooldown runs from there: once it is overdue, roll the bar on.
function mod:OrbCheck()
	local left = timers:TimeLeft(220481)
	if left and left < -1.5 then
		timers:Start(220481, cooldowns[220481] + left)
	end
end

do
	local prev = 0
	function mod:DestabilizedOrbDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Flash(220481)
				self:Message(220481, "Personal", "Alarm", CL.underyou:format(args.spellName))
			end
		end
	end
end
