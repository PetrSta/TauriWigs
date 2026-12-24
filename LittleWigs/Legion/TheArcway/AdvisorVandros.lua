
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Advisor Vandros", 1516, 1501)
if not mod then return end
mod:RegisterEnableMob(98208)
mod.engageId = 1829

--------------------------------------------------------------------------------
-- Locals
--

local blastCount = 1
local banished = false -- Banish In Time in progress
local paused = {} -- time left on each bar when Banish In Time started

-- Tauri: an ability that comes due during Accelerating Blast, Force Bomb or Unstable Mana
-- is cast right after that cast ends (Summon Chrono Shard is instant and waits too).
local timers = ns.NewCastQueue(mod, {
	{203176, cast = 2}, -- Accelerating Blast (1.9-2.6: it gets faster until purged)
	{202974, cast = 2}, -- Force Bomb
	{220871, cast = 2}, -- Unstable Mana
	{203881}, -- Summon Chrono Shard
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		203176, -- Accelerating Blast
		202974, -- Force Bomb
		{220871, "ICON", "SAY"}, -- Unstable Mana
		203882, -- Banish In Time
		203833, -- Time Split
		{203957, "SAY"}, -- Time Lock
		203881, -- Summon Chrono Shard
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "AcceleratingBlast", 203176)
	self:Log("SPELL_AURA_APPLIED", "AcceleratingBlastApplied", 203176)
	self:Log("SPELL_CAST_START", "ForceBomb", 202974)
	self:Log("SPELL_CAST_START", "UnstableManaStart", 220871)
	self:Log("SPELL_AURA_APPLIED", "UnstableMana", 220871)
	self:Log("SPELL_AURA_REMOVED", "UnstableManaRemoved", 220871)
	self:Log("SPELL_CAST_START", "BanishInTime", 203882)
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1") -- Banish In Time ends (203941)
	self:Log("SPELL_SUMMON", "ChronoShard", 203881)
	self:Log("SPELL_SUMMON", "ChronoShard", 203254)
	self:Log("SPELL_AURA_APPLIED", "TimeLock", 203957)
	self:Log("SPELL_AURA_REMOVED", "TimeLockRemoved", 203957)
end

function mod:OnEngage()
	blastCount = 1
	banished = false
	timers:Reset()
	-- Tauri: Accelerating Blast on pull, then every 7.0
	timers:Start(203881, 9.9) -- Summon Chrono Shard (10.0)
	self:CDBar(203833, 19.9) -- Time Split: the shard explodes 10.0 after it is summoned
	timers:Start(202974, 25) -- Force Bomb (25.3)
	self:RegisterUnitEvent("UNIT_HEALTH_FREQUENT", nil, "boss1")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:TimeLock(args)
	self:TargetMessage(args.spellId, args.destName, "Urgent", "Alarm")
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		local _, _, duration = self:UnitDebuff("player", args.spellId)
		self:SayCountdown(args.spellId, duration, 8, 5)
	end
end

function mod:TimeLockRemoved(args)
	if self:Me(args.destGUID) then
		self:CancelSayCountdown(203957)
	end
end



function mod:ChronoShard(args)
	timers:CastStart(203881)
	self:Message(203881, "Attention", "Alert")
	self:CDBar(203833, 10) -- Time Split: shard explodes 10.0-10.1 after it is summoned
	timers:Start(203881, 9.9) -- Tauri: 10.1 (9.9-10.1), later when it comes due during another cast
end

function mod:UNIT_HEALTH_FREQUENT(event, unit)
	local hp = UnitHealth(unit) / UnitHealthMax(unit) * 100
	if hp <= 55 then
		self:UnregisterUnitEvent(event, unit)
		self:Message(203882, "Attention", "Info", CL.incoming:format(self:SpellName(203882)))
	end
end

function mod:AcceleratingBlast(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 6.9) -- Tauri: 7.0 (6.9-7.0) from cast start, interrupted or not
	if self:Interrupter() then
		self:Message(args.spellId, "Attention", nil, CL.count:format(args.spellName, blastCount))
	end
	blastCount = blastCount + 1
	if blastCount > 3 then blastCount = 1 end
end

function mod:AcceleratingBlastApplied(args)
	local count = args.amount or 1
	if self:Dispeller("magic", true) and count > 5 and count % 3 == 0 then
		self:StackMessage(args.spellId, args.destName, count, "Urgent", "Alert")
	end
end

function mod:UnstableManaStart(args)
	timers:CastStart(args.spellId)
	self:Message(args.spellId, "Attention", "Long")
	timers:Start(args.spellId, 29.5) -- Tauri: 30.1, 29.9 (33.9 when an interrupt locked it out)
end

function mod:ForceBomb(args)
	timers:CastStart(args.spellId)
	self:Message(args.spellId, "Attention", "Info")
	timers:Start(args.spellId, 41.5) -- Tauri: 41.7, 42.0, 42.0 (43.5 when an interrupt locked it out)
end

function mod:UnstableMana(args)
	self:TargetBar(args.spellId, 8, args.destName)
	self:PrimaryIcon(220871, args.destName)
	if self:Me(args.destGUID) then
		self:TargetMessage(args.spellId, args.destName, "Urgent", "Alarm")
		self:Say(args.spellId)
		local _, _, duration = self:UnitDebuff("player", args.spellId)
		self:SayCountdown(args.spellId, duration, 8, 3)
	else
		self:TargetMessage(args.spellId, args.destName, "Urgent", "Alarm")
	end
end

function mod:UnstableManaRemoved(args)
	self:PrimaryIcon(220871, nil)
end

-- Tauri: all timers pause from the Banish In Time cast start until the boss returns
-- (pull 123.0 -> 166.0) and go on with the time they had left: Accelerating Blast 3.2 -> 3.2,
-- Summon Chrono Shard 1.7 -> 1.8, Force Bomb 27.9 -> 27.9. Unstable Mana starts then.
function mod:BanishInTime(args)
	banished = true
	paused = timers:Pause()
	blastCount = 1
	self:Message(args.spellId, "Important", "Long")
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 203941 and banished then -- Banish In Time ends, the boss is back
		banished = false
		for key, left in next, paused do
			if left > 0 then
				timers:Start(key, left)
			end
		end
		timers:Start(220871, 5) -- Unstable Mana (5.8, right after an Accelerating Blast)
	end
end
