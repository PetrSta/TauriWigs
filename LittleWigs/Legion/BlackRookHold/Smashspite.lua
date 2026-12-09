--------------------------------------------------------------------------------
-- Module Declaration
--

-- Brutal Haymaker: cast at 100 energy; UNIT_POWER warnings verified on Tauri (casts at 102.4 / 95.5, 158.7)
-- Fel Vomit (cast by Fel Bats) CD shrinks over the fight in some pulls (see felVomitTimers), in others it stays at ~24.6
-- Fel Bats are not the boss, so Stomp/Haymaker/Gaze casts do not delay Fel Vomit (seen during a Stomp cast with no delay)
local mod, CL = BigWigs:NewBoss("Smashspite", 1501, 1664)
if not mod then return end
mod:RegisterEnableMob(98949)
mod.engageId = 1834

--------------------------------------------------------------------------------
-- Locals
--

local felVomitCount = 1
-- Tauri intervals: 14.6, 12.2, 11.7, 9.7, 9.2, 8.2, 7.8, 7.0, 8.8, 9.2, 8.3
-- and 13.6, 11.8, 10.4, 10.2, 9.5, 8.9, 8.3, 10.2, 8.9, 8.3, 8.2, 7.7, 7.2, 6.9, 6.8, 8.6
local felVomitTimers = {13.5, 11.5, 10.4, 9.7, 9.1, 8.2, 7.8}
-- Other pulls (solo run, 12.2026): first at 24.8, then a constant 24.6, 24.9, 24.5, 24.7, 24.7, 24.7, 24.8, 24.6, 24.8, 24.8, 21.1
-- Shrinking pulls: first at 20.0 / 20.7 and no interval over 14.6, so a gap over 22.5 means the constant pattern
local felVomitSlow = false
local prevFelVomit = 0
local mobCollector = {}
--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		198073, -- Earthshaking Stomp
		{198245, "TANK"}, -- Brutal Haymaker
		{198079, "SAY", "ICON"}, -- Hateful Gaze
		{198446, "SAY"}, -- Fel Vomit
		218810,
	}, {
		[218810] = "general",
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_AURA_APPLIED", "FelVomit", 198446) -- SPELL_CAST_SUCCESS has no destName
	self:Log("SPELL_CAST_START", "EarthshakingStomp", 198073)
	self:Log("SPELL_CAST_SUCCESS", "HatefulGaze", 198079)
	self:Log("SPELL_AURA_REMOVED", "HatefulGazeRemoved", 198079)
	self:Log("SPELL_AURA_APPLIED", "HatefulGazeApplied", 198079)
	self:Log("SPELL_CAST_START", "BrutalHaymaker", 198245)
	self:RegisterUnitEvent("UNIT_POWER", nil, "boss1")
	self:RegisterTargetEvents("CheckTargets")
	self:RegisterEvent("UNIT_HEALTH_FREQUENT", "CheckTargets")
end

function mod:OnEngage()
	self:UnregisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	felVomitCount = 1
	felVomitSlow = false
	prevFelVomit = GetTime()
	self:CDBar(198079, 5) -- Hateful Gaze, Tauri: 5.1, 5.1
	self:CDBar(198073, 12) -- Earthshaking Stomp, Tauri: 13.0, 13.1
	self:CDBar(198446, 20) -- Fel Vomit, Tauri: 20.0, 20.7
end

--------------------------------------------------------------------------------
-- Event Handlers
--

do
	local prev = 0
	function mod:CheckTargets(event, unit, guid)
		local guid = UnitGUID(unit)
		local t = GetTime()
		if self:MobId(guid) == 102781 and t-prev > 5 and not UnitAffectingCombat(unit) and not mobCollector[guid] then
			prev = t
			mobCollector[guid] = true
			self:Bar(218810, 6, self:SpellName(218810), 186164) 
		elseif self:MobId(guid) == 102781 and t-prev < 5 and not UnitAffectingCombat(unit) and not mobCollector[guid] then
			mobCollector[guid] = true
		end
	end
end

do
	local prev = 0
	function mod:UNIT_POWER(event, unit)
			local power = UnitPower(unit) / UnitPowerMax(unit) * 100
			local n = self:UnitName(unit)
			local t = GetTime()
			if power > 90 and power < 100 and t-prev > 0.5 and (self:Tank() or self:Healer()) then
				prev = t
				self:Message(198245, "Important", "Alarm", CL.other:format(n, CL.percent:format(power, CL.incoming:format(self:SpellName(198245)))))
			elseif power == 100 and t-prev > 0.5 and (self:Tank() or self:Healer()) then
				prev = t
				self:Message(198245, "Important", "Bam", CL.other:format(n, CL.percent:format(power, self:SpellName(198245))))
		end
	end
end

function mod:BrutalHaymaker(args)
	self:Message(args.spellId, "Positive", "Alarm", CL.incoming:format(args.spellName))
end

function mod:EarthshakingStomp(args)
	self:Message(args.spellId, "Urgent", "Info")
	self:Bar(args.spellId, 17) -- Tauri: 17.0-17.9
end

function mod:HatefulGaze(args)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
	end
	self:Bar(args.spellId, 25.4) -- Tauri: 25.5-26.5
	self:TargetMessage(args.spellId, args.destName, "Attention", "Warning", nil, nil, true)
end

function mod:HatefulGazeApplied(args)
	self:PrimaryIcon(args.spellId, args.destName)
	if self:Me(args.destGUID) then
		local _, _, duration = self:UnitDebuff("player", args.spellId)
		self:SayCountdown(args.spellId, duration, 8, 3)
	end
end

function mod:HatefulGazeRemoved(args)
	self:PrimaryIcon(args.spellId, nil)
	self:CancelSayCountdown(args.spellId)
end

function mod:FelVomit(args)
	local t = GetTime()
	if t - prevFelVomit > 22.5 then
		felVomitSlow = true
	end
	prevFelVomit = t
	if felVomitSlow then
		self:CDBar(args.spellId, 24) -- Tauri: 24.5-24.9 (once 21.1)
	else
		self:CDBar(args.spellId, felVomitTimers[felVomitCount] or 6.7) -- Tauri: later casts 6.8-10.2
	end
	felVomitCount = felVomitCount + 1
	self:TargetMessage(args.spellId, args.destName, "Important", "none", nil, nil, true)
	if self:Me(args.destGUID) then
		self:PlaySound(args.spellId, "alarm", nil, args.destName)
		self:Say(args.spellId)
	else
		self:PlaySound(args.spellId, "alert", nil, args.destName)
	end
end

