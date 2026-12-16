
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Cordana Felsong", 1493, 1470)
if not mod then return end
mod:RegisterEnableMob(95888, 100525, 100364)
mod.engageId = 1818

--------------------------------------------------------------------------------
-- Locals
--

local warnedForStealLight = nil
local warnedForCreepingDoom = nil
local glaiveCount = 0
local lightStolen = nil -- the Avatar of Shadow is up and Cordana is gone
local pausedTimers = nil -- [key] = time left on the bar when Cordana stopped casting (can be negative)

local MobsMarks = { [8] = true, [7] = true, [6] = true, [5] = true }
local MobsMarked = {}

-- Detonating Moonglaive cooldowns by cast count, without the time other casts and the pauses add.
-- Where a cast in progress hid the end of the cooldown the value is inside the possible range.
local glaiveCooldowns = {
	7.1, 7.2, 7.2, 9.9, 8.3, 9.5, 9, 8.3, 7.5, 8, 8.2, 9.6, 9.6, 7.2, 9.2, -- 9th: Steal Light, 14th: first Creeping Doom
	7.6, 9, 9.6, 9.6, 7.8, 7.2, 9.1, 9.5, 8, 7.3, 9.7, 7.8, 10.1, 8.8,
}

-- the queue passes no icon and "kick_combo" is not a spell id
local bars = {
	CDBar = function(_, key, length, text)
		mod:CDBar(key, length, text, key == "kick_combo" and 197251 or nil)
	end,
	StopBar = function(_, text)
		mod:StopBar(text)
	end,
}

-- Tauri: an ability that comes due during another cast is cast right after it, see LittleWigs/CastQueue.lua
local timers = ns.NewCastQueue(bars, {
	{197422, cast = 2.1}, -- Creeping Doom, Tauri: 2.1
	{"kick_combo", cast = 1.7}, -- Knockdown Kick + Turn Kick, Tauri: 1.7
	{213583, cast = 0.5}, -- Deepening Shadows, Tauri: 0.5
	{197513, cast = 0}, -- Detonating Moonglaive (instant)
	{197796, cast = 0}, -- Avatar of Vengeance (instant)
})

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.kick_combo = "Kick Combo"
	L.kick_combo_desc = "{197251}\n{197250}" -- Knockdown Kick & Turn Kick
	L.kick_combo_icon = 197251

	L.custom_on_mobs_marker = "Adds marker"
	L.custom_on_mobs_marker_desc = "Mark the adds with {rt8}{rt7}{rt6}{rt5}, requires promoted or leader."
	L.custom_on_mobs_marker_icon = 8

	L.light_dropped = "%s dropped the Light."
	L.light_picked = "%s picked up the Light."

	L.warmup_text = "Cordana Felsong Active"
	L.warmup_trigger = "I have what I was after. But I stayed just so that I could put an end to you... once and for all!"
	L.warmup_trigger_tauri = "I already have the Sargerite Keystone. But I stayed just so that I could put an end to you... once and for all."
	L.warmup_trigger_2 = "And now you fools have fallen into my trap. Let's see how you fare in the dark."
	L.warmup_trigger_3 = "How utterly predictable! I knew that you would come."
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		"warmup",
		"custom_on_mobs_marker",
		197513, -- Detonating Moonglaive
		197333, -- Fel Glaive
		{206567, "FLASH"}, -- Stolen Light
		{197422, "FLASH"}, -- Creeping Doom
		197796, -- Avatar of Vengeance
		"kick_combo",
		{204481, "SAY"}, -- Elune's Light
		192750, -- Veiled in Shadow
		213583, 213576 -- Deepening Shadows
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("CHAT_MSG_MONSTER_SAY", "Warmup")
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	self:Log("SPELL_CAST_SUCCESS", "ElunesLight", 204481)
	self:Log("SPELL_CAST_SUCCESS", "FelGlaive", 197333)
	self:Log("SPELL_CAST_SUCCESS", "DetonatingMoonglaive", 197513)
	self:Log("SPELL_AURA_APPLIED", "StolenLight", 206387, 206567) -- Tauri: only 206387 (Steal Light, on the player)
	self:Log("SPELL_AURA_REMOVED", "StolenLightRemoved", 206567)
	self:Log("SPELL_CAST_START", "CreepingDoom", 197422, 213685)
	self:Log("SPELL_AURA_REMOVED", "CreepingDoomRemoved", 197422)
	self:Log("SPELL_CAST_START", "KnockdownKick", 197251, 214989) -- Tauri: 214989, used for kick_combo
	self:Death("AvatarDeath", 100351)
	self:RegisterUnitEvent("UNIT_HEALTH_FREQUENT", nil, "boss1")
	self:RegisterEvent("LEARNED_SPELL_IN_TAB")
	
	self:Death("MobsDeath", 109077, 104293) -- 100351 is in AvatarDeath
	self:RegisterTargetEvents("MobsMark")
	wipe(MobsMarked)
end

function mod:OnEngage()
	timers:Reset()
	pausedTimers = nil
	lightStolen = nil
	glaiveCount = 0
	timers:Start(197513, 6.9) -- Detonating Moonglaive, Tauri: 6.9
	timers:Start("kick_combo", 7.9, L.kick_combo) -- Tauri: 7.9
	timers:Start(213583, 10.9) -- Deepening Shadows, Tauri: 11.0
	warnedForStealLight = nil
	warnedForCreepingDoom = nil
	MobsMarked = {}
	MobsMarks = { [8] = true, [7] = true, [6] = true, [5] = true }
	-- not in OnBossEnable: BigWigs engages the module on this event
	self:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:MobsMark(event, unit, guid)
	if self:GetOption("custom_on_mobs_marker") and (self:MobId(guid) == 109077 or self:MobId(guid) == 100351 or self:MobId(guid) == 104293) and not MobsMarked[guid] then
		local icon = next(MobsMarks)
		if icon then
			SetRaidTarget(unit, icon)
			MobsMarks[icon] = nil
			MobsMarked[guid] = icon
		end
	end
end

function mod:MobsDeath(args)
	if MobsMarked[args.destGUID] then
		MobsMarks[MobsMarked[args.destGUID]] = true
	end
end

-- Tauri: all cooldowns stop while Cordana is gone (Steal Light) and during the first Creeping Doom,
-- then go on with the time they had left: within 0.3s for Kick Combo and Deepening Shadows both times.
local function pauseTimers()
	pausedTimers = pausedTimers or timers:Pause()
end

local function resumeTimers()
	if not pausedTimers then return end
	local left = pausedTimers
	pausedTimers = nil
	for key, t in next, left do
		timers:Start(key, math.max(t, 0.1), key == "kick_combo" and L.kick_combo or nil)
	end
end

function mod:DetonatingMoonglaive(args)
	glaiveCount = glaiveCount + 1
	self:Message(args.spellId, "Important", "Alert")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, glaiveCooldowns[glaiveCount] or 7.2) -- Tauri: 7.2 - 10.2, shortest one when the fight goes on longer than the log
end

function mod:StolenLight(args)
	self:TargetMessage(206567, args.destName, "Urgent", "Alarm", args.spellName)
	if self:Me(args.destGUID) then
		self:Flash(206567)
	end
end

function mod:INSTANCE_ENCOUNTER_ENGAGE_UNIT()
	-- a boss unit can still return the GUID of a mob that is gone
	local avatar, cordana = self:GetBossId(104293), self:GetBossId(95888)
	if avatar and UnitExists(avatar) then -- Avatar of Shadow
		lightStolen = true
		pauseTimers()
	elseif lightStolen and cordana and UnitExists(cordana) then -- she is back, 4.5s after the Avatar's death
		lightStolen = nil
		resumeTimers()
	end
end

function mod:LEARNED_SPELL_IN_TAB(_, _, _, _, spellGUID, spellId)
	if IsSpellKnown(204481) then
		self:Message(204481, "Positive", "Long", L.light_picked:format(self:ColorName(self:UnitName("player"))))
		self:Say(204481)
	end
end

function mod:Warmup(event, msg)
	if msg == L.warmup_trigger then
		self:Bar("warmup", 17.87, L.warmup_text, "achievement_dungeon_vaultofthewardens")
	elseif msg == L.warmup_trigger_tauri then -- the first line has another text on Tauri
		self:Bar("warmup", 18.5, L.warmup_text, "achievement_dungeon_vaultofthewardens") -- Tauri: 18.8
	elseif msg == L.warmup_trigger_2 then
		self:UnregisterEvent(event)
		self:Bar("warmup", 6, L.warmup_text, "achievement_dungeon_vaultofthewardens")
	elseif msg == L.warmup_trigger_3 then
		self:Bar("warmup", 26, L.warmup_text, "achievement_dungeon_vaultofthewardens")
	end
end

do
	local prev, prevGUID = 0, nil
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, unit, spellName, _, castGUID, spellId)
		if unit == "boss1" then
			if spellId == 204984 then -- Avatar of Vengeance, Tauri: no 197796
				self:Message(197796, "Urgent", "Long")
				timers:CastStart(197796)
				timers:Start(197796, 43.8) -- Tauri: 43.8, 44.8, 44.6
			elseif spellId == 213583 or spellId == 197578 or spellId == 226312 or spellId == 213576 then -- Deepening Shadows
				local t = GetTime()
				if t-prev > 2 then
					prev = t
					self:Message(213583, "Attention", "Alarm")
					timers:CastStart(213583)
					timers:Start(213583, 31) -- Tauri: 31.0 - 31.1
				end
			end
		elseif spellId == 228210 and castGUID ~= prevGUID then -- Elune's Light picked up
			prevGUID = castGUID
			self:Message(204481, "Positive", "Long", L.light_picked:format(self:ColorName(self:UnitName(unit))))
		end
	end
end

function mod:ElunesLight(args)
	self:Message(args.spellId, "Neutral", "Long", L.light_dropped:format(self:ColorName(args.sourceName)))
end

function mod:FelGlaive(args)
	self:Message(args.spellId, "Important", "Alert")
end

function mod:StolenLightRemoved(args)
	self:Message(args.spellId, "Neutral", "Info", CL.removed:format(args.spellName))
end

function mod:CreepingDoom(args)
	self:Message(197422, "Important", "Info", CL.incoming:format(args.spellName))
	self:Flash(197422)
	if args.spellId == 197422 then -- the first one, at low health
		pauseTimers()
		self:Bar(197422, 35, CL.cast:format(args.spellName)) -- Tauri: 35.2
	else
		timers:CastStart(197422)
		timers:Start(197422, 60) -- Tauri: 60.0, 60.0
	end
end

function mod:CreepingDoomRemoved(args)
	self:Message(args.spellId, "Neutral", "Info", CL.over:format(args.spellName))
	resumeTimers()
	timers:Start(197422, 19.9) -- Tauri: 19.9
end

function mod:KnockdownKick(args)
	self:Message("kick_combo", "Attention", self:Tank() and "Warning", L.kick_combo, L.kick_combo_icon)
	timers:CastStart("kick_combo")
	timers:Start("kick_combo", 20, L.kick_combo) -- Tauri: 20.0 - 20.1
end

function mod:AvatarDeath(args)
	self:MobsDeath(args)
	self:Message(197796, "Positive", "Long", CL.removed:format(self:SpellName(205004))) -- Vengeance removed
end

function mod:UNIT_HEALTH_FREQUENT(event, unit)
	if lightStolen or self:MobId(UnitGUID(unit)) ~= 95888 then return end -- boss1 is the Avatar of Shadow during Steal Light
	local hp = UnitHealth(unit) / UnitHealthMax(unit) * 100
	if hp < 80 and not warnedForStealLight then
		warnedForStealLight = true
		self:Message(206567, "Attention", nil, CL.soon:format(self:SpellName(206387))) -- Steal Light soon
	elseif hp < 45 and not warnedForCreepingDoom then
		warnedForCreepingDoom = true
		self:Message(197422, "Important", nil, CL.soon:format(self:SpellName(197422))) -- Creeping Doom soon
		self:UnregisterUnitEvent(event, unit)
	end
end
