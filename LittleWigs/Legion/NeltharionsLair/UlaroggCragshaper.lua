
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

-- Tauri: Strike of the Mountain is a 15s cycle, Sunder an 8s cycle and Bellow of the
-- Deeps a 34s cycle. All three pause during Stance of the Mountain and resume when the
-- totems die. When one comes due while Ularogg is casting something else (Strike,
-- Sunder or either Bellow of the Deeps cast) it waits for that cast to end and then a
-- full cycle; when it comes due within ~2s after that cast ends it skips a cycle. These
-- skips are predicted from the other timers as soon as a timer starts, and corrected
-- when the cast actually starts. Sunder also skips a cycle if it would come due within
-- ~2s of the totems dying. A timer that would end after the next Stance starts gets no
-- bar (he won't cast it before hiding), but its remaining time is still tracked and
-- carried over the Stance.
local cycle = {
	[198428] = 15, -- Strike of the Mountain
	[198496] = 8, -- Sunder
	[193375] = 34, -- Bellow of the Deeps, 34.04 - 34.07
}
-- The casts each ability starts: { offset from the first cast, cast time, window }.
-- A timer due before offset + cast time waits for the cast end plus a full cycle, one
-- due before offset + window skips a cycle.
local casts = {
	[198496] = { { 0, 0.4, 2.2 } }, -- Sunder; Strike skipped when due 0.7 - 1.8s after Sunder starts, cast at 2.5s
	[198428] = { { 0, 1.2, 3.2 } }, -- Strike of the Mountain; Sunder skipped when due 2.1 - 3.1s after Strike starts, cast at 3.3s
	[193375] = { { 0, 1.5, 3.5 }, { 3, 0.7, 2.7 } }, -- Bellow of the Deeps, 1.5s cast and a 0.6s one 2.9 - 3.1s later
}
local totemsAlive = 0
local StanceCount = 0
local nextCast = {} -- [spellId] = expected GetTime() of the next cast, tracked even when the bar is hidden
local pausedLeft = {} -- [spellId] = time left when Stance of the Mountain started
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
	nextCast = {}
	pausedLeft = {}
	self:CDBar(198564, self:Mythic() and 26 or 61, CL.count:format(self:SpellName(198564), StanceCount)) -- Stance of the Mountain
	self:StartTimer(198428, 15) -- Strike of the Mountain
	self:StartTimer(198496, 7.4) -- Sunder
	self:StartTimer(193375, 19.9) -- Bellow of the Deeps
end

--------------------------------------------------------------------------------
-- Event Handlers
--

local function timeLeft(spellId)
	local t = nextCast[spellId]
	return t and math.max(t - GetTime(), 0) or 0
end

-- Returns when spellId, due at due, will really be cast if a cast lasting castTime
-- starts at castStart.
local function pushed(spellId, due, castStart, castTime, window)
	if due >= castStart and due < castStart + window then
		return due < castStart + castTime and castStart + castTime + cycle[spellId] or due + cycle[spellId]
	end
	return due
end

-- Shows the bar for nextCast[spellId], unless it ends after the next Stance of the
-- Mountain starts (he won't cast it before hiding).
function mod:ShowTimer(spellId)
	local duration = nextCast[spellId] - GetTime()
	local stanceLeft = self:BarTimeLeft(CL.count:format(self:SpellName(198564), StanceCount))
	if stanceLeft > 0 and duration > stanceLeft then
		self:StopBar(self:SpellName(spellId))
	elseif spellId == 198428 then
		self:Bar(spellId, duration) -- Strike of the Mountain
	elseif spellId == 198496 then
		self:CDBar(spellId, duration) -- Sunder
	else
		self:CDBar("bellow", duration, self:SpellName(spellId), spellId) -- Bellow of the Deeps
	end
end

-- Starts a Strike/Sunder/Bellow timer, then pushes back every timer that comes due
-- during or right after another one's predicted cast, earliest first.
function mod:StartTimer(spellId, duration)
	nextCast[spellId] = GetTime() + duration
	local changed = { [spellId] = true }
	for _ = 1, 10 do
		local moved = false
		for a, aDue in next, nextCast do
			for b, bDue in next, nextCast do
				if a ~= b and aDue <= bDue then
					for _, c in ipairs(casts[a]) do
						bDue = pushed(b, bDue, aDue + c[1], c[2], c[3])
					end
					if bDue ~= nextCast[b] then
						nextCast[b] = bDue
						changed[b] = true
						moved = true
					end
				end
			end
		end
		if not moved then break end
	end
	for id in next, changed do
		self:ShowTimer(id)
	end
end

-- Called when Ularogg starts a cast lasting castTime. A pending timer that comes due
-- during the cast waits for its end plus a full cycle, one that comes due before
-- window (cast end + ~2s) skips a cycle.
local function delayTimers(self, castTime, window, ...)
	for i = 1, select("#", ...) do
		local spellId = select(i, ...)
		local left = timeLeft(spellId)
		if left > 0 and left < window then
			self:StartTimer(spellId, left < castTime and castTime + cycle[spellId] or left + cycle[spellId])
		end
	end
end

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, _, _, _, spellId)
	if spellId == 198509 then -- Stance of the Mountain
		totemsAlive = self:Normal() and 3 or 5
		pausedLeft = {}
		for id in next, nextCast do
			pausedLeft[id] = timeLeft(id)
		end
		nextCast = {} -- paused until the totems die
		self:StopBar(198496) -- Sunder
		self:StopBar(198428) -- Strike of the Mountain
		self:StopBar(193375) -- Bellow of the Deeps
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
	self:StartTimer(args.spellId, 8) -- 8.0 - 8.1
	delayTimers(self, 0.4, 2.2, 198428, 193375)
end

function mod:StrikeOfTheMountain(args)
	self:Message(args.spellId, "Important", "Alarm")
	self:StartTimer(args.spellId, 15) -- 15.0 - 15.1
	delayTimers(self, 1.2, 3.2, 198496, 193375)
end

function mod:BellowOfTheDeeps(args) -- first cast, 1.5s, the second one starts ~3s later
	self:Message("bellow", "Urgent", "Info", CL.incoming:format(L.totems), args.spellId)
	self:StartTimer(args.spellId, 34) -- 34.04 - 34.07 not counting Stance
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
		local sunderLeft = pausedLeft[198496]
		if sunderLeft and sunderLeft > 0 and sunderLeft < 2.5 then -- Sunder skipped when due 0.8 - 2.0s after the totems die
			pausedLeft[198496] = sunderLeft + 8
		end
		for id, left in next, pausedLeft do
			if left > 0 then
				self:StartTimer(id, left)
			end
		end
		pausedLeft = {}
	end
end
