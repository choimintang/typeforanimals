local INSTANCE_KEY = "__TypeHuntCombined_Cleanup"
local RAYFIELD_URL = "https://sirius.menu/rayfield"

local function getService(name)
	local ok, svc = pcall(game.GetService, game, name)
	if ok and typeof(svc) == "Instance" then
		return svc
	end
	return nil
end

local Players = getService("Players")
local VirtualUser = getService("VirtualUser")
local LocalPlayer = Players and Players.LocalPlayer or nil

local function getEnvTable()
	if typeof(getgenv) ~= "function" then
		return nil
	end
	local ok, env = pcall(getgenv)
	if ok and typeof(env) == "table" then
		return env
	end
	return nil
end

local envTable = getEnvTable()
if envTable and typeof(envTable[INSTANCE_KEY]) == "function" then
	local okPrev, prevErr = pcall(envTable[INSTANCE_KEY])
	if not okPrev then
		warn("Previous cleanup failed: " .. tostring(prevErr))
	end
end

local function isFiniteNumber(value)
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function clampNumber(value, minValue, maxValue, fallback)
	if not isFiniteNumber(value) then
		return fallback
	end
	return math.clamp(value, minValue, maxValue)
end

local function normalizeSingleOption(value, fallback)
	if typeof(value) == "table" then
		local first = value[1]
		if typeof(first) == "string" and first ~= "" then
			return first
		end
	elseif typeof(value) == "string" and value ~= "" then
		return value
	end
	return fallback
end

local CONFIG_DEFAULTS = {
	autoHunt = false,
	autoType = false,
	autoScope = false,
	autoSecondChance = false,
	targetMode = "All",
	targetFilter = "",
	moveMode = "Walk",
	huntDelay = 0.35,
	autoSell = false,
	autoFreeChest = false,
	autoUpgrades = false,
	economyInterval = 5,
	autoFarmCollect = false,
	autoEquipBest = false,
	farmInterval = 5,
	autoHatch = false,
	eggSelect = "All",
	autoRollDice = false,
	eggInterval = 2,
	autoAfkStation = false,
	autoLuckyType = false,
	autoWorldEvent = false,
	autoQuests = false,
	autoMinigames = false,
	eventInterval = 2,
	antiAfk = true,
	seatGuard = true,
	autoResume = true,
	moveTimeout = 6,
	stuckWindow = 0.8,
	maxRetries = 3,
	statusRefresh = 0.35,
}

local FEATURE_SPECS = {
	{ key = "autoHunt", flag = "AutoHunt", label = "Auto Hunt" },
	{ key = "autoType", flag = "AutoType", label = "Auto Type" },
	{ key = "autoScope", flag = "AutoScope", label = "Auto Scope" },
	{ key = "autoSecondChance", flag = "AutoSecondChance", label = "Auto Second Chance" },
	{ key = "autoSell", flag = "AutoSell", label = "Auto Sell" },
	{ key = "autoFreeChest", flag = "AutoFreeChest", label = "Auto Free Chest" },
	{ key = "autoUpgrades", flag = "AutoUpgrades", label = "Auto Upgrades" },
	{ key = "autoFarmCollect", flag = "AutoFarmCollect", label = "Auto Farm Collect" },
	{ key = "autoEquipBest", flag = "AutoEquipBest", label = "Auto Equip Best" },
	{ key = "autoHatch", flag = "AutoHatch", label = "Auto Hatch Eggs" },
	{ key = "autoRollDice", flag = "AutoRollDice", label = "Auto Roll Dice" },
	{ key = "autoAfkStation", flag = "AutoAfkStation", label = "Auto AFK Station" },
	{ key = "autoLuckyType", flag = "AutoLuckyType", label = "Auto Lucky Type" },
	{ key = "autoWorldEvent", flag = "AutoWorldEvent", label = "Auto World Event" },
	{ key = "autoQuests", flag = "AutoQuests", label = "Auto Quests" },
	{ key = "autoMinigames", flag = "AutoMinigames", label = "Auto Minigames" },
}

local function copyConfig(source)
	local target = {}
	for key, val in pairs(source) do
		target[key] = val
	end
	return target
end

local config = copyConfig(CONFIG_DEFAULTS)

local state = {
	destroyed = false,
	suppressCallbacks = false,
	sessionToken = 1,
	owner = "None",
	ownerPriority = 0,
	ownerExpiresAt = 0,
	status = "Idle",
	lastAction = "Initialized",
	lastError = "None",
	errorCount = 0,
	activeFeatures = {},
	tokens = {},
	threads = {},
	connections = {},
	workers = {},
	ui = {
		rayfield = nil,
		statusParagraph = nil,
		diagParagraph = nil,
		lastStatusText = "",
		lastDiagText = "",
		controls = {},
	},
}

local function getRig()
	if not LocalPlayer then
		return nil, nil, nil
	end
	local char = LocalPlayer.Character
	if typeof(char) ~= "Instance" or char.Parent == nil then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or not hum:IsA("Humanoid") or hum.Health <= 0 then
		return nil, nil, nil
	end
	if not hrp or not hrp:IsA("BasePart") or hrp.Parent == nil then
		return nil, nil, nil
	end
	return char, hum, hrp
end

local function recordError(context, err)
	state.errorCount = state.errorCount + 1
	state.lastError = tostring(context) .. ": " .. tostring(err)
end

local function setStatus(text)
	state.status = tostring(text)
end

local function setLastAction(text)
	state.lastAction = tostring(text)
end

local function trackConnection(conn)
	if typeof(conn) == "RBXScriptConnection" then
		table.insert(state.connections, conn)
	end
	return conn
end

local function cancelThread(key)
	local thread = state.threads[key]
	state.threads[key] = nil
	if typeof(thread) == "thread" and thread ~= coroutine.running() then
		local okCancel, cancelErr = pcall(task.cancel, thread)
		if not okCancel then
			recordError("CancelThread:" .. key, cancelErr)
		end
	end
end

local function releaseOwner(ownerName)
	if state.owner == ownerName then
		state.owner = "None"
		state.ownerPriority = 0
		state.ownerExpiresAt = 0
	end
end

local function checkOwnerWatchdog()
	if state.owner ~= "None" and state.ownerExpiresAt > 0 and os.clock() > state.ownerExpiresAt then
		local expiredOwner = state.owner
		releaseOwner(expiredOwner)
		recordError("OwnerWatchdog", "Released stale owner " .. expiredOwner)
	end
end

local function bumpToken(key)
	local nextToken = (state.tokens[key] or 0) + 1
	state.tokens[key] = nextToken
	return nextToken
end

local function isTokenValid(key, token)
	return not state.destroyed and state.activeFeatures[key] == true and state.tokens[key] == token
end

local function countActiveFeatures()
	local count = 0
	for _, active in pairs(state.activeFeatures) do
		if active then
			count = count + 1
		end
	end
	return count
end

local function applyControlValue(flag, value)
	local control = state.ui.controls[flag]
	if typeof(control) ~= "table" or typeof(control.Set) ~= "function" then
		return
	end
	local okSet, setErr = pcall(function()
		control:Set(value)
	end)
	if not okSet then
		recordError("ControlSet:" .. flag, setErr)
	end
end

local function stopFeature(key)
	state.activeFeatures[key] = nil
	bumpToken(key)
	cancelThread(key)
	releaseOwner(key)
end

local function setFeatureEnabled(key, enabled, label)
	config[key] = enabled and true or false
	if enabled then
		state.activeFeatures[key] = true
		local token = bumpToken(key)
		cancelThread(key)
		setLastAction(label .. " ON")
		local worker = state.workers[key]
		if typeof(worker) == "function" then
			setStatus("Running: " .. label)
			state.threads[key] = task.spawn(function()
				local okRun, runErr = pcall(worker, token)
				if not okRun then
					recordError("Worker:" .. key, runErr)
				end
				if state.tokens[key] == token then
					state.threads[key] = nil
				end
			end)
		else
			setStatus("UI ready (awaiting " .. label .. " logic)")
		end
	else
		stopFeature(key)
		setLastAction(label .. " OFF")
		if countActiveFeatures() == 0 then
			setStatus("Idle")
		end
	end
end

local function stopAllFeatures(updateUi)
	for _, spec in ipairs(FEATURE_SPECS) do
		config[spec.key] = false
		stopFeature(spec.key)
	end
	if updateUi then
		state.suppressCallbacks = true
		local okReset, resetErr = pcall(function()
			for _, spec in ipairs(FEATURE_SPECS) do
				applyControlValue(spec.flag, false)
			end
		end)
		state.suppressCallbacks = false
		if not okReset then
			recordError("StopAllUI", resetErr)
		end
	end
	setStatus("Idle")
	setLastAction("Stopped all loops")
end

local function formatMainStatus()
	local _, hum = getRig()
	local rigText = "Dead / Missing"
	if hum then
		local hp = isFiniteNumber(hum.Health) and math.floor(hum.Health + 0.5) or 0
		local maxHp = isFiniteNumber(hum.MaxHealth) and math.floor(hum.MaxHealth + 0.5) or 0
		local seatState = hum.Sit and " | Seated" or ""
		rigText = tostring(hp) .. "/" .. tostring(maxHp) .. seatState
	end
	return table.concat({
		"State: " .. state.status,
		"Active Loops: " .. tostring(countActiveFeatures()),
		"Owner: " .. state.owner,
		"Rig: " .. rigText,
		"Last Action: " .. state.lastAction,
		"Last Error: " .. state.lastError,
	}, "\n")
end

local function formatDiagStatus()
	local ownerRemain = "None"
	if state.owner ~= "None" and state.ownerExpiresAt > 0 then
		local rem = math.max(0, state.ownerExpiresAt - os.clock())
		ownerRemain = state.owner .. " (" .. string.format("%.1fs", rem) .. ")"
	end
	local boundWorkers = 0
	for _, fn in pairs(state.workers) do
		if typeof(fn) == "function" then
			boundWorkers = boundWorkers + 1
		end
	end
	return table.concat({
		"Session: " .. tostring(state.sessionToken),
		"Connections: " .. tostring(#state.connections),
		"Bound Workers: " .. tostring(boundWorkers) .. "/" .. tostring(#FEATURE_SPECS),
		"Owner Watchdog: " .. ownerRemain,
		"Errors: " .. tostring(state.errorCount),
	}, "\n")
end

local function refreshStatusUi(force)
	if state.destroyed then
		return
	end
	local statusPara = state.ui.statusParagraph
	if typeof(statusPara) == "table" and typeof(statusPara.Set) == "function" then
		local nextStatus = formatMainStatus()
		if force or nextStatus ~= state.ui.lastStatusText then
			local okSet, setErr = pcall(function()
				statusPara:Set({ Title = "Live Status", Content = nextStatus })
			end)
			if okSet then
				state.ui.lastStatusText = nextStatus
			else
				recordError("StatusUI", setErr)
			end
		end
	end
	local diagPara = state.ui.diagParagraph
	if typeof(diagPara) == "table" and typeof(diagPara.Set) == "function" then
		local nextDiag = formatDiagStatus()
		if force or nextDiag ~= state.ui.lastDiagText then
			local okDiag, diagErr = pcall(function()
				diagPara:Set({ Title = "Diagnostics", Content = nextDiag })
			end)
			if okDiag then
				state.ui.lastDiagText = nextDiag
			else
				recordError("DiagUI", diagErr)
			end
		end
	end
end

local function loadRayfield()
	local okHttp, body = pcall(function()
		return game:HttpGet(RAYFIELD_URL)
	end)
	if not okHttp or typeof(body) ~= "string" or body == "" then
		return nil, "HTTP fetch failed: " .. tostring(body)
	end
	local chunk, compileErr = loadstring(body)
	if typeof(chunk) ~= "function" then
		return nil, "Compile failed: " .. tostring(compileErr)
	end
	local okRun, lib = pcall(chunk)
	if not okRun or typeof(lib) ~= "table" or typeof(lib.CreateWindow) ~= "function" then
		return nil, "Invalid Rayfield library: " .. tostring(lib)
	end
	return lib, nil
end

local Rayfield, rayfieldErr = loadRayfield()
if not Rayfield then
	warn("Rayfield load failed: " .. tostring(rayfieldErr))
	return
end
state.ui.rayfield = Rayfield

local function safeNotify(title, content, duration)
	if state.destroyed or typeof(Rayfield.Notify) ~= "function" then
		return
	end
	local okNotify, notifyErr = pcall(function()
		Rayfield:Notify({
			Title = tostring(title),
			Content = tostring(content),
			Duration = clampNumber(duration, 1, 10, 3),
		})
	end)
	if not okNotify then
		recordError("Notify", notifyErr)
	end
end

local function registerControl(flag, control)
	if typeof(flag) == "string" and flag ~= "" then
		state.ui.controls[flag] = control
	end
	return control
end

local function resetDefaults()
	stopAllFeatures(false)
	config = copyConfig(CONFIG_DEFAULTS)
	state.suppressCallbacks = true
	local okReset, resetErr = pcall(function()
		for _, spec in ipairs(FEATURE_SPECS) do
			applyControlValue(spec.flag, false)
		end
		applyControlValue("TargetMode", { CONFIG_DEFAULTS.targetMode })
		applyControlValue("TargetFilter", CONFIG_DEFAULTS.targetFilter)
		applyControlValue("MoveMode", { CONFIG_DEFAULTS.moveMode })
		applyControlValue("HuntDelay", CONFIG_DEFAULTS.huntDelay)
		applyControlValue("EconomyInterval", CONFIG_DEFAULTS.economyInterval)
		applyControlValue("FarmInterval", CONFIG_DEFAULTS.farmInterval)
		applyControlValue("EggSelect", { CONFIG_DEFAULTS.eggSelect })
		applyControlValue("EggInterval", CONFIG_DEFAULTS.eggInterval)
		applyControlValue("EventInterval", CONFIG_DEFAULTS.eventInterval)
		applyControlValue("AntiAfk", CONFIG_DEFAULTS.antiAfk)
		applyControlValue("SeatGuard", CONFIG_DEFAULTS.seatGuard)
		applyControlValue("AutoResume", CONFIG_DEFAULTS.autoResume)
		applyControlValue("MoveTimeout", CONFIG_DEFAULTS.moveTimeout)
		applyControlValue("StuckWindow", CONFIG_DEFAULTS.stuckWindow)
		applyControlValue("MaxRetries", CONFIG_DEFAULTS.maxRetries)
		applyControlValue("StatusRefresh", CONFIG_DEFAULTS.statusRefresh)
	end)
	state.suppressCallbacks = false
	if not okReset then
		recordError("ResetDefaults", resetErr)
	end
	setLastAction("Defaults restored")
	refreshStatusUi(true)
	safeNotify("Settings", "Defaults restored", 2)
end

local function unloadScript()
	if state.destroyed then
		return
	end
	state.destroyed = true
	state.sessionToken = state.sessionToken + 1
	if envTable and envTable[INSTANCE_KEY] == unloadScript then
		envTable[INSTANCE_KEY] = nil
	end
	stopAllFeatures(false)
	cancelThread("statusLoop")
	for index = #state.connections, 1, -1 do
		local conn = state.connections[index]
		state.connections[index] = nil
		if typeof(conn) == "RBXScriptConnection" then
			local okDisc, discErr = pcall(function()
				conn:Disconnect()
			end)
			if not okDisc then
				warn("Disconnect failed: " .. tostring(discErr))
			end
		end
	end
	local rf = state.ui.rayfield
	state.ui.rayfield = nil
	state.ui.statusParagraph = nil
	state.ui.diagParagraph = nil
	state.ui.controls = {}
	if rf and typeof(rf.Destroy) == "function" then
		local okDestroy, destroyErr = pcall(function()
			rf:Destroy()
		end)
		if not okDestroy then
			warn("Rayfield destroy failed: " .. tostring(destroyErr))
		end
	end
end

if envTable then
	envTable[INSTANCE_KEY] = unloadScript
end

local Window = Rayfield:CreateWindow({
	Name = "TypeHunt Automation",
	LoadingTitle = "TypeHunt Automation",
	LoadingSubtitle = "UI Shell",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "TypeHuntAutomation",
		FileName = "Config",
	},
	KeySystem = false,
})

local MainTab = Window:CreateTab("Main")
MainTab:CreateSection("Status")
state.ui.statusParagraph = MainTab:CreateParagraph({
	Title = "Live Status",
	Content = formatMainStatus(),
})

MainTab:CreateSection("Core Controls")
registerControl("AutoHunt", MainTab:CreateToggle({
	Name = "Auto Hunt",
	CurrentValue = config.autoHunt,
	Flag = "AutoHunt",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoHunt", value == true, "Auto Hunt")
	end,
}))
registerControl("AutoType", MainTab:CreateToggle({
	Name = "Auto Type",
	CurrentValue = config.autoType,
	Flag = "AutoType",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoType", value == true, "Auto Type")
	end,
}))
registerControl("AutoScope", MainTab:CreateToggle({
	Name = "Auto Scope",
	CurrentValue = config.autoScope,
	Flag = "AutoScope",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoScope", value == true, "Auto Scope")
	end,
}))
registerControl("AutoSecondChance", MainTab:CreateToggle({
	Name = "Auto Second Chance",
	CurrentValue = config.autoSecondChance,
	Flag = "AutoSecondChance",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoSecondChance", value == true, "Auto Second Chance")
	end,
}))

MainTab:CreateSection("Filters / Settings")
registerControl("TargetMode", MainTab:CreateDropdown({
	Name = "Target Mode",
	Options = { "All", "Name Filter" },
	CurrentOption = { config.targetMode },
	MultipleOptions = false,
	Flag = "TargetMode",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.targetMode = normalizeSingleOption(value, CONFIG_DEFAULTS.targetMode)
		setLastAction("Target Mode: " .. config.targetMode)
	end,
}))
registerControl("TargetFilter", MainTab:CreateInput({
	Name = "Target Filter",
	CurrentValue = config.targetFilter,
	PlaceholderText = "Creature name",
	RemoveTextAfterFocusLost = false,
	Flag = "TargetFilter",
	Callback = function(text)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		if typeof(text) == "string" then
			config.targetFilter = text:match("^%s*(.-)%s*$") or ""
		else
			config.targetFilter = ""
		end
	end,
}))
registerControl("MoveMode", MainTab:CreateDropdown({
	Name = "Move Mode",
	Options = { "Walk" },
	CurrentOption = { config.moveMode },
	MultipleOptions = false,
	Flag = "MoveMode",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.moveMode = normalizeSingleOption(value, CONFIG_DEFAULTS.moveMode)
	end,
}))
registerControl("HuntDelay", MainTab:CreateSlider({
	Name = "Hunt Delay",
	Range = { 0.1, 3.0 },
	Increment = 0.05,
	Suffix = "s",
	CurrentValue = config.huntDelay,
	Flag = "HuntDelay",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.huntDelay = clampNumber(value, 0.1, 3.0, CONFIG_DEFAULTS.huntDelay)
	end,
}))

MainTab:CreateSection("Safety / Utilities")
MainTab:CreateButton({
	Name = "Stop All Loops",
	Callback = function()
		if state.destroyed then
			return
		end
		stopAllFeatures(true)
		refreshStatusUi(true)
		safeNotify("Stopped", "All active loops stopped", 2)
	end,
})

local ProgressTab = Window:CreateTab("Progress")
ProgressTab:CreateSection("Economy Controls")
registerControl("AutoSell", ProgressTab:CreateToggle({
	Name = "Auto Sell",
	CurrentValue = config.autoSell,
	Flag = "AutoSell",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoSell", value == true, "Auto Sell")
	end,
}))
registerControl("AutoFreeChest", ProgressTab:CreateToggle({
	Name = "Auto Free Chest",
	CurrentValue = config.autoFreeChest,
	Flag = "AutoFreeChest",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoFreeChest", value == true, "Auto Free Chest")
	end,
}))
registerControl("AutoUpgrades", ProgressTab:CreateToggle({
	Name = "Auto Upgrades",
	CurrentValue = config.autoUpgrades,
	Flag = "AutoUpgrades",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoUpgrades", value == true, "Auto Upgrades")
	end,
}))
registerControl("EconomyInterval", ProgressTab:CreateSlider({
	Name = "Economy Interval",
	Range = { 1, 60 },
	Increment = 1,
	Suffix = "s",
	CurrentValue = config.economyInterval,
	Flag = "EconomyInterval",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.economyInterval = clampNumber(value, 1, 60, CONFIG_DEFAULTS.economyInterval)
	end,
}))

ProgressTab:CreateSection("Farm & Pets")
registerControl("AutoFarmCollect", ProgressTab:CreateToggle({
	Name = "Auto Farm Collect",
	CurrentValue = config.autoFarmCollect,
	Flag = "AutoFarmCollect",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoFarmCollect", value == true, "Auto Farm Collect")
	end,
}))
registerControl("AutoEquipBest", ProgressTab:CreateToggle({
	Name = "Auto Equip Best",
	CurrentValue = config.autoEquipBest,
	Flag = "AutoEquipBest",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoEquipBest", value == true, "Auto Equip Best")
	end,
}))
registerControl("FarmInterval", ProgressTab:CreateSlider({
	Name = "Farm Interval",
	Range = { 1, 60 },
	Increment = 1,
	Suffix = "s",
	CurrentValue = config.farmInterval,
	Flag = "FarmInterval",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.farmInterval = clampNumber(value, 1, 60, CONFIG_DEFAULTS.farmInterval)
	end,
}))

ProgressTab:CreateSection("Eggs & Dice")
registerControl("AutoHatch", ProgressTab:CreateToggle({
	Name = "Auto Hatch Eggs",
	CurrentValue = config.autoHatch,
	Flag = "AutoHatch",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoHatch", value == true, "Auto Hatch Eggs")
	end,
}))
registerControl("EggSelect", ProgressTab:CreateDropdown({
	Name = "Egg Selection",
	Options = { "All" },
	CurrentOption = { config.eggSelect },
	MultipleOptions = false,
	Flag = "EggSelect",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.eggSelect = normalizeSingleOption(value, CONFIG_DEFAULTS.eggSelect)
		setLastAction("Egg: " .. config.eggSelect)
	end,
}))
registerControl("AutoRollDice", ProgressTab:CreateToggle({
	Name = "Auto Roll Dice",
	CurrentValue = config.autoRollDice,
	Flag = "AutoRollDice",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoRollDice", value == true, "Auto Roll Dice")
	end,
}))
registerControl("EggInterval", ProgressTab:CreateSlider({
	Name = "Hatch / Dice Interval",
	Range = { 0.5, 30 },
	Increment = 0.5,
	Suffix = "s",
	CurrentValue = config.eggInterval,
	Flag = "EggInterval",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.eggInterval = clampNumber(value, 0.5, 30, CONFIG_DEFAULTS.eggInterval)
	end,
}))

local EventsTab = Window:CreateTab("Events")
EventsTab:CreateSection("AFK & Lucky")
registerControl("AutoAfkStation", EventsTab:CreateToggle({
	Name = "Auto AFK Station",
	CurrentValue = config.autoAfkStation,
	Flag = "AutoAfkStation",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoAfkStation", value == true, "Auto AFK Station")
	end,
}))
registerControl("AutoLuckyType", EventsTab:CreateToggle({
	Name = "Auto Lucky Type",
	CurrentValue = config.autoLuckyType,
	Flag = "AutoLuckyType",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoLuckyType", value == true, "Auto Lucky Type")
	end,
}))

EventsTab:CreateSection("World & Quests")
registerControl("AutoWorldEvent", EventsTab:CreateToggle({
	Name = "Auto World Event",
	CurrentValue = config.autoWorldEvent,
	Flag = "AutoWorldEvent",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoWorldEvent", value == true, "Auto World Event")
	end,
}))
registerControl("AutoQuests", EventsTab:CreateToggle({
	Name = "Auto Quests",
	CurrentValue = config.autoQuests,
	Flag = "AutoQuests",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoQuests", value == true, "Auto Quests")
	end,
}))
registerControl("AutoMinigames", EventsTab:CreateToggle({
	Name = "Auto Minigames",
	CurrentValue = config.autoMinigames,
	Flag = "AutoMinigames",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		setFeatureEnabled("autoMinigames", value == true, "Auto Minigames")
	end,
}))

EventsTab:CreateSection("Filters / Settings")
registerControl("EventInterval", EventsTab:CreateSlider({
	Name = "Event Check Interval",
	Range = { 0.5, 30 },
	Increment = 0.5,
	Suffix = "s",
	CurrentValue = config.eventInterval,
	Flag = "EventInterval",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.eventInterval = clampNumber(value, 0.5, 30, CONFIG_DEFAULTS.eventInterval)
	end,
}))

local SafetyTab = Window:CreateTab("Safety")
SafetyTab:CreateSection("Status")
state.ui.diagParagraph = SafetyTab:CreateParagraph({
	Title = "Diagnostics",
	Content = formatDiagStatus(),
})

SafetyTab:CreateSection("Core Controls")
registerControl("AntiAfk", SafetyTab:CreateToggle({
	Name = "Anti-AFK (Idled Hook)",
	CurrentValue = config.antiAfk,
	Flag = "AntiAfk",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.antiAfk = value == true
		setLastAction("Anti-AFK " .. (config.antiAfk and "ON" or "OFF"))
	end,
}))
registerControl("SeatGuard", SafetyTab:CreateToggle({
	Name = "Seat Exit Guard",
	CurrentValue = config.seatGuard,
	Flag = "SeatGuard",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.seatGuard = value == true
		setLastAction("Seat Guard " .. (config.seatGuard and "ON" or "OFF"))
	end,
}))
registerControl("AutoResume", SafetyTab:CreateToggle({
	Name = "Resume After Respawn",
	CurrentValue = config.autoResume,
	Flag = "AutoResume",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.autoResume = value == true
		setLastAction("Auto Resume " .. (config.autoResume and "ON" or "OFF"))
	end,
}))

SafetyTab:CreateSection("Filters / Settings")
registerControl("MoveTimeout", SafetyTab:CreateSlider({
	Name = "Move Timeout",
	Range = { 3, 15 },
	Increment = 1,
	Suffix = "s",
	CurrentValue = config.moveTimeout,
	Flag = "MoveTimeout",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.moveTimeout = clampNumber(value, 3, 15, CONFIG_DEFAULTS.moveTimeout)
	end,
}))
registerControl("StuckWindow", SafetyTab:CreateSlider({
	Name = "Stuck Window",
	Range = { 0.6, 2.0 },
	Increment = 0.1,
	Suffix = "s",
	CurrentValue = config.stuckWindow,
	Flag = "StuckWindow",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.stuckWindow = clampNumber(value, 0.6, 2.0, CONFIG_DEFAULTS.stuckWindow)
	end,
}))
registerControl("MaxRetries", SafetyTab:CreateSlider({
	Name = "Max Move Retries",
	Range = { 1, 6 },
	Increment = 1,
	Suffix = "",
	CurrentValue = config.maxRetries,
	Flag = "MaxRetries",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.maxRetries = math.floor(clampNumber(value, 1, 6, CONFIG_DEFAULTS.maxRetries) + 0.5)
	end,
}))
registerControl("StatusRefresh", SafetyTab:CreateSlider({
	Name = "Status Refresh",
	Range = { 0.25, 1.0 },
	Increment = 0.05,
	Suffix = "s",
	CurrentValue = config.statusRefresh,
	Flag = "StatusRefresh",
	Callback = function(value)
		if state.suppressCallbacks or state.destroyed then
			return
		end
		config.statusRefresh = clampNumber(value, 0.25, 1.0, CONFIG_DEFAULTS.statusRefresh)
	end,
}))

SafetyTab:CreateSection("Safety / Utilities")
SafetyTab:CreateButton({
	Name = "Clear Last Error",
	Callback = function()
		if state.destroyed then
			return
		end
		state.lastError = "None"
		state.errorCount = 0
		setLastAction("Cleared error log")
		refreshStatusUi(true)
	end,
})
SafetyTab:CreateButton({
	Name = "Reset Defaults",
	Callback = function()
		if state.destroyed then
			return
		end
		resetDefaults()
	end,
})
SafetyTab:CreateButton({
	Name = "Unload Script",
	Callback = function()
		unloadScript()
	end,
})

if LocalPlayer then
	trackConnection(LocalPlayer.Idled:Connect(function()
		if state.destroyed or not config.antiAfk or not VirtualUser then
			return
		end
		local okAfk, afkErr = pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
		if okAfk then
			setLastAction("Anti-AFK ping")
		else
			recordError("AntiAfk", afkErr)
		end
	end))

	trackConnection(LocalPlayer.CharacterAdded:Connect(function()
		if state.destroyed then
			return
		end
		if state.owner ~= "None" then
			releaseOwner(state.owner)
		end
		if config.autoResume then
			setLastAction("Respawned (resume on)")
		else
			stopAllFeatures(true)
			setLastAction("Respawned (loops stopped)")
		end
	end))
end

local okLoad, loadErr = pcall(function()
	Rayfield:LoadConfiguration()
end)
if not okLoad then
	recordError("LoadConfiguration", loadErr)
end

refreshStatusUi(true)

local statusSession = state.sessionToken
state.threads.statusLoop = task.spawn(function()
	while not state.destroyed and statusSession == state.sessionToken do
		checkOwnerWatchdog()
		refreshStatusUi(false)
		local interval = clampNumber(config.statusRefresh, 0.25, 1.0, CONFIG_DEFAULTS.statusRefresh)
		task.wait(interval)
	end
end)

safeNotify("Loaded", "UI shell ready (features unbound)", 3)