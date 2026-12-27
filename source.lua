local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer

local function safeGetEnv()
	if type(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and type(env) == "table" then
			return env
		end
	end
	return nil
end

local Env = safeGetEnv()
if Env and type(Env.HuntHubCleanup) == "function" then
	local ok, err = pcall(Env.HuntHubCleanup)
	if not ok then
		warn("HuntHub prior cleanup failed: " .. tostring(err))
	end
end

local Defaults = {
	HuntMode = "TypeHunt (Instant)",
	AutoHunt = false,
	SkipCutscene = true,
	LuckySwitch = false,
	PauseWorldEvent = true,
	TargetFilter = "All Animals",
	ExtraShotDelay = 0.05,
	LegitWalk = true,
	ArriveRadius = 4,
	WalkTimeout = 15,
	AutoEquipBest = false,
	EquipBestInterval = 60,
	AntiAfk = false,
}

local HuntModes = { "TypeHunt (Instant)", "TypeHunt (Normal)", "Scope Shot" }
local TargetFilters = { "All Animals", "Non-Rare Only", "Rare Only" }

local State = {
	HuntMode = Defaults.HuntMode,
	AutoHunt = Defaults.AutoHunt,
	SkipCutscene = Defaults.SkipCutscene,
	LuckySwitch = Defaults.LuckySwitch,
	PauseWorldEvent = Defaults.PauseWorldEvent,
	TargetFilter = Defaults.TargetFilter,
	ExtraShotDelay = Defaults.ExtraShotDelay,
	LegitWalk = Defaults.LegitWalk,
	ArriveRadius = Defaults.ArriveRadius,
	WalkTimeout = Defaults.WalkTimeout,
	AutoEquipBest = Defaults.AutoEquipBest,
	EquipBestInterval = Defaults.EquipBestInterval,
	AntiAfk = Defaults.AntiAfk,
}

local Runtime = {
	Unloaded = false,
	HuntGen = 0,
	PetGen = 0,
	HuntTask = nil,
	PetTask = nil,
	Connections = {},
	AntiAfkConn = nil,
	ResetArmedUntil = 0,
	LastStatus = "",
	LastLimit = "",
	LastPetStatus = "",
	Rayfield = nil,
	Elements = {},
}

local function isFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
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
	if type(raw) == "table" then
		candidate = raw[1]
	end
	if type(candidate) == "string" then
		for _, opt in ipairs(allowed) do
			if opt == candidate then
				return candidate
			end
		end
	end
	return fallback
end

local function safeSetLabel(labelHandle, text, cacheKey)
	if Runtime.Unloaded or type(text) ~= "string" then
		return
	end
	if Runtime[cacheKey] == text then
		return
	end
	Runtime[cacheKey] = text
	if labelHandle ~= nil and type(labelHandle.Set) == "function" then
		local ok, err = pcall(function()
			labelHandle:Set(text)
		end)
		if not ok then
			warn("HuntHub label update failed: " .. tostring(err))
		end
	end
end

local function setStatus(text)
	safeSetLabel(Runtime.Elements.StatusLabel, "Status: " .. text, "LastStatus")
end

local function setLimitText(text)
	safeSetLabel(Runtime.Elements.LimitLabel, "Limits: " .. text, "LastLimit")
end

local function setPetStatus(text)
	safeSetLabel(Runtime.Elements.PetStatusLabel, "Pets: " .. text, "LastPetStatus")
end

local function cancelThread(handle)
	if type(handle) == "thread" and handle ~= coroutine.running() then
		local ok, err = pcall(task.cancel, handle)
		if not ok then
			warn("HuntHub task cancel failed: " .. tostring(err))
		end
	end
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
	State.AntiAfk = enabled == true
	if not State.AntiAfk or Runtime.Unloaded then
		return
	end
	local vuOk, virtualUser = pcall(function()
		return game:GetService("VirtualUser")
	end)
	if not vuOk or virtualUser == nil then
		setStatus("VirtualUser unavailable")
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
			warn("HuntHub AntiAfk error: " .. tostring(err))
		end
	end)
end

local function probeBatchTwo()
	local shared = ReplicatedStorage:WaitForChild("Shared", 2)
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 2)
	local missing = {}
	local requiredShared = { "Herd", "ScopeReach", "Perks", "Eggs", "WorldEvent", "Farm", "Tutorial" }
	if shared == nil then
		table.insert(missing, "Shared")
	else
		for _, modName in ipairs(requiredShared) do
			if shared:FindFirstChild(modName) == nil then
				table.insert(missing, "Shared." .. modName)
			end
		end
	end
	if remotes == nil then
		table.insert(missing, "Remotes")
	elseif remotes:FindFirstChild("HerdShoot") == nil then
		table.insert(missing, "Remotes.HerdShoot")
	end
	return missing
end

local function refreshLimitSummary()
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if shared == nil then
		setLimitText("Shared folder not found")
		return
	end
	local parts = {}
	local herdMod = shared:FindFirstChild("Herd")
	if herdMod and herdMod:IsA("ModuleScript") then
		local ok, herdData = pcall(require, herdMod)
		if ok and type(herdData) == "table" and isFiniteNumber(herdData.ShotCooldown) then
			table.insert(parts, string.format("Shot=%.2fs", herdData.ShotCooldown))
		else
			table.insert(parts, "Shot=unreadable")
		end
	else
		table.insert(parts, "Shot=missing")
	end
	local perksMod = shared:FindFirstChild("Perks")
	if perksMod and perksMod:IsA("ModuleScript") then
		local ok, perksData = pcall(require, perksMod)
		if ok and type(perksData) == "table" and isFiniteNumber(perksData.AutoGap) then
			table.insert(parts, string.format("AutoGap=%.2fs", perksData.AutoGap))
		else
			table.insert(parts, "AutoGap=unreadable")
		end
	else
		table.insert(parts, "AutoGap=missing")
	end
	setLimitText(table.concat(parts, " | ") .. " | UI Shell")
end

local function startAutoHuntLoop()
	Runtime.HuntGen = Runtime.HuntGen + 1
	local myGen = Runtime.HuntGen
	cancelThread(Runtime.HuntTask)
	Runtime.HuntTask = nil
	if not State.AutoHunt or Runtime.Unloaded then
		setStatus("Idle (UI Shell)")
		return
	end
	Runtime.HuntTask = task.spawn(function()
		local missing = probeBatchTwo()
		if Runtime.Unloaded or myGen ~= Runtime.HuntGen then
			return
		end
		if LocalPlayer:GetAttribute("AfkTraining") then
			setStatus("Blocked (AfkTraining active)")
		elseif #missing > 0 then
			setStatus("Waiting for " .. missing[1])
		else
			setStatus("Modules present; wiring pending Batch 2")
		end
		while not Runtime.Unloaded and myGen == Runtime.HuntGen and State.AutoHunt do
			task.wait(1)
		end
		if myGen == Runtime.HuntGen then
			Runtime.HuntTask = nil
		end
	end)
end

local function runEquipBestProbe()
	setPetStatus("Remote pending Batch 2 (Inventory/Pets dump)")
end

local function startEquipBestLoop()
	Runtime.PetGen = Runtime.PetGen + 1
	local myGen = Runtime.PetGen
	cancelThread(Runtime.PetTask)
	Runtime.PetTask = nil
	if not State.AutoEquipBest or Runtime.Unloaded then
		setPetStatus("Off | Waiting for Pets remote dump")
		return
	end
	Runtime.PetTask = task.spawn(function()
		local remaining = clampNumber(State.EquipBestInterval, 10, 300, Defaults.EquipBestInterval)
		while not Runtime.Unloaded and myGen == Runtime.PetGen and State.AutoEquipBest do
			setPetStatus(string.format("Next in %ds (remote pending)", math.ceil(remaining)))
			task.wait(1)
			if Runtime.Unloaded or myGen ~= Runtime.PetGen or not State.AutoEquipBest then
				break
			end
			remaining = remaining - 1
			if remaining <= 0 then
				runEquipBestProbe()
				remaining = clampNumber(State.EquipBestInterval, 10, 300, Defaults.EquipBestInterval)
			end
		end
		if myGen == Runtime.PetGen then
			Runtime.PetTask = nil
		end
	end)
end

local function safeSetElement(elem, value)
	if elem ~= nil and type(elem.Set) == "function" then
		local ok, err = pcall(function()
			elem:Set(value)
		end)
		if not ok then
			warn("HuntHub element reset failed: " .. tostring(err))
		end
	end
end

local function resetAllDefaults()
	for key, val in pairs(Defaults) do
		State[key] = val
	end
	local el = Runtime.Elements
	safeSetElement(el.HuntMode, { Defaults.HuntMode })
	safeSetElement(el.AutoHunt, Defaults.AutoHunt)
	safeSetElement(el.SkipCutscene, Defaults.SkipCutscene)
	safeSetElement(el.LuckySwitch, Defaults.LuckySwitch)
	safeSetElement(el.PauseWorldEvent, Defaults.PauseWorldEvent)
	safeSetElement(el.TargetFilter, { Defaults.TargetFilter })
	safeSetElement(el.ExtraShotDelay, Defaults.ExtraShotDelay)
	safeSetElement(el.LegitWalk, Defaults.LegitWalk)
	safeSetElement(el.ArriveRadius, Defaults.ArriveRadius)
	safeSetElement(el.WalkTimeout, Defaults.WalkTimeout)
	safeSetElement(el.AutoEquipBest, Defaults.AutoEquipBest)
	safeSetElement(el.EquipBestInterval, Defaults.EquipBestInterval)
	safeSetElement(el.AntiAfk, Defaults.AntiAfk)
	setAntiAfk(Defaults.AntiAfk)
	startAutoHuntLoop()
	startEquipBestLoop()
	setStatus("Config reset to defaults")
end

local function cleanup()
	if Runtime.Unloaded then
		return
	end
	Runtime.Unloaded = true
	Runtime.HuntGen = Runtime.HuntGen + 1
	Runtime.PetGen = Runtime.PetGen + 1
	cancelThread(Runtime.HuntTask)
	cancelThread(Runtime.PetTask)
	Runtime.HuntTask = nil
	Runtime.PetTask = nil
	stopAntiAfk()
	for _, conn in ipairs(Runtime.Connections) do
		local ok, err = pcall(function()
			conn:Disconnect()
		end)
		if not ok then
			warn("HuntHub connection disconnect failed: " .. tostring(err))
		end
	end
	table.clear(Runtime.Connections)
	if Runtime.Rayfield ~= nil and type(Runtime.Rayfield.Destroy) == "function" then
		local ok, err = pcall(function()
			Runtime.Rayfield:Destroy()
		end)
		if not ok then
			warn("HuntHub Rayfield destroy failed: " .. tostring(err))
		end
	end
	Runtime.Rayfield = nil
	if Env and Env.HuntHubCleanup == cleanup then
		Env.HuntHubCleanup = nil
	end
end

if Env then
	Env.HuntHubCleanup = cleanup
end

local loadOk, Rayfield = pcall(function()
	local source = game:HttpGet("https://sirius.menu/rayfield")
	local fn, compileErr = loadstring(source)
	if type(fn) ~= "function" then
		error("Rayfield compile failed: " .. tostring(compileErr))
	end
	return fn()
end)

if not loadOk or type(Rayfield) ~= "table" then
	cleanup()
	error("HuntHub failed to load Rayfield: " .. tostring(Rayfield))
end

Runtime.Rayfield = Rayfield

local Window = Rayfield:CreateWindow({
	Name = "Hunt Hub",
	Icon = 0,
	LoadingTitle = "Hunt Hub",
	LoadingSubtitle = "Batch 1 UI Shell",
	ShowText = "Hunt Hub",
	DisableRayfieldPrompts = false,
	DisableBuildWarnings = true,
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "HuntHub",
		FileName = "config",
	},
	KeySystem = false,
})

local HuntTab = Window:CreateTab("Hunt", 0)
local PetsTab = Window:CreateTab("Pets", 0)
local SettingsTab = Window:CreateTab("Settings", 0)

HuntTab:CreateSection("Status")
Runtime.Elements.StatusLabel = HuntTab:CreateLabel("Status: Idle (UI Shell)")
Runtime.Elements.LimitLabel = HuntTab:CreateLabel("Limits: Checking Shared modules...")

HuntTab:CreateSection("Targeting & Firing")
Runtime.Elements.HuntMode = HuntTab:CreateDropdown({
	Name = "Hunt Mode",
	Options = HuntModes,
	CurrentOption = { State.HuntMode },
	MultipleOptions = false,
	Flag = "HuntMode",
	Callback = function(option)
		State.HuntMode = validateChoice(option, HuntModes, Defaults.HuntMode)
		if State.AutoHunt then
			startAutoHuntLoop()
		end
	end,
})

Runtime.Elements.AutoHunt = HuntTab:CreateToggle({
	Name = "Auto Hunt",
	CurrentValue = State.AutoHunt,
	Flag = "AutoHunt",
	Callback = function(value)
		State.AutoHunt = value == true
		startAutoHuntLoop()
	end,
})

Runtime.Elements.SkipCutscene = HuntTab:CreateToggle({
	Name = "Skip Shot Cutscene",
	CurrentValue = State.SkipCutscene,
	Flag = "SkipCutscene",
	Callback = function(value)
		State.SkipCutscene = value == true
	end,
})

Runtime.Elements.LuckySwitch = HuntTab:CreateToggle({
	Name = "Use Lucky Type Switch",
	CurrentValue = State.LuckySwitch,
	Flag = "LuckySwitch",
	Callback = function(value)
		State.LuckySwitch = value == true
	end,
})

Runtime.Elements.PauseWorldEvent = HuntTab:CreateToggle({
	Name = "Pause During World Event",
	CurrentValue = State.PauseWorldEvent,
	Flag = "PauseWorldEvent",
	Callback = function(value)
		State.PauseWorldEvent = value == true
	end,
})

Runtime.Elements.TargetFilter = HuntTab:CreateDropdown({
	Name = "Target Filter",
	Options = TargetFilters,
	CurrentOption = { State.TargetFilter },
	MultipleOptions = false,
	Flag = "TargetFilter",
	Callback = function(option)
		State.TargetFilter = validateChoice(option, TargetFilters, Defaults.TargetFilter)
	end,
})

Runtime.Elements.ExtraShotDelay = HuntTab:CreateSlider({
	Name = "Extra Shot Delay",
	Range = { 0, 2 },
	Increment = 0.05,
	Suffix = "s",
	CurrentValue = State.ExtraShotDelay,
	Flag = "ExtraShotDelay",
	Callback = function(value)
		State.ExtraShotDelay = clampNumber(value, 0, 2, Defaults.ExtraShotDelay)
	end,
})

HuntTab:CreateSection("Movement (Legit Walk Only)")
Runtime.Elements.LegitWalk = HuntTab:CreateToggle({
	Name = "Legit Walk to Line",
	CurrentValue = State.LegitWalk,
	Flag = "LegitWalk",
	Callback = function(value)
		State.LegitWalk = value == true
	end,
})

Runtime.Elements.ArriveRadius = HuntTab:CreateSlider({
	Name = "Arrival Radius (XZ)",
	Range = { 2, 12 },
	Increment = 0.5,
	Suffix = "studs",
	CurrentValue = State.ArriveRadius,
	Flag = "ArriveRadius",
	Callback = function(value)
		State.ArriveRadius = clampNumber(value, 2, 12, Defaults.ArriveRadius)
	end,
})

Runtime.Elements.WalkTimeout = HuntTab:CreateSlider({
	Name = "Walk Timeout",
	Range = { 5, 45 },
	Increment = 1,
	Suffix = "s",
	CurrentValue = State.WalkTimeout,
	Flag = "WalkTimeout",
	Callback = function(value)
		State.WalkTimeout = clampNumber(value, 5, 45, Defaults.WalkTimeout)
	end,
})

PetsTab:CreateSection("Auto Equip Best")
Runtime.Elements.PetStatusLabel = PetsTab:CreateLabel("Pets: Off | Waiting for Pets remote dump")

Runtime.Elements.AutoEquipBest = PetsTab:CreateToggle({
	Name = "Auto Equip Best",
	CurrentValue = State.AutoEquipBest,
	Flag = "AutoEquipBest",
	Callback = function(value)
		State.AutoEquipBest = value == true
		startEquipBestLoop()
	end,
})

Runtime.Elements.EquipBestInterval = PetsTab:CreateSlider({
	Name = "Equip Best Interval",
	Range = { 10, 300 },
	Increment = 5,
	Suffix = "s",
	CurrentValue = State.EquipBestInterval,
	Flag = "EquipBestInterval",
	Callback = function(value)
		State.EquipBestInterval = clampNumber(value, 10, 300, Defaults.EquipBestInterval)
		if State.AutoEquipBest then
			startEquipBestLoop()
		end
	end,
})

PetsTab:CreateButton({
	Name = "Equip Best Now",
	Callback = function()
		task.spawn(runEquipBestProbe)
	end,
})

SettingsTab:CreateSection("Safety")
Runtime.Elements.AntiAfk = SettingsTab:CreateToggle({
	Name = "Anti-AFK",
	CurrentValue = State.AntiAfk,
	Flag = "AntiAfk",
	Callback = function(value)
		setAntiAfk(value == true)
	end,
})

SettingsTab:CreateButton({
	Name = "Reset Config (Tap Twice)",
	Callback = function()
		local now = os.clock()
		if now <= Runtime.ResetArmedUntil then
			Runtime.ResetArmedUntil = 0
			resetAllDefaults()
		else
			Runtime.ResetArmedUntil = now + 5
			setStatus("Tap Reset Config again within 5s")
		end
	end,
})

SettingsTab:CreateSection("Controls")
SettingsTab:CreateButton({
	Name = "Unload UI",
	Callback = function()
		cleanup()
	end,
})

SettingsTab:CreateSection("Build Info")
SettingsTab:CreateLabel("Batch 1 UI Shell | No guessed remotes")

task.spawn(refreshLimitSummary)

local cfgOk, cfgErr = pcall(function()
	Rayfield:LoadConfiguration()
end)
if not cfgOk then
	warn("HuntHub LoadConfiguration failed: " .. tostring(cfgErr))
end