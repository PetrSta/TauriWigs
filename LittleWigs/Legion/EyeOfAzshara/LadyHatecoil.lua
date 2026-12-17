
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Lady Hatecoil", 1456, 1490)
if not mod then return end
mod:RegisterEnableMob(91789)
mod.engageId = 1811

local FocusedLightningCount = 0
local StaticNovaCount = 0

-- Tauri: an ability that comes due during another cast is cast right after it, see LittleWigs/CastQueue.lua.
-- Monsoon waited for Focused Lightning (pull+134.2 instead of 131.1) and for Beckon Storm (pull+70.9 instead of 70.0),
-- Beckon Storm started right at the end of Curse of the Witch (pull+18.6, 118.8).
local timers = ns.NewCastQueue(mod, {
	{193597, cast = 4}, -- Static Nova, Tauri: 4.0-4.2 cast
	{193611, cast = 4}, -- Focused Lightning, Tauri: 4.1-4.2 cast
	{193698, cast = 1.5}, -- Curse of the Witch, Tauri: 1.5-1.7 cast
	{"blob", cast = 2}, -- Beckon Storm (Saltsea Globule), Tauri: 2.1-2.2 cast
	{196610}, -- Monsoon, instant
})

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.blob = "{193682} ({-12139})" -- Beckon Storm (Saltsea Globule)
	L.blob_desc = 193682
	L.blob_icon = 193682

	L.custom_on_show_helper_messages = "Helper messages for Static Nova and Focused Lightning"
	L.custom_on_show_helper_messages_desc = "Enable this option to add a helper message telling you whether water or land is safe when the boss starts casting |cff71d5ffStatic Nova|r or |cff71d5ffFocused Lightning|r."

	L.water_safe = "%s (water is safe)"
	L.land_safe = "%s (land is safe)"
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		193597, -- Static Nova
		{193611, "PROXIMITY"}, -- Focused Lightning
		"custom_on_show_helper_messages",
		{193698, "SAY"}, -- Curse of the Witch
		"blob",
		196610, -- Monsoon
	}, {
		[196610] = "heroic"
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "StaticNova", 193597)
	self:Log("SPELL_CAST_START", "FocusedLightning", 193611)
	self:Log("SPELL_CAST_SUCCESS", "FocusedLightningSuccess", 193611)
	self:Log("SPELL_AURA_APPLIED", "CurseOfTheWitch", 193698)
	self:Log("SPELL_AURA_REMOVED", "CurseOfTheWitchRemoved", 193698)
	self:Log("SPELL_CAST_START", "BeckonStormStart", 193682)
	self:Log("SPELL_CAST_SUCCESS", "BeckonStorm", 193682)

	self:RegisterUnitEvent("UNIT_SPELLCAST_START", nil, "boss1")
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
end

function mod:OnEngage()
	FocusedLightningCount = 1
	StaticNovaCount = 1
	timers:Reset()
	timers:Start(193597, 10, CL.count:format(self:SpellName(193597), StaticNovaCount)) -- Static Nova, Tauri: 9.9
	timers:Start(193611, 25, CL.count:format(self:SpellName(193611), FocusedLightningCount)) -- Tauri: 24.9
	timers:Start(193698, 17) -- Curse of the Witch, Tauri: 17.0
	timers:Start("blob", 18, 193682) -- Beckon Storm, Tauri: 18.6, right after Curse of the Witch
	if not self:Normal() then
		timers:Start(196610, 30) -- Monsoon, Tauri mythic: 30.0
	end
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:StaticNova(args)
	self:Message(args.spellId, "Urgent", "Warning", self:GetOption("custom_on_show_helper_messages") and L.land_safe:format(args.spellName))
	StaticNovaCount = StaticNovaCount + 1
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 34, CL.count:format(args.spellName, StaticNovaCount)) -- pull:10.8, 35.2, 34.0 / m pull:10.8, 35.2, 36.4, 37.6, 34.0
end

function mod:FocusedLightning(args)
	self:Message(args.spellId, "Attention", "Alert", self:GetOption("custom_on_show_helper_messages") and L.water_safe:format(args.spellName))
	self:OpenProximity(args.spellId, 5) -- Excess Lightning (193624)
	FocusedLightningCount = FocusedLightningCount + 1
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 35, CL.count:format(args.spellName, FocusedLightningCount)) -- pull:25.4, 36.4, 35.2 / m pull:25.3, 36.4, 36.4, 37.6
end

function mod:FocusedLightningSuccess(args)
	self:CloseProximity(args.spellId)
end

function mod:UNIT_SPELLCAST_START(_, _, spellName)
	-- The cast uses several spell ids (193712, 193716, 193717 in one fight), so match the name
	if spellName == self:SpellName(193698) then -- Curse of the Witch
		-- Tauri m pull:17.0, 40.0, 29.9, 30.2, then none for 35.3+ (boss died)
		-- 30s cooldown, but a curse that comes due during Static Nova is not cast right after it: it took 40s instead.
		local nova = timers:TimeLeft(193597)
		local skipped = nova and nova < 30 and nova + 4 > 30
		timers:CastStart(193698)
		timers:Start(193698, skipped and 40 or 30)
	end
end

function mod:CurseOfTheWitch(args)
	if self:Me(args.destGUID) then
		self:TargetMessage(args.spellId, args.destName, "Personal", "Alarm")
		self:Say(args.spellId)
		local _, _, duration = self:UnitDebuff("player", args.spellId) -- Random lengths
		self:TargetBar(args.spellId, duration or 6, args.destName) -- "on YOU", the plain text is the cooldown bar
		if self:BarTimeLeft(CL.count:format(self:SpellName(193597), StaticNovaCount)) + 4.5 > 6 and 6 > self:BarTimeLeft(CL.count:format(self:SpellName(193597), StaticNovaCount)) then
			self:SayCountdown(args.spellId, duration, 8, 3)
		else
			self:SayCountdown(args.spellId, duration, nil, 3)
		end
	end
end

function mod:CurseOfTheWitchRemoved(args)
	if self:Me(args.destGUID) then
		self:Message(args.spellId, "Personal", nil, CL.removed:format(args.spellName))
		self:StopBar(args.spellName, args.destName)
	end
end

function mod:BeckonStormStart()
	timers:CastStart("blob")
	-- The queue has no icon argument: the spell id as text gives the bar both its name and its icon
	timers:Start("blob", 50, 193682) -- Tauri m pull:18.6, 50.1, 50.1 (spawn, retail: pull:21.3, 47.4 / m pull:21.3, 49.8, 47.4)
end

function mod:BeckonStorm()
	self:Message("blob", "Important", "Info", CL.spawned:format(self:SpellName(-12139)), L.blob_icon) -- Saltsea Globule
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	-- Starts by using 196629 then randomly swaps to using 196634 (mythic)
	if spellId == 196634 or spellId == 196629 then -- Monsoon
		self:Message(196610, "Positive")
		timers:CastStart(196610)
		timers:Start(196610, 20) -- Tauri: 20.0-20.1, 20.9 after Beckon Storm, 23.1 after Focused Lightning
	end
end
