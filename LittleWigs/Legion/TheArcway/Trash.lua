
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("The Arcway Trash", 1516)
if not mod then return end
mod.displayName = CL.trash
mod:RegisterEnableMob(
	98426, -- Unstable Ooze
	98425, -- Unstable Amalgamation
	98756, -- Arcane Anomaly
	105915, -- Nightborne Reclaimer
	105921, -- Nightborne Spellsword
	106059, -- Warp Shade
	98759, -- Vicious Manafang
	105952, -- Withered Manawraith
	98770, -- Wrathguard Felblade
	105651, -- Dreadborne Seer
	105617 -- Eredar Chaosbringer
)

local mark = {
  ["{rt1}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t",
  ["{rt2}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_2:0|t",
  ["{rt3}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:0|t",
  ["{rt4}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_4:0|t",
  ["{rt5}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_5:0|t",
  ["{rt6}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_6:0|t",
  ["{rt7}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:0|t",
  ["{rt8}"] = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t"
}
--------------------------------------------------------------------------------
-- Locals
--

local list = mod:NewTargetList()
local mobCollector = {}

-- Tauri: first cast after the mob is pulled (first damage event)
local pullTimers = {
	[106059] = {{211115, 3.5}}, -- Warp Shade: Phase Breach or Parallel Dimension (4.0 after the pull, 1.9 after its first swing)
	[98759] = {{211543, 6}}, -- Vicious Manafang: Devour (6.3 after the pull, 5.4-7.9 after its first swing)
	[105651] = {{211771, 2.9}, {211775, 2.9}}, -- Dreadborne Seer: Prophecies of Doom or Eye of the Beast (3.0 after the pull)
	[98770] = {{211756, 12}}, -- Wrathguard Felblade: Searing Wound (13.0 after the pull, 9.9 after its first swing)
}

-- Tauri: {cooldown, longest time the cast can come after the bar ended}
local cooldowns = {
	[211115] = {7.8, 2}, -- Phase Breach: Warp Shade casts Phase Breach or Parallel Dimension every 8s (7.8-8.3)
	[211000] = {5.9, 2}, -- Nether Wound (6.0-6.1, right after an Arcane Barrier channel)
	[211543] = {30, 2}, -- Devour (30.0-30.2)
	[211771] = {5.9, 2}, -- Prophecies of Doom: next Prophecies or Eye 9s after Prophecies, 6s after Eye (8.9-9.2, 5.9-6.1)
	[211775] = {5.9, 2}, -- Eye of the Beast: same cast cycle as Prophecies of Doom
	[211756] = {5.9, 1.5}, -- Searing Wound (Felstep every 6.0-6.1, after a Fel Strike in progress)
}

local mobBars = {} -- [GUID] = {[key] = {text, due, count, missed, timer, cast}}, exists from the pull until we leave combat
local deadMobs = {} -- [GUID] = true: their DoTs keep ticking after we leave combat, that is no new pull (GUIDs are unique)
--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.unstable = "Unstable Ooze"
	L.unstable = "Unstable Amalgamation"
	L.anomaly = "Arcane Anomaly"
	L.nightborne = "Nightborne Reclaimer"
	L.spellsword = "Nightborne Spellsword"
	L.manafang = "Vicious Manafang"
	L.shade = "Warp Shade"
	L.wraith = "Withered Manawraith"
	L.blade = "Wrathguard Felblade"
	L.seer = "Dreadborne Seer"
	L.chaosbringer = "Eredar Chaosbringer"
	L.warmup_trigger = "My, my... Someone has made quite a mess down here. It has been too long since we purged these catacombs of refuse. It appears we have a rat infestation."
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		"warmup",
		-- Unstable Ooze
		193938, -- Ooze Explosion

		-- Unstable Amalgamation
		193938, -- Ooze Explosion

		-- Arcane Anomaly
		211217, -- Arcane Slicer
		226206, -- Arcane Reconstitution

		-- Warp Shade
		211115, -- Phase Breach
		
		-- Nightborne Reclaimer
		211007, -- Eye of the Vortex

		-- Nightborne Spellsword
		{211000, "TANK"}, -- Nether Wound

		-- Vicious Manafang
		211543, -- Devour

		-- Withered Manawraith
		210750, -- Collapsing Rift

		-- Wrathguard Felblade
		211745, -- Fel Strike
		211756, -- Searing Wound
		
		-- Dreadborne Seer
		{211775, "ICON", "SAY"}, -- Eye of the Beast
		211771, -- Prophecies of Doom

		-- Eredar Chaosbringer
		226285, -- Demonic Ascension
		211632, -- Brand of the Legion
		211757, -- Portal: Argus
	}, {
		[193938] = L.unstable,
		[211217] = L.anomaly,
		[211115] = L.shade,
		[211007] = L.nightborne,
		[211000] = L.spellsword,
		[211543] = L.manafang,
		[210750] = L.wraith,
		[211745] = L.blade,
		[211775] = L.seer,
		[226285] = L.chaosbringer,
	}
end

function mod:OnBossEnable()
	self:RegisterMessage("BigWigs_OnBossEngage", "Disable")
	mobBars = {} -- deadMobs stays: wipeCheck reboots the module when we leave combat

	self:Log("SPELL_CAST_START", "OozeExplosion", 193938)

	-- Arcane Anomaly
	self:Log("SPELL_CAST_START", "ArcaneSlicer", 211217)

	-- Arcane Anomaly and Warp Shade
	self:Log("SPELL_CAST_START", "ArcaneReconstitution", 226206)

	-- Warp Shade
	self:Log("SPELL_CAST_START", "PhaseBreach", 211115)
	self:Log("SPELL_CAST_SUCCESS", "ParallelDimension", 211125)

	-- Nightborne Spellsword
	self:Log("SPELL_CAST_SUCCESS", "NetherWound", 211000)
	self:Log("SPELL_CAST_SUCCESS", "ArcaneBarrier", 210868)

	-- Vicious Manafang
	self:Log("SPELL_CAST_SUCCESS", "Devour", 211543)

	-- Wrathguard Felblade
	self:Log("SPELL_CAST_START", "FelStrike", 211744)
	self:Log("SPELL_CAST_SUCCESS", "SearingWound", 211756)
	self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	
	-- Nightborne Reclaimer
	self:Log("SPELL_AURA_APPLIED", "EyeoftheVortexApplied", 211007)
	self:Log("SPELL_CAST_START", "EyeoftheVortex", 211007)

	-- Withered Manawraith, Wrathguard Felblade
	self:Log("SPELL_AURA_APPLIED", "PeriodicDamage", 210750, 211745) -- Collapsing Rift, Fel Strike
	self:Log("SPELL_PERIODIC_DAMAGE", "PeriodicDamage", 210750, 211745)
	self:Log("SPELL_PERIODIC_MISSED", "PeriodicDamage", 210750, 211745)
	
	-- Dreadborne Seer
	self:Log("SPELL_CAST_START", "EyeoftheBeast", 211775)
	self:Log("SPELL_CAST_START", "PropheciesofDoom", 211771)

	-- Eredar Chaosbringer
	self:Log("SPELL_CAST_START", "BrandoftheLegion", 211632)
	self:Log("SPELL_CAST_START", "DemonicAscension", 226285)
	self:Log("SPELL_CAST_START", "PortalArgus", 211757)
	self:Log("SPELL_AURA_APPLIED", "DemonicAscensionApplied", 226285)
	self:Log("SPELL_DISPEL", "DemonicAscensionDispelled", "*")
	self:Log("SPELL_AURA_APPLIED", "BrandoftheLegionApplied", 211632)
	
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "WipeTimer")
	
	self:RegisterTargetEvents("CheckTargets")
	self:RegisterEvent("UNIT_HEALTH_FREQUENT", "CheckTargets")
	self:RegisterEvent("UNIT_COMBAT", "CheckTargets")
	self:RegisterEvent("UNIT_THREAT_LIST_UPDATE", "CheckTargets")
	self:Log("SPELL_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_PERIODIC_DAMAGE", "PullDamage", "*")
	self:Log("RANGE_DAMAGE", "PullDamage", "*")
	self:Log("SWING_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_MISSED", "PullMissed", "*")
	self:Log("RANGE_MISSED", "PullMissed", "*")
	self:Log("SWING_MISSED", "PullMissed", "*")
	self:Death("MobDied", 106059, 105921, 98759, 105651, 98770)
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- Per-mob timers: "Spell {mark}" for a marked mob, otherwise "Spell (n)". Packmates casting within
-- 1s of each other share one numbered bar.
do
	local function stopBar(self, key, text)
		local now = GetTime()
		for _, bars in next, mobBars do
			local bar = bars[key]
			if bar and bar.text == text and bar.due > now then return end -- a packmate still uses it
		end
		self:StopBar(text)
	end

	local function removeBar(self, guid, key)
		local bar = mobBars[guid][key]
		if bar then
			self:CancelTimer(bar.timer)
			mobBars[guid][key] = nil
		end
		return bar
	end

	-- returns the bar text and true when a packmate's bar already shows this cast
	local function getText(self, guid, key, due, ownText)
		local spell = self:SpellName(key)
		local unit = self:GetUnitIdByGUID(guid)
		local raidIndex = unit and GetRaidTargetIndex(unit)
		if raidIndex and raidIndex > 0 then
			return CL.other:format(spell, mark["{rt" .. raidIndex .. "}"])
		end

		local used = {} -- [text] = when the bar of a packmate ends
		for _, bars in next, mobBars do
			local bar = bars[key] -- our own bar was removed already
			if bar then
				used[bar.text] = math.max(bar.due, used[bar.text] or 0)
			end
		end
		local free
		for i = 1, 8 do
			local text = CL.count:format(spell, i)
			if used[text] and math.abs(used[text] - due) < 1 then
				return text, true
			elseif not used[text] or used[text] - GetTime() < 1 then -- unused or about to end
				if not free or text == ownText then
					free = text
				end
			end
		end
		return free or CL.count:format(spell, 1)
	end

	-- count = casts of this mob so far (lost ones included), missed = casts lost in a row
	function mod:MobBar(key, guid, length, count, missed)
		if not mobBars[guid] then mobBars[guid] = {} end
		local old = removeBar(self, guid, key)
		local due = GetTime() + length
		local text, shared = getText(self, guid, key, due, old and old.text)
		if old and old.text ~= text then
			stopBar(self, key, old.text)
		end
		mobBars[guid][key] = {
			text = text,
			due = due,
			count = count or 0,
			missed = missed or 0,
			timer = self:ScheduleTimer("MobCastMissed", length + cooldowns[key][2], guid, key),
		}
		if not shared then
			self:CDBar(key, length, text, key)
		end
	end

	-- A cast that comes due while the mob is stunned (or silenced, ...) is lost, but the cooldown keeps
	-- running: the next cast comes a full cooldown after the lost one. No cast seen = show that one.
	function mod:MobCastMissed(guid, key)
		local bar = mobBars[guid] and mobBars[guid][key]
		if not bar then return end
		if bar.missed < 3 then
			self:MobBar(key, guid, bar.due + cooldowns[key][1] - GetTime(), bar.count + 1, bar.missed + 1)
		else -- probably not fighting anymore
			removeBar(self, guid, key)
		end
	end

	-- length: when the next cast depends on which spell was cast (default: the cooldown of key)
	function mod:MobCast(key, guid, length)
		local bar = mobBars[guid] and mobBars[guid][key]
		if bar and bar.cast and GetTime() - bar.cast < 1 then return end -- seen through another event already
		self:MobBar(key, guid, length or cooldowns[key][1], (bar and bar.count or 0) + 1)
		mobBars[guid][key].cast = GetTime()
	end

	-- The mob started another cast: an ability that comes due during it is cast right after it
	function mod:DelayMobBar(key, guid, castTime)
		local bar = mobBars[guid] and mobBars[guid][key]
		local left = bar and bar.due - GetTime()
		if left and left > 0 and left < castTime then
			self:MobBar(key, guid, castTime, bar.count, bar.missed)
		end
	end

	function mod:CheckPull(guid)
		if not guid or mobBars[guid] or deadMobs[guid] then return end
		local timers = pullTimers[self:MobId(guid)]
		if timers then
			for i = 1, #timers do
				self:MobBar(timers[i][1], guid, timers[i][2])
			end
		end
	end

	function mod:MobDied(args)
		local guid = args.destGUID
		deadMobs[guid] = true
		if not mobBars[guid] then return end
		for key in next, cooldowns do
			local bar = removeBar(self, guid, key)
			if bar then
				stopBar(self, key, bar.text)
			end
		end
	end

	function mod:OutOfCombat()
		if UnitAffectingCombat("player") then return end -- fires again when we leave combat
		for i = 1, 4 do
			if UnitAffectingCombat("party" .. i) then -- we died or dropped combat: wait for the group
				self:ScheduleTimer("OutOfCombat", 2)
				return
			end
		end
		for _, bars in next, mobBars do
			for _, bar in next, bars do
				self:CancelTimer(bar.timer)
				self:StopBar(bar.text)
			end
		end
		mobBars = {}
	end
end

-- players and their pets; mobs here also fight each other (Nightborne vs Withered), that is no pull
local function isGroup(guid)
	return guid and (guid:find("^Player%-") or guid:find("^Pet%-")) and true
end

-- pull detection for the first-cast bars
function mod:PullMissed(args)
	if isGroup(args.destGUID) then self:CheckPull(args.sourceGUID) end
	if isGroup(args.sourceGUID) then self:CheckPull(args.destGUID) end
end

function mod:PullDamage(args)
	self:PullMissed(args)
	local unit = self:GetUnitIdByGUID(args.sourceGUID)
    local raidIndex = unit and GetRaidTargetIndex(unit)
    if not unit then return end
    local guid = UnitGUID(unit)
    if not guid then return end
	local hp = UnitHealth(unit) / UnitHealthMax(unit) * 100
	if self:MobId(args.destGUID) == 98425 and UnitAffectingCombat(unit) and not mobCollector[guid] and hp > 90 then
			mobCollector[guid] = true
			if raidIndex and raidIndex > 0 then
				self:CDBar(193938, 5.5, CL.other:format(self:SpellName(193938), mark["{rt" .. raidIndex .. "}"]), 193938)
				return
			end
			for i = 1, 8 do
				if self:BarTimeLeft(CL.count:format(self:SpellName(193938), i)) < 1 then
					self:Bar(193938, 5.5, CL.count:format(self:SpellName(193938), i))
					break
				end
			end
	end
end

function mod:OozeExplosion(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
	
	local unit = self:GetUnitIdByGUID(args.sourceGUID)
    local raidIndex = unit and GetRaidTargetIndex(unit)
    if not unit then return end
    local guid = UnitGUID(unit)
    if not guid then return end
	if self:MobId(guid) == 98425 then
		mobCollector[guid] = true
		if raidIndex and raidIndex > 0 then
			self:CDBar(193938, 14, CL.other:format(self:SpellName(193938), mark["{rt" .. raidIndex .. "}"]), 193938)
			return
		end
		for i = 1, 8 do
			if self:BarTimeLeft(CL.count:format(self:SpellName(193938), i)) < 1 then
				self:Bar(193938, 14, CL.count:format(self:SpellName(193938), i))
				break
			end
		end
	end
end

do
	function mod:CheckTargets(event, unit, guid)
		if not unit then return end
		local guid = UnitGUID(unit)
		if not guid then return end
		local hp = UnitHealth(unit) / UnitHealthMax(unit) * 100
		local raidIndex = unit and GetRaidTargetIndex(unit)
		if (self:MobId(guid) == 106059 or self:MobId(guid) == 98756) and UnitAffectingCombat(unit) and not mobCollector[guid] and hp < 60 then
			mobCollector[guid] = true
			self:Message(226206, "Neutral", "Punch", CL.incoming:format(self:SpellName(226206), 226206))
		elseif self:MobId(guid) == 98425 and UnitAffectingCombat(unit) and not mobCollector[guid] and hp > 90 then
			mobCollector[guid] = true
			if raidIndex and raidIndex > 0 then
				self:CDBar(193938, 5.5, CL.other:format(self:SpellName(193938), mark["{rt" .. raidIndex .. "}"]), 193938)
				return
			end
			for i = 1, 8 do
				if self:BarTimeLeft(CL.count:format(self:SpellName(193938), i)) < 1 then
					self:Bar(193938, 5.5, CL.count:format(self:SpellName(193938), i))
					break
				end
			end
		end
	end
end

function mod:Warmup(event, msg)
	if msg == L.warmup_trigger then
		self:UnregisterEvent(event)
		self:Bar("warmup", 13, CL.active, 41099)
		self:Message("warmup", "Neutral", "Long", CL.custom_sec:format(self:SpellName(230891), 13), 41099)
	end
end

do
	function mod:wipeCheck()
		local group = "party"
		local members = GetNumGroupMembers()
		local UnitsInCombat = 0
		for i = 1, members, 1 do
			local member = group..tostring(i)
			if UnitAffectingCombat(member) then
				UnitsInCombat = UnitsInCombat + 1
			elseif UnitsInCombat == 0 then
				mod:Reboot()
			end
		end
		mobCollector = {}
	end
	function mod:WipeTimer()
		self:OutOfCombat()
		self:ScheduleTimer("wipeCheck", 0.1)
	end
end

function mod:EyeoftheVortexApplied(args)
	if self:Me(args.destGUID) then
		self:TargetMessage(args.spellId, args.destName, "Personal", "Bam", nil, nil, true)
	end
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(211775, name, "Personal", "Bam")
			self:Say(211775)
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(211775, name, "Attention", "Alert")
		end
	end
	function mod:EyeoftheBeast(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
		self:SeerCast(args.sourceGUID, 5.9)
	end
end

function mod:PropheciesofDoom(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
	self:SeerCast(args.sourceGUID, 8.9)
end

-- The Seer casts Prophecies of Doom or Eye of the Beast (no telling which): the next one comes 9s
-- after Prophecies and 6s after Eye, so both bars show the next cast
function mod:SeerCast(guid, length)
	self:MobCast(211771, guid, length)
	self:MobCast(211775, guid, length)
end


function mod:EyeoftheVortex(args)
	self:Message(211007, "Urgent", "Banana Peel Slip", CL.casting:format(self:SpellName(211007)))

    local unit = self:GetUnitIdByGUID(args.sourceGUID)
    local raidIndex = unit and GetRaidTargetIndex(unit)
    if raidIndex and raidIndex > 0 then
        self:CDBar(211007, 20, CL.other:format(self:SpellName(211007), mark["{rt" .. raidIndex .. "}"]), 211007)
		return
    end
    for i = 1, 8 do
        if self:BarTimeLeft(CL.count:format(self:SpellName(211007), i)) < 1 then
            self:Bar(211007, 20, CL.count:format(self:SpellName(211007), i))
            break
        end
    end
end

-- Arcane Anomaly
function mod:ArcaneSlicer(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
end

-- Arcane Anomaly and Warp Shade
function mod:ArcaneReconstitution(args)
	self:Message(args.spellId, "Urgent", self:Interrupter() and "Alarm", CL.casting:format(args.spellName))
end

-- Warp Shade: every 8s it casts Phase Breach or Parallel Dimension (no telling which), the bar shows the next one
function mod:PhaseBreach(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:ParallelDimension(args)
	self:MobCast(211115, args.sourceGUID)
end

-- Nightborne Spellsword
function mod:NetherWound(args)
	if isGroup(args.destGUID) then -- not when it fights the Withered
		self:MobCast(args.spellId, args.sourceGUID)
	end
end

function mod:ArcaneBarrier(args)
	self:DelayMobBar(211000, args.sourceGUID, 8) -- Nether Wound comes when the 8s channel ends
end

-- Vicious Manafang
function mod:Devour(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Wrathguard Felblade
function mod:FelStrike(args)
	self:CheckPull(args.sourceGUID)
	self:DelayMobBar(211756, args.sourceGUID, 1) -- Felstep (Searing Wound) comes right after the 1s cast
end

function mod:SearingWound(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

do
	local prev = nil
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, unit, _, _, spellGUID, spellId)
		if spellId == 211752 and spellGUID ~= prev then -- Felstep: also when it hits no one (no Searing Wound then)
			prev = spellGUID
			local guid = UnitGUID(unit)
			if guid and mobBars[guid] then
				self:MobCast(211756, guid)
			end
		end
	end
end

-- Withered Manawraith, Wrathguard Felblade
do
	local prev = 0
	function mod:PeriodicDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 1.5 then
				prev = t
				self:Message(args.spellId, "Personal", "Warning", CL.underyou:format(args.spellName))
			end
		end
	end
end

-- Eredar Chaosbringer
function mod:BrandoftheLegion(args)
	if bit.band(args.sourceFlags, COMBATLOG_OBJECT_REACTION_FRIENDLY) == 0 then -- these NPCs can be mind-controlled by warlocks
		self:Message(args.spellId, "Attention", self:Interrupter() and "Alarm", CL.casting:format(args.spellName))
	end
end

function mod:BrandoftheLegionApplied(args)
	if self:Dispeller("magic", true) and not UnitIsPlayer(args.destName) then
		self:TargetMessage(args.spellId, args.destName, "Attention", "Alarm", nil, nil, true)
	end
end

function mod:DemonicAscension(args)
	if bit.band(args.sourceFlags, COMBATLOG_OBJECT_REACTION_FRIENDLY) == 0 then -- these NPCs can be mind-controlled by warlocks
		self:Message(args.spellId, "Urgent", "Alarm", CL.casting:format(args.spellName))
	end
end

function mod:DemonicAscensionApplied(args)
	if not UnitIsPlayer(args.destName) then
		self:TargetMessage(args.spellId, args.destName, "Urgent", "Warning", nil, nil, true)
	end
end

function mod:DemonicAscensionDispelled(args)
	if args.extraSpellId == 226285 then
		self:Message(226285, "Positive", "Info", CL.removed_by:format(args.extraSpellName, self:ColorName(args.sourceName)))
	end
end

function mod:PortalArgus(args)
	self:Message(args.spellId, "Urgent", self:Interrupter() and "Alarm", CL.casting:format(args.spellName))
end