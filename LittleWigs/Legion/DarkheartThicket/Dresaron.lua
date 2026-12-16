
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Dresaron", 1466, 1656)
if not mod then return end
mod:RegisterEnableMob(99200)
mod.engageId = 1838 -- START fires prior to engaging the boss

-- cast = time until the next ability can start: Down Draft is a 1.2s cast + 8s channel,
-- Breath of Corruption a 2s cast + 2s breath
local timers = ns.NewCastQueue(mod, {
	{199389, cast = 1.1}, -- Earthshaking Roar (goes before a Breath that is ready as well)
	{199345, cast = 9.2}, -- Down Draft
	{191325, cast = 4.1}, -- Breath of Corruption
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		199345, -- Down Draft
		199389, -- Earthshaking Roar	
		199460, -- Falling Rocks
		191325, -- Breath of Corruption
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "DownDraft", 199345)
	
	self:Log("SPELL_CAST_START", "EarthshakingRoar", 199389)

	self:Log("SPELL_AURA_APPLIED", "FallingRocksDamage", 199460)
	self:Log("SPELL_PERIODIC_DAMAGE", "FallingRocksDamage", 199460)
	self:Log("SPELL_PERIODIC_MISSED", "FallingRocksDamage", 199460)

	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")

	self:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", "CheckBossStatus")

	self:Death("Win", 99200)
end

function mod:OnEngage()
	timers:Reset()
	timers:Start(191325, 13.8) -- Breath of Corruption
	timers:Start(199389, 20.9) -- Earthshaking Roar
	timers:Start(199345, 24.8) -- Down Draft
end

--------------------------------------------------------------------------------
-- Event Handlers
--


function mod:EarthshakingRoar(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 25)
end

function mod:DownDraft(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 30)
	self:Message(args.spellId, "Important", "Warning")
end

do
	local prev = 0
	function mod:FallingRocksDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Message(args.spellId, "Personal", "Alarm", CL.you:format(args.spellName))
			end
		end
	end
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 199332 then -- Breath of Corruption
		self:Message(191325, "Attention", "Info")
		timers:CastStart(191325)
		timers:Start(191325, 14)
	end
end

