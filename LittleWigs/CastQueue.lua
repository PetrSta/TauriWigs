--------------------------------------------------------------------------------
-- CastQueue: timers of one caster that can't be cast at the same time.
--
-- A caster can't start an ability while it is casting another one: an ability
-- that comes due during a cast is cast right after it instead. The queue keeps
-- the expected cast time of each pending ability and moves the bars to match,
--   * when a bar starts (predicted: a bar ending during another ability's
--     expected cast is pushed to the end of that cast, chains included),
--   * when a cast really starts (CastStart, corrects the prediction).
-- A bar is only restarted when that is worth it: a push that would leave just a
-- few seconds on it is not shown, the bar ends a bit early instead (a new very
-- short bar is distracting). TimeLeft still gives the corrected time.
--
-- Usage in a boss module:
--   local _, ns = ...
--   local queue = ns.NewCastQueue(mod, {
--   	{197546, cast = 2.2}, -- listed first = cast first on a tie
--   	{197418, cast = 2.5},
--   })
--   queue:Reset()              -- OnEngage
--   queue:Start(key, length)   -- instead of self:CDBar(key, length)
--   queue:CastStart(key)       -- on the ability's SPELL_CAST_START
--   queue:Stop(key)            -- instead of self:StopBar(key)
--
-- `cast` is the time from the cast start until the next ability can start
-- (cast time plus any gap seen in the logs). `unblocked = true` marks an ability
-- that other casts don't delay (it still delays the others).
-- `delays = {[key] = seconds}` gives a longer wait than `cast` before that one
-- ability can start (e.g. Harbaron casts no Cosmic Scythe for 8.5s after Fragment).
-- `uncertain = true` marks an ability whose cooldown varies a lot: its expected
-- cast doesn't push other bars back, only its real cast start does.
--------------------------------------------------------------------------------

local _, ns = ...

local GetTime, floor, max, abs, next, tremove = GetTime, math.floor, math.max, math.abs, next, table.remove

-- Predicted casts whose cooldowns end less than this apart may come in either order
local AMBIGUOUS = 1
-- A running bar is not moved by less than this
local MIN_CHANGE = 1
-- A running (or just ended) bar is not pushed back when the new bar would be shorter than this
local MIN_LENGTH = 5

local queue = {}
queue.__index = queue

--- Create a queue for one caster.
-- @param mod the boss module that owns the bars
-- @param spells list of {key, cast = seconds}, in tie-break order
function ns.NewCastQueue(mod, spells)
	local self = setmetatable({mod = mod, spells = {}, due = {}, shown = {}, bar = {}, text = {}, busyUntil = 0, busyFor = {}}, queue)
	for i = 1, #spells do
		local s = spells[i]
		self.spells[s[1]] = {cast = s.cast or 0, priority = i, unblocked = s.unblocked, delays = s.delays, uncertain = s.uncertain}
	end
	return self
end

--- Forget all timers (call on engage).
function queue:Reset()
	wipe(self.due)
	wipe(self.shown)
	wipe(self.bar)
	wipe(self.text)
	wipe(self.busyFor)
	self.busyUntil = 0
end

--- Seconds until the ability is expected: negative when the cast is late, nil when it has no timer.
-- The bar can end a bit earlier than this (see MIN_LENGTH).
function queue:TimeLeft(key)
	local shown = self.shown[key]
	return shown and shown - GetTime()
end

--- Start the bar of an ability (its cooldown) and push back any bar it now overlaps with.
-- @param text optional bar text (default: spell name)
function queue:Start(key, length, text)
	local due = GetTime() + length
	self.due[key] = due -- when the cooldown is over
	self.shown[key] = due -- when the cast is expected (cooldown, pushed back by other casts)
	self.bar[key] = nil -- when the bar on screen ends: none yet, Resolve starts it
	self.text[key] = text
	self:Resolve()
end

local function forget(self, key)
	self.due[key] = nil
	self.shown[key] = nil
	self.bar[key] = nil
	self.text[key] = nil
end

--- Stop the bar of an ability (it is no longer expected).
function queue:Stop(key)
	if self.shown[key] then
		self.mod:StopBar(self.text[key] or key)
	end
	forget(self, key)
	self:Resolve()
end

--- The ability started casting: nothing else can start until its cast is over.
-- Call this before starting the ability's next bar.
function queue:CastStart(key)
	forget(self, key)
	local now, spell = GetTime(), self.spells[key]
	self.busyUntil = max(self.busyUntil, now + spell.cast)
	if spell.delays then
		for other, delay in next, spell.delays do
			self.busyFor[other] = max(self.busyFor[other] or 0, now + delay)
		end
	end
	self:Resolve()
end

--- Stop all bars and return the time left on each (negative when late), e.g. for an intermission.
function queue:Pause()
	local now, left = GetTime(), {}
	for key, shown in next, self.shown do
		left[key] = shown - now
		self.mod:StopBar(self.text[key] or key)
	end
	self:Reset()
	return left
end

local pending, freeFor = {}, {}
--- Work out when each pending ability will really be cast and move the bars that changed.
-- The caster casts whatever is ready first (on a tie, the one listed first); everything
-- else that comes off cooldown before that cast is over waits for it.
function queue:Resolve()
	local now = GetTime()
	local busy = self.busyUntil > now
	local free = max(self.busyUntil, now) -- earliest time the next cast can start
	-- cooldown end of the predicted cast that sets `free`, nil when the caster is really casting or
	-- that cast was pushed back itself (then the order is certain)
	local blockerDue, blockerUnblocked
	wipe(pending)
	wipe(freeFor) -- earliest time an ability with a `delays` entry can start
	for key, untilTime in next, self.busyFor do
		freeFor[key] = untilTime
	end
	for key, due in next, self.due do
		-- a late cast with nothing blocking it can come any moment: leave its bar alone
		-- and don't predict anything after it (bars would only end later)
		if busy or (self.busyFor[key] or 0) > now or due > now then
			pending[#pending + 1] = key
		end
	end
	while #pending > 0 do
		local best, bestStart, bestRound, bestPriority
		for i = 1, #pending do
			local key = pending[i]
			local start = self.spells[key].unblocked and self.due[key] or max(self.due[key], free, freeFor[key] or 0)
			local round = floor(start * 10 + 0.5) -- within 0.1s counts as a tie
			local priority = self.spells[key].priority
			if not best or round < bestRound or (round == bestRound and priority < bestPriority) then
				best, bestStart, bestRound, bestPriority = i, start, round, priority
			end
		end
		local key = tremove(pending, best)
		local due = self.due[key]
		-- When the order of two casts can't be told, the abilities waiting behind them still wait for both:
		-- they start after the second one in either order (unless the other one is `unblocked`: cast first,
		-- this one doesn't delay it)
		local chainStart = bestStart
		if bestStart > due and blockerDue and abs(due - blockerDue) < AMBIGUOUS then
			-- two predicted casts this close can come in either order (bars are rounded down):
			-- don't push this one past the other, the real cast start corrects it. A cast that
			-- is really in progress still delays it.
			bestStart = max(due, self.busyUntil, self.busyFor[key] or 0)
			if blockerUnblocked then
				chainStart = bestStart
			end
		end
		self.shown[key] = bestStart
		local bar = self.bar[key]
		if not bar or (abs(bestStart - bar) >= MIN_CHANGE and (bestStart < bar or bestStart - now >= MIN_LENGTH)) then
			self.bar[key] = bestStart
			self.mod:CDBar(key, bestStart - now, self.text[key])
		end
		local spell = self.spells[key]
		if not spell.uncertain then -- an uncertain cast may come later: don't push the others for it
			free = max(free, chainStart + spell.cast)
			blockerDue = bestStart <= due and due or nil
			blockerUnblocked = spell.unblocked
			if spell.delays then
				for other, delay in next, spell.delays do
					freeFor[other] = max(freeFor[other] or 0, chainStart + delay)
				end
			end
		end
	end
end
