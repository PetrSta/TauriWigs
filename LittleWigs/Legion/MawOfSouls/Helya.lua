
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
-- Locals
--

local Torrent = 0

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

local firstTorrent = nil
local tentacleDeaths = 0
local seen = {}

-- Tauri: in stage 2 Torrent can't start while Corrupted Bellow is being cast, it is
-- then cast right after it, see LittleWigs/CastQueue.lua
local timers = ns.NewCastQueue(mod, {
	{227233, cast = 7.8}, -- Corrupted Bellow, Tauri: 3.6 cast + 3s channel, Torrent 7.8 after its start
	{198495, cast = 2}, -- Torrent, Tauri: 2s cast (usually interrupted)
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
	self:Log("SPELL_AURA_APPLIED", "TaintOfTheSea", 197262)
	self:Log("SPELL_AURA_REMOVED", "TaintOfTheSeaRemoved", 197262)
	self:Log("SPELL_AURA_APPLIED", "RapidRupture", 185539)
	self:Log("SPELL_AURA_APPLIED", "Submerged", 196947)
	self:Log("SPELL_AURA_REMOVED", "SubmergedRemoved", 196947)
	self:Log("SPELL_CAST_START", "Torrent", 198495)
	self:Log("SPELL_CAST_START", "CorruptedBellow", 227233)
	self:Log("SPELL_CAST_START", "BrackwaterBarrage", 202088)

	self:RegisterEvent("CHAT_MSG_RAID_BOSS_EMOTE")
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
end

function mod:OnEngage()
	Torrent = 0
	firstTorrent = nil
	tentacleDeaths = 0
	timers:Reset()
	self:StopBar(CL.active) -- warmup

	self:CDBar(197262, 5.9) -- Taint of the Sea, Tauri: 5.9
	self:CDBar("destructor_tentacle", 32, L.destructor_tentacle, L.destructor_tentacle_icon) -- Tauri: 32.7
	if not self:Normal() then
		self:CDBar(202088, 19.9) -- Brackwater Barrage, Tauri: 20.0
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
	-- Tauri: the encounter started 1.1s after this yell, OnEngage stops the bar
	self:CDBar("warmup", 12.5, CL.active, "spell_nature_wispsplode")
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
		-- retail: 25-27, but can be delayed upto 10s by Piercing Tentacle (I think)
		-- Tauri: none came in the 32s after the first one (at 32.7), before Submerged
		self:CDBar("destructor_tentacle", 32, L.destructor_tentacle, L.destructor_tentacle_icon)
	end
end

function mod:TaintOfTheSea(args)
	-- Tauri: 12.0-12.1 in stage 1; in stage 2 it was cast once (12s after Submerged ended),
	-- then not again in the next 42s
	if Torrent == 0 then
		self:CDBar(197262, 12)
	end
	self:TargetMessage(args.spellId, args.destName, "Attention", "Alert", nil, nil, self:Dispeller("magic"))
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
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
	Torrent = 1
	self:CDBar(196947, 68, nil, "spell_nature_wispsplode") -- Submerged / Intermission phase
	self:StopBar(L.destructor_tentacle) -- Destructor Tentacle
	self:StopBar(202088) -- Brackwater Barrage
	self:StopBar(197262) -- Taint of the Sea
	timers:Pause() -- Torrent, Corrupted Bellow
	self:UnregisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")

	self:Message(args.spellId, "Neutral", "Info")
	self:Bar(args.spellId, 15)
	firstTorrent = true
end

function mod:SubmergedRemoved(args)
	self:Message(args.spellId, "Neutral", "Info", CL.over:format(args.spellName))
	timers:Start(227233, 21.1) -- Corrupted Bellow, Tauri: 21.2
	timers:Start(198495, 28.9) -- Torrent, Tauri: 29.0, right after the first Corrupted Bellow
	self:CDBar(197262, 11.9) -- Taint of the Sea, Tauri: 12.0
end

function mod:Torrent(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 9.2) -- Tauri: 9.3 (more when delayed by Corrupted Bellow)

	if firstTorrent then
		self:CDBar(196947, 52, nil, "spell_nature_wispsplode") -- Submerged / Intermission phase
	end

	firstTorrent = nil
	self:Message(args.spellId, "Important", "Warning", CL.casting:format(args.spellName))
end

function mod:CorruptedBellow(args)
	self:Message(args.spellId, "Urgent", "Sonar")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 22) -- Tauri: 22.1
end

function mod:BrackwaterBarrage(args)
	self:Message(args.spellId, "Urgent", "Sonar")
	self:CDBar(args.spellId, 22.2)
end
