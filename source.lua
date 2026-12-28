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
	AutoType = false,
	AutoTypeDelay = 0.15,
	AutoGoBack = true,
	SkipCutscene = true,
	LuckySwitch = false,
	PauseWorldEvent = true,
	TargetFilter = "All Animals",
	MinTier = "Any",
	ExtraShotDelay = 0.05,
	LegitWalk = true,
	ArriveRadius = 4,
	WalkTimeout = 15,
	AutoCycle = false,
	TrainSeconds = 60,
	HuntSeconds = 60,
	AutoEquipBest = false,
	AntiAfk = false,
}

local HuntModes = { "TypeHunt (Instant)", "TypeHunt (Normal)", "Scope Shot" }
local TargetFilters = { "All Animals", "Non-Rare Only", "Rare Only" }
local MinTiers = {
	"Any",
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

local State = {
	HuntMode = Defaults.HuntMode,
	AutoHunt = Defaults.AutoHunt,
	AutoType = Defaults.AutoType,
	AutoTypeDelay = Defaults.AutoTypeDelay,
	AutoGoBack = Defaults.AutoGoBack,
	SkipCutscene = Defaults.SkipCutscene,
	LuckySwitch = Defaults.LuckySwitch,
	PauseWorldEvent = Defaults.PauseWorldEvent,
	TargetFilter = Defaults.TargetFilter,
	MinTier = Defaults.MinTier,
	ExtraShotDelay = Defaults.ExtraShotDelay,
	LegitWalk = Defaults.LegitWalk,
	ArriveRadius = Defaults.ArriveRadius,
	WalkTimeout = Defaults.WalkTimeout,
	AutoCycle = Defaults.AutoCycle,
	TrainSeconds = Defaults.TrainSeconds,
	HuntSeconds = Defaults.HuntSeconds,
	AutoEquipBest = Defaults.AutoEquipBest,
	AntiAfk = Defaults.AntiAfk,
}

local CONFIG_FOLDER = "HuntHub"
local CONFIG_FILE = "config"
local CONFIG_PATH = CONFIG_FOLDER .. "/" .. CONFIG_FILE .. ".rfld"

local Runtime = {
	Unloaded = false,
	CycleGen = 0,
	HuntGen = 0,
	TypeGen = 0,
	PetGen = 0,
	ResetGen = 0,
	CycleTask = nil,
	HuntTask = nil,
	TypeTask = nil,
	PetTask = nil,
	Walking = false,
	Resetting = false,
	SeatExitAt = 0,
	LastCutsceneSkipAt = 0,
	ShotCutsceneMod = nil,
	ShotCutsceneFailAt = 0,
	SharedCache = {},
	SharedFailAt = {},
	Remotes = {},
	PendingIds = {},
	SkipIds = {},
	TypeSkipWords = {},
	CaughtCount = 0,
	TypeSubmitCount = 0,
	TypeStuckSince = 0,
	NextShotAt = 0,
	ListenersBound = false,
	Connections = {},
	AntiAfkConn = nil,
	ResetArmedUntil = 0,
	LastStatus = "",
	LastLimit = "",
	LastTypeStatus = "",
	LastPetStatus = "",
	LastResetStatus = "",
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

local function setTypeStatus(text)
	safeSetLabel(Runtime.Elements.TypeStatusLabel, "Type: " .. text, "LastTypeStatus")
end

local function setResetStatus(text)
	safeSetLabel(Runtime.Elements.ResetStatusLabel, "Config: " .. text, "LastResetStatus")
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

local function notifyUser(title, content, duration)
	if Runtime.Unloaded or Runtime.Rayfield == nil or type(Runtime.Rayfield.Notify) ~= "function" then
		return
	end
	local ok, err = pcall(function()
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
	if Runtime.Unloaded then
		return
	end
	State.AntiAfk = enabled == true
	if not State.AntiAfk then
		return
	end
	local vuOk, virtualUser = pcall(function()
		return game:GetService("VirtualUser")
	end)
	if not vuOk or virtualUser == nil then
		State.AntiAfk = false
		safeSetElement(Runtime.Elements.AntiAfk, false)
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
			warn("HuntHub AntiAfk error: " .. tostring(err))
		end
	end)
end

local function loadSharedModule(modName)
	local cached = Runtime.SharedCache[modName]
	if type(cached) == "table" then
		return cached
	end
	local now = os.clock()
	local failUntil = Runtime.SharedFailAt[modName]
	if failUntil ~= nil and now < failUntil then
		return nil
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
		Runtime.SharedFailAt[modName] = now + 5
		warn("HuntHub require failed for Shared." .. modName .. ": " .. tostring(result))
		return nil
	end
	Runtime.SharedFailAt[modName] = nil
	Runtime.SharedCache[modName] = result
	return result
end

local function loadShotCutsceneModule()
	if type(Runtime.ShotCutsceneMod) == "table" then
		return Runtime.ShotCutsceneMod
	end
	local now = os.clock()
	if now < Runtime.ShotCutsceneFailAt then
		return nil
	end
	local ps = LocalPlayer:FindFirstChildOfClass("PlayerScripts")
	if ps == nil then
		return nil
	end
	local clientFolder = ps:FindFirstChild("Client")
	local mod = (clientFolder and clientFolder:FindFirstChild("ShotCutscene")) or ps:FindFirstChild("ShotCutscene", true)
	if mod == nil or not mod:IsA("ModuleScript") then
		Runtime.ShotCutsceneFailAt = now + 5
		return nil
	end
	local ok, result = pcall(require, mod)
	if not ok or type(result) ~= "table" then
		Runtime.ShotCutsceneFailAt = now + 5
		warn("HuntHub ShotCutscene require failed: " .. tostring(result))
		return nil
	end
	Runtime.ShotCutsceneFailAt = 0
	Runtime.ShotCutsceneMod = result
	return result
end

local function trySkipCutscene()
	if Runtime.Unloaded then
		return false
	end
	local now = os.clock()
	if now - Runtime.LastCutsceneSkipAt < 0.2 then
		return false
	end
	local quiet = LocalPlayer:GetAttribute("CutsceneQuiet")
	if quiet ~= true and quiet ~= "intro" then
		return false
	end
	local cutscene = loadShotCutsceneModule()
	if cutscene == nil then
		return false
	end
	local playing = false
	if type(cutscene.isPlaying) == "function" then
		local okPlay, resPlay = pcall(cutscene.isPlaying)
		if okPlay and resPlay == true then
			playing = true
		end
	end
	if not playing then
		return false
	end
	if type(cutscene.cancel) == "function" then
		Runtime.LastCutsceneSkipAt = now
		local okCancel, errCancel = pcall(cutscene.cancel)
		if okCancel then
			return true
		end
		warn("HuntHub ShotCutscene cancel failed: " .. tostring(errCancel))
	end
	return false
end

local function syncLuckySwitchRemote(enabled)
	if Runtime.Unloaded then
		return
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local luckyRemote = remotes and remotes:FindFirstChild("LuckyTypeSwitch")
	if luckyRemote ~= nil and luckyRemote.Parent ~= nil and luckyRemote:IsA("RemoteEvent") then
		local ok, err = pcall(function()
			luckyRemote:FireServer(enabled == true)
		end)
		if not ok then
			warn("HuntHub LuckyTypeSwitch failed: " .. tostring(err))
		end
	end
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
	if scopeReach == nil or type(scopeReach.lines) ~= "function" then
		return nil, math.huge, "ScopeReach unavailable"
	end
	local okLines, lines = pcall(scopeReach.lines)
	if not okLines or type(lines) ~= "table" or #lines == 0 then
		return nil, math.huge, "No ScopeZone part"
	end
	local bestPos = nil
	local bestDist = math.huge
	for _, part in ipairs(lines) do
		if typeof(part) == "Instance" and part.Parent ~= nil and part:IsA("BasePart") then
			local linePos = nil
			if type(scopeReach.lineOf) == "function" then
				local okLine, centerPos = pcall(scopeReach.lineOf, part)
				if okLine and typeof(centerPos) == "Vector3" then
					linePos = centerPos
				end
			end
			if linePos == nil then
				linePos = (part.CFrame * CFrame.new(0, part.Size.Y / 2, 0)).Position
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
		return nil, math.huge, "No valid ScopeZone line"
	end
	return bestPos, bestDist, nil
end

local function tryExitSeat(hum)
	if not hum.Sit and hum.SeatPart == nil then
		return true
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
		warn("HuntHub seat exit failed: " .. tostring(err))
		return false
	end
	task.wait(0.2)
	local _, postHum = getCharacterParts()
	if postHum == nil then
		return false
	end
	return not postHum.Sit and postHum.SeatPart == nil
end

local function walkToNearestScopeLine(myGen)
	if LocalPlayer:GetAttribute("AfkTraining") == true then
		return false, "Blocked (AfkTraining active)"
	end
	if LocalPlayer:GetAttribute("TypingHunt") then
		return false, "Paused (TypeHunt active)"
	end
	local initQuiet = LocalPlayer:GetAttribute("CutsceneQuiet")
	if initQuiet == true or initQuiet == "intro" then
		trySkipCutscene()
		return false, "Blocked (cutscene active)"
	end
	local _, initHum, initHrp = getCharacterParts()
	if initHum == nil or initHrp == nil then
		return false, "Character not ready"
	end
	if initHum.Sit or initHum.SeatPart ~= nil then
		if not tryExitSeat(initHum) then
			return false, "Seated; could not exit"
		end
		if Runtime.Unloaded or myGen ~= Runtime.HuntGen or not State.AutoHunt then
			return false, "Walk cancelled"
		end
		_, initHum, initHrp = getCharacterParts()
		if initHum == nil or initHrp == nil then
			return false, "Character lost"
		end
	end
	if initHrp.Anchored then
		return false, "Character anchored"
	end
	local targetPos, initDist, lineErr = getNearestScopeLine(initHrp.Position)
	if targetPos == nil then
		return false, lineErr
	end
	local herd = loadSharedModule("Herd")
	local maxArrive = (herd ~= nil and isFiniteNumber(herd.ShotReach)) and math.max(2, herd.ShotReach - 1) or Defaults.ArriveRadius
	local arriveRadius = math.min(clampNumber(State.ArriveRadius, 2, 12, Defaults.ArriveRadius), maxArrive)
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
	while not Runtime.Unloaded and myGen == Runtime.HuntGen and State.AutoHunt and (State.LegitWalk or State.AutoGoBack) do
		if LocalPlayer:GetAttribute("AfkTraining") == true then
			stopWalkNow()
			return false, "Blocked (AfkTraining active)"
		end
		if LocalPlayer:GetAttribute("TypingHunt") then
			stopWalkNow()
			return false, "Paused (TypeHunt active)"
		end
		local cutsceneQuiet = LocalPlayer:GetAttribute("CutsceneQuiet")
		if cutsceneQuiet == true or cutsceneQuiet == "intro" then
			trySkipCutscene()
			stopWalkNow()
			return false, "Blocked (cutscene active)"
		end
		if State.PauseWorldEvent and isWorldEventActive() then
			stopWalkNow()
			return false, "Paused (WorldEvent active)"
		end
		task.wait(0.25)
		if Runtime.Unloaded or myGen ~= Runtime.HuntGen or not State.AutoHunt then
			stopWalkNow()
			return false, "Walk cancelled"
		end
		local _, hum, hrp = getCharacterParts()
		if hum == nil or hrp == nil then
			Runtime.Walking = false
			return false, "Character lost"
		end
		if hum.Sit or hum.SeatPart ~= nil then
			if not tryExitSeat(hum) then
				stopWalkNow()
				return false, "Seated; walk stopped"
			end
			if Runtime.Unloaded or myGen ~= Runtime.HuntGen or not State.AutoHunt or not (State.LegitWalk or State.AutoGoBack) then
				stopWalkNow()
				return false, "Walk cancelled"
			end
			_, hum, hrp = getCharacterParts()
			if hum == nil or hrp == nil then
				Runtime.Walking = false
				return false, "Character lost"
			end
			local resumeOk, resumeErr = pcall(function()
				hum:MoveTo(targetPos)
			end)
			if not resumeOk then
				warn("HuntHub seat resume MoveTo failed: " .. tostring(resumeErr))
			end
			local seatNow = os.clock()
			lastCheckAt = seatNow
			lastCheckPos = hrp.Position
			lastMoveIssueAt = seatNow
		end
		if hrp.Anchored then
			stopWalkNow()
			return false, "Character anchored"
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
				local dx = targetPos.X - hrp.Position.X
				local dz = targetPos.Z - hrp.Position.Z
				local len = math.sqrt(dx * dx + dz * dz)
				local side = (stuckCount % 2 == 1) and 1 or -1
				local detourPos = targetPos
				if len > 0.01 then
					detourPos = hrp.Position + Vector3.new((-dz / len) * 4 * side, 0, (dx / len) * 4 * side)
				end
				local retryOk, retryErr = pcall(function()
					hum.Jump = true
					hum:MoveTo(detourPos)
				end)
				if not retryOk then
					warn("HuntHub stuck recovery failed: " .. tostring(retryErr))
				end
				task.wait(0.35)
				if Runtime.Unloaded or myGen ~= Runtime.HuntGen or not State.AutoHunt or not (State.LegitWalk or State.AutoGoBack) then
					stopWalkNow()
					return false, "Walk cancelled"
				end
				local _, rHum, rHrp = getCharacterParts()
				if rHum ~= nil and rHrp ~= nil then
					local resumeOk, resumeErr = pcall(function()
						rHum:MoveTo(targetPos)
					end)
					if not resumeOk then
						warn("HuntHub detour resume failed: " .. tostring(resumeErr))
					end
					lastCheckPos = rHrp.Position
				end
				local postNow = os.clock()
				lastCheckAt = postNow
				lastMoveIssueAt = postNow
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
	local requiredShared = { "Herd", "ScopeReach", "Eggs" }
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
		local requiredRemotes = { "HerdShoot" }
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
			local zoomCap = ReplicatedStorage:GetAttribute("ZoomCap")
			local effectiveZoom = zoomVal
			local capped = false
			if isFiniteNumber(zoomCap) and zoomCap < effectiveZoom then
				effectiveZoom = zoomCap
				capped = true
			end
			table.insert(parts, string.format(capped and "Zoom=%.2f (cap)" or "Zoom=%.2f", effectiveZoom))
			if type(scopeReach.edge) == "function" then
				local eOk, edgeVal = pcall(scopeReach.edge, effectiveZoom)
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
	local requiredRemotes = { "HerdShoot", "HerdKill", "HerdRefused" }
	if State.HuntMode ~= "TypeHunt (Instant)" then
		table.insert(requiredRemotes, "ShotFx")
	end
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

local function resolveTierFromLabel(rawText)
	if type(rawText) ~= "string" or rawText == "" then
		return nil
	end
	local cleaned = string.gsub(rawText, "<[^>]->", "")
	cleaned = string.match(cleaned, "^%s*(.-)%s*$")
	if cleaned == nil or cleaned == "" then
		return nil
	end
	local eggs = loadSharedModule("Eggs")
	if eggs == nil or type(eggs.TierRank) ~= "table" then
		return nil
	end
	if eggs.TierRank[cleaned] ~= nil then
		return cleaned
	end
	local lowerCleaned = string.lower(cleaned)
	if type(eggs.TierShown) == "table" then
		for tierKey, shownText in pairs(eggs.TierShown) do
			if type(shownText) == "string" and string.lower(shownText) == lowerCleaned and eggs.TierRank[tierKey] ~= nil then
				return tierKey
			end
		end
	end
	for tierKey in pairs(eggs.TierRank) do
		if type(tierKey) == "string" and string.lower(tierKey) == lowerCleaned then
			return tierKey
		end
	end
	return nil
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
	for _, sg in ipairs(playerGui:GetChildren()) do
		if sg:IsA("ScreenGui") and sg.Enabled then
			local lens = sg:FindFirstChild("Lens", true)
			local box = sg:FindFirstChildWhichIsA("TextBox", true)
			if lens ~= nil and lens:IsA("GuiObject") and box ~= nil and box:IsA("TextBox") then
				return sg, lens, box
			end
		end
	end
	if direct ~= nil and direct:IsA("ScreenGui") then
		return direct, nil, nil
	end
	return nil, nil, nil
end

local function findBestLensWord(lens)
	local eggs = loadSharedModule("Eggs")
	local tierRankTable = (eggs ~= nil and type(eggs.TierRank) == "table") and eggs.TierRank or nil
	local minRank = 0
	if State.MinTier ~= "Any" then
		if tierRankTable == nil then
			return nil, nil, "Shared.Eggs.TierRank missing"
		end
		minRank = tierRankTable[State.MinTier]
		if not isFiniteNumber(minRank) then
			return nil, nil, "Invalid MinTier"
		end
	end
	local bestWord = nil
	local bestTier = nil
	local bestRank = -1
	local bestIsCurrent = false
	local bestLen = math.huge
	local now = os.clock()
	local ignoreWords = {
		LIVE = true,
		CONNECTED = true,
		TYPE = true,
		LEAVE = true,
		ENTER = true,
		SEARCHING = true,
	}
	for _, inst in ipairs(lens:GetDescendants()) do
		if not inst:IsA("TextLabel") then
			continue
		end
		if not isGuiChainVisible(inst, lens) then
			continue
		end
		local raw = inst.Text
		if type(raw) ~= "string" or raw == "" then
			continue
		end
		local stripped = string.gsub(raw, "<[^>]->", "")
		stripped = string.match(stripped, "^%s*(.-)%s*$") or ""
		if stripped == "" or string.find(stripped, "\240\159\148\146", 1, true) ~= nil then
			continue
		end
		if resolveTierFromLabel(stripped) ~= nil then
			continue
		end
		if string.find(stripped, "[^A-Za-z]") ~= nil then
			continue
		end
		local word = string.upper(stripped)
		if ignoreWords[word] then
			continue
		end
		local len = #word
		if len < 3 or len > 15 then
			continue
		end
		local skipUntil = Runtime.TypeSkipWords[word]
		if skipUntil ~= nil and now < skipUntil then
			continue
		end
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
		if State.MinTier ~= "Any" and (tier == nil or rank < minRank) then
			continue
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
			bestRank = rank
			bestIsCurrent = isCurrent
			bestLen = len
		end
	end
	if bestWord == nil then
		return nil, nil, "No unlocked word"
	end
	return bestWord, bestTier, nil
end

local function submitWordToTypeHunt(myGen, gui, lens, box, word)
	if box.TextEditable and not box:IsFocused() then
		pcall(function()
			box:CaptureFocus()
		end)
		task.wait(0.03)
		if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not State.AutoType then
			return false, "cancelled"
		end
	end
	if box.Text ~= "" then
		local clrOk, clrErr = pcall(function()
			box.Text = ""
		end)
		if not clrOk then
			warn("HuntHub TextBox clear failed: " .. tostring(clrErr))
			return false, "clear failed"
		end
		task.wait(0.03)
		if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not State.AutoType then
			return false, "cancelled"
		end
		if gui.Parent == nil or not gui.Enabled or lens.Parent == nil then
			return false, "session closed"
		end
	end
	local setOk, setErr = pcall(function()
		box.Text = word
	end)
	if not setOk then
		warn("HuntHub TextBox set failed: " .. tostring(setErr))
		return false, "set failed"
	end
	task.wait(0.05)
	if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not State.AutoType then
		return false, "cancelled"
	end
	if gui.Parent == nil or not gui.Enabled or lens.Parent == nil then
		return false, "session closed"
	end
	if not lens.Visible or box.Text == "" then
		return true, "autoenter"
	end
	if box.TextEditable then
		pcall(function()
			box:ReleaseFocus(true)
		end)
		task.wait(0.08)
		if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not State.AutoType then
			return false, "cancelled"
		end
		if gui.Parent == nil or not gui.Enabled or lens.Parent == nil or not lens.Visible or box.Text == "" then
			return true, "submitted"
		end
	end
	if type(firesignal) == "function" then
		pcall(firesignal, box.FocusLost, true)
		task.wait(0.08)
		if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not State.AutoType then
			return false, "cancelled"
		end
		if gui.Parent == nil or not gui.Enabled or lens.Parent == nil or not lens.Visible or box.Text == "" then
			return true, "firesignal"
		end
	end
	local vimOk, vim = pcall(function()
		return game:GetService("VirtualInputManager")
	end)
	if vimOk and vim ~= nil then
		pcall(function()
			if box.TextEditable and not box:IsFocused() then
				box:CaptureFocus()
			end
			vim:SendKeyEvent(true, Enum.KeyCode.Return, false, game)
			task.wait(0.02)
			vim:SendKeyEvent(false, Enum.KeyCode.Return, false, game)
		end)
		task.wait(0.1)
		if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not State.AutoType then
			return false, "cancelled"
		end
		if gui.Parent == nil or not gui.Enabled or lens.Parent == nil or not lens.Visible or box.Text == "" then
			return true, "return"
		end
	end
	return false, "unaccepted"
end

local function triggerLeaveTypeHunt(gui)
	if gui == nil or gui.Parent == nil then
		return false, "TypeHunt GUI missing"
	end
	local leaveBtn = nil
	for _, child in ipairs(gui:GetChildren()) do
		if child:IsA("GuiButton") then
			local lbl = child:FindFirstChildWhichIsA("TextLabel", true)
			if lbl ~= nil and lbl.Text == "LEAVE" then
				leaveBtn = child
				break
			end
		end
	end
	if leaveBtn == nil then
		return false, "LEAVE button missing"
	end
	if type(firesignal) == "function" then
		local ok, err = pcall(firesignal, leaveBtn.Activated)
		if ok then
			return true, "Triggered LEAVE"
		end
		warn("HuntHub LEAVE firesignal failed: " .. tostring(err))
		return false, "LEAVE firesignal error"
	end
	return false, "firesignal unavailable; tap LEAVE"
end

local function startAutoTypeLoop()
	Runtime.TypeGen = Runtime.TypeGen + 1
	local myGen = Runtime.TypeGen
	Runtime.TypeStuckSince = 0
	cancelThread(Runtime.TypeTask)
	Runtime.TypeTask = nil
	if not State.AutoType or Runtime.Unloaded then
		setTypeStatus("Off")
		return
	end
	Runtime.TypeTask = task.spawn(function()
		while not Runtime.Unloaded and myGen == Runtime.TypeGen and State.AutoType do
			local now = os.clock()
			pruneIdMap(Runtime.TypeSkipWords, now)
			if LocalPlayer:GetAttribute("AfkTraining") == true then
				Runtime.TypeStuckSince = 0
				setTypeStatus("Blocked (AfkTraining active)")
				task.wait(0.5)
			elseif not LocalPlayer:GetAttribute("TypingHunt") then
				Runtime.TypeStuckSince = 0
				setTypeStatus("Waiting for TypeHunt")
				task.wait(0.4)
			else
				local gui, lens, box = getTypeHuntRefs()
				if gui == nil then
					Runtime.TypeStuckSince = 0
					setTypeStatus("TypeHunt GUI loading/closing")
					task.wait(0.3)
				elseif lens == nil or box == nil then
					Runtime.TypeStuckSince = 0
					setTypeStatus("Lens/TextBox missing")
					task.wait(0.4)
				elseif State.PauseWorldEvent and isWorldEventActive() then
					Runtime.TypeStuckSince = 0
					if State.AutoGoBack then
						local left, leaveMsg = triggerLeaveTypeHunt(gui)
						setTypeStatus(left and "WorldEvent -> Left TypeHunt" or ("WorldEvent | " .. leaveMsg))
						task.wait(1)
					else
						setTypeStatus("Paused (WorldEvent active)")
						task.wait(0.5)
					end
				elseif not lens.Visible then
					if Runtime.TypeStuckSince == 0 then
						Runtime.TypeStuckSince = now
					end
					local held = now - Runtime.TypeStuckSince
					if State.AutoGoBack and held >= 10 then
						local left, leaveMsg = triggerLeaveTypeHunt(gui)
						setTypeStatus(left and "Stuck hold -> Left TypeHunt" or ("Stuck | " .. leaveMsg))
						Runtime.TypeStuckSince = 0
						task.wait(1)
					else
						setTypeStatus(string.format("Animating/holding (%.1fs) | Sent: %d", held, Runtime.TypeSubmitCount))
						task.wait(0.2)
					end
				else
					Runtime.TypeStuckSince = 0
					local word, tierText, pickErr = findBestLensWord(lens)
					if word == nil then
						setTypeStatus(string.format("%s | Sent: %d", tostring(pickErr), Runtime.TypeSubmitCount))
						task.wait(0.25)
					else
						local suffix = tierText ~= nil and (" [" .. tierText .. "]") or ""
						setTypeStatus(string.format("Typing %s%s | Sent: %d", word, suffix, Runtime.TypeSubmitCount))
						local accepted, subMsg = submitWordToTypeHunt(myGen, gui, lens, box, word)
						if Runtime.Unloaded or myGen ~= Runtime.TypeGen or not State.AutoType then
							break
						end
						if accepted then
							Runtime.TypeSubmitCount = Runtime.TypeSubmitCount + 1
							setTypeStatus(string.format("Submitted %s | Sent: %d", word, Runtime.TypeSubmitCount))
							local waitSec = math.max(0.05, clampNumber(State.AutoTypeDelay, 0, 1, Defaults.AutoTypeDelay))
							task.wait(waitSec)
						else
							if subMsg ~= "cancelled" then
								Runtime.TypeSkipWords[word] = os.clock() + 1.5
								setTypeStatus(string.format("Skipped %s (%s) | Sent: %d", word, tostring(subMsg), Runtime.TypeSubmitCount))
								task.wait(0.25)
							end
						end
					end
				end
			end
		end
		if myGen == Runtime.TypeGen then
			Runtime.TypeTask = nil
		end
	end)
end

local function matchesTargetFilter(eggs, herd, animalName)
	if State.TargetFilter ~= "All Animals" then
		if herd == nil or type(herd.isRare) ~= "function" then
			return false
		end
		local rareOk, isRare = pcall(herd.isRare, animalName)
		if not rareOk or type(isRare) ~= "boolean" then
			return false
		end
		if State.TargetFilter == "Rare Only" and not isRare then
			return false
		elseif State.TargetFilter == "Non-Rare Only" and isRare then
			return false
		end
	end
	if State.MinTier ~= "Any" then
		if type(eggs.tierOf) ~= "function" or type(eggs.TierRank) ~= "table" then
			return false
		end
		local tierOk, tier = pcall(eggs.tierOf, animalName)
		if not tierOk or type(tier) ~= "string" then
			return false
		end
		local rank = eggs.TierRank[tier]
		local minRank = eggs.TierRank[State.MinTier]
		if not isFiniteNumber(rank) or not isFiniteNumber(minRank) or rank < minRank then
			return false
		end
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
	local herd = loadSharedModule("Herd")
	if eggs == nil or type(eggs.isAnimal) ~= "function" then
		return nil, nil, nil, "Shared.Eggs.isAnimal missing"
	end
	if scopeReach == nil or type(scopeReach.canShoot) ~= "function" then
		return nil, nil, nil, "Shared.ScopeReach.canShoot missing"
	end
	if State.TargetFilter ~= "All Animals" and (herd == nil or type(herd.isRare) ~= "function") then
		return nil, nil, nil, "Shared.Herd.isRare missing"
	end
	if State.MinTier ~= "Any" and (type(eggs.tierOf) ~= "function" or type(eggs.TierRank) ~= "table") then
		return nil, nil, nil, "Shared.Eggs.TierRank missing"
	end
	local _, _, hrp = getCharacterParts()
	local origin = hrp ~= nil and hrp.Position or nil
	local bestModel = nil
	local bestId = nil
	local bestPos = nil
	local bestOdds = -1
	local bestRank = -1
	local bestDist = math.huge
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
		if not matchesTargetFilter(eggs, herd, child.Name) then
			continue
		end
		local pivotOk, pivot = pcall(child.GetPivot, child)
		if not pivotOk then
			continue
		end
		local pos = pivot.Position
		local hitPos = pos
		local hitbox = child:FindFirstChild("Hitbox")
		if hitbox ~= nil and hitbox:IsA("BasePart") then
			local hp = hitbox.Position
			if isFiniteNumber(hp.X) and isFiniteNumber(hp.Y) and isFiniteNumber(hp.Z) then
				hitPos = hp
			end
		end
		if not (isFiniteNumber(hitPos.X) and isFiniteNumber(hitPos.Y) and isFiniteNumber(hitPos.Z)) then
			continue
		end
		if herd ~= nil and isFiniteNumber(herd.LeftX) and math.abs(hitPos.X) > herd.LeftX then
			continue
		end
		local shootOk, canShoot = pcall(scopeReach.canShoot, LocalPlayer, hitPos.Z)
		if not shootOk or canShoot ~= true then
			continue
		end
		local sizeVal = child:GetAttribute("Size") or child:GetAttribute("Scale") or 1
		local mutVal = child:GetAttribute("Mutation")
		local odds = 1
		if herd ~= nil and type(herd.catchOdds) == "function" then
			local okOdds, o = pcall(herd.catchOdds, child.Name, sizeVal, mutVal)
			if okOdds and isFiniteNumber(o) then
				odds = o
			end
		end
		local rank = 0
		if type(eggs.tierOf) == "function" and type(eggs.TierRank) == "table" then
			local okTier, tier = pcall(eggs.tierOf, child.Name)
			if okTier and type(tier) == "string" and isFiniteNumber(eggs.TierRank[tier]) then
				rank = eggs.TierRank[tier]
			end
		end
		local dist = origin ~= nil and xzDistance(origin, hitPos) or math.abs(hitPos.Z)
		local better = false
		if bestModel == nil then
			better = true
		elseif odds > bestOdds then
			better = true
		elseif odds == bestOdds and rank > bestRank then
			better = true
		elseif odds == bestOdds and rank == bestRank and dist < bestDist then
			better = true
		end
		if better then
			bestModel = child
			bestId = herdId
			bestPos = hitPos
			bestOdds = odds
			bestRank = rank
			bestDist = dist
		end
	end
	if bestModel == nil then
		return nil, nil, nil, "No target in reach"
	end
	return bestModel, bestId, bestPos, nil
end

local function fireAtTarget()
	if Runtime.Unloaded or not State.AutoHunt then
		return 0.25
	end
	if LocalPlayer:GetAttribute("AfkTraining") == true then
		setStatus("Blocked (AfkTraining active)")
		return 0.5
	end
	if LocalPlayer:GetAttribute("TypingHunt") then
		setStatus("Paused (TypeHunt active)")
		return 0.5
	end
	local cutsceneQuiet = LocalPlayer:GetAttribute("CutsceneQuiet")
	if cutsceneQuiet == true or cutsceneQuiet == "intro" then
		trySkipCutscene()
		setStatus("Blocked (cutscene active)")
		return 0.5
	end
	if State.PauseWorldEvent and isWorldEventActive() then
		setStatus("Paused (WorldEvent active)")
		return 0.5
	end
	local _, _, hrp = getCharacterParts()
	if hrp == nil then
		setStatus("Character not ready")
		return 0.5
	end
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
	local scopeReach = loadSharedModule("ScopeReach")
	if scopeReach == nil or type(scopeReach.canShoot) ~= "function" then
		setStatus("Missing Shared.ScopeReach.canShoot")
		return 0.5
	end
	local herdShoot = Runtime.Remotes.HerdShoot
	if herdShoot == nil or herdShoot.Parent == nil then
		setStatus("Missing Remotes.HerdShoot")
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
	local shootCheckOk, inReach = pcall(scopeReach.canShoot, LocalPlayer, hitPos.Z)
	if not shootCheckOk or inReach ~= true then
		return 0.05
	end
	local autoMode = State.HuntMode == "TypeHunt (Instant)"
	local useLucky = State.LuckySwitch == true
	if not autoMode then
		local shotFx = Runtime.Remotes.ShotFx
		if shotFx ~= nil and shotFx.Parent ~= nil then
			local fxOk, fxErr = pcall(function()
				shotFx:FireServer(hitPos)
			end)
			if not fxOk then
				warn("HuntHub ShotFx failed: " .. tostring(fxErr))
			end
		end
	end
	local shootOk, shootErr = pcall(function()
		if autoMode then
			herdShoot:FireServer(herdId, false, true)
		else
			herdShoot:FireServer(herdId, useLucky)
		end
	end)
	if not shootOk then
		warn("HuntHub HerdShoot failed: " .. tostring(shootErr))
		setStatus("HerdShoot error: " .. tostring(shootErr))
		return 0.5
	end
	local extra = clampNumber(State.ExtraShotDelay, 0, 2, Defaults.ExtraShotDelay)
	local pendingGap = isFiniteNumber(herd.KillLock) and math.max(3, herd.KillLock) or 4
	Runtime.PendingIds[herdId] = now + pendingGap
	Runtime.NextShotAt = os.clock() + herd.ShotCooldown + 0.05 + extra
	setStatus(string.format("Shot %s%s | Caught: %d", targetModel.Name, (not autoMode and useLucky) and " [Lucky]" or "", Runtime.CaughtCount))
	return 0.05
end

local function waitInterruptible(myGen, seconds)
	local deadline = os.clock() + seconds
	while not Runtime.Unloaded and myGen == Runtime.HuntGen and State.AutoHunt do
		local remaining = deadline - os.clock()
		if remaining <= 0 then
			break
		end
		task.wait(math.min(0.25, remaining))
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
			elseif LocalPlayer:GetAttribute("TypingHunt") then
				stopWalkNow()
				if State.HuntMode == "TypeHunt (Normal)" then
					setStatus(State.AutoType and "In TypeHunt (Auto Type active)" or "In TypeHunt (enable Auto Type)")
				else
					setStatus("Paused (TypeHunt active)")
				end
				waitInterruptible(myGen, 1)
			elseif State.PauseWorldEvent and isWorldEventActive() then
				stopWalkNow()
				setStatus("Paused (WorldEvent active)")
				waitInterruptible(myGen, 1)
			elseif State.HuntMode == "TypeHunt (Normal)" then
				local arrived, walkMsg = walkToNearestScopeLine(myGen)
				if Runtime.Unloaded or myGen ~= Runtime.HuntGen or not State.AutoHunt then
					break
				end
				if arrived then
					setStatus("At ScopeZone | Enter TypeHunt")
					waitInterruptible(myGen, 0.5)
				else
					setStatus(walkMsg)
					if walkMsg == "Walk cancelled" then
						waitInterruptible(myGen, 0.1)
					elseif walkMsg == "Paused (WorldEvent active)" or walkMsg == "Blocked (AfkTraining active)" or walkMsg == "Paused (TypeHunt active)" then
						waitInterruptible(myGen, 1)
					else
						waitInterruptible(myGen, 3)
					end
				end
			else
				if missingRemote ~= nil or Runtime.Remotes.HerdShoot == nil or Runtime.Remotes.HerdShoot.Parent == nil then
					missingRemote = ensureHuntRemotes()
					if missingRemote == nil then
						bindHuntListeners()
					end
				end
				if #missing > 0 then
					missing = probeBatchTwo()
				end
				if missingRemote ~= nil then
					setStatus("Missing " .. missingRemote)
					waitInterruptible(myGen, 1)
				else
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
						if walkMsg == "Walk cancelled" then
							waitInterruptible(myGen, 0.1)
						elseif walkMsg == "Paused (WorldEvent active)" or walkMsg == "Blocked (AfkTraining active)" or walkMsg == "Paused (TypeHunt active)" then
							waitInterruptible(myGen, 1)
						else
							waitInterruptible(myGen, 3)
						end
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

local function getOwnedAfkStation()
	local stations = workspace:FindFirstChild("AfkStations")
	if stations == nil then
		return nil, nil
	end
	for _, model in ipairs(stations:GetChildren()) do
		if model:IsA("Model") and model:GetAttribute("Owner") == LocalPlayer.UserId and model:GetAttribute("Admin") ~= true then
			local origin = model:GetAttribute("Origin")
			if typeof(origin) == "CFrame" then
				return model, origin.Position
			end
			local zone = model:FindFirstChild("Zone")
			if zone ~= nil then
				local p = zone:FindFirstChildWhichIsA("BasePart", true)
				if p ~= nil then
					return model, p.Position
				end
			end
		end
	end
	return nil, nil
end

local function walkToPos(myGen, targetPos, label)
	local _, hum, hrp = getCharacterParts()
	if hum == nil or hrp == nil then
		return false
	end
	if hum.Sit or hum.SeatPart ~= nil then
		if not tryExitSeat(hum) then
			return false
		end
		_, hum, hrp = getCharacterParts()
		if hum == nil or hrp == nil then
			return false
		end
	end
	if hrp.Anchored then
		return false
	end
	local arriveRadius = clampNumber(State.ArriveRadius, 2, 12, Defaults.ArriveRadius)
	if xzDistance(hrp.Position, targetPos) <= arriveRadius then
		return true
	end
	local timeout = clampNumber(State.WalkTimeout, 5, 45, Defaults.WalkTimeout)
	local startedAt = os.clock()
	local lastCheckAt = startedAt
	local lastCheckPos = hrp.Position
	local stuckCount = 0
	Runtime.Walking = true
	pcall(function()
		hum:MoveTo(targetPos)
	end)
	while not Runtime.Unloaded and myGen == Runtime.CycleGen and State.AutoCycle do
		task.wait(0.25)
		if Runtime.Unloaded or myGen ~= Runtime.CycleGen or not State.AutoCycle then
			stopWalkNow()
			return false
		end
		local _, curHum, curHrp = getCharacterParts()
		if curHum == nil or curHrp == nil then
			Runtime.Walking = false
			return false
		end
		if curHum.Sit or curHum.SeatPart ~= nil then
			tryExitSeat(curHum)
			pcall(function()
				curHum:MoveTo(targetPos)
			end)
		end
		local dist = xzDistance(curHrp.Position, targetPos)
		if dist <= arriveRadius then
			stopWalkNow()
			return true
		end
		if os.clock() - startedAt >= timeout then
			stopWalkNow()
			return false
		end
		setStatus(string.format("%s (%.1f studs)", label, dist))
		local now = os.clock()
		if now - lastCheckAt >= 1.0 then
			local moved = xzDistance(curHrp.Position, lastCheckPos)
			lastCheckAt = now
			lastCheckPos = curHrp.Position
			if moved < 0.75 then
				stuckCount = stuckCount + 1
				if stuckCount > 3 then
					stopWalkNow()
					return false
				end
				local dx = targetPos.X - curHrp.Position.X
				local dz = targetPos.Z - curHrp.Position.Z
				local len = math.sqrt(dx * dx + dz * dz)
				local side = (stuckCount % 2 == 1) and 1 or -1
				local detourPos = targetPos
				if len > 0.01 then
					detourPos = curHrp.Position + Vector3.new((-dz / len) * 4 * side, 0, (dx / len) * 4 * side)
				end
				pcall(function()
					curHum.Jump = true
					curHum:MoveTo(detourPos)
				end)
				task.wait(0.35)
				local _, rHum = getCharacterParts()
				if rHum ~= nil then
					pcall(function()
						rHum:MoveTo(targetPos)
					end)
				end
			else
				stuckCount = 0
			end
		end
	end
	stopWalkNow()
	return false
end

local function triggerAfkBoost2x()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = pg and pg:FindFirstChild("AfkStation")
	if gui and gui:IsA("ScreenGui") and gui.Enabled then
		for _, child in ipairs(gui:GetChildren()) do
			if child.Name == "Tap" then
				local btn = child:FindFirstChild("Button")
				if btn and btn:IsA("GuiButton") and type(firesignal) == "function" then
					pcall(firesignal, btn.Activated)
					return true
				end
			end
		end
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local afkBoost = remotes and remotes:FindFirstChild("AfkBoost")
	if afkBoost and afkBoost:IsA("RemoteEvent") then
		local ok = pcall(function()
			afkBoost:FireServer()
		end)
		return ok
	end
	return false
end

local function leaveAfkStation()
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = pg and pg:FindFirstChild("AfkStation")
	if gui and gui:IsA("ScreenGui") and gui.Enabled then
		local bottom = gui:FindFirstChild("Bottom")
		local leaveBtn = bottom and bottom:FindFirstChild("Leave")
		if leaveBtn and leaveBtn:IsA("GuiButton") and type(firesignal) == "function" then
			pcall(firesignal, leaveBtn.Activated)
			return
		end
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local afkLeave = remotes and remotes:FindFirstChild("AfkLeave")
	if afkLeave and afkLeave:IsA("RemoteEvent") then
		pcall(function()
			afkLeave:FireServer()
		end)
	end
end

local function startAutoCycleLoop()
	Runtime.CycleGen = Runtime.CycleGen + 1
	local myGen = Runtime.CycleGen
	stopWalkNow()
	cancelThread(Runtime.CycleTask)
	Runtime.CycleTask = nil
	if not State.AutoCycle or Runtime.Unloaded then
		State.AutoHunt = false
		startAutoHuntLoop()
		setStatus("Idle")
		return
	end
	Runtime.CycleTask = task.spawn(function()
		while not Runtime.Unloaded and myGen == Runtime.CycleGen and State.AutoCycle do
			State.AutoHunt = false
			startAutoHuntLoop()
			local station, stationPos = getOwnedAfkStation()
			if station == nil or stationPos == nil then
				setStatus("No owned AfkStation found")
				task.wait(2)
			else
				walkToPos(myGen, stationPos, "Walking to AfkStation")
				local trainEnd = os.clock() + clampNumber(State.TrainSeconds, 5, 600, Defaults.TrainSeconds)
				while not Runtime.Unloaded and myGen == Runtime.CycleGen and State.AutoCycle and os.clock() < trainEnd do
					triggerAfkBoost2x()
					setStatus(string.format("Training at bench (%ds left)", math.max(0, math.ceil(trainEnd - os.clock()))))
					task.wait(0.5)
				end
			end
			if Runtime.Unloaded or myGen ~= Runtime.CycleGen or not State.AutoCycle then
				break
			end
			leaveAfkStation()
			task.wait(0.5)
			State.AutoHunt = true
			startAutoHuntLoop()
			local huntEnd = os.clock() + clampNumber(State.HuntSeconds, 5, 600, Defaults.HuntSeconds)
			while not Runtime.Unloaded and myGen == Runtime.CycleGen and State.AutoCycle and os.clock() < huntEnd do
				task.wait(0.5)
			end
			State.AutoHunt = false
			startAutoHuntLoop()
		end
		if myGen == Runtime.CycleGen then
			Runtime.CycleTask = nil
		end
	end)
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
		local remaining = 60
		while not Runtime.Unloaded and myGen == Runtime.PetGen and State.AutoEquipBest do
			setPetStatus(string.format("%s | Next EquipBest in %ds", getPetCapText(), remaining))
			task.wait(1)
			if Runtime.Unloaded or myGen ~= Runtime.PetGen or not State.AutoEquipBest then
				break
			end
			remaining = remaining - 1
			if remaining <= 0 then
				runEquipBestProbe()
				remaining = 60
			end
		end
		if myGen == Runtime.PetGen then
			Runtime.PetTask = nil
		end
	end)
end

local function clearSavedConfigFile()
	if type(isfile) == "function" and type(delfile) == "function" then
		local checkOk, exists = pcall(isfile, CONFIG_PATH)
		if checkOk and exists then
			local delOk, delErr = pcall(delfile, CONFIG_PATH)
			if delOk then
				return "cleared"
			end
			warn("HuntHub config delete failed: " .. tostring(delErr))
		end
	end
	if Runtime.Rayfield ~= nil and type(Runtime.Rayfield.SaveConfiguration) == "function" then
		local saveOk, saveErr = pcall(function()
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
	Runtime.ResetArmedUntil = 0
	Runtime.Resetting = true
	for key, val in pairs(Defaults) do
		State[key] = val
	end
	table.clear(Runtime.PendingIds)
	table.clear(Runtime.SkipIds)
	table.clear(Runtime.TypeSkipWords)
	Runtime.TypeStuckSince = 0
	Runtime.NextShotAt = 0
	local el = Runtime.Elements
	safeSetElement(el.HuntMode, { Defaults.HuntMode })
	safeSetElement(el.AutoHunt, Defaults.AutoHunt)
	safeSetElement(el.AutoType, Defaults.AutoType)
	safeSetElement(el.AutoTypeDelay, Defaults.AutoTypeDelay)
	safeSetElement(el.AutoGoBack, Defaults.AutoGoBack)
	safeSetElement(el.SkipCutscene, Defaults.SkipCutscene)
	safeSetElement(el.LuckySwitch, Defaults.LuckySwitch)
	safeSetElement(el.PauseWorldEvent, Defaults.PauseWorldEvent)
	safeSetElement(el.TargetFilter, { Defaults.TargetFilter })
	safeSetElement(el.MinTier, { Defaults.MinTier })
	safeSetElement(el.ExtraShotDelay, Defaults.ExtraShotDelay)
	safeSetElement(el.LegitWalk, Defaults.LegitWalk)
	safeSetElement(el.ArriveRadius, Defaults.ArriveRadius)
	safeSetElement(el.WalkTimeout, Defaults.WalkTimeout)
	safeSetElement(el.AutoCycle, Defaults.AutoCycle)
	safeSetElement(el.TrainSeconds, Defaults.TrainSeconds)
	safeSetElement(el.HuntSeconds, Defaults.HuntSeconds)
	safeSetElement(el.AutoEquipBest, Defaults.AutoEquipBest)
	safeSetElement(el.AntiAfk, Defaults.AntiAfk)
	Runtime.Resetting = false
	if prevLucky ~= Defaults.LuckySwitch then
		syncLuckySwitchRemote(Defaults.LuckySwitch)
	end
	setAntiAfk(Defaults.AntiAfk)
	startAutoCycleLoop()
	startAutoHuntLoop()
	startAutoTypeLoop()
	startEquipBestLoop()
	local diskResult = clearSavedConfigFile()
	local msg = "Reset to defaults (memory only)"
	if diskResult == "cleared" then
		msg = "Reset to defaults (saved file cleared)"
	elseif diskResult == "saved" then
		msg = "Reset to defaults (overwritten on disk)"
	end
	setResetStatus(msg)
	setStatus("Idle")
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
	Runtime.ResetArmedUntil = now + 5
	notifyUser("Confirm Reset", "Tap Reset Config again within 5s.", 5)
	task.spawn(function()
		while not Runtime.Unloaded and myResetGen == Runtime.ResetGen do
			local left = Runtime.ResetArmedUntil - os.clock()
			if left <= 0 then
				Runtime.ResetArmedUntil = 0
				setResetStatus("Ready")
				break
			end
			setResetStatus(string.format("Tap Reset again within %ds", math.ceil(left)))
			task.wait(math.min(0.25, left))
		end
	end)
end

local function cleanup()
	if Runtime.Unloaded then
		return
	end
	Runtime.Unloaded = true
	Runtime.CycleGen = Runtime.CycleGen + 1
	Runtime.HuntGen = Runtime.HuntGen + 1
	Runtime.TypeGen = Runtime.TypeGen + 1
	Runtime.PetGen = Runtime.PetGen + 1
	Runtime.ResetGen = Runtime.ResetGen + 1
	Runtime.ResetArmedUntil = 0
	Runtime.Resetting = false
	Runtime.TypeStuckSince = 0
	stopWalkNow()
	cancelThread(Runtime.CycleTask)
	cancelThread(Runtime.HuntTask)
	cancelThread(Runtime.TypeTask)
	cancelThread(Runtime.PetTask)
	Runtime.CycleTask = nil
	Runtime.HuntTask = nil
	Runtime.TypeTask = nil
	Runtime.PetTask = nil
	Runtime.ListenersBound = false
	Runtime.ShotCutsceneMod = nil
	Runtime.ShotCutsceneFailAt = 0
	table.clear(Runtime.PendingIds)
	table.clear(Runtime.SkipIds)
	table.clear(Runtime.TypeSkipWords)
	table.clear(Runtime.Remotes)
	table.clear(Runtime.SharedCache)
	table.clear(Runtime.SharedFailAt)
	table.clear(Runtime.Elements)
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
	LoadingSubtitle = "Hunt + Pets",
	ShowText = "Hunt Hub",
	DisableRayfieldPrompts = false,
	DisableBuildWarnings = true,
	ConfigurationSaving = {
		Enabled = true,
		FolderName = CONFIG_FOLDER,
		FileName = CONFIG_FILE,
	},
	KeySystem = false,
})

local HuntTab = Window:CreateTab("Hunt", 0)
local PetsTab = Window:CreateTab("Pets", 0)
local SettingsTab = Window:CreateTab("Settings", 0)

HuntTab:CreateSection("Status")
Runtime.Elements.StatusLabel = HuntTab:CreateLabel("Status: Idle")
Runtime.Elements.LimitLabel = HuntTab:CreateLabel("Limits: Checking Shared modules...")

HuntTab:CreateSection("Targeting & Firing")
Runtime.Elements.HuntMode = HuntTab:CreateDropdown({
	Name = "Hunt Mode",
	Options = HuntModes,
	CurrentOption = { State.HuntMode },
	MultipleOptions = false,
	Flag = "HuntMode",
	Callback = function(option)
		if Runtime.Resetting then
			return
		end
		State.HuntMode = validateChoice(option, HuntModes, Defaults.HuntMode)
		if State.AutoHunt then
			startAutoHuntLoop()
		end
	end,
})

Runtime.Elements.AutoCycle = HuntTab:CreateToggle({
	Name = "Auto Cycle (Train + Hunt)",
	CurrentValue = State.AutoCycle,
	Flag = "AutoCycle",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.AutoCycle = value == true
		startAutoCycleLoop()
	end,
})

Runtime.Elements.TrainSeconds = HuntTab:CreateSlider({
	Name = "Train Seconds",
	Range = { 5, 600 },
	Increment = 5,
	Suffix = "s",
	CurrentValue = State.TrainSeconds,
	Flag = "TrainSeconds",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.TrainSeconds = clampNumber(value, 5, 600, Defaults.TrainSeconds)
	end,
})

Runtime.Elements.HuntSeconds = HuntTab:CreateSlider({
	Name = "Hunt Seconds",
	Range = { 5, 600 },
	Increment = 5,
	Suffix = "s",
	CurrentValue = State.HuntSeconds,
	Flag = "HuntSeconds",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.HuntSeconds = clampNumber(value, 5, 600, Defaults.HuntSeconds)
	end,
})

Runtime.Elements.AutoHunt = HuntTab:CreateToggle({
	Name = "Auto Hunt",
	CurrentValue = State.AutoHunt,
	Flag = "AutoHunt",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.AutoHunt = value == true
		startAutoHuntLoop()
	end,
})

Runtime.Elements.SkipCutscene = HuntTab:CreateToggle({
	Name = "Skip Shot Cutscene",
	CurrentValue = State.SkipCutscene,
	Flag = "SkipCutscene",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.SkipCutscene = value == true
		if State.SkipCutscene then
			task.spawn(trySkipCutscene)
		end
	end,
})

Runtime.Elements.LuckySwitch = HuntTab:CreateToggle({
	Name = "Use Lucky Type Switch",
	CurrentValue = State.LuckySwitch,
	Flag = "LuckySwitch",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.LuckySwitch = value == true
		syncLuckySwitchRemote(State.LuckySwitch)
	end,
})

Runtime.Elements.PauseWorldEvent = HuntTab:CreateToggle({
	Name = "Pause During World Event",
	CurrentValue = State.PauseWorldEvent,
	Flag = "PauseWorldEvent",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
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
		if Runtime.Resetting then
			return
		end
		State.TargetFilter = validateChoice(option, TargetFilters, Defaults.TargetFilter)
	end,
})

Runtime.Elements.MinTier = HuntTab:CreateDropdown({
	Name = "Min Tier",
	Options = MinTiers,
	CurrentOption = { State.MinTier },
	MultipleOptions = false,
	Flag = "MinTier",
	Callback = function(option)
		if Runtime.Resetting then
			return
		end
		State.MinTier = validateChoice(option, MinTiers, Defaults.MinTier)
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
		if Runtime.Resetting then
			return
		end
		State.ExtraShotDelay = clampNumber(value, 0, 2, Defaults.ExtraShotDelay)
	end,
})

HuntTab:CreateSection("Movement (Legit Walk Only)")
Runtime.Elements.LegitWalk = HuntTab:CreateToggle({
	Name = "Legit Walk to Line",
	CurrentValue = State.LegitWalk,
	Flag = "LegitWalk",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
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
		if Runtime.Resetting then
			return
		end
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
		if Runtime.Resetting then
			return
		end
		State.WalkTimeout = clampNumber(value, 5, 45, Defaults.WalkTimeout)
	end,
})

HuntTab:CreateSection("TypeHunt Loop")
Runtime.Elements.TypeStatusLabel = HuntTab:CreateLabel("Type: Off")

Runtime.Elements.AutoType = HuntTab:CreateToggle({
	Name = "Auto Type",
	CurrentValue = State.AutoType,
	Flag = "AutoType",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.AutoType = value == true
		startAutoTypeLoop()
	end,
})

Runtime.Elements.AutoTypeDelay = HuntTab:CreateSlider({
	Name = "Type Loop Delay",
	Range = { 0, 1 },
	Increment = 0.05,
	Suffix = "s",
	CurrentValue = State.AutoTypeDelay,
	Flag = "AutoTypeDelay",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.AutoTypeDelay = clampNumber(value, 0, 1, Defaults.AutoTypeDelay)
	end,
})

Runtime.Elements.AutoGoBack = HuntTab:CreateToggle({
	Name = "Auto Go Back",
	CurrentValue = State.AutoGoBack,
	Flag = "AutoGoBack",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.AutoGoBack = value == true
		if not State.AutoGoBack then
			Runtime.TypeStuckSince = 0
		end
	end,
})

PetsTab:CreateSection("Auto Equip Best")
Runtime.Elements.PetStatusLabel = PetsTab:CreateLabel("Pets: Off")

Runtime.Elements.AutoEquipBest = PetsTab:CreateToggle({
	Name = "Auto Equip Best",
	CurrentValue = State.AutoEquipBest,
	Flag = "AutoEquipBest",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		State.AutoEquipBest = value == true
		startEquipBestLoop()
	end,
})

SettingsTab:CreateSection("Safety")
Runtime.Elements.AntiAfk = SettingsTab:CreateToggle({
	Name = "Anti-AFK",
	CurrentValue = State.AntiAfk,
	Flag = "AntiAfk",
	Callback = function(value)
		if Runtime.Resetting then
			return
		end
		setAntiAfk(value == true)
	end,
})

SettingsTab:CreateSection("Config")
Runtime.Elements.ResetStatusLabel = SettingsTab:CreateLabel("Config: Ready")
SettingsTab:CreateButton({
	Name = "Reset Config (Tap Twice)",
	Callback = function()
		handleResetButton()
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
SettingsTab:CreateLabel("Hunt Hub Rewrite | Hunt + Eggs + Lucky + EquipBest + CutsceneSkip")

local weConn = ReplicatedStorage:GetAttributeChangedSignal(getWorldEventAttrName()):Connect(function()
	if not Runtime.Unloaded then
		refreshLimitSummary()
	end
end)
table.insert(Runtime.Connections, weConn)

local zoomCapConn = ReplicatedStorage:GetAttributeChangedSignal("ZoomCap"):Connect(function()
	if not Runtime.Unloaded then
		refreshLimitSummary()
	end
end)
table.insert(Runtime.Connections, zoomCapConn)

local quietConn = LocalPlayer:GetAttributeChangedSignal("CutsceneQuiet"):Connect(function()
	if not Runtime.Unloaded then
		task.spawn(trySkipCutscene)
	end
end)
table.insert(Runtime.Connections, quietConn)

for _, attrName in ipairs({ "ScopeZoom", "FarmLevel", "PassPen" }) do
	local attrConn = LocalPlayer:GetAttributeChangedSignal(attrName):Connect(function()
		if not Runtime.Unloaded then
			refreshLimitSummary()
		end
	end)
	table.insert(Runtime.Connections, attrConn)
end

task.spawn(refreshLimitSummary)

local cfgOk, cfgErr = pcall(function()
	Rayfield:LoadConfiguration()
end)
if not cfgOk then
	warn("HuntHub LoadConfiguration failed: " .. tostring(cfgErr))
end