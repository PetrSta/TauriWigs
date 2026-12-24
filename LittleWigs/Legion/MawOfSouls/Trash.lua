
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Maw of Souls Trash", 1492)
if not mod then return end
mod.displayName = CL.trash
mod:RegisterEnableMob(
	97200, -- Seacursed Soulkeeper
	99188, -- Waterlogged Soul Guard
	97097, -- Helarjar Champion
	97182, -- Night Watch Mariner
	98919, -- Seacursed Swiftblade
	97365, -- Seacursed Mistmender
	99033, -- Helarjar Mistcaller
	97043, -- Seacursed Slaver
	97185, -- The Grimewalker
	99307 -- Skjal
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

-- Tauri: first cast after the mob entered combat (a pull seen only from the mob's first hit is up to 3s later)
local pullTimers = {
	[97200] = {{200208, 7.4}, {195031, 11.7}}, -- Seacursed Soulkeeper: Brackwater Blast (8.1, 7.5, 7.5), Defiant Strike (13.4, 11.8, 11.8)
	[97043] = {{194674, 10}}, -- Seacursed Slaver: Barbed Spear (10.2)
	[99188] = {{194442, 4.9}, {194657, 15.8}}, -- Waterlogged Soul Guard: Six Pound Barrel (5.0, 5.0), Soul Siphon (16.0, 15.9)
	[97182] = {{192019, 5.4}}, -- Night Watch Mariner: Lantern of Darkness (6.0, 5.5)
	[98919] = {{199250, 8.2}}, -- Seacursed Swiftblade: Deceptive Strike (8.3, 8.4, 9.1, 9.7)
	[97097] = {{198405, 17.3}}, -- Helarjar Champion: Bone Chilling Scream (17.7, 17.9, 17.4)
	[99307] = {{196885, 6.9}, {195293, 14.8}}, -- Skjal: Give No Quarter (7.0), Debilitating Shout (14.9)
}

-- Tauri: {cooldown, longest time the cast can come after the bar ended}
-- A table = cooldown after the mob's nth cast, `loop` after that: these vary with no other cast to explain it
local cooldowns = {
	[200208] = {9.3, 2}, -- Brackwater Blast (9.3-10.0, or 16.9-17.7 around a Defiant Strike, see getCooldown)
	[195031] = {{21, 22.4, 22.3, 21.7, 21.9, 22.4, loop = 21.7}, 3}, -- Defiant Strike
	[194674] = {18.6, 2}, -- Barbed Spear (18.6-19.0)
	[194442] = {19.9, 2}, -- Six Pound Barrel (20.0)
	[194657] = {20.5, 2}, -- Soul Siphon (20.6)
	[192019] = {16, 2}, -- Lantern of Darkness (16.2)
	[199250] = {18.1, 3.5}, -- Deceptive Strike (18.1-20.8, random: the same cast number varies by 2-3s too)
	[198405] = {17.4, 2}, -- Bone Chilling Scream (17.4-17.9)
	[194099] = {15.7, 2}, -- Bile Breath (not seen on Tauri)
	[196885] = {9, 2}, -- Give No Quarter (9.0-9.1, Debilitating Shout doesn't delay it)
	[195293] = {14.9, 2}, -- Debilitating Shout (15.0)
}

-- Tauri: a Brackwater Blast that comes due from the start of Defiant Strike until this long after it is skipped...
local DEFIANT_STRIKE_WINDOW = 9.5
-- ...and is cast this long after the previous one instead
local BLAST_SKIPPED_COOLDOWN = 17

local mobBars = {} -- [GUID] = {[key] = {text, due, length, count, missed, timer}}, exists from the pull until we leave combat

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.soulkeeper = "Seacursed Soulkeeper"
	L.soulguard = "Waterlogged Soul Guard"
	L.champion = "Helarjar Champion"
	L.mariner = "Night Watch Mariner"
	L.swiftblade = "Seacursed Swiftblade"
	L.mistmender = "Seacursed Mistmender"
	L.mistcaller = "Helarjar Mistcaller"
	L.slaver = "Seacursed Slaver"
	L.TheGrimewalker = "The Grimewalker"
	L.skjal = "Skjal"
end

-- Initialization
--

function mod:GetOptions()
	return {
		{200208, "SAY"}, -- Brackwater Blast
		195031, -- Defiant Strike
		{194657, "SAY"}, -- Soul Siphon
		194442, -- Six Pound Barrel
		198405, -- Bone Chilling Scream
		192019, -- Lantern of Darkness
		199250, -- Deceptive Strike
		194615, -- Sea Legs
		199514, -- Torrent of Souls
		199589, -- Whirlpool of Souls
		216197, -- Surging Waters
		194674, -- Barbed Spear
		194099, -- Bile Breath
		195293, -- Debilitating Shout
		{198324, "SAY", "FLASH"}, -- Give No Quarter
		{196885, "SAY", "FLASH"}, -- Give No Quarter
	}, {
		[200208] = L.soulkeeper,
		[194657] = L.soulguard,
		[198405] = L.champion,
		[192019] = L.mariner,
		[199250] = L.swiftblade,
		[199514] = L.mistmender,
		[199589] = L.mistcaller,
		[194674] = L.slaver,
		[194099] = L.TheGrimewalker,
		[195293] = L.skjal,
	}
end

function mod:OnBossEnable()
	self:RegisterMessage("BigWigs_OnBossEngage", "Disable")
	mobBars = {}

	self:Log("SPELL_CAST_START", "Casts", 199514, 199589, 216197)	-- Torrent of Souls, Whirlpool of Souls, Surging Waters
	self:Log("SPELL_CAST_START", "SoulSiphon", 194657)
	self:Log("SPELL_CAST_START", "SixPoundBarrel", 194442)
	self:Log("SPELL_CAST_START", "BileBreath", 194099)
	
	self:Log("SPELL_DAMAGE", "TorrentOfSouls", 199519)
	self:Log("SPELL_MISSED", "TorrentOfSouls", 199519)

	self:Log("SPELL_CAST_SUCCESS", "BrackwaterBlast", 200208)
	self:Log("SPELL_AURA_APPLIED", "BrackwaterBlastApplied", 200208)
	self:Log("SPELL_AURA_REMOVED", "BrackwaterBlastRemoved", 200208)
	self:Log("SPELL_CAST_START", "DefiantStrike", 195031)
	
	self:Log("SPELL_AURA_APPLIED", "GhostlyRage", 194663)
	self:Log("SPELL_CAST_START", "BoneChillingScream", 198405)
	
	self:Log("SPELL_CAST_START", "BarbedSpear", 194674)
	self:Log("SPELL_CAST_START", "Fracture", 198752)

	self:Log("SPELL_CAST_START", "DeceptiveStrike", 199250)
	self:Log("SPELL_CAST_SUCCESS", "VerySinisterStrike", 199327)
	self:Log("SPELL_AURA_APPLIED", "SeaLegs", 194615)

	self:Log("SPELL_CAST_START", "LanternOfDarkness", 192019)
	self:Log("SPELL_AURA_REMOVED", "LanternOfDarknessRemoved", 192019)

	self:Log("SPELL_CAST_START", "DebilitatingShout", 195293)
	--self:Log("SPELL_CAST_START", "GiveNoQuarter", 198324)
	self:Log("SPELL_CAST_START", "GiveNoQuarter", 196885)
	self:Log("SPELL_CAST_SUCCESS", "GiveNoQuarterR", 198324) -- the target-selecting instant cast (the real channeling cast is 196885)
	self:Death("SkjalDeath", 99307)
	self:Death("MobDied", 97200, 97043, 99188, 97182, 98919, 97097, 97185)

	-- pull detection for the first-cast bars
	self:Log("SWING_DAMAGE", "PullDamage", "*")
	self:Log("SWING_MISSED", "PullDamage", "*")
	self:Log("RANGE_DAMAGE", "PullDamage", "*")
	self:Log("RANGE_MISSED", "PullDamage", "*")
	self:Log("SPELL_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_MISSED", "PullDamage", "*")
	self:Log("SPELL_PERIODIC_DAMAGE", "PullDamage", "*")
	self:RegisterTargetEvents("CheckUnit")
	self:RegisterEvent("UNIT_COMBAT", "CheckUnit")
	self:RegisterEvent("UNIT_THREAT_LIST_UPDATE", "CheckUnit")
	self:RegisterEvent("UNIT_HEALTH_FREQUENT", "CheckUnit")
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "OutOfCombat")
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

	-- from = when the cast that starts the cooldown came (or should have come)
	local function getCooldown(guid, key, count, from)
		local cd = cooldowns[key][1]
		if key == 200208 then -- Brackwater Blast: skipped when it comes due around a Defiant Strike
			local strike = mobBars[guid] and mobBars[guid][195031]
			local strikeStart = strike and math.max(strike.due, GetTime())
			if strikeStart and from + cd >= strikeStart and from + cd < strikeStart + DEFIANT_STRIKE_WINDOW then
				return BLAST_SKIPPED_COOLDOWN
			end
		end
		return type(cd) == "table" and (cd[count] or cd.loop) or cd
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
			length = length,
			count = count or 0,
			missed = missed or 0,
			-- each lost cast adds its own deviation
			timer = self:ScheduleTimer("MobCastMissed", length + cooldowns[key][2] * ((missed or 0) + 1), guid, key),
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
			local count = bar.count + 1
			self:MobBar(key, guid, bar.due + getCooldown(guid, key, count, bar.due) - GetTime(), count, bar.missed + 1)
		else -- probably not fighting anymore
			removeBar(self, guid, key)
		end
	end

	function mod:MobCast(key, guid)
		local bar = mobBars[guid] and mobBars[guid][key]
		local count = (bar and bar.count or 0) + 1
		self:MobBar(key, guid, getCooldown(guid, key, count, GetTime()), count)
	end

	-- Defiant Strike started: a Brackwater Blast expected during it is skipped. Its bar was already started
	-- with the long cooldown if this strike was expected back then.
	function mod:SkipBlast(guid)
		local bar = mobBars[guid] and mobBars[guid][200208]
		if bar and bar.length < 10 and bar.due - GetTime() < DEFIANT_STRIKE_WINDOW then
			local due = bar.due + BLAST_SKIPPED_COOLDOWN - cooldowns[200208][1]
			self:MobBar(200208, guid, due - GetTime(), bar.count, bar.missed)
		end
	end

	function mod:CheckPull(guid)
		if not guid or mobBars[guid] then return end
		local timers = pullTimers[self:MobId(guid)]
		if timers then
			for i = 1, #timers do
				self:MobBar(timers[i][1], guid, timers[i][2])
			end
		end
	end

	function mod:MobDied(args)
		local guid = args.destGUID
		if not mobBars[guid] then return end
		for key in next, cooldowns do
			local bar = removeBar(self, guid, key)
			if bar then
				stopBar(self, key, bar.text)
			end
		end
		-- the entry stays until we leave combat: DoTs of a dead mob must not count as a new pull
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
		self:StopBar(CL.cast:format(self:SpellName(192019))) -- Lantern of Darkness
		mobBars = {}
	end
end

function mod:PullDamage(args)
	self:CheckPull(args.sourceGUID)
	self:CheckPull(args.destGUID)
end

-- Aggro without any damage yet (the mob's first hit comes 2-3s later)
function mod:CheckUnit(_, unit)
	local guid = unit and UnitGUID(unit)
	if not guid or mobBars[guid] or not pullTimers[self:MobId(guid)] then return end
	if UnitAffectingCombat(unit) and UnitCanAttack("player", unit) and UnitHealth(unit) / UnitHealthMax(unit) > 0.9 then
		self:CheckPull(guid)
	end
end

function mod:SkjalDeath(args)
	self:ScheduleTimer("SkjalDeathDelay", 1)
	self:MobDied(args)
end

function mod:SkjalDeathDelay()
	local HelyaMod = BigWigs:GetBossModule("Helya", true)
	if HelyaMod then
		HelyaMod:Enable()
	end
end

do
	local prevTable = {}
	function mod:Casts(args)
		local t = GetTime()
		if t - (prevTable[args.spellId] or 0) > 1 then
			prevTable[args.spellId] = t
			self:Message(args.spellId, "Urgent", "Alarm")
		end
	end

	function mod:TorrentOfSouls(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t - (prevTable[args.spellId] or 0) > 1.5 then
				prevTable[args.spellId] = t

				local spellId = self:CheckOption(199514, "MESSAGE") and 199514 or 199589 -- both these spells do damage with 199519
				self:Message(spellId, "Personal", "Alert", CL.underyou:format(args.spellName))
			end
		end
	end

	function mod:GhostlyRage(args)
		local t = GetTime()
		if t - (prevTable[args.spellId] or 0) > 1.5 then
			prevTable[args.spellId] = t
			self:Message(198405, "Attention", "Info", CL.soon:format(self:SpellName(5782))) -- Bone Chilling Scream, 5782 = "Fear"
		end
	end

	function mod:BoneChillingScream(args)
		self:MobCast(args.spellId, args.sourceGUID)
		local t = GetTime()
		if t - (prevTable[args.spellId] or 0) > 1 then
			prevTable[args.spellId] = t
			self:Message(args.spellId, "Important", "Warning")
		end
	end

	function mod:SeaLegs(args)
		if self:MobId(args.destGUID) ~= 98919 then return end -- mages can spellsteal it
		-- for casters/hunters it's deflection, for melees it's just dodge chance
		if self:Ranged() or self:Dispeller("magic", true) then
			local t = GetTime()
			if t - (prevTable[args.spellId] or 0) > 1 then
				prevTable[args.spellId] = t
				self:Message(args.spellId, "Attention", "Alarm", CL.other:format(args.spellName, args.destName))
			end
		end
	end
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if t-prev > 0.1 then
			prev = t
			if self:Me(guid) then
				self:Say(194657)
				self:TargetMessage(194657, name, "Personal", "Alarm")
			else
				self:TargetMessage(194657, name, "Urgent", "Alarm")
			end
		end
	end
	function mod:SoulSiphon(args)
		self:MobCast(args.spellId, args.sourceGUID)
		self:GetUnitTarget(printTarget, 0.4, args.sourceGUID)
	end
end

-- Seacursed Slaver
function mod:BarbedSpear(args)
	self:MobCast(args.spellId, args.sourceGUID)
	self:CastBar(args.spellId, 1.6)
	self:Message(args.spellId, "Urgent", "Warning")
end

function mod:Fracture(args)
	-- Tauri: Barbed Spear always comes 6.4-6.6 after Fracture. After a lost Barbed Spear the next Fracture
	-- comes 2s sooner than usual, this corrects the bar.
	local bar = mobBars[args.sourceGUID] and mobBars[args.sourceGUID][194674]
	self:MobBar(194674, args.sourceGUID, 6.4, bar and bar.count)
end

-- Seacursed Soulkeeper
function mod:DefiantStrike(args)
	self:SkipBlast(args.sourceGUID)
	self:MobCast(args.spellId, args.sourceGUID)
	self:Message(args.spellId, "Urgent", "Alert")
end

function mod:BrackwaterBlast(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Seacursed Swiftblade
function mod:DeceptiveStrike(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:VerySinisterStrike(args)
	-- Tauri: the first Deceptive Strike comes 3.6-5.1 after the first Very Sinister Strike, this corrects
	-- the bar when the pull was seen late
	local bar = mobBars[args.sourceGUID] and mobBars[args.sourceGUID][199250]
	if bar and bar.count == 0 then
		self:MobBar(199250, args.sourceGUID, 3.5)
	end
end

function mod:SixPoundBarrel(args)
	self:MobCast(args.spellId, args.sourceGUID)
	self:Message(args.spellId, "Urgent", "Alert")
end

function mod:BileBreath(args)
	self:Message(args.spellId, "Urgent", "Alert")
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:LanternOfDarkness(args)
	self:Message(args.spellId, "Attention", "Long")
	self:CastBar(args.spellId, 7)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:LanternOfDarknessRemoved(args) -- channel over, or cut short by a stun or the mob's death
	self:StopBar(CL.cast:format(args.spellName))
end

function mod:DebilitatingShout(args)
	self:MobCast(args.spellId, args.sourceGUID)
	self:Message(args.spellId, "Urgent", "Long")
end

do
	local function printTarget(self, name, guid)
		if self:Me(guid) then
			self:TargetMessage(196885, name, "Important", "Warning")
			self:Flash(196885)
			self:Say(196885)
		else
			self:TargetMessage(196885, name, "Important", "Alarm")
		end
	end

	function mod:GiveNoQuarter(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
		self:MobCast(args.spellId, args.sourceGUID)
	end
end

function mod:GiveNoQuarterR(args)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		self:Flash(args.spellId)
		self:TargetMessage(args.spellId, args.destName, "Important", "Warning")
	else
		self:TargetMessage(args.spellId, args.destName, "Important", "Alarm", nil, nil, true)
	end
end

function mod:BrackwaterBlastApplied(args)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		self:SayCountdown(args.spellId, 3, 8, 2)
	end
	self:TargetMessage(args.spellId, args.destName, "Important", "Alarm", nil, nil, self:Dispeller("magic"))
	self:TargetBar(args.spellId, 3, args.destName)
end

function mod:BrackwaterBlastRemoved(args)
	if self:Me(args.destGUID) then
		self:CancelSayCountdown(args.spellId)
	end
	self:StopBar(args.spellId, args.destName)
end
