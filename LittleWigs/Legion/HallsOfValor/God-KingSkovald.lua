
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("God-King Skovald", 1477, 1488)
if not mod then return end
mod:RegisterEnableMob(
	98364, -- Aegis of Aggramar
	95675  -- God-King Skovald
)
mod.engageId = 1808

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.warmup_text = "God-King Skovald Active"
	L.warmup_trigger = "The vanquishers have already taken possession of it, Skovald, as was their right. Your protest comes too late."
	L.warmup_trigger_2 = "If these false champions will not yield the aegis by choice... then they will surrender it in death!"
	L.fake_rush = "%s (fake)"
end

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Skovald can't start an ability while casting another one, the ability is
-- then cast right after the blocking cast ends, see LittleWigs/CastQueue.lua
local timers = ns.NewCastQueue(mod, {
	{193659, cast = 1.1}, -- Felblaze Rush, Tauri: 1.2 cast, a Savage Blade that is due comes right after it
	{193668, cast = 5}, -- Savage Blade, Tauri: 1.9-2.1 cast, then no Felblaze Rush for 3.1s more
	{193826, cast = 12.2, unblocked = true}, -- Ragnarok (energy), Tauri: 3s cast + 9s channel, next cast 12.3-12.4 after its start
	{194112, cast = 1.4, delays = {[193659] = 10.6}}, -- Claim the Aegis!, Tauri: Felblaze Rush 10.6-10.9 after its start (Aegis buff on Skovald)
	{"aegis", delays = {[193659] = 13.5}}, -- Aegis dropped by the player, Tauri: Felblaze Rush 13.6-15.4 later
})

local savageDue = 0 -- when Savage Blade comes off cooldown
local aegisDropped = nil -- when the player dropped the Aegis (Skovald goes to claim it)
local fakeRush = false

-- Is the Felblaze Rush coming in `rushLeft` seconds fake? Tauri: a Savage Blade that is due right
-- after the rush cast (after Ragnarok, which held both back) starts as that cast ends and cancels it:
-- 1.2-1.3s after the rush cast start in all fake ones, 2.7s or more after the real ones.
local function isFakeRush(rushLeft)
	local savageLeft = timers:TimeLeft(193668)
	if not savageLeft or aegisDropped then return false end -- Savage Blade waits for the Aegis claim
	if savageLeft < rushLeft then -- cast before this rush: look at the one after it
		savageLeft = savageLeft + 17.9
	end
	return savageLeft - rushLeft < 1.5
end

-- Show in the bar if the next Felblaze Rush will be fake, call after everything that moves the timers
local function updateRush()
	local left = timers:TimeLeft(193659)
	if not left then return end
	local old, text = timers.text[193659], isFakeRush(left) and L.fake_rush:format(mod:SpellName(193659)) or nil
	if text ~= old then
		mod:StopBar(old or 193659) -- not timers:Stop, that would move the other bars
		timers:Start(193659, timers.due[193659] - GetTime(), text)
	end
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		"warmup",
		193783, -- Aegis of Aggramar
		193668, -- Savage Blade
		193826, -- Ragnarok
		{193659, "SAY", "ICON"}, -- Felblaze Rush
		193702, -- Infernal Flames
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	self:Log("SPELL_CAST_START", "SavageBlade", 193668)
	self:Log("SPELL_CAST_START", "RagnarokStart", 193826)
	self:Log("SPELL_CAST_SUCCESS", "Ragnarok", 193826)
	self:Log("SPELL_CAST_START", "FelblazeRush", 193659)
	self:Log("SPELL_CAST_SUCCESS", "FelblazeRushEnd", 193659)
	self:Log("SPELL_CAST_START", "ClaimTheAegis", 194112)

	self:Log("SPELL_AURA_APPLIED", "AegisOfAggramarPickedUpByPlayer", 193783)
	self:Log("SPELL_AURA_REMOVED", "AegisOfAggramarDroppedByPlayer", 193783)
	self:Log("SPELL_AURA_REMOVED", "AegisOfAggramarDroppedBySkovald", 193983)
	self:Log("SPELL_AURA_APPLIED", "InfernalFlamesDamage", 193702)
	self:Log("SPELL_PERIODIC_DAMAGE", "InfernalFlamesDamage", 193702)
	self:Log("SPELL_PERIODIC_MISSED", "InfernalFlamesDamage", 193702)
	self:Death("SkovaldDeath", 95675)
end

local function startSavageBlade(length)
	savageDue = GetTime() + length
	timers:Start(193668, length)
end

function mod:OnEngage()
	aegisDropped = nil
	timers:Reset()
	timers:Start(193826, 12) -- Ragnarok, Tauri: 12.1 (starts with 80 energy)
	startSavageBlade(self:Normal() and 24 or 30) -- Tauri mythic: 30.1
	timers:Start(193659, 9.9) -- Felblaze Rush, Tauri: 10.0
	updateRush()
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:AegisOfAggramarPickedUpByPlayer(args)
	if self:Me(args.destGUID) then
		self:Message(args.spellId, "Positive", "Info", CL.you:format(args.spellName))
	end
end

function mod:AegisOfAggramarDroppedByPlayer()
	-- Skovald goes to claim the Aegis: Felblaze Rush waits for the claim,
	-- the Savage Blade cooldown pauses until he starts claiming it
	aegisDropped = GetTime()
	timers:CastStart("aegis")
	updateRush()
end

function mod:ClaimTheAegis(args)
	timers:CastStart(args.spellId)
	if aegisDropped then
		-- Tauri: Savage Blade 18 + (claim start - Aegis drop) + 0.2-0.4 after the previous one
		local t = GetTime()
		savageDue = savageDue + (t - aegisDropped) + 0.2
		aegisDropped = nil
		timers:Start(193668, savageDue - t)
	end
	updateRush()
end

function mod:AegisOfAggramarDroppedBySkovald(args)
	self:Message(193783, "Neutral", "Info", CL.removed:format(args.spellName))
end

function mod:Warmup(event, msg)
	if msg == L.warmup_trigger then
		self:UnregisterEvent(event)
		self:Bar("warmup", 21.0, L.warmup_text, "achievement_dungeon_hallsofvalor")
	elseif msg == L.warmup_trigger_2 then -- for engages after a wipe
		self:UnregisterEvent(event)
		self:Bar("warmup", 6.2, L.warmup_text, "achievement_dungeon_hallsofvalor")
	end
end

function mod:SavageBlade(args)
	self:Message(args.spellId, "Attention", self:Tank() and "Warning")
	timers:CastStart(args.spellId)
	startSavageBlade(17.9) -- Tauri: 17.9-18.1 (more when delayed by another cast or the Aegis claim)
	updateRush()
end

function mod:RagnarokStart(args)
	self:Message(args.spellId, "Urgent", "Long")
	timers:CastStart(args.spellId)
	updateRush()
end

function mod:Ragnarok(args)
	timers:Start(args.spellId, 59.5) -- energy, Tauri: 59.8-60.0 after the cast ends
	updateRush()
end

do
	local prev = 0
	local function printTarget(self, name, guid)
		local t = GetTime()
		if fakeRush then
			-- no charge, no damage
			prev = t
			self:TargetMessage(193659, name, "Neutral", nil, L.fake_rush:format(self:SpellName(193659)))
		elseif self:Me(guid) then
			prev = t
			self:TargetMessage(193659, name, "Personal", "Alarm")
			self:Say(193659)
		elseif t-prev > 1.5 then
			prev = t
			self:TargetMessage(193659, name, "Important", "Alarm")
		end
	end
	function mod:FelblazeRush(args)
		if timers.text[193659] then
			self:StopBar(timers.text[193659]) -- the next bar may have another text and not replace it
		end
		timers:CastStart(args.spellId)
		fakeRush = isFakeRush(0)
		self:GetUnitTarget(printTarget, 0.3, args.sourceGUID)
		if not fakeRush then
			self:PrimaryIcon(193659, args.destName)
		end
		timers:Start(args.spellId, 9.9) -- Tauri: 10.0-10.3 (more when delayed by another cast)
		updateRush()
	end
	function mod:FelblazeRushEnd(args)
		self:PrimaryIcon(193659, nil)
	end
end

do
	local prev = 0
	function mod:InfernalFlamesDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Message(args.spellId, "Personal", "Alarm", CL.underyou:format(args.spellName))
			end
		end
	end
end

function mod:SkovaldDeath(args)
	local odynMod = BigWigs:GetBossModule("Odyn", true)
	if odynMod then
		odynMod:Enable() -- Making sure to pickup the Odyn's yell to start the RP bar
	end
end
