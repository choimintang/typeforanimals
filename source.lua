local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
assert(LocalPlayer ~= nil, "HuntHub: LocalPlayer unavailable")

local function safeGetIdentity()
	local fn = (typeof(getthreadidentity) == "function" and getthreadidentity)
		or (typeof(getidentity) == "function" and getidentity)
		or (typeof(syn) == "table" and typeof(syn.get_thread_identity) == "function" and syn.get_thread_identity)
		or nil
	if fn ~= nil then
		local ok, id = pcall(fn)
		if ok and typeof(id) == "number" then
			return id
		end
	end
	return nil
end

local function safeSetIdentity(id)
	if id == nil then
		return
	end
	local fn = (typeof(setthreadidentity) == "function" and setthreadidentity)
		or (typeof(setidentity) == "function" and setidentity)
		or (typeof(syn) == "table" and typeof(syn.set_thread_identity) == "function" and syn.set_thread_identity)
		or nil
	if fn ~= nil then
		pcall(fn, id)
	end
end

local ExecIdentity = safeGetIdentity()

local function restoreExecIdentity(targetId)
	local desired = targetId or ExecIdentity
	if desired ~= nil then
		local cur = safeGetIdentity()
		if cur ~= desired then
			safeSetIdentity(desired)
		end
	end
end

local function safeGetEnv()
	if typeof(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and typeof(env) == "table" then
			return env
		end
	end
	return nil
end

local Env = safeGetEnv()
if Env and typeof(Env.HuntHubCleanup) == "function" then
	local ok, err = pcall(Env.HuntHubCleanup)
	if not ok then
		warn("HuntHub prior cleanup failed: " .. tostring(err))
	end
end

local CONFIG_FOLDER = "HuntHub"
local CONFIG_FILE = "config"
local CONFIG_PATH = CONFIG_FOLDER .. "/" .. CONFIG_FILE .. ".rfld"

local SCRIPT_VERSION = "2.0.3"
local SCRIPT_CHANNEL = "main"
local REMOTE_SOURCE_URL = "https://raw.githubusercontent.com/choimintang/typeforanimals/refs/heads/" .. SCRIPT_CHANNEL .. "/source.lua"

local ThemeChoices = {
	"Ocean",
	"Default",
	"AmberGlow",
	"Amethyst",
	"Bloom",
	"DarkBlue",
	"Green",
	"Light",
	"Serenity",
}

local TierChoices = {
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
	"Humanoid",
	"Secret",
	"Ancient",
	"Divine",
	"Ethereal",
	"Cosmic",
	"Eternal",
	"Infinite",
	"Mystery",
	"Scaled",
	"Event",
}

local MinRarityChoices = { "Any" }
for _, tierName in ipairs(TierChoices) do
	table.insert(MinRarityChoices, tierName)
end

local StaticSizeChoices = {
	{ 1, "Normal" },
	{ 2, "Big" },
	{ 3, "Large" },
	{ 5, "Huge" },
	{ 10, "Massive" },
	{ 20, "Gigantic" },
	{ 30, "Colossal" },
	{ 40, "Titanic" },
}

local MinSizeChoices = { "Any" }
local SizeRankMap = {}
for i, entry in ipairs(StaticSizeChoices) do
	table.insert(MinSizeChoices, entry[2])
	SizeRankMap[entry[2]] = entry[1]
end

local StaticMutationChoices = {
	"None",
	"Silver",
	"Gold",
	"Ruby",
	"Rainbow",
}

local MutationChoices = {}
local MutationRankMap = {
	None = 0,
	Silver = 1.5,
	Gold = 3,
	Ruby = 5,
	Rainbow = 10,
	Frost = 15,
}
for _, mutName in ipairs(StaticMutationChoices) do
	table.insert(MutationChoices, mutName)
end

local TargetPriorityChoices = {
	"Best Cash (Game Value)",
	"Best Odds (Rarest)",
	"Rarity > Size > Mutation",
	"Rarity > Mutation > Size",
	"Mutation > Rarity > Size",
	"Size > Rarity > Mutation",
}

local StaticScopeAreas = {
	{ 0, "Farm" },
	{ 25, "Ancient Forest" },
	{ 750, "Scorched Desert" },
	{ 3000, "Jungle Ruins" },
	{ 15000, "Frozen Tundra" },
	{ 50000, "Rot Swamp" },
	{ 940000, "Coral Reef" },
	{ 5300000, "Abyss" },
	{ 21000000, "Red Canyon" },
	{ 84000000, "Crystal Cave" },
	{ 370000000, "Magma Forge" },
	{ 1800000000, "Haunted Grave" },
	{ 7000000000, "Storm Peaks" },
	{ 30000000000, "Toxic Wasteland" },
	{ 140000000000, "Sky Islands" },
	{ 700000000000, "Lost Temple" },
	{ 2700000000000, "Neon City" },
	{ 18000000000000, "Deep Space" },
}

local StaticFarmPrices = {
	[2] = 20000,
	[3] = 40000000,
	[4] = 50000000000,
	[5] = 30000000000000,
	[6] = 1e16,
}

local Defaults = {
	AutoCycle = false,
	TrainSecs = 60,
	HuntSecs = 60,
	AutoTrain = false,
	AutoHunt = false,
	AutoHuntEvent = true,
	MinRarity = "Any",
	MinSize = "Any",
	SelectedMutations = {},
	TargetPriority = "Best Cash (Game Value)",
	AutoCompleteIndex = false,
	AutoEquipBest = false,
	AutoSellPets = false,
	AutoKeyboard = false,
	AutoPenUpgrade = false,
	AutoDeskUpgrade = false,
	AutoOfflineClaim = false,
	AutoFreeChest = false,
	LuckySwitch = false,
	RareCatchNotify = true,
	ScopeArea = "Max (Auto)",
	UiTheme = "Ocean",
	AntiAfk = true,
}

local State = {
	AutoCycle = Defaults.AutoCycle,
	TrainSecs = Defaults.TrainSecs,
	HuntSecs = Defaults.HuntSecs,
	AutoTrain = Defaults.AutoTrain,
	AutoHunt = Defaults.AutoHunt,
	AutoHuntEvent = Defaults.AutoHuntEvent,
	MinRarity = Defaults.MinRarity,
	MinSize = Defaults.MinSize,
	SelectedMutations = {},
	TargetPriority = Defaults.TargetPriority,
	AutoCompleteIndex = Defaults.AutoCompleteIndex,
	AutoEquipBest = Defaults.AutoEquipBest,
	AutoSellPets = Defaults.AutoSellPets,
	AutoKeyboard = Defaults.AutoKeyboard,
	AutoPenUpgrade = Defaults.AutoPenUpgrade,
	AutoDeskUpgrade = Defaults.AutoDeskUpgrade,
	AutoOfflineClaim = Defaults.AutoOfflineClaim,
	AutoFreeChest = Defaults.AutoFreeChest,
	LuckySwitch = Defaults.LuckySwitch,
	RareCatchNotify = Defaults.RareCatchNotify,
	ScopeArea = Defaults.ScopeArea,
	UiTheme = Defaults.UiTheme,
	AntiAfk = Defaults.AntiAfk,
}

local Runtime = {
	Unloaded = false,
	Resetting = false,
	UiMuteDepth = 0,
	MoveToken = 0,
	Walking = false,
	CycleTrainActive = false,
	CycleHuntActive = false,
	EventHuntActive = false,
	ActiveEventName = "",
	PrevScopeAreaBeforeEvent = "",
	PrevScopeAreaBeforeIndex = "",
	LastEventCheckAt = 0,
	LastQuestStatus = "",
	LastSellAt = 0,
	EventCheckRunning = false,
	LastMutationText = "",
	AfkZoneCache = nil,
	CreaturesStageCache = nil,
	CreaturesStageNames = nil,
	VirtualUser = nil,
	VirtualInputManager = nil,
	IndexGen = 0,
	IndexTask = nil,
	IndexActive = false,
	IndexAreaIdx = 0,
	IndexAreaName = "",
	IndexAreaLeft = 0,
	IndexTotalUnlocked = 0,
	IndexTotalAnimals = 0,
	IndexUnindexed = {},
	IndexMissingTiers = {},
	IndexMissingPreview = "",
	IndexCompleteNotified = false,
	LastIndexStatus = "",
	CycleGen = 0,
	TrainGen = 0,
	HuntGen = 0,
	TypeGen = 0,
	PetGen = 0,
	ExtraGen = 0,
	ResetGen = 0,
	StatusGen = 0,
	ModeGen = 0,
	LuckyGen = 0,
	CycleTask = nil,
	TrainTask = nil,
	HuntTask = nil,
	TypeTask = nil,
	PetTask = nil,
	ExtraTask = nil,
	StatusTask = nil,
	ResetTask = nil,
	LuckyTask = nil,
	SeatExitAt = 0,
	LastCutsceneSkipAt = 0,
	LastScopeUseAt = 0,
	LastScopeStage = 0,
	LastScopeApplyPts = 0,
	SharedCache = {},
	SharedFailAt = {},
	ClientCache = {},
	ClientFailAt = {},
	Remotes = {},
	RemoteFailAt = {},
	RemoteMissingUntil = {},
	PendingIds = {},
	SkipIds = {},
	TypeSkipWords = {},
	TypeAcceptedLabels = setmetatable({}, { __mode = "k" }),
	ClickedTaps = setmetatable({}, { __mode = "k" }),
	PetsSnapshot = {},
	MaxEquipped = 0,
	CaughtCount = 0,
	TypeSubmitCount = 0,
	BoostClickCount = 0,
	TypeStuckSince = 0,
	TypeAttemptSeq = 0,
	TypePreferCaptureFocus = false,
	TypeSessionLockedGui = nil,
	TypeSessionLockedAt = 0,
	NextShotAt = 0,
	InputOwner = "none",
	InFlight = nil,
	LastInputAt = 0,
	LastSubmittedWord = "",
	LastSubmittedAt = 0,
	RefusalStreak = 0,
	InputPauseUntil = 0,
	HuntListenersBound = false,
	PetListenersBound = false,
	ExtraListenersBound = false,
	Connections = {},
	AntiAfkConn = nil,
	ResetArmedUntil = 0,
	ScopeAreaMap = {},
	ScopeAreaOptions = { "Max (Auto)" },
	Status = {
		Cycle = "",
		Train = "",
		Hunt = "",
		Type = "",
	},
	LastRenderedStatus = "",
	LastPetStatus = "",
	LastResetStatus = "",
	LastScopeInfoText = "",
	LastTelemetryText = "",
	LastBestCatchText = "",
	LastServerSyncText = "",
	EquipNextIn = 0,
	LastEquipAutoAt = 0,
	LastMoneyTriggerAt = 0,
	LastPenUpgradeAt = 0,
	LastDeskUpgradeAt = 0,
	LastKeyboardUpgradeAt = 0,
	SessionStartedAt = os.clock(),
	AdaptiveShotMargin = 0.015,
	CleanCatchStreak = 0,
	BestCatchCash = 0,
	BestCatchSummary = "",
	LastTargetSummary = "",
	AnimalMetaCache = {},
	StageZBoundsCache = {},
	TierLookupMap = nil,
	HerdViewCache = nil,
	HerdViewConn = nil,
	LensWatchInst = nil,
	LensWatchConns = {},
	HuntWakeSignal = Instance.new("BindableEvent"),
	TypeWakeSignal = Instance.new("BindableEvent"),
	WakeCleanups = {},
	HuntWakeSeq = 0,
	TypeWakeSeq = 0,
	SyncCounts = { Areas = 0, Tiers = 0, Sizes = 0, Mutations = 0 },
	SyncInProgress = false,
	ReloadInProgress = false,
	Window = nil,
	Rayfield = nil,
	Elements = {},
}

local function isFiniteNumber(value)
	return typeof(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function clampNumber(value, minVal, maxVal, fallback)
	if not isFiniteNumber(value) then
		return fallback
	end
	if value < minVal then
		return minVal
	end
	if value > maxVal then
		return maxVal
	end
	return value
end

local function validateChoice(raw, allowed, fallback)
	local candidate = raw
	if typeof(raw) == "table" then
		candidate = raw[1]
	end
	if typeof(candidate) == "string" then
		for _, opt in ipairs(allowed) do
			if opt == candidate then
				return candidate
			end
		end
	end
	return fallback
end

local function parseDurationSeconds(raw, fallbackSeconds)
	local num = nil
	if typeof(raw) == "number" then
		num = raw
	elseif typeof(raw) == "string" then
		local s = string.lower(string.match(raw, "^%s*(.-)%s*$") or "")
		local minPart = string.match(s, "^(%d+%.?%d*)m$")
		local secPart = string.match(s, "^(%d+%.?%d*)s$")
		if minPart ~= nil then
			num = tonumber(minPart) and (tonumber(minPart) * 60) or nil
		elseif secPart ~= nil then
			num = tonumber(secPart)
		else
			num = tonumber(s)
		end
	end
	if not isFiniteNumber(num) then
		return fallbackSeconds or 60, false
	end
	local floored = math.floor(num)
	return clampNumber(floored, 5, 3600, fallbackSeconds or 60), true
end

local function setStatusField(field, text)
	if typeof(text) == "string" then
		Runtime.Status[field] = text
	end
end

local function validateMultiChoice(raw, allowed)
	local selected = {}
	local allowedMap = {}
	for _, opt in ipairs(allowed) do
		allowedMap[opt] = true
	end
	if typeof(raw) == "table" then
		for _, v in ipairs(raw) do
			if typeof(v) == "string" and allowedMap[v] then
				selected[v] = true
			end
		end
	elseif typeof(raw) == "string" and allowedMap[raw] then
		selected[raw] = true
	end
	return selected
end

local function hasSelectedMutations()
	for _ in pairs(State.SelectedMutations) do
		return true
	end
	return false
end

local function formatSelectedMutations()
	local out = {}
	for _, name in ipairs(MutationChoices) do
		if State.SelectedMutations[name] then
			table.insert(out, name)
		end
	end
	if #out == 0 then
		return "All"
	end
	return table.concat(out, ", ")
end

local TypeIgnoreWords = {
	LIVE = true,
	CONNECTED = true,
	TYPE = true,
	LEAVE = true,
	ENTER = true,
	SEARCHING = true,
}

local function isEventHuntOverrideActive()
	return State.AutoHuntEvent == true and Runtime.EventHuntActive == true
end

local function isIndexHuntOverrideActive()
	if isEventHuntOverrideActive() then
		return false
	end
	return State.AutoCompleteIndex == true and Runtime.IndexActive == true
end

local function isTrainPhaseActive()
	if isEventHuntOverrideActive() or isIndexHuntOverrideActive() then
		return false
	end
	return State.AutoTrain or Runtime.CycleTrainActive
end

local function isHuntActive()
	if isEventHuntOverrideActive() or isIndexHuntOverrideActive() then
		return true
	end
	return (State.AutoHunt or Runtime.CycleHuntActive) and not isTrainPhaseActive()
end

local function rarityTag()
	if isIndexHuntOverrideActive() then
		local areaTxt = Runtime.IndexAreaName ~= "" and Runtime.IndexAreaName or "Index"
		return string.format("IDX %s (%d left)", areaTxt, Runtime.IndexAreaLeft)
	end
	local parts = { State.MinRarity == "Any" and "All" or (State.MinRarity .. "+") }
	if State.MinSize ~= "Any" then
		table.insert(parts, State.MinSize .. "+")
	end
	if hasSelectedMutations() then
		table.insert(parts, formatSelectedMutations())
	end
	return table.concat(parts, " ")
end

local function withExecIdentity(fn)
	local prevId = safeGetIdentity()
	if ExecIdentity ~= nil and prevId ~= ExecIdentity then
		safeSetIdentity(ExecIdentity)
	end
	local ok, result = pcall(fn)
	restoreExecIdentity(prevId or ExecIdentity)
	return ok, result
end

local function isUiMuted()
	return Runtime.Resetting or Runtime.UiMuteDepth > 0
end

local function safeSetLabel(labelHandle, text, cacheKey)
	if Runtime.Unloaded or typeof(text) ~= "string" then
		return
	end
	if Runtime[cacheKey] == text then
		return
	end
	if labelHandle ~= nil and typeof(labelHandle.Set) == "function" then
		local ok, err = withExecIdentity(function()
			labelHandle:Set(text)
		end)
		if ok then
			Runtime[cacheKey] = text
		else
			local now = os.clock()
			local failKey = "Label." .. tostring(cacheKey)
			if Runtime.RemoteFailAt[failKey] == nil or now >= Runtime.RemoteFailAt[failKey] then
				Runtime.RemoteFailAt[failKey] = now + 10
				warn("HuntHub label update failed: " .. tostring(err))
			end
		end
	end
end

local function setPetStatus(text)
	safeSetLabel(Runtime.Elements.PetStatusLabel, "Pets: " .. text, "LastPetStatus")
end

local function setIndexStatus(text)
	safeSetLabel(Runtime.Elements.IndexStatusLabel, "Index: " .. text, "LastIndexStatus")
end

local function setMutationSelectedLabel()
	safeSetLabel(Runtime.Elements.MutationsLabel, "Active Mutations: " .. formatSelectedMutations(), "LastMutationText")
end

local function safeSetElement(elem, value)
	if elem ~= nil and typeof(elem.Set) == "function" then
		local ok, err = withExecIdentity(function()
			elem:Set(value)
		end)
		if not ok then
			warn("HuntHub element set failed: " .. tostring(err))
		end
	end
end

local function setElementMuted(elem, value)
	if elem == nil or typeof(elem.Set) ~= "function" or Runtime.Unloaded then
		return
	end
	Runtime.UiMuteDepth = Runtime.UiMuteDepth + 1
	safeSetElement(elem, value)
	Runtime.UiMuteDepth = math.max(0, Runtime.UiMuteDepth - 1)
end

local function setScopeAreaDropdownUi(choice)
	setElementMuted(Runtime.Elements.ScopeArea, { choice })
end

local function formatShortNumber(n)
	if not isFiniteNumber(n) then
		return "?"
	end
	if n >= 1e15 then
		return string.format("%.1fQ", n / 1e15)
	elseif n >= 1e12 then
		return string.format("%.1fT", n / 1e12)
	elseif n >= 1e9 then
		return string.format("%.1fB", n / 1e9)
	elseif n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e3 then
		return string.format("%.1fK", n / 1e3)
	end
	return tostring(math.floor(n))
end

local function setResetStatus(text)
	safeSetLabel(Runtime.Elements.ResetStatusLabel, "Config: " .. text, "LastResetStatus")
end

local function composeStatusText()
	if isEventHuntOverrideActive() then
		local evName = Runtime.ActiveEventName ~= "" and Runtime.ActiveEventName or "Event"
		if LocalPlayer:GetAttribute("TypingHunt") and Runtime.Status.Type ~= "" then
			return "[" .. evName .. "] " .. Runtime.Status.Type
		end
		if Runtime.Status.Hunt ~= "" then
			return "[" .. evName .. "] " .. Runtime.Status.Hunt
		end
		return "[" .. evName .. "] Hunting | " .. rarityTag() .. " | Caught: " .. tostring(Runtime.CaughtCount)
	end
	if State.AutoCycle and Runtime.Status.Cycle ~= "" then
		return Runtime.Status.Cycle
	end
	if isTrainPhaseActive() and Runtime.Status.Train ~= "" then
		return Runtime.Status.Train
	end
	if isHuntActive() then
		if LocalPlayer:GetAttribute("TypingHunt") and Runtime.Status.Type ~= "" then
			return Runtime.Status.Type
		end
		if Runtime.Status.Hunt ~= "" then
			return Runtime.Status.Hunt
		end
		return "Hunting | " .. rarityTag() .. " | Caught: " .. tostring(Runtime.CaughtCount)
	end
	return "Idle"
end

local function notifyUser(title, content, duration)
	if Runtime.Unloaded or Runtime.Rayfield == nil or typeof(Runtime.Rayfield.Notify) ~= "function" then
		return
	end
	local ok, err = withExecIdentity(function()
		Runtime.Rayfield:Notify({
			Title = title,
			Content = content,
			Duration = duration or 4,
		})
	end)
	if not ok then
		warn("HuntHub notify failed: " .. tostring(err))
	end
end

local function cancelThread(handle)
	if typeof(handle) == "thread" and handle ~= coroutine.running() then
		local wakeClean = Runtime.WakeCleanups[handle]
		if wakeClean ~= nil then
			Runtime.WakeCleanups[handle] = nil
			pcall(wakeClean)
		end
		local ok, err = pcall(task.cancel, handle)
		if not ok then
			warn("HuntHub task cancel failed: " .. tostring(err))
		end
	end
end

local syncEventHuntState = nil
local applyScopeArea = nil
local refreshIndexPlan = nil
local updateQuestStatusLabel = nil
local syncLiveGameData = nil
local hotReloadScript = nil
local reconcileActiveMode = nil

local function wakeHuntLoop()
	Runtime.HuntWakeSeq = Runtime.HuntWakeSeq + 1
	if Runtime.HuntWakeSignal ~= nil and not Runtime.Unloaded then
		Runtime.HuntWakeSignal:Fire()
	end
end

local function wakeTypeLoop()
	Runtime.TypeWakeSeq = Runtime.TypeWakeSeq + 1
	if Runtime.TypeWakeSignal ~= nil and not Runtime.Unloaded then
		Runtime.TypeWakeSignal:Fire()
	end
end

local function waitWake(signal, maxSeconds, isStillValid)
	if maxSeconds <= 0 then
		return
	end
	if Runtime.Unloaded or (isStillValid ~= nil and not isStillValid()) then
		return
	end
	if signal == nil then
		task.wait(maxSeconds)
		return
	end
	local co = coroutine.running()
	local resumed = false
	local conn = nil
	local timer = nil
	local function cleanupWake()
		resumed = true
		if Runtime.WakeCleanups[co] == cleanupWake then
			Runtime.WakeCleanups[co] = nil
		end
		if conn ~= nil then
			local c = conn
			conn = nil
			pcall(function()
				c:Disconnect()
			end)
		end
		if timer ~= nil and timer ~= coroutine.running() then
			local t = timer
			timer = nil
			pcall(task.cancel, t)
		end
	end
	local function resumeNow()
		if resumed then
			return
		end
		cleanupWake()
		if coroutine.status(co) == "suspended" then
			pcall(task.spawn, co)
		end
	end
	Runtime.WakeCleanups[co] = cleanupWake
	conn = signal.Event:Connect(resumeNow)
	timer = task.delay(maxSeconds, resumeNow)
	coroutine.yield()
	cleanupWake()
end

local function formatUptime(sec)
	sec = math.max(0, math.floor(tonumber(sec) or 0))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	if h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	return string.format("%02dm %02ds", m, s)
end

local function updateTelemetryLabels()
	if Runtime.Unloaded then
		return
	end
	local elapsed = math.max(1, os.clock() - (Runtime.SessionStartedAt or os.clock()))
	local cpm = (Runtime.CaughtCount / elapsed) * 60
	local cadenceMs = math.floor((Runtime.AdaptiveShotMargin or 0.015) * 1000 + 0.5)
	local teleText = string.format(
		"Caught: %d (%.1f/m) | Typed: %d | Uptime: %s | +%dms",
		Runtime.CaughtCount,
		cpm,
		Runtime.TypeSubmitCount,
		formatUptime(elapsed),
		cadenceMs
	)
	safeSetLabel(Runtime.Elements.TelemetryLabel, teleText, "LastTelemetryText")
	local bestText = Runtime.BestCatchSummary ~= "" and ("Best Catch: " .. Runtime.BestCatchSummary) or "Best Catch: None yet"
	if Runtime.LastTargetSummary ~= "" and isHuntActive() then
		bestText = bestText .. " | Last: " .. Runtime.LastTargetSummary
	end
	safeSetLabel(Runtime.Elements.BestCatchLabel, bestText, "LastBestCatchText")
end

local function startStatusRenderer()
	Runtime.StatusGen = Runtime.StatusGen + 1
	local myGen = Runtime.StatusGen
	cancelThread(Runtime.StatusTask)
	Runtime.StatusTask = nil
	if Runtime.Unloaded then
		return
	end
	Runtime.StatusTask = task.spawn(function()
		while not Runtime.Unloaded and myGen == Runtime.StatusGen do
			local now = os.clock()
			if State.AutoHuntEvent and now - Runtime.LastEventCheckAt >= 2.0 and typeof(syncEventHuntState) == "function" then
				Runtime.LastEventCheckAt = now
				task.spawn(syncEventHuntState)
			end
			local composed = "Status: " .. composeStatusText()
			safeSetLabel(Runtime.Elements.StatusLabel, composed, "LastRenderedStatus")
			updateTelemetryLabels()
			task.wait(0.25)
		end
		if myGen == Runtime.StatusGen then
			Runtime.StatusTask = nil
		end
	end)
end

local function pruneIdMap(map, now)
	for id, expiresAt in pairs(map) do
		if not isFiniteNumber(expiresAt) or now >= expiresAt then
			map[id] = nil
		end
	end
end

local function logRemoteError(name, err)
	local now = os.clock()
	local nextAt = Runtime.RemoteFailAt[name]
	if nextAt == nil or now >= nextAt then
		Runtime.RemoteFailAt[name] = now + 5
		warn("HuntHub " .. tostring(name) .. " failed: " .. tostring(err))
	end
end

local function safeCallback(flagName, fn)
	return function(...)
		if Runtime.Unloaded then
			return
		end
		local args = { ... }
		local argc = select("#", ...)
		local ok, err = pcall(function()
			fn(table.unpack(args, 1, argc))
		end)
		if not ok then
			logRemoteError("Callback." .. tostring(flagName), err)
		end
	end
end

local function loadSharedModule(modName)
	local cached = Runtime.SharedCache[modName]
	if typeof(cached) == "table" then
		return cached
	end
	local now = os.clock()
	local failUntil = Runtime.SharedFailAt[modName]
	if failUntil ~= nil and now < failUntil then
		return nil
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if shared == nil then
		shared = ReplicatedStorage:WaitForChild("Shared", 1)
	end
	if shared == nil then
		Runtime.SharedFailAt[modName] = now + 5
		return nil
	end
	local mod = shared:FindFirstChild(modName)
	if mod == nil or not mod:IsA("ModuleScript") then
		Runtime.SharedFailAt[modName] = now + 5
		return nil
	end
	local prevId = safeGetIdentity()
	local ok, result = pcall(require, mod)
	restoreExecIdentity(prevId or ExecIdentity)
	if not ok or typeof(result) ~= "table" then
		Runtime.SharedFailAt[modName] = now + 5
		logRemoteError("Shared." .. modName, result)
		return nil
	end
	Runtime.SharedFailAt[modName] = nil
	Runtime.SharedCache[modName] = result
	return result
end

local function loadClientModule(modName)
	local cached = Runtime.ClientCache[modName]
	if typeof(cached) == "table" then
		return cached
	end
	local now = os.clock()
	local failUntil = Runtime.ClientFailAt[modName]
	if failUntil ~= nil and now < failUntil then
		return nil
	end
	local ps = LocalPlayer:FindFirstChildOfClass("PlayerScripts")
	if ps == nil then
		Runtime.ClientFailAt[modName] = now + 5
		return nil
	end
	local clientFolder = ps:FindFirstChild("Client")
	local mod = (clientFolder and clientFolder:FindFirstChild(modName)) or ps:FindFirstChild(modName, true)
	if mod == nil or not mod:IsA("ModuleScript") then
		Runtime.ClientFailAt[modName] = now + 5
		return nil
	end
	local prevId = safeGetIdentity()
	local ok, result = pcall(require, mod)
	restoreExecIdentity(prevId or ExecIdentity)
	if not ok or typeof(result) ~= "table" then
		Runtime.ClientFailAt[modName] = now + 5
		logRemoteError("Client." .. modName, result)
		return nil
	end
	Runtime.ClientFailAt[modName] = nil
	Runtime.ClientCache[modName] = result
	return result
end

local function getRemote(name, expectedClass)
	local cached = Runtime.Remotes[name]
	if cached ~= nil and cached.Parent ~= nil and cached:IsA(expectedClass or "RemoteEvent") then
		return cached
	end
	local now = os.clock()
	local missUntil = Runtime.RemoteMissingUntil[name]
	if missUntil ~= nil and now < missUntil then
		return nil
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if remotes == nil then
		remotes = ReplicatedStorage:WaitForChild("Remotes", 1)
	end
	if remotes == nil then
		Runtime.RemoteMissingUntil[name] = now + 5
		return nil
	end
	local inst = remotes:FindFirstChild(name)
	if inst == nil then
		inst = remotes:WaitForChild(name, 1)
	end
	if inst ~= nil and inst:IsA(expectedClass or "RemoteEvent") then
		Runtime.RemoteMissingUntil[name] = nil
		Runtime.Remotes[name] = inst
		return inst
	end
	Runtime.RemoteMissingUntil[name] = now + 5
	return nil
end

local function fireRemoteSafe(name, ...)
	local remote = getRemote(name, "RemoteEvent")
	if remote == nil or remote.Parent == nil then
		return false, "missing"
	end
	local ok, err = pcall(remote.FireServer, remote, ...)
	if not ok then
		logRemoteError(name, err)
		return false, tostring(err)
	end
	return true, nil
end

local function meetsMinRarity(eggs, tier)
	if State.MinRarity == "Any" then
		return true
	end
	if eggs == nil or typeof(eggs.TierRank) ~= "table" then
		return false
	end
	if typeof(tier) ~= "string" then
		return false
	end
	local rank = eggs.TierRank[tier]
	local minRank = eggs.TierRank[State.MinRarity]
	return isFiniteNumber(rank) and isFiniteNumber(minRank) and rank >= minRank
end

local function meetsMinSize(luck, sizeVal)
	if State.MinSize == "Any" or State.MinSize == "Normal" then
		return true
	end
	local minMult = SizeRankMap[State.MinSize]
	if luck ~= nil and typeof(luck.Sizes) == "table" then
		for _, entry in ipairs(luck.Sizes) do
			if typeof(entry) == "table" and entry[3] == State.MinSize and isFiniteNumber(entry[1]) then
				minMult = entry[1]
				break
			end
		end
	end
	if not isFiniteNumber(minMult) then
		return false
	end
	local numSize = isFiniteNumber(sizeVal) and sizeVal or 1
	return numSize >= (minMult - 0.001)
end

local function meetsSelectedMutations(mutVal)
	if not hasSelectedMutations() then
		return true
	end
	if mutVal == nil or mutVal == "" or mutVal == "None" then
		return State.SelectedMutations["None"] == true
	end
	return State.SelectedMutations[mutVal] == true
end

local function getMutationRank(petsMod, mutVal)
	if typeof(mutVal) ~= "string" or mutVal == "" or mutVal == "None" then
		return 0
	end
	if petsMod ~= nil and typeof(petsMod.multiplier) == "function" then
		local okMult, m = pcall(petsMod.multiplier, mutVal)
		if okMult and isFiniteNumber(m) and m > 1 then
			return m
		end
	end
	local mapped = MutationRankMap[mutVal]
	if isFiniteNumber(mapped) then
		return mapped
	end
	return 1.1
end

local function parseScopeAreaIndex(choice)
	if typeof(choice) ~= "string" or choice == "" or choice == "Max (Auto)" then
		return 0
	end
	local mapped = Runtime.ScopeAreaMap[choice]
	if isFiniteNumber(mapped) then
		return math.floor(mapped)
	end
	local lead = tonumber(string.match(choice, "^(%d+)%."))
	if lead ~= nil then
		return math.floor(lead)
	end
	return 0
end

local function getSelectedScopeAreaIndex()
	if isEventHuntOverrideActive() or isIndexHuntOverrideActive() then
		return 0
	end
	return parseScopeAreaIndex(State.ScopeArea)
end

local function rebuildStageZBoundsCache()
	local bounds = {}
	local stagesFolder = workspace:FindFirstChild("Stages")
	if stagesFolder ~= nil then
		local scopeReach = loadSharedModule("ScopeReach")
		for _, st in ipairs(stagesFolder:GetChildren()) do
			local idx = tonumber(string.match(st.Name, "^Stage(%d+)$"))
			if idx ~= nil then
				local open = st:GetAttribute("Fogged") ~= true
				if open and scopeReach ~= nil and typeof(scopeReach.isOpen) == "function" then
					local okO, resO = pcall(scopeReach.isOpen, st)
					if okO and resO == false then
						open = false
					end
				end
				if open then
					local sZ = st:GetAttribute("StartZ")
					local eZ = st:GetAttribute("EndZ")
					if isFiniteNumber(sZ) and isFiniteNumber(eZ) then
						bounds[math.floor(idx)] = { math.min(sZ, eZ), math.max(sZ, eZ) }
					end
				end
			end
		end
	end
	Runtime.StageZBoundsCache = bounds
	return bounds
end

local function getAnimalMeta(eggs, animalName)
	local cached = Runtime.AnimalMetaCache[animalName]
	if cached ~= nil then
		return cached
	end
	local okA, isAnim = pcall(eggs.isAnimal, animalName)
	if not okA or isAnim ~= true then
		local meta = { isAnimal = false, tier = nil, rank = 0, stage = 0 }
		Runtime.AnimalMetaCache[animalName] = meta
		return meta
	end
	local tier = nil
	if typeof(eggs.tierOf) == "function" then
		local okT, tVal = pcall(eggs.tierOf, animalName)
		if okT and typeof(tVal) == "string" then
			tier = tVal
		end
	end
	local rank = 0
	if tier ~= nil and typeof(eggs.TierRank) == "table" and isFiniteNumber(eggs.TierRank[tier]) then
		rank = eggs.TierRank[tier]
	end
	local stage = 0
	if typeof(eggs.stageOf) == "function" then
		local okS, sVal = pcall(eggs.stageOf, animalName)
		if okS and isFiniteNumber(sVal) and sVal >= 1 then
			stage = math.floor(sVal)
		end
	end
	local meta = { isAnimal = true, tier = tier, rank = rank, stage = stage }
	Runtime.AnimalMetaCache[animalName] = meta
	return meta
end

local function isTargetInSelectedArea(child, hitPos, scopeReach, eggs, selectedAreaIdx, animalMeta)
	if selectedAreaIdx == nil or selectedAreaIdx <= 0 then
		return true
	end
	if hitPos ~= nil then
		local b = Runtime.StageZBoundsCache[selectedAreaIdx]
		if b ~= nil then
			return hitPos.Z >= b[1] and hitPos.Z <= b[2]
		end
		if scopeReach ~= nil and typeof(scopeReach.stageAt) == "function" then
			local okPos, _, posStage = pcall(scopeReach.stageAt, hitPos.Z)
			if okPos and isFiniteNumber(posStage) and posStage >= 1 then
				return math.floor(posStage) == selectedAreaIdx
			end
		end
	end
	if animalMeta ~= nil and isFiniteNumber(animalMeta.stage) and animalMeta.stage >= 1 then
		return animalMeta.stage == selectedAreaIdx
	end
	if eggs ~= nil and typeof(eggs.stageOf) == "function" then
		local okStage, animalStage = pcall(eggs.stageOf, child.Name)
		if okStage and isFiniteNumber(animalStage) and animalStage >= 1 then
			return math.floor(animalStage) == selectedAreaIdx
		end
	end
	return true
end

local function compareTuple(a1, b1, a2, b2, a3, b3, a4, b4, a5, b5, distA, distB)
	if a1 ~= b1 then
		return a1 > b1
	end
	if a2 ~= b2 then
		return a2 > b2
	end
	if a3 ~= b3 then
		return a3 > b3
	end
	if a4 ~= b4 then
		return a4 > b4
	end
	if a5 ~= b5 then
		return a5 > b5
	end
	return distA < distB
end

local function isBetterHuntTarget(priority, cash, odds, rank, mutRank, numSize, dist, bestCash, bestOdds, bestRank, bestMutRank, bestSize, bestDist)
	if priority == "Best Odds (Rarest)" then
		return compareTuple(odds, bestOdds, cash, bestCash, rank, bestRank, numSize, bestSize, mutRank, bestMutRank, dist, bestDist)
	elseif priority == "Rarity > Size > Mutation" then
		return compareTuple(rank, bestRank, numSize, bestSize, mutRank, bestMutRank, cash, bestCash, odds, bestOdds, dist, bestDist)
	elseif priority == "Rarity > Mutation > Size" then
		return compareTuple(rank, bestRank, mutRank, bestMutRank, numSize, bestSize, cash, bestCash, odds, bestOdds, dist, bestDist)
	elseif priority == "Mutation > Rarity > Size" then
		return compareTuple(mutRank, bestMutRank, rank, bestRank, numSize, bestSize, cash, bestCash, odds, bestOdds, dist, bestDist)
	elseif priority == "Size > Rarity > Mutation" then
		return compareTuple(numSize, bestSize, rank, bestRank, mutRank, bestMutRank, cash, bestCash, odds, bestOdds, dist, bestDist)
	end
	return compareTuple(cash, bestCash, odds, bestOdds, rank, bestRank, numSize, bestSize, mutRank, bestMutRank, dist, bestDist)
end

local function isShotCutscenePlaying()
	if Runtime.Unloaded then
		return false
	end
	local cutscene = loadClientModule("ShotCutscene")
	if cutscene ~= nil and typeof(cutscene.isPlaying) == "function" then
		local okPlay, resPlay = pcall(cutscene.isPlaying)
		if okPlay and resPlay == true then
			return true
		end
	end
	return false
end

local function trySkipCutscene()
	if Runtime.Unloaded then
		return false
	end
	local now = os.clock()
	if now - Runtime.LastCutsceneSkipAt < 0.15 then
		return false
	end
	local cutscene = loadClientModule("ShotCutscene")
	if cutscene == nil then
		return false
	end
	if not isShotCutscenePlaying() then
		return false
	end
	if typeof(cutscene.cancel) == "function" then
		Runtime.LastCutsceneSkipAt = now
		local okCancel, errCancel = pcall(cutscene.cancel)
		if okCancel then
			return true
		end
		logRemoteError("ShotCutscene.cancel", errCancel)
	end
	return false
end

local function triggerLeaveTypeHunt(gui)
	if gui == nil or gui.Parent == nil then
		return false
	end
	for _, child in ipairs(gui:GetChildren()) do
		if child:IsA("GuiButton") then
			local lbl = child:FindFirstChildWhichIsA("TextLabel", true)
			if lbl ~= nil and lbl.Text == "LEAVE" and typeof(firesignal) == "function" then
				local ok = pcall(firesignal, child.Activated)
				return ok
			end
		end
	end
	return false
end

local function exitAllHuntStates()
	trySkipCutscene()
	local scopeMod = loadClientModule("Scope")
	if scopeMod ~= nil and typeof(scopeMod.isActive) == "function" and typeof(scopeMod.exit) == "function" then
		local okAct, active = pcall(scopeMod.isActive)
		if okAct and active == true then
			local okExit, errExit = pcall(scopeMod.exit)
			if not okExit then
				logRemoteError("Scope.exit", errExit)
			end
		end
	end
	local typeHuntMod = loadClientModule("TypeHunt")
	if typeHuntMod ~= nil and typeof(typeHuntMod.exit) == "function" then
		local okExit, errExit = pcall(typeHuntMod.exit)
		if not okExit then
			logRemoteError("TypeHunt.exit", errExit)
		end
	end
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = pg and pg:FindFirstChild("TypeHunt")
	if gui ~= nil and gui:IsA("ScreenGui") and gui.Enabled then
		triggerLeaveTypeHunt(gui)
	end
end

local function ensureLeftHunt(isStillValid, timeoutSec)
	local deadline = os.clock() + clampNumber(timeoutSec, 1, 8, 3)
	exitAllHuntStates()
	while not Runtime.Unloaded and isStillValid() and os.clock() < deadline do
		if not LocalPlayer:GetAttribute("TypingHunt") then
			return true
		end
		task.wait(0.2)
		if not Runtime.Unloaded and isStillValid() and LocalPlayer:GetAttribute("TypingHunt") then
			exitAllHuntStates()
		end
	end
	return not LocalPlayer:GetAttribute("TypingHunt")
end

local function getWorldEventAttrName()
	local we = loadSharedModule("WorldEvent")
	if we ~= nil and typeof(we.Attribute) == "string" then
		return we.Attribute
	end
	return "WorldEventActive"
end

local function isWorldEventActive()
	local we = loadSharedModule("WorldEvent")
	if we ~= nil and typeof(we.active) == "function" then
		local ok, active = pcall(we.active)
		if ok and typeof(active) == "boolean" then
			return active
		end
	end
	return ReplicatedStorage:GetAttribute(getWorldEventAttrName()) == true
end

local function getActiveWeatherEvent()
	if isWorldEventActive() then
		return nil
	end
	local weather = loadSharedModule("Weather")
	if weather ~= nil and typeof(weather.current) == "function" then
		local ok, cur = pcall(weather.current)
		if ok and typeof(cur) == "table" and typeof(cur.Name) == "string" and cur.Name ~= "" then
			return cur
		end
		if ok and cur == nil then
			return nil
		end
	end
	local overrideName = ReplicatedStorage:GetAttribute("WeatherOverride")
	local overrideUntil = ReplicatedStorage:GetAttribute("WeatherOverrideUntil")
	if typeof(overrideName) == "string" and overrideName ~= "" and isFiniteNumber(overrideUntil) then
		local nowTime = os.time()
		local clockMod = loadSharedModule("Clock")
		if clockMod ~= nil and typeof(clockMod.now) == "function" then
			local okNow, cNow = pcall(clockMod.now)
			if okNow and isFiniteNumber(cNow) then
				nowTime = cNow
			end
		end
		if nowTime < overrideUntil then
			return { Name = overrideName }
		end
	end
	return nil
end

local function getCharacterParts()
	local character = LocalPlayer.Character
	if character == nil or character.Parent == nil then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or hrp == nil or not hrp:IsA("BasePart") then
		return nil, nil, nil
	end
	if humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, humanoid, hrp
end

local function xzDistance(a, b)
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function getOwnAfkZoneGeometry()
	local cached = Runtime.AfkZoneCache
	if cached ~= nil and cached.station ~= nil and cached.station.Parent ~= nil then
		local curLvl = cached.station:GetAttribute("Level")
		local curOrigin = cached.station:GetAttribute("Origin")
		if curLvl == cached.level and curOrigin == cached.originCF then
			return cached.station, cached.zonePos, cached.zoneRadius, cached.originCF, curLvl
		end
	end
	local stations = workspace:FindFirstChild("AfkStations")
	if stations == nil then
		Runtime.AfkZoneCache = nil
		return nil, nil, 6, nil, nil
	end
	local byName = stations:FindFirstChild(tostring(LocalPlayer.UserId))
	local found = nil
	if byName ~= nil and byName:IsA("Model") and byName:GetAttribute("Admin") ~= true then
		found = byName
	else
		for _, model in ipairs(stations:GetChildren()) do
			if model:IsA("Model") and model:GetAttribute("Owner") == LocalPlayer.UserId and model:GetAttribute("Admin") ~= true then
				found = model
				break
			end
		end
	end
	if found == nil then
		Runtime.AfkZoneCache = nil
		return nil, nil, 6, nil, nil
	end
	local level = found:GetAttribute("Level")
	local origin = found:GetAttribute("Origin")
	local originCF = (typeof(origin) == "CFrame") and origin or nil
	local zonePos = nil
	local zoneRadius = 6
	local zone = found:FindFirstChild("Zone")
	if zone ~= nil then
		local parts = {}
		local sum = Vector3.new(0, 0, 0)
		for _, desc in ipairs(zone:GetDescendants()) do
			if desc:IsA("BasePart") then
				table.insert(parts, desc)
				sum = sum + desc.Position
			end
		end
		if #parts > 0 then
			zonePos = sum / #parts
			local maxR = 0
			for _, part in ipairs(parts) do
				local dx = part.Position.X - zonePos.X
				local dz = part.Position.Z - zonePos.Z
				local r = math.sqrt(dx * dx + dz * dz) + math.max(part.Size.X, part.Size.Z) * 0.5
				if r > maxR then
					maxR = r
				end
			end
			if maxR > 0 then
				zoneRadius = math.clamp(maxR, 5, 16)
			end
		elseif zone:IsA("BasePart") then
			zonePos = zone.Position
			zoneRadius = math.clamp(math.max(zone.Size.X, zone.Size.Z) * 0.5, 5, 16)
		elseif zone:IsA("Model") then
			local okPiv, piv = pcall(zone.GetPivot, zone)
			if okPiv and typeof(piv) == "CFrame" then
				zonePos = piv.Position
			end
		end
	end
	if zonePos == nil and originCF ~= nil then
		zonePos = originCF.Position
	end
	if zonePos ~= nil then
		Runtime.AfkZoneCache = {
			station = found,
			level = level,
			zonePos = zonePos,
			zoneRadius = zoneRadius,
			originCF = originCF,
		}
	end
	return found, zonePos, zoneRadius, originCF, level
end

local function getOwnedAfkStation()
	local station, zonePos, _, _, level = getOwnAfkZoneGeometry()
	return station, zonePos, level
end

local function isAfkSessionActive(station)
	if LocalPlayer:GetAttribute("AfkTraining") == true then
		return true
	end
	if station ~= nil and station.Parent ~= nil and station:GetAttribute("Active") == true then
		return true
	end
	return false
end

local function isNearOwnAfkStation(maxDist)
	local station, pos = getOwnedAfkStation()
	if station == nil or pos == nil then
		return false
	end
	local _, _, hrp = getCharacterParts()
	if hrp == nil then
		return false
	end
	local dx = hrp.Position.X - pos.X
	local dz = hrp.Position.Z - pos.Z
	return math.sqrt(dx * dx + dz * dz) <= (maxDist or 12)
end

local function stopWalkSilently()
	Runtime.MoveToken = Runtime.MoveToken + 1
	Runtime.Walking = false
end

local function stopWalkNow()
	Runtime.MoveToken = Runtime.MoveToken + 1
	if not Runtime.Walking then
		return
	end
	Runtime.Walking = false
	if isAfkSessionActive() then
		return
	end
	local _, humanoid, hrp = getCharacterParts()
	if humanoid ~= nil and hrp ~= nil then
		local ok, err = pcall(function()
			humanoid:MoveTo(hrp.Position)
		end)
		if not ok then
			logRemoteError("MoveTo.stop", err)
		end
	end
end

local function tryExitSeat(hum)
	if not hum.Sit and hum.SeatPart == nil then
		return true
	end
	if isAfkSessionActive() then
		return false
	end
	if isTrainPhaseActive() and isNearOwnAfkStation(25) then
		return false
	end
	local seatPart = hum.SeatPart
	local stations = workspace:FindFirstChild("AfkStations")
	if seatPart ~= nil and stations ~= nil and seatPart:IsDescendantOf(stations) then
		return false
	end
	local now = os.clock()
	if now - Runtime.SeatExitAt < 0.75 then
		return false
	end
	Runtime.SeatExitAt = now
	local ok, err = pcall(function()
		hum.Sit = false
		hum.Jump = true
	end)
	if not ok then
		logRemoteError("SeatExit", err)
		return false
	end
	task.wait(0.2)
	local _, postHum = getCharacterParts()
	if postHum == nil then
		return false
	end
	return not postHum.Sit and postHum.SeatPart == nil
end

local function walkToPos(targetPos, arriveRadius, timeoutSec, statusField, statusPrefix, isStillValid, isTrainWalk)
	if typeof(targetPos) ~= "Vector3" then
		return false, "Invalid target"
	end
	if not (isFiniteNumber(targetPos.X) and isFiniteNumber(targetPos.Y) and isFiniteNumber(targetPos.Z)) then
		return false, "Non-finite target"
	end
	if isTrainWalk and isAfkSessionActive() then
		stopWalkSilently()
		return true, "Training"
	end
	local _, initHum, initHrp = getCharacterParts()
	if initHum == nil or initHrp == nil then
		return false, "Character not ready"
	end
	if not isTrainWalk and (initHum.Sit or initHum.SeatPart ~= nil) then
		if not tryExitSeat(initHum) then
			return false, "Seated"
		end
		if not isStillValid() then
			return false, "Cancelled"
		end
		_, initHum, initHrp = getCharacterParts()
		if initHum == nil or initHrp == nil then
			return false, "Character lost"
		end
	end
	if initHrp.Anchored then
		return false, "Anchored"
	end
	local radius = clampNumber(arriveRadius, 2, 12, 4)
	if xzDistance(initHrp.Position, targetPos) <= radius then
		return true, "Arrived"
	end
	Runtime.MoveToken = Runtime.MoveToken + 1
	local myMoveToken = Runtime.MoveToken
	local timeout = clampNumber(timeoutSec, 5, 45, 18)
	local startedAt = os.clock()
	local lastCheckAt = startedAt
	local lastCheckPos = initHrp.Position
	local lastMoveIssueAt = startedAt
	local lastTargetPos = targetPos
	local stuckCount = 0
	local maxStuckRetries = 3
	Runtime.Walking = true
	local startOk, startErr = pcall(function()
		initHum:MoveTo(targetPos)
	end)
	if not startOk then
		if myMoveToken == Runtime.MoveToken then
			Runtime.Walking = false
		end
		logRemoteError("MoveTo.start", startErr)
		return false, "MoveTo failed"
	end
	while not Runtime.Unloaded and myMoveToken == Runtime.MoveToken and isStillValid() do
		if isTrainWalk and isAfkSessionActive() then
			if myMoveToken == Runtime.MoveToken then
				stopWalkSilently()
			end
			return true, "Training"
		end
		if not isTrainWalk and LocalPlayer:GetAttribute("AfkTraining") == true then
			if myMoveToken == Runtime.MoveToken then
				stopWalkSilently()
			end
			return false, "AfkTraining"
		end
		task.wait(0.25)
		if Runtime.Unloaded or myMoveToken ~= Runtime.MoveToken or not isStillValid() then
			break
		end
		if isTrainWalk and isAfkSessionActive() then
			if myMoveToken == Runtime.MoveToken then
				stopWalkSilently()
			end
			return true, "Training"
		end
		if not isTrainWalk and LocalPlayer:GetAttribute("AfkTraining") == true then
			if myMoveToken == Runtime.MoveToken then
				stopWalkSilently()
			end
			return false, "AfkTraining"
		end
		local _, hum, hrp = getCharacterParts()
		if hum == nil or hrp == nil then
			if myMoveToken == Runtime.MoveToken then
				Runtime.Walking = false
			end
			return false, "Character lost"
		end
		if not isTrainWalk and (hum.Sit or hum.SeatPart ~= nil) then
			if not tryExitSeat(hum) then
				if myMoveToken == Runtime.MoveToken then
					stopWalkNow()
				end
				return false, "Seated"
			end
			if Runtime.Unloaded or myMoveToken ~= Runtime.MoveToken or not isStillValid() then
				break
			end
			_, hum, hrp = getCharacterParts()
			if hum == nil or hrp == nil then
				if myMoveToken == Runtime.MoveToken then
					Runtime.Walking = false
				end
				return false, "Character lost"
			end
			local resumeOk, resumeErr = pcall(function()
				hum:MoveTo(targetPos)
			end)
			if not resumeOk then
				logRemoteError("MoveTo.seatResume", resumeErr)
			end
			local seatNow = os.clock()
			lastCheckAt = seatNow
			lastCheckPos = hrp.Position
			lastMoveIssueAt = seatNow
			lastTargetPos = targetPos
		end
		if hrp.Anchored then
			if myMoveToken == Runtime.MoveToken then
				if isTrainWalk then
					stopWalkSilently()
				else
					stopWalkNow()
				end
			end
			return false, "Anchored"
		end
		local dist = xzDistance(hrp.Position, targetPos)
		if dist <= radius then
			if myMoveToken == Runtime.MoveToken then
				if isTrainWalk then
					stopWalkSilently()
				else
					stopWalkNow()
				end
			end
			return true, "Arrived"
		end
		local now = os.clock()
		if now - startedAt >= timeout then
			if myMoveToken == Runtime.MoveToken then
				if isTrainWalk then
					stopWalkSilently()
				else
					stopWalkNow()
				end
			end
			return false, "Walk timeout"
		end
		if statusField ~= nil then
			setStatusField(statusField, string.format("%s | %.1f studs", statusPrefix, dist))
		end
		if now - lastCheckAt >= 0.85 then
			local moved = xzDistance(hrp.Position, lastCheckPos)
			lastCheckAt = now
			lastCheckPos = hrp.Position
			if moved < 0.75 then
				stuckCount = stuckCount + 1
				if stuckCount > maxStuckRetries then
					if myMoveToken == Runtime.MoveToken then
						if isTrainWalk then
							stopWalkSilently()
						else
							stopWalkNow()
						end
					end
					return false, "Walk stuck"
				end
				local dx = targetPos.X - hrp.Position.X
				local dz = targetPos.Z - hrp.Position.Z
				local len = math.sqrt(dx * dx + dz * dz)
				local side = (stuckCount % 2 == 1) and 1 or -1
				local detourPos = targetPos
				if len > 0.01 then
					detourPos = hrp.Position + Vector3.new((-dz / len) * 4 * side, 0, (dx / len) * 4 * side)
					if not isTrainWalk then
						local _, aZonePos, aZoneRad = getOwnAfkZoneGeometry()
						if aZonePos ~= nil and xzDistance(detourPos, aZonePos) < (aZoneRad + 5) then
							side = -side
							detourPos = hrp.Position + Vector3.new((-dz / len) * 4 * side, 0, (dx / len) * 4 * side)
						end
					end
				end
				local canJump = not isTrainWalk and not isAfkSessionActive()
				if isTrainWalk and dist > 25 then
					canJump = true
				end
				local retryOk, retryErr = pcall(function()
					if canJump then
						hum.Jump = true
					end
					hum:MoveTo(detourPos)
				end)
				if not retryOk then
					logRemoteError("MoveTo.detour", retryErr)
				end
				task.wait(0.35)
				if Runtime.Unloaded or myMoveToken ~= Runtime.MoveToken or not isStillValid() then
					break
				end
				if isTrainWalk and isAfkSessionActive() then
					if myMoveToken == Runtime.MoveToken then
						stopWalkSilently()
					end
					return true, "Training"
				end
				local _, rHum, rHrp = getCharacterParts()
				if rHum ~= nil and rHrp ~= nil then
					local resumeOk, resumeErr = pcall(function()
						rHum:MoveTo(targetPos)
					end)
					if not resumeOk then
						logRemoteError("MoveTo.resume", resumeErr)
					end
					lastCheckPos = rHrp.Position
				end
				local postNow = os.clock()
				lastCheckAt = postNow
				lastMoveIssueAt = postNow
				lastTargetPos = targetPos
			else
				stuckCount = 0
				if now - lastMoveIssueAt >= 6.0 or xzDistance(targetPos, lastTargetPos) > 2.5 then
					local reissueOk, reissueErr = pcall(function()
						hum:MoveTo(targetPos)
					end)
					if not reissueOk then
						logRemoteError("MoveTo.reissue", reissueErr)
					end
					lastMoveIssueAt = now
					lastTargetPos = targetPos
				end
			end
		end
	end
	if myMoveToken == Runtime.MoveToken then
		if isTrainWalk then
			stopWalkSilently()
		else
			stopWalkNow()
		end
	end
	return false, "Cancelled"
end

local WallRayParams = RaycastParams.new()
WallRayParams.FilterType = Enum.RaycastFilterType.Exclude
WallRayParams.IgnoreWater = true
local WallExcludeBuf = {}

local function isPathBlockedByWall(fromPos, toPos)
	table.clear(WallExcludeBuf)
	local char = LocalPlayer.Character
	if char ~= nil then
		table.insert(WallExcludeBuf, char)
	end
	local stations = workspace:FindFirstChild("AfkStations")
	if stations ~= nil then
		table.insert(WallExcludeBuf, stations)
	end
	local herdView = workspace:FindFirstChild("HerdView")
	if herdView ~= nil then
		table.insert(WallExcludeBuf, herdView)
	end
	WallRayParams.FilterDescendantsInstances = WallExcludeBuf
	local origin = Vector3.new(fromPos.X, fromPos.Y + 2, fromPos.Z)
	local delta = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
	if delta.Magnitude < 0.5 then
		return false
	end
	local ok, hit = pcall(workspace.Raycast, workspace, origin, delta, WallRayParams)
	return ok and hit ~= nil
end

local function walkOutOfOwnAfkZone(isStillValid, scopeTargetPos)
	if isTrainPhaseActive() or LocalPlayer:GetAttribute("AfkTraining") == true then
		return true
	end
	local station, zonePos, zoneRadius = getOwnAfkZoneGeometry()
	if station == nil or zonePos == nil then
		return true
	end
	local _, _, hrp = getCharacterParts()
	if hrp == nil then
		return false
	end
	local avoidRadius = zoneRadius + 5
	local distFromZone = xzDistance(hrp.Position, zonePos)
	if distFromZone >= avoidRadius then
		return true
	end
	local away = Vector3.new(hrp.Position.X - zonePos.X, 0, hrp.Position.Z - zonePos.Z)
	local baseDir = nil
	if away.Magnitude > 0.25 then
		baseDir = away.Unit
	elseif typeof(scopeTargetPos) == "Vector3" then
		local toScope = Vector3.new(scopeTargetPos.X - zonePos.X, 0, scopeTargetPos.Z - zonePos.Z)
		if toScope.Magnitude > 0.05 then
			baseDir = toScope.Unit
		end
	end
	if baseDir == nil then
		baseDir = Vector3.new(0, 0, 1)
	end
	local pushDist = avoidRadius + 3
	local candidates = {
		baseDir,
		Vector3.new(-baseDir.Z, 0, baseDir.X),
		Vector3.new(baseDir.Z, 0, -baseDir.X),
	}
	local bestPos = nil
	local bestScore = math.huge
	for _, dir in ipairs(candidates) do
		local candPos = Vector3.new(zonePos.X + dir.X * pushDist, hrp.Position.Y, zonePos.Z + dir.Z * pushDist)
		if not isPathBlockedByWall(hrp.Position, candPos) then
			local score = typeof(scopeTargetPos) == "Vector3" and xzDistance(candPos, scopeTargetPos) or xzDistance(hrp.Position, candPos)
			if score < bestScore then
				bestScore = score
				bestPos = candPos
			end
		end
	end
	local exitPos = bestPos or Vector3.new(zonePos.X + baseDir.X * pushDist, hrp.Position.Y, zonePos.Z + baseDir.Z * pushDist)
	return walkToPos(exitPos, 3, 8, nil, "", isStillValid, false)
end

local function getScopeDetourWaypoint(fromPos, targetPos)
	local station, zonePos, zoneRadius = getOwnAfkZoneGeometry()
	if station == nil or zonePos == nil then
		return nil
	end
	local avoidRadius = zoneRadius + 5
	local ax, az = fromPos.X, fromPos.Z
	local bx, bz = targetPos.X, targetPos.Z
	local abx, abz = bx - ax, bz - az
	local abLenSq = abx * abx + abz * abz
	if abLenSq < 1 then
		return nil
	end
	local t = math.clamp(((zonePos.X - ax) * abx + (zonePos.Z - az) * abz) / abLenSq, 0, 1)
	if t >= 0.98 then
		return nil
	end
	local cx = ax + abx * t
	local cz = az + abz * t
	local cdx = zonePos.X - cx
	local cdz = zonePos.Z - cz
	if math.sqrt(cdx * cdx + cdz * cdz) >= avoidRadius then
		return nil
	end
	local toZoneX = zonePos.X - ax
	local toZoneZ = zonePos.Z - az
	local toZoneLen = math.sqrt(toZoneX * toZoneX + toZoneZ * toZoneZ)
	local perpX, perpZ
	if toZoneLen > 0.1 then
		perpX = -toZoneZ / toZoneLen
		perpZ = toZoneX / toZoneLen
	else
		local abLen = math.sqrt(abLenSq)
		perpX = -abz / abLen
		perpZ = abx / abLen
	end
	local offset = avoidRadius + 4
	local optA = Vector3.new(zonePos.X + perpX * offset, fromPos.Y, zonePos.Z + perpZ * offset)
	local optB = Vector3.new(zonePos.X - perpX * offset, fromPos.Y, zonePos.Z - perpZ * offset)
	local aBlocked = isPathBlockedByWall(fromPos, optA)
	local bBlocked = isPathBlockedByWall(fromPos, optB)
	if aBlocked and not bBlocked then
		return optB
	elseif bBlocked and not aBlocked then
		return optA
	end
	local costA = xzDistance(fromPos, optA) + xzDistance(optA, targetPos)
	local costB = xzDistance(fromPos, optB) + xzDistance(optB, targetPos)
	if costA <= costB then
		return optA
	end
	return optB
end

local function getNearestScopeLine(fromPos)
	local scopeReach = loadSharedModule("ScopeReach")
	if scopeReach == nil or typeof(scopeReach.lines) ~= "function" then
		return nil, math.huge, "ScopeReach unavailable"
	end
	local okLines, lines = pcall(scopeReach.lines)
	if not okLines or typeof(lines) ~= "table" or #lines == 0 then
		return nil, math.huge, "No ScopeZone"
	end
	local bestPos = nil
	local bestDist = math.huge
	for _, part in ipairs(lines) do
		if typeof(part) == "Instance" and part.Parent ~= nil and part:IsA("BasePart") then
			local linePos = nil
			if typeof(scopeReach.lineOf) == "function" then
				local okLine, centerPos = pcall(scopeReach.lineOf, part)
				if okLine and typeof(centerPos) == "Vector3" then
					linePos = centerPos
				end
			end
			if linePos == nil then
				linePos = part.Position + Vector3.new(0, part.Size.Y / 2, 0)
			end
			if isFiniteNumber(linePos.X) and isFiniteNumber(linePos.Y) and isFiniteNumber(linePos.Z) then
				local dist = xzDistance(fromPos, linePos)
				if isFiniteNumber(dist) and dist < bestDist then
					bestDist = dist
					bestPos = linePos
				end
			end
		end
	end
	if bestPos == nil then
		return nil, math.huge, "No valid ScopeZone"
	end
	return bestPos, bestDist, nil
end

local function leaveAfkStation()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = pg and pg:FindFirstChild("AfkStation")
	if gui ~= nil and gui:IsA("ScreenGui") and gui.Enabled then
		local bottom = gui:FindFirstChild("Bottom")
		local leaveBtn = bottom and bottom:FindFirstChild("Leave")
		if leaveBtn ~= nil and leaveBtn:IsA("GuiButton") and typeof(firesignal) == "function" then
			local ok = pcall(firesignal, leaveBtn.Activated)
			if ok then
				return true
			end
		end
	end
	local ok = fireRemoteSafe("AfkLeave")
	return ok
end

local function ensureLeftAfk(isStillValid, timeoutSec)
	if LocalPlayer:GetAttribute("AfkTraining") ~= true then
		return true
	end
	local deadline = os.clock() + clampNumber(timeoutSec, 1, 8, 3)
	leaveAfkStation()
	while not Runtime.Unloaded and isStillValid() and os.clock() < deadline do
		if LocalPlayer:GetAttribute("AfkTraining") ~= true then
			return true
		end
		task.wait(0.2)
		if not Runtime.Unloaded and isStillValid() and LocalPlayer:GetAttribute("AfkTraining") == true then
			leaveAfkStation()
		end
	end
	return LocalPlayer:GetAttribute("AfkTraining") ~= true
end

local function clickVisibleAfkBoost()
	if LocalPlayer:GetAttribute("AfkTraining") ~= true then
		return false
	end
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if pg == nil then
		return false
	end
	local gui = pg:FindFirstChild("AfkStation")
	if gui == nil or not gui:IsA("ScreenGui") or not gui.Enabled then
		return false
	end
	for _, child in ipairs(gui:GetChildren()) do
		if child.Name == "Tap" and not Runtime.ClickedTaps[child] then
			local btn = child:FindFirstChild("Button")
			local uiScale = child:FindFirstChildOfClass("UIScale")
			local scaleOk = uiScale ~= nil and isFiniteNumber(uiScale.Scale) and uiScale.Scale > 0.1
			if btn ~= nil and btn:IsA("GuiButton") and btn.Active and scaleOk then
				Runtime.ClickedTaps[child] = true
				local clicked = false
				if typeof(firesignal) == "function" then
					local ok = pcall(firesignal, btn.Activated)
					clicked = ok
				end
				if not clicked then
					local ok = fireRemoteSafe("AfkBoost")
					clicked = ok
				end
				if clicked then
					Runtime.BoostClickCount = Runtime.BoostClickCount + 1
					return true
				end
			end
		end
	end
	return false
end

local function getMinInputGap()
	local herd = loadSharedModule("Herd")
	local base = (herd ~= nil and isFiniteNumber(herd.ShotCooldown)) and herd.ShotCooldown or 0.3
	return base + math.clamp(Runtime.AdaptiveShotMargin or 0.015, 0.01, 0.15)
end

local function clearInFlight()
	if Runtime.InFlight ~= nil and Runtime.InFlight.kind == "shoot" and Runtime.InputOwner == "shoot" then
		Runtime.InputOwner = "none"
	end
	Runtime.InFlight = nil
end

local function isInFlightTimedOut(lensVisible)
	local inf = Runtime.InFlight
	if inf == nil then
		return false
	end
	if inf.kind == "type" then
		local limit = (lensVisible == false) and 6.0 or 5.0
		return (os.clock() - inf.startedAt) >= limit
	end
	local limit = (lensVisible == false) and 4.0 or 1.5
	return (os.clock() - inf.startedAt) >= limit
end

local function stopHuntAndTypeLoops()
	Runtime.HuntGen = Runtime.HuntGen + 1
	Runtime.TypeGen = Runtime.TypeGen + 1
	cancelThread(Runtime.HuntTask)
	cancelThread(Runtime.TypeTask)
	Runtime.HuntTask = nil
	Runtime.TypeTask = nil
	Runtime.InputOwner = "none"
	clearInFlight()
	Runtime.LastSubmittedWord = ""
	Runtime.LastSubmittedAt = 0
	local now = os.clock()
	pruneIdMap(Runtime.PendingIds, now)
	pruneIdMap(Runtime.SkipIds, now)
	table.clear(Runtime.TypeSkipWords)
	Runtime.TypeAcceptedLabels = setmetatable({}, { __mode = "k" })
	stopWalkNow()
	setStatusField("Hunt", "")
	setStatusField("Type", "")
end

local function stopAutoTrainSession(sendLeave)
	Runtime.TrainGen = Runtime.TrainGen + 1
	cancelThread(Runtime.TrainTask)
	Runtime.TrainTask = nil
	if Runtime.Walking then
		stopWalkNow()
	end
	setStatusField("Train", "")
	if sendLeave and LocalPlayer:GetAttribute("AfkTraining") == true then
		leaveAfkStation()
	end
end

local function startAutoTrainLoop(isCyclePhase)
	Runtime.TrainGen = Runtime.TrainGen + 1
	local myGen = Runtime.TrainGen
	cancelThread(Runtime.TrainTask)
	Runtime.TrainTask = nil
	if Runtime.Unloaded or (not isCyclePhase and not State.AutoTrain) then
		setStatusField("Train", "")
		return
	end
	if isEventHuntOverrideActive() or isIndexHuntOverrideActive() then
		setStatusField("Train", "")
		return
	end
	stopHuntAndTypeLoops()
	Runtime.TrainTask = task.spawn(function()
		local function valid()
			if Runtime.Unloaded or myGen ~= Runtime.TrainGen then
				return false
			end
			if isEventHuntOverrideActive() or isIndexHuntOverrideActive() then
				return false
			end
			if isCyclePhase then
				return State.AutoCycle and Runtime.CycleTrainActive
			end
			return State.AutoTrain
		end
		local notTrainingSince = 0
		local failCount = 0
		local lastReason = "Starting"
		while valid() do
			local station, stationPos, stationLevel = getOwnedAfkStation()
			if isAfkSessionActive(station) then
				stopWalkSilently()
				notTrainingSince = 0
				failCount = 0
				lastReason = ""
				clickVisibleAfkBoost()
				setStatusField("Train", string.format("Training | 2x: %d", Runtime.BoostClickCount))
				task.wait(0.25)
			else
				local now = os.clock()
				if notTrainingSince == 0 then
					notTrainingSince = now
				end
				if now - notTrainingSince >= 10 then
					failCount = failCount + 1
					local backoff = math.min(6, failCount * 2)
					setStatusField("Train", string.format("Training | Stuck (%s), retry in %ds", lastReason, backoff))
					if not isAfkSessionActive(station) then
						exitAllHuntStates()
					end
					local retryEnd = os.clock() + backoff
					while valid() and not isAfkSessionActive(station) and os.clock() < retryEnd do
						task.wait(0.25)
					end
					if not valid() then
						break
					end
					notTrainingSince = os.clock()
				end
				if isAfkSessionActive(station) then
					continue
				end
				if LocalPlayer:GetAttribute("TypingHunt") then
					lastReason = "Exiting TypeHunt"
					setStatusField("Train", "Training | Exiting hunt state")
					local left = ensureLeftHunt(valid, 3)
					if not valid() then
						break
					end
					if not left then
						lastReason = "TypeHunt stuck"
						setStatusField("Train", "Training | TypeHunt exit blocked")
						task.wait(0.75)
						continue
					end
				end
				if station == nil or stationPos == nil then
					lastReason = "No owned AfkStation"
					setStatusField("Train", "Training | No owned AfkStation")
					task.wait(1.5)
				elseif isFiniteNumber(stationLevel) and stationLevel == 0 then
					lastReason = "Desk unbought (Lv0)"
					setStatusField("Train", "Training | Desk unbought (Lv0)")
					task.wait(1.5)
				else
					local ok, msg = walkToPos(stationPos, 3, 20, isCyclePhase and nil or "Train", "Training | Walking to desk", valid, true)
					if not valid() then
						break
					end
					if isAfkSessionActive(station) then
						stopWalkSilently()
						notTrainingSince = 0
						failCount = 0
						clickVisibleAfkBoost()
						setStatusField("Train", string.format("Training | 2x: %d", Runtime.BoostClickCount))
						task.wait(0.25)
					elseif ok then
						lastReason = "Waiting AfkTraining"
						setStatusField("Train", string.format("Training | In zone | 2x: %d", Runtime.BoostClickCount))
						task.wait(0.6)
					else
						lastReason = tostring(msg)
						setStatusField("Train", "Training | " .. lastReason)
						task.wait(1.0)
					end
				end
			end
		end
		if myGen == Runtime.TrainGen then
			Runtime.TrainTask = nil
		end
	end)
end

local function ensureHerdViewWatcher()
	if Runtime.Unloaded then
		return nil
	end
	local hv = Runtime.HerdViewCache
	if hv == nil or hv.Parent == nil then
		hv = workspace:FindFirstChild("HerdView")
		if hv ~= nil then
			Runtime.HerdViewCache = hv
			if Runtime.HerdViewConn ~= nil then
				pcall(function()
					Runtime.HerdViewConn:Disconnect()
				end)
				Runtime.HerdViewConn = nil
			end
			local okConn, conn = pcall(function()
				return hv.ChildAdded:Connect(function()
					if not Runtime.Unloaded and isHuntActive() then
						wakeHuntLoop()
					end
				end)
			end)
			if okConn and conn ~= nil then
				Runtime.HerdViewConn = conn
			end
		end
	end
	return hv
end

local function recordCatchTelemetry(animalName, scale, mutation)
	local numScale = isFiniteNumber(scale) and scale or 1
	local cleanMut = (typeof(mutation) == "string" and mutation ~= "" and mutation ~= "None") and mutation or nil
	local eggs = loadSharedModule("Eggs")
	local petsMod = loadSharedModule("Pets")
	local luck = loadSharedModule("Luck")
	local cash = 0
	if petsMod ~= nil and typeof(petsMod.cash) == "function" then
		local okC, cVal = pcall(petsMod.cash, {
			animal = animalName,
			scale = numScale,
			mutation = cleanMut,
		})
		if okC and isFiniteNumber(cVal) then
			cash = cVal
		end
	end
	local tier = nil
	local rank = 0
	if eggs ~= nil and typeof(eggs.isAnimal) == "function" then
		local meta = getAnimalMeta(eggs, animalName)
		tier = meta.tier
		rank = meta.rank or 0
	end
	local sizeTag = ""
	if numScale > 1 then
		if luck ~= nil and typeof(luck.sizeName) == "function" then
			local okSn, sn = pcall(luck.sizeName, numScale)
			if okSn and typeof(sn) == "string" and sn ~= "" and sn ~= "Normal" then
				sizeTag = sn
			end
		end
		if sizeTag == "" then
			sizeTag = tostring(numScale) .. "x"
		end
	end
	local parts = {}
	if sizeTag ~= "" then
		table.insert(parts, sizeTag)
	end
	if cleanMut ~= nil then
		table.insert(parts, cleanMut)
	end
	table.insert(parts, animalName)
	local label = table.concat(parts, " ")
	local summary = cash > 0 and (label .. " ($" .. formatShortNumber(cash) .. "/s)") or label
	Runtime.LastTargetSummary = summary
	local isNewBest = cash > 0 and cash > (Runtime.BestCatchCash or 0)
	if isNewBest then
		Runtime.BestCatchCash = cash
		Runtime.BestCatchSummary = summary
	end
	if State.RareCatchNotify then
		local mutMult = cleanMut ~= nil and getMutationRank(petsMod, cleanMut) or 0
		local isNotable = isNewBest or rank >= 6 or numScale >= 5 or mutMult >= 10
		if isNotable then
			local title = isNewBest and "New Best Catch!" or "Rare Catch!"
			local tierPrefix = tier ~= nil and ("[" .. tier .. "] ") or ""
			notifyUser(title, tierPrefix .. summary, 4)
		end
	end
end

local function bindHuntListeners()
	if Runtime.HuntListenersBound or Runtime.Unloaded then
		return
	end
	local herdKill = getRemote("HerdKill", "RemoteEvent")
	local herdRefused = getRemote("HerdRefused", "RemoteEvent")
	if herdKill == nil or herdRefused == nil then
		return
	end
	local killConn = herdKill.OnClientEvent:Connect(function(herdId, killerUserId, animalName, scale, mutation)
		if Runtime.Unloaded then
			return
		end
		if herdId ~= nil then
			Runtime.PendingIds[herdId] = nil
			Runtime.SkipIds[herdId] = nil
		end
		if killerUserId == LocalPlayer.UserId then
			local inf = Runtime.InFlight
			if inf ~= nil then
				inf.status = "accepted"
				inf.serverConfirmed = true
				inf.reason = "HerdKill"
				inf.resolvedAt = os.clock()
				if herdId ~= nil and inf.herdId == nil then
					inf.herdId = herdId
				end
				clearInFlight()
			end
			if typeof(animalName) == "string" then
				Runtime.CaughtCount = Runtime.CaughtCount + 1
				Runtime.RefusalStreak = 0
				Runtime.CleanCatchStreak = (Runtime.CleanCatchStreak or 0) + 1
				if Runtime.CleanCatchStreak >= 5 and (Runtime.AdaptiveShotMargin or 0.015) > 0.015 then
					Runtime.AdaptiveShotMargin = math.max(0.015, Runtime.AdaptiveShotMargin - 0.005)
					Runtime.CleanCatchStreak = 0
				end
				Runtime.LastSubmittedWord = ""
				Runtime.LastSubmittedAt = 0
				task.spawn(trySkipCutscene)
				task.spawn(recordCatchTelemetry, animalName, scale, mutation)
			end
			wakeHuntLoop()
			wakeTypeLoop()
		elseif herdId ~= nil and Runtime.InFlight ~= nil and Runtime.InFlight.herdId == herdId then
			local inf = Runtime.InFlight
			inf.status = "refused"
			inf.reason = "Stolen"
			inf.resolvedAt = os.clock()
			clearInFlight()
			wakeHuntLoop()
			wakeTypeLoop()
		end
	end)
	local refusedConn = herdRefused.OnClientEvent:Connect(function(herdId, reason)
		if Runtime.Unloaded then
			return
		end
		local wasPendingShoot = herdId ~= nil and Runtime.PendingIds[herdId] ~= nil
		if herdId ~= nil then
			Runtime.PendingIds[herdId] = nil
		end
		local inf = Runtime.InFlight
		if inf ~= nil then
			local matchesInFlight = false
			if inf.kind == "type" then
				matchesInFlight = not wasPendingShoot
			else
				matchesInFlight = (herdId == nil or inf.herdId == nil or inf.herdId == herdId)
			end
			if matchesInFlight then
				inf.status = "refused"
				inf.reason = typeof(reason) == "string" and reason or "Refused"
				inf.resolvedAt = os.clock()
				if inf.kind == "type" then
					if typeof(inf.word) == "string" and inf.word ~= "" and reason ~= "Wait" then
						Runtime.TypeSkipWords[inf.word] = os.clock() + 3.0
					end
					Runtime.TypeSessionLockedGui = nil
					Runtime.TypeSessionLockedAt = 0
				end
				clearInFlight()
				Runtime.LastSubmittedWord = ""
				Runtime.LastSubmittedAt = 0
			end
		end
		if typeof(reason) ~= "string" then
			wakeHuntLoop()
			wakeTypeLoop()
			return
		end
		local now = os.clock()
		Runtime.RefusalStreak = Runtime.RefusalStreak + 1
		Runtime.CleanCatchStreak = 0
		if reason == "Gone" or reason == "Yours" or reason == "Reserved" or reason == "Tutorial" then
			if herdId ~= nil then
				Runtime.SkipIds[herdId] = now + 8
			end
			if reason == "Reserved" then
				Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 0.5)
				Runtime.InputPauseUntil = math.max(Runtime.InputPauseUntil, now + 0.5)
			end
		elseif reason == "Wait" then
			Runtime.AdaptiveShotMargin = math.min(0.12, (Runtime.AdaptiveShotMargin or 0.015) + 0.025)
			local waitBackoff = Runtime.RefusalStreak >= 2 and 0.65 or 0.35
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + waitBackoff)
			Runtime.InputPauseUntil = math.max(Runtime.InputPauseUntil, now + waitBackoff)
		elseif reason == "Line" then
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 1.2)
			if isHuntActive() then
				setStatusField("Hunt", "Hunting | Refused: Line")
			end
		elseif reason == "Far" then
			if herdId ~= nil then
				Runtime.SkipIds[herdId] = now + 2
			end
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 0.25)
		elseif reason == "Event" then
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 1.2)
			if isHuntActive() then
				setStatusField("Hunt", "Hunting | Paused (WorldEvent)")
			end
		elseif reason == "Loading" then
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 0.8)
			if isHuntActive() then
				setStatusField("Hunt", "Hunting | Refused: Loading")
			end
		end
		if Runtime.RefusalStreak >= 3 then
			Runtime.InputPauseUntil = math.max(Runtime.InputPauseUntil, now + 2.0)
			Runtime.RefusalStreak = 0
		end
		wakeHuntLoop()
		wakeTypeLoop()
	end)
	table.insert(Runtime.Connections, killConn)
	table.insert(Runtime.Connections, refusedConn)
	Runtime.HuntListenersBound = true
end

local function findBestTarget()
	local herdView = ensureHerdViewWatcher()
	if herdView == nil then
		return nil, nil, nil, "HerdView missing"
	end
	local eggs = loadSharedModule("Eggs")
	local scopeReach = loadSharedModule("ScopeReach")
	local herd = loadSharedModule("Herd")
	local petsMod = loadSharedModule("Pets")
	local luck = State.MinSize ~= "Any" and loadSharedModule("Luck") or nil
	if eggs == nil or typeof(eggs.isAnimal) ~= "function" then
		return nil, nil, nil, "Eggs missing"
	end
	if State.MinRarity ~= "Any" and (typeof(eggs.tierOf) ~= "function" or typeof(eggs.TierRank) ~= "table") then
		return nil, nil, nil, "Eggs.TierRank missing"
	end
	if scopeReach == nil or typeof(scopeReach.canShoot) ~= "function" then
		return nil, nil, nil, "ScopeReach missing"
	end
	local selectedAreaIdx = getSelectedScopeAreaIndex()
	local indexOverride = isIndexHuntOverrideActive()
	local eventOverride = isEventHuntOverrideActive()
	local preferMaxStage = 0
	if selectedAreaIdx == 0 and not indexOverride and not eventOverride then
		local pts = math.max(tonumber(LocalPlayer:GetAttribute("ScopePoints")) or 0, 0)
		if typeof(scopeReach.reached) == "function" then
			local okR, rVal = pcall(scopeReach.reached, pts)
			if okR and isFiniteNumber(rVal) and rVal >= 1 then
				preferMaxStage = math.floor(rVal)
			end
		end
	end
	if (selectedAreaIdx > 0 or preferMaxStage > 0) and next(Runtime.StageZBoundsCache) == nil then
		rebuildStageZBoundsCache()
	end
	local leftX = (herd ~= nil and isFiniteNumber(herd.LeftX)) and herd.LeftX or nil
	local priority = State.TargetPriority or Defaults.TargetPriority
	local _, _, hrp = getCharacterParts()
	local origin = hrp ~= nil and hrp.Position or nil
	local bestModel = nil
	local bestId = nil
	local bestPos = nil
	local bestStage = -1
	local bestInMax = false
	local bestCash = -1
	local bestOdds = -1
	local bestRank = -1
	local bestMutRank = -1
	local bestSize = -1
	local bestDist = math.huge
	local hasCatchOdds = herd ~= nil and typeof(herd.catchOdds) == "function"
	local hasPetsCash = petsMod ~= nil and typeof(petsMod.cash) == "function"
	local cashArg = { animal = "", scale = 1, mutation = nil }
	for _, child in ipairs(herdView:GetChildren()) do
		if not child:IsA("Model") then
			continue
		end
		local herdId = child:GetAttribute("HerdId")
		if herdId == nil or Runtime.PendingIds[herdId] ~= nil or Runtime.SkipIds[herdId] ~= nil then
			continue
		end
		local animalName = child.Name
		local meta = getAnimalMeta(eggs, animalName)
		if not meta.isAnimal then
			continue
		end
		local tier = meta.tier
		local rank = meta.rank
		if not indexOverride and not meetsMinRarity(eggs, tier) then
			continue
		end
		if indexOverride and not Runtime.IndexUnindexed[animalName] then
			continue
		end
		local hitbox = child:FindFirstChild("Hitbox")
		local hitPos = nil
		if hitbox ~= nil and hitbox:IsA("BasePart") then
			hitPos = hitbox.Position
		else
			local pivotOk, pivot = pcall(child.GetPivot, child)
			if pivotOk and typeof(pivot) == "CFrame" then
				hitPos = pivot.Position
			end
		end
		if hitPos == nil or not (isFiniteNumber(hitPos.X) and isFiniteNumber(hitPos.Y) and isFiniteNumber(hitPos.Z)) then
			continue
		end
		if leftX ~= nil and math.abs(hitPos.X) > leftX then
			continue
		end
		local shootOk, canShoot = pcall(scopeReach.canShoot, LocalPlayer, hitPos.Z)
		if not shootOk or canShoot ~= true then
			continue
		end
		if selectedAreaIdx > 0 and not isTargetInSelectedArea(child, hitPos, scopeReach, eggs, selectedAreaIdx, meta) then
			continue
		end
		local targetStage = meta.stage or 0
		if preferMaxStage > 0 then
			local resolvedStage = 0
			for sIdx, b in pairs(Runtime.StageZBoundsCache) do
				if hitPos.Z >= b[1] and hitPos.Z <= b[2] then
					resolvedStage = sIdx
					break
				end
			end
			if resolvedStage == 0 and typeof(scopeReach.stageAt) == "function" then
				local okPos, _, posStage = pcall(scopeReach.stageAt, hitPos.Z)
				if okPos and isFiniteNumber(posStage) and posStage >= 1 then
					resolvedStage = math.floor(posStage)
				end
			end
			if resolvedStage > 0 then
				targetStage = resolvedStage
			end
		end
		local inMax = preferMaxStage > 0 and targetStage >= preferMaxStage
		local sizeVal = child:GetAttribute("Size") or child:GetAttribute("Scale") or 1
		local numSize = isFiniteNumber(sizeVal) and sizeVal or 1
		local mutVal = child:GetAttribute("Mutation")
		local cleanMut = (typeof(mutVal) == "string" and mutVal ~= "" and mutVal ~= "None") and mutVal or nil
		if not indexOverride then
			if not meetsMinSize(luck, numSize) or not meetsSelectedMutations(mutVal) then
				continue
			end
		end
		local mutRank = getMutationRank(petsMod, cleanMut)
		local odds = 1
		if hasCatchOdds then
			local okOdds, o = pcall(herd.catchOdds, animalName, numSize, cleanMut)
			if okOdds and isFiniteNumber(o) then
				odds = o
			end
		end
		local cash = 0
		if hasPetsCash then
			cashArg.animal = animalName
			cashArg.scale = numSize
			cashArg.mutation = cleanMut
			local okCash, c = pcall(petsMod.cash, cashArg)
			if okCash and isFiniteNumber(c) then
				cash = c
			end
		end
		local dist = origin ~= nil and xzDistance(origin, hitPos) or math.abs(hitPos.Z)
		local better = false
		if bestModel == nil then
			better = true
		elseif preferMaxStage > 0 and inMax ~= bestInMax then
			better = inMax
		elseif preferMaxStage > 0 and not inMax and targetStage ~= bestStage then
			better = targetStage > bestStage
		else
			better = isBetterHuntTarget(priority, cash, odds, rank, mutRank, numSize, dist, bestCash, bestOdds, bestRank, bestMutRank, bestSize, bestDist)
		end
		if better then
			bestModel = child
			bestId = herdId
			bestPos = hitPos
			bestStage = targetStage
			bestInMax = inMax
			bestCash = cash
			bestOdds = odds
			bestRank = rank
			bestMutRank = mutRank
			bestSize = numSize
			bestDist = dist
		end
	end
	if bestModel == nil then
		if selectedAreaIdx > 0 then
			return nil, nil, nil, "No target in Area " .. tostring(selectedAreaIdx)
		end
		return nil, nil, nil, "No target in reach"
	end
	return bestModel, bestId, bestPos, nil
end

local function fireAtTarget()
	if Runtime.Unloaded or not isHuntActive() then
		return 0.2
	end
	if LocalPlayer:GetAttribute("AfkTraining") == true then
		setStatusField("Hunt", "Hunting | Leaving AfkStation")
		return 0.3
	end
	if LocalPlayer:GetAttribute("TypingHunt") or Runtime.InputOwner == "type" then
		return 0.25
	end
	trySkipCutscene()
	if isWorldEventActive() then
		setStatusField("Hunt", "Hunting | Paused (WorldEvent)")
		return 0.5
	end
	local _, _, hrp = getCharacterParts()
	if hrp == nil then
		setStatusField("Hunt", "Hunting | Waiting character")
		return 0.4
	end
	local now = os.clock()
	pruneIdMap(Runtime.PendingIds, now)
	pruneIdMap(Runtime.SkipIds, now)
	if now < Runtime.InputPauseUntil then
		setStatusField("Hunt", string.format("Cooldown %.1fs", Runtime.InputPauseUntil - now))
		return math.clamp(Runtime.InputPauseUntil - now, 0.03, 0.3)
	end
	if Runtime.InFlight ~= nil then
		if isInFlightTimedOut(true) then
			clearInFlight()
		else
			setStatusField("Hunt", "Waiting accept")
			return 0.12
		end
	end
	local minGap = getMinInputGap()
	if now - Runtime.LastInputAt < minGap then
		return math.clamp(minGap - (now - Runtime.LastInputAt), 0.01, 0.2)
	end
	if now < Runtime.NextShotAt then
		return math.clamp(Runtime.NextShotAt - now, 0.01, 0.2)
	end
	local herd = loadSharedModule("Herd")
	local scopeReach = loadSharedModule("ScopeReach")
	local shotCooldown = (herd ~= nil and isFiniteNumber(herd.ShotCooldown)) and herd.ShotCooldown or 0.3
	if scopeReach == nil or typeof(scopeReach.canShoot) ~= "function" then
		setStatusField("Hunt", "Hunting | ScopeReach missing")
		return 0.5
	end
	if parseScopeAreaIndex(State.ScopeArea) == 0 and not isIndexHuntOverrideActive() and typeof(applyScopeArea) == "function" then
		local curUse = tonumber(LocalPlayer:GetAttribute("ScopeUse"))
		if isFiniteNumber(curUse) and curUse < 0.999 and (now - Runtime.LastScopeUseAt) >= 0.5 then
			applyScopeArea("Max (Auto)", true)
		end
	end
	local targetModel, herdId, hitPos, reason = findBestTarget()
	if targetModel == nil or herdId == nil or hitPos == nil then
		if reason == "HerdView missing" or reason == "Eggs missing" or reason == "Eggs.TierRank missing" then
			setStatusField("Hunt", "Hunting | " .. tostring(reason))
		elseif typeof(reason) == "string" and string.sub(reason, 1, 17) == "No target in Area" then
			setStatusField("Hunt", string.format("Hunting | %s | Caught: %d", reason, Runtime.CaughtCount))
		else
			setStatusField("Hunt", string.format("Hunting | %s | Caught: %d", rarityTag(), Runtime.CaughtCount))
		end
		-- Woken instantly by HerdView.ChildAdded when a new pet spawns; 0.35s fallback handles walking pets entering reach.
		return 0.35
	end
	if isTrainPhaseActive() or LocalPlayer:GetAttribute("AfkTraining") == true or LocalPlayer:GetAttribute("TypingHunt") or isWorldEventActive() then
		return 0.2
	end
	local _, _, liveHrp = getCharacterParts()
	if liveHrp == nil then
		return 0.2
	end
	if targetModel.Parent == nil or targetModel:GetAttribute("HerdId") ~= herdId then
		Runtime.SkipIds[herdId] = os.clock() + 0.5
		return 0.05
	end
	local shootCheckOk, inReach = pcall(scopeReach.canShoot, LocalPlayer, hitPos.Z)
	if not shootCheckOk or inReach ~= true then
		Runtime.SkipIds[herdId] = os.clock() + 0.5
		return 0.05
	end
	local shotNow = os.clock()
	Runtime.InputOwner = "shoot"
	Runtime.InFlight = {
		kind = "shoot",
		herdId = herdId,
		word = targetModel.Name,
		startedAt = shotNow,
	}
	Runtime.LastInputAt = shotNow
	local useLucky = State.LuckySwitch == true
	local shootOk = fireRemoteSafe("HerdShoot", herdId, useLucky)
	if not shootOk then
		clearInFlight()
		setStatusField("Hunt", "Hunting | HerdShoot failed")
		return 0.4
	end
	fireRemoteSafe("ShotFx", hitPos)
	local pendingGap = (herd ~= nil and isFiniteNumber(herd.KillLock)) and math.max(3, herd.KillLock) or 4
	Runtime.PendingIds[herdId] = shotNow + pendingGap
	Runtime.NextShotAt = shotNow + shotCooldown + math.clamp(Runtime.AdaptiveShotMargin or 0.015, 0.01, 0.15)
	setStatusField("Hunt", string.format("Hunting | %s | Caught: %d", rarityTag(), Runtime.CaughtCount))
	return math.clamp(shotCooldown + (Runtime.AdaptiveShotMargin or 0.015), 0.02, 0.4)
end

local function waitInterruptibleHunt(myGen, seconds)
	if seconds <= 0 then
		return
	end
	local function stillValid()
		return not Runtime.Unloaded and myGen == Runtime.HuntGen and isHuntActive()
	end
	local deadline = os.clock() + seconds
	while stillValid() do
		local remaining = deadline - os.clock()
		if remaining <= 0 then
			break
		end
		local beforeSeq = Runtime.HuntWakeSeq
		waitWake(Runtime.HuntWakeSignal, math.min(0.25, remaining), stillValid)
		if Runtime.HuntWakeSeq ~= beforeSeq then
			break
		end
	end
end

local function getTierLookupMap(eggs)
	if Runtime.TierLookupMap ~= nil then
		return Runtime.TierLookupMap
	end
	if eggs == nil or typeof(eggs.TierRank) ~= "table" then
		return nil
	end
	local map = {}
	if typeof(eggs.TierShown) == "table" then
		for tierKey, shownText in pairs(eggs.TierShown) do
			if typeof(tierKey) == "string" and typeof(shownText) == "string" and eggs.TierRank[tierKey] ~= nil then
				map[string.lower(shownText)] = tierKey
			end
		end
	end
	for tierKey in pairs(eggs.TierRank) do
		if typeof(tierKey) == "string" then
			map[string.lower(tierKey)] = tierKey
		end
	end
	Runtime.TierLookupMap = map
	return map
end

local function resolveTierFromLabel(rawText)
	if typeof(rawText) ~= "string" or rawText == "" then
		return nil
	end
	local cleaned = string.gsub(rawText, "<[^>]->", "")
	cleaned = string.match(cleaned, "^%s*(.-)%s*$")
	if cleaned == nil or cleaned == "" then
		return nil
	end
	local eggs = loadSharedModule("Eggs")
	local tierMap = getTierLookupMap(eggs)
	if tierMap == nil then
		return nil
	end
	if eggs.TierRank[cleaned] ~= nil then
		return cleaned
	end
	return tierMap[string.lower(cleaned)]
end

local function isGuiChainVisible(inst, stopAt)
	local cur = inst
	while cur ~= nil and cur ~= stopAt do
		if cur:IsA("GuiObject") and not cur.Visible then
			return false
		end
		cur = cur.Parent
	end
	return cur == stopAt
end

local function getTypeHuntRefs()
	local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		return nil, nil, nil
	end
	local direct = playerGui:FindFirstChild("TypeHunt")
	if direct ~= nil and direct:IsA("ScreenGui") and direct.Enabled then
		local lens = direct:FindFirstChild("Lens", true)
		local box = direct:FindFirstChildWhichIsA("TextBox", true)
		if lens ~= nil and lens:IsA("GuiObject") and box ~= nil and box:IsA("TextBox") then
			return direct, lens, box
		end
	end
	return nil, nil, nil
end

local function extractLensWord(raw)
	if typeof(raw) ~= "string" or raw == "" then
		return nil, nil
	end
	local stripped = string.gsub(raw, "<[^>]->", "")
	stripped = string.match(stripped, "^%s*(.-)%s*$") or ""
	if stripped == "" or string.find(stripped, "\240\159\148\146", 1, true) ~= nil then
		return nil, nil
	end
	if string.find(stripped, "[^A-Za-z]") ~= nil then
		return nil, nil
	end
	local word = string.upper(stripped)
	if TypeIgnoreWords[word] then
		return nil, nil
	end
	local len = #word
	if len < 3 or len > 15 then
		return nil, nil
	end
	return word, stripped
end

local function isWordStillOnLens(lens, targetWord, targetLabel)
	if lens == nil or lens.Parent == nil or not lens.Visible then
		return false
	end
	if targetLabel ~= nil and targetLabel.Parent ~= nil and targetLabel:IsDescendantOf(lens) and isGuiChainVisible(targetLabel, lens) then
		local okText, raw = pcall(function()
			return targetLabel.Text
		end)
		if okText then
			local w = extractLensWord(raw)
			if w == targetWord then
				return true
			end
		end
	end
	for _, inst in ipairs(lens:GetDescendants()) do
		if inst:IsA("TextLabel") and isGuiChainVisible(inst, lens) then
			local w = extractLensWord(inst.Text)
			if w == targetWord then
				return true
			end
		end
	end
	return false
end

local function findBestLensWord(lens)
	local eggs = loadSharedModule("Eggs")
	if State.MinRarity ~= "Any" and (eggs == nil or typeof(eggs.TierRank) ~= "table") then
		return nil, nil, "Eggs.TierRank missing", nil
	end
	local tierRankTable = (eggs ~= nil and typeof(eggs.TierRank) == "table") and eggs.TierRank or nil
	local bestWord = nil
	local bestTier = nil
	local bestLabel = nil
	local bestRank = -1
	local bestIsCurrent = false
	local bestLen = math.huge
	local now = os.clock()
	for _, inst in ipairs(lens:GetDescendants()) do
		if not inst:IsA("TextLabel") or not isGuiChainVisible(inst, lens) then
			continue
		end
		local word, stripped = extractLensWord(inst.Text)
		if word == nil then
			continue
		end
		if resolveTierFromLabel(stripped) ~= nil then
			continue
		end
		if Runtime.TypeAcceptedLabels[inst] == word then
			continue
		end
		local skipUntil = Runtime.TypeSkipWords[word]
		if skipUntil ~= nil and now < skipUntil then
			continue
		end
		local len = #word
		local parent = inst.Parent
		local isCurrent = parent ~= nil and parent:IsA("GuiObject") and parent.ZIndex >= 5
		local tier = nil
		local rank = 0
		if parent ~= nil then
			for _, sib in ipairs(parent:GetChildren()) do
				if sib ~= inst and sib:IsA("TextLabel") then
					local sibTier = resolveTierFromLabel(sib.Text)
					if sibTier ~= nil then
						tier = sibTier
						if tierRankTable ~= nil and isFiniteNumber(tierRankTable[tier]) then
							rank = tierRankTable[tier]
						end
						break
					end
				end
			end
		end
		if not isIndexHuntOverrideActive() and not meetsMinRarity(eggs, tier) then
			continue
		end
		if isIndexHuntOverrideActive() then
			local wantTier = tier ~= nil and Runtime.IndexMissingTiers[tier] == true
			if not wantTier then
				continue
			end
		end
		local better = false
		if bestWord == nil then
			better = true
		elseif isCurrent and not bestIsCurrent then
			better = true
		elseif isCurrent == bestIsCurrent and rank > bestRank then
			better = true
		elseif isCurrent == bestIsCurrent and rank == bestRank and len < bestLen then
			better = true
		end
		if better then
			bestWord = word
			bestTier = tier
			bestLabel = inst
			bestRank = rank
			bestIsCurrent = isCurrent
			bestLen = len
		end
	end
	if bestWord == nil then
		return nil, nil, "No matching word", nil
	end
	return bestWord, bestTier, nil, bestLabel
end

local function hasTypeStartedEnter(attempt, gui, lens)
	if attempt.status ~= "pending" or Runtime.CaughtCount > attempt.caughtBefore then
		return true, attempt.status ~= "pending" and attempt.status or "accepted"
	end
	if gui.Parent == nil or not gui.Enabled or not LocalPlayer:GetAttribute("TypingHunt") then
		return true, "closed"
	end
	if lens.Parent == nil or not lens.Visible then
		return true, "lens_hidden"
	end
	local _, _, postHrp = getCharacterParts()
	if postHrp ~= nil and postHrp.Anchored then
		return true, "enterClip"
	end
	if isShotCutscenePlaying() then
		return true, "cutscene"
	end
	return false, nil
end

local function submitWordToTypeHunt(myGen, attempt, gui, lens, box, cleanWord)
	if gui.Parent == nil or not gui.Enabled or lens.Parent == nil or not lens.Visible then
		return false, "closed"
	end
	if cleanWord == "" then
		return false, "invalid"
	end
	local _, _, hrp = getCharacterParts()
	if (hrp ~= nil and hrp.Anchored) or isShotCutscenePlaying() then
		return false, "busy"
	end
	local autoEnter = LocalPlayer:GetAttribute("AutoEnter") == true
	local okCur, curText = pcall(function()
		return box.Text
	end)
	if not okCur or typeof(curText) ~= "string" then
		curText = ""
	end
	-- TypeHunt.onText only calls focusTyped/AutoEnter when #newText > #typed,
	-- so always clear any stale box text before writing cleanWord.
	if curText ~= "" then
		pcall(function()
			box.Text = ""
		end)
		task.wait(0.02)
		if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not isHuntActive() then
			return false, "cancelled"
		end
		local enteredEarly, earlyWhy = hasTypeStartedEnter(attempt, gui, lens)
		if enteredEarly then
			return false, earlyWhy == "closed" and "closed" or "busy"
		end
	end
	local setOk = pcall(function()
		box.Text = cleanWord
	end)
	if not setOk then
		return false, "set failed"
	end
	attempt.submittedAt = os.clock()
	Runtime.LastInputAt = attempt.submittedAt
	if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not isHuntActive() then
		return false, "cancelled"
	end
	-- TypeHunt.onText runs synchronously on Text change.
	-- If AutoEnter == true and word matched, startEnter already set rootPart.Anchored = true immediately.
	if autoEnter then
		local enteredNow, enterNowWhy = hasTypeStartedEnter(attempt, gui, lens)
		if enteredNow then
			if enterNowWhy == "closed" then
				return false, "closed"
			end
			return true, "autoenter_" .. tostring(enterNowWhy)
		end
		task.wait(0.02)
		if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not isHuntActive() then
			return false, "cancelled"
		end
		local entered, enterWhy = hasTypeStartedEnter(attempt, gui, lens)
		if entered then
			if enterWhy == "closed" then
				return false, "closed"
			end
			return true, "autoenter_" .. tostring(enterWhy)
		end
		local okPost, postTxt = pcall(function()
			return box.Text
		end)
		if okPost and postTxt == "" then
			return false, "no_target"
		end
		return false, "autoenter_miss"
	end
	-- AutoEnter is off: check whether onText accepted the word (or nudged/cleared it to "").
	local enteredNow, enterNowWhy = hasTypeStartedEnter(attempt, gui, lens)
	if enteredNow then
		if enterNowWhy == "closed" then
			return false, "closed"
		end
		return true, "already_entered"
	end
	local okAfterSet, afterSetText = pcall(function()
		return box.Text
	end)
	if okAfterSet and afterSetText == "" then
		return false, "no_target"
	end
	if not isWordStillOnLens(lens, attempt.word, attempt.label) then
		return false, "word_gone"
	end
	local fired = false
	local method = "no submit method"
	if box.TextEditable then
		if box:IsFocused() then
			fired = pcall(function()
				box:ReleaseFocus(true)
			end)
			method = fired and "releasefocus" or "releasefocus failed"
		elseif not Runtime.TypePreferCaptureFocus and typeof(firesignal) == "function" then
			fired = pcall(firesignal, box.FocusLost, true)
			method = fired and "firesignal" or "firesignal failed"
		end
		if not fired then
			local okCap = pcall(function()
				box:CaptureFocus()
			end)
			if okCap then
				task.wait(0.015)
				if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not isHuntActive() then
					return false, "cancelled"
				end
				local capEntered, capWhy = hasTypeStartedEnter(attempt, gui, lens)
				if capEntered then
					if capWhy == "closed" then
						return false, "closed"
					end
					return true, "capture_entered"
				end
				local okT, curT = pcall(function()
					return box.Text
				end)
				if not okT or curT ~= cleanWord then
					local resetOk = pcall(function()
						box.Text = cleanWord
					end)
					if not resetOk then
						return false, "set failed"
					end
					local resetEntered, resetWhy = hasTypeStartedEnter(attempt, gui, lens)
					if resetEntered then
						if resetWhy == "closed" then
							return false, "closed"
						end
						return true, "capture_entered"
					end
					task.wait(0.015)
					if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not isHuntActive() then
						return false, "cancelled"
					end
					local postEntered, postWhy = hasTypeStartedEnter(attempt, gui, lens)
					if postEntered then
						if postWhy == "closed" then
							return false, "closed"
						end
						return true, "capture_entered"
					end
				end
				fired = pcall(function()
					box:ReleaseFocus(true)
				end)
				method = fired and "capture_release" or "capture_release failed"
			else
				method = "capture_release failed"
			end
		end
	elseif typeof(firesignal) == "function" then
		fired = pcall(firesignal, box.FocusLost, true)
		method = fired and "firesignal" or "firesignal failed"
	else
		local vim = Runtime.VirtualInputManager
		if vim == nil then
			local vimOk, svc = pcall(function()
				return game:GetService("VirtualInputManager")
			end)
			if vimOk and svc ~= nil then
				Runtime.VirtualInputManager = svc
				vim = svc
			end
		end
		if vim ~= nil then
			fired = pcall(function()
				vim:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
				task.wait(0.015)
				vim:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
			end)
			method = fired and "return" or "return failed"
		end
	end
	if not fired then
		return false, method
	end
	attempt.submittedAt = os.clock()
	Runtime.LastInputAt = attempt.submittedAt
	-- Verify TypeHunt.startEnter actually triggered (rootPart.Anchored / lens hidden / server reply)
	-- instead of TypeHunt.miss() (which keeps lens visible and clears box.Text after 0.22s).
	local verifyDeadline = os.clock() + 0.28
	local function typeStillValid()
		return not Runtime.Unloaded and myGen == Runtime.TypeGen and isHuntActive()
	end
	while true do
		if not typeStillValid() then
			return false, "cancelled"
		end
		local entered, enterWhy = hasTypeStartedEnter(attempt, gui, lens)
		if entered then
			if enterWhy == "closed" then
				return false, "closed"
			end
			return true, method
		end
		local okT, curT = pcall(function()
			return box.Text
		end)
		if okT and curT == "" then
			return false, "miss"
		end
		if os.clock() >= verifyDeadline then
			break
		end
		waitWake(Runtime.TypeWakeSignal, 0.02, typeStillValid)
	end
	if method == "firesignal" then
		Runtime.TypePreferCaptureFocus = true
	end
	return false, "enter_not_triggered"
end

local function waitForTypeServerAcceptance(myGen, attempt, gui, lens, box)
	local waitStart = os.clock()
	-- TypeHunt.enterClip takes ~1.5-2.5s and TypeHunt holds up to 4s after enterClip for HerdKill/HerdRefused.
	local maxWait = 6.5
	local sawClip = false
	local releasedAt = 0
	local cutsceneAt = 0
	local closedAt = 0
	local function stillValid()
		return not Runtime.Unloaded and myGen == Runtime.TypeGen and isHuntActive()
	end
	while true do
		if not stillValid() then
			return "cancelled", "cancelled"
		end
		if isWorldEventActive() then
			return "cancelled", "world_event"
		end
		if attempt.status == "accepted" or Runtime.CaughtCount > attempt.caughtBefore then
			attempt.status = "accepted"
			attempt.serverConfirmed = true
			return "accepted", attempt.reason or "HerdKill"
		end
		if attempt.status == "refused" then
			return "refused", attempt.reason or "HerdRefused"
		end
		local now = os.clock()
		local curScopePts = tonumber(LocalPlayer:GetAttribute("ScopePoints")) or 0
		if curScopePts > attempt.scopePointsBefore then
			attempt.status = "accepted"
			attempt.serverConfirmed = true
			attempt.reason = "ScopePoints"
			return "accepted", "ScopePoints"
		end
		local _, _, curHrp = getCharacterParts()
		local anchored = curHrp ~= nil and curHrp.Anchored
		local typingActive = LocalPlayer:GetAttribute("TypingHunt") == true
		local guiClosed = gui.Parent == nil or not gui.Enabled or not typingActive
		local lensHidden = lens.Parent == nil or not lens.Visible
		local cutscene = isShotCutscenePlaying()
		if anchored or lensHidden then
			sawClip = true
		end
		if cutscene then
			task.spawn(trySkipCutscene)
			if cutsceneAt == 0 then
				cutsceneAt = now
			end
			if now - cutsceneAt >= 0.12 then
				attempt.status = "accepted"
				attempt.serverConfirmed = true
				attempt.reason = "cutscene"
				return "accepted", "cutscene"
			end
		else
			cutsceneAt = 0
		end
		if guiClosed then
			if closedAt == 0 then
				closedAt = now
			end
			if now - closedAt >= 0.2 then
				return "cancelled", "left_typehunt"
			end
		else
			closedAt = 0
			-- If TypeHunt.release() ran (e.g. refused or 4s timeout), anchored is false, lens is visible, and box.Text == ""
			if sawClip and not anchored and not lensHidden then
				local okT, curT = pcall(function()
					return box.Parent ~= nil and box.Text or ""
				end)
				if okT and curT == "" then
					if releasedAt == 0 then
						releasedAt = now
					end
					if now - releasedAt >= 0.15 then
						attempt.status = "timeout"
						attempt.reason = "released"
						return "timeout", "released"
					end
				else
					releasedAt = 0
				end
			else
				releasedAt = 0
			end
		end
		if now - waitStart >= maxWait then
			attempt.status = "timeout"
			attempt.reason = "server_timeout"
			return "timeout", "server_timeout"
		end
		-- Wakes on the exact frame HerdKill/HerdRefused/ScopePoints/Lens Visible arrives.
		waitWake(Runtime.TypeWakeSignal, 0.06, stillValid)
	end
end

local function ensureLensWatcher(lens)
	if Runtime.Unloaded or lens == nil or Runtime.LensWatchInst == lens then
		return
	end
	for _, conn in ipairs(Runtime.LensWatchConns) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(Runtime.LensWatchConns)
	Runtime.LensWatchInst = lens
	local okV, visConn = pcall(function()
		return lens:GetPropertyChangedSignal("Visible"):Connect(function()
			if not Runtime.Unloaded and isHuntActive() then
				wakeTypeLoop()
			end
		end)
	end)
	if okV and visConn ~= nil then
		table.insert(Runtime.LensWatchConns, visConn)
	end
	local okD, descConn = pcall(function()
		return lens.DescendantAdded:Connect(function(inst)
			if not Runtime.Unloaded and isHuntActive() and inst:IsA("TextLabel") then
				wakeTypeLoop()
			end
		end)
	end)
	if okD and descConn ~= nil then
		table.insert(Runtime.LensWatchConns, descConn)
	end
end

local function startAutoTypeLoop()
	Runtime.TypeGen = Runtime.TypeGen + 1
	local myGen = Runtime.TypeGen
	Runtime.TypeStuckSince = 0
	cancelThread(Runtime.TypeTask)
	Runtime.TypeTask = nil
	if Runtime.InFlight ~= nil and Runtime.InFlight.kind == "type" then
		clearInFlight()
	end
	Runtime.LastSubmittedWord = ""
	Runtime.LastSubmittedAt = 0
	if not isHuntActive() or Runtime.Unloaded then
		if Runtime.InputOwner == "type" then
			Runtime.InputOwner = "none"
		end
		setStatusField("Type", "")
		return
	end
	Runtime.TypeTask = task.spawn(function()
		bindHuntListeners()
		local function validType()
			return not Runtime.Unloaded and myGen == Runtime.TypeGen and isHuntActive()
		end
		while validType() do
			local now = os.clock()
			pruneIdMap(Runtime.TypeSkipWords, now)
			if LocalPlayer:GetAttribute("AfkTraining") == true or not LocalPlayer:GetAttribute("TypingHunt") then
				Runtime.TypeStuckSince = 0
				Runtime.TypeSessionLockedGui = nil
				Runtime.TypeSessionLockedAt = 0
				if Runtime.InputOwner == "type" then
					Runtime.InputOwner = "none"
					if Runtime.InFlight ~= nil and Runtime.InFlight.kind == "type" then
						clearInFlight()
					end
					Runtime.LastSubmittedWord = ""
					Runtime.LastSubmittedAt = 0
				end
				setStatusField("Type", "")
				waitWake(Runtime.TypeWakeSignal, 0.5, validType)
			else
				if not Runtime.HuntListenersBound then
					bindHuntListeners()
				end
				Runtime.InputOwner = "type"
				local gui, lens, box = getTypeHuntRefs()
				local _, _, typeHrp = getCharacterParts()
				if gui ~= nil and Runtime.TypeSessionLockedGui ~= nil and Runtime.TypeSessionLockedGui ~= gui then
					Runtime.TypeSessionLockedGui = nil
					Runtime.TypeSessionLockedAt = 0
				end
				if gui == nil or lens == nil or box == nil then
					Runtime.TypeStuckSince = 0
					if gui == nil then
						Runtime.TypeSessionLockedGui = nil
						Runtime.TypeSessionLockedAt = 0
					end
					waitWake(Runtime.TypeWakeSignal, 0.25, validType)
				elseif isWorldEventActive() then
					Runtime.TypeStuckSince = 0
					Runtime.TypeSessionLockedGui = nil
					Runtime.TypeSessionLockedAt = 0
					clearInFlight()
					Runtime.LastSubmittedWord = ""
					Runtime.LastSubmittedAt = 0
					triggerLeaveTypeHunt(gui)
					setStatusField("Type", "Typing | Paused (WorldEvent)")
					waitWake(Runtime.TypeWakeSignal, 0.8, validType)
				elseif typeHrp ~= nil and typeHrp.Anchored then
					Runtime.TypeStuckSince = 0
					setStatusField("Type", "Waiting shot")
					waitWake(Runtime.TypeWakeSignal, 0.15, validType)
				elseif Runtime.TypeSessionLockedGui == gui then
					-- TypeHunt always exits after 1 accepted catch (Hunt.txt calls waitBusy() -> exit()).
					-- Never type a second word into the same ScreenGui session while waiting for exit().
					Runtime.TypeStuckSince = 0
					if Runtime.TypeSessionLockedAt > 0 and (now - Runtime.TypeSessionLockedAt) >= 8.0 then
						Runtime.TypeSessionLockedGui = nil
						Runtime.TypeSessionLockedAt = 0
						triggerLeaveTypeHunt(gui)
						setStatusField("Type", "Closing stale lens")
						waitWake(Runtime.TypeWakeSignal, 0.4, validType)
					else
						setStatusField("Type", string.format("Caught — closing lens | Caught: %d", Runtime.CaughtCount))
						waitWake(Runtime.TypeWakeSignal, 0.2, validType)
					end
				elseif not lens.Visible then
					ensureLensWatcher(lens)
					if Runtime.TypeStuckSince == 0 then
						Runtime.TypeStuckSince = now
					end
					if Runtime.InFlight ~= nil and isInFlightTimedOut(false) then
						clearInFlight()
					end
					if now - Runtime.TypeStuckSince >= 10 then
						clearInFlight()
						Runtime.LastSubmittedWord = ""
						Runtime.LastSubmittedAt = 0
						triggerLeaveTypeHunt(gui)
						Runtime.TypeStuckSince = 0
						waitWake(Runtime.TypeWakeSignal, 0.6, validType)
					else
						setStatusField("Type", Runtime.InFlight ~= nil and "Waiting accept" or string.format("Typing | %s | Caught: %d", rarityTag(), Runtime.CaughtCount))
						waitWake(Runtime.TypeWakeSignal, 0.2, validType)
					end
				elseif now < Runtime.InputPauseUntil then
					Runtime.TypeStuckSince = 0
					setStatusField("Type", string.format("Cooldown %.1fs", Runtime.InputPauseUntil - now))
					waitWake(Runtime.TypeWakeSignal, math.clamp(Runtime.InputPauseUntil - now, 0.03, 0.3), validType)
				elseif Runtime.InFlight ~= nil then
					Runtime.TypeStuckSince = 0
					if isInFlightTimedOut(true) then
						clearInFlight()
					else
						setStatusField("Type", "Waiting accept")
						waitWake(Runtime.TypeWakeSignal, 0.12, validType)
					end
				elseif now - Runtime.LastInputAt < getMinInputGap() then
					Runtime.TypeStuckSince = 0
					waitWake(Runtime.TypeWakeSignal, math.clamp(getMinInputGap() - (now - Runtime.LastInputAt), 0.01, 0.2), validType)
				else
					ensureLensWatcher(lens)
					Runtime.TypeStuckSince = 0
					local word, _, pickErr, wordLabel = findBestLensWord(lens)
					if word == nil then
						setStatusField("Type", string.format("Typing | %s | %s", rarityTag(), tostring(pickErr)))
						waitWake(Runtime.TypeWakeSignal, 0.2, validType)
					elseif word == Runtime.LastSubmittedWord and (now - Runtime.LastSubmittedAt) < 5.0 then
						setStatusField("Type", "Waiting accept")
						waitWake(Runtime.TypeWakeSignal, 0.15, validType)
					else
						local cleanWord = string.sub(string.gsub(string.upper(word), "[^A-Z]", ""), 1, 15)
						if cleanWord == "" then
							Runtime.TypeSkipWords[word] = now + 2.0
							waitWake(Runtime.TypeWakeSignal, 0.1, validType)
						else
							Runtime.TypeAttemptSeq = Runtime.TypeAttemptSeq + 1
							local attempt = {
								id = Runtime.TypeAttemptSeq,
								kind = "type",
								herdId = nil,
								word = word,
								label = wordLabel,
								startedAt = now,
								submittedAt = now,
								caughtBefore = Runtime.CaughtCount,
								scopePointsBefore = tonumber(LocalPlayer:GetAttribute("ScopePoints")) or 0,
								status = "pending",
								reason = nil,
								resolvedAt = 0,
								serverConfirmed = false,
							}
							Runtime.InFlight = attempt
							Runtime.LastInputAt = now
							Runtime.LastSubmittedWord = word
							Runtime.LastSubmittedAt = now
							setStatusField("Type", "Typing " .. word)
							local sent, submitMethod = submitWordToTypeHunt(myGen, attempt, gui, lens, box, cleanWord)
							if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not isHuntActive() then
								if Runtime.InFlight == attempt then
									clearInFlight()
								end
								break
							end
							if not sent then
								if Runtime.InFlight == attempt then
									clearInFlight()
								end
								-- Double-check whether the word actually got accepted right as submit returned false
								local lateAccept, lateWhy = hasTypeStartedEnter(attempt, gui, lens)
								if lateAccept and lateWhy ~= "closed" then
									Runtime.TypeSessionLockedGui = gui
									Runtime.TypeSessionLockedAt = os.clock()
									setStatusField("Type", "Waiting server: " .. word)
									waitWake(Runtime.TypeWakeSignal, 0.2, validType)
								else
									Runtime.LastSubmittedWord = ""
									Runtime.LastSubmittedAt = 0
									if box.Parent ~= nil then
										local okT, curT = pcall(function()
											return box.Text
										end)
										if okT and curT == cleanWord then
											pcall(function()
												box.Text = ""
											end)
										end
									end
									if submitMethod == "miss" or submitMethod == "no_target" or submitMethod == "autoenter_miss" then
										Runtime.TypeSkipWords[word] = os.clock() + 1.2
										waitWake(Runtime.TypeWakeSignal, 0.35, validType)
									elseif submitMethod ~= "cancelled" and submitMethod ~= "busy" and submitMethod ~= "closed" then
										Runtime.TypeSkipWords[word] = os.clock() + 1.5
										waitWake(Runtime.TypeWakeSignal, 0.25, validType)
									else
										waitWake(Runtime.TypeWakeSignal, 0.15, validType)
									end
								end
							else
								-- Lock this TypeHunt ScreenGui immediately so we never send a second word into it
								Runtime.TypeSessionLockedGui = gui
								Runtime.TypeSessionLockedAt = os.clock()
								setStatusField("Type", "Waiting server: " .. word)
								local verdict, verdictReason = waitForTypeServerAcceptance(myGen, attempt, gui, lens, box)
								if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not isHuntActive() then
									if Runtime.InFlight == attempt then
										clearInFlight()
									end
									break
								end
								if Runtime.InFlight == attempt then
									clearInFlight()
								end
								if verdict == "accepted" then
									Runtime.TypeSubmitCount = Runtime.TypeSubmitCount + 1
									Runtime.LastSubmittedWord = ""
									Runtime.LastSubmittedAt = 0
									if wordLabel ~= nil then
										Runtime.TypeAcceptedLabels[wordLabel] = word
									end
									Runtime.TypeSkipWords[word] = os.clock() + 2.5
									-- Keep TypeSessionLockedGui set until TypeHunt.exit() disables this ScreenGui!
									Runtime.TypeSessionLockedGui = gui
									Runtime.TypeSessionLockedAt = os.clock()
									setStatusField("Type", string.format("Accepted %s | Caught: %d", word, Runtime.CaughtCount))
									waitWake(Runtime.TypeWakeSignal, 0.2, validType)
								elseif verdict == "refused" then
									Runtime.TypeSessionLockedGui = nil
									Runtime.TypeSessionLockedAt = 0
									if verdictReason ~= "Wait" then
										Runtime.TypeSkipWords[word] = os.clock() + 3.0
									end
									setStatusField("Type", "Typing | Refused: " .. tostring(verdictReason))
									waitWake(Runtime.TypeWakeSignal, 0.15, validType)
								elseif verdict == "timeout" then
									if verdictReason == "released" then
										Runtime.TypeSessionLockedGui = nil
										Runtime.TypeSessionLockedAt = 0
									end
									Runtime.LastSubmittedWord = ""
									Runtime.LastSubmittedAt = 0
									Runtime.TypeSkipWords[word] = os.clock() + 2.5
									setStatusField("Type", "Typing | Server timeout")
									waitWake(Runtime.TypeWakeSignal, 0.2, validType)
								else
									waitWake(Runtime.TypeWakeSignal, 0.1, validType)
								end
							end
						end
					end
				end
			end
		end
		if myGen == Runtime.TypeGen then
			if Runtime.InputOwner == "type" then
				Runtime.InputOwner = "none"
			end
			Runtime.TypeTask = nil
		end
	end)
end

local function startAutoHuntLoop()
	Runtime.HuntGen = Runtime.HuntGen + 1
	local myGen = Runtime.HuntGen
	stopWalkNow()
	cancelThread(Runtime.HuntTask)
	Runtime.HuntTask = nil
	if not isHuntActive() or Runtime.Unloaded then
		startAutoTypeLoop()
		setStatusField("Hunt", "")
		return
	end
	startAutoTypeLoop()
	Runtime.HuntTask = task.spawn(function()
		bindHuntListeners()
		if not isEventHuntOverrideActive() and not isIndexHuntOverrideActive() and typeof(applyScopeArea) == "function" then
			Runtime.LastScopeUseAt = 0
			applyScopeArea(State.ScopeArea, true)
		end
		local function valid()
			return not Runtime.Unloaded and myGen == Runtime.HuntGen and isHuntActive()
		end
		while valid() do
			trySkipCutscene()
			if LocalPlayer:GetAttribute("AfkTraining") == true then
				stopAutoTrainSession(false)
				stopWalkNow()
				setStatusField("Hunt", "Hunting | Leaving AfkStation")
				local left = ensureLeftAfk(valid, 3)
				if not valid() then
					break
				end
				if left then
					local _, _, hHrp = getCharacterParts()
					local sLine = hHrp and getNearestScopeLine(hHrp.Position) or nil
					walkOutOfOwnAfkZone(valid, sLine)
				else
					setStatusField("Hunt", "Hunting | Blocked (AfkTraining)")
					waitInterruptibleHunt(myGen, 0.8)
				end
			elseif LocalPlayer:GetAttribute("TypingHunt") then
				stopWalkNow()
				waitInterruptibleHunt(myGen, 0.4)
			elseif isWorldEventActive() then
				stopWalkNow()
				setStatusField("Hunt", "Hunting | Paused (WorldEvent)")
				waitInterruptibleHunt(myGen, 0.8)
			else
				if not Runtime.HuntListenersBound then
					bindHuntListeners()
				end
				local _, _, hrp = getCharacterParts()
				if hrp == nil then
					setStatusField("Hunt", "Hunting | Waiting character")
					waitInterruptibleHunt(myGen, 0.5)
				else
					local linePos, dist, lineErr = getNearestScopeLine(hrp.Position)
					local herd = loadSharedModule("Herd")
					local maxArrive = (herd ~= nil and isFiniteNumber(herd.ShotReach)) and math.max(2, herd.ShotReach - 1) or 4
					local arriveDist = math.min(4, maxArrive)
					if linePos == nil then
						setStatusField("Hunt", "Hunting | " .. tostring(lineErr))
						waitInterruptibleHunt(myGen, 1.0)
					elseif dist > arriveDist then
						local detour = getScopeDetourWaypoint(hrp.Position, linePos)
						if detour ~= nil then
							walkToPos(detour, 3, 10, State.AutoCycle and nil or "Hunt", "Hunting | Routing around desk", valid, false)
							if not valid() then
								break
							end
						end
						local arrived, walkMsg = walkToPos(linePos, arriveDist, 18, State.AutoCycle and nil or "Hunt", "Hunting | Walking to line", valid, false)
						if not valid() then
							break
						end
						if not arrived then
							setStatusField("Hunt", "Hunting | " .. tostring(walkMsg))
							waitInterruptibleHunt(myGen, walkMsg == "Cancelled" and 0.1 or 1.5)
						end
					else
						waitInterruptibleHunt(myGen, fireAtTarget())
					end
				end
			end
		end
		stopWalkNow()
		if myGen == Runtime.HuntGen then
			Runtime.HuntTask = nil
		end
	end)
end

local function startAutoCycleLoop()
	Runtime.CycleGen = Runtime.CycleGen + 1
	local myGen = Runtime.CycleGen
	cancelThread(Runtime.CycleTask)
	Runtime.CycleTask = nil
	if not State.AutoCycle or Runtime.Unloaded then
		Runtime.CycleTrainActive = false
		Runtime.CycleHuntActive = false
		setStatusField("Cycle", "")
		if State.AutoTrain and not isEventHuntOverrideActive() and not isIndexHuntOverrideActive() then
			startAutoTrainLoop(false)
			return
		end
		if not State.AutoTrain and not isEventHuntOverrideActive() and not isIndexHuntOverrideActive() then
			stopAutoTrainSession(true)
		end
		startAutoHuntLoop()
		return
	end
	Runtime.CycleTask = task.spawn(function()
		local function cycleValid()
			return not Runtime.Unloaded and myGen == Runtime.CycleGen and State.AutoCycle
		end
		local function cyclePhaseValid()
			return cycleValid() and not isEventHuntOverrideActive() and not isIndexHuntOverrideActive()
		end
		while cycleValid() do
			if isEventHuntOverrideActive() then
				setStatusField("Cycle", "Event: " .. (Runtime.ActiveEventName ~= "" and Runtime.ActiveEventName or "Event"))
				task.wait(0.5)
				continue
			end
			if isIndexHuntOverrideActive() then
				setStatusField("Cycle", "Index: " .. (Runtime.IndexAreaName ~= "" and Runtime.IndexAreaName or "Active"))
				task.wait(0.5)
				continue
			end
			local trainTarget = clampNumber(State.TrainSecs, 5, 3600, Defaults.TrainSecs)
			local huntTarget = clampNumber(State.HuntSecs, 5, 3600, Defaults.HuntSecs)
			Runtime.CycleHuntActive = false
			Runtime.CycleTrainActive = true
			stopHuntAndTypeLoops()
			startAutoTrainLoop(true)
			local enterDeadline = os.clock() + 30
			while cyclePhaseValid() and not isAfkSessionActive() and os.clock() < enterDeadline do
				if LocalPlayer:GetAttribute("TypingHunt") then
					setStatusField("Cycle", "Cycle Train | Exiting hunt")
				else
					local _, _, lvl = getOwnedAfkStation()
					if isFiniteNumber(lvl) and lvl == 0 then
						setStatusField("Cycle", "Cycle Train | Desk unbought (Lv0)")
					else
						setStatusField("Cycle", "Cycle Train | Entering desk")
					end
				end
				task.wait(0.3)
			end
			if not cyclePhaseValid() then
				Runtime.CycleTrainActive = false
				if not cycleValid() then
					break
				end
				continue
			end
			local trainStart = os.clock()
			local trainEnd = trainStart + trainTarget
			while cyclePhaseValid() and os.clock() < trainEnd do
				local elapsed = math.min(trainTarget, math.max(0, math.floor(os.clock() - trainStart)))
				if isAfkSessionActive() then
					setStatusField("Cycle", string.format("Cycle Train %ds/%ds | 2x: %d", elapsed, trainTarget, Runtime.BoostClickCount))
				else
					setStatusField("Cycle", string.format("Cycle Train %ds/%ds | Re-entering", elapsed, trainTarget))
				end
				task.wait(0.3)
			end
			Runtime.CycleTrainActive = false
			stopAutoTrainSession(true)
			if not cyclePhaseValid() then
				if not cycleValid() then
					break
				end
				continue
			end
			setStatusField("Cycle", "Cycle Hunt | Leaving desk")
			ensureLeftAfk(cyclePhaseValid, 4)
			if not cyclePhaseValid() then
				if not cycleValid() then
					break
				end
				continue
			end
			local _, _, cHrp = getCharacterParts()
			local cScope = cHrp and getNearestScopeLine(cHrp.Position) or nil
			walkOutOfOwnAfkZone(cyclePhaseValid, cScope)
			if not cyclePhaseValid() then
				if not cycleValid() then
					break
				end
				continue
			end
			Runtime.CycleHuntActive = true
			startAutoHuntLoop()
			local huntStart = os.clock()
			local huntEnd = huntStart + huntTarget
			while cyclePhaseValid() and os.clock() < huntEnd do
				local elapsed = math.min(huntTarget, math.max(0, math.floor(os.clock() - huntStart)))
				setStatusField("Cycle", string.format("Cycle Hunt %ds/%ds | %s | Caught: %d", elapsed, huntTarget, rarityTag(), Runtime.CaughtCount))
				task.wait(0.3)
			end
			Runtime.CycleHuntActive = false
			if cyclePhaseValid() then
				stopHuntAndTypeLoops()
			end
		end
		Runtime.CycleTrainActive = false
		Runtime.CycleHuntActive = false
		setStatusField("Cycle", "")
		if not State.AutoTrain and not isEventHuntOverrideActive() and not isIndexHuntOverrideActive() then
			stopAutoTrainSession(true)
		end
		if myGen == Runtime.CycleGen then
			Runtime.CycleTask = nil
		end
	end)
end

reconcileActiveMode = function()
	if Runtime.Unloaded then
		return
	end
	if isEventHuntOverrideActive() or isIndexHuntOverrideActive() then
		if not State.AutoCycle then
			Runtime.CycleGen = Runtime.CycleGen + 1
			cancelThread(Runtime.CycleTask)
			Runtime.CycleTask = nil
			Runtime.CycleTrainActive = false
			Runtime.CycleHuntActive = false
			setStatusField("Cycle", "")
		elseif Runtime.CycleTask == nil then
			startAutoCycleLoop()
		end
		stopAutoTrainSession(true)
		if Runtime.HuntTask == nil then
			startAutoHuntLoop()
		end
		return
	end
	if State.AutoCycle then
		startAutoCycleLoop()
		return
	end
	Runtime.CycleGen = Runtime.CycleGen + 1
	cancelThread(Runtime.CycleTask)
	Runtime.CycleTask = nil
	Runtime.CycleTrainActive = false
	Runtime.CycleHuntActive = false
	setStatusField("Cycle", "")
	if State.AutoTrain then
		startAutoTrainLoop(false)
	elseif State.AutoHunt then
		stopAutoTrainSession(true)
		startAutoHuntLoop()
	else
		stopAutoTrainSession(true)
		startAutoHuntLoop()
	end
end

local function restoreScopeAreaChoice(prev)
	if typeof(prev) ~= "string" or prev == "" then
		return
	end
	State.ScopeArea = prev
	setScopeAreaDropdownUi(prev)
	if typeof(applyScopeArea) == "function" then
		Runtime.LastScopeUseAt = 0
		applyScopeArea(prev, false)
	end
end

local function restoreAfterEvent()
	local prev = Runtime.PrevScopeAreaBeforeEvent
	Runtime.PrevScopeAreaBeforeEvent = ""
	local wasIndexActive = Runtime.IndexActive
	if State.AutoCompleteIndex and typeof(refreshIndexPlan) == "function" then
		pcall(refreshIndexPlan, true)
	end
	if isIndexHuntOverrideActive() then
		if prev ~= "" and Runtime.PrevScopeAreaBeforeIndex == "" then
			Runtime.PrevScopeAreaBeforeIndex = prev
		end
		if wasIndexActive then
			startAutoHuntLoop()
		end
		return
	end
	if prev ~= "" then
		restoreScopeAreaChoice(prev)
	end
	reconcileActiveMode()
end

updateQuestStatusLabel = function()
	local questsMod = loadSharedModule("Quests")
	local attrName = (questsMod ~= nil and typeof(questsMod.Attribute) == "string") and questsMod.Attribute or "DailyQuests"
	local raw = LocalPlayer:GetAttribute(attrName)
	if typeof(raw) ~= "string" or raw == "" then
		safeSetLabel(Runtime.Elements.QuestStatusLabel, "Quests: None / Locked", "LastQuestStatus")
		return
	end
	local okDec, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not okDec or typeof(data) ~= "table" then
		safeSetLabel(Runtime.Elements.QuestStatusLabel, "Quests: Syncing...", "LastQuestStatus")
		return
	end
	local list = data.Quests or data.List or data
	if typeof(list) ~= "table" then
		safeSetLabel(Runtime.Elements.QuestStatusLabel, "Quests: None", "LastQuestStatus")
		return
	end
	local parts = {}
	for _, q in ipairs(list) do
		if typeof(q) == "table" then
			local id = tostring(q.Id or "Quest")
			local prog = tonumber(q.Progress or q.Count or q.Value) or 0
			local goal = tonumber(q.Goal or q.Target) or 0
			local done = q.Done == true or q.Claimed == true or (goal > 0 and prog >= goal)
			if done then
				table.insert(parts, id .. " DONE")
			elseif goal > 0 then
				table.insert(parts, string.format("%s %d/%d", id, math.floor(prog), math.floor(goal)))
			else
				table.insert(parts, id)
			end
		end
	end
	if #parts == 0 then
		safeSetLabel(Runtime.Elements.QuestStatusLabel, "Quests: None", "LastQuestStatus")
	else
		safeSetLabel(Runtime.Elements.QuestStatusLabel, "Quests: " .. table.concat(parts, " | "), "LastQuestStatus")
	end
end

syncEventHuntState = function()
	if Runtime.Unloaded or Runtime.EventCheckRunning then
		return
	end
	Runtime.EventCheckRunning = true
	local ok, err = pcall(function()
		if not State.AutoHuntEvent then
			if Runtime.EventHuntActive then
				Runtime.EventHuntActive = false
				Runtime.ActiveEventName = ""
				restoreAfterEvent()
			end
			return
		end
		local ev = getActiveWeatherEvent()
		local active = ev ~= nil
		local evName = (ev ~= nil and typeof(ev.Name) == "string") and ev.Name or ""
		if active then
			Runtime.ActiveEventName = evName
			if not Runtime.EventHuntActive then
				Runtime.EventHuntActive = true
				local restoreTarget = Runtime.PrevScopeAreaBeforeIndex ~= "" and Runtime.PrevScopeAreaBeforeIndex or State.ScopeArea
				Runtime.PrevScopeAreaBeforeEvent = restoreTarget
				State.ScopeArea = "Max (Auto)"
				setScopeAreaDropdownUi("Max (Auto)")
				if typeof(applyScopeArea) == "function" then
					Runtime.LastScopeUseAt = 0
					applyScopeArea("Max (Auto)", false)
				end
				stopAutoTrainSession(true)
				startAutoHuntLoop()
			end
		elseif Runtime.EventHuntActive then
			Runtime.EventHuntActive = false
			Runtime.ActiveEventName = ""
			restoreAfterEvent()
		end
	end)
	Runtime.EventCheckRunning = false
	if not ok then
		logRemoteError("syncEventHuntState", err)
	end
end

local function safePetScore(pet)
	if typeof(pet) ~= "table" then
		return 0
	end
	local c = tonumber(pet.Cash)
	if isFiniteNumber(c) then
		return c
	end
	local s = tonumber(pet.Sell)
	if isFiniteNumber(s) then
		return s
	end
	return 0
end

local function safeSortPets(list, petsMod)
	if typeof(list) ~= "table" or #list <= 1 then
		return
	end
	if petsMod ~= nil and typeof(petsMod.byRank) == "function" then
		local sortOk = pcall(table.sort, list, petsMod.byRank)
		if sortOk then
			return
		end
	end
	pcall(table.sort, list, function(a, b)
		return safePetScore(a) > safePetScore(b)
	end)
end

local function refreshPetStatus()
	local total = #Runtime.PetsSnapshot
	local equipped = 0
	for _, pet in ipairs(Runtime.PetsSnapshot) do
		if typeof(pet) == "table" and pet.Equipped == true then
			equipped = equipped + 1
		end
	end
	local capText = Runtime.MaxEquipped > 0 and tostring(Runtime.MaxEquipped) or "?"
	if State.AutoEquipBest and Runtime.EquipNextIn > 0 then
		setPetStatus(string.format("%d/%s eq | %d total | Equip in %ds", equipped, capText, total, Runtime.EquipNextIn))
	else
		setPetStatus(string.format("%d/%s eq | %d total", equipped, capText, total))
	end
end

local function bindPetListeners()
	if Runtime.PetListenersBound or Runtime.Unloaded then
		return
	end
	local eggState = getRemote("EggState", "RemoteEvent")
	if eggState == nil then
		return
	end
	local stateConn = eggState.OnClientEvent:Connect(function(payload)
		if Runtime.Unloaded or typeof(payload) ~= "table" then
			return
		end
		if isFiniteNumber(payload.MaxEquipped) then
			Runtime.MaxEquipped = math.floor(payload.MaxEquipped)
		end
		if typeof(payload.Pets) == "table" then
			Runtime.PetsSnapshot = payload.Pets
			if State.AutoEquipBest then
				local now = os.clock()
				if now - (Runtime.LastEquipAutoAt or 0) >= 2.5 then
					local okEquip, errEquip = pcall(function()
						local petsMod = loadSharedModule("Pets")
						local cap = math.max(tonumber(Runtime.MaxEquipped) or 0, 1)
						local list = {}
						for _, p in ipairs(payload.Pets) do
							if typeof(p) == "table" then
								table.insert(list, p)
							end
						end
						if #list > 0 then
							safeSortPets(list, petsMod)
							local needsEquip = false
							for i = 1, math.min(cap, #list) do
								if list[i].Equipped ~= true then
									needsEquip = true
									break
								end
							end
							if needsEquip then
								Runtime.LastEquipAutoAt = now
								task.spawn(function()
									fireRemoteSafe("EggAction", "EquipBest")
								end)
							end
						end
					end)
					if not okEquip then
						logRemoteError("AutoEquipBest.EggState", errEquip)
					end
				end
			end
		end
		refreshPetStatus()
	end)
	table.insert(Runtime.Connections, stateConn)
	Runtime.PetListenersBound = true
end

local function requestPetSync()
	bindPetListeners()
	local ok = fireRemoteSafe("EggAction", "Sync")
	return ok
end

local function fireEquipBest()
	local ok = fireRemoteSafe("EggAction", "EquipBest")
	if not ok then
		setPetStatus("EggAction missing")
	end
	return ok
end

local function startEquipBestLoop()
	Runtime.PetGen = Runtime.PetGen + 1
	local myGen = Runtime.PetGen
	cancelThread(Runtime.PetTask)
	Runtime.PetTask = nil
	if not State.AutoEquipBest or Runtime.Unloaded then
		Runtime.EquipNextIn = 0
		refreshPetStatus()
		return
	end
	Runtime.PetTask = task.spawn(function()
		requestPetSync()
		fireEquipBest()
		local interval = 45
		local elapsed = 0
		Runtime.EquipNextIn = interval
		refreshPetStatus()
		while not Runtime.Unloaded and myGen == Runtime.PetGen and State.AutoEquipBest do
			task.wait(1)
			if Runtime.Unloaded or myGen ~= Runtime.PetGen or not State.AutoEquipBest then
				break
			end
			elapsed = elapsed + 1
			if elapsed >= interval then
				elapsed = 0
				fireEquipBest()
			end
			Runtime.EquipNextIn = math.max(1, interval - elapsed)
			refreshPetStatus()
		end
		if myGen == Runtime.PetGen then
			Runtime.EquipNextIn = 0
			Runtime.PetTask = nil
		end
	end)
end

local function syncLuckySwitchRemote(enabled)
	if Runtime.Unloaded then
		return
	end
	Runtime.LuckyGen = Runtime.LuckyGen + 1
	local myGen = Runtime.LuckyGen
	cancelThread(Runtime.LuckyTask)
	local targetVal = enabled == true
	Runtime.LuckyTask = task.delay(0.3, function()
		if Runtime.Unloaded or myGen ~= Runtime.LuckyGen then
			return
		end
		Runtime.LuckyTask = nil
		fireRemoteSafe("LuckyTypeSwitch", targetVal)
	end)
end

local function getStaticScopeAreaList()
	local options = { "Max (Auto)" }
	local indexMap = { ["Max (Auto)"] = 0 }
	for i, entry in ipairs(StaticScopeAreas) do
		local label = tostring(i) .. ". " .. entry[2]
		table.insert(options, label)
		indexMap[label] = i
	end
	Runtime.ScopeAreaOptions = options
	Runtime.ScopeAreaMap = indexMap
	return options
end

local function updateScopeInfoLabel()
	if Runtime.Unloaded then
		return
	end
	local scopeReach = loadSharedModule("ScopeReach")
	local animalIndex = loadSharedModule("AnimalIndex")
	local pts = math.max(tonumber(LocalPlayer:GetAttribute("ScopePoints")) or 0, 0)
	local maxStage = 1
	if scopeReach ~= nil and typeof(scopeReach.reached) == "function" then
		local okR, rVal = pcall(scopeReach.reached, pts)
		if okR and isFiniteNumber(rVal) and rVal >= 1 then
			maxStage = math.floor(rVal)
		end
	end
	local maxName = (StaticScopeAreas[maxStage] ~= nil and StaticScopeAreas[maxStage][2]) or ("Stage " .. tostring(maxStage))
	if scopeReach ~= nil and typeof(scopeReach.stageName) == "function" then
		local okN, nVal = pcall(scopeReach.stageName, maxStage)
		if okN and typeof(nVal) == "string" and nVal ~= "" then
			maxName = nVal
		end
	end
	if animalIndex ~= nil and typeof(animalIndex.shownStage) == "function" then
		local okF, fVal = pcall(animalIndex.shownStage, maxName)
		if okF and typeof(fVal) == "string" and fVal ~= "" then
			maxName = fVal
		end
	end
	local selIdx = parseScopeAreaIndex(State.ScopeArea)
	local text
	if selIdx <= 0 then
		text = string.format("Scope: Max (%d. %s) | Power: %s", maxStage, maxName, formatShortNumber(pts))
	else
		text = string.format("Scope: %s | Max: %d. %s (%s)", tostring(State.ScopeArea), maxStage, maxName, formatShortNumber(pts))
	end
	safeSetLabel(Runtime.Elements.ScopeInfoLabel, text, "LastScopeInfoText")
end

local function buildScopeAreaList()
	local options = { "Max (Auto)" }
	local indexMap = { ["Max (Auto)"] = 0 }
	local ok, err = pcall(function()
		local scopeReach = loadSharedModule("ScopeReach")
		local animalIndex = loadSharedModule("AnimalIndex")
		local stagesFolder = workspace:FindFirstChild("Stages")
		local count = #StaticScopeAreas
		if scopeReach ~= nil and typeof(scopeReach.StageRange) == "table" and #scopeReach.StageRange > 0 then
			count = #scopeReach.StageRange
		end
		local lastOpen = count
		if scopeReach ~= nil and typeof(scopeReach.lastOpen) == "function" then
			local okOpen, openVal = pcall(scopeReach.lastOpen)
			if okOpen and isFiniteNumber(openVal) and openVal >= 1 then
				lastOpen = math.floor(openVal)
			end
		end
		local pts = math.max(tonumber(LocalPlayer:GetAttribute("ScopePoints")) or 0, 0)
		local thresholds = (scopeReach ~= nil and typeof(scopeReach.StageRange) == "table") and scopeReach.StageRange or nil
		for i = 1, math.min(count, lastOpen) do
			local st = stagesFolder ~= nil and stagesFolder:FindFirstChild("Stage" .. tostring(i)) or nil
			if stagesFolder ~= nil then
				if st == nil or st:GetAttribute("Fogged") == true then
					break
				end
				if scopeReach ~= nil and typeof(scopeReach.isOpen) == "function" then
					local okStageOpen, isOpen = pcall(scopeReach.isOpen, st)
					if okStageOpen and isOpen == false then
						break
					end
				end
			end
			local fallback = StaticScopeAreas[i]
			local rawName = (fallback ~= nil and fallback[2]) or ("Stage " .. tostring(i))
			if st ~= nil then
				local attrName = st:GetAttribute("StageName")
				if typeof(attrName) == "string" and attrName ~= "" then
					rawName = attrName
				end
			elseif scopeReach ~= nil and typeof(scopeReach.stageName) == "function" then
				local okN, nVal = pcall(scopeReach.stageName, i)
				if okN and typeof(nVal) == "string" and nVal ~= "" then
					rawName = nVal
				end
			end
			if animalIndex ~= nil and typeof(animalIndex.shownStage) == "function" then
				local okFmt, fmtName = pcall(animalIndex.shownStage, rawName)
				if okFmt and typeof(fmtName) == "string" and fmtName ~= "" then
					rawName = fmtName
				end
			end
			local needPts = (thresholds ~= nil and isFiniteNumber(thresholds[i])) and thresholds[i] or ((fallback ~= nil and fallback[1]) or 0)
			local unlocked = pts >= needPts
			local label = unlocked and (tostring(i) .. ". " .. rawName) or (tostring(i) .. ". " .. rawName .. " (Locked)")
			table.insert(options, label)
			indexMap[label] = i
		end
	end)
	if not ok then
		logRemoteError("buildScopeAreaList", err)
		return getStaticScopeAreaList()
	end
	if #options <= 1 then
		return getStaticScopeAreaList()
	end
	Runtime.ScopeAreaOptions = options
	Runtime.ScopeAreaMap = indexMap
	updateScopeInfoLabel()
	return options
end

local function refreshScopeAreaDropdown()
	if Runtime.Unloaded then
		return
	end
	rebuildStageZBoundsCache()
	local prevIdx = parseScopeAreaIndex(State.ScopeArea)
	local refreshed = buildScopeAreaList()
	local scopeDrop = Runtime.Elements.ScopeArea
	if scopeDrop ~= nil and typeof(scopeDrop.Refresh) == "function" and not Runtime.Unloaded then
		withExecIdentity(function()
			scopeDrop:Refresh(refreshed)
		end)
	end
	-- Keep State.ScopeArea synced if a stage label transitioned from "(Locked)" to unlocked or got trimmed
	if prevIdx > 0 then
		local matchedLabel = nil
		for _, opt in ipairs(refreshed) do
			if Runtime.ScopeAreaMap[opt] == prevIdx then
				matchedLabel = opt
				break
			end
		end
		if matchedLabel ~= nil then
			if State.ScopeArea ~= matchedLabel then
				State.ScopeArea = matchedLabel
				setScopeAreaDropdownUi(matchedLabel)
			end
		else
			State.ScopeArea = Defaults.ScopeArea
			setScopeAreaDropdownUi(Defaults.ScopeArea)
			if typeof(applyScopeArea) == "function" then
				Runtime.LastScopeUseAt = 0
				applyScopeArea(Defaults.ScopeArea, true)
			end
		end
	end
	updateScopeInfoLabel()
end

applyScopeArea = function(choice, silent)
	if Runtime.Unloaded then
		return false
	end
	local now = os.clock()
	if silent == true and now - Runtime.LastScopeUseAt < 0.12 then
		return true
	end
	local areaIndex = parseScopeAreaIndex(choice)
	local pts = math.max(tonumber(LocalPlayer:GetAttribute("ScopePoints")) or 0, 0)
	if areaIndex == nil or areaIndex == 0 then
		Runtime.LastScopeUseAt = now
		Runtime.LastScopeApplyPts = pts
		fireRemoteSafe("ScopeUse", 1)
		updateScopeInfoLabel()
		return true
	end
	local scopeReach = loadSharedModule("ScopeReach")
	local thresholds = {}
	if scopeReach ~= nil and typeof(scopeReach.StageRange) == "table" and #scopeReach.StageRange > 0 then
		thresholds = scopeReach.StageRange
	else
		for i, entry in ipairs(StaticScopeAreas) do
			thresholds[i] = entry[1]
		end
	end
	local lastOpen = #thresholds
	if scopeReach ~= nil and typeof(scopeReach.lastOpen) == "function" then
		local okOpen, openVal = pcall(scopeReach.lastOpen)
		if okOpen and isFiniteNumber(openVal) then
			lastOpen = math.floor(openVal)
		end
	end
	local needPts = isFiniteNumber(thresholds[areaIndex]) and thresholds[areaIndex] or math.huge
	if areaIndex > lastOpen or pts < needPts then
		if not silent then
			notifyUser("Scope Area", "Area locked (need " .. formatShortNumber(needPts) .. " pts)", 3)
		end
		return false
	end
	local maxArea = areaIndex
	if scopeReach ~= nil and typeof(scopeReach.reached) == "function" then
		local okReach, rVal = pcall(scopeReach.reached, pts)
		if okReach and isFiniteNumber(rVal) then
			maxArea = math.floor(rVal)
		end
	else
		maxArea = 1
		for i = 1, math.min(#thresholds, lastOpen) do
			if pts >= thresholds[i] then
				maxArea = i
			else
				break
			end
		end
	end
	local frac = 1
	if areaIndex < maxArea and pts > 0 then
		local nextThresh = thresholds[areaIndex + 1]
		if isFiniteNumber(nextThresh) and nextThresh > needPts then
			-- Aim near the upper edge (~98%) of the selected stage so all 3 herd lanes
			-- (including Lane 3's 1.5x rare rate) stay within ScopeReach.canShoot without entering areaIndex+1.
			local span = nextThresh - needPts
			local upper = nextThresh - math.max(1, math.floor(span * 0.02))
			local targetPts = math.clamp(upper, needPts, math.max(needPts, nextThresh - 1))
			frac = math.clamp(targetPts / pts, 0, 1)
			if scopeReach ~= nil and typeof(scopeReach.reached) == "function" then
				local usedPts = math.floor(pts * frac + 0.5)
				local okChk, chkStage = pcall(scopeReach.reached, usedPts)
				if okChk and isFiniteNumber(chkStage) and math.floor(chkStage) > areaIndex then
					local midPts = math.clamp(math.floor((needPts + nextThresh - 1) * 0.5), needPts, math.max(needPts, nextThresh - 1))
					frac = math.clamp(midPts / pts, 0, 1)
				end
			end
		else
			frac = math.clamp(needPts / pts, 0, 1)
		end
	end
	Runtime.LastScopeUseAt = now
	Runtime.LastScopeApplyPts = pts
	fireRemoteSafe("ScopeUse", frac)
	updateScopeInfoLabel()
	return true
end

local function readUnlockedAnimalsAttr()
	local set = {}
	local raw = LocalPlayer:GetAttribute("UnlockedAnimals")
	if typeof(raw) == "string" and raw ~= "" then
		for name in string.gmatch(raw, "[^,]+") do
			set[name] = true
		end
	end
	return set
end

local IndexAdminStages = {
	Hidden = true,
	Candy = true,
	Space = true,
	Subzero = true,
	Event = true,
	Scaled = true,
}

local IndexOldToNewStage = {
	Forest = "Ancient Forest",
	Savanna = "Scorched Desert",
	Jungle = "Jungle Ruins",
	Desert = "Frozen Tundra",
	Snow = "Rot Swamp",
	Swamp = "Coral Reef",
	Ocean = "Abyss",
	["Deep Sea"] = "Red Canyon",
	Dino = "Crystal Cave",
	Circus = "Magma Forge",
	Spooky = "Haunted Grave",
	Volcano = "Storm Peaks",
	Sakura = "Toxic Wasteland",
	["Robot City"] = "Neon City",
	Kingdom = "Sky Islands",
	Myth = "Lost Temple",
	["Alien Planet"] = "Deep Space",
}

local function readCreaturesByStage()
	if Runtime.CreaturesStageCache ~= nil and Runtime.CreaturesStageNames ~= nil then
		return Runtime.CreaturesStageCache, Runtime.CreaturesStageNames
	end
	local scopeReach = loadSharedModule("ScopeReach")
	local animalIndex = loadSharedModule("AnimalIndex")
	local eggs = loadSharedModule("Eggs")
	local stagesFolder = workspace:FindFirstChild("Stages")
	local stageCount = #StaticScopeAreas
	if scopeReach ~= nil and typeof(scopeReach.StageRange) == "table" and #scopeReach.StageRange > 0 then
		stageCount = math.max(stageCount, #scopeReach.StageRange)
	end
	if stagesFolder ~= nil then
		for _, st in ipairs(stagesFolder:GetChildren()) do
			local idx = tonumber(string.match(st.Name, "^Stage(%d+)$"))
			if idx ~= nil and idx > stageCount then
				stageCount = math.floor(idx)
			end
		end
	end
	local stageNames = {}
	local stageIndexByLower = {}
	local buckets = {}
	for i = 1, stageCount do
		local rawName = (StaticScopeAreas[i] ~= nil and StaticScopeAreas[i][2]) or ("Stage " .. tostring(i))
		local st = stagesFolder ~= nil and stagesFolder:FindFirstChild("Stage" .. tostring(i)) or nil
		if st ~= nil then
			local attrName = st:GetAttribute("StageName")
			if typeof(attrName) == "string" and attrName ~= "" then
				rawName = attrName
			end
		elseif scopeReach ~= nil and typeof(scopeReach.stageName) == "function" then
			local okN, nVal = pcall(scopeReach.stageName, i)
			if okN and typeof(nVal) == "string" and nVal ~= "" then
				rawName = nVal
			end
		end
		local shownName = rawName
		if animalIndex ~= nil and typeof(animalIndex.shownStage) == "function" then
			local okF, fVal = pcall(animalIndex.shownStage, rawName)
			if okF and typeof(fVal) == "string" and fVal ~= "" then
				shownName = fVal
			end
		end
		stageNames[i] = shownName
		stageIndexByLower[string.lower(rawName)] = i
		stageIndexByLower[string.lower(shownName)] = i
		buckets[i] = {}
	end
	local creatures = loadSharedModule("Creatures")
	local list = nil
	if creatures ~= nil and typeof(creatures.index) == "function" then
		local okList, res = pcall(creatures.index)
		if okList and typeof(res) == "table" then
			list = res
		end
	end
	if list == nil and animalIndex ~= nil and typeof(animalIndex.stages) == "function" then
		local okSt, sts = pcall(animalIndex.stages, false)
		if okSt and typeof(sts) == "table" then
			list = {}
			for _, st in ipairs(sts) do
				if typeof(st) == "table" and typeof(st.Animals) == "table" then
					for _, a in ipairs(st.Animals) do
						table.insert(list, a)
					end
				end
			end
		end
	end
	if list == nil then
		return nil, stageNames
	end
	local hasHuntedFn = animalIndex ~= nil and typeof(animalIndex.hunted) == "function"
	local hasStageOfFn = eggs ~= nil and typeof(eggs.stageOf) == "function"
	for _, animal in ipairs(list) do
		if typeof(animal) == "table" and typeof(animal.name) == "string" and typeof(animal.stage) == "string" then
			local isHunted = true
			if hasHuntedFn then
				local okH, hVal = pcall(animalIndex.hunted, animal)
				if okH and hVal == false then
					isHunted = false
				end
			end
			if isHunted and animal.tier ~= "Mystery" and animal.tier ~= "Scaled" and not IndexAdminStages[animal.stage] then
				local idx = nil
				if hasStageOfFn then
					local okS, sIdx = pcall(eggs.stageOf, animal.name)
					if okS and isFiniteNumber(sIdx) and sIdx >= 1 then
						idx = math.floor(sIdx)
					end
				end
				if idx == nil then
					local mapped = IndexOldToNewStage[animal.stage] or animal.stage
					idx = stageIndexByLower[string.lower(mapped)] or stageIndexByLower[string.lower(animal.stage)]
				end
				if idx ~= nil then
					if buckets[idx] == nil then
						buckets[idx] = {}
						stageNames[idx] = stageNames[idx] or animal.stage
					end
					table.insert(buckets[idx], animal)
				end
			end
		end
	end
	Runtime.CreaturesStageCache = buckets
	Runtime.CreaturesStageNames = stageNames
	return buckets, stageNames
end

refreshIndexPlan = function(applyArea)
	local buckets, stageNames = readCreaturesByStage()
	if buckets == nil then
		setIndexStatus("Creatures unavailable")
		return false
	end
	local unlocked = readUnlockedAnimalsAttr()
	local scopeReach = loadSharedModule("ScopeReach")
	local pts = math.max(tonumber(LocalPlayer:GetAttribute("ScopePoints")) or 0, 0)
	local thresholds = (scopeReach ~= nil and typeof(scopeReach.StageRange) == "table" and #scopeReach.StageRange > 0) and scopeReach.StageRange or nil
	local lastOpen = thresholds and #thresholds or #StaticScopeAreas
	if scopeReach ~= nil and typeof(scopeReach.lastOpen) == "function" then
		local okOpen, openVal = pcall(scopeReach.lastOpen)
		if okOpen and isFiniteNumber(openVal) and openVal >= 1 then
			lastOpen = math.floor(openVal)
		end
	end
	local totalAnimals = 0
	local totalUnlocked = 0
	local nextAreaIdx = 0
	local nextAreaName = ""
	local nextAreaLeft = 0
	local allUnindexed = {}
	local nextMissingTiers = {}
	local nextMissingPreview = ""
	for i = 1, #buckets do
		local animals = buckets[i]
		local stageLeft = 0
		local stageMissingTiers = {}
		local stageMissingNames = {}
		for _, animal in ipairs(animals) do
			totalAnimals = totalAnimals + 1
			if unlocked[animal.name] then
				totalUnlocked = totalUnlocked + 1
			else
				allUnindexed[animal.name] = true
				stageLeft = stageLeft + 1
				if typeof(animal.tier) == "string" and animal.tier ~= "" then
					stageMissingTiers[animal.tier] = true
				end
				if #stageMissingNames < 2 then
					local shownName = (typeof(animal.shown) == "string" and animal.shown ~= "") and animal.shown or animal.name
					table.insert(stageMissingNames, shownName)
				end
			end
		end
		if stageLeft > 0 and nextAreaIdx == 0 and i <= lastOpen then
			local needPts = (thresholds ~= nil and isFiniteNumber(thresholds[i])) and thresholds[i] or ((StaticScopeAreas[i] ~= nil and StaticScopeAreas[i][1]) or 0)
			if pts >= needPts then
				nextAreaIdx = i
				nextAreaName = stageNames[i] or ("Stage " .. tostring(i))
				nextAreaLeft = stageLeft
				nextMissingTiers = stageMissingTiers
				if #stageMissingNames > 0 then
					nextMissingPreview = table.concat(stageMissingNames, ", ")
					if stageLeft > #stageMissingNames then
						nextMissingPreview = nextMissingPreview .. "+"
					end
				end
			end
		end
	end
	Runtime.IndexTotalUnlocked = totalUnlocked
	Runtime.IndexTotalAnimals = totalAnimals
	Runtime.IndexUnindexed = allUnindexed
	Runtime.IndexMissingTiers = nextMissingTiers
	Runtime.IndexMissingPreview = nextMissingPreview
	if nextAreaIdx > 0 then
		local areaChanged = Runtime.IndexAreaIdx ~= nextAreaIdx
		Runtime.IndexAreaIdx = nextAreaIdx
		Runtime.IndexAreaName = nextAreaName
		Runtime.IndexAreaLeft = nextAreaLeft
		Runtime.IndexCompleteNotified = false
		if applyArea and State.AutoCompleteIndex and not isEventHuntOverrideActive() then
			local wasActive = Runtime.IndexActive
			if not wasActive and Runtime.PrevScopeAreaBeforeIndex == "" then
				Runtime.PrevScopeAreaBeforeIndex = State.ScopeArea
			end
			Runtime.IndexActive = true
			local targetChoice = tostring(nextAreaIdx) .. ". " .. nextAreaName
			if areaChanged or not wasActive or State.ScopeArea ~= targetChoice then
				State.ScopeArea = targetChoice
				setScopeAreaDropdownUi(targetChoice)
				Runtime.LastScopeUseAt = 0
				applyScopeArea(targetChoice, false)
			end
			if not wasActive then
				stopAutoTrainSession(true)
				startAutoHuntLoop()
			end
		end
		if nextMissingPreview ~= "" then
			setIndexStatus(string.format("%d/%d | %d. %s (%d: %s)", totalUnlocked, totalAnimals, nextAreaIdx, nextAreaName, nextAreaLeft, nextMissingPreview))
		else
			setIndexStatus(string.format("%d/%d | %d. %s (%d left)", totalUnlocked, totalAnimals, nextAreaIdx, nextAreaName, nextAreaLeft))
		end
		return true
	end
	Runtime.IndexAreaIdx = 0
	Runtime.IndexAreaName = ""
	Runtime.IndexAreaLeft = 0
	if Runtime.IndexActive then
		Runtime.IndexActive = false
		if not Runtime.IndexCompleteNotified and State.AutoCompleteIndex then
			Runtime.IndexCompleteNotified = true
			notifyUser("Index Complete", string.format("%d/%d unlocked in reachable areas", totalUnlocked, totalAnimals), 5)
		end
		local prevScope = Runtime.PrevScopeAreaBeforeIndex
		Runtime.PrevScopeAreaBeforeIndex = ""
		if prevScope ~= "" and not isEventHuntOverrideActive() then
			restoreScopeAreaChoice(prevScope)
		end
		reconcileActiveMode()
	end
	if totalAnimals > 0 and totalUnlocked >= totalAnimals then
		setIndexStatus(string.format("%d/%d | Complete!", totalUnlocked, totalAnimals))
	else
		setIndexStatus(string.format("%d/%d | Unlocked areas done", totalUnlocked, totalAnimals))
	end
	return false
end

local function startAutoIndexLoop()
	Runtime.IndexGen = Runtime.IndexGen + 1
	local myGen = Runtime.IndexGen
	cancelThread(Runtime.IndexTask)
	Runtime.IndexTask = nil
	if Runtime.Unloaded then
		return
	end
	if not State.AutoCompleteIndex then
		local wasActive = Runtime.IndexActive
		local prevScope = Runtime.PrevScopeAreaBeforeIndex
		Runtime.IndexActive = false
		Runtime.PrevScopeAreaBeforeIndex = ""
		Runtime.IndexAreaIdx = 0
		Runtime.IndexAreaName = ""
		Runtime.IndexAreaLeft = 0
		Runtime.IndexCompleteNotified = false
		table.clear(Runtime.IndexUnindexed)
		table.clear(Runtime.IndexMissingTiers)
		Runtime.IndexMissingPreview = ""
		refreshIndexPlan(false)
		if wasActive then
			if prevScope ~= "" and not isEventHuntOverrideActive() then
				restoreScopeAreaChoice(prevScope)
			end
			reconcileActiveMode()
		end
		return
	end
	Runtime.IndexTask = task.spawn(function()
		while not Runtime.Unloaded and myGen == Runtime.IndexGen and State.AutoCompleteIndex do
			local ok, err = pcall(refreshIndexPlan, true)
			if not ok then
				setIndexStatus("Err: " .. string.sub(tostring(err), 1, 40))
			end
			task.wait(5.0)
		end
		if myGen == Runtime.IndexGen then
			Runtime.IndexTask = nil
		end
	end)
end

local function bindExtraListeners()
	if Runtime.ExtraListenersBound or Runtime.Unloaded then
		return
	end
	local offlineRemote = getRemote("OfflineEarnings", "RemoteEvent")
	if offlineRemote ~= nil then
		local offConn = offlineRemote.OnClientEvent:Connect(function(a, b)
			if Runtime.Unloaded or not State.AutoOfflineClaim then
				return
			end
			if typeof(a) == "number" and isFiniteNumber(a) and a > 0 then
				local ok = fireRemoteSafe("OfflineEarnings", "claim")
				if ok then
					notifyUser("Offline Earnings", string.format("Auto-claimed (%ds away)", math.floor(tonumber(b) or 0)), 3)
				end
			end
		end)
		table.insert(Runtime.Connections, offConn)
		Runtime.ExtraListenersBound = true
	end
end

local function tryClaimFreeChest()
	if Runtime.Unloaded or LocalPlayer:GetAttribute("FreeChestClaimed") == true then
		return
	end
	fireRemoteSafe("FreeChestClaim")
end

local function tryAskOfflineEarnings()
	bindExtraListeners()
	fireRemoteSafe("OfflineEarnings", "ask")
end

local function getOwnedFarmPlot()
	local farmMod = loadSharedModule("Farm")
	if farmMod ~= nil and typeof(farmMod.plotOf) == "function" then
		local okPlot, plot = pcall(farmMod.plotOf, LocalPlayer)
		if okPlot and typeof(plot) == "Instance" and plot.Parent ~= nil then
			return plot
		end
	end
	local farms = workspace:FindFirstChild("Farms")
	if farms == nil then
		return nil
	end
	for _, model in ipairs(farms:GetChildren()) do
		if model:IsA("Model") and model:GetAttribute("Owner") == LocalPlayer.UserId then
			return model
		end
	end
	return nil
end

local function getPenUpgradeInfo()
	local plot = getOwnedFarmPlot()
	local farmMod = loadSharedModule("Farm")
	local level = tonumber(LocalPlayer:GetAttribute("FarmLevel")) or 1
	local maxLevel = (farmMod ~= nil and typeof(farmMod.Prices) == "table" and #farmMod.Prices > 0) and #farmMod.Prices or 6
	if plot ~= nil then
		local pLvl = tonumber(plot:GetAttribute("Level"))
		if isFiniteNumber(pLvl) then
			level = math.floor(pLvl)
		end
		local pMax = tonumber(plot:GetAttribute("MaxLevel"))
		if isFiniteNumber(pMax) then
			maxLevel = math.max(maxLevel, math.floor(pMax))
		end
	end
	local nextPrice = nil
	if level < maxLevel then
		if farmMod ~= nil and typeof(farmMod.Prices) == "table" and isFiniteNumber(farmMod.Prices[level + 1]) then
			nextPrice = farmMod.Prices[level + 1]
		elseif isFiniteNumber(StaticFarmPrices[level + 1]) then
			nextPrice = StaticFarmPrices[level + 1]
		end
	end
	return level, maxLevel, nextPrice
end

local function getDeskUpgradeInfo()
	local afkShared = loadSharedModule("AfkStation")
	local level = tonumber(LocalPlayer:GetAttribute("AfkTargetLevel")) or 1
	local maxLevel = 33
	local nextPrice = nil
	if afkShared ~= nil then
		if typeof(afkShared.top) == "function" then
			local okTop, topVal = pcall(afkShared.top)
			if okTop and isFiniteNumber(topVal) then
				maxLevel = math.floor(topVal)
			end
		end
		if typeof(afkShared.level) == "function" then
			local okLvl, lvlVal = pcall(afkShared.level, LocalPlayer)
			if okLvl and isFiniteNumber(lvlVal) then
				level = math.floor(lvlVal)
			end
		end
		if level < maxLevel and typeof(afkShared.after) == "function" then
			local okAfter, nextInfo = pcall(afkShared.after, level)
			if okAfter and typeof(nextInfo) == "table" and isFiniteNumber(nextInfo.Price) then
				nextPrice = nextInfo.Price
			end
		end
	end
	return level, maxLevel, nextPrice
end

local function getLiveMinRarityChoices()
	local out = { "Any" }
	local seen = { Any = true }
	local eggs = loadSharedModule("Eggs")
	if eggs ~= nil and typeof(eggs.TierOrder) == "table" and #eggs.TierOrder > 0 then
		for _, t in ipairs(eggs.TierOrder) do
			if typeof(t) == "string" and t ~= "" and not seen[t] then
				seen[t] = true
				table.insert(out, t)
			end
		end
		return out
	end
	for _, t in ipairs(TierChoices) do
		if not seen[t] then
			seen[t] = true
			table.insert(out, t)
		end
	end
	return out
end

local function getLiveMinSizeChoices()
	local out = { "Any", "Normal" }
	local seen = { Any = true, Normal = true }
	local luck = loadSharedModule("Luck")
	if luck ~= nil and typeof(luck.Sizes) == "table" and #luck.Sizes > 0 then
		for i = #luck.Sizes, 1, -1 do
			local entry = luck.Sizes[i]
			local sName = typeof(entry) == "table" and entry[3] or nil
			if typeof(sName) == "string" and sName ~= "" and not seen[sName] then
				seen[sName] = true
				if isFiniteNumber(entry[1]) then
					SizeRankMap[sName] = entry[1]
				end
				table.insert(out, sName)
			end
		end
		return out
	end
	return MinSizeChoices
end

local function getLiveMutationChoices()
	local out = { "None" }
	local seen = { None = true }
	local petsMod = loadSharedModule("Pets")
	local extraMuts = {}
	if petsMod ~= nil and typeof(petsMod.Mutations) == "table" then
		for mName, mult in pairs(petsMod.Mutations) do
			if typeof(mName) == "string" and mName ~= "" and isFiniteNumber(mult) then
				MutationRankMap[mName] = mult
				table.insert(extraMuts, { name = mName, mult = mult })
			end
		end
		table.sort(extraMuts, function(a, b)
			if a.mult ~= b.mult then
				return a.mult < b.mult
			end
			return a.name < b.name
		end)
	end
	local luck = loadSharedModule("Luck")
	if luck ~= nil and typeof(luck.Mutations) == "table" and #luck.Mutations > 0 then
		for i = #luck.Mutations, 1, -1 do
			local entry = luck.Mutations[i]
			local mName = typeof(entry) == "table" and entry[1] or nil
			if typeof(mName) == "string" and mName ~= "" and not seen[mName] then
				seen[mName] = true
				table.insert(out, mName)
			end
		end
	end
	-- Also include special/event/future server mutations defined in Pets.Mutations (e.g., Frost).
	for _, entry in ipairs(extraMuts) do
		if not seen[entry.name] then
			seen[entry.name] = true
			table.insert(out, entry.name)
		end
	end
	if #out <= 1 then
		return MutationChoices
	end
	return out
end

syncLiveGameData = function(showToast)
	if Runtime.Unloaded or Runtime.SyncInProgress then
		return
	end
	Runtime.SyncInProgress = true
	local ok, err = pcall(function()
		table.clear(Runtime.AnimalMetaCache)
		Runtime.TierLookupMap = nil
		Runtime.CreaturesStageCache = nil
		Runtime.CreaturesStageNames = nil
		rebuildStageZBoundsCache()

		local liveTiers = getLiveMinRarityChoices()
		MinRarityChoices = liveTiers
		local minDrop = Runtime.Elements.MinRarity
		if minDrop ~= nil and typeof(minDrop.Refresh) == "function" and not Runtime.Unloaded then
			withExecIdentity(function()
				minDrop:Refresh(liveTiers)
			end)
		end

		local liveSizes = getLiveMinSizeChoices()
		MinSizeChoices = liveSizes
		local sizeDrop = Runtime.Elements.MinSize
		if sizeDrop ~= nil and typeof(sizeDrop.Refresh) == "function" and not Runtime.Unloaded then
			withExecIdentity(function()
				sizeDrop:Refresh(liveSizes)
			end)
		end

		local liveMuts = getLiveMutationChoices()
		MutationChoices = liveMuts
		local mutDrop = Runtime.Elements.SelectedMutations
		if mutDrop ~= nil and typeof(mutDrop.Refresh) == "function" and not Runtime.Unloaded then
			withExecIdentity(function()
				mutDrop:Refresh(liveMuts)
			end)
		end

		refreshScopeAreaDropdown()
		local areaCount = math.max(0, #Runtime.ScopeAreaOptions - 1)
		local tierCount = math.max(0, #MinRarityChoices - 1)
		local sizeCount = math.max(0, #MinSizeChoices - 1)
		local mutCount = math.max(0, #MutationChoices - 1)
		Runtime.SyncCounts = {
			Areas = areaCount,
			Tiers = tierCount,
			Sizes = sizeCount,
			Mutations = mutCount,
		}
		local syncText = string.format(
			"Server Sync: %d Areas • %d Tiers • %d Sizes • %d Muts (v%s)",
			areaCount,
			tierCount,
			sizeCount,
			mutCount,
			SCRIPT_VERSION
		)
		safeSetLabel(Runtime.Elements.ServerSyncLabel, syncText, "LastServerSyncText")
		if showToast then
			notifyUser("Server Sync Complete", string.format("%d Areas, %d Tiers, %d Sizes, %d Mutations synced", areaCount, tierCount, sizeCount, mutCount), 3)
		end
	end)
	Runtime.SyncInProgress = false
	if not ok then
		logRemoteError("syncLiveGameData", err)
	end
end

hotReloadScript = function()
	if Runtime.Unloaded or Runtime.ReloadInProgress then
		return
	end
	if typeof(loadstring) ~= "function" then
		notifyUser("Hot Reload Failed", "loadstring unavailable", 4)
		return
	end
	Runtime.ReloadInProgress = true
	notifyUser("Hot Reload", "Fetching latest v" .. SCRIPT_VERSION .. "+ from GitHub...", 3)
	task.spawn(function()
		restoreExecIdentity()
		local okFetch, src = pcall(function()
			return game:HttpGet(REMOTE_SOURCE_URL .. "?t=" .. tostring(math.floor(os.time())))
		end)
		if Runtime.Unloaded then
			Runtime.ReloadInProgress = false
			return
		end
		if not okFetch or typeof(src) ~= "string" or #src < 500 then
			Runtime.ReloadInProgress = false
			notifyUser("Hot Reload Failed", "Could not download latest script", 4)
			return
		end
		local okCompile, fn, compileErr = pcall(loadstring, src)
		if not okCompile or typeof(fn) ~= "function" then
			Runtime.ReloadInProgress = false
			notifyUser("Hot Reload Failed", "Compile error: " .. string.sub(tostring(compileErr or fn), 1, 60), 4)
			return
		end
		if Runtime.Unloaded then
			Runtime.ReloadInProgress = false
			return
		end
		-- The newly loaded script automatically runs Env.HuntHubCleanup() on boot.
		local okRun, runErr = pcall(fn)
		if not Runtime.Unloaded then
			Runtime.ReloadInProgress = false
		end
		if not okRun then
			warn("HuntHub hot-reload execution failed: " .. tostring(runErr))
		end
	end)
end

local function tryUpgradePen()
	local now = os.clock()
	if now - Runtime.LastPenUpgradeAt < 1.0 then
		return
	end
	local level, maxLevel, nextPrice = getPenUpgradeInfo()
	if level >= maxLevel or nextPrice == nil then
		return
	end
	local money = tonumber(LocalPlayer:GetAttribute("Money"))
	if not isFiniteNumber(money) or money < nextPrice then
		return
	end
	Runtime.LastPenUpgradeAt = now
	fireRemoteSafe("FarmUpgrade")
end

local function tryUpgradeDesk()
	local now = os.clock()
	if now - Runtime.LastDeskUpgradeAt < 1.0 then
		return
	end
	local level, maxLevel, nextPrice = getDeskUpgradeInfo()
	if level >= maxLevel or nextPrice == nil then
		return
	end
	local money = tonumber(LocalPlayer:GetAttribute("Money"))
	if not isFiniteNumber(money) or money < nextPrice then
		return
	end
	Runtime.LastDeskUpgradeAt = now
	fireRemoteSafe("AfkUpgrade")
end

local function tryUpgradeKeyboard()
	local now = os.clock()
	if now - Runtime.LastKeyboardUpgradeAt < 1.0 then
		return
	end
	local typeShop = loadSharedModule("TypeShop")
	if typeShop == nil or typeof(typeShop.ById) ~= "table" or typeof(typeShop.owned) ~= "function" or typeof(typeShop.price) ~= "function" then
		return
	end
	local okOwned, owned = pcall(typeShop.owned, LocalPlayer)
	if not okOwned or typeof(owned) ~= "table" then
		return
	end
	local money = LocalPlayer:GetAttribute("Money")
	if not isFiniteNumber(money) then
		money = 0
	end
	local bestAffordable = nil
	local bestOrder = -1
	local currentTypeId = LocalPlayer:GetAttribute("TypeId")
	local bestOwned = nil
	local bestOwnedOrder = -1
	for id, info in pairs(typeShop.ById) do
		if typeof(info) == "table" and isFiniteNumber(info.Order) then
			if owned[id] then
				if info.Order > bestOwnedOrder then
					bestOwnedOrder = info.Order
					bestOwned = id
				end
			else
				local okPrice, price = pcall(typeShop.price, LocalPlayer, info)
				if okPrice and isFiniteNumber(price) and money >= price and info.Order > bestOrder then
					bestOrder = info.Order
					bestAffordable = id
				end
			end
		end
	end
	if bestAffordable ~= nil and bestOrder > bestOwnedOrder then
		Runtime.LastKeyboardUpgradeAt = now
		fireRemoteSafe("TypeShopBuy", bestAffordable)
		return
	end
	if bestOwned ~= nil and currentTypeId ~= bestOwned then
		Runtime.LastKeyboardUpgradeAt = now
		fireRemoteSafe("TypeShopEquip", bestOwned)
	end
end

local function isPetProtectedLimited(eggs, pet)
	if pet.Limited == true or pet.Boost ~= nil then
		return true
	end
	if eggs ~= nil and typeof(eggs.tierOf) == "function" and typeof(pet.Animal) == "string" then
		local okT, tier = pcall(eggs.tierOf, pet.Animal)
		if okT and (tier == "Scaled" or tier == "Event") then
			return true
		end
	end
	return false
end

local function trySmartSellPets(myGen)
	local now = os.clock()
	if now - Runtime.LastSellAt < 2.5 then
		return
	end
	if Runtime.MaxEquipped <= 0 or typeof(Runtime.PetsSnapshot) ~= "table" or #Runtime.PetsSnapshot == 0 then
		return
	end
	local petsMod = loadSharedModule("Pets")
	local eggs = loadSharedModule("Eggs")
	local ranked = {}
	local equippedCount = 0
	for _, pet in ipairs(Runtime.PetsSnapshot) do
		if typeof(pet) == "table" then
			table.insert(ranked, pet)
			if pet.Equipped == true then
				equippedCount = equippedCount + 1
			end
		end
	end
	if #ranked == 0 then
		return
	end
	safeSortPets(ranked, petsMod)
	local eggsCap = 0
	if eggs ~= nil and typeof(eggs.maxEquipped) == "function" then
		local okCap, cVal = pcall(eggs.maxEquipped, LocalPlayer)
		if okCap and isFiniteNumber(cVal) then
			eggsCap = math.floor(cVal)
		end
	end
	local cap = math.max(tonumber(Runtime.MaxEquipped) or 0, eggsCap, equippedCount, 8)
	if #ranked <= cap then
		return
	end
	local protectedIds = {}
	local topNeedsEquip = equippedCount < math.min(cap, #ranked)
	for i = 1, math.min(cap, #ranked) do
		local p = ranked[i]
		if p.Id ~= nil then
			protectedIds[p.Id] = true
		end
		if p.Equipped ~= true then
			topNeedsEquip = true
		end
	end
	if topNeedsEquip then
		Runtime.LastSellAt = now
		fireEquipBest()
		return
	end
	local toSell = {}
	for i = cap + 1, #ranked do
		local p = ranked[i]
		if p.Id ~= nil and not protectedIds[p.Id] and p.Equipped ~= true and not isPetProtectedLimited(eggs, p) and p.Locked ~= true and p.Favorite ~= true then
			table.insert(toSell, p.Id)
		end
	end
	if #toSell == 0 then
		return
	end
	Runtime.LastSellAt = now
	local maxBatch = math.min(#toSell, 25)
	for i = 1, maxBatch do
		if Runtime.Unloaded or myGen ~= Runtime.ExtraGen or not State.AutoSellPets then
			return
		end
		fireRemoteSafe("EggAction", "Sell", toSell[i])
		task.wait(0.06)
	end
end

local function runExtraStep(name, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		logRemoteError("Extras." .. tostring(name), err)
	end
end

local function startExtrasLoop()
	Runtime.ExtraGen = Runtime.ExtraGen + 1
	local myGen = Runtime.ExtraGen
	cancelThread(Runtime.ExtraTask)
	Runtime.ExtraTask = nil
	if Runtime.Unloaded then
		return
	end
	if not (State.AutoOfflineClaim or State.AutoDeskUpgrade or State.AutoPenUpgrade or State.AutoFreeChest or State.AutoKeyboard or State.AutoSellPets) then
		return
	end
	Runtime.ExtraTask = task.spawn(function()
		runExtraStep("bindExtraListeners", bindExtraListeners)
		if State.AutoOfflineClaim then
			runExtraStep("tryAskOfflineEarnings", tryAskOfflineEarnings)
		end
		if State.AutoFreeChest then
			runExtraStep("tryClaimFreeChest", tryClaimFreeChest)
		end
		if State.AutoSellPets then
			runExtraStep("requestPetSync", requestPetSync)
		end
		while not Runtime.Unloaded and myGen == Runtime.ExtraGen do
			if State.AutoPenUpgrade then
				runExtraStep("tryUpgradePen", tryUpgradePen)
			end
			if State.AutoDeskUpgrade then
				runExtraStep("tryUpgradeDesk", tryUpgradeDesk)
			end
			if State.AutoKeyboard then
				runExtraStep("tryUpgradeKeyboard", tryUpgradeKeyboard)
			end
			if State.AutoSellPets then
				runExtraStep("trySmartSellPets", trySmartSellPets, myGen)
			end
			if State.AutoFreeChest and LocalPlayer:GetAttribute("FreeChestClaimed") ~= true then
				runExtraStep("tryClaimFreeChest", tryClaimFreeChest)
			end
			task.wait(2.5)
		end
		if myGen == Runtime.ExtraGen then
			Runtime.ExtraTask = nil
		end
	end)
end

local function stopAntiAfk()
	if Runtime.AntiAfkConn ~= nil then
		local ok, err = pcall(function()
			Runtime.AntiAfkConn:Disconnect()
		end)
		if not ok then
			warn("HuntHub AntiAfk disconnect failed: " .. tostring(err))
		end
		Runtime.AntiAfkConn = nil
	end
end

local function setAntiAfk(enabled)
	stopAntiAfk()
	if Runtime.Unloaded then
		return
	end
	State.AntiAfk = enabled == true
	if not State.AntiAfk then
		return
	end
	local virtualUser = Runtime.VirtualUser
	if virtualUser == nil then
		local vuOk, svc = pcall(function()
			return game:GetService("VirtualUser")
		end)
		if vuOk and svc ~= nil then
			Runtime.VirtualUser = svc
			virtualUser = svc
		end
	end
	if virtualUser == nil then
		State.AntiAfk = false
		setElementMuted(Runtime.Elements.AntiAfk, false)
		notifyUser("Anti-AFK", "VirtualUser unavailable", 4)
		return
	end
	Runtime.AntiAfkConn = LocalPlayer.Idled:Connect(function()
		if Runtime.Unloaded or not State.AntiAfk then
			return
		end
		local ok, err = pcall(function()
			virtualUser:CaptureController()
			virtualUser:ClickButton2(Vector2.new(0, 0))
		end)
		if not ok then
			logRemoteError("AntiAfk", err)
		end
	end)
end

local function clearSavedConfigFile()
	if typeof(isfile) == "function" and typeof(delfile) == "function" then
		local checkOk, exists = pcall(isfile, CONFIG_PATH)
		if checkOk and exists then
			local delOk, delErr = pcall(delfile, CONFIG_PATH)
			if delOk then
				return "cleared"
			end
			warn("HuntHub config delete failed: " .. tostring(delErr))
		end
	end
	if Runtime.Rayfield ~= nil and typeof(Runtime.Rayfield.SaveConfiguration) == "function" then
		local saveOk, saveErr = withExecIdentity(function()
			Runtime.Rayfield:SaveConfiguration()
		end)
		if saveOk then
			return "saved"
		end
		warn("HuntHub config save failed: " .. tostring(saveErr))
	end
	return "memory"
end

local function resetAllDefaults()
	local prevLucky = State.LuckySwitch
	Runtime.ResetGen = Runtime.ResetGen + 1
	cancelThread(Runtime.ResetTask)
	Runtime.ResetTask = nil
	Runtime.ModeGen = Runtime.ModeGen + 1
	Runtime.LuckyGen = Runtime.LuckyGen + 1
	cancelThread(Runtime.LuckyTask)
	Runtime.LuckyTask = nil
	Runtime.ResetArmedUntil = 0
	Runtime.Resetting = true
	for key, val in pairs(Defaults) do
		if key == "SelectedMutations" then
			State.SelectedMutations = {}
		else
			State[key] = val
		end
	end
	Runtime.CycleTrainActive = false
	Runtime.CycleHuntActive = false
	Runtime.EventHuntActive = false
	Runtime.ActiveEventName = ""
	Runtime.PrevScopeAreaBeforeEvent = ""
	Runtime.PrevScopeAreaBeforeIndex = ""
	Runtime.LastEventCheckAt = 0
	Runtime.LastMutationText = ""
	Runtime.IndexActive = false
	Runtime.IndexAreaIdx = 0
	Runtime.IndexAreaName = ""
	Runtime.IndexAreaLeft = 0
	Runtime.IndexCompleteNotified = false
	table.clear(Runtime.IndexUnindexed)
	table.clear(Runtime.IndexMissingTiers)
	Runtime.IndexMissingPreview = ""
	Runtime.Status.Cycle = ""
	Runtime.Status.Train = ""
	Runtime.Status.Hunt = ""
	Runtime.Status.Type = ""
	table.clear(Runtime.PendingIds)
	table.clear(Runtime.SkipIds)
	table.clear(Runtime.TypeSkipWords)
	Runtime.TypeAcceptedLabels = setmetatable({}, { __mode = "k" })
	Runtime.TypeStuckSince = 0
	Runtime.TypePreferCaptureFocus = false
	Runtime.TypeSessionLockedGui = nil
	Runtime.TypeSessionLockedAt = 0
	Runtime.LastScopeApplyPts = 0
	Runtime.LastScopeInfoText = ""
	Runtime.LastTelemetryText = ""
	Runtime.LastBestCatchText = ""
	Runtime.AdaptiveShotMargin = 0.015
	Runtime.CleanCatchStreak = 0
	Runtime.NextShotAt = 0
	Runtime.InputOwner = "none"
	clearInFlight()
	Runtime.LastInputAt = 0
	Runtime.LastSubmittedWord = ""
	Runtime.LastSubmittedAt = 0
	Runtime.RefusalStreak = 0
	Runtime.InputPauseUntil = 0
	local el = Runtime.Elements
	safeSetElement(el.AutoCycle, Defaults.AutoCycle)
	safeSetElement(el.TrainSecs, tostring(Defaults.TrainSecs))
	safeSetElement(el.HuntSecs, tostring(Defaults.HuntSecs))
	safeSetElement(el.AutoTrain, Defaults.AutoTrain)
	safeSetElement(el.AutoHunt, Defaults.AutoHunt)
	safeSetElement(el.AutoHuntEvent, Defaults.AutoHuntEvent)
	safeSetElement(el.MinRarity, { Defaults.MinRarity })
	safeSetElement(el.MinSize, { Defaults.MinSize })
	safeSetElement(el.SelectedMutations, {})
	safeSetElement(el.TargetPriority, { Defaults.TargetPriority })
	setMutationSelectedLabel()
	safeSetElement(el.AutoCompleteIndex, Defaults.AutoCompleteIndex)
	safeSetElement(el.AutoEquipBest, Defaults.AutoEquipBest)
	safeSetElement(el.AutoSellPets, Defaults.AutoSellPets)
	safeSetElement(el.AutoKeyboard, Defaults.AutoKeyboard)
	safeSetElement(el.AutoPenUpgrade, Defaults.AutoPenUpgrade)
	safeSetElement(el.AutoDeskUpgrade, Defaults.AutoDeskUpgrade)
	safeSetElement(el.AutoOfflineClaim, Defaults.AutoOfflineClaim)
	safeSetElement(el.AutoFreeChest, Defaults.AutoFreeChest)
	safeSetElement(el.LuckySwitch, Defaults.LuckySwitch)
	safeSetElement(el.RareCatchNotify, Defaults.RareCatchNotify)
	safeSetElement(el.ScopeArea, { Defaults.ScopeArea })
	safeSetElement(el.UiTheme, { Defaults.UiTheme })
	safeSetElement(el.AntiAfk, Defaults.AntiAfk)
	if Runtime.Window ~= nil and typeof(Runtime.Window.ModifyTheme) == "function" then
		withExecIdentity(function()
			pcall(Runtime.Window.ModifyTheme, Defaults.UiTheme)
		end)
	end
	Runtime.Resetting = false
	Runtime.UiMuteDepth = 0
	if prevLucky ~= Defaults.LuckySwitch then
		syncLuckySwitchRemote(Defaults.LuckySwitch)
	end
	applyScopeArea(Defaults.ScopeArea, false)
	setAntiAfk(Defaults.AntiAfk)
	startAutoIndexLoop()
	reconcileActiveMode()
	startEquipBestLoop()
	startExtrasLoop()
	syncEventHuntState()
	local diskResult = clearSavedConfigFile()
	local msg = "Reset to defaults"
	if diskResult == "cleared" then
		msg = "Reset (config cleared)"
	elseif diskResult == "saved" then
		msg = "Reset (overwritten)"
	end
	setResetStatus(msg)
	notifyUser("Config Reset", msg, 4)
end

local function handleResetButton()
	local now = os.clock()
	if now <= Runtime.ResetArmedUntil then
		resetAllDefaults()
		return
	end
	Runtime.ResetGen = Runtime.ResetGen + 1
	local myResetGen = Runtime.ResetGen
	cancelThread(Runtime.ResetTask)
	Runtime.ResetTask = nil
	Runtime.ResetArmedUntil = now + 5
	notifyUser("Confirm Reset", "Tap Reset Config again within 5s.", 5)
	Runtime.ResetTask = task.spawn(function()
		while not Runtime.Unloaded and myResetGen == Runtime.ResetGen do
			local left = Runtime.ResetArmedUntil - os.clock()
			if left <= 0 then
				Runtime.ResetArmedUntil = 0
				setResetStatus("Ready")
				break
			end
			setResetStatus(string.format("Tap again in %ds", math.ceil(left)))
			task.wait(math.min(0.25, left))
		end
		if myResetGen == Runtime.ResetGen then
			Runtime.ResetTask = nil
		end
	end)
end

local function cleanup()
	if Runtime.Unloaded then
		return
	end
	Runtime.Unloaded = true
	Runtime.ReloadInProgress = false
	for co, wakeClean in pairs(Runtime.WakeCleanups) do
		Runtime.WakeCleanups[co] = nil
		if typeof(wakeClean) == "function" then
			pcall(wakeClean)
		end
	end
	table.clear(Runtime.WakeCleanups)
	if Runtime.HuntWakeSignal ~= nil then
		pcall(function()
			Runtime.HuntWakeSignal:Fire()
			Runtime.HuntWakeSignal:Destroy()
		end)
		Runtime.HuntWakeSignal = nil
	end
	if Runtime.TypeWakeSignal ~= nil then
		pcall(function()
			Runtime.TypeWakeSignal:Fire()
			Runtime.TypeWakeSignal:Destroy()
		end)
		Runtime.TypeWakeSignal = nil
	end
	Runtime.CycleGen = Runtime.CycleGen + 1
	Runtime.TrainGen = Runtime.TrainGen + 1
	Runtime.HuntGen = Runtime.HuntGen + 1
	Runtime.TypeGen = Runtime.TypeGen + 1
	Runtime.PetGen = Runtime.PetGen + 1
	Runtime.ExtraGen = Runtime.ExtraGen + 1
	Runtime.ResetGen = Runtime.ResetGen + 1
	Runtime.StatusGen = Runtime.StatusGen + 1
	Runtime.ModeGen = Runtime.ModeGen + 1
	Runtime.LuckyGen = Runtime.LuckyGen + 1
	Runtime.ResetArmedUntil = 0
	Runtime.Resetting = false
	Runtime.UiMuteDepth = 0
	Runtime.CycleTrainActive = false
	Runtime.CycleHuntActive = false
	Runtime.EventHuntActive = false
	Runtime.ActiveEventName = ""
	Runtime.PrevScopeAreaBeforeEvent = ""
	Runtime.PrevScopeAreaBeforeIndex = ""
	Runtime.LastEventCheckAt = 0
	Runtime.LastQuestStatus = ""
	Runtime.LastSellAt = 0
	Runtime.LastKeyboardUpgradeAt = 0
	Runtime.LastScopeStage = 0
	Runtime.LastScopeApplyPts = 0
	Runtime.LastScopeInfoText = ""
	Runtime.LastTelemetryText = ""
	Runtime.LastBestCatchText = ""
	Runtime.LastServerSyncText = ""
	Runtime.LastMutationText = ""
	Runtime.LastIndexStatus = ""
	Runtime.EventCheckRunning = false
	Runtime.AfkZoneCache = nil
	Runtime.CreaturesStageCache = nil
	Runtime.CreaturesStageNames = nil
	Runtime.HerdViewCache = nil
	if Runtime.HerdViewConn ~= nil then
		pcall(function()
			Runtime.HerdViewConn:Disconnect()
		end)
		Runtime.HerdViewConn = nil
	end
	Runtime.LensWatchInst = nil
	for _, lConn in ipairs(Runtime.LensWatchConns) do
		pcall(function()
			lConn:Disconnect()
		end)
	end
	table.clear(Runtime.LensWatchConns)
	table.clear(Runtime.AnimalMetaCache)
	table.clear(Runtime.StageZBoundsCache)
	Runtime.TierLookupMap = nil
	Runtime.VirtualUser = nil
	Runtime.VirtualInputManager = nil
	table.clear(WallExcludeBuf)
	WallRayParams.FilterDescendantsInstances = {}
	Runtime.IndexGen = Runtime.IndexGen + 1
	Runtime.IndexActive = false
	Runtime.IndexAreaIdx = 0
	Runtime.IndexAreaName = ""
	Runtime.IndexAreaLeft = 0
	Runtime.IndexCompleteNotified = false
	table.clear(Runtime.IndexUnindexed)
	table.clear(Runtime.IndexMissingTiers)
	Runtime.IndexMissingPreview = ""
	Runtime.TypeStuckSince = 0
	Runtime.TypePreferCaptureFocus = false
	Runtime.TypeSessionLockedGui = nil
	Runtime.TypeSessionLockedAt = 0
	Runtime.InputOwner = "none"
	clearInFlight()
	Runtime.LastInputAt = 0
	Runtime.LastSubmittedWord = ""
	Runtime.LastSubmittedAt = 0
	Runtime.RefusalStreak = 0
	Runtime.InputPauseUntil = 0
	stopWalkNow()
	cancelThread(Runtime.CycleTask)
	cancelThread(Runtime.TrainTask)
	cancelThread(Runtime.HuntTask)
	cancelThread(Runtime.TypeTask)
	cancelThread(Runtime.PetTask)
	cancelThread(Runtime.ExtraTask)
	cancelThread(Runtime.StatusTask)
	cancelThread(Runtime.IndexTask)
	cancelThread(Runtime.ResetTask)
	cancelThread(Runtime.LuckyTask)
	Runtime.CycleTask = nil
	Runtime.TrainTask = nil
	Runtime.HuntTask = nil
	Runtime.TypeTask = nil
	Runtime.PetTask = nil
	Runtime.ExtraTask = nil
	Runtime.StatusTask = nil
	Runtime.IndexTask = nil
	Runtime.ResetTask = nil
	Runtime.LuckyTask = nil
	Runtime.HuntListenersBound = false
	Runtime.PetListenersBound = false
	Runtime.ExtraListenersBound = false
	table.clear(Runtime.PendingIds)
	table.clear(Runtime.SkipIds)
	table.clear(Runtime.TypeSkipWords)
	Runtime.TypeAcceptedLabels = setmetatable({}, { __mode = "k" })
	table.clear(Runtime.PetsSnapshot)
	table.clear(Runtime.ScopeAreaMap)
	table.clear(Runtime.ScopeAreaOptions)
	Runtime.ClickedTaps = setmetatable({}, { __mode = "k" })
	table.clear(Runtime.Remotes)
	table.clear(Runtime.RemoteFailAt)
	table.clear(Runtime.RemoteMissingUntil)
	table.clear(Runtime.SharedCache)
	table.clear(Runtime.SharedFailAt)
	table.clear(Runtime.ClientCache)
	table.clear(Runtime.ClientFailAt)
	table.clear(Runtime.Elements)
	stopAntiAfk()
	for _, conn in ipairs(Runtime.Connections) do
		local ok, err = pcall(function()
			conn:Disconnect()
		end)
		if not ok then
			warn("HuntHub disconnect failed: " .. tostring(err))
		end
	end
	table.clear(Runtime.Connections)
	if Runtime.Rayfield ~= nil and typeof(Runtime.Rayfield.Destroy) == "function" then
		local ok, err = withExecIdentity(function()
			Runtime.Rayfield:Destroy()
		end)
		if not ok then
			warn("HuntHub Rayfield destroy failed: " .. tostring(err))
		end
	end
	Runtime.Window = nil
	Runtime.Rayfield = nil
	if Env and Env.HuntHubCleanup == cleanup then
		Env.HuntHubCleanup = nil
	end
end

if Env then
	Env.HuntHubCleanup = cleanup
end

(function()
local loadOk, Rayfield = pcall(function()
	local source = game:HttpGet("https://sirius.menu/rayfield")
	local fn, compileErr = loadstring(source)
	if typeof(fn) ~= "function" then
		error("Rayfield compile failed: " .. tostring(compileErr))
	end
	return fn()
end)

if not loadOk or typeof(Rayfield) ~= "table" then
	cleanup()
	error("HuntHub failed to load Rayfield: " .. tostring(Rayfield))
end

Runtime.Rayfield = Rayfield

local Window = Rayfield:CreateWindow({
	Name = "Hunt Hub v" .. SCRIPT_VERSION,
	Icon = 0,
	LoadingTitle = "Hunt Hub v" .. SCRIPT_VERSION,
	LoadingSubtitle = "Turbo Engine • Live Server Sync",
	ShowText = "Hunt Hub",
	Theme = State.UiTheme,
	DisableRayfieldPrompts = false,
	DisableBuildWarnings = true,
	ConfigurationSaving = {
		Enabled = true,
		FolderName = CONFIG_FOLDER,
		FileName = CONFIG_FILE,
	},
	KeySystem = false,
})
Runtime.Window = Window

local HuntTab = Window:CreateTab("Hunt", 0)
local IndexTab = Window:CreateTab("Index", 0)
local PetsTab = Window:CreateTab("Pets", 0)
local UpgradesTab = Window:CreateTab("Upgrades", 0)
local ExtrasTab = Window:CreateTab("Extras", 0)
local SettingsTab = Window:CreateTab("Settings", 0)

local ScopeAreaChoices = getStaticScopeAreaList()
restoreExecIdentity()

HuntTab:CreateSection("Live Dashboard")
Runtime.Elements.StatusLabel = HuntTab:CreateLabel("Status: Idle")
Runtime.Elements.TelemetryLabel = HuntTab:CreateLabel("Caught: 0 (0.0/m) | Typed: 0 | Uptime: 00m 00s")
Runtime.Elements.BestCatchLabel = HuntTab:CreateLabel("Best Catch: None yet")

HuntTab:CreateSection("Automation")
Runtime.Elements.AutoCycle = HuntTab:CreateToggle({
	Name = "Auto Cycle (Train + Hunt)",
	CurrentValue = State.AutoCycle,
	Flag = "AutoCycle",
	Callback = safeCallback("AutoCycle", function(value)
		if isUiMuted() then
			return
		end
		State.AutoCycle = value == true
		if State.AutoCycle then
			if State.AutoTrain then
				State.AutoTrain = false
				setElementMuted(Runtime.Elements.AutoTrain, false)
			end
			if State.AutoHunt then
				State.AutoHunt = false
				setElementMuted(Runtime.Elements.AutoHunt, false)
			end
		end
		Runtime.ModeGen = Runtime.ModeGen + 1
		local myModeGen = Runtime.ModeGen
		task.spawn(function()
			if Runtime.Unloaded or myModeGen ~= Runtime.ModeGen then
				return
			end
			reconcileActiveMode()
		end)
	end),
})

Runtime.Elements.AutoTrain = HuntTab:CreateToggle({
	Name = "Auto Train",
	CurrentValue = State.AutoTrain,
	Flag = "AutoTrain",
	Callback = safeCallback("AutoTrain", function(value)
		if isUiMuted() then
			return
		end
		State.AutoTrain = value == true
		if State.AutoTrain then
			if State.AutoCycle then
				State.AutoCycle = false
				setElementMuted(Runtime.Elements.AutoCycle, false)
			end
			if State.AutoHunt then
				State.AutoHunt = false
				setElementMuted(Runtime.Elements.AutoHunt, false)
			end
		end
		Runtime.ModeGen = Runtime.ModeGen + 1
		local myModeGen = Runtime.ModeGen
		task.spawn(function()
			if Runtime.Unloaded or myModeGen ~= Runtime.ModeGen then
				return
			end
			reconcileActiveMode()
		end)
	end),
})

Runtime.Elements.AutoHunt = HuntTab:CreateToggle({
	Name = "Auto Hunt",
	CurrentValue = State.AutoHunt,
	Flag = "AutoHunt",
	Callback = safeCallback("AutoHunt", function(value)
		if isUiMuted() then
			return
		end
		State.AutoHunt = value == true
		if State.AutoHunt then
			if State.AutoCycle then
				State.AutoCycle = false
				setElementMuted(Runtime.Elements.AutoCycle, false)
			end
			if State.AutoTrain then
				State.AutoTrain = false
				setElementMuted(Runtime.Elements.AutoTrain, false)
			end
		end
		Runtime.ModeGen = Runtime.ModeGen + 1
		local myModeGen = Runtime.ModeGen
		task.spawn(function()
			if Runtime.Unloaded or myModeGen ~= Runtime.ModeGen then
				return
			end
			reconcileActiveMode()
		end)
	end),
})

Runtime.Elements.AutoHuntEvent = HuntTab:CreateToggle({
	Name = "Auto Hunt Event (Stop Train)",
	CurrentValue = State.AutoHuntEvent,
	Flag = "AutoHuntEvent",
	Callback = safeCallback("AutoHuntEvent", function(value)
		if isUiMuted() then
			return
		end
		State.AutoHuntEvent = value == true
		Runtime.LastEventCheckAt = 0
		task.spawn(syncEventHuntState)
	end),
})

HuntTab:CreateSection("Cycle Timers")
Runtime.Elements.TrainSecs = HuntTab:CreateInput({
	Name = "Train Duration (sec)",
	CurrentValue = tostring(State.TrainSecs),
	PlaceholderText = "60 (or 2m)",
	RemoveTextAfterFocusLost = false,
	Flag = "TrainSecs",
	Callback = safeCallback("TrainSecs", function(text)
		if isUiMuted() then
			return
		end
		local parsed, ok = parseDurationSeconds(text, State.TrainSecs)
		if ok then
			State.TrainSecs = parsed
		else
			notifyUser("Train Duration", "Invalid value; kept " .. tostring(State.TrainSecs) .. "s", 3)
		end
	end),
})

Runtime.Elements.HuntSecs = HuntTab:CreateInput({
	Name = "Hunt Duration (sec)",
	CurrentValue = tostring(State.HuntSecs),
	PlaceholderText = "60 (or 2m)",
	RemoveTextAfterFocusLost = false,
	Flag = "HuntSecs",
	Callback = safeCallback("HuntSecs", function(text)
		if isUiMuted() then
			return
		end
		local parsed, ok = parseDurationSeconds(text, State.HuntSecs)
		if ok then
			State.HuntSecs = parsed
		else
			notifyUser("Hunt Duration", "Invalid value; kept " .. tostring(State.HuntSecs) .. "s", 3)
		end
	end),
})

HuntTab:CreateSection("Target Filters")
Runtime.Elements.MinRarity = HuntTab:CreateDropdown({
	Name = "Min Rarity",
	Options = MinRarityChoices,
	CurrentOption = { State.MinRarity },
	MultipleOptions = false,
	Flag = "MinRarity",
	Callback = safeCallback("MinRarity", function(option)
		if isUiMuted() then
			return
		end
		State.MinRarity = validateChoice(option, MinRarityChoices, Defaults.MinRarity)
	end),
})

Runtime.Elements.MinSize = HuntTab:CreateDropdown({
	Name = "Min Size",
	Options = MinSizeChoices,
	CurrentOption = { State.MinSize },
	MultipleOptions = false,
	Flag = "MinSize",
	Callback = safeCallback("MinSize", function(option)
		if isUiMuted() then
			return
		end
		State.MinSize = validateChoice(option, MinSizeChoices, Defaults.MinSize)
	end),
})

Runtime.Elements.SelectedMutations = HuntTab:CreateDropdown({
	Name = "Mutations (Multi)",
	Options = MutationChoices,
	CurrentOption = {},
	MultipleOptions = true,
	Flag = "SelectedMutations",
	Callback = safeCallback("SelectedMutations", function(option)
		if isUiMuted() then
			return
		end
		State.SelectedMutations = validateMultiChoice(option, MutationChoices)
		setMutationSelectedLabel()
	end),
})
Runtime.Elements.MutationsLabel = HuntTab:CreateLabel("Active Mutations: All")

Runtime.Elements.TargetPriority = HuntTab:CreateDropdown({
	Name = "Target Priority",
	Options = TargetPriorityChoices,
	CurrentOption = { State.TargetPriority },
	MultipleOptions = false,
	Flag = "TargetPriority",
	Callback = safeCallback("TargetPriority", function(option)
		if isUiMuted() then
			return
		end
		State.TargetPriority = validateChoice(option, TargetPriorityChoices, Defaults.TargetPriority)
	end),
})

IndexTab:CreateSection("Index Progress")
Runtime.Elements.IndexStatusLabel = IndexTab:CreateLabel("Index: Syncing...")

IndexTab:CreateSection("Automation")
Runtime.Elements.AutoCompleteIndex = IndexTab:CreateToggle({
	Name = "Auto Complete Index",
	CurrentValue = State.AutoCompleteIndex,
	Flag = "AutoCompleteIndex",
	Callback = safeCallback("AutoCompleteIndex", function(value)
		if isUiMuted() then
			return
		end
		State.AutoCompleteIndex = value == true
		task.spawn(startAutoIndexLoop)
	end),
})

PetsTab:CreateSection("Pet Status")
Runtime.Elements.PetStatusLabel = PetsTab:CreateLabel("Pets: Syncing...")

PetsTab:CreateSection("Automation")
Runtime.Elements.AutoEquipBest = PetsTab:CreateToggle({
	Name = "Auto Equip Best",
	CurrentValue = State.AutoEquipBest,
	Flag = "AutoEquipBest",
	Callback = safeCallback("AutoEquipBest", function(value)
		if isUiMuted() then
			return
		end
		State.AutoEquipBest = value == true
		task.spawn(startEquipBestLoop)
	end),
})

Runtime.Elements.AutoSellPets = PetsTab:CreateToggle({
	Name = "Auto Sell (Keep Top/Equipped)",
	CurrentValue = State.AutoSellPets,
	Flag = "AutoSellPets",
	Callback = safeCallback("AutoSellPets", function(value)
		if isUiMuted() then
			return
		end
		State.AutoSellPets = value == true
		task.spawn(startExtrasLoop)
	end),
})

PetsTab:CreateSection("Scope Area")
Runtime.Elements.ScopeArea = PetsTab:CreateDropdown({
	Name = "Target Area",
	Options = ScopeAreaChoices,
	CurrentOption = { State.ScopeArea },
	MultipleOptions = false,
	Flag = "ScopeArea",
	Callback = safeCallback("ScopeArea", function(option)
		if isUiMuted() then
			return
		end
		local prevScope = State.ScopeArea
		local selected = validateChoice(option, Runtime.ScopeAreaOptions, Defaults.ScopeArea)
		State.ScopeArea = selected
		if Runtime.EventHuntActive then
			Runtime.PrevScopeAreaBeforeEvent = ""
		end
		if Runtime.IndexActive then
			Runtime.PrevScopeAreaBeforeIndex = ""
		end
		task.spawn(function()
			local applied = applyScopeArea(selected, false)
			if not applied and not Runtime.Unloaded and State.ScopeArea == selected then
				State.ScopeArea = prevScope
				setScopeAreaDropdownUi(prevScope)
				updateScopeInfoLabel()
			end
		end)
	end),
})
Runtime.Elements.ScopeInfoLabel = PetsTab:CreateLabel("Scope: Max (Auto)")

UpgradesTab:CreateSection("Auto Upgrades")
Runtime.Elements.AutoKeyboard = UpgradesTab:CreateToggle({
	Name = "Auto Buy/Equip Best Keyboard",
	CurrentValue = State.AutoKeyboard,
	Flag = "AutoKeyboard",
	Callback = safeCallback("AutoKeyboard", function(value)
		if isUiMuted() then
			return
		end
		State.AutoKeyboard = value == true
		task.spawn(startExtrasLoop)
	end),
})

Runtime.Elements.AutoPenUpgrade = UpgradesTab:CreateToggle({
	Name = "Auto Upgrade Pen Equip",
	CurrentValue = State.AutoPenUpgrade,
	Flag = "AutoPenUpgrade",
	Callback = safeCallback("AutoPenUpgrade", function(value)
		if isUiMuted() then
			return
		end
		State.AutoPenUpgrade = value == true
		task.spawn(startExtrasLoop)
	end),
})

Runtime.Elements.AutoDeskUpgrade = UpgradesTab:CreateToggle({
	Name = "Auto Upgrade Station",
	CurrentValue = State.AutoDeskUpgrade,
	Flag = "AutoDeskUpgrade",
	Callback = safeCallback("AutoDeskUpgrade", function(value)
		if isUiMuted() then
			return
		end
		State.AutoDeskUpgrade = value == true
		task.spawn(startExtrasLoop)
	end),
})

ExtrasTab:CreateSection("Daily Quests")
Runtime.Elements.QuestStatusLabel = ExtrasTab:CreateLabel("Quests: Syncing...")

ExtrasTab:CreateSection("QoL Automation")
Runtime.Elements.AutoOfflineClaim = ExtrasTab:CreateToggle({
	Name = "Auto Claim Offline Earnings",
	CurrentValue = State.AutoOfflineClaim,
	Flag = "AutoOfflineClaim",
	Callback = safeCallback("AutoOfflineClaim", function(value)
		if isUiMuted() then
			return
		end
		State.AutoOfflineClaim = value == true
		task.spawn(startExtrasLoop)
	end),
})

Runtime.Elements.AutoFreeChest = ExtrasTab:CreateToggle({
	Name = "Auto Claim Free Chest",
	CurrentValue = State.AutoFreeChest,
	Flag = "AutoFreeChest",
	Callback = safeCallback("AutoFreeChest", function(value)
		if isUiMuted() then
			return
		end
		State.AutoFreeChest = value == true
		task.spawn(startExtrasLoop)
	end),
})

Runtime.Elements.LuckySwitch = ExtrasTab:CreateToggle({
	Name = "Lucky Type Switch",
	CurrentValue = State.LuckySwitch,
	Flag = "LuckySwitch",
	Callback = safeCallback("LuckySwitch", function(value)
		if isUiMuted() then
			return
		end
		State.LuckySwitch = value == true
		task.spawn(function()
			syncLuckySwitchRemote(State.LuckySwitch)
		end)
	end),
})

Runtime.Elements.RareCatchNotify = ExtrasTab:CreateToggle({
	Name = "Rare & Best Catch Alerts",
	CurrentValue = State.RareCatchNotify,
	Flag = "RareCatchNotify",
	Callback = safeCallback("RareCatchNotify", function(value)
		if isUiMuted() then
			return
		end
		State.RareCatchNotify = value == true
	end),
})

SettingsTab:CreateSection("Appearance")
Runtime.Elements.UiTheme = SettingsTab:CreateDropdown({
	Name = "UI Theme",
	Options = ThemeChoices,
	CurrentOption = { State.UiTheme },
	MultipleOptions = false,
	Flag = "UiTheme",
	Callback = safeCallback("UiTheme", function(option)
		if isUiMuted() then
			return
		end
		local chosen = validateChoice(option, ThemeChoices, Defaults.UiTheme)
		State.UiTheme = chosen
		if Runtime.Window ~= nil and typeof(Runtime.Window.ModifyTheme) == "function" then
			withExecIdentity(function()
				pcall(Runtime.Window.ModifyTheme, chosen)
			end)
		end
	end),
})

SettingsTab:CreateSection("Server Sync & Updates")
Runtime.Elements.ServerSyncLabel = SettingsTab:CreateLabel("Server Sync: Syncing...")
SettingsTab:CreateButton({
	Name = "Resync Live Game Data",
	Callback = safeCallback("ResyncGameData", function()
		task.spawn(syncLiveGameData, true)
	end),
})
SettingsTab:CreateButton({
	Name = "Hot-Reload Latest Script (GitHub)",
	Callback = safeCallback("HotReloadScript", function()
		hotReloadScript()
	end),
})

SettingsTab:CreateSection("Protection")
Runtime.Elements.AntiAfk = SettingsTab:CreateToggle({
	Name = "Anti-AFK",
	CurrentValue = State.AntiAfk,
	Flag = "AntiAfk",
	Callback = safeCallback("AntiAfk", function(value)
		if isUiMuted() then
			return
		end
		setAntiAfk(value == true)
	end),
})

SettingsTab:CreateSection("Configuration")
Runtime.Elements.ResetStatusLabel = SettingsTab:CreateLabel("Config: Ready")
SettingsTab:CreateButton({
	Name = "Reset Config (Tap Twice)",
	Callback = safeCallback("ResetConfig", function()
		handleResetButton()
	end),
})

SettingsTab:CreateSection("Session")
SettingsTab:CreateButton({
	Name = "Unload UI",
	Callback = safeCallback("UnloadUI", function()
		cleanup()
	end),
})

local connOk1, quietConn = pcall(function()
	return LocalPlayer:GetAttributeChangedSignal("CutsceneQuiet"):Connect(function()
		if not Runtime.Unloaded then
			task.spawn(trySkipCutscene)
		end
	end)
end)
if connOk1 and quietConn ~= nil then
	table.insert(Runtime.Connections, quietConn)
end

local connOk2, respawnConn = pcall(function()
	return LocalPlayer.CharacterAdded:Connect(function()
		if not Runtime.Unloaded then
			Runtime.MoveToken = Runtime.MoveToken + 1
			Runtime.Walking = false
			Runtime.TypeStuckSince = 0
			Runtime.SeatExitAt = 0
			Runtime.InputOwner = "none"
			Runtime.AfkZoneCache = nil
			table.clear(WallExcludeBuf)
			WallRayParams.FilterDescendantsInstances = {}
			clearInFlight()
			wakeHuntLoop()
			wakeTypeLoop()
		end
	end)
end)
if connOk2 and respawnConn ~= nil then
	table.insert(Runtime.Connections, respawnConn)
end

local okTypeAttr, typeAttrConn = pcall(function()
	return LocalPlayer:GetAttributeChangedSignal("TypingHunt"):Connect(function()
		if not Runtime.Unloaded then
			wakeTypeLoop()
			wakeHuntLoop()
		end
	end)
end)
if okTypeAttr and typeAttrConn ~= nil then
	table.insert(Runtime.Connections, typeAttrConn)
end

local okMoneyAttr, moneyAttrConn = pcall(function()
	return LocalPlayer:GetAttributeChangedSignal("Money"):Connect(function()
		if Runtime.Unloaded then
			return
		end
		if not (State.AutoPenUpgrade or State.AutoDeskUpgrade or State.AutoKeyboard) then
			return
		end
		local now = os.clock()
		if now - (Runtime.LastMoneyTriggerAt or 0) < 0.6 then
			return
		end
		Runtime.LastMoneyTriggerAt = now
		task.spawn(function()
			if State.AutoPenUpgrade then
				tryUpgradePen()
			end
			if State.AutoDeskUpgrade then
				tryUpgradeDesk()
			end
			if State.AutoKeyboard then
				tryUpgradeKeyboard()
			end
		end)
	end)
end)
if okMoneyAttr and moneyAttrConn ~= nil then
	table.insert(Runtime.Connections, moneyAttrConn)
end

for _, attrName in ipairs({ "WeatherOverride", "WeatherOverrideUntil", "WorldEventActive" }) do
	local okAttr, attrConn = pcall(function()
		return ReplicatedStorage:GetAttributeChangedSignal(attrName):Connect(function()
			if not Runtime.Unloaded and State.AutoHuntEvent then
				Runtime.LastEventCheckAt = 0
				task.spawn(syncEventHuntState)
			end
		end)
	end)
	if okAttr and attrConn ~= nil then
		table.insert(Runtime.Connections, attrConn)
	end
end

for _, attrName in ipairs({ "UnlockedAnimals", "ScopePoints" }) do
	local okIdx, idxConn = pcall(function()
		return LocalPlayer:GetAttributeChangedSignal(attrName):Connect(function()
			if not Runtime.Unloaded then
				if attrName == "ScopePoints" then
					wakeTypeLoop()
				end
				task.spawn(function()
					if attrName == "ScopePoints" then
						local scopeReach = loadSharedModule("ScopeReach")
						local pts = math.max(tonumber(LocalPlayer:GetAttribute("ScopePoints")) or 0, 0)
						local curStage = 0
						if scopeReach ~= nil and typeof(scopeReach.reached) == "function" then
							local okR, rVal = pcall(scopeReach.reached, pts)
							if okR and isFiniteNumber(rVal) then
								curStage = math.floor(rVal)
							end
						end
						if curStage > 0 and curStage ~= Runtime.LastScopeStage then
							Runtime.LastScopeStage = curStage
							refreshScopeAreaDropdown()
						else
							updateScopeInfoLabel()
						end
						local selIdx = parseScopeAreaIndex(State.ScopeArea)
						if selIdx == 0 and not isIndexHuntOverrideActive() then
							local curUse = tonumber(LocalPlayer:GetAttribute("ScopeUse"))
							if isFiniteNumber(curUse) and curUse < 0.999 then
								applyScopeArea("Max (Auto)", true)
							end
						elseif selIdx > 0 and (curStage == 0 or selIdx < curStage) and not isEventHuntOverrideActive() then
							if Runtime.LastScopeApplyPts <= 0 or math.abs(pts - Runtime.LastScopeApplyPts) >= math.max(1, Runtime.LastScopeApplyPts * 0.08) then
								applyScopeArea(State.ScopeArea, true)
							end
						end
					end
					local ok, err = pcall(refreshIndexPlan, State.AutoCompleteIndex)
					if not ok then
						setIndexStatus("Err: " .. string.sub(tostring(err), 1, 40))
					end
				end)
			end
		end)
	end)
	if okIdx and idxConn ~= nil then
		table.insert(Runtime.Connections, idxConn)
	end
end

local function watchStageForFog(st)
	if Runtime.Unloaded or st == nil then
		return
	end
	local okFog, fogConn = pcall(function()
		return st:GetAttributeChangedSignal("Fogged"):Connect(function()
			if not Runtime.Unloaded then
				task.spawn(refreshScopeAreaDropdown)
			end
		end)
	end)
	if okFog and fogConn ~= nil then
		table.insert(Runtime.Connections, fogConn)
	end
end

local function bindStagesWatcher(stagesFolder)
	if Runtime.Unloaded or stagesFolder == nil then
		return
	end
	for _, st in ipairs(stagesFolder:GetChildren()) do
		watchStageForFog(st)
	end
	local okAdd, addConn = pcall(function()
		return stagesFolder.ChildAdded:Connect(function(child)
			if not Runtime.Unloaded then
				watchStageForFog(child)
				task.spawn(syncLiveGameData, false)
			end
		end)
	end)
	if okAdd and addConn ~= nil then
		table.insert(Runtime.Connections, addConn)
	end
end

do
	local stagesFolder = workspace:FindFirstChild("Stages")
	if stagesFolder ~= nil then
		bindStagesWatcher(stagesFolder)
	else
		local okWs, wsConn = pcall(function()
			return workspace.ChildAdded:Connect(function(child)
				if not Runtime.Unloaded and child.Name == "Stages" then
					bindStagesWatcher(child)
					task.spawn(syncLiveGameData, false)
				end
			end)
		end)
		if okWs and wsConn ~= nil then
			table.insert(Runtime.Connections, wsConn)
		end
	end
	local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
	if sharedFolder ~= nil then
		local okSh, shConn = pcall(function()
			return sharedFolder.ChildAdded:Connect(function()
				if not Runtime.Unloaded then
					table.clear(Runtime.SharedFailAt)
					task.spawn(syncLiveGameData, false)
				end
			end)
		end)
		if okSh and shConn ~= nil then
			table.insert(Runtime.Connections, shConn)
		end
	end
end

local okQuest, questConn = pcall(function()
	return LocalPlayer:GetAttributeChangedSignal("DailyQuests"):Connect(function()
		if not Runtime.Unloaded and typeof(updateQuestStatusLabel) == "function" then
			task.spawn(function()
				pcall(updateQuestStatusLabel)
			end)
		end
	end)
end)
if okQuest and questConn ~= nil then
	table.insert(Runtime.Connections, questConn)
end

startStatusRenderer()
task.spawn(requestPetSync)
syncLiveGameData(false)
task.spawn(function()
	local ok, err = pcall(refreshIndexPlan, false)
	if not ok then
		setIndexStatus("Err: " .. string.sub(tostring(err), 1, 40))
	end
	if typeof(updateQuestStatusLabel) == "function" then
		pcall(updateQuestStatusLabel)
	end
end)

local cfgOk, cfgErr = withExecIdentity(function()
	Rayfield:LoadConfiguration()
end)
if not cfgOk then
	warn("HuntHub LoadConfiguration failed: " .. tostring(cfgErr))
end
if Runtime.Window ~= nil and typeof(Runtime.Window.ModifyTheme) == "function" and State.UiTheme ~= Defaults.UiTheme then
	withExecIdentity(function()
		pcall(Runtime.Window.ModifyTheme, State.UiTheme)
	end)
end
updateScopeInfoLabel()
updateTelemetryLabels()

if State.AutoHuntEvent and not Runtime.Unloaded then
	task.spawn(syncEventHuntState)
end
if State.AntiAfk and not Runtime.Unloaded then
	task.spawn(function()
		setAntiAfk(true)
	end)
end
end)()
