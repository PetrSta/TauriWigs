
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Halls of Valor Trash", 1477)
if not mod then return end
mod.displayName = CL.trash
mod:RegisterEnableMob(
	97081, -- King Bjorn
	95843, -- King Haldor
	97083, -- King Ranulf
	97084, -- King Tor
	96664, -- Valarjar Runecarver
	97202, -- Olmyr the Enlightened
	97219, -- Solsten
	95834, -- Valarjar Mystic
	95842, -- Valarjar Thundercaller
	97197, -- Valarjar Purifier
	101637, -- Valarjar Aspirant
	97068, -- Storm Drake
	99891, -- Storm Drake
	96640, -- Valarjar Marksman
	96934, -- Valarjar Trapper
	96608, -- Ebonclaw Worg
	96574 -- Stormforged Sentinel
)

local mobcount = 0

-- Tauri: first cast after the mob entered combat (2s before its own first hit, see PullDamage)
local pullTimers = {
	[97068] = {{198888, 7.3}}, -- Storm Drake: Lightning Breath (7.3-7.4)
	[99891] = {{198888, 7.3}}, -- Storm Drake (no log, same as 97068)
	[96640] = {{199210, 15.9}}, -- Valarjar Marksman: Penetrating Shot (16.0-16.3)
	[95842] = {{215430, 6.8}}, -- Valarjar Thundercaller: Thunderstrike (6.8-7.5)
	[95834] = {{198934, 7.1}, {215433, 8.7}}, -- Valarjar Mystic: Rune of Healing (7.8, 7.8, 6.9), Holy Radiance right after it (9.5, 9.5, 8.6)
	[101637] = {{191508, 7.8}}, -- Valarjar Aspirant: Blast of Light (7.9), it leaps (Valkyra's Advance) 1.9s before
	[97202] = {{192288, 4.9}, {192158, 9.9}}, -- Olmyr the Enlightened: Searing Light (4.9), Sanctify (9.9)
	[97219] = {{200901, 10}}, -- Solsten: Eye of the Storm (10.1)
}

-- Tauri: cooldowns, cast start to cast start
local cooldowns = {
	[198888] = 15, -- Lightning Breath (14.9-15.1)
	[199210] = 21.2, -- Penetrating Shot (21.3)
	[215430] = 20, -- Thunderstrike (19.9-20.2)
	[198934] = 31.4, -- Rune of Healing (31.4-31.6)
	[215433] = 17.9, -- Holy Radiance (18.0-18.1)
	[191508] = 17.9, -- Blast of Light (18.0-18.1)
	[192158] = 30, -- Sanctify (30.0-30.1)
	[192288] = 7.9, -- Searing Light (7.9-8.1)
	[200901] = 29.9, -- Eye of the Storm (29.9-30.1)
	[199652] = 10, -- Sever (10.0-10.3)
	[200969] = 24.9, -- Call Ancestor (24.9-25.1)
	[199726] = 20, -- Unruly Yell (20.0-20.1)
	[199674] = 20, -- Wicked Dagger: never seen ready on its own, it's somewhere from 15 to 25
}
local GRACE = 2 -- a cast that didn't come this long after its bar ended was lost

-- The Four Kings. Each one has a single ability, and the living ones get the ability of each king that dies
local kings = {
	[97081] = 199674, -- King Bjorn: Wicked Dagger
	[95843] = 199652, -- King Haldor: Sever
	[97083] = 199726, -- King Ranulf: Unruly Yell
	[97084] = 200969, -- King Tor: Call Ancestor
}
local kingBuffs = {
	[199592] = 199674, -- Might of the Black Storm: Wicked Dagger
	[199591] = 199652, -- Might of the Rocky Cliffs: Sever
	[199593] = 199726, -- Might of the Screaming Abyss: Unruly Yell
	[199590] = 200969, -- Might of the Brutal Siege: Call Ancestor
}
-- Tauri: first cast after the king entered combat (or got the ability), when no other cast is in the way
local kingPullTimers = {
	{199652, 3.8}, -- Sever (3.9)
	{200969, 4.9}, -- Call Ancestor (5.0, 4.8)
	{199726, 7.9}, -- Unruly Yell (8.0)
	{199674, 15}, -- Wicked Dagger (never seen ready on its own, it's somewhere from 14 to 17)
}
-- A king casts nothing for 4s after each cast
local kingQueue = {
	{200969, cast = 6.1}, -- Call Ancestor
	{199726, cast = 6.5}, -- Unruly Yell
	{199652, cast = 5.1}, -- Sever
	{199674, cast = 5.1}, -- Wicked Dagger
}

local castQueues = { -- mobs that use a cast queue
	[97081] = kingQueue,
	[95843] = kingQueue,
	[97083] = kingQueue,
	[97084] = kingQueue,
	[97202] = { -- Olmyr can't cast Searing Light during Sanctify (next one 7.8-7.9s after Sanctify starts)
		{192158, cast = 7.7}, -- Sanctify
		{192288, cast = 3.1}, -- Searing Light
	},
}

local mobBars = {} -- [GUID] = {[key] = {text, due, missed, timer}}, exists from the pull until we leave combat
local queues = {} -- [GUID] = cast queue
local kingNames = {} -- [GUID] = name
local kingAbilities = {} -- [GUID] = {[key] = true}, abilities taken from the dead kings
local combatStart, combatEnd = 0, 0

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
-- Localization
--

local L = mod:GetLocale()
if L then
	L.custom_on_autotalk = "Autotalk"
	L.custom_on_autotalk_desc = "Instantly selects various gossip options around the dungeon."

	L.fourkings = "The Four Kings"
	L.runecarver = "Valarjar Runecarver"
	L.olmyr = "Olmyr the Enlightened"
	L.solsten = "Solsten"
	L.purifier = "Valarjar Purifier"
	L.thundercaller = "Valarjar Thundercaller"
	L.mystic = "Valarjar Mystic"
	L.aspirant = "Valarjar Aspirant"
	L.drake = "Storm Drake"
	L.marksman = "Valarjar Marksman"
	L.trapper = "Valarjar Trapper"
	L.worg = "Ebonclaw Worg"
	L.sentinel = "Stormforged Sentinel"
	L.Kings = "Ready for talk with %s"
	L.Check = "!kings"
	L.Start = "!pull"
	L.Reply = "I can activate (chat command or leader/assistant use gossip)"
	L.Function = "This function off"
	L.custom_off_multiple_kings = "Disable autotalk with kings (mini-bosses) for activate on chat command group leader"
	L.custom_off_multiple_kings_desc = "Enter |cffff0000!kings|r into the chat to find out if this feature is enabled. Open a dialog window with selected kings (NPC) and wait for the group leader to enter the command |cffff0000!pull|r into the chat to activate all the NPCs at the same time|cffff0000(need disable auto select gossip in other addons)|r|cff00ff00=> CHAT COMMANDS WORK ONLY FOR PARTY LEADER IN GROUP CHAT <=|r"
	L.warmup_trigger1 = "Hyrja... the fury of the storm is yours to command!"
	L.warmup_trigger2= "The Light shines eternal in you, Hyrja!"
end

local Worg = false

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		"custom_on_autotalk",
		"custom_off_multiple_kings",
		"warmup",
		{202285, "SAY"},
		192563, -- Cleansing Flames
		199726, -- Unruly Yell
		200969, -- Call Ancestor
		--199674, -- Wicked Dagger
		{199674, "SAY", "FLASH"},
		199652, -- Sever
		192158, -- Sanctify
		192288, -- Searing Light
		200901, -- Eye of the Storm
		191508, -- Blast of Light
		{198962, "SAY"}, -- Shattered rune
		{215430, "SAY", "FLASH", "PROXIMITY"}, -- Thunderstrike
		198931, -- Healing Light (replaced by Holy Radiance in mythic difficulty)
		198934, -- Rune of Healing
		215433, -- Holy Radiance
		198888, -- Lightning Breath
		199210, -- Penetrating Shot
		199341, -- Bear Trap
		199179, -- Leap for the Throat
		210875, -- Charged Pulse
		{199805, "SAY"}, -- Crackle
		{198745, "DISPEL"}, -- Protective Light
	}, {
		["custom_on_autotalk"] = "general",
		[192563] = L.purifier,
		[199726] = L.fourkings,
		[199674] = L.fourkings,
		[199652] = L.fourkings,
		[200969] = L.fourkings,
		[198962] = L.runecarver,
		[192158] = L.olmyr,
		[200901] = L.solsten,
		[191508] = L.aspirant,
		[215430] = L.thundercaller,
		[198931] = L.mystic,
		[198888] = L.drake,
		[199210] = L.marksman,
		[199341] = L.trapper,
		[199179] = L.worg,
		[210875] = L.sentinel,
	}
end

function mod:OnBossEnable()
	self:RegisterMessage("BigWigs_OnBossEngage", "Disable")
	mobBars, queues = {}, {}

	-- Cleansing Flames, Healing Light, Bear Trap, Charged Pulse
	self:Log("SPELL_CAST_START", "Casts", 192563, 198931, 199341, 210875)
	self:Log("SPELL_CAST_START", "BlastOfLight", 191508)
	self:Log("SPELL_CAST_START", "RuneOfHealing", 198934)
	self:Log("SPELL_CAST_START", "HolyRadiance", 215433)
	self:Log("SPELL_AURA_APPLIED", "MugofMead", 202285)
	self:Log("SPELL_CAST_START", "LightningBreath", 198888)
	self:Log("SPELL_CAST_START", "PenetratingShot", 199210)
	self:Log("SPELL_CAST_START", "WickedDagger", 199674)
	self:Log("SPELL_CAST_START", "UnrulyYell", 199726)
	self:Log("SPELL_CAST_START", "Sever", 199652)
	self:Log("SPELL_CAST_START", "CallAncestor", 200969)
	self:Log("SPELL_AURA_APPLIED", "KingBuff", 199590, 199591, 199592, 199593)
	
	self:Log("SPELL_CAST_START", "SearingLight", 192288)
	self:Log("SPELL_CAST_START", "Sanctify", 192158)
	self:Log("SPELL_CAST_START", "EyeOfTheStorm", 200901)
	--[[ Stormforged Sentinel ]]--
	self:Log("SPELL_CAST_START", "CrackleCast", 199805)
	self:Log("SPELL_AURA_APPLIED", "GroundEffectDamage", 199818) -- Crackle
	self:Log("SPELL_PERIODIC_DAMAGE", "GroundEffectDamage", 199818)
	self:Log("SPELL_PERIODIC_MISSED", "GroundEffectDamage", 199818)
	self:Log("SPELL_AURA_APPLIED", "ProtectiveShield", 198745)

	self:Log("SPELL_CAST_START", "ThunderousBolt", 198595)
	self:Log("SPELL_CAST_SUCCESS", "ThunderstrikeCast", 215430, 198599)
	self:Log("SPELL_AURA_APPLIED", "Thunderstrike", 215430, 198599) -- Tauri: the debuff is 198599
	self:Log("SPELL_AURA_REMOVED", "ThunderstrikeRemoved", 215430, 198599)
	
	self:Log("SPELL_CAST_START", "ValarjarRunecarver", 198962)

	self:Death("KingsDeath",
		97081, -- King Bjorn
		95843, -- King Haldor
		97083, -- King Ranulf
		97084 -- King Tor
	)
	
	self:Death("OlmyrSolstenDeath", 97202, 97219)

	-- pull detection for the first-cast bars
	self:Log("SWING_DAMAGE", "PullDamage", "*")
	self:Log("SWING_MISSED", "PullDamage", "*")
	self:Log("RANGE_DAMAGE", "PullDamage", "*")
	self:Log("RANGE_MISSED", "PullDamage", "*")
	self:Log("SPELL_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_MISSED", "PullDamage", "*")
	self:Log("SPELL_PERIODIC_DAMAGE", "PullDamage", "*")
	self:Death("MobDied", 97068, 99891, 96640, 95842, 95834, 101637)
	self:RegisterEvent("PLAYER_REGEN_DISABLED")
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "OutOfCombat")

	self:RegisterEvent("UNIT_SPELLCAST_START")
	self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	self:RegisterEvent("GOSSIP_SHOW")
	self:RegisterEvent("CHAT_MSG_PARTY_LEADER")
	self:RegisterEvent("CHAT_MSG_RAID_LEADER")
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	self:RegisterMessage("BigWigs_BossComm")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- Per-mob timers: "Spell: name" for the kings, "Spell {mark}" for a marked mob, otherwise "Spell (n)".
-- Packmates casting within 1s of each other share one numbered bar.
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
		local mobId = self:MobId(guid)
		if kings[mobId] then
			return CL.other:format(spell, kingNames[guid])
		elseif mobId == 97202 or mobId == 97219 then -- Olmyr, Solsten: only one of them
			return spell
		end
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
			elseif not used[text] or used[text] - GetTime() < 0.3 then -- unused or over
				if not free or text == ownText then
					free = text
				end
			end
		end
		return free or CL.count:format(spell, 1)
	end

	local function addMob(self, guid)
		mobBars[guid] = {}
		local spells = castQueues[self:MobId(guid)]
		if spells then
			queues[guid] = ns.NewCastQueue(self, spells)
		end
	end

	-- missed = casts lost in a row
	function mod:MobBar(key, guid, length, missed)
		if not mobBars[guid] then addMob(self, guid) end
		local old = removeBar(self, guid, key)
		local due = GetTime() + length
		local text, shared = getText(self, guid, key, due, old and old.text)
		if old and old.text ~= text then
			stopBar(self, key, old.text)
		end
		mobBars[guid][key] = {
			text = text,
			due = due,
			missed = missed or 0,
			timer = self:ScheduleTimer("MobCastMissed", length + GRACE, guid, key),
		}
		if queues[guid] then
			queues[guid]:Start(key, length, text)
		elseif not shared then
			self:CDBar(key, length, text, key)
		end
	end

	-- A cast that comes due while the mob is stunned (or silenced, ...) is lost, but the cooldown keeps
	-- running: the next cast comes a full cooldown after the lost one. No cast seen = show that one.
	function mod:MobCastMissed(guid, key)
		local bar = mobBars[guid] and mobBars[guid][key]
		if not bar then return end
		local queue = queues[guid]
		local late = queue and -(queue:TimeLeft(key) or 0) or GetTime() - bar.due
		if late < GRACE - 0.1 then -- another cast pushed it back
			bar.timer = self:ScheduleTimer("MobCastMissed", GRACE - late, guid, key)
		elseif bar.missed < 3 then
			self:MobBar(key, guid, cooldowns[key] - late, bar.missed + 1)
		else -- probably not fighting anymore
			removeBar(self, guid, key)
			if queue then
				queue:Stop(key)
			end
		end
	end

	function mod:MobCast(key, guid)
		if not mobBars[guid] then addMob(self, guid) end
		if queues[guid] then
			queues[guid]:CastStart(key)
		end
		self:MobBar(key, guid, cooldowns[key])
	end

	-- The mob started another cast: an ability that comes due during it is cast right after it.
	-- The bar stays as it is, it would only be restarted as a very short one.
	function mod:DelayMobBar(key, guid, castTime)
		local bar = mobBars[guid] and mobBars[guid][key]
		local left = bar and bar.due - GetTime()
		if left and left > -1 and left < castTime then
			bar.due = GetTime() + castTime
		end
	end

	-- The mob started another cast: an ability that comes due during it is lost
	function mod:SkipMobCast(key, guid, castTime)
		local bar = mobBars[guid] and mobBars[guid][key]
		local left = bar and bar.due - GetTime()
		if left and left > 0 and left < castTime then
			self:MobBar(key, guid, left + cooldowns[key], bar.missed)
		end
	end

	-- elapsed = how long the mob has been in combat already
	function mod:CheckPull(guid, name, elapsed)
		if not guid or mobBars[guid] then return end
		local mobId = self:MobId(guid)
		local timers = pullTimers[mobId]
		if timers then
			for i = 1, #timers do
				self:MobBar(timers[i][1], guid, timers[i][2] - elapsed)
			end
		elseif kings[mobId] then
			kingNames[guid] = name
			for i = 1, #kingPullTimers do
				local key = kingPullTimers[i][1]
				if kings[mobId] == key or (kingAbilities[guid] and kingAbilities[guid][key]) then
					self:MobBar(key, guid, kingPullTimers[i][2] - elapsed)
				end
			end
		end
	end

	function mod:StopMobBars(guid)
		if not mobBars[guid] then return end
		if queues[guid] then
			queues[guid]:Pause()
		end
		for key in next, cooldowns do
			local bar = removeBar(self, guid, key)
			if bar then
				stopBar(self, key, bar.text)
			end
		end
		-- the entry stays until we leave combat: DoTs of a dead mob must not count as a new pull
	end

	function mod:MobDied(args)
		self:StopMobBars(args.destGUID)
	end

	function mod:OutOfCombat()
		if UnitAffectingCombat("player") then return end -- fires again when we leave combat
		for i = 1, 4 do
			if UnitAffectingCombat("party" .. i) then -- we died or dropped combat: wait for the group
				self:ScheduleTimer("OutOfCombat", 2)
				return
			end
		end
		for guid in next, mobBars do
			self:StopMobBars(guid)
		end
		mobBars, queues = {}, {}
		combatEnd = GetTime()
	end
end

function mod:PullDamage(args)
	if GetTime() - combatEnd < 1 then return end -- the last hits can come after the fight ended
	local inCombat = GetTime() - combatStart
	-- a mob walks to its target first: it hits 1.9-2.8s after it entered combat
	self:CheckPull(args.sourceGUID, args.sourceName, kings[self:MobId(args.sourceGUID)] and inCombat < 3.5 and inCombat or 2)
	self:CheckPull(args.destGUID, args.destName, inCombat < 2 and inCombat or 0)
end

-- The kings start fighting when we enter combat, Sever comes only 1-2s after their first hit: don't wait for it
function mod:PLAYER_REGEN_DISABLED()
	combatStart, combatEnd = GetTime(), 0
	self:ScheduleTimer("CheckKings", 0.5) -- give them time to turn hostile
end

function mod:CheckKings()
	for mobId in next, kings do
		local unit = self:GetUnitIdByGUID(mobId)
		if unit and UnitCanAttack("player", unit) and not UnitIsDead(unit) then
			self:CheckPull(UnitGUID(unit), self:UnitName(unit), GetTime() - combatStart)
		end
	end
end

function mod:StopMobIdBars(mobId)
	for guid in next, mobBars do
		if self:MobId(guid) == mobId then
			self:StopMobBars(guid)
		end
	end
end

function mod:Warmup(_, msg)
	local name = EJ_GetEncounterInfo(1486)
	if msg:find(L.warmup_trigger1, nil, true) then
		mobcount = mobcount + 1
		self:StopBar(191976)
		self:StopMobIdBars(97219) -- Solsten
		if mobcount > 1 then
			self:Bar("warmup", 10, CL.active, 175516)
			self:Message("warmup", "Neutral", "Long", CL.custom_sec:format(CL.spawned:format(name), 10), 175516)
			mobcount = 0
		end
	end
	if msg:find(L.warmup_trigger2, nil, true) then
		mobcount = mobcount + 1
		self:StopMobIdBars(97202) -- Olmyr the Enlightened
		if mobcount > 1 then
			self:Bar("warmup", 10, CL.active, 175516)
			self:Message("warmup", "Neutral", "Long", CL.custom_sec:format(CL.spawned:format(name), 10), 175516)
			mobcount = 0
		end
	end
end

do
	local prev = nil
	local preva = 0
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, spellGUID, spellId)
		if spellId == 199179 and spellGUID ~= prev then
			prev = spellGUID
			self:Message(199179, "Important", "Alarm")
		end
	end
end

function mod:LightningBreath(args)
	self:Message(args.spellId, "Urgent", "Long")
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Solsten
function mod:EyeOfTheStorm(args)
	if self:MobId(args.sourceGUID) ~= 97219 then return end -- Hyrja casts it too
	self:Message(args.spellId, "Urgent", "Long")
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Olmyr the Enlightened
function mod:Sanctify(args)
	self:Message(args.spellId, "Urgent", "Long")
	self:MobCast(args.spellId, args.sourceGUID) -- pushes Searing Light to 7.7s from now
end

function mod:SearingLight(args)
	self:Message(args.spellId, "Urgent", self:Interrupter() and "Alarm", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- The Four Kings: one bar per king, named after the king (two kings can be up at once)
function mod:KingCast(args)
	kingNames[args.sourceGUID] = args.sourceName
	self:MobCast(args.spellId, args.sourceGUID)
end

-- A king got his own ability (spawn) or the one of a king that died
function mod:KingBuff(args)
	local guid, key = args.destGUID, kingBuffs[args.spellId]
	if not kingAbilities[guid] then kingAbilities[guid] = {} end
	kingAbilities[guid][key] = true
	if mobBars[guid] and not mobBars[guid][key] then -- already fighting
		for i = 1, #kingPullTimers do
			if kingPullTimers[i][1] == key then
				self:MobBar(key, guid, kingPullTimers[i][2])
			end
		end
	end
end

function mod:Sever(args)
	self:Message(args.spellId, "Important", "Alarm")
	self:KingCast(args)
end

function mod:CallAncestor(args)
	self:Message(args.spellId, "Info", "Alert")
	self:KingCast(args)
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(198962, name, "Personal", "Alarm")
			self:Say(198962)
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(198962, name, "Info", "Alert")
		end
	end
	function mod:ValarjarRunecarver(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
	end
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if self:Me(guid) then
			prev = t
			self:TargetMessage(199674, name, "Personal", "Alarm")
			self:Say(199674)
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(199674, name, "Info", "Alert")
		end
	end
	function mod:WickedDagger(args)
		self:KingCast(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
	end
end

function mod:UnrulyYell(args)
	self:Message(args.spellId, "Important", "Alarm", CL.other:format(args.spellName, args.sourceName))
	self:KingCast(args)
end

function mod:PenetratingShot(args)
	self:Message(199210, "Important", "Alarm")
end

do
	-- Tauri: Penetrating Shot has no CLEU cast events, only UNIT_SPELLCAST_*
	local seen = {} -- [castGUID] = true, the same cast fires for every unit token (target, nameplate...)
	function mod:UNIT_SPELLCAST_START(_, unit, _, _, spellGUID, spellId)
		if spellId == 199210 and not seen[spellGUID] then
			seen[spellGUID] = true
			self:Message(199210, "Important", "Long")
			local guid = UnitGUID(unit)
			if guid then
				self:MobCast(199210, guid)
			end
		end
	end
end

function mod:Casts(args)
	self:Message(args.spellId, "Important", "Alarm")
end

-- Valarjar Aspirant
function mod:BlastOfLight(args)
	self:Message(args.spellId, "Important", "Alarm")
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Valarjar Mystic
function mod:RuneOfHealing(args)
	self:Message(args.spellId, "Important", "Alarm")
	self:MobCast(args.spellId, args.sourceGUID)
	self:DelayMobBar(215433, args.sourceGUID, 1.6) -- no Holy Radiance during the 1.6s cast
end

function mod:HolyRadiance(args)
	self:Message(args.spellId, "Important", "Alarm")
	self:MobCast(args.spellId, args.sourceGUID)
	self:DelayMobBar(198934, args.sourceGUID, 2.5) -- no Rune of Healing during the 2.5s cast
end

-- Valarjar Thundercaller
function mod:ThunderstrikeCast(args)
	self:MobCast(215430, args.sourceGUID)
end

function mod:ThunderousBolt(args)
	self:SkipMobCast(215430, args.sourceGUID, 1.3) -- Tauri: no Thunderstrike when it comes due during the 1.35s cast
end

do
	local function printTarget(self, name, guid)
		if self:Me(guid) then
			self:Message(199805, "Urgent", "Warning", CL.you:format(self:SpellName(199805)))
			self:Say(199805)
		end
	end

	function mod:CrackleCast(args)
		self:GetUnitTarget(printTarget, 0.1, args.sourceGUID)
	end
end

function mod:ProtectiveShield(args)
	self:Message(args.spellId, "Attention", self:Dispeller("magic", true, args.spellId) and "Info", CL.on:format(self:SpellName(182405), args.sourceName)) -- Shield
end

function mod:Thunderstrike(args)
	if self:Me(args.destGUID) then
		local _, _, duration = self:UnitDebuff("player", args.spellId) -- Random lengths
		self:SayCountdown(215430, duration, 8, 2)
		self:Bar(215430, duration or 3)
		self:OpenProximity(215430, 8)
		self:Say(215430)
		self:Flash(215430)
		self:TargetMessage(215430, args.destName, "Personal", "Warning")
	else
		self:TargetMessage(215430, args.destName, "Personal", "Warning")
	end
end

function mod:ThunderstrikeRemoved(args)
	if self:Me(args.destGUID) then
		self:CloseProximity(215430)
	end
end

do
	local prev = 0
	function mod:GroundEffectDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 1.5 then
				prev = t
				self:Message(199805, "Personal", "Alert", CL.underyou:format(args.spellName))
			end
		end
	end
end


function mod:MugofMead(args)
	if self:Me(args.destGUID) then
		self:Say(202285)
	end
	self:Message(202285, "Positive", "Info", CL.on:format(self:SpellName(202285), self:ColorName(args.sourceName)))
end

local function sendChatMessage(msg, english)
	local inInstance, instanceType = IsInInstance()
	if inInstance and instanceType == "raid" then
		BigWigsLoader.SendChatMessage(english and ("[LittleWigs] %s / %s"):format(msg, english) or ("[LittleWigs] %s"):format(msg), IsInGroup(2) and "INSTANCE_CHAT" or "RAID")
	elseif IsInGroup() then
		BigWigsLoader.SendChatMessage(english and ("[LittleWigs] %s / %s"):format(msg, english) or ("[LittleWigs] %s"):format(msg), IsInGroup(2) and "INSTANCE_CHAT" or "PARTY")
	end
end

function mod:CHAT_MSG_PARTY_LEADER(_, msg, _, _, _, target)
	if msg:find(L.Start) and self:GetOption("custom_off_multiple_kings") then
		SelectGossipOption(1, "", true)
		SelectGossipOption(1)
	elseif msg:find(L.Check) and self:GetOption("custom_off_multiple_kings") then
		sendChatMessage(L.Reply)
	elseif msg:find(L.Check) and not self:GetOption("custom_off_multiple_kings") then
		sendChatMessage(L.Function)
	end
end

function mod:CHAT_MSG_RAID_LEADER(_, msg, _, _, _, target)
	if msg:find(L.Start) and self:GetOption("custom_off_multiple_kings") then
		SelectGossipOption(1, "", true)
		SelectGossipOption(1)
	elseif msg:find(L.Check) and self:GetOption("custom_off_multiple_kings") then
		sendChatMessage(L.Reply)
	elseif msg:find(L.Check) and not self:GetOption("custom_off_multiple_kings") then
		sendChatMessage(L.Function)
	end
end

hooksecurefunc("GossipTitleButton_OnClick", function()
	if UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") then
		mod:Sync("kings")
	end
end)

function mod:BigWigs_BossComm(_, msg, data, sender)
	if msg == "kings" and GetGossipOptions() then
		SelectGossipOption(1, "", true)
		SelectGossipOption(1)
	end
end

do
	local autoTalk = {
		[97081] = true, -- King Bjorn
		[95843] = true, -- King Haldor
		[97083] = true, -- King Ranulf
		[97084] = true, -- King Tor
	}

	function mod:GOSSIP_SHOW()
		local mobId = self:MobId(UnitGUID("npc"))
		if self:GetOption("custom_on_autotalk") and not self:GetOption("custom_off_multiple_kings") and autoTalk[mobId] then
			if GetGossipOptions() then
				SelectGossipOption(1)
			end
		elseif GetGossipOptions() and self:GetOption("custom_off_multiple_kings") and autoTalk[mobId] then
			sendChatMessage(L.Kings:format(self:UnitName("target")))
			if UnitIsGroupLeader("player") then
local btn = CreateFrame("Button", nil, GossipFrame, "UIPanelButtonTemplate")
btn:SetPoint("TOPLEFT", 0, -12)
btn:SetSize(100, 40)
btn:SetText("Ready check")
btn:SetScript("OnClick", function(self, button, down)
    DoReadyCheck()
end)
btn:RegisterForClicks("AnyDown")

local pullBtn = CreateFrame("Button", "!pull", GossipFrame, "UIPanelButtonTemplate")
pullBtn:SetSize(100, 40)
pullBtn:SetPoint("TOPRIGHT", 0, -12)
pullBtn:SetText("!pull")
pullBtn:SetScript("OnClick", function(self, button, down)
    SendChatMessage("!pull", "PARTY")
    btn:Hide()
    pullBtn:Hide()
	CloseGossip()
end)
pullBtn:RegisterForClicks("AnyDown")
--pullBtn.text:SetPoint("CENTER")
--pullBtn.text:SetText("!pull")
			end
		end
	end
end

function mod:KingsDeath(args)
	self:MobDied(args) -- stop this king's bars
	local GodKingSkovaldMod = BigWigs:GetBossModule("God-King Skovald", true)
	if GodKingSkovaldMod then
		GodKingSkovaldMod:Enable()
	end
end

function mod:OlmyrSolstenDeath(args)
	local mobId = self:MobId(args.destGUID)
	mobcount = mobcount + 1
	if mobcount > 1 then
		self:Bar("warmup", 10, CL.active, 175516)
	end
	self:MobDied(args)
	if mobId == 97219 then
		self:StopBar(191976)
	end
end
