
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Naraxas", 1458, 1673)
if not mod then return end
mod:RegisterEnableMob(91005)
mod.engageId = 1792

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		199775, -- Frenzy
		{199178, "ICON", "SAY"}, -- Spiked Tongue
		205549, -- Rancid Maw
		210150, -- Toxic Retch
		-12527, -- Wormspeaker Devout
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_SUCCESS", "Frenzy", 199775)
	self:Log("SPELL_CAST_START", "SpikedTongue", 199176)
	self:Log("SPELL_AURA_APPLIED", "SpikedTongueApplied", 199178)
	self:Log("SPELL_AURA_REMOVED", "SpikedTongueRemoved", 199178)
	self:Log("SPELL_CAST_START", "RancidMaw", 205549)
	self:Log("SPELL_CAST_START", "ToxicRetchStart", 210150)
	self:Log("SPELL_CAST_SUCCESS", "ToxicRetch", 210150)
	self:Log("SPELL_CAST_SUCCESS", "Devouring", 199705, 199629) -- Spiked Tongue reached its target (5s channel) / Devour Fanatic (2s channel)

	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
end

-- Rancid Maw and Toxic Retch can't be cast while Naraxas is busy (Spiked Tongue, Devouring, each other's cast).
-- Keep their natural due times and push the bars back at runtime to when he is free again.
local mawDue, retchDue = 0, 0

local function setBar(self, key, left)
	if left > 0.5 and math.abs(self:BarTimeLeft(key) - left) > 0.5 then
		self:CDBar(key, left)
	end
end

local function retime(self, freeAt)
	local now = GetTime()
	local maw = mawDue > freeAt and mawDue or freeAt
	local retch = retchDue > freeAt and retchDue or freeAt
	if maw <= retch then -- Rancid Maw goes first (also when both are overdue)
		if retch < maw + 2.5 then retch = maw + 2.5 end -- 2.5s Rancid Maw cast
	elseif maw < retch + 2 then
		maw = retch + 2 -- 2s Toxic Retch cast
	end
	setBar(self, 205549, maw - now)
	setBar(self, 210150, retch - now)
end

local function delayTongue(self, castTime)
	local left = self:BarTimeLeft(199178)
	if left > 0 and left < castTime then
		self:CDBar(199178, castTime) -- Spiked Tongue waits for the current cast
	end
end

function mod:OnEngage()
	mawDue = GetTime() + 8
	retchDue = GetTime() + 13
	self:CDBar(199178, 50) -- Spiked Tongue
	self:CDBar(205549, 8) -- Rancid Maw
	self:CDBar(210150, 13) -- Toxic Retch
	self:CDBar(-12527, 9, -12527, 209906) -- Wormspeaker Devout: spell_shadow_ritualofsacrifice / Fanatic's Sacrifice / icon 136189
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:Frenzy(args)
	self:Message(args.spellId, "Attention", "Long", CL.percent:format(20, args.spellName))
end

do
	local function printTarget(self, name, guid)
		self:PrimaryIcon(199178, name)
		if self:Me(guid) then
			self:TargetMessage(199178, name, "Personal", "Bike horn")
			self:Say(199178)
		else
			self:TargetMessage(199178, name, "Personal", "none")
		end
	end
	function mod:SpikedTongue(args)
		self:CDBar(199178, 6, CL.cast:format(args.spellName))
		-- Naraxas is busy for 6s cast + 10s channel, Rancid Maw ~1s after it ends (17.4, 17.5, 17.6), Toxic Retch right after Maw (19.9, 20.1, 20.1)
		retime(self, GetTime() + 17)
		self:CDBar(199178, 56)
		self:GetUnitTarget(printTarget, 0.4, args.sourceGUID)
		for unit in self:IterateGroup() do
			if self:Tank(unit) then
				self:PrimaryIcon(199178, unit)
				break
			end
		end
	end
end

function mod:SpikedTongueApplied(args)
	if self:MobId(args.destGUID) ~= 91005 then -- Naraxas
		self:TargetMessage(args.spellId, args.destName, "Positive", "Alarm", nil, nil, true)
		self:TargetBar(args.spellId, 10, args.destName)
		self:PrimaryIcon(args.spellId, args.destName)
		if self:Me(args.destGUID) then
			self:SayCountdown(199178, 10, 8, 5)
		end
	end
end

function mod:SpikedTongueRemoved(args)
	if self:MobId(args.destGUID) ~= 91005 then -- Naraxas
		self:Message(args.spellId, "Positive", nil, CL.over:format(args.spellName))
		self:StopBar(args.spellName, args.destName)
		self:PrimaryIcon(args.spellId)
		if self:Me(args.destGUID) then
			self:CancelSayCountdown(199178)
		end
	else -- channel ended (normally ~16.4s after the cast start, earlier if the tongue reached its target)
		retime(self, GetTime() + 1)
	end
end

function mod:Devouring(args)
	retime(self, GetTime() + (args.spellId == 199705 and 5 or 2))
end

function mod:RancidMaw(args)
	self:Message(args.spellId, "Important", "Alert", CL.incoming:format(args.spellName))
	mawDue = GetTime() + 18 -- Tauri, start to start: 18.1, 18.0, 18.0 when not delayed
	self:CDBar(args.spellId, 18)
	retime(self, GetTime() + 2.5)
	delayTongue(self, 2.5)
end

function mod:ToxicRetchStart(args)
	self:Message(args.spellId, "Urgent", "Alert", CL.casting:format(args.spellName))
	retchDue = GetTime() + 14 -- 2s cast + 12, corrected on success
	retime(self, GetTime() + 2)
	delayTongue(self, 2)
end

function mod:ToxicRetch(args)
	retchDue = GetTime() + 12 -- Tauri, success to next start: 12.0, 12.0, 12.0, 12.0, 12.0
	retime(self, GetTime())
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 199817 then -- Call Minions
		self:ScheduleTimer("Message", 4, -12527, "Attention", "Info", CL.incoming:format(self:SpellName(-12527)), 209906)
		self:ScheduleTimer("Bar", 4, -12527, 65, -12527, 209906) -- spell_shadow_ritualofsacrifice / Fanatic's Sacrifice / icon 136189
	end
end

