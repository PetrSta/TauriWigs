
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Black Rook Hold Trash", 1501)
if not mod then return end
mod.displayName = CL.trash
mod:RegisterEnableMob(
	101839, -- Risen Companion
	98280, -- Risen Arcanist
	98243, -- Soul-torn Champion
	100485, -- Soul-torn Vanguard
	102094, -- Risen Swordsman
	98275, -- Risen Archer
	98691, -- Risen Scout
	98370, -- Ghostly Councilor
	98810, -- Wrathguard Bladelord
	102788, -- Felspite Dominator
	102095 -- Risen Lancer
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

local mobCollector = {} -- [GUID] = true once the mob got its pull bar (or cast already)
local mobBars = {} -- [GUID .. key] = text of the bar timing that mob's next cast

-- Tauri: first cast after the first damage event involving the mob (= pull detection)
local pullTimers = {
	[98243] = {225998, 12.5}, -- Soul-torn Champion: Commanding Shout (13.1, 13.1)
	[98706] = {225998, 12.5}, -- Commander Shemdah'sohn: Commanding Shout (13.0)
	[98691] = {200291, 12}, -- Risen Scout: Knife Dance (12.9, 12.8, 13.0, 12.9, 12.5)
	[101839] = {225963, 4}, -- Risen Companion: Bloodthirsty Leap (4.5)
	[98810] = {201139, 15.5}, -- Wrathguard Bladelord: Brutal Assault (16.0, 16.0)
}

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.companion = "Risen Companion"
	L.arcanist = "Risen Arcanist"
	L.champion = "Soul-torn Champion"
	L.swordsman = "Risen Swordsman"
	L.archer = "Risen Archer"
	L.scout = "Risen Scout"
	L.councilor = "Ghostly Councilor"
	L.WrathguardBladelord = "Wrathguard Bladelord"
	L.dominator = "Felspite Dominator"
	L.risenlancer = "Risen Lancer"
	L.warmup_text = "The last boulders !"
	L.warmup_trigger = "Ha! We'll get 'em wit' these big rocks!"
	L.warmup_trigger2 = "Ahh! They coming! RUN!"
	L.warmup_trigger3 = "AHHH! WE SORRY! WE PROMISE!"
	L.warmup_trigger4 = "The darkness... it is gone."
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		222397,
		"warmup",
		225963, -- Bloodthirsty Leap (Risen Companion)
		{200248, "SAY"}, -- Arcane Blitz (Risen Arcanist)
		{200261, "SAY"}, -- Bonebreaking Strike (Soul-torn Champion)
		{197974, "SAY"}, -- Bonecrushing Strike (Soul-torn Vanguard)
		225998, -- Commanding Shout
		214003, -- Coup de Grace (Risen Swordsman)
		200343, -- Arrow Barrage (Risen Archer)
		{193633, "SAY", "FLASH"}, -- Shoot (Risen Archer)
		200291, -- Knife Dance (Risen Scout)
		225573, -- Dark Mending (Ghostly Councilor)
		201139, -- Brutal Assault (Wrathguard Bladelord)
		8599,   -- Enrage
		203163, -- Sic Bats! (Felspite Dominator)
		227913,  -- Felfrenzy (Felspite Dominator)
		{214002, "SAY"}, -- Raven's Dive (Risen Lancer)
		"stages"
	}, {
		[225963] = L.companion,
		[200248] = L.arcanist,
		[200261] = L.champion,
		[214003] = L.swordsman,
		[200343] = L.archer,
		[200291] = L.scout,
		[225573] = L.councilor,
		[201139] = L.WrathguardBladelord,
		[203163] = L.dominator,
		[214002] = L.risenlancer
	}
end

function mod:OnBossEnable()
	self:RegisterMessage("BigWigs_OnBossEngage", "Enable")
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	self:RegisterEvent("CHAT_MSG_MONSTER_SAY", "Warmup")

	mobCollector, mobBars = {}, {}
	self:Log("SPELL_CAST_SUCCESS", "BloodthirstyLeap", 225963) -- Tauri: the debuff misses sometimes, the cast doesn't
	self:Log("SPELL_AURA_APPLIED", "ArcaneBlitz", 200248)
	self:Log("SPELL_AURA_APPLIED_DOSE", "ArcaneBlitz", 200248)
	self:Log("SPELL_CAST_START", "ArcaneBlitzCast", 200248)
	self:Log("SPELL_CAST_START", "BonebreakingStrike", 200261, 197974) -- 197974 = Bonecrushing Strike
	self:Log("SPELL_AURA_APPLIED", "BonebreakingStrikeApp", 200261, 197974)
	self:Log("SPELL_AURA_APPLIED", "RavenDiveApp", 214002)
	self:Log("SPELL_AURA_APPLIED", "CommandingShoutApplied", 225998)
	self:Log("SPELL_CAST_SUCCESS", "CommandingShout", 225998) -- Tauri: recasts are only SPELL_AURA_REFRESH, use the cast
	self:Log("SPELL_CAST_START", "CoupdeGrace", 214003)
	self:Log("SPELL_CAST_SUCCESS", "ArrowBarrage", 200343) -- Tauri: no SPELL_CAST_START, only SUCCESS (channel)
	self:Log("SPELL_CAST_START", "Shoot", 193633)
	self:Log("SPELL_CAST_START", "KnifeDance", 200291)
	self:Log("SPELL_CAST_START", "DarkMending", 225573)
	self:Log("SPELL_CAST_START", "BrutalAssault", 201139)
	self:Log("SPELL_AURA_APPLIED", "SicBats", 203163)
	self:Log("SPELL_CAST_START", "SicBatsCast", 203163)
	self:Log("SPELL_CAST_START", "Felfrenzy", 227913)
	self:Log("SPELL_AURA_APPLIED", "Enrage", 8599)
	self:Death("AmalgamofSouls", 98542)

	-- pull detection for the first-cast bars
	self:Log("SWING_DAMAGE", "PullDamage", "*")
	self:Log("SWING_MISSED", "PullDamage", "*")
	self:Log("RANGE_DAMAGE", "PullDamage", "*")
	self:Log("RANGE_MISSED", "PullDamage", "*")
	self:Log("SPELL_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_MISSED", "PullDamage", "*")
	self:Log("SPELL_PERIODIC_DAMAGE", "PullDamage", "*")
	self:Death("MobDied", 98243, 98706, 98691, 101839, 98810, 102788)
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "OutOfCombat")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- Per-mob timer: "Spell {mark}" for a marked mob, otherwise "Spell (n)".
-- Packmates casting within 1s of each other share one bar.
function mod:MobBar(key, guid, cd)
	mobCollector[guid] = true
	local spell = self:SpellName(key)
	local unit = self:GetUnitIdByGUID(guid)
	local raidIndex = unit and GetRaidTargetIndex(unit)
	local text
	if raidIndex and raidIndex > 0 then
		text = CL.other:format(spell, mark["{rt" .. raidIndex .. "}"])
	else
		local own = mobBars[guid .. key]
		local free
		for i = 1, 8 do
			local t = CL.count:format(spell, i)
			local left = self:BarTimeLeft(t)
			if left > 0 and math.abs(left - cd) < 1 then
				mobBars[guid .. key] = t
				return
			end
			if t == own then
				text = t
			elseif not free and left < 1 then
				free = t
			end
		end
		text = text or free
		if not text then return end
	end
	mobBars[guid .. key] = text
	self:CDBar(key, cd, text, key)
end

-- The mob is busy casting something else: its next cast can't come sooner than minLeft.
function mod:DelayMobBar(key, guid, minLeft)
	local text = mobBars[guid .. key]
	if text and self:BarTimeLeft(text) < minLeft then
		self:CDBar(key, minLeft, text, key)
	end
end

function mod:CheckPull(guid)
	if guid and not mobCollector[guid] then
		local timer = pullTimers[self:MobId(guid)]
		if timer then
			self:MobBar(timer[1], guid, timer[2])
		end
	end
end

function mod:PullDamage(args)
	self:CheckPull(args.sourceGUID)
	self:CheckPull(args.destGUID)
end

function mod:MobDied(args)
	mobCollector[args.destGUID] = nil
	for k, text in next, mobBars do
		if k:find(args.destGUID, 1, true) == 1 then
			mobBars[k] = nil
			local shared = false
			for _, other in next, mobBars do
				if other == text then
					shared = true
					break
				end
			end
			if not shared then
				self:StopBar(text)
			end
		end
	end
end

function mod:OutOfCombat()
	for i = 1, 4 do
		if UnitAffectingCombat("party" .. i) then return end
	end
	mobCollector, mobBars = {}, {}
end

function mod:Warmup(_, msg)
	if msg:find(L.warmup_trigger, nil, true) then
		self:Message(222397, "Attention", "Warning", CL.casting:format(self:SpellName(222397)))
	end

	if msg:find(L.warmup_trigger2, nil, true) then
		self:Bar("warmup", 6, L.warmup_text, "inv_stone_10")
		self:Message(222397, "Positive", "Info", CL.over:format(self:SpellName(222397)))
	end

	if msg:find(L.warmup_trigger3, nil, true) then
		self:Bar("warmup", 14, L.warmup_text, "inv_stone_10")
		self:Message(222397, "Positive", "Info", CL.over:format(self:SpellName(222397)))
		self:UnregisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	end

	if msg:find(L.warmup_trigger4, nil, true) then
		self:Bar("stages", 27.1, self:SpellName(15276), 66039)
		self:ScheduleTimer("Doors", 27.1)
	end
end

-- Risen Arcanist
function mod:ArcaneBlitz(args)
	self:StackMessage(args.spellId, args.destName, args.amount, "red")
	self:PlaySound(args.spellId, "Info", args.destName)
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(200248, name, "Personal", "Banana Peel Slip")
			self:Say(200248)
		end
	end
	function mod:ArcaneBlitzCast(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
	end
end

-- Soul-torn Champion, Soul-torn Vanguard

function mod:BonebreakingStrikeApp(args)
	if self:Me(args.destGUID) then
		self:TargetMessage(args.spellId, args.destName, "Personal", "Bam")
		self:Say(args.spellId)
	else
		self:TargetMessage(args.spellId, args.destName, "Neutral", "Long")
	end
end

function mod:BonebreakingStrike(args)
	self:Message(args.spellId, "Urgent", "Alarm", CL.incoming:format(args.spellName))
end

function mod:CommandingShout(args)
	-- Tauri: Soul-torn Champion every 11.0 (10.8-11.3), Commander Shemdah'sohn every 22.0
	self:MobBar(args.spellId, args.sourceGUID, self:MobId(args.sourceGUID) == 98706 and 21.5 or 10.5)
end

do
	local prev = 0
	function mod:CommandingShoutApplied(args)
		local t = GetTime()
		if t-prev > 1 then -- one message per shout, not per buffed mob
			prev = t
			self:Message(args.spellId, "Attention", "Info")
		end
	end
end


-- Risen Swordsman
function mod:CoupdeGrace(args)
	self:Message(args.spellId, "Important", "Alarm", CL.incoming:format(args.spellName))
end

-- Risen Archer
do
	local prev = 0
	function mod:ArrowBarrage(args)
		local t = GetTime()
		if t-prev > 2 then -- archers in a pack often channel at the same time
			prev = t
			self:Message(args.spellId, "Attention", "Warning", CL.casting:format(args.spellName))
		end
	end
end

-- Wrathguard Bladelord

do
	local function printTarget(self, name, guid)
		self:TargetMessage(201139, name, "Personal", "Warning")
	end
	function mod:BrutalAssault(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
		self:MobBar(args.spellId, args.sourceGUID, 17.5) -- Tauri: 18.0, 18.1, 18.1, 18.0, 18.0, 18.0
	end
end

function mod:Enrage(args)
	self:Message(args.spellId, "Attention", "Info")
end

do
	local function printTarget(self, name, guid)
		if self:Me(guid) then
			self:TargetMessage(193633, name, "Personal", "Bam")
			self:Say(193633)
			self:CastBar(193633, 2)
		else
			self:TargetMessage(193633, name, "Personal", "None")
		end
	end

	function mod:Shoot(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
	end
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(200248, name, "Personal", "Banana Peel Slip")
			self:Say(200248)
		end
	end
	function mod:ArcaneBlitzCast(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
	end
end

-- Risen Scout
function mod:KnifeDance(args)
	self:Message(args.spellId, "Important", "Alert", CL.casting:format(args.spellName))
	self:MobBar(args.spellId, args.sourceGUID, 19.5) -- Tauri: 20.0-20.1 (26 casts, 5 scouts)
end

-- Ghostly Councilor
function mod:DarkMending(args)
	self:Message(args.spellId, "Attention", self:Interrupter() and "Alarm", CL.casting:format(args.spellName))
end

-- Felspite Dominator
function mod:Felfrenzy(args)
	self:Message(args.spellId, "Attention", self:Interrupter() and "Alarm", CL.casting:format(args.spellName))
	self:DelayMobBar(203163, args.sourceGUID, 2.1) -- 2s cast, Sic Bats! waits for it
end

function mod:SicBatsCast(args)
	self:MobBar(args.spellId, args.sourceGUID, 17.5) -- Tauri: 18.0, 18.0, 18.0, 18.0, 18.1
end

-- Risen Companion
function mod:BloodthirstyLeap(args)
	self:Message(args.spellId, "Attention", "Long")
	self:PlaySound(args.spellId, "Cat")
	self:MobBar(args.spellId, args.sourceGUID, 16.5) -- Tauri: 17.0-17.2
end

do
	local prev = 0
	function mod:SicBats(args)
		local t = GetTime()
		if t-prev > 1.5 then
			prev = t
			self:TargetMessage(args.spellId, args.destName, "Urgent", "Warning")
		end
	end
end

function mod:RavenDiveApp(args)
	if self:Me(args.destGUID) then
		self:TargetMessage(args.spellId, args.destName, "Personal", "Bam")
		self:Say(args.spellId)
	else
		self:TargetMessage(args.spellId, args.destName, "Neutral", "Long")
	end
end

function mod:AmalgamofSouls(args)
	self:ScheduleTimer("waitdoors", 6)
end

function mod:waitdoors(args)
	self:Message("stages", "Neutral", "Long", CL.custom_sec:format(self:SpellName(15276), 25), 66039)
	self:Bar("stages", 25, self:SpellName(15276), 66039)
end

function mod:Doors()
	self:Message("stages", "Positive", "Info", self:SpellName(15276), 66039)
end
