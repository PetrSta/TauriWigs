
--------------------------------------------------------------------------------
-- Module Declaration
--

local mod, CL = BigWigs:NewBoss("Rokmora", 1458, 1662)
if not mod then return end
mod:RegisterEnableMob(91003, 97720, 96247, 98406, 91006, 91001, 91000, 105636)
mod.engageId = 1790

--------------------------------------------------------------------------------
-- Locals
--

local ShatterCount = 0
local SkitterMarks = {} -- marks currently free, in the order they are handed out
local SkitterMarked = {} -- guid -> mark

-- one option per raid mark to keep it off the Skitters, blue square (6) and orange circle (2) are skipped by default
local skipMarkOption = {}
for icon = 8, 1, -1 do
	skipMarkOption[icon] = (icon == 6 or icon == 2) and ("custom_on_skitter_skip_"..icon) or ("custom_off_skitter_skip_"..icon)
end

--------------------------------------------------------------------------------
-- Localization
--

local L = mod:GetLocale()
if L then
	L.warmup_text = "Rokmora Active"
	L.warmup_trigger = "Navarrogg?! Betrayer! You would lead these intruders against us?!"
	L.warmup_trigger_2 = "Either way, I will enjoy every moment of it. Rokmora, crush them!"

	L.custom_on_skitter_marker = "Blightshard Skitter marker"
	L.custom_on_skitter_marker_desc = "Marks the Blightshard Skitters with raid marks, highest mark first, skipping the marks excluded below. Requires leader or assist."
	L.custom_on_skitter_marker_icon = 8
	L.skitter_skip_header = "Marks to never put on a Skitter"
	for icon, option in next, skipMarkOption do
		L[option] = ("Skip |T%d:0|t"):format(137000 + icon)
		L[option.."_desc"] = ("Never put this mark (|T%d:0|t) on a Blightshard Skitter."):format(137000 + icon)
		L[option.."_icon"] = icon
	end
end

--------------------------------------------------------------------------------
-- Initialization
--

function mod:GetOptions()
	return {
		"warmup",
		188169, -- Razor Shards
		188114, -- Shatter
		192800, -- Choking Dust
		{187793, "FLASH"}, -- Brittle
		"custom_on_skitter_marker",
		skipMarkOption[8],
		skipMarkOption[7],
		skipMarkOption[6],
		skipMarkOption[5],
		skipMarkOption[4],
		skipMarkOption[3],
		skipMarkOption[2],
		skipMarkOption[1],
	}, {
		[skipMarkOption[8]] = L.skitter_skip_header,
	}
end

local function resetSkitterMarks(self)
	wipe(SkitterMarked)
	wipe(SkitterMarks)
	for icon = 8, 1, -1 do
		if not self:GetOption(skipMarkOption[icon]) then
			SkitterMarks[#SkitterMarks+1] = icon
		end
	end
end

function mod:OnBossEnable()
	self:RegisterEvent("CHAT_MSG_MONSTER_YELL", "Warmup")
	self:Log("SPELL_CAST_START", "RazorShards", 188169)
	self:Log("SPELL_CAST_START", "Shatter", 188114)

	self:Log("SPELL_AURA_APPLIED", "ChokingDustDamage", 192800)
	self:Log("SPELL_PERIODIC_DAMAGE", "ChokingDustDamage", 192800)
	self:Log("SPELL_PERIODIC_MISSED", "ChokingDustDamage", 192800)
	self:Log("SPELL_SUMMON", "Brittle", 187793)
	self:Death("SkitterDeath", 97720)
	self:RegisterTargetEvents("SkitterMark")
	resetSkitterMarks(self)
end

function mod:OnEngage()
	resetSkitterMarks(self)
	ShatterCount = 1
	self:CDBar(188169, 25) -- Razor Shards
	self:CDBar(188114, 20) -- Shatter
end

--------------------------------------------------------------------------------
-- Event Handlers
--

function mod:SkitterMark(event, unit, guid)
	if self:GetOption("custom_on_skitter_marker") and self:MobId(guid) == 97720 and not SkitterMarked[guid] then
		local icon = tremove(SkitterMarks, 1)
		if icon then
			SetRaidTarget(unit, icon)
			SkitterMarked[guid] = icon
		end
	end
end

function mod:SkitterDeath(args)
	local icon = SkitterMarked[args.destGUID]
	if icon then
		SkitterMarked[args.destGUID] = nil
		-- put it back in order so the highest free mark is used next
		local pos = #SkitterMarks + 1
		for i = 1, #SkitterMarks do
			if SkitterMarks[i] < icon then
				pos = i
				break
			end
		end
		tinsert(SkitterMarks, pos, icon)
	end
end

function mod:Warmup(event, msg)
	if msg == L.warmup_trigger then
		self:Bar("warmup", 23.41, L.warmup_text, "achievement_dungeon_neltharionslair")
	elseif msg == L.warmup_trigger_2 then
		self:Bar("warmup", 9.7, L.warmup_text, "achievement_dungeon_neltharionslair")
	end
end

function mod:RazorShards(args)
	self:Message(args.spellId, "Urgent", "Warning", CL.incoming:format(args.spellName))
	self:CDBar(args.spellId, 29) -- pull:26.0, 29.1, 29.0, 29.1, 32.3 (held by Shatter), 29.1
	-- Shatter coming due during the 3.8s cast is held until the cast ends (log: 0.0-0.7s after)
	local shatterText = CL.count:format(self:SpellName(188114), ShatterCount)
	local shatterLeft = self:BarTimeLeft(shatterText)
	if shatterLeft == 0 then
		shatterText = self:SpellName(188114) -- first bar from OnEngage has no count
		shatterLeft = self:BarTimeLeft(shatterText)
	end
	if shatterLeft > 0 and shatterLeft < 3.8 then
		self:CDBar(188114, 3.8, shatterText)
	end
end

function mod:Brittle(args)
	if self:BarTimeLeft(188114) > 5 or self:BarTimeLeft(CL.count:format(self:SpellName(188114), ShatterCount)) > 5 then
		self:CDBar(187793, 5)
	end
	self:Message(187793, "Attention", "Info", CL.spawned:format(self:SpellName(215929)))
end

function mod:Shatter(args)
	BrittleTimeLeft = self:BarTimeLeft(187793)
	self:Message(args.spellId, "Attention", "Alert", CL.count:format(args.spellName, ShatterCount))
	ShatterCount = ShatterCount + 1
	self:CDBar(args.spellId, 24, CL.count:format(args.spellName, ShatterCount))
	self:CastBar(188114, 4.3)
	-- Razor Shards coming due during the 4.3s cast is held until the cast ends (log: starts right as Shatter finishes)
	local shardsLeft = self:BarTimeLeft(188169)
	if shardsLeft > 0 and shardsLeft < 4.3 then
		self:CDBar(188169, 4.3)
	end
	if BrittleTimeLeft > 0.9 and BrittleTimeLeft < 3.3 then
		self:Message(187793, "Urgent", "Punch", CL.custom_sec:format(CL.spawned:format(self:SpellName(215929)), BrittleTimeLeft))
	elseif BrittleTimeLeft > 3.2 and BrittleTimeLeft < 4.4 then
		self:Message(187793, "Important", "Bam", CL.custom_sec:format(CL.spawned:format(self:SpellName(215929)), BrittleTimeLeft))
		self:Flash(187793)
	end
end

do
	local prev = 0
	function mod:ChokingDustDamage(args)
		if self:Me(args.destGUID) then
			local t = GetTime()
			if t-prev > 2 then
				prev = t
				self:Message(args.spellId, "Personal", "Alarm", CL.underyou:format(args.spellName))
			end
		end
	end
end

