--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Eye of Azshara Trash", 1456)
if not mod then return end
mod.displayName = CL.trash
mod:RegisterEnableMob(
	95947, -- Mak'rana Hardshell
	91786, -- Gritslime Snail
	100216, -- Hatecoil Wrangler
	91783, -- Hatecoil Stormweaver
	91782, -- Hatecoil Crusher
	98173, -- Mystic Ssa'veh
	95861, -- Hatecoil Oracle
	91790, -- Mak'rana Siltwalker
	97173, -- Restless Tides
	97171, -- Hatecoil Arcanist
	91787, -- Cove Seagull
	100248, 100249, 100250, 98173 -- Ritualist Lesha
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

-- Tauri: {spell, first cast after the mob entered combat (2s before its own first hit, see PullDamage)}
-- Hatecoil Stormweaver's first Storm has no bar: 2.7s after the pull twice, but 10.3s and 43.3s in a pack
local pullTimers = {
	[91782] = {{195129, 10}}, -- Hatecoil Crusher: Thundering Stomp (10.1)
	[91783] = {{195109, 23.9}}, -- Hatecoil Stormweaver: Arc Lightning (24.0, 24.4, 25.4, waits for a Lightning Blast)
	[91786] = {{195473, 3.8}}, -- Gritslime Snail: Abrasive Slime (3.9; 4.4 from the start of combat)
	[91790] = {{196127, 6.5}}, -- Mak'rana Siltwalker: Spray Sand (6.5; 6.9 from the start of combat)
	[95861] = {{195046, 14.8}}, -- Hatecoil Oracle: Rejuvenating Waters (14.8, 15.5)
	[95947] = {{196175, 8.8}}, -- Mak'rana Hardshell: Armorshell (8.9, 9.0)
	[97171] = {{197105, 10.4}, {196027, 12}}, -- Hatecoil Arcanist: Polymorph: Fish (10.4), Aqua Spout (12.0, right after it)
	[98173] = {{196870, 7}, {192706, 14}}, -- Mystic Ssa'veh: Storm (7.9), Arcane Bomb (14.9)
	[100248] = {{196027, 7}, {192706, 28}}, -- Ritualist Lesha: Aqua Spout (7.9), Arcane Bomb (28.8)
	[100249] = {{197105, 7}, {192706, 29}}, -- Channeler Varisz: Polymorph: Fish (8.0), Arcane Bomb (29.8)
	[100250] = {{196515, 7}, {192706, 29}}, -- Binder Ashioi: Magic Binding (7.8), Arcane Bomb (30.1)
}

-- Tauri: cooldowns per mob, the same spell differs between them. A cast that comes due during another cast of the
-- mob waits for it, so most recorded intervals are a bit longer.
local cooldowns = {
	[91782] = {[195129] = 18}, -- Thundering Stomp (18.0)
	[91783] = {
		[195109] = 23.9, -- Arc Lightning (24.0, 24.0, 25.7; once 99.4 = 4 cycles with 3 casts lost)
		[196870] = 30, -- Storm (30.9-32.5)
	},
	[91786] = {[195473] = 8}, -- Abrasive Slime (8.0-8.1)
	[91790] = {[196127] = 14}, -- Spray Sand (14.0-14.2)
	[95861] = {[195046] = 15}, -- Rejuvenating Waters (15.0-15.1)
	[95947] = {[196175] = 18}, -- Armorshell (18.0-18.1)
	[97171] = {
		[197105] = 17, -- Polymorph: Fish (17.1-17.2)
		[196027] = 24.5, -- Aqua Spout (25.0; 26.4 after a Polymorph)
	},
	[98173] = {
		[196870] = 36, -- Storm (36.8, 36.7, 37.0; 39.9 when the cast was interrupted; 19.7, 20.2 when the channel was, see MobInterrupted)
		[192706] = 20, -- Arcane Bomb (20.0, 20.1; 25.5, 26.3, 36.9 when it waited for a Storm)
	},
	[100248] = {
		[196027] = 18, -- Aqua Spout (18.2-20.5)
		[192706] = 18, -- Arcane Bomb (20.2-20.5, always right after an Aqua Spout: the real value is between 15.3 and 20.2)
	},
	[100249] = {
		[197105] = 19, -- Polymorph: Fish (19.4-20.3)
		[192706] = 39, -- Arcane Bomb (39.1-39.6)
	},
	[100250] = {
		[196515] = 18, -- Magic Binding (18.3-19.2)
		[192706] = 37, -- Arcane Bomb (37.3-37.5)
	},
}

local castTimes = { -- until the mob can cast again
	[192706] = 2.1, -- Arcane Bomb
	[195046] = 4, -- Rejuvenating Waters
	[195109] = 2.5, -- Arc Lightning
	[195129] = 3.1, -- Thundering Stomp
	[196027] = 2.5, -- Aqua Spout
	[196515] = 3.1, -- Magic Binding
	[196870] = 13.7, -- Storm, 12s of it channeled
	[197105] = 1.6, -- Polymorph: Fish
}

local uniqueMobs = { -- only one of them: no number in the bar text
	[98173] = true, -- Mystic Ssa'veh
	[100248] = true, -- Ritualist Lesha
	[100249] = true, -- Channeler Varisz
	[100250] = true, -- Binder Ashioi
}

local mobBars = {} -- [GUID] = {[key] = {text, due, base, missed, timer}}, exists from the pull until we leave combat

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.hardshell = "Mak'rana Hardshell"
	L.gritslime = "Gritslime Snail"
	L.wrangler = "Hatecoil Wrangler"
	L.stormweaver = "Hatecoil Stormweaver"
	L.crusher = "Hatecoil Crusher"
	L.oracle = "Hatecoil Oracle"
	L.siltwalker = "Mak'rana Siltwalker"
	L.tides = "Restless Tides"
	L.CoveSeagull = "Cove Seagull"
	L.arcanist = "Hatecoil Arcanist"
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		191797,  -- Winds
		196175, -- Armorshell
		--[[ Gritslime Snail ]]--
		195473, -- Abrasive Slime

		--[[ Hatecoil Wrangler ]]--
		225089, -- Lightning Prod

		--[[ Hatecoil Stormweaver & Mystic Ssa'veh ]]--
		196870, -- Storm
		195109, -- Arc Lightning

		--[[ Hatecoil Crusher ]]--
		195129, -- Thundering Stomp

		--[[ Hatecoil Oracle ]]--
		195046, -- Rejuvenating Waters

		--[[ Mak'rana Siltwalker ]]--
		196127, -- Spray Sand

		--[[ Restless Tides ]]--
		195284, -- Undertow
		
		--[[ Cove Seagull ]]--
		{195561, "SAY"}, -- Blinding Peck

		--[[ Hatecoil Arcanist & Ritualist Lesha ]]--
		196027, -- Aqua Spout
		{197105, "SAY"}, -- Polymorph: Fish
		{192706, "SAY", "ICON"}, -- Arcane Bomb
		196515, -- Magic Binding
		
	}, {
		[196175] = L.hardshell,
		[195473] = L.gritslime,
		[225089] = L.wrangler,
		[196870] = L.stormweaver,
		[195129] = L.crusher,
		[195046] = L.oracle,
		[196127] = L.siltwalker,
		[195284] = L.tides,
		[195561] = L.CoveSeagull,
		[196027] = L.arcanist
	}
end

function mod:OnBossEnable()
	self:RegisterMessage("BigWigs_OnBossEngage", "Disable")
	mobBars = {}

	-- pull detection for the first-cast bars
	self:Log("SWING_DAMAGE", "PullDamage", "*")
	self:Log("SWING_MISSED", "PullDamage", "*")
	self:Log("RANGE_DAMAGE", "PullDamage", "*")
	self:Log("RANGE_MISSED", "PullDamage", "*")
	self:Log("SPELL_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_MISSED", "PullDamage", "*")
	self:Log("SPELL_PERIODIC_DAMAGE", "PullDamage", "*")
	self:Log("SPELL_CAST_START", "Filler", 195037, 195108, 196028, 196516) -- Arcane Bolt, Lightning Blast, Arcane Rebound, Lightning Blast
	self:Log("SPELL_CAST_START", "MightySlam", 195172)
	self:Log("SPELL_INTERRUPT", "Interrupted", "*")
	self:Log("SPELL_AURA_REMOVED", "StormRemoved", 196870)
	self:Death("MobDied", 91782, 91783, 91786, 91790, 95861, 95947, 97171, 98173, 100248, 100249, 100250)

	self:Log("SPELL_AURA_APPLIED", "Winds", 191797)
	self:Log("SPELL_CAST_START", "Armorshell", 196175)
	self:Log("SPELL_CAST_START", "AbrasiveSlime", 195473)
	self:Log("SPELL_CAST_START", "LightningProd", 225089, 197141) -- 197141 on Tauri
	self:Log("SPELL_CAST_START", "Storm", 196870)
	self:Log("SPELL_CAST_START", "ArcLightning", 195109)
	self:Log("SPELL_CAST_START", "ThunderingStomp", 195129)
	self:Log("SPELL_CAST_START", "RejuvenatingWaters", 195046)
	self:Log("SPELL_CAST_START", "SpraySand", 196127)
	self:Log("SPELL_CAST_START", "Undertow", 195284)
	self:Log("SPELL_CAST_START", "AquaSpout", 196027)
	self:Log("SPELL_AURA_APPLIED", "PolymorphFish", 197105)
	self:Log("SPELL_CAST_START", "PolymorphFishCast", 197105)
	self:Log("SPELL_CAST_START", "ArcaneBomb", 192706)
	self:Log("SPELL_AURA_APPLIED", "ArcaneBombApplied", 192706)
	self:Log("SPELL_AURA_REMOVED", "ArcaneBombRemoved", 192706)
	self:Log("SPELL_AURA_APPLIED", "BlindingPeck", 195561)
	self:Log("SPELL_CAST_START", "MagicBinding", 196515)
	self:RegisterEvent("PLAYER_REGEN_ENABLED", "OutOfCombat")
end

--------------------------------------------------------------------------------
-- Event Handlers
--

-- Per-mob timers: "Spell {mark}" for a marked mob, otherwise "Spell (n)". Packmates casting within
-- 1s of each other share one numbered bar.
do
	local grace = 3 -- longest time the cast can come after the bar ended (a filler that started just before it is 2.5s)
	-- A bar shorter than this is not shown: a bar replaced by a new very short one is distracting, so the
	-- old one ends a bit early instead (like CastQueue.lua does for the bosses)
	local MIN_LENGTH = 5
	local MIN_CHANGE = 1 -- a bar on screen is not moved by less than this
	-- Arc Lightning: a Stormweaver can go 100s without casting it (Lightning Blast instead), with no stun.
	-- A lost cast doesn't roll over to the next cycle, the bar comes back with its next cast.
	local noRollOver = {[195109] = true}

	-- guid: that mob's own bar doesn't count as another mob using the text
	local function stopBar(self, key, text, guid)
		local now = GetTime()
		for mob, bars in next, mobBars do
			local bar = bars[key]
			if mob ~= guid and bar and bar.text == text and bar.due > now then return end -- another mob still uses it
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

	-- returns the bar text and true when another mob's bar already shows this cast
	local function getText(self, guid, key, due, ownText)
		local spell = self:SpellName(key)
		local unit = self:GetUnitIdByGUID(guid)
		local raidIndex = unit and GetRaidTargetIndex(unit)
		if raidIndex and raidIndex > 0 then
			return CL.other:format(spell, mark["{rt" .. raidIndex .. "}"])
		end

		local used = {} -- [text] = when the bar of another mob ends
		local shown = {} -- [text] = when the bar on screen ends
		for _, bars in next, mobBars do
			local bar = bars[key] -- our own bar was removed already
			if bar then
				used[bar.text] = math.max(bar.due, used[bar.text] or 0)
				if bar.ends then
					shown[bar.text] = bar.ends
				end
			end
		end
		local free
		for i = uniqueMobs[self:MobId(guid)] and 0 or 1, 8 do
			local text = i == 0 and spell or CL.count:format(spell, i)
			if shown[text] and math.abs(shown[text] - due) < 1 then
				return text, true
			elseif not used[text] or used[text] < GetTime() then -- unused or ended
				if not free or text == ownText then
					free = text
				end
			end
		end
		return free or CL.count:format(spell, 1)
	end

	-- missed = casts lost in a row, base = when the cast was due before another cast delayed it
	function mod:MobBar(key, guid, length, missed, base)
		if not mobBars[guid] then mobBars[guid] = {} end
		local old = removeBar(self, guid, key)
		local due = GetTime() + length
		local text, shared = getText(self, guid, key, due, old and old.text)
		local show = not shared and length >= MIN_LENGTH
		if old and old.text ~= text then
			stopBar(self, key, old.text)
		elseif old and old.ends and not shared and not show then
			stopBar(self, key, text) -- it would only come back as a very short bar
		end
		mobBars[guid][key] = {
			text = text,
			due = due,
			ends = (shared or show) and due or nil, -- when the bar on screen ends, nil = no bar
			base = base,
			missed = missed or 0,
			timer = self:ScheduleTimer("MobCastMissed", length + grace, guid, key),
		}
		if show then
			self:CDBar(key, length, text, key)
		end
	end

	-- The cast is now expected at `due`: the bar on screen is only restarted when that is worth it
	local function moveBar(self, guid, key, due, base)
		local bar = mobBars[guid][key]
		local now = GetTime()
		if not bar.ends or math.abs(due - bar.ends) >= MIN_CHANGE then
			if due - now >= MIN_LENGTH then
				self:MobBar(key, guid, due - now, bar.missed, base)
				return
			elseif bar.ends and due < bar.ends then -- sooner, but too soon for a bar
				stopBar(self, key, bar.text, guid)
				bar.ends = nil
			end
		end
		-- the bar stays as it is: it ends a bit early, or there is none
		bar.due, bar.base = due, base
		self:CancelTimer(bar.timer)
		bar.timer = self:ScheduleTimer("MobCastMissed", due - now + grace, guid, key)
	end

	-- A cast that comes due while the mob is stunned (or silenced, ...) is lost, but the cooldown keeps
	-- running: the next cast comes a full cooldown after the lost one. No cast seen = show that one.
	function mod:MobCastMissed(guid, key)
		local bar = mobBars[guid] and mobBars[guid][key]
		if not bar then return end
		if noRollOver[key] then
			removeBar(self, guid, key)
		elseif bar.missed < 3 then
			self:MobBar(key, guid, bar.due + cooldowns[self:MobId(guid)][key] - GetTime(), bar.missed + 1)
		else -- probably not fighting anymore
			removeBar(self, guid, key)
		end
	end

	-- The mob started a cast: its other abilities that come due before the end are cast right after it
	local function delayBars(self, guid, castTime, castKey)
		if not mobBars[guid] then return end
		for key in next, cooldowns[self:MobId(guid)] do
			local bar = mobBars[guid][key]
			local left = bar and bar.due - GetTime()
			-- Filler instead of an ability that is due: that cast is lost. Another ability instead: it is next.
			if left and key ~= castKey and left < castTime and (castKey or left > (bar.base and 0.3 or 0)) then
				moveBar(self, guid, key, GetTime() + castTime, bar.base or bar.due)
			end
		end
	end

	function mod:MobCast(key, guid)
		local cds = cooldowns[self:MobId(guid)]
		if not cds or not cds[key] then return end
		self:MobBar(key, guid, cds[key])
		if castTimes[key] then
			delayBars(self, guid, castTimes[key], key)
		end
	end

	function mod:Filler(args)
		self:CheckPull(args.sourceGUID)
		delayBars(self, args.sourceGUID, 2.5)
	end

	function mod:MightySlam(args) -- Hatecoil Crusher
		delayBars(self, args.sourceGUID, 2.5, args.spellId)
	end

	-- The cast that delayed the other abilities is over early
	-- channel = the mob was channeling it (its aura was removed), not still casting it
	function mod:MobInterrupted(guid, spellId, channel)
		if not mobBars[guid] then return end
		local now = GetTime()
		for key in next, cooldowns[self:MobId(guid)] do
			local bar = mobBars[guid][key]
			if bar and bar.base and bar.base > now then
				moveBar(self, guid, key, bar.base)
			end
		end
		-- Mystic Ssa'veh: a Storm stopped during the channel comes back ~18s sooner (19.7, 20.2 after the last one).
		-- Interrupted during the 1.5s cast, it keeps its full cooldown (39.9).
		if channel and spellId == 196870 and self:MobId(guid) == 98173 then
			local bar = mobBars[guid][spellId]
			if bar and bar.due - now > 24 then -- not at the end of the channel
				moveBar(self, guid, spellId, bar.due - 18)
			end
		end
	end

	-- elapsed = how long the mob has been in combat already
	function mod:CheckPull(guid, elapsed)
		if not guid or mobBars[guid] then return end
		local timers = pullTimers[self:MobId(guid)]
		if timers then
			for i = 1, #timers do
				self:MobBar(timers[i][1], guid, timers[i][2] - (elapsed or 0))
			end
		end
	end

	function mod:MobDied(args)
		local guid = args.destGUID
		if not mobBars[guid] then return end
		for key in next, cooldowns[self:MobId(guid)] do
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
		mobBars = {}
	end
end

function mod:PullDamage(args)
	self:CheckPull(args.sourceGUID, 2) -- walked to its target first (first swing 1.9-2.5s after the pull)
	self:CheckPull(args.destGUID)
end

function mod:Interrupted(args)
	self:MobInterrupted(args.destGUID, args.extraSpellId)
end

function mod:StormRemoved(args)
	self:MobInterrupted(args.destGUID, args.spellId, true)
end

function mod:MagicBinding(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

do
	-- Tauri: every ~90s, every ~30s after King Deepbeard is dead; detect the mode from the last interval
	local prev, fast = 0, false
	function mod:Winds(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev < 45 then
				fast = true
			elseif t-prev > 75 then
				fast = false
			end
			prev = t
			self:Message(191797, "Attention", "Alarm")
			self:CDBar(191797, fast and 29 or 88)
		end
	end
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if t-prev > 0.3 then
			prev = t
			self:TargetMessage(192706, name, "Attention", "Alarm")
		end
	end
	function mod:ArcaneBombApplied(args)
		local t = GetTime()
		self:PrimaryIcon(192706, args.destName)
		if self:Me(args.destGUID) then
			prev = t
			self:Say(args.spellId)
			self:TargetMessage(args.spellId, args.destName, "Personal", "Warning")
			local _, _, duration = self:UnitDebuff("player", args.spellId)
			self:SayCountdown(args.spellId, duration, 8, 5)
			self:TargetBar(args.spellId, duration, args.destName)
		else
			self:TargetMessage(args.spellId, args.destName, "Attention", "Long")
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

function mod:ArcaneBomb(args)
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:PolymorphFishCast(args)
	self:Message(args.spellId, "Attention", "Long", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Gritslime Snail
function mod:AbrasiveSlime(args)
	self:Message(args.spellId, "Attention", "Long", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Hatecoil Wrangler
function mod:LightningProd(args)
	self:Message(225089, "Urgent", "Warning", CL.casting:format(args.spellName))
end

-- Hatecoil Stormweaver
function mod:Storm(args)
	self:Message(args.spellId, "Attention", "Long", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:ArcLightning(args)
	self:Message(args.spellId, "Attention", "Alarm", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Hatecoil Crusher
function mod:ThunderingStomp(args)
	self:Message(args.spellId, "Important", self:Interrupter() and "Warning" or "Info", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Hatecoil Oracle
function mod:RejuvenatingWaters(args)
	self:Message(args.spellId, "Attention", self:Interrupter() and "Alarm", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Mak'rana Siltwalker
function mod:SpraySand(args)
	self:Message(args.spellId, "Attention", "Long", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Mak'rana Hardshell
function mod:Armorshell(args)
	self:Message(args.spellId, "Attention", "Alert", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

-- Restless Tides
function mod:Undertow(args)
	self:Message(args.spellId, "Attention", "Long", CL.casting:format(args.spellName))
end

-- Hatecoil Arcanist

function mod:AquaSpout(args)
	self:Message(args.spellId, "Attention", "Alarm", CL.casting:format(args.spellName))
	self:MobCast(args.spellId, args.sourceGUID)
end

function mod:BlindingPeck(args)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
	end
	self:TargetMessage(args.spellId, args.destName, "Attention", "Info", self:SpellName(args.spellId))
end

function mod:PolymorphFish(args)
	if self:Dispeller("magic") then
		self:TargetMessage(args.spellId, args.destName, "Attention", "Info", self:SpellName(118), nil, true) -- 118 is Polymorph, which is shorter than "Polymorph: Fish"
	elseif self:Me(args.destGUID) then
		self:TargetMessage(args.spellId, args.destName, "Attention", "Info", self:SpellName(118), nil, true)
		self:Say(args.spellId)
	end
end