
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Hymdall", 1477, 1485)
if not mod then return end
mod:RegisterEnableMob(94960)
mod.engageId = 1805

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Bloodletting Sweep waits for Horn of Valor / Dancing Blade when it comes
-- due during them (cast right after their cast ends), so they share a cast queue.
-- A Dancing Blade due during a Sweep is not delayed but lost (see BloodlettingSweep).
local timers = ns.NewCastQueue(mod, {
	{191284, cast = 1.35}, -- Horn of Valor
	{193235, cast = 1.8, unblocked = true}, -- Dancing Blade
	{193092, cast = 1.15}, -- Bloodletting Sweep
})

local hornTime = 0 -- last Horn of Valor (expected first one before that)
local breathStarts = 0 -- Storm Breath casts started since the last Horn of Valor
local StormBreathCount = 0

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		{193235, "ICON", "SAY"}, -- Dancing Blade
		191284, -- Horn of Valor
		193092, -- Bloodletting Sweep
		188404, -- Storm Breath
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_SUCCESS", "DancingBladeSuccess", 193235)
	self:Log("SPELL_CAST_START", "DancingBlade", 193235)
	self:Log("SPELL_CAST_START", "HornOfValor", 191284)
	self:Log("SPELL_CAST_START", "BloodlettingSweep", 193092)

	self:Log("SPELL_CAST_START", "StormBreath", 188404)
	self:Log("SPELL_CAST_SUCCESS", "StormBreathSucess", 188404)

	self:Log("SPELL_PERIODIC_DAMAGE", "DancingBladeDamage", 193234)
	self:Log("SPELL_PERIODIC_MISSED", "DancingBladeDamage", 193234)
end

function mod:OnEngage()
	hornTime = GetTime() + 9.8
	breathStarts = 0
	StormBreathCount = 0
	timers:Reset()
	timers:Start(193235, 5) -- Dancing Blade (5.0)
	timers:Start(191284, 9.8) -- Horn of Valor (9.9)
	timers:Start(193092, 16) -- Bloodletting Sweep (16.1)
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- Each Horn of Valor summons 3 Storm Drakes: breaths start 4.9-5.0s after the Horn
-- cast start, then every 5.0s (4s cast each).
function mod:StormBreath(args)
	breathStarts = breathStarts + 1
	if breathStarts < 3 then
		self:CDBar(args.spellId, 4.9, CL.count:format(args.spellName, breathStarts + 1)) -- 4.9-5.1
	end
end

function mod:StormBreathSucess(args)
	StormBreathCount = StormBreathCount + 1
	self:Message(args.spellId, "green", "Alert", CL.count:format(args.spellName, StormBreathCount))
	if StormBreathCount == 3 then
		StormBreathCount = 0
	end
end

-- Tauri: 26.3-26.4 and 36.3-36.5 after each Horn of Valor (every 42s), also after a lost cast
local bladeTimes = {26.2, 36.3, 68.2}
local function startBladeBar()
	local sinceHorn = GetTime() - hornTime
	for i = 1, #bladeTimes do
		local left = bladeTimes[i] - sinceHorn
		if left > 5 then -- skips the one being cast or lost now
			timers:Start(193235, left)
			return
		end
	end
end

do	
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		self:PrimaryIcon(193235, name)
		if self:Me(guid) then
			prev = t
			self:Say(193235)
			self:TargetMessage(193235, name, "Personal", "Warning")
		elseif t-prev > 2 then
			prev = t
			self:TargetMessage(193235, name, "Urgent", "Alert")
		end
	end

	function mod:DancingBlade(args)
		timers:CastStart(args.spellId)
		startBladeBar()
		self:GetBossTarget(printTarget, 0.4, args.sourceGUID)
	end
		
	function mod:DancingBladeSuccess(args)
		self:PrimaryIcon(193235, nil)
	end
end

function mod:HornOfValor(args)
	self:Message(args.spellId, "Important", "Long", CL.casting:format(args.spellName))
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 42) -- Tauri: pull:9.9, then 42.0 every time
	hornTime = GetTime()
	if math.abs((timers:TimeLeft(193235) or 0) - bladeTimes[1]) > 1 then -- Dancing Blade bar missing or off
		startBladeBar()
	end
	breathStarts = 0
	StormBreathCount = 0
	self:CDBar(188404, 4.9, CL.count:format(self:SpellName(188404), 1)) -- Storm Breath: 4.9-5.0 after the Horn
end

function mod:BloodlettingSweep(args)
	self:Message(args.spellId, "Attention", self:Tank() and "Info")
	timers:CastStart(args.spellId)
	-- Tauri: a Dancing Blade due during this cast (1.15s) is skipped, the next one comes at its usual time
	local bladeLeft = timers:TimeLeft(193235)
	if bladeLeft and bladeLeft < 1 then
		startBladeBar()
	end
	-- Tauri: 18.0-18.1 start to start, later when Horn of Valor / Dancing Blade is being cast then
	timers:Start(args.spellId, 18)
end

do
	local prev = 0
	function mod:DancingBladeDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Message(193235, "Personal", "Alarm", CL.you:format(args.spellName))
			end
		end
	end
end


