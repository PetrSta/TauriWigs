
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Dargrul", 1458, 1687)
if not mod then return end
mod:RegisterEnableMob(91007)
mod.engageId = 1793

-- Tauri: fixed intervals, Landslide/Molten Crash sometimes skip a cycle (bars end early then)
local prevMoltenCrash = 0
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
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1") -- Magma Wave (200418), no CLEU cast start on Tauri
	self:Log("SPELL_CAST_START", "MagmaSculptor", 200637)
	self:Log("SPELL_AURA_APPLIED", "LavaGeyserDamage", 216407)
	self:Log("SPELL_PERIODIC_DAMAGE", "LavaGeyserDamage", 216407)

	self:RegisterEvent("CHAT_MSG_RAID_BOSS_EMOTE")
end

function mod:OnEngage()
	prevMoltenCrash = 0
	self:CDBar(200551, 4.4) -- Crystal Spikes
	self:CDBar(200637, 8.9, CL.big_add) -- Magma Sculptor
	self:CDBar(200700, 16.36) -- Landslide
	self:CDBar(200732, 19.58) -- Molten Crash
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
	self:Bar(args.spellId, 71, CL.big_add) -- 71.0, 71.1
end

function mod:MoltenCrash(args)
	self:Message(args.spellId, "Personal", "Alert")
	local t = GetTime()
	if t - prevMoltenCrash > 5 then -- sometimes cast twice in a row, time the bar from the first one
		prevMoltenCrash = t
		self:CDBar(args.spellId, 17) -- 17.1, 17.3, 17.0, 17.2, skipped cycles give 34 / 51
	end
end

function mod:Landslide(args)
	self:Message(args.spellId, "orange", "Alarm")
	self:CDBar(args.spellId, 17) -- 17.1, 17.1, 17.0, 17.0, skipped cycles give 34 / 51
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
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 200418 then -- Magma Wave
		self:Message(200404, "red")
		self:PlaySound(200404, "long")
		self:CastBar(200404, 6)
		self:CDBar(200404, 59.5) -- 60.5, 59.9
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
