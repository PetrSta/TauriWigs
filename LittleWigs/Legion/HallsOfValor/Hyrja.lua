
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Hyrja", 1477, 1486)
if not mod then return end
mod:RegisterEnableMob(95833)
mod.engageId = 1806 -- Fires when you attack the 2 mobs prior to the boss...

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: every ability waits for the cast in progress (Arcing Bolt and Shield of
-- Light always come right after Eye of the Storm / Sanctify, Choose Special waits
-- for Arcing Bolt), so they share a cast queue.
local timers = ns.NewCastQueue(mod, {
	{191976, cast = 1.35}, -- Arcing Bolt
	{200901, cast = 13.2}, -- Eye of the Storm (4s cast + 9s channel)
	{192307, cast = 11.6}, -- Sanctify (2.5s cast + 9s channel)
	{192048, cast = 0}, -- Expel Light (instant)
	{192018, cast = 2}, -- Shield of Light
})

-- Mystic Empowerment: the special (every 30s) is Sanctify when the newest active
-- empowerment is Holy, otherwise Eye of the Storm.
local thunder, holy, newest = false, false, nil
local nextSpecial = 200901
local boltDue = nil -- when Arcing Bolt comes off cooldown
local thunderEnd = nil -- when Thunder fades, nil while it grows

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		200901, -- Eye of the Storm
		{191976, "ICON", "SAY"}, -- Arcing Bolt
		192307, -- Sanctify
		{192048, "ICON", "FLASH", "PROXIMITY", "SAY"}, -- Expel Light
		192018, -- Shield of Light
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", "CheckBossStatus")

	self:Log("SPELL_CAST_START", "EyeOfTheStormOrSanctify", 200901, 192307) -- Eye of the Storm, Sanctify
	self:Log("SPELL_CAST_START", "ShieldOfLight", 192018)

	self:Log("SPELL_CAST_START", "ArcingBolt", 191976)
	self:Log("SPELL_CAST_SUCCESS", "ArcingBoltSuccess", 191976)

	self:Log("SPELL_CAST_SUCCESS", "ExpelLightCast", 192044) -- Tauri: no target and no 192048 debuff in the logs
	self:Log("SPELL_AURA_APPLIED", "ExpelLight", 192048)
	self:Log("SPELL_AURA_REMOVED", "ExpelLightRemoved", 192048)

	self:Log("SPELL_AURA_APPLIED", "EmpowermentThunder", 192132) -- Mystic Empowerment: Thunder, grants Arcing Bolt
	self:Log("SPELL_AURA_APPLIED_DOSE", "EmpowermentThunderGained", 192132)
	self:Log("SPELL_AURA_REMOVED_DOSE", "EmpowermentThunderLost", 192132)
	self:Log("SPELL_AURA_REMOVED", "EmpowermentThunderRemoved", 192132)
	self:Log("SPELL_AURA_APPLIED", "EmpowermentHoly", 192133) -- Mystic Empowerment: Holy, grants Expel Light
	self:Log("SPELL_AURA_REMOVED", "EmpowermentHolyRemoved", 192133)

	self:Death("Win", 95833)
end

function mod:OnEngage()
	thunder, holy, newest = false, false, nil
	nextSpecial = 200901
	boltDue, thunderEnd = nil, nil
	timers:Reset()
	timers:Start(191976, 4) -- Arcing Bolt (Thunder is applied at 4s and she casts it at once)
	timers:Start(200901, 9) -- Eye of the Storm
	timers:Start(192018, 20) -- Shield of Light (always waits for the first Eye of the Storm)
end

--------------------------------------------------------------------------------
-- Event Handlers
--

local function isBoss(self, args)
	return self:MobId(args.sourceGUID) == 95833 -- not the trash versions
end

-- move the pending special bar to the special the newest empowerment gives
local function updateSpecial()
	local want = newest == "holy" and 192307 or 200901
	if want ~= nextSpecial then
		local left = timers:TimeLeft(nextSpecial)
		if left and left > 0 then
			timers:Stop(nextSpecial)
			timers:Start(want, left)
		end
		nextSpecial = want
	end
end

local function startBolt(length)
	boltDue = GetTime() + length
	timers:Start(191976, length)
end

-- No Arcing Bolt without Thunder: drop its bar (it would push the others back) as soon as it is
-- known that Thunder fades first, bring it back if Thunder grows again
local function updateBolt()
	local t, left = GetTime(), timers:TimeLeft(191976)
	if left and thunderEnd and t + left > thunderEnd then
		timers:Stop(191976)
	elseif not left and not thunderEnd and boltDue then
		timers:Start(191976, boltDue - t)
	end
end

function mod:EyeOfTheStormOrSanctify(args)
	if not isBoss(self, args) then return end
	self:Message(args.spellId, "Urgent", "Long")
	timers:CastStart(args.spellId)
	timers:Stop(args.spellId == 200901 and 192307 or 200901) -- in case the other one was predicted
	nextSpecial = newest == "holy" and 192307 or 200901
	timers:Start(nextSpecial, 30)
end

function mod:ShieldOfLight(args)
	if not isBoss(self, args) then return end
	self:Message(args.spellId, "Important", "Alert")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 20) -- not seen unblocked: 19.7-26.9, always right after a special
end

do
	local function printTarget(self, name, guid)
		self:TargetMessage(191976, name, "Attention", "Alarm", nil, nil, true)
		self:SecondaryIcon(191976, name)
		if self:Me(guid) then
			self:Say(191976)
		end
	end

	function mod:ArcingBolt(args)
		if not isBoss(self, args) then return end
		self:GetUnitTarget(printTarget, 0.4, args.sourceGUID)
		timers:CastStart(args.spellId)
		startBolt(11) -- 11.0-11.1 start to start
		updateBolt()
	end

	function mod:ArcingBoltSuccess(args)
		self:SecondaryIcon(191976, nil)
	end
end

function mod:ExpelLightCast(args)
	if not isBoss(self, args) then return end
	self:Message(192048, "Attention", "Alarm")
	timers:CastStart(192048)
	-- no repeat bar: cast once per Holy empowerment in the logs (Holy faded 21.9s later)
end

function mod:ExpelLight(args)
	self:TargetMessage(args.spellId, args.destName, "Attention", self:Me(args.destGUID) and "Warning" or "Alarm", nil, nil, true)
	self:TargetBar(args.spellId, 3, args.destName)
	if self:Me(args.destGUID) then
		self:OpenProximity(args.spellId, 8)
		self:Flash(args.spellId)
		local _, _, duration = self:UnitDebuff("player", args.spellId)
		self:SayCountdown(args.spellId, duration, 2, 3)
	else
		self:OpenProximity(args.spellId, 8, args.destName)
	end
	self:PrimaryIcon(args.spellId, args.destName)
end

function mod:ExpelLightRemoved(args)
	self:CloseProximity(args.spellId)
	self:PrimaryIcon(args.spellId)
	if self:Me(args.destGUID) then
		self:Message(args.spellId, "Positive", "Info", CL.removed:format(args.spellName))
		self:CancelSayCountdown(args.spellId)
	end
end

function mod:EmpowermentThunder(args)
	if self:MobId(args.destGUID) ~= 95833 then return end
	thunder, newest = true, "thunder"
	thunderEnd = nil
	-- she casts Arcing Bolt as soon as she gets Thunder, unless she is casting
	local busy = timers.busyUntil - GetTime()
	if busy > 0 then
		startBolt(busy)
	end
	updateSpecial()
end

function mod:EmpowermentThunderGained(args)
	if self:MobId(args.destGUID) ~= 95833 then return end
	thunderEnd = nil
	updateBolt()
end

function mod:EmpowermentThunderLost(args)
	if self:MobId(args.destGUID) ~= 95833 then return end
	-- Tauri: 2 stacks every 4s until it is gone, unless she gains Thunder again
	thunderEnd = GetTime() + math.ceil(args.amount / 2) * 4
	updateBolt()
end

function mod:EmpowermentThunderRemoved(args)
	if self:MobId(args.destGUID) ~= 95833 then return end
	thunder = false
	boltDue, thunderEnd = nil, nil
	if newest == "thunder" and holy then
		newest = "holy"
	end
	timers:Stop(191976) -- Arcing Bolt
	updateSpecial()
end

function mod:EmpowermentHoly(args)
	if self:MobId(args.destGUID) ~= 95833 then return end
	holy, newest = true, "holy"
	timers:Start(192048, 22) -- Expel Light: 22.2-22.4 after Holy (waited for Sanctify), 27.0 once
	updateSpecial()
end

function mod:EmpowermentHolyRemoved(args)
	if self:MobId(args.destGUID) ~= 95833 then return end
	holy = false
	if newest == "holy" and thunder then
		newest = "thunder"
	end
	timers:Stop(192048) -- Expel Light
	updateSpecial()
end
