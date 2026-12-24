
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Archdruid Glaidalis", 1466, 1654)
if not mod then return end
mod:RegisterEnableMob(96512)
mod.engageId = 1836
mod.respawnTime = 15

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		198379, -- Primal Rampage
		198408, -- Nightfall
		{196376, "FLASH", "SAY"}, -- Grievous Tear
		196346,
		198432,
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "PrimalRampage", 198379)

	self:Log("SPELL_AURA_APPLIED", "NightfallDamage", 198408)
	self:Log("SPELL_PERIODIC_DAMAGE", "NightfallDamage", 198408)
	self:Log("SPELL_PERIODIC_MISSED", "NightfallDamage", 198408)
	self:Log("SPELL_AURA_APPLIED", "GrievousTearApplied", 196376)
	
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
end

function mod:OnEngage()
	self:CDBar(198379, 13.8) -- Primal Rampage
	self:CDBar(196376, 5.9) -- Grievous Tear
	self:CDBar(198408, 24.8) -- Nightfall
end

--------------------------------------------------------------------------------
-- Event Handlers
--
do
	local prev = 0
	function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
		local t = GetTime()
		if spellId == 196346 then -- Grievous Leap
			self:CDBar(196376, 14) -- Tauri: 14.0-14.1
		elseif (spellId == 198432 or spellId == 198400) and t-prev > 2 then
			prev = t
			self:CDBar(198408, 27.9) -- Tauri: 27.9-28.1
			self:Message(198408, "Urgent", "Alarm")
		end
	end
end

function mod:PrimalRampage(args)
	self:Message(args.spellId, "Important", "Warning")
	self:CDBar(args.spellId, 27.9) -- Tauri: 28.0-28.1
end

do
	local prev = 0
	function mod:NightfallDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Message(args.spellId, "Personal", "Alarm", CL.underyou:format(args.spellName))
			end
		end
	end
end

do
	local prev = 0
	function mod:GrievousTearApplied(args)
		local t = GetTime()
		if t-prev > 5 then
			prev = t
			self:TargetMessage(args.spellId, args.destName, "Attention")
			if self:Me(args.destGUID) then
				self:Flash(args.spellId)
				if not self:Tank() then
					self:Say(args.spellId)
					self:PlaySound(args.spellId, "Alarm")
				end
			end
		end
	end
end

