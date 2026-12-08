-- Silent Soru (auto-activé à l'exécution)

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")
local CollectionService= game:GetService("CollectionService")
local workspace        = game:GetService("Workspace")

local LocalPlayer      = Players.LocalPlayer
local camera           = workspace.CurrentCamera

-- clonefunction is optional depending on the executor; the cloned bound
-- methods only matter where a hook could re-enter them.
local rawClone = (type(clonefunction) == "function") and clonefunction or nil
local function clone(fn)
    return rawClone and rawClone(fn) or fn
end

local WorldToViewportPoint = clone(camera.WorldToViewportPoint)

local FindFirstChild         = clone(game.FindFirstChild)
local FindFirstChildOfClass  = clone(game.FindFirstChildOfClass)
local GetAttribute           = clone(game.GetAttribute)
local GetPlayerFromCharacter = clone(Players.GetPlayerFromCharacter)
local getnamecallmethod      = clone(getnamecallmethod)
local checkcaller            = clone(checkcaller)

local Config = getgenv()

-- Soru owns this switch. With the menu app loaded, Config.SilentAimEnabled
-- belongs to the general aim and must not be flipped just by loading this.
Config.SoruSilentEnabled = Config.SoruSilentEnabled ~= false
Config.FOVRadius         = Config.FOVRadius or 130
Config.MaxDistance       = Config.MaxDistance or 2000
Config.LockedPartName   = Config.LockedPartName or "HumanoidRootPart"
Config.PredictionEnabled= true
Config.PredictionFactor = Config.PredictionFactor or 0.115
Config.SlamFollow       = true
Config.SlamVelThreshold = Config.SlamVelThreshold or -8
Config.SlamLeadMax      = Config.SlamLeadMax or 0.30
Config.GroundSnap       = Config.GroundSnap or 2.5
Config.TargetMode       = Config.TargetMode or "Both"
Config.SilentAimMode    = Config.SilentAimMode or "FOV"

local targetCandidate = nil
-- Private target: the app's heartbeat clears Config.CurrentTarget whenever
-- its own aim is off, so sharing that slot breaks Soru the moment both load.
local currentTarget   = nil
local lastScanAt      = 0
local SCAN_INTERVAL   = 0.05

local pointerPosition = (camera and Vector2.new(
    camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)) or Vector2.new(400, 300)

UserInputService.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        pointerPosition = Vector2.new(input.Position.X, input.Position.Y)
    end
end)

workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    if workspace.CurrentCamera then
        camera = workspace.CurrentCamera
        WorldToViewportPoint = clone(camera.WorldToViewportPoint)
    end
end)

local internalRaycast = false
local groundCache = {}
local groundPruneAt = 0

local raycastExclude
do
    local ok, value = pcall(function() return Enum.RaycastFilterType.Exclude end)
    if not ok or not value then
        ok, value = pcall(function() return Enum.RaycastFilterType.Blacklist end)
    end
    if ok then
        raycastExclude = value
    end
end

local function refreshGroundSample(model, part)
    if not model or not part or not part.Parent then return end
    local entry = groundCache[model]
    local now = os.clock()
    if entry and (now - entry.at) < 0.25 then return end

    local params = RaycastParams.new()
    if raycastExclude then params.FilterType = raycastExclude end
    params.FilterDescendantsInstances = { model }
    params.IgnoreWater = true

    internalRaycast = true
    local ok, hit = pcall(function()
        return workspace:Raycast(part.Position + Vector3.new(0, 4, 0), Vector3.new(0, -320, 0), params)
    end)
    internalRaycast = false

    groundCache[model] = {
        y = (ok and hit) and hit.Position.Y or (part.Position.Y - 3),
        at = now,
    }

    if now > groundPruneAt then
        groundPruneAt = now + 10
        for cached in pairs(groundCache) do
            if typeof(cached) ~= "Instance" or not cached.Parent then
                groundCache[cached] = nil
            end
        end
    end
end

local function cachedGroundY(model, part)
    local entry = model and groundCache[model]
    if entry then return entry.y end
    return part and (part.Position.Y - 3) or nil
end

local function predictPosition(part)
    local pos = part.Position
    local velocity = part.AssemblyLinearVelocity or Vector3.zero
    local factor = Config.PredictionFactor or 0.115
    local character = LocalPlayer.Character
    local hrp = character and FindFirstChild(character, "HumanoidRootPart")
    local close = hrp and (pos - hrp.Position).Magnitude < 25

    if Config.SlamFollow and velocity.Y <= (Config.SlamVelThreshold or -8) then
        local lead = math.clamp(factor * (close and 1.6 or 3.0), 0.06, Config.SlamLeadMax or 0.30)
        local floorY = (cachedGroundY(part.Parent, part) or (pos.Y - 3)) + (Config.GroundSnap or 2.5)
        local projected = pos + Vector3.new(velocity.X * lead * 0.5, velocity.Y * lead, velocity.Z * lead * 0.5)
        if projected.Y < floorY then
            projected = Vector3.new(projected.X, floorY, projected.Z)
        end
        return projected
    end

    if not Config.PredictionEnabled then return pos end
    if close then factor = factor * 0.45 end
    return pos + (velocity * factor)
end

local function isSlamActive(part)
    if not Config.SlamFollow or not part or not part:IsA("BasePart") then return false end
    local velocity = part.AssemblyLinearVelocity
    return velocity ~= nil and velocity.Y <= (Config.SlamVelThreshold or -8)
end

local function worldToScreen(worldPos)
    return WorldToViewportPoint(camera, worldPos)
end

local safeZoneCache, safeZoneCacheAt = nil, 0
local worldOrigin = FindFirstChild(workspace, "_WorldOrigin")
local safeZonesFolder = nil

local function getSafeZones()
    if safeZoneCache and (os.clock() - safeZoneCacheAt) < 5 then
        return safeZoneCache
    end
    local zones = {}
    worldOrigin = worldOrigin or FindFirstChild(workspace, "_WorldOrigin")
    safeZonesFolder = safeZonesFolder or (worldOrigin and FindFirstChild(worldOrigin, "SafeZones"))
    if safeZonesFolder then
        for _, part in ipairs(safeZonesFolder:GetChildren()) do
            if part:IsA("BasePart") then
                local mesh = FindFirstChildOfClass(part, "SpecialMesh")
                local radius = (mesh and mesh.MeshType == Enum.MeshType.Sphere
                    and 0.5 * mesh.Scale.X * math.max(part.Size.X, part.Size.Z))
                    or (0.5 * math.max(part.Size.X, part.Size.Z))
                zones[#zones + 1] = { pos = part.Position, r2 = radius * radius }
            end
        end
    end
    safeZoneCache, safeZoneCacheAt = zones, os.clock()
    return zones
end

local function isInsideSafeZoneGeometry(character)
    local hrp = character and FindFirstChild(character, "HumanoidRootPart")
    if not hrp then return false end
    local p = hrp.Position
    for _, zone in ipairs(getSafeZones()) do
        local dx, dy, dz = p.X - zone.pos.X, p.Y - zone.pos.Y, p.Z - zone.pos.Z
        if (dx * dx + dy * dy + dz * dz) <= zone.r2 then
            return true
        end
    end
    return false
end

local function isInCombat(player, character)
    character = character or (player and player.Character)
    if not player and not character then return false end
    player = player or GetPlayerFromCharacter(Players, character)
    if character and GetAttribute(character, "InCombat") == true then return true end
    if player and FindFirstChild(player, "PvpSessionDirectorComponent") then return true end
    if character then
        local lastHit = GetAttribute(character, "LastDamageTakenAt")
        if type(lastHit) == "number" and (workspace:GetServerTimeNow() - lastHit) < 8 then
            return true
        end
    end
    return false
end

local function isInSafeZone(player, character)
    if not player then return false end
    if GetAttribute(player, "InDangerZone") == true then return false end
    local attr = GetAttribute(player, "InSafeZone")
    if attr == true then return true end
    if attr == nil then
        character = character or player.Character
        if character and isInsideSafeZoneGeometry(character) then return true end
    end
    return false
end

local function isInvalidTarget(part, player)
    if not part or not part.Parent then return true end
    local humanoid = FindFirstChildOfClass(part, "Humanoid")
    if not humanoid or humanoid.Health <= 0 then return true end

    local enemiesFolder = FindFirstChild(workspace, "Enemies")
    if enemiesFolder and part:IsDescendantOf(enemiesFolder) then
        return false
    end
    if not player or player == LocalPlayer then return true end
    if GetAttribute(player, "PvpDisabled") == true then return true end
    if GetAttribute(player, "InCooperativePvEZone") == true then return true end
    if isInSafeZone(player, part) and not isInCombat(player, part) then return true end
    if CollectionService:HasTag(player, "Ally" .. LocalPlayer.Name) then return true end
    if FindFirstChild(LocalPlayer, "PvpSessionDirectorComponent")
        and not FindFirstChild(player, "PvpSessionDirectorComponent") then
        return true
    end
    local localTeam = LocalPlayer.Team
    if localTeam and localTeam.Name == "Marines" and player.Team == localTeam then
        return true
    end
    return false
end

local function isValidTarget(part, referencePosition)
    if not part or not part.Parent then return false end
    local model = part.Parent
    if not model:IsA("Model") then return false end
    local humanoid = FindFirstChildOfClass(model, "Humanoid")
    if not humanoid or humanoid.Health <= 0 then return false end
    if typeof(referencePosition) == "Instance" then referencePosition = referencePosition.Position end
    if typeof(referencePosition) ~= "Vector3" then return false end
    if (referencePosition - part.Position).Magnitude > (Config.MaxDistance or 2000) then return false end
    return not isInvalidTarget(model, GetPlayerFromCharacter(Players, model))
end

local otherPlayers = {}
local enemyModels  = {}
local candidates   = table.create(128)

for _, plr in ipairs(Players:GetPlayers()) do
    if plr ~= LocalPlayer then otherPlayers[#otherPlayers + 1] = plr end
end
Players.PlayerAdded:Connect(function(plr)
    if plr ~= LocalPlayer then otherPlayers[#otherPlayers + 1] = plr end
end)
Players.PlayerRemoving:Connect(function(plr)
    for i = 1, #otherPlayers do
        if otherPlayers[i] == plr then
            table.remove(otherPlayers, i)
            break
        end
    end
end)

local function watchEnemies(folder)
    table.clear(enemyModels)
    for _, child in ipairs(folder:GetChildren()) do
        if child:IsA("Model") then enemyModels[#enemyModels + 1] = child end
    end
    folder.ChildAdded:Connect(function(child)
        if child:IsA("Model") then enemyModels[#enemyModels + 1] = child end
    end)
    folder.ChildRemoved:Connect(function(child)
        for i = 1, #enemyModels do
            if enemyModels[i] == child then
                table.remove(enemyModels, i)
                break
            end
        end
    end)
end

local enemiesRoot = FindFirstChild(workspace, "Enemies")
if enemiesRoot then
    watchEnemies(enemiesRoot)
else
    workspace.ChildAdded:Connect(function(child)
        if child.Name == "Enemies" then watchEnemies(child) end
    end)
end

local function collectCandidates()
    table.clear(candidates)
    local mode = Config.TargetMode or "Both"
    if mode == "Both" or mode == "Players Only" then
        for i = 1, #otherPlayers do
            local character = otherPlayers[i].Character
            if character then candidates[#candidates + 1] = character end
        end
    end
    if mode == "Both" or mode == "Enemies Only" then
        for i = 1, #enemyModels do
            local model = enemyModels[i]
            if model.Parent then candidates[#candidates + 1] = model end
        end
    end
end

local function getTarget(fovCenter)
    if not camera then return nil end
    local bestPart, bestScore = nil, math.huge
    local character = LocalPlayer.Character
    local hrp = character and FindFirstChild(character, "HumanoidRootPart")
    if not hrp then return nil end

    local origin = hrp.Position
    local maxDistSq = (Config.MaxDistance or 2000) ^ 2
    local fovRadius = Config.FOVRadius or 130
    local fovSq = fovRadius * fovRadius
    local lockedName = Config.LockedPartName or "HumanoidRootPart"
    local cx, cy = fovCenter.X, fovCenter.Y

    collectCandidates()
    for i = 1, #candidates do
        local model = candidates[i]
        local part = FindFirstChild(model, lockedName)
            or FindFirstChild(model, "HumanoidRootPart")
            or FindFirstChild(model, "Head")
        if part then
            local pos = part.Position
            local dx, dy, dz = pos.X - origin.X, pos.Y - origin.Y, pos.Z - origin.Z
            local worldDistSq = dx * dx + dy * dy + dz * dz
            if worldDistSq <= maxDistSq then
                local screen, onScreen = worldToScreen(pos)
                if onScreen and screen.Z > 0 then
                    local sx, sy = screen.X - cx, screen.Y - cy
                    local screenDistSq = sx * sx + sy * sy
                    if screenDistSq <= fovSq then
                        local player = GetPlayerFromCharacter(Players, model)
                        if not isInvalidTarget(model, player) then
                            local score = (math.sqrt(screenDistSq) * 0.7) + (math.sqrt(worldDistSq) * 0.02 * 0.3)
                            if score < bestScore then
                                bestScore = score
                                bestPart = part
                            end
                        end
                    end
                end
            end
        end
    end
    return bestPart
end

local function isSoruCaller()
    if type(getcallingscript) == "function" then
        local ok, caller = pcall(getcallingscript)
        if ok and caller and caller.Name == "Soru" then return true end
    end
    if debug and type(debug.info) == "function" then
        local ok, src = pcall(debug.info, 3, "s")
        if ok and type(src) == "string" and src:find("Soru", 1, true) then return true end
    end
    return false
end

local originalNamecall
local originalIndex
local localMouse = LocalPlayer and LocalPlayer:GetMouse()

originalNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
    if checkcaller() or internalRaycast then
        return originalNamecall(self, ...)
    end
    if not Config.SoruSilentEnabled then
        return originalNamecall(self, ...)
    end

    local method = getnamecallmethod()

    if Config.SoruSilentEnabled then
        local target = currentTarget
        if target and target.Parent then
            local isSoruHumanoidInvoke = (method == "InvokeServer" and self and self.Parent and tostring(self.Parent) == "Humanoid")
            local isSoruCommE = (method == "FireServer" and self and self.Name == "CommE" and select(1, ...) == "Soru")

            if isSoruHumanoidInvoke or isSoruCommE then
                local args = {...}
                local aimPosition = nil
                local rewrote = false
                for i = 1, #args do
                    local arg = args[i]
                    local argType = typeof(arg)
                    if argType == "Vector3" then
                        aimPosition = aimPosition or predictPosition(target)
                        args[i] = aimPosition
                        rewrote = true
                    elseif argType == "CFrame" then
                        aimPosition = aimPosition or predictPosition(target)
                        args[i] = CFrame.lookAt(arg.Position, aimPosition)
                        rewrote = true
                    end
                end
                if rewrote then
                    return originalNamecall(self, table.unpack(args))
                end
            end
        end
    end

    return originalNamecall(self, ...)
end))

if localMouse then
    originalIndex = hookmetamethod(game, "__index", newcclosure(function(t, k)
        if not checkcaller() and t == localMouse and Config.SoruSilentEnabled then
            local target = currentTarget
            if target and target.Parent and isSoruCaller() then
                if k == "Hit" then
                    return CFrame.new(predictPosition(target))
                elseif k == "Target" then
                    return target
                end
            end
        end
        return originalIndex(t, k)
    end))
end

local function heartbeatTick()
    if not Config.SoruSilentEnabled then
        currentTarget = nil
        targetCandidate = nil
        return
    end

    local character = LocalPlayer.Character
    local myPart = character and (FindFirstChild(character, "HumanoidRootPart") or FindFirstChild(character, "Torso"))
    if not myPart then
        currentTarget = nil
        targetCandidate = nil
        return
    end

    local now = os.clock()
    local myPos = myPart.Position
    local keepSlamLock = isSlamActive(targetCandidate) and isValidTarget(targetCandidate, myPos)

    if not keepSlamLock and (not isValidTarget(targetCandidate, myPos) or (now - lastScanAt) >= SCAN_INTERVAL) then
        lastScanAt = now
        local mode = Config.SilentAimMode
        if (mode == "360°" or mode == "180°") and camera then
            local maxDistance = Config.MaxDistance or 2000
            local maxDistSq = maxDistance * maxDistance
            local bestDistSq = math.huge
            local lookVector = camera.CFrame.LookVector
            local camPos = camera.CFrame.Position
            collectCandidates()

            for i = 1, #candidates do
                local model = candidates[i]
                if model ~= character then
                    local part = FindFirstChild(model, "HumanoidRootPart") or FindFirstChild(model, "Head")
                    if part then
                        local p = part.Position
                        local dx, dy, dz = p.X - myPos.X, p.Y - myPos.Y, p.Z - myPos.Z
                        local distSq = dx * dx + dy * dy + dz * dz
                        if distSq <= maxDistSq and distSq < bestDistSq then
                            if mode ~= "180°" or lookVector:Dot((p - camPos).Unit) > 0 then
                                if not isInvalidTarget(model, GetPlayerFromCharacter(Players, model)) then
                                    bestDistSq = distSq
                                    targetCandidate = part
                                end
                            end
                        end
                    end
                end
            end
        else
            targetCandidate = getTarget(pointerPosition)
        end
    end

    if Config.SlamFollow and targetCandidate and targetCandidate:IsA("BasePart") then
        local model = targetCandidate.Parent
        local velocity = targetCandidate.AssemblyLinearVelocity
        if model and velocity and velocity.Y <= (Config.SlamVelThreshold or -8) then
            refreshGroundSample(model, targetCandidate)
        end
    end

    currentTarget = targetCandidate
end

RunService.Heartbeat:Connect(function()
    local ok = pcall(heartbeatTick)
    if not ok then
        currentTarget = nil
        targetCandidate = nil
    end
end)