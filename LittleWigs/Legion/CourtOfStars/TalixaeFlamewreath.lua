--TO DO
--maybe some sort of dispel warning when people reach x stacks of Withering Soul?

--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Talixae Flamewreath", 1571, 1719)
if not mod then return end
mod:RegisterEnableMob(104217)
mod.engageId = 1869

--------------------------------------------------------------------------------
-- Locals
--

local InfernalEruptionCount = 0
local BurningIntensityCount = 0
local WitheringSoulCount = 0
local witheringSoulDue = 0 -- GetTime() when the next Withering Soul is expected

-- The fight is scripted the same every pull (two logs matched within 0.2s), so the known
-- Withering Soul casts use fixed timers, keyed by the number of the upcoming cast.
-- [1] is measured from the pull, the others from the previous Withering Soul.
local witheringSoulTimers = { 11.9, 14.5, 14.5, 29.3, 31.4, 30.5, 15.7, 14.5 }

-- Fallback for casts after the table runs out. Withering Soul is not queued behind other casts on Tauri:
-- * due during Infernal Eruption (or within ~5s after its start) -> that cast is skipped, next one comes ~14.5s later
-- * due during Burning Intensity (or just before it starts) -> cast right after Burning Intensity finishes (2s cast)
local function WitheringSoulFromTable()
	return witheringSoulTimers[WitheringSoulCount] ~= nil
end

local function WitheringSoulBar(self, duration)
	witheringSoulDue = GetTime() + duration
	self:CDBar(208165, duration, CL.count:format(self:SpellName(208165), WitheringSoulCount))
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		207881, -- Infernal Eruption
		207906, -- Burning Intensity
		208165, -- Withering Soul
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "InfernalEruption", 207881)
	self:Log("SPELL_CAST_START", "BurningIntensity", 207906)
	self:Log("SPELL_CAST_START", "WitheringSoul", 208165)
	self:Death("TalixaeFlamewreathDeath", 104217)
end

function mod:OnEngage()
	InfernalEruptionCount = 1
	BurningIntensityCount = 1
	WitheringSoulCount = 1
	self:Bar(207906, 6, CL.count:format(self:SpellName(207906), BurningIntensityCount)) -- Burning Intensity
	WitheringSoulBar(self, witheringSoulTimers[1]) -- Withering Soul
	self:Bar(207881, 19.5, CL.count:format(self:SpellName(207881), InfernalEruptionCount)) -- Infernal Eruption
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:InfernalEruption(args)
	self:Message(args.spellId, "Urgent", "Long", CL.count:format(args.spellName, InfernalEruptionCount))
	InfernalEruptionCount = InfernalEruptionCount + 1
	self:Bar(args.spellId, 32, CL.count:format(self:SpellName(207881), InfernalEruptionCount))

	if WitheringSoulFromTable() then return end
	local left = witheringSoulDue - GetTime()
	if left > -1 and left < 5 then
		WitheringSoulBar(self, math.max(left, 0) + 14.5)
	end
end

function mod:BurningIntensity(args)
	self:Message(args.spellId, "Important", "Info", CL.count:format(args.spellName, BurningIntensityCount))
	BurningIntensityCount = BurningIntensityCount + 1
	self:Bar(args.spellId, 23, CL.count:format(self:SpellName(207906), BurningIntensityCount))

	if WitheringSoulFromTable() then return end
	local left = witheringSoulDue - GetTime()
	if left > -2 and left < 2 then
		WitheringSoulBar(self, 2)
	end
end

function mod:WitheringSoul(args)
	self:Message(args.spellId, "Attention", "Alert", CL.count:format(args.spellName, WitheringSoulCount))
	WitheringSoulCount = WitheringSoulCount + 1
	WitheringSoulBar(self, witheringSoulTimers[WitheringSoulCount] or 14.5)
end

function mod:TalixaeFlamewreathDeath(args)
	local AdvisorMod = BigWigs:GetBossModule("Advisor Melandrus", true)
	if AdvisorMod then
		AdvisorMod:Enable()
	end
end