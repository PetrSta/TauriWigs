
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Ashgolm", 1493, 1468)
if not mod then return end
mod:RegisterEnableMob(95886, 99233)
mod.engageId = 1816

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: a Volcano that comes due while Ash'golm is casting is cast right after it
local timers = ns.NewCastQueue(mod, {
	{192631, cast = 2.1}, -- Lava Wreath, Tauri: 2.0-2.2
	{192522, cast = 2.1}, -- Fissure, Tauri: 2.1
	{192520}, -- Volcano (instant)
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		192522, -- Fissure
		192520, -- Volcano
		192631, -- Lava Wreath
		192517, -- Brittle
		192519, -- Lava
		195187, -- Detonate
		-12727, -- Countermeasures
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("CHAT_MSG_MONSTER_EMOTE")
	self:Log("SPELL_CAST_START", "Fissure", 192522)
	self:Log("SPELL_CREATE", "Volcano", 192520)
	self:Log("SPELL_CAST_START", "LavaWreath", 192631)
	self:Log("SPELL_AURA_APPLIED", "Brittle", 192517)
	self:Log("SPELL_AURA_APPLIED", "Lava", 192519)
	self:Log("SPELL_CAST_START", "Detonate", 195187)
end

function mod:OnEngage()
	timers:Reset()
	self:CDBar(-12727, 6, nil, "ability_monk_counteractmagic") -- Countermeasures, Tauri: 6.1
	timers:Start(192520, 20) -- Volcano, Tauri: 20.3
	timers:Start(192631, 35) -- Lava Wreath, Tauri: 35.0
	timers:Start(192522, 52) -- Fissure, Tauri: 52.0
end

--------------------------------------------------------------------------------
-- Event Handlers
--
function mod:CHAT_MSG_MONSTER_EMOTE(_, _, sender)
	if sender == self:SpellName(-12727) then -- Countermeasures
		self:Message(-12727, "Positive", "Info", self:SpellName(-12727), false)
	end
end

function mod:Detonate(args)
	self:Message(args.spellId, "Attention", "Warning", CL.casting:format(args.spellName))
end

function mod:Fissure(args)
	self:Message(args.spellId, "Attention", "Alarm")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 42) -- Tauri: 42.0-42.1
end

function mod:LavaWreath(args)
	self:Message(args.spellId, "Urgent", "Alert")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 41.9) -- Tauri: 41.9-42.1
end

function mod:Volcano(args)
	self:Message(args.spellId, "Important", "Long")
	timers:CastStart(args.spellId)
	local cooldown = 19.7 -- Tauri: 19.7-20.2
	-- Every second Volcano comes due together with Lava Wreath, which always goes first
	local wreath = timers:TimeLeft(192631)
	if wreath and math.abs(wreath - cooldown) < 1 then
		cooldown = wreath + 2.1
	end
	timers:Start(args.spellId, cooldown)
end

function mod:Brittle(args)
	self:Message(args.spellId, "Positive", "Info")
	self:Bar(args.spellId, 20)
	-- Tauri: cooldowns are paused during Brittle (20s) and continue with the time they had left
	for spellId, left in next, timers:Pause() do
		timers:Start(spellId, math.max(left, 0) + 20)
	end
	if self:MythicPlus() or self:Mythic() then
		self:CDBar(-12727, 74.9, nil, "ability_monk_counteractmagic") -- Countermeasures, Tauri: 74.9, 75.2, 75.2
	end
end

function mod:Lava(args)
	if self:Me(args.destGUID) then
		self:Message(args.spellId, "Personal", "Alert", CL.underyou:format(args.spellName))
	end
end
