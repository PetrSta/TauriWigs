
--------------------------------------------------------------------------------
-- Module Declaration
--

local _, ns = ...
local mod, CL = BigWigs:NewBoss("Naltira", 1516, 1500)
if not mod then return end
mod:RegisterEnableMob(98207, 98759, 110966) -- Naltira, Vicious Manafang
mod.engageId = 1826

--------------------------------------------------------------------------------
-- Locals
--

-- Tauri: Blink Strikes and Nether Venom have a 30.0s cooldown, Tangled Web 22.0s.
-- Tangled Web is cast on time even during a Blink Strikes / Nether Venom (it cuts
-- them short), and nothing else starts until 6.5-6.7s after its cast start, so
-- a Blink Strikes / Nether Venom due then comes 6.5s+ after the Tangled Web.
local timers = ns.NewCastQueue(mod, {
	{200227, cast = 6.5, unblocked = true}, -- Tangled Web
	{-12687, cast = 5.8}, -- Blink Strikes (two blinks, 199809 until the last channel ends)
	{200024, cast = 3.3}, -- Nether Venom (cast twice)
})

local WEB_CD, WEB_BLOCK = 22, 6.5

-- Start a Blink Strikes / Nether Venom bar, after the Tangled Web it comes due in.
-- The queue doesn't push a cast due less than 1s after another predicted cast (the
-- order of two predicted casts can't be told), but Tangled Web always comes on time
-- (every 22.0s), so a cast due 0.5-0.7s after it is certain to wait (4 of 15 casts in
-- the log). Without this the bar runs out and then jumps to 6.5s at the Tangled Web.
local function startTimer(key, length, text)
	local web = timers:TimeLeft(200227)
	if web and length >= web then
		local w = web + WEB_CD * math.floor((length - web) / WEB_CD) -- the last Tangled Web before
		if length < w + WEB_BLOCK then
			length = w + WEB_BLOCK
		end
	end
	timers:Start(key, length, text)
end

local blinkCount = 0 -- blinks in the current Blink Strikes
local BlinkStrikesCount = 1 -- the next Blink Strikes
local TangledWebIconCount = 0

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.vicious_manafang = -13765
	L.vicious_manafang_desc = -13766 -- Devour
	L.vicious_manafang_icon = "inv_misc_monsterspidercarapace_01"
end

--------------------------------------------------------------------------------
-- Initialization
--
local TangledWebMarker = mod:AddMarkerOption(true, "player", 1, 200284, 1, 2, 3, 4, 5, 6) -- Tangled Web
function mod:GetOptions()
	return {
		-12687, -- Blink Strikes
		{200040, "FLASH"}, -- Nether Venom
		{200227, "FLASH"}, -- Tangled Web
		200024, -- Nether Venom
		{200284, "PROXIMITY"}, -- Tangled Web
		TangledWebMarker,
		"vicious_manafang", -- Vicious Manafang
		{211543, "SAY"}, -- Devour
	}, {
		[211543] = L.vicious_manafang,
	}
end

function mod:OnBossEnable()
	self:Log("SPELL_CAST_START", "TangledWeb", 200227)
	self:Log("SPELL_CAST_START", "NetherVenom", 200024)
	self:Log("SPELL_PERIODIC_DAMAGE", "NetherVenomDamage", 200040)
	self:Log("SPELL_AURA_APPLIED", "TangledWebApplied", 200284)
	self:Log("SPELL_AURA_REMOVED", "TangledWebRemoved", 200284)
	self:Log("SPELL_AURA_APPLIED", "Devour", 211543)

	-- no CLEU events for Blink Strikes and the Vicious Manafang spawns
	self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", nil, "boss1")
end

local function blinkText(self)
	return CL.count:format(self:SpellName(-12687), BlinkStrikesCount)
end

function mod:OnEngage()
	blinkCount = 0
	BlinkStrikesCount = 1
	TangledWebIconCount = 0

	timers:Reset()
	timers:Start(-12687, 15.7, blinkText(self)) -- Blink Strikes (15.8)
	timers:Start(200024, 24.5) -- Nether Venom (24.7)
	timers:Start(200227, 34.5) -- Tangled Web (34.7)
	if not self:Normal() then
		self:Bar("vicious_manafang", 20, L.vicious_manafang, L.vicious_manafang_icon) -- Vicious Manafang (20.1)
	end
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:UNIT_SPELLCAST_SUCCEEDED(_, _, spellName, _, _, spellId)
	if spellId == 199809 then -- Blink Strikes starts (199810 is each of its two blinks)
		self:StopBar(blinkText(self))
		timers:CastStart(-12687)
		blinkCount = 0
		BlinkStrikesCount = BlinkStrikesCount + 1
		startTimer(-12687, 30, blinkText(self)) -- Tauri: 30.0, later after a Tangled Web
	elseif spellId == 199810 then -- Blink Strikes: blink
		blinkCount = blinkCount + 1
		self:Message(-12687, "Urgent", "Alert", CL.count:format(spellName, blinkCount))
	elseif spellId == 220788 then -- Heroic Add Spawner: a Vicious Manafang, every 20.0s
		self:Message("vicious_manafang", "Attention", self:Tank() and "Info", CL.spawned:format(self:SpellName(L.vicious_manafang)), false)
		self:Bar("vicious_manafang", 20, L.vicious_manafang, L.vicious_manafang_icon)
	end
end

function mod:TangledWeb(args)
	self:Message(args.spellId, "Urgent", "Long")
	timers:CastStart(args.spellId)
	timers:Start(args.spellId, 22) -- Tauri: 21.9-22.1
end

function mod:Devour(args)
	self:TargetMessage(args.spellId, args.destName, "Important", "Info", nil, nil, true)
	if self:Me(args.destGUID) then
		self:Say(args.spellId)
	end
end

do
	local targets, isOnMe = {}
	local function printTarget(self, spellId)
		if isOnMe then
			self:OpenProximity(spellId, 30, targets)
		end
		self:TargetMessage(spellId, self:ColorName(targets), "Attention", "Warning")
		wipe(targets)
		isOnMe = nil
	end

	function mod:TangledWebApplied(args)
		targets[#targets+1] = args.destName
		if #targets == 1 then
			self:ScheduleTimer(printTarget, 0.1, self, args.spellId)
		end
		if self:Me(args.destGUID) then
			isOnMe = true
		end
		if self:GetOption(TangledWebMarker) then
			local icon = (TangledWebIconCount % 6) + 1
			SetRaidTarget(args.destName, icon)
			TangledWebIconCount = TangledWebIconCount + 1
		end
	end

	function mod:TangledWebRemoved(args)
		if self:Me(args.destName) then
			self:Message(args.spellId, "Positive", nil, CL.removed:format(args.spellName))
			self:CloseProximity(args.spellId)
		end
		if self:GetOption(TangledWebMarker) then
			SetRaidTarget(args.destName, 0)
		end
	end
end

do
	local prev = 0
	function mod:NetherVenom(args)
		local t = GetTime()
		if t-prev > 5 then -- cast twice, 2.1s apart (once when a Tangled Web cuts it short)
			prev = t
			self:Message(args.spellId, "Urgent")
			timers:CastStart(args.spellId)
			startTimer(args.spellId, 30) -- Tauri: 30.0, later after a Tangled Web
		end
	end
end

do
	local prev = 0
	function mod:NetherVenomDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Flash(args.spellId)
				self:Message(args.spellId, "Personal", "Alarm", CL.underyou:format(args.spellName))
			end
		end
	end
end
