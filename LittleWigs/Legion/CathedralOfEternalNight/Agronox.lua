
--------------------------------------------------------------------------------
-- TODO List:
-- - Check Fulminating and Succulent Lasher timers after the first sets

--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Agronox", 1677, 1905)
if not mod then return end
mod:RegisterEnableMob(117193)
mod.engageId = 2055

--------------------------------------------------------------------------------
-- Locals
--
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


local sporeCounter = 1
local SucculentLashersMarks = { [8] = true, [7] = true, [6] = true, [5] = true }
local SucculentLashersMarked = {}
--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		236524, -- Poisonous Spores
		235751, -- Timber Smash
		236650, -- Choking Vines
		236527, -- Fulminating Lashers
		{238674, "FLASH"}, -- Fixate
		236639, -- Succulent Lashers
		236640, -- Toxic Sap
		240061, -- Succulent Secretion
		SucculentLashersMarker,
	},{
		[236524] = "general",
		[236527] = CL.adds,
		[236639] = "mythic",
	}
end

function mod:OnBossEnable()
	self:RegisterEvent("RAID_BOSS_WHISPER") -- Fulminating Lashers: Fixate (no spell_aura_applied event)
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
	self:Log("SPELL_CAST_SUCCESS", "PoisonousSpores", 236524) -- Poisonous Spores
	self:Log("SPELL_CAST_START", "TimberSmash", 235751) -- Timber Smash
	self:Log("SPELL_AURA_APPLIED", "ChokingVines", 238598) -- Choking Vines
	self:Log("SPELL_CAST_SUCCESS", "FulminatingLashers", 236527) -- Fulminating Lashers
	self:Log("SPELL_CAST_SUCCESS", "SucculentLashers", 236639) -- Succulent Lashers

	-- Toxic Sap // Succulent Secretion
	self:Log("SPELL_AURA_APPLIED", "ToxicSap", 240063, 240065) -- Succulent Secretion x2
	self:Log("SPELL_PERIODIC_DAMAGE", "ToxicSap", 240063, 240065) -- Succulent Secretion x2
	self:Log("SPELL_PERIODIC_MISSED", "ToxicSap", 240063, 240065) -- Succulent Secretion x2
	self:Log("SPELL_CAST_START", "SucculentSecretion", 240061)
	
	self:Death("SucculentLashersDeath", 119144)
	self:RegisterTargetEvents("SucculentLashersMark")
	wipe(SucculentLashersMarked)
end

function mod:OnEngage()
	sporeCounter = 1
	SucculentLashersMarked = {}
	SucculentLashersMarks = { [8] = true, [7] = true, [6] = true, [5] = true }
	
	self:Bar(235751, 6.2) -- Timber Smash
	self:Bar(236524, 13.1, CL.count:format(self:SpellName(236524), sporeCounter)) -- Poisonous Spores
	self:Bar(236527, 11, CL.adds) -- Fulminating Lashers
	if self:Mythic() then
		--self:Bar(236639, 19.2) -- Succulent Lashers
		self:Bar(236639, 19.2, CL.big_add) -- Succulent Lashers
	end
	self:Bar(236650, 24.4) -- Choking Vines
end

--------------------------------------------------------------------------------
-- Event Handlers
--
function mod:SucculentLashersMark(event, unit, guid)
	if self:MobId(guid) == 119144 and not SucculentLashersMarked[guid] then
		local icon = next(SucculentLashersMarks)
		if icon then
			SetRaidTarget(unit, icon)
			SucculentLashersMarks[icon] = nil
			SucculentLashersMarked[guid] = icon
		end
	end
end

function mod:SucculentLashersDeath(args)
	if SucculentLashersMarked[args.destGUID] then
		SucculentLashersMarks[SucculentLashersMarked[args.destGUID]] = true
	end
end

function mod:RAID_BOSS_WHISPER(_, msg, sender)
	if msg:find("238674", nil, true) then -- Fixates
		self:Message(238674, "Personal", "Alarm", CL.you:format(self:SpellName(238674)))
		self:Flash(238674)
	end
end

function mod:UNIT_SPELLCAST_SUCCEEDED(unit, spellName, _, _, _, spellId)
	if spellId == 236650 then -- Choking Vines
		self:Message(236650, "Attention", "Alert", spellName)
		self:Bar(236650, 40.1)
	end
end

function mod:PoisonousSpores(args)
	self:Message(args.spellId, "Attention", "Info", CL.count:format(args.spellName, sporeCounter))
	sporeCounter = sporeCounter + 1
	self:Bar(args.spellId, 21.1, CL.count:format(args.spellName, sporeCounter))
end

function mod:TimberSmash(args)
	self:Message(args.spellId, "Urgent", "Alarm", args.spellName)
	self:Bar(args.spellId, 30.4)
end

function mod:ChokingVines(args)
	if self:Me(args.destGUID)then
		self:TargetMessage(236650, args.destName, "Personal", "Warning")
	end
end

function mod:FulminatingLashers(args)
	self:Message(args.spellId, "Attention", "Alert", CL.incoming:format(args.spellName))
	self:Bar(args.spellId, 40.1, CL.adds)
end

function mod:SucculentLashers(args)
	self:Message(args.spellId, "Attention", "Alert", CL.incoming:format(args.spellName))
	self:Bar(args.spellId, 40.1, CL.big_add)
	local unit = self:GetUnitIdByGUID(args.sourceGUID)
	local raidIndex = unit and GetRaidTargetIndex(unit)
		if raidIndex and raidIndex > 0 then
			self:CDBar(240061, 3, CL.other:format(self:SpellName(240061), mark["{rt" .. raidIndex .. "}"]), 240061)
		return
	else
		for i = 1, 8 do
			if self:BarTimeLeft(CL.count:format(self:SpellName(240061), i)) < 1 then
				self:Bar(240061, 3, CL.count:format(self:SpellName(240061), i))
				break
			end
		end
	end
end

function mod:SucculentSecretion(args)
	self:Message(args.spellId, "red", "Banana Peel Slip", args.spellName)
	local unit = self:GetUnitIdByGUID(args.sourceGUID)
	local raidIndex = unit and GetRaidTargetIndex(unit)
		if raidIndex and raidIndex > 0 then
			self:CDBar(240061, 14.5, CL.other:format(self:SpellName(240061), mark["{rt" .. raidIndex .. "}"]), 240061)
		return
	else
		for i = 1, 8 do
			if self:BarTimeLeft(CL.count:format(self:SpellName(240061), i)) < 1 then
				self:Bar(240061, 14.5, CL.count:format(self:SpellName(240061), i))
				break
			end
		end
	end
end

do
	local prev = 0
	function mod:ToxicSap(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 1.5 then
				prev = t
				self:Message(236640, "Personal", "Alert", CL.underyou:format(self:SpellName(236640)))
			end
		end
	end
end
