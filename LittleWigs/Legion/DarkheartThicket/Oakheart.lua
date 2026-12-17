
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Oakheart", 1466, 1655)
if not mod then return end
mod:RegisterEnableMob(103344)
mod.engageId = 1837
--------------------------------------------------------------------------------
-- Locals
--

local earthCount = 0
local breathCount = 0

-- Tauri: Shattered Earth -> Nightmare Breath (6.6s later) -> Crushing Grip (8.6s later) is a fixed
-- chain every 35s, Strangling Roots comes every 24s; Roots and Grip hold each other back
local timers = ns.NewCastQueue(mod, {
	{204574, cast = 2}, -- Strangling Roots
	{204666, cast = 1.6}, -- Shattered Earth
	{204667, cast = 1.6}, -- Nightmare Breath
	{204611, cast = 6}, -- Crushing Grip
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		{204646, "SAY", "ICON", "FLASH"}, -- Crushing Grip
		204574, -- Strangling Roots
		204667, -- Nightmare Breath
		204666, -- Shattered Earth
		204611, -- Crushing Grip
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "CrushingGripStart", 204611)
	self:Log("SPELL_CAST_START", "CrushingGrip", 204646)
	self:Log("SPELL_CAST_SUCCESS", "CrushingGripEnd", 204646)
	self:Log("SPELL_CAST_START", "StranglingRoots", 204574)
	self:Log("SPELL_CAST_START", "NightmareBreath", 204667)
	self:Log("SPELL_CAST_START", "ShatteredEarth", 204666)
end

function mod:OnEngage()
	earthCount = 0
	breathCount = 0
	timers:Reset()
	timers:Start(204666, 6.8) -- Shattered Earth
	timers:Start(204574, 11.9) -- Strangling Roots
	timers:Start(204667, 22.9) -- Nightmare Breath
	timers:Start(204611, 31.5) -- Crushing Grip
end

--------------------------------------------------------------------------------
-- Event Handlers
--

do
	local function printTarget(self, name, guid)
		self:TargetMessage(204646, name, "Urgent", "Alert", nil, nil, true)
		self:PrimaryIcon(204646, name)
		self:ScheduleTimer("DeleteMark", 5)
		if self:Me(guid) then
			self:Say(204646)
			self:SayCountdown(204646, 5, 8, 3)
			self:Flash(204646)
		end
	end
	function mod:CrushingGrip(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
	end
	function mod:CrushingGripEnd(args)
		self:PrimaryIcon(204646, name)
	end
	function mod:DeleteMark()
		self:PrimaryIcon(204646, nil)
	end
end

function mod:CrushingGripStart(args)
	timers:CastStart(args.spellId)
	local breathLeft = timers:TimeLeft(204667) -- Nightmare Breath, the next Grip follows it
	timers:Start(args.spellId, breathLeft and breathLeft > 0 and breathLeft + 8.6 or 31)
end

function mod:StranglingRoots(args)
	self:Message(args.spellId, "Attention")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 24)
end

function mod:NightmareBreath(args)
	self:Message(args.spellId, "Important", "Info")
	breathCount = breathCount + 1
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, breathCount == 1 and 31 or 35)
	timers:Start(204611, 8.6) -- Crushing Grip
end

function mod:ShatteredEarth(args)
	self:Message(args.spellId, "Important", "Alarm")
	earthCount = earthCount + 1
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, earthCount == 1 and 40.3 or 35)
	if earthCount > 1 then
		timers:Start(204667, 6.6) -- Nightmare Breath
	end
end
