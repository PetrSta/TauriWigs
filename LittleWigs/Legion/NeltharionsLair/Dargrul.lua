
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Dargrul", 1458, 1687)
if not mod then return end
mod:RegisterEnableMob(91007)
mod.engageId = 1793

-- Tauri: intervals per cast count, from the 28.12 log (the boss was changed, older logs don't match).
-- They follow from what he is casting when an ability comes due:
-- Landslide has a 17s cooldown and Molten Crash always follows it 3.3s later. A Landslide due during
-- (or right after) Magma Wave or Magma Sculptor is lost and comes a cycle later.
-- Crystal Spikes has a 21.5s cooldown, 2.1s longer for each Molten Crash, and waits for
-- Landslide + Molten Crash and for Magma Wave. Magma Sculptor and Magma Wave wait for other casts too.
local landslideTimers = {17, 17, 34, 17.8, 17, 17, 17, 55, 18.3} -- then 17, also for Molten Crash
local spikesTimers = {23.6, 28, 21.5, 23.5, 30.1, 27.6, 21.5, 21.5, 23.5, 25.6, 23.6} -- then 21.5
local sculptorTimers = {81.3, 79.3, 79.8} -- then 79.3
local waveTimers = {63.9, 60.3, 65.6} -- then 60
local landslideCount = 1
local moltenCrashCount = 1
local spikesCount = 1
local waveCount = 1
local prevMoltenCrash = 0
local sculptorCount = 1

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
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1") -- Magma Wave (200418)
	self:Log("SPELL_CAST_START", "MagmaSculptor", 200637)
	self:Log("SPELL_AURA_APPLIED", "LavaGeyserDamage", 216407)
	self:Log("SPELL_PERIODIC_DAMAGE", "LavaGeyserDamage", 216407)

	self:RegisterEvent("CHAT_MSG_RAID_BOSS_EMOTE")
end

function mod:OnEngage()
	landslideCount = 1
	moltenCrashCount = 1
	spikesCount = 1
	waveCount = 1
	prevMoltenCrash = 0
	sculptorCount = 1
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
	self:CDBar(args.spellId, sculptorTimers[sculptorCount] or 79.3, CL.big_add)
	sculptorCount = sculptorCount + 1
end

function mod:MoltenCrash(args)
	self:Message(args.spellId, "Personal", "Alert")
	local t = GetTime()
	if t - prevMoltenCrash > 5 then -- sometimes cast twice in a row, time the bar from the first one
		prevMoltenCrash = t
		self:CDBar(args.spellId, landslideTimers[moltenCrashCount] or 17)
		moltenCrashCount = moltenCrashCount + 1
	end
end

function mod:Landslide(args)
	self:Message(args.spellId, "orange", "Alarm")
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
	self:CDBar(args.spellId, spikesTimers[spikesCount] or 21.5)
	spikesCount = spikesCount + 1
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 200418 then -- Magma Wave
		self:Message(200404, "red")
		self:PlaySound(200404, "long")
		self:CastBar(200404, 6)
		self:CDBar(200404, waveTimers[waveCount] or 60)
		waveCount = waveCount + 1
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
