
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("King Deepbeard", 1456, 1491)
if not mod then return end
mod:RegisterEnableMob(91797)
mod.engageId = 1812


local GaseousBubblesCount = 1
--------------------------------------------------------------------------------
-- Locals
--

local bubblesOnMe = false

-- Tauri: an ability that comes due while another one is being cast waits for it
-- (Ground Slam after Quake / Gaseous Bubbles, the others after Ground Slam, Call the
-- Seas after Gaseous Bubbles), so all timers share a cast queue.
local timers = ns.NewCastQueue(mod, {
	{193051, cast = 0}, -- Call the Seas (instant)
	{193152, cast = 1.6}, -- Quake (cast takes 1.6-1.7s, a waiting Ground Slam starts 1.6-1.7s after the start)
	{193093, cast = 2.6}, -- Ground Slam (cast takes 2.6-2.8s, a waiting cast starts 2.6-2.8s after the start)
	{193018, cast = 2}, -- Gaseous Bubbles (cast takes 2.0-2.3s, a waiting cast starts 2.1-2.4s after the start)
})

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.absorb = "Absorb"
	L.absorb_text = "%s (|cff%s%.0f%%|r)"
	L.cast = "Cast"
	L.cast_text = "%.1fs (|cff%s%.0f%%|r)"
end

--------------------------------------------------------------------------------
-- Initialization
--
function mod:GetOptions()
	return {
		193051, -- Call the Seas
		{193018, "SAY", "FLASH", "INFOBOX"}, -- Gaseous Bubbles
		193093, -- Ground Slam
		{193152, "PROXIMITY"}, -- Quake
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_SUCCESS", "CallTheSeas", 193051)
	self:Log("SPELL_CAST_START", "GaseousBubbles", 193018)
	self:Log("SPELL_AURA_APPLIED", "GaseousBubblesApplied", 193018)
	self:Log("SPELL_AURA_REMOVED", "GaseousBubblesRemoved", 193018)
	self:Log("SPELL_CAST_START", "GroundSlam", 193093)
	self:Log("SPELL_CAST_START", "Quake", 193152)
 	self:Log("SPELL_DAMAGE", "Aftershock", 193171)
 	self:Log("SPELL_MISSED", "Aftershock", 193171)
end

function mod:OnEngage()
	GaseousBubblesCount = 1
	bubblesOnMe = false
	timers:Reset()
	timers:Start(193051, 20) -- Call the Seas (Tauri: 20.2)
	timers:Start(193018, 10) -- Gaseous Bubbles (Tauri: cast start 10.1)
	timers:Start(193093, 5) -- Ground Slam (Tauri: 5.1)
	timers:Start(193152, 20) -- Quake (Tauri: 20.2)
	self:OpenProximity(193152, 5) -- Quake
end

--------------------------------------------------------------------------------
-- Event Handlers
--

do
	local timer, castOver, maxAbsorb = nil, 0, 0
	local red, yellow, green = {.6, 0, 0, .6}, {.7, .5, 0}, {0, .5, 0}

	local function updateInfoBox(self, spellId)
		local castTimeLeft = castOver - GetTime()
		local castPercentage = castTimeLeft / 20
		local absorb = UnitGetTotalAbsorbs("player")
		local absorbPercentage = absorb / maxAbsorb

		local diff = castPercentage - absorbPercentage
		local hexColor = "ff0000"
		local rgbColor = red
		if diff > 0.1 then
			hexColor = "00ff00"
			rgbColor = green
		elseif diff > 0 then
			hexColor = "ffff00"
			rgbColor = yellow
		end

		self:SetInfoBar(spellId, 1, absorbPercentage, unpack(rgbColor))
		self:SetInfo(spellId, 2, L.absorb_text:format(self:AbbreviateNumber(absorb), hexColor, absorbPercentage * 100))
		self:SetInfoBar(spellId, 3, castPercentage)
		self:SetInfo(spellId, 4, L.cast_text:format(castTimeLeft, hexColor, castPercentage * 100))
	end

	function mod:GaseousBubblesApplied(args)
		if self:CheckOption(args.spellId, "INFOBOX") and self:Me(args.destGUID) then
			self:OpenInfo(args.spellId, args.spellName)
			self:SetInfo(args.spellId, 1, L.absorb)
			self:SetInfo(args.spellId, 3, L.cast)
			castOver = GetTime() + 20
			maxAbsorb = UnitGetTotalAbsorbs("player")
			timer = self:ScheduleRepeatingTimer(updateInfoBox, 0.1, self, args.spellId)
			bubblesOnMe = true
			self:Say(args.spellId)
			local _, _, duration = self:UnitDebuff("player", args.spellId)
			self:SayCountdown(args.spellId, duration, 8, 5)
			self:TargetBar(args.spellId, 20, args.destName)
			self:Flash(args.spellId)
		end
		self:TargetMessage(args.spellId, args.destName, "Personal", "Warning")
	end
	
	function mod:GaseousBubblesRemoved(args)
		if self:Me(args.destGUID) then
			self:Message(args.spellId, "Positive", "Info", CL.removed:format(args.spellName))
			self:CancelTimer(timer)
			timer = nil
			self:CloseInfo(193018)
			bubblesOnMe = false
			self:CancelSayCountdown(193018)
			self:StopBar(args.spellName, args.destName)
		end
	end
end

function mod:CallTheSeas(args)
	self:Message(args.spellId, "Attention", "Long")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 30) -- Tauri: pull:20.2, 30.0, 32.1, 30.1, 31.7 (32s ones wait for a cast)
end

function mod:GaseousBubbles(args)
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 32) -- Tauri cast start: pull:10.1, 35.4, 32.0, 32.1, 32.2 (35.4 waited for Quake and Ground Slam)
end

function mod:GroundSlam(args)
	self:Message(args.spellId, "Urgent", "Info", CL.incoming:format(args.spellName))
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 18) -- Tauri: pull:5.1, 18.0, 19.8, 18.0, 18.7, 18.0, 18.1, 18.1, 18.0, 19.0 (19.8 and 19.0 waited for Quake, 18.7 for Gaseous Bubbles)
end

function mod:Quake(args)
	self:Message(args.spellId, "Important", "Alert")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 21) -- Tauri: pull:20.2, 21.0, 22.3, 21.6, 21.0, 20.9, 21.1, 21.0 (22.3 waited for Ground Slam)
end

do
	local prev = 0
	function mod:Aftershock(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			-- players with Gaseous Bubbles may (and should) be taking damage intentionally
			if t-prev > (bubblesOnMe and 6 or 1.5) then
				prev = t
				self:Message(193152, "Personal", "Alert", CL.underyou:format(args.spellName))
			end
		end
	end
end
