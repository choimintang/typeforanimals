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
	Walking = false,
	SharedCache = {},
	Remotes = {},
	PendingIds = {},
	SkipIds = {},
	CaughtCount = 0,
	NextShotAt = 0,
	ListenersBound = false,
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

local function loadSharedModule(modName)
	local cached = Runtime.SharedCache[modName]
	if type(cached) == "table" then
		return cached
	end
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	if shared == nil then
		return nil
	end
	local mod = shared:FindFirstChild(modName)
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, mod)
	if not ok or type(result) ~= "table" then
		warn("HuntHub require failed for Shared." .. modName .. ": " .. tostring(result))
		return nil
	end
	Runtime.SharedCache[modName] = result
	return result
end

local function getWorldEventAttrName()
	local we = loadSharedModule("WorldEvent")
	if we ~= nil and type(we.Attribute) == "string" then
		return we.Attribute
	end
	return "WorldEventActive"
end

local function isWorldEventActive()
	local we = loadSharedModule("WorldEvent")
	if we ~= nil and type(we.active) == "function" then
		local ok, active = pcall(we.active)
		if ok and type(active) == "boolean" then
			return active
		end
	end
	return ReplicatedStorage:GetAttribute(getWorldEventAttrName()) == true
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

local function stopWalkNow()
	if not Runtime.Walking then
		return
	end
	Runtime.Walking = false
	local _, humanoid, hrp = getCharacterParts()
	if humanoid ~= nil and hrp ~= nil then
		local ok, err = pcall(function()
			humanoid:MoveTo(hrp.Position)
		end)
		if not ok then
			warn("HuntHub MoveTo stop failed: " .. tostring(err))
		end
	end
end

local function getNearestScopeLine(fromPos)
	local scopeReach = loadSharedModule("ScopeReach")
	if scopeReach == nil or type(scopeReach.lines) ~= "function" or type(scopeReach.lineOf) ~= "function" then
		return nil, math.huge, "ScopeReach unavailable"
	end
	local okLines, lines = pcall(scopeReach.lines)
	if not okLines or type(lines) ~= "table" or #lines == 0 then
		return nil, math.huge, "No ScopeZone part"
	end
	local bestPos = nil
	local bestDist = math.huge
	for _, part in ipairs(lines) do
		if typeof(part) == "Instance" and part:IsA("BasePart") then
			local lineOk, linePos = pcall(scopeReach.lineOf, part)
			if lineOk and typeof(linePos) == "Vector3" then
				local dist = xzDistance(fromPos, linePos)
				if dist < bestDist then
					bestDist = dist
					bestPos = linePos
				end
			end
		end
	end
	if bestPos == nil then
		return nil, math.huge, "No valid ScopeZone line"
	end
	return bestPos, bestDist, nil
end

local function walkToNearestScopeLine(myGen)
	local _, initHum, initHrp = getCharacterParts()
	if initHum == nil or initHrp == nil then
		return false, "Character not ready"
	end
	if initHum.Sit then
		return false, "Seated; stand up first"
	end
	local targetPos, initDist, lineErr = getNearestScopeLine(initHrp.Position)
	if targetPos == nil then
		return false, lineErr
	end
	local arriveRadius = clampNumber(State.ArriveRadius, 2, 12, Defaults.ArriveRadius)
	if initDist <= arriveRadius then
		return true, "At ScopeZone"
	end
	local timeout = clampNumber(State.WalkTimeout, 5, 45, Defaults.WalkTimeout)
	local startedAt = os.clock()
	local lastCheckAt = startedAt
	local lastCheckPos = initHrp.Position
	local lastMoveIssueAt = startedAt
	local stuckCount = 0
	local maxStuckRetries = 3
	Runtime.Walking = true
	local moveOk, moveErr = pcall(function()
		initHum:MoveTo(targetPos)
	end)
	if not moveOk then
		Runtime.Walking = false
		warn("HuntHub MoveTo start failed: " .. tostring(moveErr))
		return false, "MoveTo failed"
	end
	while not Runtime.Unloaded and myGen == Runtime.HuntGen and State.AutoHunt and State.LegitWalk do
		if LocalPlayer:GetAttribute("AfkTraining") == true then
			stopWalkNow()
			return false, "Blocked (AfkTraining active)"
		end
		if State.PauseWorldEvent and isWorldEventActive() then
			stopWalkNow()
			return false, "Paused (WorldEvent active)"
		end
		task.wait(0.25)
		if Runtime.Unloaded or myGen ~= Runtime.HuntGen or not State.AutoHunt or not State.LegitWalk then
			stopWalkNow()
			return false, "Walk cancelled"
		end
		local _, hum, hrp = getCharacterParts()
		if hum == nil or hrp == nil then
			Runtime.Walking = false
			return false, "Character lost"
		end
		if hum.Sit then
			stopWalkNow()
			return false, "Seated; walk stopped"
		end
		local dist = xzDistance(hrp.Position, targetPos)
		if dist <= arriveRadius then
			stopWalkNow()
			return true, "At ScopeZone"
		end
		local now = os.clock()
		if now - startedAt >= timeout then
			stopWalkNow()
			return false, "Walk timeout"
		end
		setStatus(string.format("Walking to ScopeZone (%.1f studs)", dist))
		if now - lastCheckAt >= 1.0 then
			local moved = xzDistance(hrp.Position, lastCheckPos)
			lastCheckAt = now
			lastCheckPos = hrp.Position
			if moved < 0.75 then
				stuckCount = stuckCount + 1
				if stuckCount > maxStuckRetries then
					stopWalkNow()
					return false, "Walk stuck"
				end
				local retryOk, retryErr = pcall(function()
					hum.Jump = true
					hum:MoveTo(targetPos)
				end)
				if not retryOk then
					warn("HuntHub stuck recovery failed: " .. tostring(retryErr))
				end
				lastMoveIssueAt = now
			else
				stuckCount = 0
				if now - lastMoveIssueAt >= 6.0 then
					local reissueOk, reissueErr = pcall(function()
						hum:MoveTo(targetPos)
					end)
					if not reissueOk then
						warn("HuntHub MoveTo reissue failed: " .. tostring(reissueErr))
					end
					lastMoveIssueAt = now
				end
			end
		end
	end
	stopWalkNow()
	return false, "Walk stopped"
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
	else
		local requiredRemotes = { "HerdShoot", "ScopeUse" }
		for _, remoteName in ipairs(requiredRemotes) do
			if remotes:FindFirstChild(remoteName) == nil then
				table.insert(missing, "Remotes." .. remoteName)
			end
		end
	end
	return missing
end

local function getPetCapText()
	local eggs = loadSharedModule("Eggs")
	if eggs ~= nil and type(eggs.maxEquipped) == "function" then
		local ok, cap = pcall(eggs.maxEquipped, LocalPlayer)
		if ok and isFiniteNumber(cap) then
			return string.format("Pen cap %d", math.floor(cap))
		end
	end
	return "Pen cap ?"
end

local function refreshLimitSummary()
	local parts = {}
	local herd = loadSharedModule("Herd")
	if herd ~= nil and isFiniteNumber(herd.ShotCooldown) then
		table.insert(parts, string.format("Shot=%.2fs (+0.05=%.2fs)", herd.ShotCooldown, herd.ShotCooldown + 0.05))
	else
		table.insert(parts, "Shot=?")
	end
	if herd ~= nil and isFiniteNumber(herd.ShotReach) then
		table.insert(parts, string.format("Reach=%d", math.floor(herd.ShotReach)))
	end
	if herd ~= nil and isFiniteNumber(herd.KillLock) then
		table.insert(parts, string.format("Lock=%ds", math.floor(herd.KillLock)))
	end
	local perks = loadSharedModule("Perks")
	if perks ~= nil and isFiniteNumber(perks.AutoGap) then
		table.insert(parts, string.format("AutoGap=%.0fs", perks.AutoGap))
	else
		table.insert(parts, "AutoGap=?")
	end
	local scopeReach = loadSharedModule("ScopeReach")
	if scopeReach ~= nil and type(scopeReach.zoomOf) == "function" then
		local zOk, zoomVal = pcall(scopeReach.zoomOf, LocalPlayer)
		if zOk and isFiniteNumber(zoomVal) then
			table.insert(parts, string.format("Zoom=%.2f", zoomVal))
			if type(scopeReach.edge) == "function" then
				local eOk, edgeVal = pcall(scopeReach.edge, zoomVal)
				if eOk and isFiniteNumber(edgeVal) then
					table.insert(parts, string.format("Edge=%.0f", edgeVal))
				end
			end
		end
	end
	table.insert(parts, getPetCapText())
	table.insert(parts, isWorldEventActive() and "WE=ON" or "WE=OFF")
	setLimitText(table.concat(parts, " | "))
end

local function ensureHuntRemotes()
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 2)
	if remotes == nil then
		return "Remotes"
	end
	local requiredRemotes = { "HerdShoot", "ShotFx", "HerdKill", "HerdRefused" }
	for _, remoteName in ipairs(requiredRemotes) do
		local remote = Runtime.Remotes[remoteName]
		if remote == nil or remote.Parent == nil then
			remote = remotes:FindFirstChild(remoteName)
		end
		if remote ~= nil and remote:IsA("RemoteEvent") then
			Runtime.Remotes[remoteName] = remote
		else
			return "Remotes." .. remoteName
		end
	end
	return nil
end

local function bindHuntListeners()
	if Runtime.ListenersBound or Runtime.Unloaded then
		return
	end
	local herdKill = Runtime.Remotes.HerdKill
	local herdRefused = Runtime.Remotes.HerdRefused
	if herdKill == nil or herdRefused == nil then
		return
	end
	local killConn = herdKill.OnClientEvent:Connect(function(herdId, killerUserId, animalName)
		if Runtime.Unloaded then
			return
		end
		if herdId ~= nil then
			Runtime.PendingIds[herdId] = nil
			Runtime.SkipIds[herdId] = nil
		end
		if killerUserId == LocalPlayer.UserId and type(animalName) == "string" then
			Runtime.CaughtCount = Runtime.CaughtCount + 1
		end
	end)
	local refusedConn = herdRefused.OnClientEvent:Connect(function(herdId, reason)
		if Runtime.Unloaded then
			return
		end
		if herdId ~= nil then
			Runtime.PendingIds[herdId] = nil
		end
		if type(reason) ~= "string" then
			return
		end
		local now = os.clock()
		if reason == "Gone" or reason == "Yours" or reason == "Reserved" or reason == "Tutorial" then
			if herdId ~= nil then
				Runtime.SkipIds[herdId] = now + 8
			end
		elseif reason == "Wait" then
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 0.5)
		elseif reason == "Line" then
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 1.5)
			if State.AutoHunt then
				setStatus("Refused: Line")
			end
		elseif reason == "Far" then
			if herdId ~= nil then
				Runtime.SkipIds[herdId] = now + 2
			end
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 0.4)
		elseif reason == "Event" then
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 1.5)
			if State.AutoHunt then
				setStatus("Refused: Event active")
			end
		elseif reason == "Loading" then
			Runtime.NextShotAt = math.max(Runtime.NextShotAt, now + 1)
			if State.AutoHunt then
				setStatus("Refused: Still loading")
			end
		end
	end)
	table.insert(Runtime.Connections, killConn)
	table.insert(Runtime.Connections, refusedConn)
	Runtime.ListenersBound = true
end

local function pruneIdMap(map, now)
	for id, expiresAt in pairs(map) do
		if not isFiniteNumber(expiresAt) or now >= expiresAt then
			map[id] = nil
		end
	end
end

local function matchesTargetFilter(eggs, animalName)
	if State.TargetFilter == "All Animals" then
		return true
	end
	if type(eggs.tierOf) ~= "function" or type(eggs.TierRank) ~= "table" then
		return false
	end
	local tierOk, tier = pcall(eggs.tierOf, animalName)
	if not tierOk or type(tier) ~= "string" then
		return false
	end
	local rank = eggs.TierRank[tier] or 0
	local rareRank = eggs.TierRank.Rare or 3
	if State.TargetFilter == "Rare Only" then
		return rank >= rareRank
	elseif State.TargetFilter == "Non-Rare Only" then
		return rank < rareRank
	end
	return true
end

local function findBestTarget()
	local herdView = workspace:FindFirstChild("HerdView")
	if herdView == nil then
		return nil, nil, nil, "HerdView missing"
	end
	local eggs = loadSharedModule("Eggs")
	local scopeReach = loadSharedModule("ScopeReach")
	if eggs == nil or type(eggs.isAnimal) ~= "function" then
		return nil, nil, nil, "Shared.Eggs.isAnimal missing"
	end
	if scopeReach == nil or type(scopeReach.canShoot) ~= "function" then
		return nil, nil, nil, "Shared.ScopeReach.canShoot missing"
	end
	local _, _, hrp = getCharacterParts()
	local origin = hrp ~= nil and hrp.Position or nil
	local bestModel = nil
	local bestId = nil
	local bestPos = nil
	local bestScore = math.huge
	for _, child in ipairs(herdView:GetChildren()) do
		if not child:IsA("Model") then
			continue
		end
		local herdId = child:GetAttribute("HerdId")
		if herdId == nil or Runtime.PendingIds[herdId] ~= nil or Runtime.SkipIds[herdId] ~= nil then
			continue
		end
		local animalOk, isAnimal = pcall(eggs.isAnimal, child.Name)
		if not animalOk or isAnimal ~= true then
			continue
		end
		if not matchesTargetFilter(eggs, child.Name) then
			continue
		end
		local pivotOk, pivot = pcall(child.GetPivot, child)
		if not pivotOk then
			continue
		end
		local pos = pivot.Position
		if not (isFiniteNumber(pos.X) and isFiniteNumber(pos.Y) and isFiniteNumber(pos.Z)) then
			continue
		end
		local shootOk, canShoot = pcall(scopeReach.canShoot, LocalPlayer, pos.Z)
		if not shootOk or canShoot ~= true then
			continue
		end
		local score = origin ~= nil and xzDistance(origin, pos) or math.abs(pos.Z)
		if score < bestScore then
			local hitPos = pos
			local hitbox = child:FindFirstChild("Hitbox")
			if hitbox ~= nil and hitbox:IsA("BasePart") then
				local hp = hitbox.Position
				if isFiniteNumber(hp.X) and isFiniteNumber(hp.Y) and isFiniteNumber(hp.Z) then
					hitPos = hp
				end
			end
			bestModel = child
			bestId = herdId
			bestPos = hitPos
			bestScore = score
		end
	end
	if bestModel == nil then
		return nil, nil, nil, "No target in reach"
	end
	return bestModel, bestId, bestPos, nil
end

local function fireAtTarget()
	local now = os.clock()
	pruneIdMap(Runtime.PendingIds, now)
	pruneIdMap(Runtime.SkipIds, now)
	if now < Runtime.NextShotAt then
		return math.clamp(Runtime.NextShotAt - now, 0.05, 0.25)
	end
	local herd = loadSharedModule("Herd")
	if herd == nil or not isFiniteNumber(herd.ShotCooldown) then
		setStatus("Missing Shared.Herd.ShotCooldown")
		return 0.5
	end
	local targetModel, herdId, hitPos, reason = findBestTarget()
	if targetModel == nil or herdId == nil or hitPos == nil then
		setStatus(string.format("%s | Caught: %d", tostring(reason), Runtime.CaughtCount))
		return 0.25
	end
	if targetModel.Parent == nil or targetModel:GetAttribute("HerdId") ~= herdId then
		return 0.05
	end
	local autoMode = State.HuntMode == "TypeHunt (Instant)"
	local useLucky = State.LuckySwitch == true
	if not autoMode then
		local fxOk, fxErr = pcall(function()
			Runtime.Remotes.ShotFx:FireServer(hitPos)
		end)
		if not fxOk then
			warn("HuntHub ShotFx failed: " .. tostring(fxErr))
		end
	end
	local shootOk, shootErr = pcall(function()
		if autoMode then
			Runtime.Remotes.HerdShoot:FireServer(herdId, false, true)
		else
			Runtime.Remotes.HerdShoot:FireServer(herdId, useLucky)
		end
	end)
	if not shootOk then
		warn("HuntHub HerdShoot failed: " .. tostring(shootErr))
		setStatus("HerdShoot error: " .. tostring(shootErr))
		return 0.5
	end
	local extra = clampNumber(State.ExtraShotDelay, 0, 2, Defaults.ExtraShotDelay)
	Runtime.PendingIds[herdId] = now + 3
	Runtime.NextShotAt = os.clock() + herd.ShotCooldown + 0.05 + extra
	setStatus(string.format("Shot %s%s | Caught: %d", targetModel.Name, (not autoMode and useLucky) and " [Lucky]" or "", Runtime.CaughtCount))
	return 0.05
end

local function waitInterruptible(myGen, seconds)
	local deadline = os.clock() + seconds
	while not Runtime.Unloaded and myGen == Runtime.HuntGen and State.AutoHunt and os.clock() < deadline do
		task.wait(0.25)
	end
end

local function startAutoHuntLoop()
	Runtime.HuntGen = Runtime.HuntGen + 1
	local myGen = Runtime.HuntGen
	stopWalkNow()
	cancelThread(Runtime.HuntTask)
	Runtime.HuntTask = nil
	if not State.AutoHunt or Runtime.Unloaded then
		setStatus("Idle")
		return
	end
	Runtime.HuntTask = task.spawn(function()
		local missing = probeBatchTwo()
		local missingRemote = ensureHuntRemotes()
		if Runtime.Unloaded or myGen ~= Runtime.HuntGen then
			return
		end
		refreshLimitSummary()
		if missingRemote == nil then
			bindHuntListeners()
		end
		while not Runtime.Unloaded and myGen == Runtime.HuntGen and State.AutoHunt do
			if LocalPlayer:GetAttribute("AfkTraining") == true then
				stopWalkNow()
				setStatus("Blocked (AfkTraining active)")
				waitInterruptible(myGen, 1)
			elseif State.PauseWorldEvent and isWorldEventActive() then
				stopWalkNow()
				setStatus("Paused (WorldEvent active)")
				waitInterruptible(myGen, 1)
			elseif missingRemote ~= nil then
				setStatus("Missing " .. missingRemote)
				waitInterruptible(myGen, 1)
			elseif State.LegitWalk then
				local arrived, walkMsg = walkToNearestScopeLine(myGen)
				if Runtime.Unloaded or myGen ~= Runtime.HuntGen or not State.AutoHunt then
					break
				end
				if arrived then
					if #missing > 0 then
						setStatus("At ScopeZone | Missing " .. missing[1])
						waitInterruptible(myGen, 1)
					else
						waitInterruptible(myGen, fireAtTarget())
					end
				else
					setStatus(walkMsg)
					waitInterruptible(myGen, 5)
				end
			else
				if #missing > 0 then
					setStatus("Missing " .. missing[1])
					waitInterruptible(myGen, 1)
				else
					waitInterruptible(myGen, fireAtTarget())
				end
			end
		end
		stopWalkNow()
		if myGen == Runtime.HuntGen then
			Runtime.HuntTask = nil
		end
	end)
end

local function runEquipBestProbe()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local eggAction = remotes and remotes:FindFirstChild("EggAction")
	if eggAction == nil or not eggAction:IsA("RemoteEvent") then
		setPetStatus(getPetCapText() .. " | EggAction missing")
		return
	end
	local ok, err = pcall(function()
		eggAction:FireServer("EquipBest")
	end)
	if ok then
		setPetStatus(getPetCapText() .. " | Fired EquipBest")
	else
		warn("HuntHub EquipBest failed: " .. tostring(err))
		setPetStatus("EquipBest error")
	end
end

local function startEquipBestLoop()
	Runtime.PetGen = Runtime.PetGen + 1
	local myGen = Runtime.PetGen
	cancelThread(Runtime.PetTask)
	Runtime.PetTask = nil
	if not State.AutoEquipBest or Runtime.Unloaded then
		setPetStatus("Off | " .. getPetCapText())
		return
	end
	Runtime.PetTask = task.spawn(function()
		runEquipBestProbe()
		local remaining = clampNumber(State.EquipBestInterval, 10, 300, Defaults.EquipBestInterval)
		while not Runtime.Unloaded and myGen == Runtime.PetGen and State.AutoEquipBest do
			setPetStatus(string.format("%s | Next EquipBest in %ds", getPetCapText(), math.ceil(remaining)))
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
	stopWalkNow()
	cancelThread(Runtime.HuntTask)
	cancelThread(Runtime.PetTask)
	Runtime.HuntTask = nil
	Runtime.PetTask = nil
	Runtime.ListenersBound = false
	table.clear(Runtime.PendingIds)
	table.clear(Runtime.SkipIds)
	table.clear(Runtime.Remotes)
	table.clear(Runtime.SharedCache)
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
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local luckyRemote = remotes and remotes:FindFirstChild("LuckyTypeSwitch")
		if luckyRemote ~= nil and luckyRemote:IsA("RemoteEvent") then
			local ok, err = pcall(function()
				luckyRemote:FireServer(State.LuckySwitch)
			end)
			if not ok then
				warn("HuntHub LuckyTypeSwitch failed: " .. tostring(err))
			end
		end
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
Runtime.Elements.PetStatusLabel = PetsTab:CreateLabel("Pets: Off")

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
SettingsTab:CreateLabel("Batch 2 Complete | Hunt + Eggs + Lucky + EquipBest")

local weConn = ReplicatedStorage:GetAttributeChangedSignal(getWorldEventAttrName()):Connect(function()
	if not Runtime.Unloaded then
		refreshLimitSummary()
	end
end)
table.insert(Runtime.Connections, weConn)

task.spawn(refreshLimitSummary)

local cfgOk, cfgErr = pcall(function()
	Rayfield:LoadConfiguration()
end)
if not cfgOk then
	warn("HuntHub LoadConfiguration failed: " .. tostring(cfgErr))
end