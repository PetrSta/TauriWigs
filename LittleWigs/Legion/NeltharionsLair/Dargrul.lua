
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Dargrul", 1458, 1687)
if not mod then return end
mod:RegisterEnableMob(91007)
mod.engageId = 1793

-- Tauri: Landslide and Molten Crash skip the same casts in every log (17s cycle, the 4th/5th, 9th
-- and 11th cycles never come), so their intervals are per cast count. Magma Wave is a 6s channel
-- (he casts nothing during it) only on the 1st and 3rd wave, the others pulse for 10s while he
-- keeps casting. A Magma Sculptor that comes due during another cast waits for it to end.
local landslideTimers = {17, 17, 51, 17, 17, 34, 34} -- then 17
local moltenCrashTimers = {17, 17, 51, 17, 17, 34, 34} -- then 17, timed from the first of a double cast
local channeledWaves = {[1] = true, [3] = true}
local landslideCount = 1
local moltenCrashCount = 1
local waveCount = 1
local prevMoltenCrash = 0
local sculptorDue = 0

local function delaySculptor(self, castTime)
	local t = GetTime()
	if sculptorDue > t - 3 and sculptorDue < t + castTime then -- due now or during the cast, not yet cast
		sculptorDue = t + castTime
		self:CDBar(200637, castTime, CL.big_add) -- 294.1 due, cast 297.4 right after a double Molten Crash
	end
end
--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		{200732, "TANK"}, -- Molten Crash
		200700, -- Landslide
		{200154, "SAY", "ICON"}, -- Burning Hatred
		200404, -- Magma Wave
		200551, -- Crystal Spikes
		216407, -- Lava Geyser
		200637, -- Magma Sculptor
		200672, -- Crystal Cracked
	}, {
		[200154] = -12596, -- Molten Charskin
	}, {
		[200637] = CL.big_add, -- Magma Sculptor (Big Add)
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "MoltenCrash", 200732)
	self:Log("SPELL_CAST_START", "Landslide", 200700)
	self:Log("SPELL_AURA_APPLIED", "BurningHatred", 200154)
	self:Log("SPELL_AURA_REMOVED", "BurningHatredRemoved", 200154)
	self:Log("SPELL_CAST_START", "CrystalSpikes", 200551)
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1") -- Magma Wave (200418), Magma Sculptor callout (201666)
	self:Log("SPELL_CAST_START", "MagmaSculptor", 200637)
	self:Log("SPELL_AURA_APPLIED", "LavaGeyserDamage", 216407)
	self:Log("SPELL_PERIODIC_DAMAGE", "LavaGeyserDamage", 216407)

	self:RegisterEvent("CHAT_MSG_RAID_BOSS_EMOTE")
end

function mod:OnEngage()
	landslideCount = 1
	moltenCrashCount = 1
	waveCount = 1
	prevMoltenCrash = 0
	sculptorDue = GetTime() + 8.9
	self:CDBar(200551, 4.4) -- Crystal Spikes
	self:CDBar(200637, 8.9, CL.big_add) -- Magma Sculptor: 9.0
	self:CDBar(200700, 16.36) -- Landslide: 17.0
	self:CDBar(200732, 19.58) -- Molten Crash: 20.4 - 20.5
	self:CDBar(200404, 61) -- Magma Wave
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:CHAT_MSG_RAID_BOSS_EMOTE(_, msg)
	if msg:find("200672", nil, true) then
		self:Message(200672, "Positive", "Info", msg)
	end
end

function mod:MagmaSculptor(args)
	self:Message(args.spellId, "yellow", "Alert", CL.incoming:format(CL.big_add))
	-- the bar is timed from the callout (UNIT_SPELLCAST_SUCCEEDED 201666), which also fires for a dropped cast
end

function mod:MoltenCrash(args)
	self:Message(args.spellId, "Personal", "Alert")
	delaySculptor(self, 2.1)
	local t = GetTime()
	if t - prevMoltenCrash > 5 then -- sometimes cast twice in a row, time the bar from the first one
		prevMoltenCrash = t
		self:CDBar(args.spellId, moltenCrashTimers[moltenCrashCount] or 17)
		moltenCrashCount = moltenCrashCount + 1
	end
end

function mod:Landslide(args)
	self:Message(args.spellId, "orange", "Alarm")
	delaySculptor(self, 1.4)
	self:CDBar(args.spellId, landslideTimers[landslideCount] or 17)
	landslideCount = landslideCount + 1
end

function mod:BurningHatred(args)
	self:TargetMessage(args.spellId, args.destName, "red", nil)
	self:PrimaryIcon(args.spellId, args.destName)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
		self:PlaySound(args.spellId, "Warning", nil, args.destName)
	else
		self:PlaySound(args.spellId, "Alert", nil, args.destName)
	end
end

function mod:BurningHatredRemoved(args)
	self:PrimaryIcon(args.spellId, nil)
end

function mod:CrystalSpikes(args)
	self:Message(args.spellId, "yellow", "Alarm")
	self:Bar(args.spellId, 21.5) -- 21.5 - 21.6
	delaySculptor(self, 1.4)
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 200418 then -- Magma Wave
		self:Message(200404, "red")
		self:PlaySound(200404, "long")
		-- channeled for 6s on the 1st and 3rd wave, otherwise pulses (217090) for 10s while he keeps casting
		self:CastBar(200404, channeledWaves[waveCount] and 6 or 10)
		waveCount = waveCount + 1
		self:CDBar(200404, 59.5) -- 60.0, 59.7, 59.6, 60.1, 59.9
	elseif spellId == 201666 then -- Dargrul Ability Callout 05 (Magma Sculptor attempt, also when the cast is dropped)
		sculptorDue = GetTime() + 71
		self:CDBar(200637, 71, CL.big_add) -- 71.0, 71.1, 72.0 (dropped cast), 74.3 (held by Molten Crash), 71.1
	end
end

do
	local prev = 0
	function mod:LavaGeyserDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t - prev > 2 then
				prev = t
				self:Message(args.spellId, "Personal", "Alarm", CL.underyou:format(args.spellName))
			end
		end
	end
end
