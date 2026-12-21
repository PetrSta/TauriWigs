
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("General Xakal", 1516, 1499)
if not mod then return end
mod:RegisterEnableMob(98206)
mod.engageId = 1828

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Fel Fissure and Shadow Slash come every 24.0s and Wicked Slam every 48.0s, but
-- the boss casts one at a time. The first Shadow Slash cooldown ended together with the
-- first Wicked Slam: the Slam went first and the Slash came 7.2s after the Slam started
-- (a 31.2s interval instead of 24). The queue moves the bars for that.
local timers = ns.NewCastQueue(mod, {
	{197810, cast = 2, delays = {[212030] = 7}}, -- Wicked Slam (2.1s cast), won the tie with Shadow Slash
	{197776, cast = 2}, -- Fel Fissure (2.0s cast)
	{212030, cast = 2}, -- Shadow Slash (2.1s cast)
})

local wickedSlamCount = 1
local felbatCount = 0
local lastBombardment = 0

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.dread_felbat = -12489
	L.dread_felbat_icon = "inv_felbatmount"
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		197776, -- Fel Fissure
		197810, -- Wicked Slam
		212030, -- Shadow Slash
		"dread_felbat", -- Dread Felbat / Bombardment
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "FelFissure", 197776)
	self:Log("SPELL_CAST_START", "ShadowSlash", 212030)
	self:Log("SPELL_CAST_START", "WickedSlam", 197810)
	self:Log("SPELL_CAST_SUCCESS", "Bombardment", 197788)
end

function mod:OnEngage()
	wickedSlamCount = 1
	felbatCount = 0
	lastBombardment = 0
	timers:Reset()
	timers:Start(197776, 6) -- Fel Fissure, Tauri: 6.0
	timers:Start(212030, 13) -- Shadow Slash, Tauri: 13.1
	timers:Start(197810, 36, CL.count:format(self:SpellName(197810), wickedSlamCount)) -- Wicked Slam, Tauri: 37.2
	self:CDBar("dread_felbat", 17, L.dread_felbat, L.dread_felbat_icon) -- Tauri: 17.4
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:FelFissure(args)
	self:Message(args.spellId, "Attention")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 24) -- Tauri: 23.9-24.1
end

function mod:ShadowSlash(args)
	self:Message(args.spellId, "Urgent", "Alarm")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 24) -- Tauri: 24.0-24.1 (31.2 once, after a Wicked Slam)
end

function mod:WickedSlam(args)
	self:Message(args.spellId, "Urgent", "Alert", CL.count:format(args.spellName, wickedSlamCount))
	self:StopBar(CL.count:format(args.spellName, wickedSlamCount)) -- the bar has another text than the next one
	wickedSlamCount = wickedSlamCount + 1
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 48, CL.count:format(args.spellName, wickedSlamCount)) -- Tauri: 48.0-48.1
end

-- Two Dread Felbats fly in together and cast Bombardment every 1s for 5s. Sets come
-- 31.1s after the first one, then every 24.0s.
function mod:Bombardment(args)
	local t = GetTime()
	if t - lastBombardment > 10 then
		felbatCount = felbatCount + 1
		self:Message("dread_felbat", "Neutral", "Info", L.dread_felbat, L.dread_felbat_icon)
		self:CDBar("dread_felbat", felbatCount == 1 and 31 or 24, L.dread_felbat, L.dread_felbat_icon) -- Tauri: 31.1, then 24.0-24.1
	end
	lastBombardment = t
end
