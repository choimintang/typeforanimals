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
local ReplicatedStorage = getService("ReplicatedStorage")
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
	lastSeatJumpAt = 0,
	scopeReachCache = nil,
	scopeReachNextTry = 0,
	sharedCache = {},
	sharedNextTry = {},
	herdBackoff = {},
	huntNextShotAt = 0,
	huntNeedLineWalk = false,
	huntStats = {
		shots = 0,
		kills = 0,
		refused = 0,
	},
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

local function acquireOwner(ownerName, priority, maxHoldSeconds)
	checkOwnerWatchdog()
	local prio = clampNumber(priority, 0, 1000, 1)
	local hold = clampNumber(maxHoldSeconds, 1, 60, 10)
	if state.owner == "None" or state.owner == ownerName or prio > state.ownerPriority then
		state.owner = ownerName
		state.ownerPriority = prio
		state.ownerExpiresAt = os.clock() + hold
		return true
	end
	return false
end

local function renewOwner(ownerName, maxHoldSeconds)
	if state.owner == ownerName then
		local hold = clampNumber(maxHoldSeconds, 1, 60, 10)
		state.ownerExpiresAt = os.clock() + hold
		return true
	end
	return false
end

local function bumpToken(key)
	local nextToken = (state.tokens[key] or 0) + 1
	state.tokens[key] = nextToken
	return nextToken
end

local function isTokenValid(key, token)
	return not state.destroyed and state.activeFeatures[key] == true and state.tokens[key] == token
end

local function sleepToken(key, token, duration)
	local remaining = clampNumber(duration, 0, 60, 0)
	while remaining > 0 do
		if not isTokenValid(key, token) then
			return false
		end
		local step = math.min(remaining, 0.15)
		task.wait(step)
		remaining = remaining - step
	end
	return isTokenValid(key, token)
end

local function exitSeatIfNeeded(hum)
	if not config.seatGuard then
		return true
	end
	if not hum.Sit and hum.SeatPart == nil then
		return true
	end
	local now = os.clock()
	if now - state.lastSeatJumpAt < 0.35 then
		return false
	end
	state.lastSeatJumpAt = now
	local okSit, sitErr = pcall(function()
		hum.Sit = false
	end)
	if not okSit then
		recordError("SeatExit", sitErr)
	end
	task.wait(0.12)
	if not hum.Parent or hum.Health <= 0 then
		return false
	end
	local okJump, jumpErr = pcall(function()
		hum.Jump = true
	end)
	if not okJump then
		recordError("SeatJump", jumpErr)
	end
	return not hum.Sit and hum.SeatPart == nil
end

local function walkToPosition(key, token, targetPos, arrivalRadius, ownerName)
	if typeof(targetPos) ~= "Vector3" then
		return false, "InvalidTarget"
	end
	if not (isFiniteNumber(targetPos.X) and isFiniteNumber(targetPos.Y) and isFiniteNumber(targetPos.Z)) then
		return false, "NonFiniteTarget"
	end
	local radius = clampNumber(arrivalRadius, 1, 25, 4)
	local moveTimeout = clampNumber(config.moveTimeout, 3, 15, CONFIG_DEFAULTS.moveTimeout)
	local stuckWindow = clampNumber(config.stuckWindow, 0.6, 2.0, CONFIG_DEFAULTS.stuckWindow)
	local maxRetries = math.floor(clampNumber(config.maxRetries, 1, 6, CONFIG_DEFAULTS.maxRetries) + 0.5)
	local startChar, _, startHrp = getRig()
	if not startChar or not startHrp then
		return false, "NoRig"
	end
	local startTime = os.clock()
	local lastIssueAt = 0
	local lastGoal = nil
	local stuckAnchorPos = startHrp.Position
	local stuckAnchorTime = startTime
	local retries = 0
	local detourUntil = 0
	local detourPos = nil
	while isTokenValid(key, token) do
		checkOwnerWatchdog()
		if ownerName and state.owner ~= ownerName then
			return false, "Preempted"
		end
		local char, hum, hrp = getRig()
		if not char or char ~= startChar then
			return false, "RigChanged"
		end
		local now = os.clock()
		local pos = hrp.Position
		if not (isFiniteNumber(pos.X) and isFiniteNumber(pos.Z)) then
			return false, "InvalidRigPos"
		end
		if now - startTime >= moveTimeout then
			pcall(function()
				hum:MoveTo(pos)
			end)
			return false, "Timeout"
		end
		local dx = targetPos.X - pos.X
		local dz = targetPos.Z - pos.Z
		local horizDist = Vector3.new(dx, 0, dz).Magnitude
		if horizDist <= radius then
			return true, nil
		end
		if config.seatGuard and (hum.Sit or hum.SeatPart ~= nil) then
			exitSeatIfNeeded(hum)
			if not sleepToken(key, token, 0.1) then
				return false, "Cancelled"
			end
			local nextChar, _, nextHrp = getRig()
			if not nextChar or nextChar ~= startChar then
				return false, "RigChanged"
			end
			lastIssueAt = 0
			lastGoal = nil
			stuckAnchorPos = nextHrp.Position
			stuckAnchorTime = os.clock()
			continue
		end
		local goal = targetPos
		if detourPos and now < detourUntil then
			goal = detourPos
		elseif detourPos then
			detourPos = nil
			lastIssueAt = 0
		end
		local shouldIssue = lastGoal == nil or (goal - lastGoal).Magnitude > 2.5 or (now - lastIssueAt) >= 6
		if shouldIssue then
			local okMove, moveErr = pcall(function()
				hum:MoveTo(goal)
			end)
			if not okMove then
				return false, tostring(moveErr)
			end
			lastGoal = goal
			lastIssueAt = now
		end
		if now - stuckAnchorTime >= stuckWindow then
			local movedXZ = Vector3.new(pos.X - stuckAnchorPos.X, 0, pos.Z - stuckAnchorPos.Z).Magnitude
			if movedXZ < 1.0 then
				retries = retries + 1
				if retries > maxRetries then
					pcall(function()
						hum:MoveTo(pos)
					end)
					return false, "Stuck"
				end
				local dir = horizDist > 0.001 and Vector3.new(dx, 0, dz).Unit or Vector3.new(0, 0, 1)
				local side = Vector3.new(-dir.Z, 0, dir.X)
				local sign = (retries % 2 == 1) and 1 or -1
				detourPos = pos + side * (sign * 5)
				detourUntil = now + 0.55
				pcall(function()
					hum.Jump = true
				end)
				lastIssueAt = 0
				lastGoal = nil
			end
			stuckAnchorPos = pos
			stuckAnchorTime = now
		end
		if ownerName then
			renewOwner(ownerName, math.max(moveTimeout, 5))
		end
		if not sleepToken(key, token, 0.15) then
			return false, "Cancelled"
		end
	end
	return false, "Cancelled"
end

local function getPlayerGui()
	if not LocalPlayer then
		return nil
	end
	local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if gui and gui.Parent then
		return gui
	end
	return nil
end

local function getTyperTool(char)
	if not LocalPlayer then
		return nil
	end
	local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
	local containers = {}
	if typeof(char) == "Instance" and char.Parent then
		table.insert(containers, char)
	end
	if typeof(backpack) == "Instance" and backpack.Parent then
		table.insert(containers, backpack)
	end
	for _, container in ipairs(containers) do
		for _, child in ipairs(container:GetChildren()) do
			if child:IsA("Tool") and child:FindFirstChild("Handle") and child:GetAttribute("TypeId") ~= nil then
				return child
			end
		end
	end
	return nil
end

local function getSharedModule(moduleName, allowWait)
	if typeof(moduleName) ~= "string" or moduleName == "" then
		return nil
	end
	local cached = state.sharedCache[moduleName]
	if typeof(cached) == "table" then
		return cached
	end
	if not ReplicatedStorage then
		return nil
	end
	local nextTry = state.sharedNextTry[moduleName] or 0
	if os.clock() < nextTry then
		return nil
	end
	local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
	if not sharedFolder and allowWait then
		sharedFolder = ReplicatedStorage:WaitForChild("Shared", 5)
	end
	if not sharedFolder then
		state.sharedNextTry[moduleName] = os.clock() + 5
		return nil
	end
	local mod = sharedFolder:FindFirstChild(moduleName)
	if not mod and allowWait then
		mod = sharedFolder:WaitForChild(moduleName, 5)
	end
	if not mod or not mod:IsA("ModuleScript") then
		state.sharedNextTry[moduleName] = os.clock() + 5
		return nil
	end
	local okReq, result = pcall(require, mod)
	if not okReq or typeof(result) ~= "table" then
		state.sharedNextTry[moduleName] = os.clock() + 30
		recordError("Shared:" .. moduleName, result)
		return nil
	end
	state.sharedCache[moduleName] = result
	return result
end

local function getScopeReach(allowWait)
	local result = getSharedModule("ScopeReach", allowWait)
	if typeof(result) == "table" then
		state.scopeReachCache = result
		return result
	end
	state.scopeReachNextTry = state.sharedNextTry["ScopeReach"] or (os.clock() + 5)
	return nil
end

local function getRemote(remoteName, allowWait)
	if not ReplicatedStorage or typeof(remoteName) ~= "string" or remoteName == "" then
		return nil
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes and allowWait then
		remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
	end
	if not remotes then
		return nil
	end
	local rem = remotes:FindFirstChild(remoteName)
	if not rem and allowWait then
		rem = remotes:WaitForChild(remoteName, 5)
	end
	if rem and rem:IsA("RemoteEvent") then
		return rem
	end
	return nil
end

local function getHerdShotGap()
	local herd = getSharedModule("Herd", false)
	local base = (herd and isFiniteNumber(herd.ShotCooldown)) and herd.ShotCooldown or 0.3
	return math.max(base + 0.05, 0.35)
end

local function getScopeLeash()
	local tv = getSharedModule("TypeVisuals", false)
	local scope = tv and tv.Scope
	if scope and isFiniteNumber(scope.Leash) then
		return scope.Leash
	end
	return 6
end

local function getAutoCatchGap()
	local perks = getSharedModule("Perks", false)
	if perks and isFiniteNumber(perks.AutoGap) then
		return perks.AutoGap
	end
	return 12
end

local function isWorldEventActive()
	local worldEvent = getSharedModule("WorldEvent", false)
	if worldEvent and typeof(worldEvent.active) == "function" then
		local ok, active = pcall(worldEvent.active)
		if ok and typeof(active) == "boolean" then
			return active
		end
	end
	return ReplicatedStorage ~= nil and ReplicatedStorage:GetAttribute("WorldEventActive") == true
end

local function getTutorialProgress()
	local tutorial = getSharedModule("Tutorial", false)
	local attrName = (tutorial and typeof(tutorial.Attribute) == "string") and tutorial.Attribute or "Tutorial"
	local doneValue = (tutorial and isFiniteNumber(tutorial.Done)) and tutorial.Done or 8
	local raw = LocalPlayer and LocalPlayer:GetAttribute(attrName) or nil
	local step = isFiniteNumber(raw) and raw or 0
	local stepName = nil
	if tutorial and typeof(tutorial.Steps) == "table" and step >= 1 then
		local entry = tutorial.Steps[step]
		if typeof(entry) == "string" then
			stepName = entry
		end
	end
	return step, doneValue, stepName
end

local function getMaxEquippedEstimate()
	if not LocalPlayer then
		return nil
	end
	local eggs = getSharedModule("Eggs", false)
	if eggs and typeof(eggs.maxEquipped) == "function" then
		local ok, maxEq = pcall(eggs.maxEquipped, LocalPlayer)
		if ok and isFiniteNumber(maxEq) then
			return maxEq
		end
	end
	return nil
end

local function getScopePointsAndZoom()
	local tv = getSharedModule("TypeVisuals", false)
	local scope = tv and tv.Scope
	local ptsAttr = (scope and typeof(scope.PointsAttribute) == "string") and scope.PointsAttribute or "ScopePoints"
	local pts = LocalPlayer and LocalPlayer:GetAttribute(ptsAttr) or nil
	local zoom = LocalPlayer and LocalPlayer:GetAttribute("ScopeZoom") or nil
	if not isFiniteNumber(zoom) and isFiniteNumber(pts) and tv and typeof(tv.scopeZoom) == "function" then
		local ok, computed = pcall(tv.scopeZoom, pts)
		if ok and isFiniteNumber(computed) then
			zoom = computed
		end
	end
	return isFiniteNumber(pts) and pts or nil, isFiniteNumber(zoom) and zoom or nil
end

local function getActiveWeatherText()
	local weather = getSharedModule("Weather", false)
	if weather and typeof(weather.current) == "function" then
		local ok, cur = pcall(weather.current)
		if ok and typeof(cur) == "table" and typeof(cur.Name) == "string" then
			if typeof(cur.Mutation) == "string" and cur.Mutation ~= "" then
				return cur.Name .. " (" .. cur.Mutation .. ")"
			end
			return cur.Name
		end
	end
	local ov = ReplicatedStorage and ReplicatedStorage:GetAttribute("WeatherOverride") or nil
	if typeof(ov) == "string" and ov ~= "" then
		return ov
	end
	return "None"
end

local function getNearestLineSpot(pos, allowWait)
	if typeof(pos) ~= "Vector3" then
		return nil
	end
	local reach = getScopeReach(allowWait == true)
	if not reach or typeof(reach.lines) ~= "function" or typeof(reach.lineOf) ~= "function" then
		return nil
	end
	local okLines, lines = pcall(reach.lines)
	if not okLines or typeof(lines) ~= "table" then
		return nil
	end
	local bestDist = math.huge
	local bestPart = nil
	for _, part in lines do
		if typeof(part) == "Instance" and part:IsA("BasePart") and part.Parent then
			local dist = (part.Position - pos).Magnitude
			if dist < bestDist then
				bestDist = dist
				bestPart = part
			end
		end
	end
	if not bestPart then
		return nil
	end
	local okSpot, spot = pcall(reach.lineOf, bestPart)
	if okSpot and typeof(spot) == "Vector3" then
		return spot
	end
	return nil
end

local function isCutsceneActive()
	local gui = getPlayerGui()
	if not gui then
		return false
	end
	local screen = gui:FindFirstChild("ScopeShotScene")
	if screen and screen:IsA("ScreenGui") then
		return screen.Enabled == true
	end
	return false
end

local function getHerdModels()
	local folder = workspace:FindFirstChild("HerdView")
	if typeof(folder) ~= "Instance" then
		return {}, false
	end
	local models = {}
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("Model") and child:GetAttribute("HerdId") ~= nil then
			local hitbox = child:FindFirstChild("Hitbox")
			if hitbox and hitbox:IsA("BasePart") then
				table.insert(models, child)
			end
		end
	end
	return models, true
end

local function getBatch1Snapshot(char)
	local tool = getTyperTool(char)
	local models, herdFound = getHerdModels()
	local typingHunt = LocalPlayer and LocalPlayer:GetAttribute("TypingHunt") == true or false
	local afkTraining = LocalPlayer and LocalPlayer:GetAttribute("AfkTraining") == true or false
	local passAutoCatch = LocalPlayer and LocalPlayer:GetAttribute("PassAutoCatch") == true or false
	local autoCatchOff = LocalPlayer and LocalPlayer:GetAttribute("AutoCatchOff") == true or false
	local cutscene = isCutsceneActive()
	local worldEvent = isWorldEventActive()
	local tutStep, tutDone = getTutorialProgress()
	local _, zoom = getScopePointsAndZoom()
	local mode = "Free"
	if worldEvent then
		mode = "Event"
	elseif cutscene then
		mode = "Shot"
	elseif typingHunt then
		mode = "Type"
	elseif afkTraining then
		mode = "AFK"
	end
	local autoCatchState = "Locked"
	if passAutoCatch then
		autoCatchState = autoCatchOff and "Off" or "On"
	end
	return {
		hasTool = tool ~= nil,
		typeId = tool and tool:GetAttribute("TypeId") or nil,
		herdFolderFound = herdFound,
		herdCount = #models,
		veiled = herdFound and #models == 0 and typingHunt,
		mode = mode,
		autoCatchState = autoCatchState,
		tutStep = tutStep,
		tutDone = tutDone,
		scopeZoom = zoom,
	}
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
			local finished = false
			local thread = task.spawn(function()
				local okRun, runErr = pcall(worker, token)
				if not okRun then
					recordError("Worker:" .. key, runErr)
				end
				releaseOwner(key)
				finished = true
				if state.tokens[key] == token then
					state.threads[key] = nil
					if not okRun then
						setStatus("Error: " .. label)
					elseif countActiveFeatures() == 0 then
						setStatus("Idle")
					end
				end
			end)
			if not finished and state.tokens[key] == token then
				state.threads[key] = thread
			end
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
	local char, hum = getRig()
	local rigText = "Dead / Missing"
	if hum then
		local hp = isFiniteNumber(hum.Health) and math.floor(hum.Health + 0.5) or 0
		local maxHp = isFiniteNumber(hum.MaxHealth) and math.floor(hum.MaxHealth + 0.5) or 0
		local seatState = hum.Sit and " | Seated" or ""
		rigText = tostring(hp) .. "/" .. tostring(maxHp) .. seatState
	end
	local snap = getBatch1Snapshot(char)
	local herdText = "N/A"
	if snap.veiled then
		herdText = "Veil"
	elseif snap.herdFolderFound then
		herdText = tostring(snap.herdCount)
	end
	local zoomText = isFiniteNumber(snap.scopeZoom) and string.format("%.1f", snap.scopeZoom) or "N/A"
	local tutText = tostring(snap.tutStep) .. "/" .. tostring(snap.tutDone)
	local batch1Text = table.concat({
		"Tool:" .. (snap.hasTool and ("#" .. tostring(snap.typeId)) or "None"),
		"Herd:" .. herdText,
		"Mode:" .. snap.mode,
		"Auto:" .. snap.autoCatchState,
		"Zoom:" .. zoomText,
		"Tut:" .. tutText,
	}, " | ")
	return table.concat({
		"State: " .. state.status,
		"Active Loops: " .. tostring(countActiveFeatures()),
		"Owner: " .. state.owner,
		"Rig: " .. rigText,
		"Batch1: " .. batch1Text,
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
	local eventAttr = ReplicatedStorage and ReplicatedStorage:GetAttribute("EventId") or nil
	local zoomCapAttr = ReplicatedStorage and ReplicatedStorage:GetAttribute("ZoomCap") or nil
	local pts = getScopePointsAndZoom()
	local penMax = getMaxEquippedEstimate()
	local huntText = tostring(state.huntStats.shots) .. "/" .. tostring(state.huntStats.kills) .. "/" .. tostring(state.huntStats.refused)
	local gapsText = string.format("%.2fs", getHerdShotGap()) .. " | AutoGap: " .. tostring(getAutoCatchGap()) .. "s"
	return table.concat({
		"Session: " .. tostring(state.sessionToken),
		"Connections: " .. tostring(#state.connections),
		"Bound Workers: " .. tostring(boundWorkers) .. "/" .. tostring(#FEATURE_SPECS),
		"Hunt (S/K/R): " .. huntText,
		"ShotGap: " .. gapsText,
		"ScopeReach: " .. (state.scopeReachCache ~= nil and "Loaded" or "Idle"),
		"ScopePts: " .. (pts ~= nil and tostring(pts) or "N/A") .. " | ZoomCap: " .. (zoomCapAttr ~= nil and tostring(zoomCapAttr) or "None"),
		"PenMax: " .. (penMax ~= nil and tostring(penMax) or "N/A") .. " | Weather: " .. getActiveWeatherText(),
		"WorldEvent: " .. (isWorldEventActive() and "ON" or "OFF") .. " | EventId: " .. (eventAttr ~= nil and tostring(eventAttr) or "None"),
		"Owner Watchdog: " .. ownerRemain,
		"Errors: " .. tostring(state.errorCount),
	}, "\n")
end

local function createStatusDisplay(tab, title, initialContent)
	if typeof(tab) ~= "table" then
		return nil
	end
	if typeof(tab.CreateParagraph) == "function" then
		local okPara, para = pcall(function()
			return tab:CreateParagraph({
				Title = title,
				Content = initialContent,
			})
		end)
		if okPara and typeof(para) == "table" and typeof(para.Set) == "function" then
			return {
				set = function(nextTitle, nextContent)
					para:Set({
						Title = nextTitle,
						Content = nextContent,
					})
				end,
			}
		end
		recordError("ParagraphFallback:" .. tostring(title), para)
	end
	if typeof(tab.CreateLabel) == "function" then
		local okLabel, label = pcall(function()
			return tab:CreateLabel(tostring(title) .. "\n" .. tostring(initialContent))
		end)
		if okLabel and typeof(label) == "table" and typeof(label.Set) == "function" then
			return {
				set = function(nextTitle, nextContent)
					label:Set(tostring(nextTitle) .. "\n" .. tostring(nextContent))
				end,
			}
		end
		recordError("LabelFallback:" .. tostring(title), label)
	end
	return nil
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
	if typeof(loadstring) ~= "function" then
		return nil, "loadstring unavailable"
	end
	local okCompile, chunk, compileErr = pcall(loadstring, body)
	if not okCompile or typeof(chunk) ~= "function" then
		return nil, "Compile failed: " .. tostring(okCompile and compileErr or chunk)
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
	state.sharedCache = {}
	state.sharedNextTry = {}
	state.scopeReachCache = nil
	state.scopeReachNextTry = 0
	state.herdBackoff = {}
	state.huntNextShotAt = 0
	state.huntNeedLineWalk = false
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

local function matchesTargetFilter(model)
	if config.targetMode ~= "Name Filter" then
		return true
	end
	local filter = typeof(config.targetFilter) == "string" and config.targetFilter:match("^%s*(.-)%s*$") or ""
	if filter == "" then
		return true
	end
	local needle = string.lower(filter)
	local attrName = model:GetAttribute("Animal")
	if typeof(attrName) == "string" and string.find(string.lower(attrName), needle, 1, true) then
		return true
	end
	return string.find(string.lower(model.Name), needle, 1, true) ~= nil
end

local function pruneHerdBackoff(now)
	for herdId, untilTime in pairs(state.herdBackoff) do
		if now >= untilTime then
			state.herdBackoff[herdId] = nil
		end
	end
end

local function pickHuntTarget(hrpPos)
	local models, found = getHerdModels()
	if not found then
		return nil, nil, nil, "NoHerdView"
	end
	if #models == 0 then
		if LocalPlayer and LocalPlayer:GetAttribute("TypingHunt") == true then
			return nil, nil, nil, "Veiled"
		end
		return nil, nil, nil, "Empty"
	end
	local now = os.clock()
	pruneHerdBackoff(now)
	local reach = getScopeReach(false)
	local canShootFn = (reach and typeof(reach.canShoot) == "function") and reach.canShoot or nil
	local bestModel = nil
	local bestHitbox = nil
	local bestHerdId = nil
	local bestDist = math.huge
	for _, model in ipairs(models) do
		local herdId = model:GetAttribute("HerdId")
		if herdId == nil or (state.herdBackoff[herdId] and now < state.herdBackoff[herdId]) then
			continue
		end
		if not matchesTargetFilter(model) then
			continue
		end
		local hitbox = model:FindFirstChild("Hitbox")
		if not hitbox or not hitbox:IsA("BasePart") or not hitbox.Parent then
			continue
		end
		local pos = hitbox.Position
		if not (isFiniteNumber(pos.X) and isFiniteNumber(pos.Y) and isFiniteNumber(pos.Z)) then
			continue
		end
		if canShootFn and LocalPlayer then
			local okShoot, allowed = pcall(canShootFn, LocalPlayer, pos.Z)
			if okShoot and allowed == false then
				continue
			end
		end
		local dist = Vector3.new(pos.X - hrpPos.X, 0, pos.Z - hrpPos.Z).Magnitude
		if dist < bestDist then
			bestDist = dist
			bestModel = model
			bestHitbox = hitbox
			bestHerdId = herdId
		end
	end
	if not bestModel then
		return nil, nil, nil, "NoTarget"
	end
	return bestModel, bestHitbox, bestHerdId, nil
end

local function huntWorker(token)
	local herdShoot = getRemote("HerdShoot", true)
	if not herdShoot then
		setStatus("Auto Hunt: Missing HerdShoot")
		setLastAction("Remotes.HerdShoot not found")
		recordError("AutoHunt", "Missing Remotes.HerdShoot")
		return
	end
	local shotFx = getRemote("ShotFx", false)
	getScopeReach(true)
	while isTokenValid("autoHunt", token) do
		if isWorldEventActive() then
			releaseOwner("autoHunt")
			setStatus("Auto Hunt: Paused (World Event)")
			if not sleepToken("autoHunt", token, 0.5) then
				return
			end
			continue
		end
		if LocalPlayer and LocalPlayer:GetAttribute("AfkTraining") == true then
			releaseOwner("autoHunt")
			setStatus("Auto Hunt: In AFK Training")
			if not sleepToken("autoHunt", token, 0.75) then
				return
			end
			continue
		end
		local now = os.clock()
		if now < state.huntNextShotAt then
			local waitDur = math.min(state.huntNextShotAt - now, 1.0)
			if not sleepToken("autoHunt", token, waitDur) then
				return
			end
			continue
		end
		local char, hum, hrp = getRig()
		if not char or not hum or not hrp then
			releaseOwner("autoHunt")
			setStatus("Auto Hunt: Waiting rig")
			if not sleepToken("autoHunt", token, 0.35) then
				return
			end
			continue
		end
		local tool = getTyperTool(char)
		if not tool then
			releaseOwner("autoHunt")
			setStatus("Auto Hunt: No keyboard tool")
			if not sleepToken("autoHunt", token, 0.75) then
				return
			end
			continue
		end
		if not acquireOwner("autoHunt", 30, 12) then
			setStatus("Auto Hunt: Waiting owner")
			if not sleepToken("autoHunt", token, 0.25) then
				return
			end
			continue
		end
		if tool.Parent ~= char then
			local okEquip, equipErr = pcall(function()
				hum:EquipTool(tool)
			end)
			if not okEquip then
				recordError("AutoHuntEquip", equipErr)
			end
			if not sleepToken("autoHunt", token, 0.15) then
				releaseOwner("autoHunt")
				return
			end
			char, hum, hrp = getRig()
			if not char or not hum or not hrp then
				releaseOwner("autoHunt")
				continue
			end
		end
		local leash = getScopeLeash()
		local lineSpot = getNearestLineSpot(hrp.Position, false)
		if lineSpot then
			local lineDist = Vector3.new(lineSpot.X - hrp.Position.X, 0, lineSpot.Z - hrp.Position.Z).Magnitude
			if state.huntNeedLineWalk or lineDist > math.max(leash - 0.5, 2) then
				setStatus("Auto Hunt: Walking to line")
				local arrived, moveErr = walkToPosition("autoHunt", token, lineSpot, math.min(math.max(leash - 2, 2), 4), "autoHunt")
				if not isTokenValid("autoHunt", token) then
					releaseOwner("autoHunt")
					return
				end
				if arrived then
					state.huntNeedLineWalk = false
				else
					setLastAction("Line walk: " .. tostring(moveErr))
					releaseOwner("autoHunt")
					if not sleepToken("autoHunt", token, 0.4) then
						return
					end
					continue
				end
				char, hum, hrp = getRig()
				if not char or not hum or not hrp then
					releaseOwner("autoHunt")
					continue
				end
			end
		end
		if isWorldEventActive() then
			releaseOwner("autoHunt")
			continue
		end
		local targetModel, targetHitbox, herdId, pickErr = pickHuntTarget(hrp.Position)
		if not targetModel or not targetHitbox or herdId == nil then
			releaseOwner("autoHunt")
			if pickErr == "Veiled" then
				setStatus("Auto Hunt: Herd veiled (TypingHunt)")
			elseif pickErr == "NoHerdView" then
				setStatus("Auto Hunt: No HerdView")
			else
				setStatus("Auto Hunt: Scanning")
			end
			if not sleepToken("autoHunt", token, 0.25) then
				return
			end
			continue
		end
		if not (targetModel.Parent and targetHitbox.Parent) then
			releaseOwner("autoHunt")
			continue
		end
		local hitPos = targetHitbox.Position
		if shotFx then
			local okFx, fxErr = pcall(function()
				shotFx:FireServer(hitPos)
			end)
			if not okFx then
				recordError("ShotFx", fxErr)
			end
		end
		local okFire, fireErr = pcall(function()
			herdShoot:FireServer(herdId, false)
		end)
		local minGap = getHerdShotGap()
		local shotDelay = math.max(clampNumber(config.huntDelay, 0.1, 3.0, CONFIG_DEFAULTS.huntDelay), minGap)
		if okFire then
			state.huntStats.shots = state.huntStats.shots + 1
			state.herdBackoff[herdId] = os.clock() + math.max(minGap, 0.6)
			state.huntNextShotAt = os.clock() + shotDelay
			setStatus("Auto Hunt: Shooting #" .. tostring(herdId))
			setLastAction("HerdShoot #" .. tostring(herdId))
		else
			recordError("HerdShoot", fireErr)
			state.huntNextShotAt = os.clock() + 0.5
		end
		releaseOwner("autoHunt")
		if not sleepToken("autoHunt", token, shotDelay) then
			return
		end
	end
end

state.workers.autoHunt = huntWorker

local Window = Rayfield:CreateWindow({
	Name = "TypeHunt Automation",
	LoadingTitle = "TypeHunt Automation",
	LoadingSubtitle = "Batch 1 Patched",
	ConfigurationSaving = {
		Enabled = true,
		FolderName = "TypeHuntAutomation",
		FileName = "Config",
	},
	KeySystem = false,
})

local MainTab = Window:CreateTab("Main")
MainTab:CreateSection("Status")
state.ui.statusParagraph = createStatusDisplay(MainTab, "Live Status", formatMainStatus())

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
state.ui.diagParagraph = createStatusDisplay(SafetyTab, "Diagnostics", formatDiagStatus())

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

local listenerSession = state.sessionToken
if ReplicatedStorage then
	trackConnection(ReplicatedStorage:GetAttributeChangedSignal("WorldEventActive"):Connect(function()
		if state.destroyed or listenerSession ~= state.sessionToken then
			return
		end
		if ReplicatedStorage:GetAttribute("WorldEventActive") == true then
			setLastAction("World Event active")
		else
			setLastAction("World Event ended")
		end
	end))
end
task.spawn(function()
	local herdKill = getRemote("HerdKill", true)
	if state.destroyed or listenerSession ~= state.sessionToken then
		return
	end
	if herdKill then
		trackConnection(herdKill.OnClientEvent:Connect(function(herdId, userId, animalName, sizeScale, mutation, mystery, sellOrPetId, faces, typed, seen, odds)
			if state.destroyed or listenerSession ~= state.sessionToken then
				return
			end
			if herdId ~= nil then
				state.herdBackoff[herdId] = os.clock() + 8
			end
			if LocalPlayer and userId == LocalPlayer.UserId then
				state.huntStats.kills = state.huntStats.kills + 1
				local label = tostring(animalName or "?")
				if typeof(mutation) == "string" and mutation ~= "" then
					label = mutation .. " " .. label
				end
				if isFiniteNumber(odds) and odds > 0 then
					label = label .. " (1/" .. tostring(math.round(odds)) .. ")"
				end
				setLastAction("Caught: " .. label)
			end
		end))
	end
	local herdRefused = getRemote("HerdRefused", true)
	if state.destroyed or listenerSession ~= state.sessionToken then
		return
	end
	if herdRefused then
		trackConnection(herdRefused.OnClientEvent:Connect(function(herdId, reason)
			if state.destroyed or listenerSession ~= state.sessionToken then
				return
			end
			state.huntStats.refused = state.huntStats.refused + 1
			local r = tostring(reason or "Unknown")
			if r == "Wait" then
				state.huntNextShotAt = math.max(state.huntNextShotAt, os.clock() + getHerdShotGap())
			elseif r == "Line" or r == "Far" then
				state.huntNeedLineWalk = true
				state.huntNextShotAt = math.max(state.huntNextShotAt, os.clock() + 0.5)
			elseif r == "Event" or r == "Tutorial" or r == "Loading" then
				state.huntNextShotAt = math.max(state.huntNextShotAt, os.clock() + 1.5)
			elseif herdId ~= nil and (r == "Gone" or r == "Yours" or r == "Reserved") then
				local lockSec = 4
				local herd = getSharedModule("Herd", false)
				if herd and isFiniteNumber(herd.KillLock) then
					lockSec = herd.KillLock
				end
				state.herdBackoff[herdId] = os.clock() + lockSec
			end
			setLastAction("Refused #" .. tostring(herdId) .. ": " .. r)
		end))
	end
end)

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

safeNotify("Loaded", "Batch 1 ready (AutoHunt bound)", 3)