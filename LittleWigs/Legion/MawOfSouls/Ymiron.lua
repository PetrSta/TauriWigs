
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Ymiron", 1492, 1502)
if not mod then return end
mod:RegisterEnableMob(96756)
--mod.engageId = 1822

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Ymiron can't start an ability while casting another one, the ability is
-- then cast right after the blocking cast ends, see LittleWigs/CastQueue.lua
local timers = ns.NewCastQueue(mod, {
	{193566, cast = 2}, -- Arise, Fallen, Tauri: 2.1
	{193211, cast = 1.5}, -- Dark Slash, Tauri: 1.5-1.6
	{193977, cast = 4.5}, -- Winds of Northrend, Tauri: 2.5 cast + 2s Creature Special cooldown
	{193460, cast = 3.1}, -- Bane, Tauri: 3.1
	{193364, cast = 2.5}, -- Screams of the Dead, Tauri: 2.5
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		193977, -- Winds of Northrend
		193211, -- Dark Slash
		193364, -- Screams of the Dead
		193460, -- Bane
		193566, -- Arise, Fallen
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", "CheckBossStatus")
	self:Log("SPELL_CAST_START", "WindsOfNorthrend", 193977)
	self:Log("SPELL_CAST_START", "DarkSlash", 193211)
	self:Log("SPELL_CAST_START", "ScreamsOfTheDead", 193364)
	self:Log("SPELL_CAST_START", "Bane", 193460)
	self:Log("SPELL_CAST_START", "AriseFallen", 193566)
	self:Death("Win", 96756)
end

function mod:OnEngage()
	timers:Reset()
	timers:Start(193211, 4.2) -- Dark Slash, Tauri: 4.2
	timers:Start(193364, 8.9) -- Screams of the Dead, Tauri: 8.9
	timers:Start(193977, 14.9) -- Winds of Northrend, Tauri: 14.9
	timers:Start(193460, 20.9) -- Bane, Tauri: 21.0
	if not self:Normal() then
		timers:Start(193566, 38.1) -- Arise, Fallen, Tauri: 38.2
	end
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:WindsOfNorthrend(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 23.7) -- Tauri: 23.8-25.3, both casts were delayed by another cast
	self:Message(args.spellId, "Attention", "Alarm", CL.incoming:format(args.spellName))
end

function mod:DarkSlash(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 19.1) -- Tauri: 19.2 (more when delayed by another cast)
	self:Message(args.spellId, "Urgent", "Alert", CL.incoming:format(args.spellName))
end

function mod:ScreamsOfTheDead(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 23) -- Tauri: 23.0
	self:Message(args.spellId, "Important", "Long", CL.incoming:format(args.spellName))
end

function mod:Bane(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 49) -- Tauri: 49.6, delayed by Winds of Northrend
end

function mod:AriseFallen(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 61) -- not seen on Tauri yet (the boss died before)
	self:Message(args.spellId, "Attention", "Warning", CL.incoming:format(args.spellName))
end
