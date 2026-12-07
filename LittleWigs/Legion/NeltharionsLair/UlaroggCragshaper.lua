
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Ularogg Cragshaper", 1458, 1665)
if not mod then return end
mod:RegisterEnableMob(91004)
mod.engageId = 1791

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Strike of the Mountain is a 15s cycle and Sunder an 8s cycle. Both timers
-- pause during Stance of the Mountain and resume when the totems die. Sunder skips
-- a cycle if it comes due right after a Strike or Bellow starts, and Strike skips
-- a cycle if it comes due during Bellow of the Deeps.
local totemsAlive = 0
local StanceCount = 0
local strikeLeft = 0
local sunderLeft = 0
local bestIdolUID = -1 -- highest spawn counter of the Bellowing Idols seen this Stance

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.totems = "Totems"
	L.bellow = "{193375} (Totems)" -- Bellow of the Deeps (Totems)
	L.bellow_desc = 193375
	L.bellow_icon = 193375

	L.custom_off_idol_marker = "Real idol marker"
	L.custom_off_idol_marker_desc = "During Stance of the Mountain, marks the Bellowing Idol Ularogg hides in with a skull, guessed as the last idol spawned. All idols' nameplates must have been seen for the mark to be right. Requires leader or assist."
	L.custom_off_idol_marker_icon = 8
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		198564, -- Stance of the Mountain
		198496, -- Sunder
		198428, -- Strike of the Mountain
		"bellow",
		"custom_off_idol_marker",
	}
end

function mod:OnBossEnable()
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
	self:Log("SPELL_CAST_START", "Sunder", 198496)
	self:Log("SPELL_CAST_START", "StrikeOfTheMountain", 198428)
	self:Log("SPELL_CAST_START", "BellowOfTheDeeps", 193375)
	self:Death("IntermissionTotemsDeath", 100818)
end

function mod:OnEngage()
	StanceCount = 1
	strikeLeft = 0
	sunderLeft = 0
	self:Bar(198428, 15) -- Strike of the Mountain
	self:CDBar(198496, 7.4) -- Sunder
	self:CDBar(198564, self:Mythic() and 26 or 61, CL.count:format(self:SpellName(198564), StanceCount)) -- Stance of the Mountain
end

--------------------------------------------------------------------------------
-- Event Handlers
--

local function delaySunder(self, window)
	local left = self:BarTimeLeft(198496)
	if left > 0 and left < window then -- would come due while the boss is busy, skipped
		self:CDBar(198496, left + 8)
	end
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 198509 then -- Stance of the Mountain
		totemsAlive = self:Normal() and 3 or 5
		strikeLeft = self:BarTimeLeft(198428)
		sunderLeft = self:BarTimeLeft(198496)
		self:StopBar(198496) -- Sunder
		self:StopBar(198428) -- Strike of the Mountain
		self:StopBar(CL.count:format(self:SpellName(198564), StanceCount)) -- Stance of the Mountain
		self:Message(198564, "Attention", "Long")
		if self:GetOption("custom_off_idol_marker") then
			bestIdolUID = -1
			self:RegisterTargetEvents("IdolMark")
		end
	end
end

function mod:Sunder(args)
	self:Message(args.spellId, "Attention", "Alert", CL.casting:format(args.spellName))
	self:CDBar(args.spellId, 8) -- 8.0 - 8.1, 16 when a cycle is skipped
end

function mod:StrikeOfTheMountain(args)
	self:Message(args.spellId, "Important", "Alarm")
	self:Bar(args.spellId, 15) -- 15.0 - 15.1
	delaySunder(self, 3)
end

function mod:BellowOfTheDeeps(args)
	self:Message("bellow", "Urgent", "Info", CL.incoming:format(L.totems), args.spellId)
	delaySunder(self, 4)
	local left = self:BarTimeLeft(198428)
	if left > 0 and left < 4 then -- Strike skipped during Bellow
		self:Bar(198428, left + 15)
	end
end

-- Tauri: the idols of one Stance have consecutive spawn counters (last GUID field)
-- and in every logged Stance the real one had the highest.
function mod:IdolMark(event, unit, guid)
	if guid and self:MobId(guid) == 100818 then -- Bellowing Idol
		local uid = tonumber(guid:match("%-(%x+)$") or "", 16)
		if uid and uid > bestIdolUID then
			bestIdolUID = uid
			SetRaidTarget(unit, 8)
		end
	end
end

function mod:IntermissionTotemsDeath()
	totemsAlive = totemsAlive - 1
	if totemsAlive == 0 then -- all of them fire UNIT_DIED
		self:UnregisterTargetEvents()
		StanceCount = StanceCount + 1
		self:CDBar(198564, self:Mythic() and 53 or 70.7, CL.count:format(self:SpellName(198564), StanceCount)) -- Stance of the Mountain, 54.0, 53.3 after the totems die
		if strikeLeft > 0 then
			self:Bar(198428, strikeLeft) -- Strike of the Mountain
		end
		if sunderLeft > 0 then
			self:CDBar(198496, sunderLeft) -- Sunder
		end
	end
end
