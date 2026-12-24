
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Naraxas", 1458, 1673)
if not mod then return end
mod:RegisterEnableMob(91005)
mod.engageId = 1792

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Naraxas can't start an ability while he is busy with another one, the ability
-- is then cast right after it, see LittleWigs/CastQueue.lua
local timers = ns.NewCastQueue(mod, {
	{205549, cast = 2.5}, -- Rancid Maw
	{210150, cast = 2}, -- Toxic Retch
	-- Spiked Tongue, Tauri: 6s cast + 10s channel, then Rancid Maw 17.4-17.6 after its start
	-- and Toxic Retch right after that one (19.9-20.3, once 21.3)
	{199178, cast = 17.4, delays = {[210150] = 19.9}},
	{199705, cast = 5}, -- Devouring (Spiked Tongue reached its target), Tauri: next cast 5.1 after its start
})
local cooldownEnd = {} -- [spellId] = when the cooldown is over, not counting the casts in its way

local function startCooldown(key, length)
	cooldownEnd[key] = GetTime() + length
	timers:Start(key, length)
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		199775, -- Frenzy
		{199178, "ICON", "SAY"}, -- Spiked Tongue
		205549, -- Rancid Maw
		210150, -- Toxic Retch
		-12527, -- Wormspeaker Devout
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_SUCCESS", "Frenzy", 199775)
	self:Log("SPELL_CAST_START", "SpikedTongue", 199176)
	self:Log("SPELL_AURA_APPLIED", "SpikedTongueApplied", 199178)
	self:Log("SPELL_AURA_REMOVED", "SpikedTongueRemoved", 199178)
	self:Log("SPELL_CAST_START", "RancidMaw", 205549)
	self:Log("SPELL_CAST_START", "ToxicRetch", 210150)
	self:Log("SPELL_CAST_SUCCESS", "Devouring", 199705)

	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
end

function mod:OnEngage()
	timers:Reset()
	startCooldown(199178, 50) -- Spiked Tongue
	startCooldown(205549, 8) -- Rancid Maw
	startCooldown(210150, 13) -- Toxic Retch
	self:CDBar(-12527, 9, -12527, 209906) -- Wormspeaker Devout: spell_shadow_ritualofsacrifice / Fanatic's Sacrifice / icon 136189
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:Frenzy(args)
	self:Message(args.spellId, "Attention", "Long", CL.percent:format(20, args.spellName))
end

do
	local function printTarget(self, name, guid)
		self:PrimaryIcon(199178, name)
		if self:Me(guid) then
			self:TargetMessage(199178, name, "Personal", "Bike Horn")
			self:Say(199178)
		else
			self:TargetMessage(199178, name, "Personal", "none")
		end
	end
	function mod:SpikedTongue(args)
		self:CDBar(199178, 6, CL.cast:format(args.spellName))
		timers:CastStart(199178)
		startCooldown(199178, 56.5) -- Tauri: 56.6, 56.7, 57.0, 58.1, always right after a Rancid Maw
		self:GetUnitTarget(printTarget, 0.4, args.sourceGUID)
		for unit in self:IterateGroup() do
			if self:Tank(unit) then
				self:PrimaryIcon(199178, unit)
				break
			end
		end
	end
end

function mod:SpikedTongueApplied(args)
	if self:MobId(args.destGUID) ~= 91005 then -- Naraxas
		self:TargetMessage(args.spellId, args.destName, "Positive", "Alarm", nil, nil, true)
		self:TargetBar(args.spellId, 10, args.destName)
		self:PrimaryIcon(args.spellId, args.destName)
		if self:Me(args.destGUID) then
			self:SayCountdown(199178, 10, 8, 5)
		end
	end
end

function mod:SpikedTongueRemoved(args)
	if self:MobId(args.destGUID) ~= 91005 then -- Naraxas
		self:Message(args.spellId, "Positive", nil, CL.over:format(args.spellName))
		self:StopBar(args.spellName, args.destName)
		self:PrimaryIcon(args.spellId)
		if self:Me(args.destGUID) then
			self:CancelSayCountdown(199178)
		end
	end
end

function mod:Devouring(args)
	-- The tongue channel ended early: start the queue over without the rest of its busy time
	local paused = timers:Pause()
	timers:CastStart(args.spellId)
	for key in next, paused do
		startCooldown(key, cooldownEnd[key] - GetTime())
	end
end

function mod:RancidMaw(args)
	self:Message(args.spellId, "Important", "Alert", CL.incoming:format(args.spellName))
	timers:CastStart(args.spellId)
	startCooldown(args.spellId, 17.9) -- Tauri: 18.0-18.2 when not delayed
end

function mod:ToxicRetch(args)
	self:Message(args.spellId, "Urgent", "Alert", CL.casting:format(args.spellName))
	timers:CastStart(args.spellId)
	startCooldown(args.spellId, 14) -- Tauri: 14.0-14.1 when not delayed
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 199817 then -- Call Minions
		self:ScheduleTimer("Message", 4, -12527, "Attention", "Info", CL.incoming:format(self:SpellName(-12527)), 209906)
		self:ScheduleTimer("Bar", 4, -12527, 65, -12527, 209906) -- spell_shadow_ritualofsacrifice / Fanatic's Sacrifice / icon 136189
	end
end

