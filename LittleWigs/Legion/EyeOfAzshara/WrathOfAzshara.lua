
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Wrath of Azshara", 1456, 1492)
if not mod then return end
mod:RegisterEnableMob(96028)
mod.engageId = 1814

--------------------------------------------------------------------------------
-- Locals
--

local p2 = false

-- Tauri: an ability that comes due while another one is being cast starts right when that
-- cast ends (Crushing Depths after Arcane Bomb, Massive Deluge after Crushing Depths),
-- so all timers share a cast queue.
local timers = ns.NewCastQueue(mod, {
	{192706, cast = 2}, -- Arcane Bomb (cast takes 2.0-2.1s, a waiting Crushing Depths started 2.1s after the start)
	{197365, cast = 6.1}, -- Crushing Depths (cast takes 6.2s, no channel, a waiting Massive Deluge started 6.2s after the start)
	{192617, cast = 5.1}, -- Massive Deluge (cast takes 5.2s, nothing came due during it in the log)
	{192675, cast = 0}, -- Mystic Tornado (instant, never came due during a cast in the log: waiting for casts is assumed)
	{192985, cast = 6}, -- Cry of Wrath (6s cast, only blocks the others, the log ends during it)
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		{192706, "SAY", "ICON"}, -- Arcane Bomb
		192617, -- Massive Deluge
		192675, -- Mystic Tornado
		192985, -- Cry of Wrath
		{197365, "SAY", "ICON"}, -- Crushing Depths
	}, {
		[197365] = "heroic",
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("CHAT_MSG_RAID_BOSS_EMOTE")

	self:Log("SPELL_CAST_START", "MassiveDeluge", 192617)
	self:Log("SPELL_CAST_START", "CryOfWrath", 192985) -- Tauri: 6s cast, SUCCESS may never come (boss can die during it)
	self:Log("SPELL_CAST_START", "CrushingDepths", 197365) -- Heroic+
	self:Log("SPELL_CAST_SUCCESS", "CrushingDepthsEnd", 197365)
	self:Log("SPELL_AURA_APPLIED", "ArcaneBomb", 192706)
	self:Log("SPELL_AURA_REMOVED", "ArcaneBombRemoved", 192706)

	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
	self:RegisterUnitEvent("UNIT_SPELLCAST_STOP", nil, "boss1")
end

function mod:OnEngage()
	p2 = false
	timers:Reset()
	timers:Start(192706, self:Normal() and 23 or self:Mythic() and 30 or 26) -- Arcane Bomb, Tauri m pull:30.1
	timers:Start(192617, 12) -- Massive Deluge
	if not self:Normal() then
		timers:Start(197365, 20) -- Crushing Depths, Heroic+
	end
	timers:Start(192675, 8) -- Mystic Tornado
end

--------------------------------------------------------------------------------
-- Event Handlers
--

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if t-prev > 1.5 then
			prev = t
			self:TargetMessage(192706, name, "Attention", "Alarm")
		end
	end
	function mod:ArcaneBomb(args)
		self:PrimaryIcon(192706, args.destName)
		if self:Me(args.destGUID) then
			self:Say(args.spellId)
			self:TargetMessage(args.spellId, args.destName, "Personal", "Warning")
			local _, _, duration = self:UnitDebuff("player", args.spellId)
			self:SayCountdown(args.spellId, duration, 8, 5)
			self:TargetBar(args.spellId, duration, args.destName)
		end
	end
	function mod:ArcaneBombRemoved(args)
		self:PrimaryIcon(192706, nil)
		if self:Me(args.destGUID) then
			self:Message(args.spellId, "Positive", "Info", CL.removed:format(args.spellName))
			self:CancelSayCountdown(args.spellId)
			self:StopBar(args.spellId, args.destName)
		end
	end
end

function mod:CHAT_MSG_RAID_BOSS_EMOTE(_, msg, _, _, _, unit) -- Arcane Bomb
	if msg:find("192708", nil, true) then -- Fires with _START, target scanning doesn't work.
		self:TargetMessage(192706, unit, "Important", "Alarm")
		timers:CastStart(192706)
		timers:Start(192706, p2 and 23 or 30) -- p2 not seen on Tauri, Tauri m pull:30.1, 30.1, 30.0, 30.1, 30.0 / pull:23.1, 30.4, 23.1 / hc pull:39.7 / hc pull:26.7, 31.2, 23.1 / m pull:26.4, 30.4, 30.4, 36.5 XXX
	end
end

function mod:MassiveDeluge(args)
	self:Message(args.spellId, "Attention", self:Tank() and "Warning")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, self:Normal() and 51 or 55) -- Tauri m pull:12.0, 56.4 (waited for Crushing Depths), 55.1 / pull:12.1, 51.0 / hc pull:12.1, 55.9 / m pull:12.2, 59.1, 35.3 XXX
end

function mod:CryOfWrath(args)
	p2 = true
	timers:CastStart(args.spellId)
	self:Message(args.spellId, "Positive", "Long", CL.percent:format(10, args.spellName))
end

do
	local function printTarget(self, player, guid)
		if self:Me(guid) then
			self:Say(197365)
			self:SayCountdown(197365, 6, 6, 4)
		end
		self:SecondaryIcon(197365, player)
		self:TargetMessage(197365, player, "Important", "Alarm", nil, nil, true)
	end
	function mod:CrushingDepths(args) -- Heroic+
		self:GetBossTarget(printTarget, 0.4, args.sourceGUID)
		timers:CastStart(args.spellId)
		timers:Start(args.spellId, 40) -- Tauri m pull:20.1, 42.2 (waited for Arcane Bomb), 40.1, 40.1 / pull:20.8, 41.3 / m pull:20.3, 59.5, 36.5 XXX
	end
	function mod:CrushingDepthsEnd(args)
		self:SecondaryIcon(197365, nil)
	end
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 192680 then -- Mystic Tornado
		self:Message(192675, "Urgent", "Alert", CL.near:format(self:SpellName(192675)))
		timers:CastStart(192675)
		timers:Start(192675, p2 and 15 or 25) -- p2 not seen on Tauri, Tauri m pull:8.5, 25.0, 25.1, 25.0, 25.0, 25.0 / hc pull:8.5, 26.3, 15.8 / m pull:8.6, 25.1, 34.0, 18.2, 15.8, 20.7, 15.8
	end
end

function mod:UNIT_SPELLCAST_STOP(_, _, _, _, _, spellId)
	if spellId == 197365 then
		self:SecondaryIcon(197365, nil)
		self:CancelSayCountdown(197365)
	end
end