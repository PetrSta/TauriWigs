
--------------------------------------------------------------------------------
-- TODO List:
-- - We shouldn't start timers which would end in Submerged Phase

--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Helya", 1492, 1663)
if not mod then return end
mod:RegisterEnableMob(96759)
mod.engageId = 1824
--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.destructor_tentacle = -12364
	L.destructor_tentacle_desc = -12366
	L.destructor_tentacle_icon = "inv_misc_monsterhorn_03"
end

--------------------------------------------------------------------------------
-- Locals
--

local submergedCount = 0 -- 0 = stage 1
local tentacleCount = 0
local tentacleDeaths = 0
local seen = {}

-- Tauri: time from the nth Destructor Tentacle (0 = pull) to the next one. It varies and no other cast explains it.
local tentacleTimers = {[0] = 32.5, 33.7, 33.1, 34.4, 35} -- 32.7 and 33.9, then one kill: 33.8, 33.2, 34.4, 35.0

-- Tauri: an ability that comes due during another cast is cast after it, see LittleWigs/CastQueue.lua
local timers = ns.NewCastQueue(mod, {
	{227233, cast = 7.8}, -- Corrupted Bellow, Tauri: 3.6 cast + 3s channel, Torrent 7.8 after its start
	{202088, cast = 4.1}, -- Brackwater Barrage, Tauri: 4.0-4.2 cast, a delayed Taint came 4.2 after its start
	{198495, cast = 2, delays = {[197262] = 5.1}}, -- Torrent, Tauri: 2s cast, a delayed Taint came 5.2-5.3 after its start
	{197262}, -- Taint of the Sea, instant
})

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		"warmup",
		{197262, "SAY"}, -- Taint of the Sea
		202088, -- Brackwater Barrage
		"destructor_tentacle", -- Destructor Tentacle
		185539, -- Rapid Rupture
		"stages",
		196947, -- Submerged
		198495, -- Torrent
		227233, -- Corrupted Below
	}, {
		[197262] = -12358, -- Phase 1
		[196947] = -12367, -- Phase 2
	}
end

function mod:OnBossEnable()
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1") -- Taint of the Sea has no SPELL_CAST_SUCCESS on Tauri
	self:Log("SPELL_AURA_APPLIED", "TaintOfTheSea", 197262)
	self:Log("SPELL_AURA_REFRESH", "TaintOfTheSea", 197262) -- cast again on the same player (always when solo)
	self:Log("SPELL_AURA_REMOVED", "TaintOfTheSeaRemoved", 197262)
	self:Log("SPELL_AURA_APPLIED", "RapidRupture", 185539)
	self:Log("SPELL_AURA_APPLIED", "Submerged", 196947)
	self:Log("SPELL_AURA_REMOVED", "SubmergedRemoved", 196947)
	self:Log("SPELL_CAST_START", "Torrent", 198495)
	self:Log("SPELL_INTERRUPT", "TorrentInterrupted", "*")
	self:Log("SPELL_CAST_START", "CorruptedBellow", 227233)
	self:Log("SPELL_CAST_START", "BrackwaterBarrage", 202088)

	self:RegisterEvent("CHAT_MSG_RAID_BOSS_EMOTE")
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
end

function mod:OnEngage()
	submergedCount = 0
	tentacleCount = 0
	tentacleDeaths = 0
	timers:Reset()
	self:StopBar(CL.active) -- warmup

	timers:Start(197262, 5.6) -- Taint of the Sea, Tauri: 5.7, 5.9
	self:CDBar("destructor_tentacle", tentacleTimers[0], L.destructor_tentacle, L.destructor_tentacle_icon)
	if not self:Normal() then
		timers:Start(202088, 19.9) -- Brackwater Barrage, Tauri: 20.0
	end

	-- check on IEEU for changes since IEEU fires before tentacle death events, so they don't have a boss token anymore :\
	wipe(seen)
	self:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", "CheckTentacles")
	self:UnregisterEvent("CHAT_MSG_MONSTER_YELL")
end

--------------------------------------------------------------------------------
-- Event Handlers
--
function mod:Warmup(event, msg)
	-- Tauri: the encounter starts 1.1s after this yell (12.5 on retail)
	self:CDBar("warmup", 1.1, CL.active, "spell_nature_wispsplode")
	self:UnregisterEvent("CHAT_MSG_MONSTER_YELL")
end


do
	function mod:CheckTentacles()
		local bosses = {}
		for i = 1, 5 do
			local guid = UnitGUID(("boss%d"):format(i))
			if guid then
				bosses[guid] = true
			end
		end
		for guid in next, seen do
			if not bosses[guid] and self:MobId(guid) ~= 96759 then
				tentacleDeaths = tentacleDeaths + 1
				if tentacleDeaths < 7 then
					self:Message("stages", "Neutral", "Info", CL.mob_remaining:format(self:SpellName(201178), 6 - tentacleDeaths), false) -- 201178 = Tentacle
				end
			end
			seen[guid] = nil
		end
		seen = bosses
	end
end

function mod:CHAT_MSG_RAID_BOSS_EMOTE(_, msg) -- Destructor Tentacle
	if msg:find("inv_misc_monsterhorn_03", nil, true) then -- |TInterface\\Icons\\inv_misc_monsterhorn_03.blp:20|t A %s emerges!#Destructor Tentacle###Destructor Tentacle
		self:Message("destructor_tentacle", "Attention", self:Tank() and "Warning", CL.spawned:format(self:SpellName(L.destructor_tentacle)), L.destructor_tentacle_icon)
		tentacleCount = tentacleCount + 1
		self:CDBar("destructor_tentacle", tentacleTimers[tentacleCount] or 33.1, L.destructor_tentacle, L.destructor_tentacle_icon)
	end
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 197262 then -- Taint of the Sea
		-- Tauri: 12.0-12.1 in stage 1, 21.9-22.9 in stage 2 (20, always delayed by Torrent)
		timers:Start(spellId, submergedCount == 0 and 12 or 20)
	end
end

function mod:TaintOfTheSea(args)
	self:TargetMessage(args.spellId, args.destName, "Attention", "Alert", nil, nil, self:Dispeller("magic"))
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		self:CancelSayCountdown(args.spellId) -- refreshed
		self:SayCountdown(args.spellId, 21, nil, 3)
	end
	self:TargetBar(args.spellId, 21, args.destName)
end

function mod:TaintOfTheSeaRemoved(args)
	if self:Me(args.destGUID) then
		self:CancelSayCountdown(args.spellId)
	end
	self:StopBar(args.spellId, args.destName)
end

function mod:RapidRupture(args)
	if self:Me(args.destGUID) then
		self:Message(args.spellId, "Personal", "Warning", CL.you:format(args.spellName))
	end
end

function mod:Submerged(args)
	submergedCount = submergedCount + 1
	self:StopBar(L.destructor_tentacle) -- Destructor Tentacle
	timers:Pause() -- all the other timers
	self:UnregisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")

	self:Message(args.spellId, "Neutral", "Info")
	self:Bar(args.spellId, 15)
end

function mod:SubmergedRemoved(args)
	self:Message(args.spellId, "Neutral", "Info", CL.over:format(args.spellName))
	-- Tauri: everything comes about 6s later after the first Submerged
	local first = submergedCount == 1
	timers:Start(197262, first and 11.9 or 5.1) -- Taint of the Sea, Tauri: 12.0, then 5.1-5.5
	timers:Start(227233, first and 21.1 or 14.9) -- Corrupted Bellow, Tauri: 21.2, then 15.0
	timers:Start(198495, first and 28.9 or 22.7) -- Torrent, Tauri: 29.0, then 22.8, right after the first Corrupted Bellow
	self:CDBar(args.spellId, first and 75 or 69, nil, "spell_nature_wispsplode") -- next Submerged, Tauri: 75.3, then 69.2
end

function mod:Torrent(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 9.2) -- Tauri: 9.3 (more when delayed by Corrupted Bellow)
	self:Message(args.spellId, "Important", "Warning", CL.casting:format(args.spellName))
end

function mod:TorrentInterrupted(args)
	if args.extraSpellId ~= 198495 then return end
	-- Tauri: a Taint of the Sea that was waiting for this Torrent never came (05.12 log): show the one after it
	local left = timers:TimeLeft(197262)
	if left and left < 5.1 then
		timers:Start(197262, left + 20)
	end
end

function mod:CorruptedBellow(args)
	self:Message(args.spellId, "Urgent", "Alarm")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 22) -- Tauri: 22.1
end

function mod:BrackwaterBarrage(args)
	self:Message(args.spellId, "Urgent", "Alarm")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 22.9) -- Tauri: 23.0-23.1
end
