
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Harbaron", 1492, 1512)
if not mod then return end
mod:RegisterEnableMob(96754)
mod.engageId = 1823

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Harbaron can't start an ability while casting another one, the ability is
-- then cast right after the blocking cast ends, see LittleWigs/CastQueue.lua
-- Tauri: on a tie Nether Rip goes before Summon Shackled Servitor and Cosmic Scythe
local timers = ns.NewCastQueue(mod, {
	-- Fragment, Tauri: 3.1 cast + 3s channel, next cast 6.1-6.2 after its start,
	-- but Cosmic Scythe only 8.3-8.7 after it
	{194325, cast = 6.1, delays = {[194216] = 8.3}},
	{194668, cast = 1.3}, -- Nether Rip, Tauri: next cast 1.3-2.5 after its start
	-- Summon Shackled Servitor, Tauri: next cast 1.4-2.5 after its start, but Cosmic Scythe
	-- only 5.0 after it
	{194231, cast = 1.5, delays = {[194216] = 4.9}},
	{194216, cast = 2.4}, -- Cosmic Scythe, Tauri: next cast 2.4-2.5 after its start
})

-- Cooldowns that are not one fixed interval, by cast count (the cooldown started by
-- the nth cast); past the end of a table the last `loop` entries repeat.
-- Older Tauri logs, except where the 05.12 log differs (05.12 wins).
local cooldowns = {
	[194325] = {40, 41.2, 38.9, 37.7, 41.2, loop = 3}, -- Fragment
	[194231] = {38, 27.9, loop = 1}, -- Summon Shackled Servitor, older logs: 27.9 after the 1st too
}
local castCount = {}

local function cooldown(key)
	local count = (castCount[key] or 0) + 1
	castCount[key] = count
	local list = cooldowns[key]
	while count > #list do
		count = count - list.loop
	end
	return list[count]
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		194216, -- Cosmic Scythe
		194231, -- Summon Shackled Servitor
		194668, -- Nether Rip
		{194325, "SAY", "ICON"}, -- Fragment
	}
end

function mod:OnBossEnable()
	-- Tauri: Cosmic Scythe, Summon Shackled Servitor and Nether Rip have no SPELL_CAST_START
	self:RegisterUnitEvent("UNIT_SPELLCAST_START", nil, "boss1")
	self:Log("SPELL_CAST_START", "Fragment", 194325)
	self:Log("SPELL_AURA_REMOVED", "FragmentRemoved", 194327)

	self:Log("SPELL_PERIODIC_DAMAGE", "NetherRipDamage", 194235)
	self:Log("SPELL_PERIODIC_MISSED", "NetherRipDamage", 194235)
end

function mod:OnEngage()
	timers:Reset()
	wipe(castCount)
	timers:Start(194216, 5.6) -- Cosmic Scythe, Tauri: 5.7
	timers:Start(194231, 8) -- Summon Shackled Servitor, Tauri: 8.1
	timers:Start(194325, 21) -- Fragment, Tauri: 21.1
	if not self:Normal() then
		timers:Start(194668, 14.3) -- Nether Rip, Tauri: 16.6, after the 2nd Cosmic Scythe
	end
end

--------------------------------------------------------------------------------
-- Event Handlers
--

do
	local prevCast
	function mod:UNIT_SPELLCAST_START(_, _, _, _, castGUID, spellId)
		if castGUID == prevCast then return end
		if spellId == 194216 then -- Cosmic Scythe
			prevCast = castGUID
			timers:CastStart(spellId)
			timers:Start(spellId, 8.5) -- Tauri: 8.5-8.6
			self:Message(spellId, "Urgent", "Sonar")
		elseif spellId == 194231 then -- Summon Shackled Servitor
			prevCast = castGUID
			timers:CastStart(spellId)
			timers:Start(spellId, cooldown(spellId))
			self:Message(spellId, "Attention", "Info", CL.incoming:format(self:SpellName(spellId)))
		elseif spellId == 194668 then -- Nether Rip
			prevCast = castGUID
			timers:CastStart(spellId)
			timers:Start(spellId, 15.7) -- Tauri: 15.7-16.1
		end
	end
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		self:SecondaryIcon(194325, name)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(194325, name, "Personal", "Bam")
			self:Say(194325)
			self:SayCountdown(194325, 3, 7, 2)
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(194325, name, "Personal", "None")
		end
	end
	function mod:Fragment(args)
		self:GetUnitTarget(printTarget, 0.4, args.sourceGUID)
		timers:CastStart(args.spellId)
		timers:Start(args.spellId, cooldown(args.spellId))
	end
end

function mod:FragmentRemoved()
	self:SecondaryIcon(194325, nil)
end

do
	local prev = 0
	function mod:NetherRipDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Message(194668, "Personal", "Alarm", CL.underyou:format(args.spellName))
			end
		end
	end
end
