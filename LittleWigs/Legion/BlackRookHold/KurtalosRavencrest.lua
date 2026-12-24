--------------------------------------------------------------------------------
-- Module Declaration
--

--TO DO List
--Timers work fine couldnt test Say mechanic stinging swarm due to rng targetting.
local mod, CL = BigWigs:NewBoss("Kurtalos Ravencrest", 1501, 1672)
if not mod then return end
mod:RegisterEnableMob(98965,98970)

--------------------------------------------------------------------------------
-- Locals
--

local shadowBoltCount = 1
local unerringShearCount = 1
local mobCollector = {}
local nextGuiseTime = 0

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.phase_2_trigger = "Enough! I tire of this."
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		"stages",
		{198635, "TANK"}, -- Unerring Sheer
		198820, -- Dark Blast
		{198641, "SAY", "ICON"}, -- Whirling Blade
		{201733, "SAY", "ICON"}, -- Stinging Swarm
		199193, -- Dreadlords Guise
		{202019, "FLASH"}, -- Shadow Bolt Volley
		199143, -- Cloud of Hypnosis
	}, {
		[198635] = -12502, -- Stage One: Lord of the Keep
		[201733] = -12509, -- Stage Two: Vengeance of the Ancients
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_SUCCESS", "UnerringSheer", 198635)
	self:Log("SPELL_CAST_START", "DarkBlast", 198820)
	self:Log("SPELL_CAST_START", "WhirlingBlade", 198641)
	self:Log("SPELL_CAST_SUCCESS", "WhirlingBladeEnd", 198641)
	self:Log("SPELL_CAST_START", "ShadowBoltValley", 202019) -- First one only
	self:Log("SPELL_CAST_START", "StingingSwarm", 201733)
	self:Log("SPELL_CAST_START", "CloudOfHypnosis", 199143)
	self:Log("SPELL_CAST_START", "DreadlordsGuise", 199193)
	self:Log("SPELL_AURA_REMOVED", "DreadlordsGuiseRemoved", 199193)
	self:Log("SPELL_AURA_APPLIED", "StingingSwarmApplied", 201733)
	self:Log("SPELL_CAST_SUCCESS", "StingingSwarmEnd", 201733)
	self:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", "CheckBossStatus")
	self:RegisterUnitEvent("UNIT_SPELLCAST_STOP", nil, "boss1")
	self:RegisterEvent("CHAT_MSG_MONSTER_SAY")
	self:Death("KurtalosDeath", 98965)
	self:Death("Win", 98970)
	self:RegisterTargetEvents("CheckTargets")
	self:RegisterEvent("UNIT_HEALTH_FREQUENT", "CheckTargets")
end

function mod:OnEngage()
	shadowBoltCount = 1
	unerringShearCount = 1
	nextGuiseTime = 0
	self:CDBar(198635, 5.5, CL.count:format(self:SpellName(198635), unerringShearCount)) -- Tauri: 5.5, 5.6, 5.6
	self:CDBar(198641, 12.9) -- Whirling Blade, Tauri: 13.0, 13.0, 13.0
	self:CDBar(198820, 10) -- Dark Blast, Tauri: 10.6, 10.1, 10.6
end

--------------------------------------------------------------------------------
-- Helpers
--

local function shouldStartAbilityBar(duration)
	if nextGuiseTime > 0 and (GetTime() + duration) >= nextGuiseTime then
		return false
	end
	return true
end

function mod:TrimBarsBeforeGuise()
	if nextGuiseTime <= 0 then return end
	local now = GetTime()
	local spells = {202019, 199143, 201733}
	for _, spellId in ipairs(spells) do
		local remaining = self:BarTimeLeft(spellId)
		if remaining and remaining > 0 and (now + remaining) >= nextGuiseTime then
			self:StopBar(spellId)
		end
	end
end

--------------------------------------------------------------------------------
-- Event Handlers
--

do
	function mod:CheckTargets(event, unit, guid, name)
		local guid = UnitGUID(unit)
		local n = self:UnitName(unit)
		local hp = UnitHealth(unit) / UnitHealthMax(unit) * 100
		if self:MobId(guid) == 98965 and UnitAffectingCombat(unit) and not mobCollector[guid] and hp < 21 then
			mobCollector[guid] = true
			self:StopBar(CL.count:format(self:SpellName(198635), unerringShearCount)) -- Unerring Shear
			self:StopBar(198641) -- Whirling Blade
			self:StopBar(198820) -- Dark Blast
			self:UnregisterEvent("CheckTargets")
			self:UnregisterEvent("CHAT_MSG_MONSTER_SAY")
		end
	end
end

function mod:CHAT_MSG_MONSTER_SAY(event, msg)
	if msg == L.phase_2_trigger then
		self:UnregisterEvent(event)
		self:UnregisterEvent("CheckTargets")
		self:UnregisterEvent("CHAT_MSG_MONSTER_SAY")
		self:StopBar(CL.count:format(self:SpellName(198635), unerringShearCount)) -- Unerring Shear
		self:StopBar(198641) -- Whirling Blade
		self:StopBar(198820) -- Dark Blast
	end
end

function mod:DarkBlast(args)
	if shadowBoltCount == 1 then
		self:Bar(args.spellId, 14.4) -- Tauri: 15.2, 15.1, 15.2, 14.8, 15.3, 14.4, 15.7
	end
	self:Message(args.spellId, "Attention", "Warning", CL.incoming:format(args.spellName))
end

function mod:UnerringSheer(args)
	self:StopBar(CL.count:format(args.spellName, unerringShearCount))
	self:Message(args.spellId, "Urgent", "Alert", CL.count:format(args.spellName, unerringShearCount))
	unerringShearCount = unerringShearCount + 1
	self:CDBar(args.spellId, 12, CL.count:format(args.spellName, unerringShearCount))
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		self:PrimaryIcon(198641, name)
		local t = GetTime()
		if self:Me(guid) then
			self:Say(198641)
			prev = t
			self:TargetMessage(198641, name, "Personal", "Alarm")
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(198641, name, "Attention", "Info")
		end
	end
	function mod:WhirlingBlade(args)
		self:CDBar(198641, 22.9) -- Whirling Blade, Tauri: 23.0, 22.9, 23.0, 23.0
		self:GetUnitTarget(printTarget, 0.3, args.sourceGUID)
	end
end

function mod:WhirlingBladeEnd(args)
	self:PrimaryIcon(198641, nil)
end

function mod:ShadowBoltValley(args)
	if shadowBoltCount == 1 then
		self:Flash(202019)
		self:Message(args.spellId, "Important", "Warning", CL.incoming:format(args.spellName))
	else
		self:Message(args.spellId, "Attention", "Info", CL.incoming:format(args.spellName))
	end
	if shouldStartAbilityBar(8.5) then
		self:Bar(args.spellId, 8.5)
	end
	shadowBoltCount = shadowBoltCount + 1
end

function mod:DreadlordsGuise(args)
	nextGuiseTime = 0
	self:StopBar(201733) -- Stinging Swarm
	self:StopBar(198641) -- Whirling Blade
	self:StopBar(202019) -- Shadow Bolt Volley
	self:StopBar(199143) -- Cloud of Hypnosis
	self:StopBar(198820) -- Dark Blast
	if mod:Mythic() then
		-- Tauri, cast start to buff removed: 25.0, 25.3, 25.2, 25.0, 24.9 (19 on retail)
		self:CastBar(199193, 24.9)
		self:Bar(199193, 84) -- Tauri: 84.1
		nextGuiseTime = GetTime() + 84
		self:TrimBarsBeforeGuise()
		-- The abilities keep their bars through Guile, pushed back to after it: they come at fixed
		-- times after the Guile buff fades (corrected then in DreadlordsGuiseRemoved).
		-- Tauri, from Guile cast start: Volley 25.1, 25.4, 25.3, 25.1, 25.0; Cloud 28.2, 28.1; Swarm 35.9, 35.7
		self:Bar(202019, 25) -- Shadow Bolt Volley
		self:CDBar(199143, 28) -- Cloud of Hypnosis
		self:CDBar(201733, 35.5) -- Stinging Swarm
	else
		self:Bar(args.spellId, 27) -- longer than 23 on Norm/hc
	end
end

function mod:DreadlordsGuiseRemoved(args)
	if self:MobId(args.destGUID) ~= 98970 or not self:Mythic() then return end
	-- Bars started at Guile cast start, corrected here for how long Guile really lasted (24.9-25.3)
	-- Tauri, from Guile buff removed: Volley 0.1 (left as is); Cloud 3.1, 3.1, 3.1, 3.1; Swarm 10.7, 10.8, 10.7, 10.7
	self:CDBar(199143, 3) -- Cloud of Hypnosis
	self:CDBar(201733, 10.6) -- Stinging Swarm
end

function mod:CloudOfHypnosis(args)
	local duration = 28.7 -- Tauri (cast start): 28.8, 28.8
	if shouldStartAbilityBar(duration) then
		self:Bar(args.spellId, duration)
	end
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		self:SecondaryIcon(201733, name)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(201733, name, "Personal", "Alarm")
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(201733, name, "Attention", "Info")
		end
	end
	function mod:StingingSwarm(args)
		self:StopBar(198820) -- Dark Blast
		local duration = 17 -- Tauri: 17.1, 17.1, 17.2
		if shouldStartAbilityBar(duration) then
			self:CDBar(args.spellId, duration)
		end
		self:GetUnitTarget(printTarget, 0.3, args.sourceGUID)
	end
end

function mod:StingingSwarmEnd(args)
	self:SecondaryIcon(201733, nil)
end

function mod:UNIT_SPELLCAST_STOP(_, _, _, spellId, spellName)
	if spellName == 201733 then
		self:SecondaryIcon(201733, nil)
	end
end

function mod:StingingSwarmApplied(args)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
	end
	self:RegisterTargetEvents("MarkStingingSwarm")
end

function mod:MarkStingingSwarm(_, unit, guid)
	if self:MobId(guid) == 101008 then -- Stinging Swarm
		SetRaidTarget(unit, 8)
		self:UnregisterTargetEvents()
	end
end

function mod:KurtalosDeath()
	self:Message("stages", "Neutral", "Long", -12509, false)
	self:StopBar(198820) -- Dark Blast
	self:StopBar(198641) -- Whirling Blade
	self:StopBar(CL.count:format(self:SpellName(198635), unerringShearCount)) -- Unerring Shear
	-- Tauri, from Kur'talos death: Volley 17.7, 17.8, 17.7; Swarm 23.6, 23.6, 23.6; Cloud (cast start) 28.7, 28.5, 28.5; Guile 38.8, 38.8, 38.8
	self:Bar(199193, 38.7) -- Dreadlord's Guile
	nextGuiseTime = GetTime() + 38.7
	if shouldStartAbilityBar(17.7) then
		self:Bar(202019, 17.7) -- Shadow Bolt Volley
	end
	if shouldStartAbilityBar(23.5) then
		self:CDBar(201733, 23.5) -- Stinging Swarm
	end
	if shouldStartAbilityBar(28.4) then
		self:CDBar(199143, 28.4) -- Cloud of Hypnosis
	end
	self:TrimBarsBeforeGuise()
end