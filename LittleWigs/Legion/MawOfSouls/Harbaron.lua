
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
-- On a tie the one listed first goes first.
local timers = ns.NewCastQueue(mod, {
	{194668, cast = 0.9}, -- Nether Rip, Tauri: next cast 0.8-1.0 after its start
	-- Fragment, Tauri: 3.1 cast + 3s channel. Nether Rip can be cast during the channel, Cosmic
	-- Scythe only 8.2-8.4 after its start, Summon Shackled Servitor is skipped (see below)
	{194325, cast = 3.1, delays = {[194216] = 8.2}},
	-- Summon Shackled Servitor, Tauri: Nether Rip 1.6 after its start, but Cosmic Scythe only
	-- 4.6-4.9 after it (and Fragment after that Scythe, see UNIT_SPELLCAST_START)
	{194231, cast = 1.5, delays = {[194216] = 4.6}},
	{194216, cast = 2.4}, -- Cosmic Scythe, Tauri: next cast 2.4-2.5 after its start
})

-- Tauri: a Servitor that comes due during Fragment (cast + channel) or during the Nether Rip
-- cast is not delayed but lost, the next one comes a full cooldown later
local SERVITOR_COOLDOWN = 19 -- Tauri: 19.0-19.1
local FRAGMENT_CAST, FRAGMENT_END = 3.1, 6.2
local RIP_CAST = 0.9
local servitorDue = 0 -- when the cooldown of Summon Shackled Servitor is over

-- If the Servitor comes due during a Fragment that starts in `fragmentIn` seconds: move
-- servitorDue to the cast after the lost one and return true
local function skipServitor(fragmentIn)
	local intoFragment = servitorDue - GetTime() - fragmentIn
	if intoFragment < 0 or intoFragment > FRAGMENT_END then return end
	if intoFragment < FRAGMENT_CAST then
		-- Tauri: 21.0-21.2 after the Fragment start when it was lost during the cast
		servitorDue = GetTime() + fragmentIn + 21
	else
		servitorDue = servitorDue + SERVITOR_COOLDOWN -- Tauri: 19.0 after the lost one
	end
	return true
end

-- Start the Servitor bar for servitorDue, past the Fragment it would be lost to
local function servitorBar()
	local fragment = timers:TimeLeft(194325)
	if fragment and servitorDue - GetTime() - fragment >= 1 then -- closer than that either can come first
		skipServitor(fragment)
	end
	timers:Start(194231, servitorDue - GetTime())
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
	servitorDue = GetTime() + 7
	timers:Start(194216, 5.6) -- Cosmic Scythe, Tauri: 5.7, or 11.7 when the Servitor came first
	timers:Start(194231, 7) -- Summon Shackled Servitor, Tauri: 7.0, or 8.1 after a Cosmic Scythe
	timers:Start(194325, 21) -- Fragment, Tauri: 21.1, or 22.7 after a Cosmic Scythe
	if not self:Normal() then
		timers:Start(194668, 15) -- Nether Rip, Tauri: 15.0, or 16.6 after a Cosmic Scythe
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
			self:Message(spellId, "Urgent", "Alert")
		elseif spellId == 194231 then -- Summon Shackled Servitor
			prevCast = castGUID
			timers:CastStart(spellId)
			servitorDue = GetTime() + SERVITOR_COOLDOWN
			local fragment = timers:TimeLeft(194325)
			if fragment and fragment < 4.8 then
				-- Tauri: a Fragment that comes due during the Servitor cast waits for the Cosmic Scythe
				-- after it, 7.4-8.0 in total. Not in the queue's `delays`: their cooldowns often end
				-- together, and the bar must not be pushed back before we know which one came first
				timers:Start(194325, 4.8)
			end
			servitorBar()
			self:Message(spellId, "Attention", "Info", CL.incoming:format(self:SpellName(spellId)))
		elseif spellId == 194668 then -- Nether Rip
			prevCast = castGUID
			timers:CastStart(spellId)
			timers:Start(spellId, 15.9) -- Tauri: 15.9-16.1
			local servitorIn = servitorDue - GetTime()
			if servitorIn > -0.5 and servitorIn < RIP_CAST then -- Tauri: due 0.5 after the Rip start was lost
				servitorDue = servitorDue + SERVITOR_COOLDOWN
				servitorBar()
			end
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
			self:TargetMessage(194325, name, "Personal", "Warning")
			self:Say(194325)
			self:SayCountdown(194325, 3, 7, 2)
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(194325, name, "Personal", "None")
		end
	end
	function mod:Fragment(args)
		self:GetUnitTarget(printTarget, 0.4, args.sourceGUID)
		if skipServitor(0) then
			timers:Start(194231, servitorDue - GetTime())
		end
		timers:CastStart(args.spellId)
		timers:Start(args.spellId, 30) -- Tauri: 30.0-30.1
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
