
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
-- pause during Stance of the Mountain and resume when the totems die. When one comes
-- due while Ularogg is casting something else (Strike, Sunder or either Bellow of the
-- Deeps cast) it waits for that cast to end and then a full cycle; when it comes due
-- within ~2s after that cast ends it skips a cycle. Sunder also skips a cycle if it
-- would come due within ~2s of the totems dying.
local cycle = {
	[198428] = 15, -- Strike of the Mountain
	[198496] = 8, -- Sunder
}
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
	self:Log("SPELL_CAST_START", "BellowOfTheDeepsSecond", 193376)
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

-- Called when Ularogg starts a cast lasting castTime. A pending timer that comes due
-- during the cast waits for its end plus a full cycle, one that comes due before
-- window (cast end + ~2s) skips a cycle.
local function delayTimers(self, castTime, window, ...)
	for i = 1, select("#", ...) do
		local spellId = select(i, ...)
		local left = self:BarTimeLeft(spellId)
		if left > 0 and left < window then
			local nextIn = left < castTime and castTime + cycle[spellId] or left + cycle[spellId]
			if spellId == 198428 then
				self:Bar(spellId, nextIn) -- Strike of the Mountain
			else
				self:CDBar(spellId, nextIn) -- Sunder
			end
		end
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
	self:CDBar(args.spellId, 8) -- 8.0 - 8.1
	delayTimers(self, 0.4, 2.2, 198428) -- Strike skipped when due 0.7 - 1.8s after Sunder starts, cast at 2.5s
end

function mod:StrikeOfTheMountain(args)
	self:Message(args.spellId, "Important", "Alarm")
	self:Bar(args.spellId, 15) -- 15.0 - 15.1
	delayTimers(self, 1.2, 3.2, 198496) -- Sunder skipped when due 2.1 - 3.1s after Strike starts, cast at 3.3s
end

function mod:BellowOfTheDeeps(args) -- first cast, 1.5s, the second one starts ~3s later
	self:Message("bellow", "Urgent", "Info", CL.incoming:format(L.totems), args.spellId)
	delayTimers(self, 1.5, 3.5, 198428, 198496)
end

function mod:BellowOfTheDeepsSecond() -- second cast, 0.7s
	delayTimers(self, 0.7, 2.7, 198428, 198496)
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
		if sunderLeft > 0 then -- Sunder skipped when due 0.8 - 2.0s after the totems die
			self:CDBar(198496, sunderLeft < 2.5 and sunderLeft + 8 or sunderLeft)
		end
	end
end
