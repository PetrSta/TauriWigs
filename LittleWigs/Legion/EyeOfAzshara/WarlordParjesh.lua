
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Warlord Parjesh", 1456, 1480)
if not mod then return end
mod:RegisterEnableMob(91784)
mod.engageId = 1810

--------------------------------------------------------------------------------
-- Locals
--
local addCount = 1
local lastReinforcements = 0
-- Tauri: the boss casts these one after another, a spell that comes off cooldown
-- during another cast waits for it (Crashing Wave -> Impaling Spear -> Call Reinforcements)
local timers = ns.NewCastQueue(mod, {
	{191900, cast = 3.3}, -- Crashing Wave (2.5s cast, Impaling Spear starts 3.3s after it)
	{192094, cast = 5.1}, -- Impaling Spear (5s cast)
	{192131, cast = 3, uncertain = true}, -- Throw Spear (instant, nothing else for 3s; only cast at distant players, often skipped)
	{196563, cast = 2}, -- Call Reinforcements (2s cast)
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		{192094, "ICON", "SAY", "FLASH"}, -- Impaling Spear
		{192131, "ICON", "SAY"}, -- Throw Spear
		197064, -- Enrage
		197502, -- Restoration
		191900, -- Crashing Wave
		192053, -- Quicksand
		192072, -- Call Reinforcements
		196563, -- Call Reinforcements
	}, {
		[192094] = "general",
		[192072] = "normal",
		[196563] = "heroic",
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_AURA_APPLIED", "ImpalingSpear", 192094)
	self:Log("SPELL_AURA_REMOVED", "ImpalingSpearOver", 192094)
	self:Log("SPELL_AURA_APPLIED", "ThrowSpear", 192131)
	self:Log("SPELL_AURA_REMOVED", "ThrowSpearRemoved", 192131)
	self:Log("SPELL_CAST_SUCCESS", "ThrowSpearCast", 192131)
	self:Log("SPELL_CAST_SUCCESS", "CallReinforcementsNormal", 192072, 192073)
	self:Log("SPELL_CAST_START", "CallReinforcementsStart", 196563)
	self:Log("SPELL_CAST_SUCCESS", "CallReinforcements", 196563)
	self:Log("SPELL_AURA_APPLIED", "Enrage", 197064)
	self:Log("SPELL_CAST_START", "Restoration", 197502)
	self:Log("SPELL_CAST_START", "CrashingWave", 191900)

	self:Log("SPELL_AURA_APPLIED", "QuicksandDamage", 192053)
	self:Log("SPELL_PERIODIC_DAMAGE", "QuicksandDamage", 192053)
	self:Log("SPELL_PERIODIC_MISSED", "QuicksandDamage", 192053)

	self:RegisterUnitEvent("UNIT_POWER", nil, "boss1")
	self:RegisterUnitEvent("UNIT_SPELLCAST_STOP", nil, "boss1")
end

function mod:OnEngage()
	addCount = 1
	lastReinforcements = 0
	timers:Reset()
	timers:Start(191900, self:Normal() and 31 or 25) -- Crashing Wave, m: 25.1
	timers:Start(192094, self:Normal() and 35 or 28) -- Impaling Spear, m: 28.4 (right after Crashing Wave)
	timers:Start(192131, 10.9) -- Throw Spear, not seen this early on Tauri (only cast at distant players)
	if self:Normal() then
		self:CDBar(192072, 5) -- Call Reinforcements
	else
		timers:Start(196563, 3) -- Call Reinforcements, m: cast start 3.0 (2 pulls)
	end
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:UNIT_SPELLCAST_STOP(_, _, _, _, _, spellId)
	if spellId == 191946 then
		self:PrimaryIcon(192094, nil)
		self:CancelSayCountdown(192094)
	end
end

do
	local prev = 0
	function mod:UNIT_POWER(event, unit)
		local t = GetTime()
		if t-prev > 0.5 then
			prev = t
			local power = UnitPower(unit, 3)
			if power > 89 and power < 94 then
				self:Message(191900, "Personal", "Bike Horn", CL.percent:format(power, self:SpellName(191900)))
			end
		end
	end
end

function mod:ThrowSpearCast(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 15) -- Tauri m: 14.9-15.1 when cast in a row, often skipped (no distant player)
end

function mod:ImpalingSpear(args)
	self:TargetMessage(args.spellId, args.destName, "Important", "Warning")
	timers:CastStart(args.spellId) -- the debuff is applied at the cast start (191946)
	timers:Start(args.spellId, 27) -- Tauri m: 26.8-27.4, 29.6 after a Crashing Wave delayed by Throw Spear
	self:PrimaryIcon(args.spellId, args.destName)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		self:Flash(args.spellId)
		self:SayCountdown(192094, 5, 8, 3)
	end
end

function mod:ImpalingSpearOver(args)
	self:PrimaryIcon(args.spellId, nil)
	if self:Me(args.destGUID) then
		self:CancelSayCountdown(192094)
	end
end

function mod:ThrowSpear(args)
	self:SecondaryIcon(args.spellId, args.destName)
	if self:Me(args.destGUID) then
		self:Say(192131)
		self:TargetMessage(args.spellId, args.destName, "Personal", "Bam")
	else
		self:TargetMessage(args.spellId, args.destName, "Attention", "Alarm")
	end
end

function mod:ThrowSpearRemoved(args)
	self:SecondaryIcon(args.spellId, nil)
end

do
	function mod:CallReinforcementsNormal(args) -- Normal only
		--["192073-Call Reinforcements"] = "pull:26.0, 52.3",
		--["192072-Call Reinforcements"] = "pull:5.4, 52.3, 52.2",
		-- Tauri: 192072 and 192073 also succeed together with every Heroic+ 196563 cast, ignore them then
		if not self:Normal() or GetTime() - lastReinforcements < 1 then return end
		self:Message(192072, "Attention", "Info", args.spellName, args.spellId)
		self:CDBar(192072, addCount % 2 == 0 and 31 or 20, args.spellName, args.spellId == 192072 and 192073 or 192072) -- Use correct icon for upcoming add
		addCount = addCount + 1
	end
	function mod:CallReinforcementsStart(args) -- Heroic +
		timers:CastStart(args.spellId)
		timers:Start(args.spellId, 27) -- Tauri m: 26.9-27.3 start to start when not delayed by other casts
	end
	function mod:CallReinforcements(args) -- Heroic +
		lastReinforcements = GetTime()
		self:Message(args.spellId, "Attention", "Info")
	end
end

function mod:Enrage(args)
	self:Message(args.spellId, "Urgent", "Alert", CL.percent:format(30, args.spellName))
end

function mod:Restoration(args)
	self:Message(args.spellId, "Positive", self:Interrupter() and "Warning" or "Long", CL.casting:format(args.spellName))
end

function mod:CrashingWave(args)
	self:Message(args.spellId, "Attention", "Alert", CL.casting:format(args.spellName))
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 27) -- Tauri m: 26.9-27.6, 29.5 when delayed by Throw Spear
end

do
	local prev = 0
	function mod:QuicksandDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Message(args.spellId, "Personal", "Alarm", CL.underyou:format(args.spellName))
			end
		end
	end
end
