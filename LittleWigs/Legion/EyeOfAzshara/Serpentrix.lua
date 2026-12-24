
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Serpentrix", 1456, 1479)
if not mod then return end
mod:RegisterEnableMob(91808, 97260)
mod.engageId = 1813

--------------------------------------------------------------------------------
-- Locals
--

local submergeHp = 66

-- Toxic Wound waits while Serpentrix casts Submerge or channels Rampage (Tauri log: due at 165.1,
-- held by Rampage until it was interrupted at 167.9, cast at 168.0)
local timers = ns.NewCastQueue(mod, {
	{191855, cast = 0}, -- Toxic Wound (instant)
	{192050, cast = 1}, -- Poison Spit: 1.0-1.2
	{191873, cast = 2.2}, -- Submerge: emote to cast 2.1-2.2, Rampage follows at once
	{191848, cast = 3}, -- Rampage: 30s channel, interrupted after 3.4-13.1 (keep bars early)
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		191797,  -- Winds
		191873, -- Submerge
		{191855, "SAY", "ICON"}, -- Toxic Wound
		192050, -- Poison Spit
		{192005, "SAY"}, -- Arcane Blast
		192007, -- Arcane Blast
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("CHAT_MSG_RAID_BOSS_EMOTE")
	
	self:Log("SPELL_AURA_APPLIED", "Winds", 191797)
	self:Log("SPELL_CAST_SUCCESS", "ToxicWoundCast", 191855)
	self:Log("SPELL_CAST_START", "PoisonSpit", 192050)
	self:Log("SPELL_CAST_SUCCESS", "Rampage", 191848)
	self:Log("SPELL_AURA_REMOVED", "RampageOver", 191848)
	self:Log("SPELL_AURA_APPLIED", "ToxicWound", 191855)
	self:Log("SPELL_AURA_REMOVED", "ToxicWoundOver", 191855)
	self:Log("SPELL_CAST_START", "ArcaneBlast", 192005)
	self:Log("SPELL_AURA_APPLIED", "ArcaneBlastApplied", 192007)
	self:Log("SPELL_AURA_APPLIED_DOSE", "ArcaneBlastApplied", 192007)
end

function mod:OnEngage()
	submergeHp = 66
	timers:Reset()
	timers:Start(191855, 14) -- Toxic Wound: 14.9
	timers:Start(192050, 10) -- Poison Spit: first cast on the pull, next 10.0 later
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:Winds(args)
	if self:Me(args.destGUID) then
		self:Message(191797, "Attention", "Alarm")
		self:CDBar(191797, 90)
	end
end

function mod:ArcaneBlastApplied(args)
	self:StackMessage(args.spellId, args.destName, args.amount, "red")
	self:PlaySound(args.spellId, "alert", args.destName)
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(192005, name, "Personal", "Alarm")
			self:Say(192005)
		elseif t-prev > 0.5 then
			prev = t
			self:TargetMessage(192005, name, "Personal", "None")
		end
	end
	function mod:ArcaneBlast(args)
		self:GetUnitTarget(printTarget, 0.3, args.sourceGUID)
	end
end

function mod:CHAT_MSG_RAID_BOSS_EMOTE(_, msg)
	if msg:find("191873", nil, true) then
		self:Message(191873, "Attention", "Long", CL.percent:format(submergeHp, self:SpellName(191873)))
		submergeHp = submergeHp - 33
		timers:Stop(192050) -- Poison Spit: not cast again until 10s after Rampage
		timers:CastStart(191873)
	end
end

function mod:Rampage(args)
	timers:Stop(192050) -- can be channeled again without a Submerge (7.3s after an interrupt in the log)
	timers:CastStart(args.spellId)
end

function mod:RampageOver()
	timers:Start(192050, 10) -- Poison Spit: 10.0-10.1 after Rampage ends
end

function mod:PoisonSpit(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 10) -- 10.0-10.1
end

function mod:ToxicWoundCast(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 25) -- 25.0-25.1, 27.9 when held by Rampage
end

function mod:ToxicWound(args)
	local _, _, duration = self:UnitDebuff("player", args.spellId)
	self:TargetMessage(args.spellId, args.destName, "Important", "Alarm")
	self:PrimaryIcon(args.spellId, args.destName)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		self:SayCountdown(args.spellId, duration, 8, 3)
	end
end

function mod:ToxicWoundOver(args)
	self:PrimaryIcon(args.spellId)
	if self:Me(args.destGUID) then
		self:CancelSayCountdown(args.spellId)
	end
end

