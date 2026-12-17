--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Tirathon Saltheril", 1493, 1467)
if not mod then return end
mod:RegisterEnableMob(95885, 99013, 98177) -- Tirathon, Drelanim
mod.engageId = 1815

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.warmup_trigger = "I will serve MY people, the exiled and the reviled."
	L.warmup_trigger2 = "I gave of my flesh, my soul; my people shun me as a freak."
end
--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: in Havoc form every Darkstrikes came 1.5s after the Hatred beam ended, so a late Hatred
-- should push it back, see LittleWigs/CastQueue.lua
local timers = ns.NewCastQueue(mod, {
	{191765, cast = 0.2}, -- Swoop, Tauri: Furious Blast 0.3-0.4 after it
	{191823, cast = 4.5}, -- Furious Blast, Tauri: Hatred 4.6-4.8 after its start
	{190830, cast = 13.6}, -- Hatred, 2.1 cast + 10s beam, Tauri: Darkstrikes 13.7 after its start
	{202913, cast = 2.1}, -- Fel Mortar
	{191941, cast = 2.1}, -- Darkstrikes
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		"warmup",
		191941, -- Darkstrikes
		191853, -- Furious Flames
		191823, -- Furious Blast
		190830, -- Hatred
		192504, -- Metamorphosis (Havoc)
		202740, -- Metamorphosis (Vengeance)
		191765, -- Swoop
		202913, -- Fel Mortar
	}, {
		[192504] = 192504 -- Metamorphosis
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	self:RegisterUnitEvent("UNIT_SPELLCAST_START", nil, "boss1") -- Tauri: Hatred has no SPELL_CAST_START
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
	self:Log("SPELL_CAST_START", "DarkstrikesCast", 191941, 204151)
	self:Log("SPELL_AURA_APPLIED", "DarkstrikesApplied", 191941, 204151) -- 204151 in Vengeance form
	self:Log("SPELL_AURA_APPLIED", "Vengeance", 202740)
	self:Log("SPELL_AURA_APPLIED", "Havoc", 192504)
	self:Log("SPELL_AURA_APPLIED", "FuriousFlamesApplied", 191853)
	self:Log("SPELL_CAST_START", "FuriousBlast", 191823)
	self:Log("SPELL_CAST_START", "FelMortar", 202913)
end

function mod:OnEngage()
	timers:Reset()
	timers:Start(191941, 5) -- Darkstrikes, Tauri: 5.0
	timers:Start(202913, 15) -- Fel Mortar, Tauri: 15.1
end

function mod:VerifyEnable(_, mobId)
	if mobId == 99013 then -- Drelanim is a friendly NPC
		local _, _, completed = C_Scenario.GetCriteriaInfo(1)
		return not completed
	end
	return true
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:Warmup(event, msg)
	if msg == L.warmup_trigger then
		self:UnregisterEvent(event)
		self:Bar("warmup", 12, CL.active, "achievement_dungeon_vaultofthewardens")
	elseif msg == L.warmup_trigger2 then
		self:Bar("warmup", 22, CL.active, "achievement_dungeon_vaultofthewardens")
	end
end

function mod:DarkstrikesCast(args)
	self:Message(191941, "Important", self:Tank() and "Alarm", CL.casting:format(args.spellName))
	timers:CastStart(191941)
	timers:Start(191941, 30) -- Tauri: 30.0-30.2
end

function mod:DarkstrikesApplied(args)
	self:TargetMessage(191941, args.destName, "Urgent")
	self:Bar(191941, 10, CL.onboss:format(args.spellName))
end

function mod:FelMortar(args)
	self:Message(args.spellId, "Personal", "Alert")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 15) -- Tauri: 15.0-15.2
end

function mod:Havoc(args)
	self:Message(args.spellId, "Neutral", "Info")
	timers:Pause() -- cooldowns reset, no Fel Mortar in this form
	timers:Start(191765, 9) -- Swoop, Tauri: 9.0
	timers:Start(191823, 9.3) -- Furious Blast, Tauri: 9.4
	timers:Start(190830, 13.9) -- Hatred, Tauri: 14.0
	timers:Start(191941, 27.6) -- Darkstrikes, Tauri: 27.7
end

function mod:UNIT_SPELLCAST_START(_, _, _, _, _, spellId)
	if spellId == 190830 then -- Hatred
		timers:CastStart(spellId)
		timers:Start(spellId, 30) -- Tauri: 29.9-30.1
	end
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, spellName, _, _, spellId)
	if spellId == 190830 then -- Hatred
		self:Message(spellId, "Attention", "Warning")
		self:Bar(spellId, 10, CL.cast:format(spellName))
	elseif spellId == 191765 then -- Swoop
		timers:CastStart(spellId)
		timers:Start(spellId, 30) -- Tauri: 30.0-30.1
		self:Message(spellId, "Attention", "Warning")
	end
end

function mod:Vengeance(args)
	self:Message(args.spellId, "Neutral", "Info")
	timers:Pause() -- cooldowns reset, no Swoop, Furious Blast or Hatred in this form
	timers:Start(191941, 3.9) -- Darkstrikes, Tauri: 4.0
	timers:Start(202913, 8.8) -- Fel Mortar, Tauri: 8.9
end

function mod:FuriousFlamesApplied(args)
	if self:Me(args.destGUID) then
		self:Message(args.spellId, "Personal", "Alert", CL.underyou:format(args.spellName))
	end
end

function mod:FuriousBlast(args)
	self:Message(args.spellId, "Urgent", "Alarm", CL.casting:format(args.spellName))
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 30) -- Tauri: 30.0-30.1
end
