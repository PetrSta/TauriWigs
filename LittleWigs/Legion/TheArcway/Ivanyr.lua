
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Ivanyr", 1516, 1497)
if not mod then return end
mod:RegisterEnableMob(98203)
mod.engageId = 1827

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Ivanyr chains Arcane Blasts, and an ability that comes due waits for the
-- current blast to end (up to 2s), except Overcharge Mana, which cuts it short and
-- comes every 40.0s. Interrupting Overcharge Mana locks him out for about 3s.
-- Nether Link comes 5s after the end of the Volatile Magic cast. That cast gets
-- faster with each Overcharge (2.1s -> 0.9s), so it's 6.1-8.4s from start to start.
-- A Nether Link that comes due during the lockout is lost, but its cooldown still
-- starts: only the hidden 196789 trigger, which comes with every Nether Link, is seen.
local OVERCHARGE_BLOCK = 3.4
local timers = ns.NewCastQueue(mod, {
	{196392, cast = OVERCHARGE_BLOCK, unblocked = true}, -- Overcharge Mana
	{196562, cast = 2, delays = {[196805] = 6.3}}, -- Volatile Magic
	{196805, cast = 2}, -- Nether Link
})

-- Start a Volatile Magic / Nether Link bar, after the Overcharge Mana it comes due with.
-- The queue doesn't push a cast due less than 1s from another predicted cast (the order
-- can't be told), but here Overcharge Mana goes first: the other one still has to wait
-- for an Arcane Blast to end. Without this the bar runs out 3-4s before the cast.
local function startTimer(key, length)
	local overcharge = timers:TimeLeft(196392)
	if overcharge and math.abs(length - overcharge) < 1 then
		length = overcharge + OVERCHARGE_BLOCK
	end
	timers:Start(key, length)
end

local NetherLinkCount = 1
local NetherLinkIconCount = 0
--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.interrupted = "%s interrupted %s (%.1fs left)!"
	L.nether_link_ground = "{196805} (ground damage)"
	L.nether_link_ground_desc = "Countdown from the end of the Nether Link cast until the links leave a damage zone on the ground (5 sec)."
	L.nether_link_ground_icon = 196805
end
--------------------------------------------------------------------------------
-- Initialization
--
local NetherLinkMarker = mod:AddMarkerOption(true, "player", 1, 196805, 1, 2, 3, 4, 5, 6) --Nether Link
function mod:GetOptions()
	return {
		{196805, "SAY"}, -- Nether Link
		NetherLinkMarker,
		"nether_link_ground", -- Nether Link: the damage zone on the ground
		{196562, "PROXIMITY", "SAY"}, -- Volatile Magic
		196392, -- Overcharge Mana
	}
end

function mod:OnBossEnable()
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1") -- Nether Link trigger (196789)
	self:Log("SPELL_CAST_START", "NetherLinkStart", 196804)
	self:Log("SPELL_CAST_SUCCESS", "NetherLinkSuccess", 196804)
	self:Log("SPELL_AURA_APPLIED", "NetherLink", 196805) -- not in the combat log on Tauri
	self:Log("SPELL_AURA_REMOVED", "NetherLinkRemoved", 196805)
	self:Log("SPELL_CAST_START", "VolatileMagicStart", 196562)
	self:Log("SPELL_AURA_APPLIED", "VolatileMagicApplied", 196562)
	self:Log("SPELL_AURA_REMOVED", "VolatileMagicRemoved", 196562)
	self:Log("SPELL_CAST_SUCCESS", "OverchargeMana", 196392)
	--self:Log("SPELL_INTERRUPT", "Interrupt", "*")
end

function mod:OnEngage()
	NetherLinkCount = 1
	NetherLinkIconCount = 0
	timers:Reset()
	timers:Start(196392, 31.5) -- Overcharge Mana
	timers:Start(196562, 7) -- Volatile Magic
	timers:Start(196805, 15.5) -- Nether Link
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 196789 then -- Nether Link, also when the cast itself is lost
		timers:CastStart(196805)
		startTimer(196805, 32)
	end
end

function mod:NetherLinkStart(args)
	self:Message(196805, "Attention", "Info", CL.casting:format(args.spellName))
end

function mod:NetherLinkSuccess(args)
	self:Bar("nether_link_ground", 5, ("<%s>"):format(args.spellName), L.nether_link_ground_icon) -- until the links leave the damage zone on the ground
end

do
	local list = mod:NewTargetList()
	function mod:NetherLink(args)
		list[#list+1] = args.destName
		if #list == 1 then
			self:ScheduleTimer("TargetMessage", 0.1, args.spellId, list, "Attention", "Info")
		end
		if self:GetOption(NetherLinkMarker) then
			local icon = (NetherLinkIconCount % 6) + 1
			SetRaidTarget(args.destName, icon)
			NetherLinkIconCount = NetherLinkIconCount + 1
		end
		if self:Me(args.destGUID) then
			local _, _, duration = self:UnitDebuff("player", args.spellId)
			self:SayCountdown(args.spellId, duration, 4, 3)
		end
	end
	function mod:NetherLinkRemoved(args)
		if self:GetOption(NetherLinkMarker) then
			SetRaidTarget(args.destName, 0)
		end
	end
end

function mod:VolatileMagicStart(args)
	timers:CastStart(args.spellId)
	startTimer(args.spellId, 32)
end

do
	local targets, isOnMe = {}
	local function printTarget(self, spellId)
		if isOnMe then
			self:OpenProximity(spellId, 8)
		else
			self:OpenProximity(spellId, 8, targets)
		end
		self:TargetMessage(spellId, self:ColorName(targets), "Urgent", "Alarm", nil, nil, true)
		wipe(targets)
		isOnMe = nil
	end

	function mod:VolatileMagicApplied(args)
		targets[#targets+1] = args.destName
		if #targets == 1 then
			self:ScheduleTimer(printTarget, 0.1, self, args.spellId)
			self:Bar(args.spellId, 4, ("<%s>"):format(args.spellName))
		end
		if self:Me(args.destGUID) then
			local _, _, duration = self:UnitDebuff("player", args.spellId)
			self:SayCountdown(args.spellId, duration, 2, 3)
			self:TargetBar(args.spellId, 4, args.destName)
			isOnMe = true
		end
	end

	function mod:VolatileMagicRemoved(args)
		self:CloseProximity(args.spellId)
		if self:Me(args.destGUID) then
			self:CancelSayCountdown(args.spellId)
		end
	end
end

do
	local prev = 0
	function mod:Interrupt(args)
		if args.extraSpellId == 196392 then
			self:CDBar(196392, 38)
			self:CastBar(196392, 78)
		end
	end
end

function mod:OverchargeMana(args)
	self:Message(args.spellId, "Important", "Long", CL.casting:format(args.spellName))
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 40)
end
