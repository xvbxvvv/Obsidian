
local repo = 'https://raw.githubusercontent.com/xvbxvvv/Obsidian/189de409147fb647406327322c9695a2cdfbb927/'
local Library = loadstring(game:HttpGet(repo .. 'Library.lua'))()
local ThemeManager = loadstring(game:HttpGet(repo .. 'addons/ThemeManager.lua'))()
local SaveManager = loadstring(game:HttpGet(repo .. 'addons/SaveManager.lua'))()

-- ProggyClean look via the built-in monospace face: Font.new() only accepts
-- a font family, never a raw .ttf asset, so the embedded payload is gone.

local PROGGY_FACE = Font.fromEnum(Enum.Font.Code)


local Options = Library.Options
local Toggles = Library.Toggles

Library.ForceCheckbox = false
Library.ShowToggleFrameInKeybinds = false

_G.FOVThemeColor = Color3.fromRGB(255, 255, 255)

local Players            = game:GetService("Players")
local UserInputService   = game:GetService("UserInputService")
local RunService         = game:GetService("RunService")
local CollectionService  = game:GetService("CollectionService")
local CoreGui            = game:GetService("CoreGui")
local workspace          = game:GetService("Workspace")

local LocalPlayer        = Players.LocalPlayer
local PlayerGui          = LocalPlayer:FindFirstChildWhichIsA("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 30)

local camera             = workspace.CurrentCamera
local WorldToViewportPoint = clonefunction(camera.WorldToViewportPoint)

local FindFirstChild          = clonefunction(game.FindFirstChild)
local FindFirstChildOfClass   = clonefunction(game.FindFirstChildOfClass)
local GetAttribute            = clonefunction(game.GetAttribute)
local GetPlayerFromCharacter  = clonefunction(Players.GetPlayerFromCharacter)
local getnamecallmethod       = clonefunction(getnamecallmethod)
local checkcaller             = clonefunction(checkcaller)

local Config = getgenv()

Config.FOVRadius          = Config.FOVRadius or 130
Config.MaxDistance        = Config.MaxDistance or 2000
Config.SilentAimEnabled   = false
Config.SoruSilentEnabled  = false
Config.TargetPriority     = Config.TargetPriority or "Nearest"
Config.LockedPlayer       = Config.LockedPlayer
Config.PlayerBlacklist    = Config.PlayerBlacklist or {}
Config.ShowFOV            = false
Config.ShowTracer         = false
Config.CurrentTarget      = nil
Config.FOVPositionMode    = Config.FOVPositionMode or "Middle"
Config.LockedPartName     = Config.LockedPartName or "HumanoidRootPart"
Config.PredictionEnabled  = false
Config.PredictionFactor   = Config.PredictionFactor or 0.115
Config.PredictionMode     = Config.PredictionMode or 'Current'

Config.SlamFollow         = false
Config.SlamVelThreshold   = Config.SlamVelThreshold or -8
Config.SlamLeadMax        = Config.SlamLeadMax or 0.30
Config.GroundSnap         = Config.GroundSnap or 2.5
Config.TargetMode         = Config.TargetMode or "Both"
Config.HitboxEnabled      = false
Config.HitboxSize         = Config.HitboxSize or 15
Config.SilentAimMode      = Config.SilentAimMode or "FOV"
Config.TracerOrigin       = Config.TracerOrigin or "Center"
Config.TracerThickness    = Config.TracerThickness or 1.5
Config.TracerTransparency = Config.TracerTransparency or 1
Config.BlacklistIgnoreM1  = Config.BlacklistIgnoreM1 == true
Config.BlacklistPortalTap = (Config.BlacklistPortalTap ~= false) and true
Config.ReleaseOnGrab      = false
Config.SkillBlacklist     = Config.SkillBlacklist or {
    Melee = {Z = false, X = false, C = false},
    Sword = {Z = false, X = false},
    Gun   = {Z = false, X = false},
    Fruit = {Z = false, X = false, C = false, V = false, F = false},
}

local lastM1At             = 0
local equippedWeaponType   = nil
local m1Held               = false
local M1_RELEASE_WINDOW    = 0.65
local aimBlocked           = false
local SKILL_RELEASE_WINDOW = 0.85
local instantSoruSpam      = false
local soruSpamGuard        = false
local soruCooldown         = 0.05
local targetCandidate      = nil
local lastScanAt           = 0
local SCAN_INTERVAL        = 0.05

local dodgeEnabled         = false
local dodgeInProgress      = false
local dodgeStrength        = 2
local dodgeElapsed         = 0

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MobileAimbotGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = (type(gethui) == "function" and gethui()) or CoreGui or PlayerGui

local fovFrame = Instance.new("Frame")
fovFrame.Name = "FOVCircle"
fovFrame.AnchorPoint = Vector2.new(0.5, 0.5)
fovFrame.BackgroundTransparency = 1
fovFrame.Visible = false
fovFrame.Parent = screenGui

local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(1, 0)
fovCorner.Parent = fovFrame

local fovStroke = Instance.new("UIStroke")
fovStroke.Thickness = 2
fovStroke.Color = _G.FOVThemeColor or Color3.fromRGB(88, 101, 242)
fovStroke.Transparency = 0.2
fovStroke.Parent = fovFrame

local centerDot = Instance.new("Frame")
centerDot.Name = "CenterDot"
centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
centerDot.Position = UDim2.new(0.5, 0, 0.5, 0)
centerDot.BackgroundColor3 = _G.FOVThemeColor or Color3.fromRGB(88, 101, 242)
centerDot.BackgroundTransparency = 0.1
centerDot.Parent = fovFrame

local dotCorner = Instance.new("UICorner")
dotCorner.CornerRadius = UDim.new(1, 0)
dotCorner.Parent = centerDot

local tracerFrame = Instance.new("Frame")
tracerFrame.Name = "AimTracerLine"
tracerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
tracerFrame.BorderSizePixel = 0
tracerFrame.BackgroundColor3 = _G.FOVThemeColor or Color3.fromRGB(88, 101, 242)
tracerFrame.BackgroundTransparency = 0
tracerFrame.ZIndex = 10
tracerFrame.Visible = false
tracerFrame.Parent = screenGui

local pointerPosition = (camera and Vector2.new(
    camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)) or Vector2.new(400, 300)

local function updateFOVPosition(position)

    if not fovFrame or not fovFrame.Visible or not camera then
        return
    end
    local mode = tostring(Config.FOVPositionMode):lower()
    local viewport = camera.ViewportSize
    local pos = ((mode:find("mouse") or mode:find("touch"))
        and (position or pointerPosition))
        or Vector2.new(viewport.X / 2, viewport.Y / 2)
    fovFrame.Position = UDim2.new(0, pos.X, 0, pos.Y)
end

UserInputService.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        pointerPosition = Vector2.new(input.Position.X, input.Position.Y)
        updateFOVPosition(pointerPosition)
    end
end)
UserInputService.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch then
        pointerPosition = Vector2.new(input.Position.X, input.Position.Y)
        updateFOVPosition(pointerPosition)
    end
end)

workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    if workspace.CurrentCamera then
        camera = workspace.CurrentCamera
        WorldToViewportPoint = clonefunction(camera.WorldToViewportPoint)
    end
end)

local function fovFollowsPointer()
    local mode = Config.FOVPositionMode
    return (mode == "Mouse/Touch") or (mode == "Mouse") or (mode == "Touch")
end

local function getFOVCenter()
    if fovFollowsPointer() then
        return pointerPosition
    end
    local size = (camera and camera.ViewportSize) or Vector2.new(800, 600)
    return Vector2.new(size.X * 0.5, size.Y * 0.5)
end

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
    if not model or not part or not part.Parent then
        return
    end
    local entry = groundCache[model]
    local now = os.clock()
    if entry and (now - entry.at) < 0.25 then
        return
    end
    local params = RaycastParams.new()
    if raycastExclude then
        params.FilterType = raycastExclude
    end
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
    if entry then
        return entry.y
    end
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
        local lead = math.clamp(
            factor * (close and 1.6 or 3.0),
            0.06,
            Config.SlamLeadMax or 0.30)
        local floorY = (cachedGroundY(part.Parent, part) or (pos.Y - 3))
            + (Config.GroundSnap or 2.5)
        local projected = pos + Vector3.new(
            velocity.X * lead * 0.5,
            velocity.Y * lead,
            velocity.Z * lead * 0.5)
        if projected.Y < floorY then
            projected = Vector3.new(projected.X, floorY, projected.Z)
        end
        return projected
    end

    if not Config.PredictionEnabled then
        return pos
    end

    if Config.PredictionMode == 'Direct Aim' then
        if velocity.Magnitude > 1.5 then
            local lead = Vector3.new(
                velocity.X * 0.12,
                math.clamp(velocity.Y * 0.05, -3, 3),
                velocity.Z * 0.12)
            if lead.Magnitude > 12 then
                lead = lead.Unit * 12
            end
            return pos + lead
        end
        return pos
    end

    if close then
        factor = factor * 0.45
    end
    return pos + (velocity * factor)
end

local function isBeyondRewriteRadius(point, reference)
    if not reference then
        return true
    end
    return (point - reference).Magnitude >= 14
end

local function shouldRewritePoint(point, reference, targetPart)
    if isBeyondRewriteRadius(point, reference) then
        return true
    end
    return targetPart ~= nil and (point - targetPart.Position).Magnitude <= 8
end

local function isSlamActive(part)
    if not Config.SlamFollow or not part or not part:IsA("BasePart") then
        return false
    end
    local velocity = part.AssemblyLinearVelocity
    return velocity ~= nil and velocity.Y <= (Config.SlamVelThreshold or -8)
end

local function worldToScreen(worldPos)
    local screen, onScreen = WorldToViewportPoint(camera, worldPos)
    return screen, onScreen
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
                zones[#zones + 1] = {pos = part.Position, r2 = radius * radius}
            end
        end
    end
    safeZoneCache, safeZoneCacheAt = zones, os.clock()
    return zones
end

local function isInsideSafeZoneGeometry(character)
    local hrp = character and FindFirstChild(character, "HumanoidRootPart")
    if not hrp then
        return false
    end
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
    if not player and not character then
        return false
    end
    player = player or GetPlayerFromCharacter(Players, character)
    if character and GetAttribute(character, "InCombat") == true then
        return true
    end
    if player and FindFirstChild(player, "PvpSessionDirectorComponent") then
        return true
    end
    if character then
        local lastHit = GetAttribute(character, "LastDamageTakenAt")
        if type(lastHit) == "number" and (workspace:GetServerTimeNow() - lastHit) < 8 then
            return true
        end
    end
    return false
end

local function isInSafeZone(player, character)
    if not player then
        return false
    end
    if GetAttribute(player, "InDangerZone") == true then
        return false
    end
    local attr = GetAttribute(player, "InSafeZone")
    if attr == true then
        return true
    end
    if attr == nil then
        character = character or player.Character
        if character and isInsideSafeZoneGeometry(character) then
            return true
        end
    end
    return false
end

local function isInvalidTarget(part, player, bypassSafeZone)
    if not part or not part.Parent then
        return true
    end
    local humanoid = FindFirstChildOfClass(part, "Humanoid")
    if not humanoid or humanoid.Health <= 0 then
        return true
    end

    local enemiesFolder = FindFirstChild(workspace, "Enemies")
    if enemiesFolder and part:IsDescendantOf(enemiesFolder) then
        return false
    end
    if not player or player == LocalPlayer then
        return true
    end
    if GetAttribute(player, "PvpDisabled") == true then
        return true
    end
    if GetAttribute(player, "InCooperativePvEZone") == true then
        return true
    end
    if isInSafeZone(player, part) and not isInCombat(player, part) then
        return true
    end
    if CollectionService:HasTag(player, "Ally" .. LocalPlayer.Name) then
        return true
    end
    if FindFirstChild(LocalPlayer, "PvpSessionDirectorComponent")
        and not FindFirstChild(player, "PvpSessionDirectorComponent") then
        return true
    end
    if not bypassSafeZone
        and GetAttribute(LocalPlayer, "InSafeZone") == true
        and not isInCombat(LocalPlayer, LocalPlayer.Character) then
        return true
    end
    local localTeam = LocalPlayer.Team
    if localTeam and localTeam.Name == "Marines" and player.Team == localTeam then
        return true
    end
    return false
end

local function isValidTarget(part, referencePosition)
    if not part or not part.Parent then
        return false
    end
    local model = part.Parent
    if not model:IsA("Model") then
        return false
    end
    local humanoid = FindFirstChildOfClass(model, "Humanoid")
    if not humanoid or humanoid.Health <= 0 then
        return false
    end
    if typeof(referencePosition) == "Instance" then
        referencePosition = referencePosition.Position
    end
    if typeof(referencePosition) ~= "Vector3" then
        return false
    end
    if (referencePosition - part.Position).Magnitude > (Config.MaxDistance or 2000) then
        return false
    end
    return not isInvalidTarget(model, GetPlayerFromCharacter(Players, model))
end

local function isPlayerBlacklisted(player)
    if player == nil or Config.PlayerBlacklist == nil then
        return false
    end
    return Config.PlayerBlacklist[player.Name] == true
end

local function facingMe(model, myPos)
    local part = FindFirstChild(model, "HumanoidRootPart") or FindFirstChild(model, "Head")
    if not part then
        return false
    end
    local toMe = myPos - part.Position
    if toMe.Magnitude < 0.01 then
        return true
    end
    return part.CFrame.LookVector:Dot(toMe.Unit) > 0.35
end

local function passesPriorityFilter(model, player, myPos)
    if isPlayerBlacklisted(player) then
        return false
    end
    local priority = Config.TargetPriority or "Nearest"
    if priority == "Lock Player" then
        return Config.LockedPlayer ~= nil
            and Config.LockedPlayer ~= ""
            and Config.LockedPlayer ~= "None"
            and player ~= nil
            and player.Name == Config.LockedPlayer
    end
    if priority == "Looking At Me" then
        return facingMe(model, myPos)
    end
    return true
end

local function priorityRank(model, distanceSq)
    if (Config.TargetPriority or "Nearest") == "Low HP" then
        local humanoid = FindFirstChildOfClass(model, "Humanoid")
        local health = humanoid and humanoid.Health or 1e9
        return health * 1e6 + distanceSq
    end
    return distanceSq
end

local otherPlayers = {}
local enemyModels  = {}
local candidates   = table.create(128)

for _, plr in ipairs(Players:GetPlayers()) do
    if plr ~= LocalPlayer then
        otherPlayers[#otherPlayers + 1] = plr
    end
end
Players.PlayerAdded:Connect(function(plr)
    if plr ~= LocalPlayer then
        otherPlayers[#otherPlayers + 1] = plr
    end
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
        if child:IsA("Model") then
            enemyModels[#enemyModels + 1] = child
        end
    end
    folder.ChildAdded:Connect(function(child)
        if child:IsA("Model") then
            enemyModels[#enemyModels + 1] = child
        end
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
        if child.Name == "Enemies" then
            watchEnemies(child)
        end
    end)
end

local function collectCandidates()
    table.clear(candidates)
    local mode = Config.TargetMode or "Both"
    if mode == "Both" or mode == "Players Only" then
        for i = 1, #otherPlayers do
            local character = otherPlayers[i].Character
            if character then
                candidates[#candidates + 1] = character
            end
        end
    end
    if mode == "Both" or mode == "Enemies Only" then
        for i = 1, #enemyModels do
            local model = enemyModels[i]
            if model.Parent then
                candidates[#candidates + 1] = model
            end
        end
    end
end

local function getTarget(fovCenter)
    if not camera then
        return nil
    end
    local bestPart, bestScore = nil, math.huge
    local character = LocalPlayer.Character
    local hrp = character and FindFirstChild(character, "HumanoidRootPart")
    if not hrp then
        return nil
    end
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
                        if not isInvalidTarget(model, player)
                            and passesPriorityFilter(model, player, origin) then
                            local score = (math.sqrt(screenDistSq) * 0.7)
                                + (math.sqrt(worldDistSq) * 0.02 * 0.3)
                            if (Config.TargetPriority or "Nearest") == "Low HP" then
                                local humanoid = FindFirstChildOfClass(model, "Humanoid")
                                score = (humanoid and humanoid.Health or 1e9) * 1000 + score
                            end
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

local skillKeyFromCode = {
    [Enum.KeyCode.Z] = "Z", [Enum.KeyCode.X] = "X", [Enum.KeyCode.C] = "C",
    [Enum.KeyCode.V] = "V", [Enum.KeyCode.F] = "F",
}
local keyCodeForSkill = {
    Z = Enum.KeyCode.Z, X = Enum.KeyCode.X, C = Enum.KeyCode.C,
    V = Enum.KeyCode.V, F = Enum.KeyCode.F,
}
local skillHeld        = {}
local skillReleasedAt  = {}
local lastSkillAt      = 0

local fightingStyles = {
    combat = true, ["black leg"] = true, electro = true, ["fishman karate"] = true,
    ["dragon claw"] = true, superhuman = true, ["death step"] = true,
    ["sharkman karate"] = true, ["electric claw"] = true, ["dragon talon"] = true,
    godhuman = true, ["sanguine art"] = true,
}

local function getEquippedWeaponType()
    local character = LocalPlayer and LocalPlayer.Character
    if not character then return nil end
    local tool = FindFirstChildOfClass(character, "Tool")
    if not tool then return nil end
    local raw = string.lower(tostring(
        GetAttribute(tool, "WeaponType") or GetAttribute(tool, "Type")
        or GetAttribute(tool, "Category") or ""))
    if raw:find("melee", 1, true) or raw:find("fighting", 1, true) then return "Melee"
    elseif raw:find("sword", 1, true) then return "Sword"
    elseif raw:find("gun", 1, true) then return "Gun"
    elseif raw:find("fruit", 1, true) then return "Fruit" end

    local tip = string.lower(tostring(tool.ToolTip or ""))
    if tip:find("melee", 1, true) or tip:find("fighting style", 1, true) then return "Melee"
    elseif tip:find("sword", 1, true) then return "Sword"
    elseif tip:find("gun", 1, true) then return "Gun"
    elseif tip:find("fruit", 1, true) then return "Fruit" end

    local name = string.lower(tostring(tool.Name or ""))
    if fightingStyles[name] then return "Melee" end
    for style in pairs(fightingStyles) do
        if name:find(style, 1, true) then return "Melee" end
    end
    if name:find("fruit", 1, true) then return "Fruit" end
    return nil
end

local function isTextBoxFocused()
    local ok, focused = pcall(function()
        return UserInputService:GetFocusedTextBox()
    end)
    return ok and focused ~= nil
end

local function bindToolM1(tool)
    pcall(function()
        tool:SetAttribute("__BlacklistBound", true)
    end)
    tool.Activated:Connect(function()
        lastM1At = os.clock()
    end)
end

local function watchCharacterTools(character)
    for _, child in ipairs(character:GetChildren()) do
        if child:IsA("Tool") then
            bindToolM1(child)
        end
    end
    character.ChildAdded:Connect(function(child)
        if child:IsA("Tool") then
            bindToolM1(child)
            equippedWeaponType = getEquippedWeaponType()
        end
    end)
    character.ChildRemoved:Connect(function(child)
        if child:IsA("Tool") then
            equippedWeaponType = getEquippedWeaponType()
        end
    end)
    equippedWeaponType = getEquippedWeaponType()
end
if LocalPlayer then
    if LocalPlayer.Character then
        watchCharacterTools(LocalPlayer.Character)
    end
    LocalPlayer.CharacterAdded:Connect(watchCharacterTools)
end

local function getSkillKeyFromGui(gui)
    local name = string.upper(tostring(gui.Name or ""))
    if keyCodeForSkill[name] then return name end
    if gui.Parent then
        local parentName = string.upper(tostring(gui.Parent.Name or ""))
        if keyCodeForSkill[parentName] then return parentName end
    end
    for _, child in ipairs(gui:GetChildren()) do
        if child:IsA("TextLabel") or child:IsA("TextButton") then
            local text = string.upper(tostring(child.Text or ""):gsub("%s+", ""))
            if keyCodeForSkill[text] then return text end
        end
    end
    return nil
end

local function isSkillGuiAncestor(gui)
    local node = gui.Parent
    while node and node ~= PlayerGui do
        local name = string.lower(tostring(node.Name or ""))
        if name:find("skill", 1, true) or name:find("mobile", 1, true)
            or name:find("ability", 1, true) then
            return true
        end
        node = node.Parent
    end
    return false
end

local portalTapBypass = false
local hookedPortalTapFns = setmetatable({}, { __mode = "k" })

local function isPortalTapClientModule(inst)
    if not inst or not inst:IsA("ModuleScript") or inst.Name ~= "Client" then
        return false
    end
    local tapFolder = inst.Parent
    if not tapFolder or tapFolder.Name ~= "TAP" then
        return false
    end
    local node = tapFolder.Parent
    while node and node ~= PlayerGui do
        if node.Name == "Portal-Portal" then
            return true
        end
        node = node.Parent
    end
    return false
end

local function hookPortalTapModule(inst)
    if not isPortalTapClientModule(inst) then
        return
    end
    local ok, mod = pcall(require, inst)
    if not ok or type(mod) ~= "table" or type(mod.onInput) ~= "function" then
        return
    end
    if hookedPortalTapFns[mod.onInput] then
        return
    end
    local originalOnInput = mod.onInput
    local wrapped
    wrapped = function(...)
        if Config.BlacklistPortalTap == false then
            return originalOnInput(...)
        end
        local token = {}
        portalTapBypass = token
        local gOk, g = pcall(function()
            local rs = game:GetService("ReplicatedStorage")
            local gm = rs and FindFirstChild(rs, "Global")
            return gm and require(gm)
        end)
        if gOk and type(g) == "table" and type(g.updateMouseWrapper) == "function" then
            pcall(g.updateMouseWrapper)
        end
        task.defer(function()
            if portalTapBypass == token then
                portalTapBypass = false
            end
        end)
        local results = table.pack(pcall(originalOnInput, ...))
        if portalTapBypass == token then
            portalTapBypass = false
        end
        if not results[1] then
            error(results[2], 0)
        end
        return table.unpack(results, 2, results.n)
    end
    hookedPortalTapFns[wrapped] = true
    mod.onInput = wrapped
end

local function bindSkillGui(gui)
    hookPortalTapModule(gui)
    if not gui:IsA("GuiObject") then
        return
    end
    local skillKey = getSkillKeyFromGui(gui)
    local lowerName = string.lower(tostring(gui.Name or ""))
    local isAttackButton = not skillKey
        and (lowerName:find("attack", 1, true) or lowerName == "m1" or lowerName == "tap")

    pcall(function()
        gui:SetAttribute("__SkillBlacklistGuiBound", true)
    end)

    if skillKey then
        gui.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch
                or input.UserInputType == Enum.UserInputType.MouseButton1 then
                skillHeld[skillKey] = true
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if skillKey == "Z" then
                    startGrabMonitor(getEquippedToolName())
                end
            end
        end)
        gui.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch
                or input.UserInputType == Enum.UserInputType.MouseButton1 then
                skillHeld[skillKey] = nil
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if skillKey == "Z" then
                    markGrabRelease()
                end
            end
        end)
        if gui:IsA("GuiButton") then
            gui.MouseButton1Down:Connect(function()
                skillHeld[skillKey] = true
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if skillKey == "Z" then
                    startGrabMonitor(getEquippedToolName())
                end
            end)
            gui.MouseButton1Up:Connect(function()
                skillHeld[skillKey] = nil
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if skillKey == "Z" then
                    markGrabRelease()
                end
            end)
            gui.Activated:Connect(function()
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if skillKey == "Z" then
                    markGrabRelease()
                end
            end)
        end
    elseif isAttackButton then
        gui.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch
                or input.UserInputType == Enum.UserInputType.MouseButton1 then
                m1Held = true
                lastM1At = os.clock()
            end
        end)
        gui.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch
                or input.UserInputType == Enum.UserInputType.MouseButton1 then
                m1Held = false
                lastM1At = os.clock()
            end
        end)
        if gui:IsA("GuiButton") then
            gui.Activated:Connect(function()
                lastM1At = os.clock()
            end)
        end
    end
end

if PlayerGui then
    task.spawn(function()
        for _, descendant in ipairs(PlayerGui:GetDescendants()) do
            bindSkillGui(descendant)
        end
        PlayerGui.DescendantAdded:Connect(bindSkillGui)
    end)
end

UserInputService.InputBegan:Connect(function(input)
    if isTextBoxFocused() then
        return
    end
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        m1Held = true
        lastM1At = os.clock()
    else
        local skillKey = skillKeyFromCode[input.KeyCode]
        if skillKey then
            skillHeld[skillKey] = true
            lastSkillAt = os.clock()
            skillReleasedAt[skillKey] = lastSkillAt
            if skillKey == "Z" then
                startGrabMonitor(getEquippedToolName())
            end
        end
    end
end)
UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        m1Held = false
        lastM1At = os.clock()
    else
        local skillKey = skillKeyFromCode[input.KeyCode]
        if skillKey then
            skillHeld[skillKey] = nil
            lastSkillAt = os.clock()
            skillReleasedAt[skillKey] = lastSkillAt
            if skillKey == "Z" then
                markGrabRelease()
            end
        end
    end
end)
pcall(function()
    UserInputService.TouchTapInWorld:Connect(function(_, processedByGui)
        if not processedByGui and not isTextBoxFocused() then
            lastM1At = os.clock()
        end
    end)
end)
pcall(function()
    UserInputService.TouchTap:Connect(function(_, processedByGui)
        if not processedByGui and not isTextBoxFocused() then
            lastM1At = os.clock()
        end
    end)
end)

local function isPortalEquipped()
    local character = LocalPlayer and LocalPlayer.Character
    if not character then return false end
    local tool = FindFirstChildOfClass(character, "Tool")
    return tool ~= nil and tool.Name == "Portal-Portal"
end

local GRAB_RELEASE_TOOLS = {
    ["Shark Anchor"] = "Z",
    ["Cursed Dual Katana"] = "Z",
}
local activeGrabSession = nil

local function refreshRealMouseHit()
    local gOk, g = pcall(function()
        local rs = game:GetService("ReplicatedStorage")
        local gm = rs and FindFirstChild(rs, "Global")
        return gm and require(gm)
    end)
    if gOk and type(g) == "table" and type(g.updateMouseWrapper) == "function" then
        pcall(g.updateMouseWrapper)
    end
end

local function getEquippedToolName()
    local character = LocalPlayer and LocalPlayer.Character
    if not character then return nil end
    local tool = FindFirstChildOfClass(character, "Tool")
    return tool and tool.Name or nil
end

local function startGrabMonitor(toolName)
    if Config.ReleaseOnGrab == false or not Config.SilentAimEnabled then
        return
    end
    if not toolName or not GRAB_RELEASE_TOOLS[toolName] then
        return
    end
    local now = os.clock()
    if activeGrabSession and activeGrabSession.tool == toolName
        and (now - activeGrabSession.startedAt) < 0.2 then
        return
    end

    local character = LocalPlayer and LocalPlayer.Character
    local myHrp = character and FindFirstChild(character, "HumanoidRootPart")
    if not myHrp then
        return
    end
    local myPos = myHrp.Position

    local snapshots = {}
    local function snapshotModel(model)
        if not model or model == character or snapshots[model] then return end
        local hum = FindFirstChildOfClass(model, "Humanoid")
        local hrp = FindFirstChild(model, "HumanoidRootPart")
        if hum and hrp and hum.Health > 0 and (hrp.Position - myPos).Magnitude <= 75 then
            snapshots[model] = { hum = hum, hrp = hrp, hp = hum.Health }
        end
    end

    local currentTarget = Config.CurrentTarget
    if currentTarget and currentTarget.Parent then
        snapshotModel(currentTarget.Parent)
    end
    for i = 1, #candidates do
        snapshotModel(candidates[i])
    end
    local enemiesFolder = FindFirstChild(workspace, "Enemies")
    if enemiesFolder then
        for _, child in ipairs(enemiesFolder:GetChildren()) do
            if child:IsA("Model") then
                snapshotModel(child)
            end
        end
    end
    for i = 1, #otherPlayers do
        local ch = otherPlayers[i].Character
        if ch then snapshotModel(ch) end
    end

    activeGrabSession = {
        tool = toolName,
        startedAt = now,
        releasedAt = nil,
        grabbed = false,
        snapshots = snapshots,
    }
end

local function markGrabRelease()
    if activeGrabSession and not activeGrabSession.releasedAt then
        activeGrabSession.releasedAt = os.clock()
    end
end

local function updateGrabMonitor()
    local session = activeGrabSession
    if not session then
        return
    end
    local now = os.clock()
    local equipped = getEquippedToolName()
    if Config.ReleaseOnGrab == false
        or equipped ~= session.tool
        or (now - session.startedAt) > 3.5
        or (session.releasedAt and (now - session.releasedAt) > 0.9) then
        activeGrabSession = nil
        return
    end

    if session.grabbed then
        return
    end

    local character = LocalPlayer and LocalPlayer.Character
    local myHrp = character and FindFirstChild(character, "HumanoidRootPart")
    if not myHrp then
        return
    end
    local myPos = myHrp.Position

    for model, info in pairs(session.snapshots) do
        if model.Parent and info.hum.Parent and info.hrp.Parent then
            if (info.hrp.Position - myPos).Magnitude <= 65 and info.hum.Health < (info.hp - 0.1) then
                session.grabbed = true
                task.spawn(refreshRealMouseHit)
                return
            end
        end
    end
end

local function isGrabReleaseBypass()
    return Config.ReleaseOnGrab ~= false
        and activeGrabSession ~= nil
        and activeGrabSession.grabbed == true
end

task.spawn(function()
    local rs = game:GetService("ReplicatedStorage")
    local eff = rs and rs:FindFirstChild("Effect")
    local bindable = eff and eff:FindFirstChild("Bindable")
    if bindable and bindable:IsA("BindableEvent") then
        bindable.Event:Connect(function(ev, _, payload)
            if ev ~= "spawn" or not activeGrabSession or activeGrabSession.grabbed then
                return
            end
            if type(payload) == "table" and payload.ID == 3 and type(payload.Chars) == "table" then
                local character = LocalPlayer and LocalPlayer.Character
                local myHrp = character and FindFirstChild(character, "HumanoidRootPart")
                local myPos = myHrp and myHrp.Position
                for _, c in pairs(payload.Chars) do
                    if typeof(c) == "Instance" and c ~= character then
                        local hrp = FindFirstChild(c, "HumanoidRootPart")
                        if not myPos or not hrp or (hrp.Position - myPos).Magnitude <= 75 then
                            activeGrabSession.grabbed = true
                            task.spawn(refreshRealMouseHit)
                            return
                        end
                    end
                end
            end
        end)
    end

    local events = rs and rs:FindFirstChild("Events")
    local activated = events and events:FindFirstChild("ActivatedSkill")
    if activated and activated:IsA("BindableEvent") then
        activated.Event:Connect(function(a1, a2)
            local equipped = getEquippedToolName()
            local expectedKey = equipped and GRAB_RELEASE_TOOLS[equipped]
            if expectedKey and (a1 == expectedKey or a2 == expectedKey) then
                startGrabMonitor(equipped)
            end
        end)
    end
    local deactivated = events and events:FindFirstChild("DeactivatedSkill")
    if deactivated and deactivated:IsA("BindableEvent") then
        deactivated.Event:Connect(function(_, key)
            if activeGrabSession and key == GRAB_RELEASE_TOOLS[activeGrabSession.tool] then
                markGrabRelease()
            end
        end)
    end
end)

local function isAimBlocked()
    if portalTapBypass or isGrabReleaseBypass() then
        return true
    end
    local now = os.clock()
    equippedWeaponType = getEquippedWeaponType()

    if Config.BlacklistIgnoreM1 == true then
        local ok, pressed = pcall(function()
            return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
        end)
        if m1Held or (ok and pressed) or (now - lastM1At) <= M1_RELEASE_WINDOW then
            aimBlocked = true
            return true
        end
    end

    local list = equippedWeaponType and Config.SkillBlacklist and Config.SkillBlacklist[equippedWeaponType]
    if list then
        for skill, enabled in pairs(list) do
            if enabled == true then
                local keyCode = keyCodeForSkill[skill]
                local ok, down = false, false
                if keyCode then
                    ok, down = pcall(function()
                        return UserInputService:IsKeyDown(keyCode)
                    end)
                end
                if skillHeld[skill]
                    or (ok and down)
                    or (skillReleasedAt[skill] and (now - skillReleasedAt[skill]) <= SKILL_RELEASE_WINDOW) then
                    aimBlocked = true
                    return true
                end
            end
        end
    end
    aimBlocked = false
    return false
end

local function isNamecallBlocked(args)
    if portalTapBypass or isGrabReleaseBypass() or aimBlocked then
        return true
    end
    local now = os.clock()

    if Config.BlacklistIgnoreM1 == true then
        if m1Held or ((now - lastM1At) <= M1_RELEASE_WINDOW) then
            return true
        end
        if type(args) == "table" then
            for i = 1, math.min(2, #args) do
                local arg = args[i]
                if arg == "TAP" or arg == "LeftClick" or arg == "M1" or arg == "Attack" then
                    return true
                end
            end
        end
    end

    if Config.BlacklistPortalTap ~= false and isPortalEquipped() and type(args) == "table" then
        for i = 1, math.min(2, #args) do
            local arg = args[i]
            if type(arg) == "string" and string.upper(arg) == "TAP" then
                return true
            end
        end
    end

    local list = equippedWeaponType and Config.SkillBlacklist and Config.SkillBlacklist[equippedWeaponType]
    if list then
        if type(args) == "table" then
            for i = 1, math.min(2, #args) do
                if type(args[i]) == "string" then
                    local upper = string.upper(args[i])
                    if list[upper] == true then
                        return true
                    end
                end
            end
        end
        for skill, enabled in pairs(list) do
            if enabled == true then
                if skillHeld[skill]
                    or (skillReleasedAt[skill] and (now - skillReleasedAt[skill]) <= SKILL_RELEASE_WINDOW) then
                    return true
                end
            end
        end
    end
    return false
end

local function getSoru()
    local character = LocalPlayer.Character
    local soru = character and FindFirstChild(character, "Soru")
    if soru then return soru end
    local chars = FindFirstChild(workspace, "Characters")
    local mine = chars and FindFirstChild(chars, LocalPlayer.Name)
    return mine and FindFirstChild(mine, "Soru")
end

local function setSoruEnabled(soru, state)
    pcall(function() soru.Enabled = state end)
    pcall(function() soru.Disabled = not state end)
end

local function doDodge()

    if not dodgeEnabled or dodgeInProgress or dodgeStrength <= 1 then
        return
    end
    dodgeInProgress = true
    task.spawn(function()
        pcall(function()
            local character = LocalPlayer.Character
            if not character then
                local chars = FindFirstChild(workspace, "Characters")
                character = chars and FindFirstChild(chars, LocalPlayer.Name)
            end
            RunService.Heartbeat:Wait()
            local hrp = character and FindFirstChild(character, "HumanoidRootPart")
            local humanoidCheck = character and FindFirstChildOfClass(character, "Humanoid")
            if not character or not hrp or not humanoidCheck or humanoidCheck.Health <= 0 then
                return
            end
            local flatVel = Vector3.new(hrp.AssemblyLinearVelocity.X, 0, hrp.AssemblyLinearVelocity.Z)
            local direction
            local humanoid = character and FindFirstChildOfClass(character, "Humanoid")
            if flatVel.Magnitude > 5 then
                direction = flatVel.Unit
            elseif humanoid and humanoid.MoveDirection.Magnitude > 0 then

                direction = Vector3.new(humanoid.MoveDirection.X, 0, humanoid.MoveDirection.Z).Unit
            else

                local look = hrp and hrp.CFrame.LookVector
                if look then
                    direction = Vector3.new(look.X, 0, look.Z).Unit
                end
            end
            dodgeElapsed = 0
            while dodgeElapsed < 0.22 do
                local dt = RunService.RenderStepped:Wait()
                local hrpNow = character and FindFirstChild(character, "HumanoidRootPart")
                local humanoidNow = character and FindFirstChildOfClass(character, "Humanoid")
                if not dodgeEnabled or not character.Parent or not hrpNow or not hrpNow.Parent
                    or (humanoidNow and humanoidNow.Health <= 0) then
                    break
                end
                dodgeElapsed = dodgeElapsed + dt
                if direction then
                    character:TranslateBy(direction * ((dodgeStrength - 1) * 120) * dt)
                end
            end
            dodgeInProgress = false
        end)
    end)
end

local originalIndex
local localMouse = LocalPlayer and LocalPlayer:GetMouse()

local function isSoruCaller()
    if type(getcallingscript) == "function" then
        local ok, caller = pcall(getcallingscript)
        if ok and caller and caller.Name == "Soru" then
            return true
        end
    end
    if debug and type(debug.info) == "function" then
        local ok, src = pcall(debug.info, 3, "s")
        if ok and type(src) == "string" and src:find("Soru", 1, true) then
            return true
        end
    end
    return false
end

local skipNamecall = {CommE = true}
local originalNamecall

originalNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
    if checkcaller() then
        return originalNamecall(self, ...)
    end
    if internalRaycast then
        return originalNamecall(self, ...)
    end
    local ahkLive = type(AHK) == "table" and AHK.Enabled == true

    if not Config.SilentAimEnabled and not Config.SoruSilentEnabled and not instantSoruSpam
        and not dodgeEnabled and not ahkLive then
        return originalNamecall(self, ...)
    end

    local method = getnamecallmethod()

    -- one metamethod hook, two jobs: the app's aim rewrites and the AHK engine
    if ahkLive then
        pcall(AHK.observe, method, self, ...)
    end

    if instantSoruSpam and not soruSpamGuard
        and method == "FireServer" and self and self.Name == "CommE"
        and select(1, ...) == "Soru" then
        soruSpamGuard = true
        task.spawn(function()
            local soru = getSoru()
            if soru then
                setSoruEnabled(soru, true)
                task.wait(soruCooldown)
                setSoruEnabled(soru, false)
                task.wait(soruCooldown)
                setSoruEnabled(soru, true)
            end
            soruSpamGuard = false
        end)
    end

    if dodgeEnabled and not dodgeInProgress
        and method == "FireServer" and self and self.Name == "CommE"
        and select(1, ...) == "Dodge" then
        doDodge()
    end

    if Config.SoruSilentEnabled then
        local target = Config.CurrentTarget
        if target and target.Parent and not isAimBlocked() then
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

    if Config.SilentAimEnabled then
        local target = Config.CurrentTarget
        if target and target.Parent then
            if (method == "FireServer" or method == "InvokeServer") and not skipNamecall[self.Name] then
                local args = {...}
                if not isNamecallBlocked(args) then
                    local character = LocalPlayer.Character
                    local hrp = character and FindFirstChild(character, "HumanoidRootPart")
                    local reference = hrp and hrp.Position
                    local aimPosition = nil
                    local rewrote = false

                    for i = 1, #args do
                        local arg = args[i]
                        local argType = typeof(arg)
                        if argType == "Vector3"
                            and shouldRewritePoint(arg, reference, target) then

                            aimPosition = aimPosition or predictPosition(target)
                            args[i] = aimPosition
                            rewrote = true
                        elseif argType == "CFrame"
                            and shouldRewritePoint(arg.Position, reference, target) then
                            aimPosition = aimPosition or predictPosition(target)
                            args[i] = CFrame.lookAt(arg.Position, aimPosition)
                            rewrote = true
                        end
                    end

                    if rewrote then
                        return originalNamecall(self, table.unpack(args))
                    end
                end

            elseif method == "Raycast" and self == workspace then
                if not isAimBlocked() then
                    local origin, direction = ...
                    if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" then
                        local predicted = predictPosition(target)
                        if (predicted - origin).Magnitude > 0.001 then
                            local args = {...}
                            args[2] = (predicted - origin).Unit
                                * math.max(direction.Magnitude, (predicted - origin).Magnitude + 5)
                            return originalNamecall(self, table.unpack(args))
                        end
                    end
                end

            elseif (method == "ScreenPointToRay" or method == "ViewportPointToRay")
                and camera and self == camera then
                if not isAimBlocked() then
                    local camPos = camera.CFrame.Position
                    return Ray.new(camPos, (predictPosition(target) - camPos).Unit * 2000)
                end
            end
        end
    end

    return originalNamecall(self, ...)
end))

if localMouse then
    originalIndex = hookmetamethod(game, "__index", newcclosure(function(t, k)
        if not checkcaller() and t == localMouse and Config.SoruSilentEnabled then
            local target = Config.CurrentTarget
            if target and target.Parent and not isAimBlocked() and isSoruCaller() then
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
    updateGrabMonitor()
    if isAimBlocked() or (not Config.SilentAimEnabled and not Config.SoruSilentEnabled) then
        Config.CurrentTarget = nil
        targetCandidate = nil
        return
    end

    local character = LocalPlayer.Character
    local myPart = character and (FindFirstChild(character, "HumanoidRootPart")
        or FindFirstChild(character, "Torso"))
    if not myPart then
        Config.CurrentTarget = nil
        targetCandidate = nil
        return
    end

    local now = os.clock()
    local myPos = myPart.Position
    local keepSlamLock = isSlamActive(targetCandidate)
        and isValidTarget(targetCandidate, myPos)
    if not keepSlamLock
        and (not isValidTarget(targetCandidate, myPos) or (now - lastScanAt) >= SCAN_INTERVAL) then
        lastScanAt = now
        local mode = Config.SilentAimMode
        if (mode == "360°" or mode == "180°") and camera then
            local maxDistance = Config.MaxDistance or 2000
            local maxDistSq = maxDistance * maxDistance
            local bestDistSq = math.huge
            local bestRank = math.huge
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
                        if distSq <= maxDistSq then
                            if mode ~= "180°" or lookVector:Dot((p - camPos).Unit) > 0 then
                                local player = GetPlayerFromCharacter(Players, model)
                                if not isInvalidTarget(model, player)
                                    and passesPriorityFilter(model, player, myPos) then
                                    local rank = priorityRank(model, distSq)
                                    if rank < bestRank then
                                        bestRank = rank
                                        bestDistSq = distSq
                                        targetCandidate = part
                                    end
                                end
                            end
                        end
                    end
                end
            end
        else

            targetCandidate = getTarget(getFOVCenter())
        end
    end

    if Config.SlamFollow and targetCandidate and targetCandidate:IsA("BasePart") then
        local model = targetCandidate.Parent
        local velocity = targetCandidate.AssemblyLinearVelocity
        if model and velocity and velocity.Y <= (Config.SlamVelThreshold or -8) then
            refreshGroundSample(model, targetCandidate)
        end
    end

    Config.CurrentTarget = targetCandidate
end

RunService.Heartbeat:Connect(function()
    local ok = pcall(heartbeatTick)
    if not ok then
        Config.CurrentTarget = nil
        targetCandidate = nil
    end
end)

RunService.RenderStepped:Connect(function(dt)
    local active = Config.SilentAimEnabled
    if not active then
        if fovFrame and fovFrame.Visible then fovFrame.Visible = false end
        if tracerFrame and tracerFrame.Visible then tracerFrame.Visible = false end
        return
    end

    local target = Config.CurrentTarget

    if fovFrame then
        local showCircle = Config.ShowFOV
            and Config.SilentAimMode ~= "360°"
            and Config.SilentAimMode ~= "180°"
        if fovFrame.Visible ~= showCircle then
            fovFrame.Visible = showCircle
        end
        if showCircle then
            updateFOVPosition(getFOVCenter())
            local diameter = (Config.FOVRadius or 130) * 2
            if fovFrame.AbsoluteSize.X ~= diameter then
                fovFrame.Size = UDim2.fromOffset(diameter, diameter)
            end
        end
    end

    if tracerFrame and camera then
        if Config.ShowTracer and target and target:IsA("BasePart") then
            local screenPos, onScreen = worldToScreen(target.Position)
            if onScreen and screenPos.Z > 0 then
                local originMode = Config.TracerOrigin or "Center"
                local viewport = camera.ViewportSize
                local ox, oy
                if originMode == "Center" then
                    ox, oy = viewport.X * 0.5, viewport.Y * 0.5
                elseif originMode == "Bottom" then
                    ox, oy = viewport.X * 0.5, viewport.Y
                else
                    local character = LocalPlayer.Character
                    local part = (character and character.PrimaryPart)
                        or (character and FindFirstChild(character, "HumanoidRootPart"))
                    if part then
                        local p = worldToScreen(part.Position)
                        ox, oy = p.X, p.Y
                    else
                        ox, oy = viewport.X * 0.5, viewport.Y * 0.5
                    end
                end
                local dx, dy = screenPos.X - ox, screenPos.Y - oy
                local thickness = Config.TracerThickness or 1.5
                tracerFrame.Position = UDim2.fromOffset(
                    (ox + screenPos.X) * 0.5, (oy + screenPos.Y) * 0.5)
                tracerFrame.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy), thickness)
                tracerFrame.Rotation = math.deg(math.atan2(dy, dx))
                tracerFrame.BackgroundTransparency =
                    1 - math.clamp(Config.TracerTransparency or 1, 0, 1)
                if not tracerFrame.Visible then
                    tracerFrame.Visible = true
                end
            elseif tracerFrame.Visible then
                tracerFrame.Visible = false
            end
        elseif tracerFrame.Visible then
            tracerFrame.Visible = false
        end
    end
end)

do

    local Players   = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local RS        = game:GetService("ReplicatedStorage")
    local Workspace = game:GetService("Workspace")

    local lp = Players.LocalPlayer
    local workspace = Workspace

    local mClamp = math.clamp
    local mCos   = math.cos
    local mSin   = math.sin
    local sLower = string.lower
    local sFind  = string.find
    local toStr  = tostring
    local newInst = Instance.new
    local C3     = Color3.fromRGB
    local CF     = CFrame.new
    local tickNow = tick

    local module = {}

    local config = {
        Enabled      = false,
        SpeedMult    = 1.0,
        Highlight    = false,
        DamageRadius = 25,
        FPSCap       = false,
        FPSValue     = 400,
    }

    local function applyFPSCap(target)
        if type(setfpscap) == "function" then
            pcall(setfpscap, target)
        elseif type(set_fps_cap) == "function" then
            pcall(set_fps_cap, target)
        end
    end

    local folder          = nil
    local nodes           = {}
    local angles          = { 0, 120, 240, 60 }
    local connections     = {}
    local enemyHighlights = {}
    local running         = false

    local function isAngelRace()
        local data = lp:FindFirstChild("Data")
        local raceData = data and data:FindFirstChild("Race")
        if raceData and sLower(toStr(raceData.Value)) == "skypiea" then
            return true
        end
        return false
    end

    local function checkActive(char)
        if not char then return false end
        if not isAngelRace() then return false end

        if char:GetAttribute("RaceTransformed") == true then return true end
        if char:GetAttribute("KneelFX") == true or char:GetAttribute("KneelRange") ~= nil then return true end
        if char:GetAttribute("Awakened") == true or char:GetAttribute("RaceAwakened") == true then return true end

        for _, child in ipairs(char:GetChildren()) do
            local n = sLower(child.Name)
            if sFind(n, "v4") or sFind(n, "angelwings") or sFind(n, "skyaura") then
                return true
            end
        end

        local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
        if worldOrigin and (worldOrigin:FindFirstChild("KneelAura") or worldOrigin:FindFirstChild("TrailPart")) then
            return true
        end

        return false
    end

    local function createVortex()
        pcall(function()
            if folder then pcall(function() folder:Destroy() end) end
            nodes = {}

            local inst = newInst("Folder")
            inst.Name = "AngelV4_SkyAura_Vortex"
            inst.Parent = workspace
            folder = inst

            local template = RS:FindFirstChild("FX")
                and RS.FX:FindFirstChild("RaceTransformation")
                and RS.FX.RaceTransformation:FindFirstChild("Effects")
                and RS.FX.RaceTransformation.Effects:FindFirstChild("TrailPart")

            local ribbonsConfig = {
                { radius = 13.0, heightOffset = 2.5,  tiltX = 32,  tiltZ = 0,   speedMult = 0.95,  width = 8.5,  outerWidth = 12.0, lifetime = 0.70 },
                { radius = 16.5, heightOffset = 0.5,  tiltX = -30, tiltZ = 25,  speedMult = -1.1,  width = 9.5,  outerWidth = 14.0, lifetime = 0.65 },
                { radius = 14.0, heightOffset = -1.8, tiltX = 24,  tiltZ = -30, speedMult = 1.15,  width = 8.0,  outerWidth = 11.5, lifetime = 0.62 },
                { radius = 18.5, heightOffset = 1.0,  tiltX = -48, tiltZ = 55,  speedMult = -0.85, width = 10.5, outerWidth = 15.0, lifetime = 0.75 },
            }

            local coreCol  = C3(255, 255, 235)
            local goldCol  = C3(255, 225, 60)
            local amberCol = C3(255, 175, 30)

            for i, cfg in ipairs(ribbonsConfig) do
                local part = template and template:Clone() or newInst("Part")
                part.Name = "SkyAuraPart_" .. i
                part.Transparency = 1
                part.CanCollide = false
                part.CanQuery = false
                part.CanTouch = false
                part.CastShadow = false
                part.Anchored = true
                part.Parent = folder

                local inner = part:FindFirstChild("Inner")
                if inner and inner:IsA("Trail") then
                    inner.Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, coreCol),
                        ColorSequenceKeypoint.new(0.4, goldCol),
                        ColorSequenceKeypoint.new(1, amberCol)
                    })
                    inner.Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, 0.0),
                        NumberSequenceKeypoint.new(0.7, 0.0),
                        NumberSequenceKeypoint.new(1, 0.15)
                    })
                    inner.WidthScale = NumberSequence.new(cfg.width)
                    inner.LightEmission = 1
                    inner.LightInfluence = 0
                    inner.Lifetime = cfg.lifetime
                    inner.MinLength = 0.01
                end

                local outer = part:FindFirstChild("Outer")
                if outer and outer:IsA("Trail") then
                    outer.Color = ColorSequence.new({
                        ColorSequenceKeypoint.new(0, goldCol),
                        ColorSequenceKeypoint.new(1, amberCol)
                    })
                    outer.Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, 0.05),
                        NumberSequenceKeypoint.new(0.7, 0.1),
                        NumberSequenceKeypoint.new(1, 0.35)
                    })
                    outer.WidthScale = NumberSequence.new(cfg.outerWidth)
                    outer.LightEmission = 1
                    outer.LightInfluence = 0
                    outer.Lifetime = cfg.lifetime
                    outer.MinLength = 0.01
                end

                local sparkAtt = newInst("Attachment", part)
                local sparks = newInst("ParticleEmitter", sparkAtt)
                sparks.Name = "Sparks"
                sparks.Texture = "rbxassetid://7216848401"
                sparks.Color = ColorSequence.new(C3(255, 255, 220))
                sparks.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 0),
                    NumberSequenceKeypoint.new(1, 1)
                })
                sparks.Size = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 2.4),
                    NumberSequenceKeypoint.new(1, 0)
                })
                sparks.Lifetime = NumberRange.new(0.25, 0.45)
                sparks.Rate = 75
                sparks.Speed = NumberRange.new(8, 20)
                sparks.LightEmission = 1

                table.insert(nodes, {
                    part = part,
                    inner = inner,
                    outer = outer,
                    sparks = sparks,
                    cfg = cfg,
                })
            end
        end)
    end

    local function setVisible(visible)
        for _, node in ipairs(nodes) do
            if node.inner then node.inner.Enabled = visible end
            if node.outer then node.outer.Enabled = visible end
            if node.sparks then node.sparks.Enabled = visible end
        end
    end

    local function updatePosition(dt)
        local char = lp.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp or #nodes == 0 then return end

        local hrpCF = hrp.CFrame
        local baseSpeed = 820 * config.SpeedMult

        for i, node in ipairs(nodes) do
            local cfg = node.cfg
            angles[i] = (angles[i] + (baseSpeed * cfg.speedMult) * dt) % 360
            local rad = math.rad(angles[i])

            local x = mCos(rad) * cfg.radius
            local z = mSin(rad) * cfg.radius
            local y = cfg.heightOffset + (mSin(rad * 2) * 0.8)

            local targetCF = hrpCF
                * CF(x, y, z)
                * CFrame.Angles(math.rad(cfg.tiltX), rad + math.rad(cfg.tiltZ), 0)

            node.part.CFrame = targetCF
        end
    end

    local function updateDamageTargets(active)
        if not active or not config.Enabled or not config.Highlight then
            for _, hl in pairs(enemyHighlights) do pcall(function() hl:Destroy() end) end
            enemyHighlights = {}
            return
        end

        local char = lp.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if not hrp then return end

        local damageRadius = config.DamageRadius
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= lp and player.Character then
                local enemyChar = player.Character
                local enemyHrp = enemyChar:FindFirstChild("HumanoidRootPart")
                local enemyHum = enemyChar:FindFirstChildOfClass("Humanoid")
                if enemyHrp and enemyHum and enemyHum.Health > 0 then
                    local dist = (enemyHrp.Position - hrp.Position).Magnitude
                    if dist <= damageRadius then
                        if not enemyHighlights[player.Name] then
                            local hl = newInst("Highlight")
                            hl.Name = "AngelV4_SkyAuraTarget"
                            hl.FillColor = C3(255, 225, 60)
                            hl.FillTransparency = 0.6
                            hl.OutlineColor = C3(255, 255, 180)
                            hl.OutlineTransparency = 0.1
                            hl.Adornee = enemyChar
                            hl.Parent = enemyChar
                            enemyHighlights[player.Name] = hl
                        end
                    else
                        if enemyHighlights[player.Name] then
                            pcall(function() enemyHighlights[player.Name]:Destroy() end)
                            enemyHighlights[player.Name] = nil
                        end
                    end
                end
            end
        end
    end

    local function start()
        if running then return end
        running = true

        if config.FPSCap then applyFPSCap(config.FPSValue) end

        createVortex()

        local renderConn = RunService.RenderStepped:Connect(function(dt)
            local char = lp.Character
            local active = config.Enabled and checkActive(char)
            if active then
                setVisible(true)
                updatePosition(dt)
            else
                setVisible(false)
            end
        end)
        table.insert(connections, renderConn)

        local lastCheck = 0
        local heartConn = RunService.Heartbeat:Connect(function()
            local now = tickNow()
            if now - lastCheck >= 0.1 then
                lastCheck = now
                local char = lp.Character
                local active = config.Enabled and checkActive(char)
                updateDamageTargets(active)
            end
        end)
        table.insert(connections, heartConn)

        local charConn = lp.CharacterAdded:Connect(function()
            task.wait(1)
            if config.FPSCap then applyFPSCap(config.FPSValue) end
            if config.Enabled then createVortex() end
        end)
        table.insert(connections, charConn)
    end

    local function stop()
        for _, conn in ipairs(connections) do pcall(function() conn:Disconnect() end) end
        connections = {}
        if folder then pcall(function() folder:Destroy() end); folder = nil end
        for _, hl in pairs(enemyHighlights) do pcall(function() hl:Destroy() end) end
        enemyHighlights = {}
        nodes = {}
        running = false
    end

    function module:SetEnabled(state)
        config.Enabled = (state and true) or false
        if config.Enabled then start() else stop() end
    end

    function module:IsEnabled() return config.Enabled end
    function module:SetSpeedMult(v) config.SpeedMult = mClamp(tonumber(v) or 1, 0.1, 5) end
    function module:SetHighlight(state) config.Highlight = (state and true) or false end
    function module:SetDamageRadius(v) config.DamageRadius = mClamp(tonumber(v) or 25, 5, 200) end
    function module:SetFPSCap(state)
        config.FPSCap = (state and true) or false
        applyFPSCap(config.FPSCap and config.FPSValue or 60)
    end
    function module:SetFPSValue(v)
        config.FPSValue = mClamp(tonumber(v) or 400, 60, 1000)
        if config.FPSCap then applyFPSCap(config.FPSValue) end
    end
    function module:GetConfig() return config end
    function module:Destroy()
        stop()
        applyFPSCap(60)
    end

    function module:Bind(tab)
        if not tab then return end
        local ok, section = pcall(function()
            return tab:CreateSection("Angel V4 Sky Aura", "rbxassetid://10734943777", "Right")
        end)
        if not ok or not section then return end

        section:AddToggle({
            Name = "Unlock 400 FPS", Flag = "SkyAura400FPS", Default = false,
            Callback = function(v) module:SetFPSCap(v) end
        })
        section:AddToggle({
            Name = "Angel V4 Sky Aura", Flag = "SkyAuraToggle", Default = false,
            Callback = function(v) module:SetEnabled(v) end
        })
        section:AddToggle({
            Name = "Highlight Targets", Flag = "SkyAuraHighlight", Default = false,
            Callback = function(v) module:SetHighlight(v) end
        })
        section:AddSlider({
            Name = "Damage Radius", Flag = "SkyAuraRadius",
            Default = 25, Min = 5, Max = 200, Suffix = " studs",
            Callback = function(v) module:SetDamageRadius(v) end
        })
    end

    getgenv().SkyAura = module
    if config.FPSCap then applyFPSCap(config.FPSValue) end
    module:SetEnabled(false)

end

do

    local Players   = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local Workspace = game:GetService("Workspace")

    local lp = Players.LocalPlayer
    local workspace = Workspace
    local camera = Workspace.CurrentCamera

    local mClamp = math.clamp
    local mFloor = math.floor
    local V3     = Vector3.new
    local UDim2_new = UDim2.new
    local CFrame_new = CFrame.new

    local module = {}

    local config = {
        Enabled          = false,
        Resolution       = 0.75,
        CustomFOV        = 80,
        ApplyFOV         = false,
        ToolsEnabled     = true,
        HotbarEnabled    = true,
        BillboardsEnabled = true,
    }

    local cameraConnection = nil
    local originalFOV = (Workspace.CurrentCamera and Workspace.CurrentCamera.FieldOfView) or 70

    local originalMeshScales  = {}
    local originalPartSizes   = {}
    local toolConnections     = {}

    local originalHotbarProps     = {}
    local originalBillboardOffsets = {}

    local RENDER_STEP_NAME = "StretchedScreen"

    local function getStretchFactor()
        if not config.Enabled or config.Resolution <= 0 then
            return 1.0
        end
        return mClamp(1 / config.Resolution, 0.5, 3.0)
    end

    local function updateCamera()
        pcall(function() RunService:UnbindFromRenderStep(RENDER_STEP_NAME) end)
        if cameraConnection then
            cameraConnection:Disconnect()
            cameraConnection = nil
        end

        local currentCam = Workspace.CurrentCamera or camera
        if not currentCam then return end

        if config.Enabled then
            local function applyMatrix()
                local cam = Workspace.CurrentCamera or camera
                if not cam then return end
                cam.CFrame = cam.CFrame * CFrame_new(0, 0, 0, 1, 0, 0, 0, config.Resolution, 0, 0, 0, 1)
                if config.ApplyFOV and config.CustomFOV then
                    cam.FieldOfView = config.CustomFOV
                end
            end
            pcall(function()
                RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 50, applyMatrix)
            end)
        else
            pcall(function() RunService:UnbindFromRenderStep(RENDER_STEP_NAME) end)
            if config.ApplyFOV and currentCam then
                currentCam.FieldOfView = originalFOV
            end
        end
    end

    local function applyToolStretch(obj, factor)
        if obj:IsA("SpecialMesh") then
            if not originalMeshScales[obj] then
                originalMeshScales[obj] = obj.Scale
            end
            local orig = originalMeshScales[obj]
            obj.Scale = V3(orig.X * factor, orig.Y, orig.Z * factor)
        elseif obj:IsA("MeshPart") or obj:IsA("BasePart") then
            if not originalPartSizes[obj] then
                originalPartSizes[obj] = obj.Size
            end
            local orig = originalPartSizes[obj]
            pcall(function()
                obj.Size = V3(orig.X * factor, orig.Y, orig.Z * factor)
            end)
        end
    end

    local function restoreToolPart(obj)
        if obj:IsA("SpecialMesh") and originalMeshScales[obj] then
            obj.Scale = originalMeshScales[obj]
            originalMeshScales[obj] = nil
        elseif (obj:IsA("MeshPart") or obj:IsA("BasePart")) and originalPartSizes[obj] then
            pcall(function()
                obj.Size = originalPartSizes[obj]
                originalPartSizes[obj] = nil
            end)
        end
    end

    local function stretchTool(tool, factor)
        if not tool or not tool:IsA("Tool") then return end
        for _, desc in ipairs(tool:GetDescendants()) do
            applyToolStretch(desc, factor)
        end
        if not toolConnections[tool] then
            toolConnections[tool] = tool.DescendantAdded:Connect(function(desc)
                if config.Enabled and config.ToolsEnabled then
                    task.wait()
                    applyToolStretch(desc, getStretchFactor())
                end
            end)
        end
    end

    local function restoreTool(tool)
        if not tool or not tool:IsA("Tool") then return end
        if toolConnections[tool] then
            toolConnections[tool]:Disconnect()
            toolConnections[tool] = nil
        end
        for _, desc in ipairs(tool:GetDescendants()) do
            restoreToolPart(desc)
        end
    end

    local function updateTools()
        local factor = getStretchFactor()
        local char = lp.Character
        if char then
            local currentTool = char:FindFirstChildOfClass("Tool")
            if currentTool then
                if config.Enabled and config.ToolsEnabled then
                    stretchTool(currentTool, factor)
                else
                    restoreTool(currentTool)
                end
            end
        end

        local currentCam = Workspace.CurrentCamera
        local vm = currentCam and (currentCam:FindFirstChild("Viewmodel")
            or currentCam:FindFirstChild("ViewModel")
            or currentCam:FindFirstChild("Arms"))
        if vm then
            for _, desc in ipairs(vm:GetDescendants()) do
                if config.Enabled and config.ToolsEnabled then
                    applyToolStretch(desc, factor)
                else
                    restoreToolPart(desc)
                end
            end
        end
    end

    local function findHotbars()
        local hotbars = {}
        local playerGui = lp:FindFirstChild("PlayerGui")
        if playerGui then
            local bfBackpack = playerGui:FindFirstChild("Backpack")
            local bfHotbar = bfBackpack and bfBackpack:FindFirstChild("Hotbar")
            if bfHotbar then table.insert(hotbars, bfHotbar) end

            local bfMain = playerGui:FindFirstChild("Main")
            local bfMainHotbar = bfMain and bfMain:FindFirstChild("Hotbar")
            if bfMainHotbar then table.insert(hotbars, bfMainHotbar) end

            for _, gui in ipairs(playerGui:GetChildren()) do
                if gui:IsA("ScreenGui") then
                    for _, desc in ipairs(gui:GetDescendants()) do
                        if (desc:IsA("Frame") or desc:IsA("CanvasGroup")) and (
                            desc.Name == "Hotbar" or
                            desc.Name == "Toolbar" or
                            desc.Name == "InventoryBar" or
                            desc.Name == "ItemBar" or
                            desc.Name == "BackpackBar"
                        ) then
                            table.insert(hotbars, desc)
                        end
                    end
                end
            end
        end

        pcall(function()
            local coreGui = game:GetService("CoreGui")
            local robloxGui = coreGui:FindFirstChild("RobloxGui")
            local coreBackpack = robloxGui and robloxGui:FindFirstChild("Backpack")
            local coreHotbar = coreBackpack and coreBackpack:FindFirstChild("Hotbar")
            if coreHotbar then table.insert(hotbars, coreHotbar) end
        end)

        return hotbars
    end

    local function stretchGuiElement(elem, factor)
        if not elem or not elem:IsA("GuiObject") then return end
        if not originalHotbarProps[elem] then
            originalHotbarProps[elem] = {
                Size = elem.Size,
                Position = elem.Position,
                AnchorPoint = elem.AnchorPoint,
            }
        end
        local orig = originalHotbarProps[elem]
        local origSize = orig.Size
        local origPos = orig.Position
        local anchorX = orig.AnchorPoint.X

        elem.Size = UDim2_new(
            origSize.X.Scale * factor,
            origSize.X.Offset * factor,
            origSize.Y.Scale,
            origSize.Y.Offset
        )

        local diffScale = (factor - 1) * (0.5 - anchorX) * origSize.X.Scale
        local diffOffset = (factor - 1) * (0.5 - anchorX) * origSize.X.Offset
        elem.Position = UDim2_new(
            origPos.X.Scale - diffScale,
            origPos.X.Offset - diffOffset,
            origPos.Y.Scale,
            origPos.Y.Offset
        )
    end

    local function stretchSingleHotbar(hotbar, factor)
        stretchGuiElement(hotbar, factor)

        local container = hotbar:FindFirstChild("Container")
        local target = container or hotbar

        local layout = target:FindFirstChildOfClass("UIListLayout")
        local grid = target:FindFirstChildOfClass("UIGridLayout")

        if grid then
            if not originalHotbarProps[grid] then
                originalHotbarProps[grid] = {
                    CellSize = grid.CellSize,
                    CellPadding = grid.CellPadding,
                    HorizontalAlignment = grid.HorizontalAlignment,
                }
            end
            local orig = originalHotbarProps[grid]
            grid.CellSize = UDim2_new(
                orig.CellSize.X.Scale * factor,
                orig.CellSize.X.Offset * factor,
                orig.CellSize.Y.Scale,
                orig.CellSize.Y.Offset
            )
            grid.CellPadding = UDim2_new(
                orig.CellPadding.X.Scale * factor,
                orig.CellPadding.X.Offset * factor,
                orig.CellPadding.Y.Scale,
                orig.CellPadding.Y.Offset
            )
            grid.HorizontalAlignment = Enum.HorizontalAlignment.Center
        elseif layout then
            if not originalHotbarProps[layout] then
                originalHotbarProps[layout] = {
                    Padding = layout.Padding,
                    HorizontalAlignment = layout.HorizontalAlignment,
                }
            end
            local orig = originalHotbarProps[layout]
            layout.Padding = UDim.new(orig.Padding.Scale * factor, orig.Padding.Offset * factor)
            layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        end

        local slots = {}
        for _, child in ipairs(target:GetChildren()) do
            if child:IsA("GuiObject") and not child:IsA("UILayout") then
                table.insert(slots, child)
            end
        end

        if not grid and not layout and #slots > 0 then
            table.sort(slots, function(a, b)
                local posA = originalHotbarProps[a] and originalHotbarProps[a].Position or a.Position
                local posB = originalHotbarProps[b] and originalHotbarProps[b].Position or b.Position
                return (posA.X.Scale * 10000 + posA.X.Offset) < (posB.X.Scale * 10000 + posB.X.Offset)
            end)

            for _, slot in ipairs(slots) do
                if not originalHotbarProps[slot] then
                    originalHotbarProps[slot] = {
                        Size = slot.Size,
                        Position = slot.Position,
                        AnchorPoint = slot.AnchorPoint,
                        ClipsDescendants = slot.ClipsDescendants,
                    }
                end
            end

            local firstOrigPos = originalHotbarProps[slots[1]].Position
            local lastOrigPos = originalHotbarProps[slots[#slots]].Position
            local lastOrigSize = originalHotbarProps[slots[#slots]].Size

            local totalOrigSpan = (lastOrigPos.X.Offset - firstOrigPos.X.Offset) + lastOrigSize.X.Offset
            local totalOrigCenter = firstOrigPos.X.Offset + 0.5 * totalOrigSpan

            local newTotalSpan = totalOrigSpan * factor
            local newStartOffset = totalOrigCenter - 0.5 * newTotalSpan

            for _, slot in ipairs(slots) do
                local orig = originalHotbarProps[slot]
                local relOffset = orig.Position.X.Offset - firstOrigPos.X.Offset

                slot.Size = UDim2_new(
                    orig.Size.X.Scale,
                    orig.Size.X.Offset * factor,
                    orig.Size.Y.Scale,
                    orig.Size.Y.Offset
                )
                slot.Position = UDim2_new(
                    orig.Position.X.Scale,
                    newStartOffset + relOffset * factor,
                    orig.Position.Y.Scale,
                    orig.Position.Y.Offset
                )
            end
        elseif layout and not grid then
            for _, slot in ipairs(slots) do
                if not originalHotbarProps[slot] then
                    originalHotbarProps[slot] = {
                        Size = slot.Size,
                        Position = slot.Position,
                        AnchorPoint = slot.AnchorPoint,
                        ClipsDescendants = slot.ClipsDescendants,
                    }
                end
                local orig = originalHotbarProps[slot]
                slot.Size = UDim2_new(
                    orig.Size.X.Scale * factor,
                    orig.Size.X.Offset * factor,
                    orig.Size.Y.Scale,
                    orig.Size.Y.Offset
                )
            end
        end

        for _, slot in ipairs(slots) do
            slot.ClipsDescendants = true
            for _, desc in ipairs(slot:GetDescendants()) do
                if desc:IsA("UIAspectRatioConstraint") then
                    if not originalHotbarProps[desc] then
                        originalHotbarProps[desc] = { AspectRatio = desc.AspectRatio }
                    end
                    desc.AspectRatio = originalHotbarProps[desc].AspectRatio * factor
                elseif desc:IsA("ImageLabel") or desc:IsA("ImageButton") then
                    if not originalHotbarProps[desc] then
                        originalHotbarProps[desc] = {
                            Size = desc.Size,
                            Position = desc.Position,
                            AnchorPoint = desc.AnchorPoint,
                            ScaleType = desc.ScaleType,
                        }
                    end
                    desc.ScaleType = Enum.ScaleType.Stretch
                    local orig = originalHotbarProps[desc]
                    if orig.Size.X.Scale > 0 then
                        desc.Size = orig.Size
                        desc.Position = orig.Position
                    else
                        desc.Size = UDim2_new(
                            0,
                            slot.AbsoluteSize.X > 0 and slot.AbsoluteSize.X or orig.Size.X.Offset * factor,
                            orig.Size.Y.Scale,
                            orig.Size.Y.Offset
                        )
                    end
                end
            end
        end
    end

    local function restoreSingleHotbar(hotbar)
        if not hotbar then return end
        if originalHotbarProps[hotbar] then
            hotbar.Size = originalHotbarProps[hotbar].Size
            hotbar.Position = originalHotbarProps[hotbar].Position
            hotbar.AnchorPoint = originalHotbarProps[hotbar].AnchorPoint
            if originalHotbarProps[hotbar].ClipsDescendants ~= nil then
                hotbar.ClipsDescendants = originalHotbarProps[hotbar].ClipsDescendants
            end
            originalHotbarProps[hotbar] = nil
        end

        local container = hotbar:FindFirstChild("Container")
        local target = container or hotbar

        local layout = target:FindFirstChildOfClass("UIListLayout")
        if layout and originalHotbarProps[layout] then
            layout.Padding = originalHotbarProps[layout].Padding
            layout.HorizontalAlignment = originalHotbarProps[layout].HorizontalAlignment
            originalHotbarProps[layout] = nil
        end

        local grid = target:FindFirstChildOfClass("UIGridLayout")
        if grid and originalHotbarProps[grid] then
            grid.CellSize = originalHotbarProps[grid].CellSize
            grid.CellPadding = originalHotbarProps[grid].CellPadding
            grid.HorizontalAlignment = originalHotbarProps[grid].HorizontalAlignment
            originalHotbarProps[grid] = nil
        end

        for _, child in ipairs(target:GetChildren()) do
            if originalHotbarProps[child] then
                child.Size = originalHotbarProps[child].Size
                child.Position = originalHotbarProps[child].Position
                child.AnchorPoint = originalHotbarProps[child].AnchorPoint
                if originalHotbarProps[child].ClipsDescendants ~= nil then
                    child.ClipsDescendants = originalHotbarProps[child].ClipsDescendants
                end
                originalHotbarProps[child] = nil
            end
            for _, desc in ipairs(child:GetDescendants()) do
                if desc:IsA("UIAspectRatioConstraint") and originalHotbarProps[desc] then
                    desc.AspectRatio = originalHotbarProps[desc].AspectRatio
                    originalHotbarProps[desc] = nil
                elseif (desc:IsA("ImageLabel") or desc:IsA("ImageButton")) and originalHotbarProps[desc] then
                    desc.Size = originalHotbarProps[desc].Size
                    desc.Position = originalHotbarProps[desc].Position
                    desc.AnchorPoint = originalHotbarProps[desc].AnchorPoint
                    desc.ScaleType = originalHotbarProps[desc].ScaleType
                    originalHotbarProps[desc] = nil
                end
            end
        end
    end

    local function updateHotbars()
        local factor = getStretchFactor()
        local hotbars = findHotbars()
        for _, hb in ipairs(hotbars) do
            if config.Enabled and config.HotbarEnabled then
                stretchSingleHotbar(hb, factor)
            else
                restoreSingleHotbar(hb)
            end
        end
    end

    local function compensateBillboard(bbg)
        if not bbg:IsA("BillboardGui") then return end
        if not originalBillboardOffsets[bbg] then
            originalBillboardOffsets[bbg] = {
                StudsOffset = bbg.StudsOffset,
                StudsOffsetWorld = bbg.StudsOffsetWorld,
                Size = bbg.Size,
            }
        end
        local orig = originalBillboardOffsets[bbg]
        local compFactor = (config.Enabled and config.Resolution > 0) and (1 / config.Resolution) or 1.0

        pcall(function()
            bbg.StudsOffset = V3(orig.StudsOffset.X, orig.StudsOffset.Y * compFactor, orig.StudsOffset.Z)
            bbg.StudsOffsetWorld = V3(orig.StudsOffsetWorld.X, orig.StudsOffsetWorld.Y * compFactor, orig.StudsOffsetWorld.Z)
            bbg.Size = UDim2_new(orig.Size.X.Scale, orig.Size.X.Offset, orig.Size.Y.Scale * compFactor, mFloor(orig.Size.Y.Offset * compFactor))
        end)
    end

    local function restoreBillboard(bbg)
        if not bbg:IsA("BillboardGui") then return end
        if originalBillboardOffsets[bbg] then
            pcall(function()
                bbg.StudsOffset = originalBillboardOffsets[bbg].StudsOffset
                bbg.StudsOffsetWorld = originalBillboardOffsets[bbg].StudsOffsetWorld
                if originalBillboardOffsets[bbg].Size then
                    bbg.Size = originalBillboardOffsets[bbg].Size
                end
            end)
            originalBillboardOffsets[bbg] = nil
        end
    end

    local function updateAllBillboards()
        local chars = workspace:FindFirstChild("Characters")
        if chars then
            for _, desc in ipairs(chars:GetDescendants()) do
                if desc:IsA("BillboardGui") then
                    if config.Enabled and config.BillboardsEnabled then
                        compensateBillboard(desc)
                    else
                        restoreBillboard(desc)
                    end
                end
            end
        end
        if lp.Character then
            for _, desc in ipairs(lp.Character:GetDescendants()) do
                if desc:IsA("BillboardGui") then
                    if config.Enabled and config.BillboardsEnabled then
                        compensateBillboard(desc)
                    else
                        restoreBillboard(desc)
                    end
                end
            end
        end
        local pGui = lp:FindFirstChild("PlayerGui")
        if pGui then
            for _, desc in ipairs(pGui:GetDescendants()) do
                if desc:IsA("BillboardGui") then
                    if config.Enabled and config.BillboardsEnabled then
                        compensateBillboard(desc)
                    else
                        restoreBillboard(desc)
                    end
                end
            end
        end
    end

    local function syncAll()
        updateCamera()
        updateTools()
        updateHotbars()
        updateAllBillboards()
    end

    local function monitorCharacter(char)
        if not char then return end
        char.ChildAdded:Connect(function(child)
            if child:IsA("Tool") then
                task.wait(0.05)
                if config.Enabled and config.ToolsEnabled then
                    stretchTool(child, getStretchFactor())
                end
            end
        end)
        char.ChildRemoved:Connect(function(child)
            if child:IsA("Tool") then
                restoreTool(child)
            end
        end)
        local currentTool = char:FindFirstChildOfClass("Tool")
        if currentTool and config.Enabled and config.ToolsEnabled then
            task.wait(0.05)
            stretchTool(currentTool, getStretchFactor())
        end
    end

    local function onCharacter(char)
        monitorCharacter(char)
        if config.Enabled then
            task.wait(0.2)
            syncAll()
        end
    end

    if lp.Character then
        task.spawn(onCharacter, lp.Character)
    end
    lp.CharacterAdded:Connect(onCharacter)

    Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
        task.wait(0.05)
        if config.Enabled then
            updateCamera()
        end
    end)

    task.spawn(function()
        local function watchContainer(container)
            if not container then return end
            container.ChildAdded:Connect(function(child)
                if config.Enabled and config.HotbarEnabled and child:IsA("GuiObject") and not child:IsA("UILayout") then
                    task.wait()
                    updateHotbars()
                end
            end)
        end
        local function scanAndHook()
            if config.Enabled and config.HotbarEnabled then
                updateHotbars()
            end
            local hotbars = findHotbars()
            for _, hb in ipairs(hotbars) do
                local c = hb:FindFirstChild("Container") or hb
                watchContainer(c)
            end
        end
        local playerGui = lp:WaitForChild("PlayerGui", 10)
        if playerGui then
            scanAndHook()
            playerGui.ChildAdded:Connect(function()
                task.wait(0.2)
                scanAndHook()
            end)
        end
    end)

    workspace.DescendantAdded:Connect(function(desc)
        if config.Enabled and config.BillboardsEnabled and desc:IsA("BillboardGui") then
            task.wait()
            compensateBillboard(desc)
        end
    end)

    function module:SetEnabled(val)
        config.Enabled = (val and true) or false
        syncAll()
    end

    function module:GetEnabled() return config.Enabled end

    function module:SetResolution(val)
        config.Resolution = mClamp(tonumber(val) or 0.75, 0.40, 1.20)
        syncAll()
    end

    function module:GetResolution() return config.Resolution end

    function module:SetFOV(val)
        config.CustomFOV = mClamp(tonumber(val) or 80, 60, 120)
        if config.Enabled and config.ApplyFOV and Workspace.CurrentCamera then
            Workspace.CurrentCamera.FieldOfView = config.CustomFOV
        end
    end

    function module:SetApplyFOV(val)
        config.ApplyFOV = (val and true) or false
        if config.Enabled and Workspace.CurrentCamera then
            Workspace.CurrentCamera.FieldOfView = config.ApplyFOV and config.CustomFOV or originalFOV
        end
    end

    function module:SetToolsEnabled(val)
        config.ToolsEnabled = (val and true) or false
        updateTools()
    end

    function module:SetHotbarEnabled(val)
        config.HotbarEnabled = (val and true) or false
        updateHotbars()
    end

    function module:SetBillboardsEnabled(val)
        config.BillboardsEnabled = (val and true) or false
        updateAllBillboards()
    end

    function module:Bind(tab)
        if not tab then return end
        local ok, section = pcall(function()
            return tab:CreateSection("Stretched Screen", "rbxassetid://10723346959", "Right")
        end)
        if not ok or not section then return end

        section:AddToggle({
            Name = "Enable Stretched Screen", Flag = "StretchedToggle", Default = false, Keybind = "F4",
            Callback = function(v) module:SetEnabled(v) end
        })
        section:AddSlider({
            Name = "Stretch Ratio", Flag = "StretchedRatio", Default = 0.75, Min = 0.40, Max = 1.20,
            Decimals = 2, Suffix = "x",
            Callback = function(v) module:SetResolution(v) end
        })
        section:AddToggle({
            Name = "Custom FOV", Flag = "StretchedApplyFOV", Default = false,
            Callback = function(v) module:SetApplyFOV(v) end
        })
        section:AddSlider({
            Name = "Field Of View (FOV)", Flag = "StretchedFOV", Default = 80, Min = 60, Max = 120,
            Decimals = 0, Suffix = "°",
            Callback = function(v) module:SetFOV(v) end
        })
    end

    getgenv().Stretched = module
    module:SetEnabled(false)

end

do

    local Players = game:GetService("Players")

    local lp = Players.LocalPlayer

    local module = {}
    local enabled = false
    local version = "V1"

    local function apply()
        local char = lp.Character
        if not char then return end
        local head = char:FindFirstChild("Head")
        if head then
            head.Transparency = 1
            local face = head:FindFirstChild("face")
            if face then face.Transparency = 1 end
        end
        if version == "V2" then
            for _, obj in pairs(char:GetChildren()) do
                if obj:IsA("Accessory") then
                    local handle = obj:FindFirstChild("Handle")
                    if handle then handle.Transparency = 1 end
                end
            end
        end
    end

    local function remove()
        local char = lp.Character
        if not char then return end
        local head = char:FindFirstChild("Head")
        if head then
            head.Transparency = 0
            local face = head:FindFirstChild("face")
            if face then face.Transparency = 0 end
        end
        for _, obj in pairs(char:GetChildren()) do
            if obj:IsA("Accessory") then
                local handle = obj:FindFirstChild("Handle")
                if handle then handle.Transparency = 0 end
            end
        end
    end

    local function onCharacter(char)
        if not char then return end
        task.spawn(function()
            task.wait(0.3)
            if enabled then apply() end
        end)
    end

    lp.CharacterAdded:Connect(onCharacter)
    if lp.Character then onCharacter(lp.Character) end

    function module:SetEnabled(state)
        enabled = (state and true) or false
        if enabled then apply() else remove() end
    end

    function module:SetVersion(v)
        version = (tostring(v):find("V2") and "V2") or "V1"
        if enabled then
            remove()
            apply()
        end
    end

    function module:IsEnabled() return enabled end
    function module:GetVersion() return version end

    function module:Bind(tab)
        if not tab then return end
        local ok, section = pcall(function()
            return tab:CreateSection("Fake Headless", "rbxassetid://10723346959", "Right")
        end)
        if not ok or not section then return end

        section:AddToggle({
            Name = "Enable Fake Headless", Flag = "HeadlessToggle", Default = false,
            Callback = function(v) module:SetEnabled(v) end
        })
        section:AddDropdown({
            Name = "Version", Flag = "HeadlessVersion",
            Options = { "V1", "V2" }, Default = "V1",
            Callback = function(v) module:SetVersion(v) end
        })
    end

    getgenv().FakeHeadless = module
    module:SetEnabled(false)

end

do

    local Players = game:GetService("Players")

    local lp = Players.LocalPlayer

    local V3 = Vector3.new

    local module = {}
    local enabled = false
    local version = "V1"
    local korbloxMeshes = {}

    local MESH_ID    = "rbxassetid://139607718"
    local TEXTURE_ID = "rbxassetid://139607673"

    local function apply()
        local char = lp.Character
        if not char then return end

        local rl  = char:FindFirstChild("RightUpperLeg")
        local rl2 = char:FindFirstChild("RightLowerLeg")
        local rf  = char:FindFirstChild("RightFoot")

        if rl then
            rl.Transparency = 1
            for _, c in pairs(rl:GetChildren()) do
                if c:IsA("SpecialMesh") then c:Destroy() end
            end
            local mesh = Instance.new("SpecialMesh")
            mesh.MeshId = MESH_ID
            mesh.TextureId = TEXTURE_ID
            mesh.Scale = V3(1, 1, 1)
            mesh.Parent = rl
            table.insert(korbloxMeshes, mesh)
        end
        if rl2 then rl2.Transparency = 1 end
        if rf  then rf.Transparency  = 1 end

        if version == "V2" then
            for _, n in pairs({ "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }) do
                local p = char:FindFirstChild(n)
                if p then p.Transparency = 1 end
            end
        end
    end

    local function remove()
        for _, m in pairs(korbloxMeshes) do pcall(function() m:Destroy() end) end
        korbloxMeshes = {}
        local char = lp.Character
        if not char then return end
        for _, n in pairs({ "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot" }) do
            local p = char:FindFirstChild(n)
            if p then p.Transparency = 0 end
        end
    end

    local function onCharacter(char)
        if not char then return end
        task.spawn(function()
            task.wait(0.3)
            if enabled then apply() end
        end)
    end

    lp.CharacterAdded:Connect(onCharacter)
    if lp.Character then onCharacter(lp.Character) end

    function module:SetEnabled(state)
        enabled = (state and true) or false
        if enabled then apply() else remove() end
    end

    function module:SetVersion(v)
        version = (tostring(v):find("V2") and "V2") or "V1"
        if enabled then
            remove()
            apply()
        end
    end

    function module:IsEnabled() return enabled end
    function module:GetVersion() return version end

    function module:Bind(tab)
        if not tab then return end
        local ok, section = pcall(function()
            return tab:CreateSection("Fake Korblox", "rbxassetid://10723346959", "Right")
        end)
        if not ok or not section then return end

        section:AddToggle({
            Name = "Enable Fake Korblox", Flag = "KorbloxToggle", Default = false,
            Callback = function(v) module:SetEnabled(v) end
        })
        section:AddDropdown({
            Name = "Version", Flag = "KorbloxVersion",
            Options = { "V1", "V2" }, Default = "V1",
            Callback = function(v) module:SetVersion(v) end
        })
    end

    getgenv().FakeKorblox = module
    module:SetEnabled(false)

end

do

    local Players   = game:GetService("Players")
    local Workspace = game:GetService("Workspace")
    local Lighting  = game:GetService("Lighting")

    local workspace = Workspace

    local mClamp = math.clamp
    local mFloor = math.floor
    local mMax   = math.max
    local V3     = Vector3.new

    local module = {}

    local config = {
        Enabled          = false,
        AuraVisibility   = 15,
        OrbesVisibility  = 100,
        ShrinkOrbs       = true,
        RemoveOrbBlastFX = true,
        RemoveScreenBurn = false,
        RemoveScreenTint = false,
        RemoveAuraBeams  = false,
        CleanRoarEffects = false,
        CleanStepEffects = false,
        MuteAuraSound    = false,
    }

    local trackedOrbs   = setmetatable({}, { __mode = "k" })
    local trackedAuras  = setmetatable({}, { __mode = "k" })
    local originalProps = setmetatable({}, { __mode = "k" })

    local function rememberProp(inst, prop, value)
        if not originalProps[inst] then originalProps[inst] = {} end
        if originalProps[inst][prop] == nil then originalProps[inst][prop] = value end
    end

    local function getOriginalProp(inst, prop, default)
        if originalProps[inst] and originalProps[inst][prop] ~= nil then
            return originalProps[inst][prop]
        end
        return default
    end

    local isUpdatingOrb = false
    local function applyOrbStyle(orb)
        if not orb or not orb.Parent or isUpdatingOrb then return end
        isUpdatingOrb = true

        pcall(function()
            rememberProp(orb, "Transparency", orb.Transparency)
            rememberProp(orb, "Size", orb.Size)

            if not config.Enabled then
                orb.Transparency = getOriginalProp(orb, "Transparency", 0)
                orb.Size = getOriginalProp(orb, "Size", V3(1.5, 1.5, 1.5))
                for _, desc in ipairs(orb:GetDescendants()) do
                    if desc:IsA("ParticleEmitter") or desc:IsA("Light") then
                        desc.Enabled = true
                    end
                end
                return
            end

            local vis = mClamp(config.OrbesVisibility, 0, 100)
            local alpha = vis / 100

            if vis <= 0 then
                orb.Transparency = 1
                orb.CastShadow = false
                for _, desc in ipairs(orb:GetDescendants()) do
                    if desc:IsA("ParticleEmitter") then
                        desc.Enabled = false
                        desc.Rate = 0
                        pcall(function() desc:Clear() end)
                    elseif desc:IsA("Light") then
                        desc.Enabled = false
                    end
                end
            else
                local targetTransparency = mClamp(1 - (alpha * 0.45), 0.0, 0.96)
                if vis >= 100 then
                    targetTransparency = 0
                end
                orb.Transparency = targetTransparency
                orb.CastShadow = false

                if config.ShrinkOrbs then
                    local targetSize = (vis >= 100) and 0.35 or mClamp(0.25 + (alpha * 0.45), 0.25, 0.70)
                    orb.Size = V3(targetSize, targetSize, targetSize)
                end

                for _, desc in ipairs(orb:GetDescendants()) do
                    if desc:IsA("ParticleEmitter") then
                        local pName = desc.Name
                        local parentName = desc.Parent and desc.Parent.Name or ""

                        if pName == "FullGlint" or pName == "Blob" or parentName == "FullEffect" then
                            desc.Enabled = (vis > 60)
                            if desc.Enabled then
                                desc.Rate = mClamp(mFloor(5 * alpha), 1, 4)
                                desc.LightEmission = 0.1
                            end
                        elseif parentName == "Blast" or parentName == "GainEffect" or pName == "Blast" then
                            if config.RemoveOrbBlastFX then
                                desc.Enabled = false
                                desc.Rate = 0
                            else
                                desc.Enabled = true
                                desc.Rate = mClamp(mFloor(6 * alpha), 1, 5)
                            end
                        elseif pName == "Flame" or pName == "Ember" or parentName == "Normal" then
                            desc.Enabled = true
                            rememberProp(desc, "Rate", desc.Rate)
                            local origRate = getOriginalProp(desc, "Rate", 25)
                            desc.Rate = mClamp(mFloor(origRate * alpha * 0.35), 1, 8)
                            desc.LightEmission = mClamp(alpha * 0.25, 0.05, 0.30)
                        else
                            desc.Enabled = (vis > 40)
                        end
                    elseif desc:IsA("Light") then
                        desc.Brightness = mClamp(alpha * 0.5, 0.1, 1.0)
                    end
                end
            end
        end)

        isUpdatingOrb = false
    end

    local function registerDracorb(orb)
        if not orb or trackedOrbs[orb] then return end
        trackedOrbs[orb] = true
        applyOrbStyle(orb)

        orb:GetPropertyChangedSignal("Transparency"):Connect(function()
            if not isUpdatingOrb and config.Enabled then
                applyOrbStyle(orb)
            end
        end)

        orb:GetPropertyChangedSignal("Size"):Connect(function()
            if not isUpdatingOrb and config.Enabled and config.ShrinkOrbs then
                applyOrbStyle(orb)
            end
        end)

        orb.DescendantAdded:Connect(function()
            if config.Enabled then
                task.delay(0.05, function() applyOrbStyle(orb) end)
            end
        end)
    end

    local function applyAuraStyle(inst)
        if not inst or not inst.Parent then return end

        pcall(function()
            if not config.Enabled then return end

            local vis = mClamp(config.AuraVisibility, 0, 100)
            local alpha = vis / 100
            local isFullInvisible = (vis <= 0)

            for _, desc in ipairs(inst:GetDescendants()) do
                if desc:IsA("Beam") then
                    if isFullInvisible or config.RemoveAuraBeams then
                        desc.Enabled = false
                    else
                        desc.Enabled = true
                        desc.Width0 = mMax(0.1, desc.Width0 * alpha * 0.35)
                        desc.Width1 = mMax(0.1, desc.Width1 * alpha * 0.35)
                        desc.Transparency = NumberSequence.new(mClamp(1 - (alpha * 0.40), 0.65, 0.98))
                    end
                elseif desc:IsA("ParticleEmitter") then
                    if isFullInvisible then
                        desc.Enabled = false
                        desc.Rate = 0
                        pcall(function() desc:Clear() end)
                    else
                        rememberProp(desc, "Rate", desc.Rate)
                        local origRate = getOriginalProp(desc, "Rate", 20)
                        desc.Rate = mClamp(mFloor(origRate * alpha * 0.25), 1, 6)
                        desc.LightEmission = mClamp(alpha * 0.2, 0.05, 0.25)
                    end
                elseif desc:IsA("BasePart") then
                    if isFullInvisible then
                        desc.Transparency = 1
                        desc.CastShadow = false
                    else
                        desc.Transparency = mClamp(1 - (alpha * 0.35), 0.75, 0.98)
                        desc.CastShadow = false
                    end
                elseif desc:IsA("Light") then
                    if isFullInvisible then
                        desc.Enabled = false
                    else
                        desc.Brightness = mClamp(alpha * 0.5, 0.1, 1.2)
                    end
                elseif desc:IsA("Sound") then
                    if desc.SoundId:find("18605584930") or desc.Name:find("Burn") or desc.Name:find("Aura") then
                        if config.MuteAuraSound or isFullInvisible then
                            desc.Volume = 0
                        else
                            desc.Volume = mClamp(desc.Volume * (alpha * 0.4), 0.2, 1.2)
                        end
                    end
                end
            end

            if inst:IsA("BasePart") then
                if isFullInvisible then inst.Transparency = 1
                else inst.Transparency = mClamp(1 - (alpha * 0.35), 0.75, 0.98) end
            end
        end)
    end

    local function cleanScreenEffects()
        if not config.Enabled then return end

        if config.RemoveScreenBurn then
            local wo = workspace:FindFirstChild("_WorldOrigin")
            if wo then
                for _, c in ipairs(wo:GetChildren()) do
                    if c.Name == "BurnCameraFocus" or c.Name:find("BurnCamera") then
                        pcall(function()
                            for _, p in ipairs(c:GetDescendants()) do
                                if p:IsA("ParticleEmitter") then p.Enabled = false end
                            end
                            c:Destroy()
                        end)
                    end
                end
            end

            local cam = workspace.CurrentCamera
            if cam then
                for _, c in ipairs(cam:GetChildren()) do
                    if c.Name == "BurnCameraFocus" or c.Name:find("BurnCamera") then
                        pcall(function() c:Destroy() end)
                    end
                end
            end
        end

        if config.RemoveScreenTint then
            local cam = workspace.CurrentCamera
            if cam then
                for _, c in ipairs(cam:GetChildren()) do
                    if c.Name:find("ScreenColor") or c.Name == "ScreenColor1" or c.Name == "ScreenColor2" or c.Name == "ScreenColor3" then
                        pcall(function() c:Destroy() end)
                    end
                end
            end

            if Lighting then
                for _, c in ipairs(Lighting:GetChildren()) do
                    if c:IsA("ColorCorrectionEffect") then
                        local tint = c.TintColor
                        if tint and mFloor(tint.R * 255) == 225 and mFloor(tint.G * 255) == 197 then
                            pcall(function() c:Destroy() end)
                        end
                    end
                end
            end
        end
    end

    local function handleNewInstance(inst)
        if not inst then return end
        local name = inst.Name

        if name == "Dracorb" or name:find("Dracorb") then
            registerDracorb(inst)
            return
        end

        if not config.Enabled then return end

        if (name == "BurnCameraFocus" or name:find("BurnCamera")) and config.RemoveScreenBurn then
            pcall(function()
                for _, d in ipairs(inst:GetDescendants()) do
                    if d:IsA("ParticleEmitter") then d.Enabled = false end
                end
                inst:Destroy()
            end)
            return
        end

        if (name:find("ScreenColor") or name == "ScreenColor1" or name == "ScreenColor2" or name == "ScreenColor3") and config.RemoveScreenTint then
            pcall(function() inst:Destroy() end)
            return
        end

        if name == "CometModel" or name == "FieldModel" or name == "GroundAura" or name == "ThornModel"
            or name == "CometField" or name == "ThornField" or name == "RingBeam"
            or name == "Aura2" or name == "BaseField" then
            trackedAuras[inst] = true
            applyAuraStyle(inst)
            return
        end

        if (name == "BuffModel" or name == "DeBuffModel" or name == "RoarModel" or name == "StartImpact" or name == "DespawnImpact")
            and config.CleanRoarEffects then
            pcall(function()
                for _, d in ipairs(inst:GetDescendants()) do
                    if d:IsA("Beam") or d:IsA("ParticleEmitter") then d.Enabled = false end
                end
                inst:Destroy()
            end)
            return
        end

        if (name == "MeteorRise" or name == "Impact") and config.CleanStepEffects then
            pcall(function()
                for _, d in ipairs(inst:GetDescendants()) do
                    if d:IsA("ParticleEmitter") then d.Enabled = false end
                end
                inst:Destroy()
            end)
            return
        end
    end

    local function hookContainer(container)
        if not container then return end
        for _, child in ipairs(container:GetChildren()) do handleNewInstance(child) end
        container.ChildAdded:Connect(function(child) handleNewInstance(child) end)
    end

    local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
    if worldOrigin then hookContainer(worldOrigin) end

    workspace.ChildAdded:Connect(function(child)
        if child.Name == "_WorldOrigin" then
            worldOrigin = child
            hookContainer(worldOrigin)
        else
            handleNewInstance(child)
        end
    end)

    local cam = workspace.CurrentCamera
    if cam then hookContainer(cam) end
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
        cam = workspace.CurrentCamera
        if cam then hookContainer(cam) end
    end)

    Lighting.ChildAdded:Connect(function(child)
        if config.Enabled and config.RemoveScreenTint and child:IsA("ColorCorrectionEffect") then
            local tint = child.TintColor
            if tint and mFloor(tint.R * 255) == 225 and mFloor(tint.G * 255) == 197 then
                pcall(function() child:Destroy() end)
            end
        end
    end)

    local cleanerLoop = nil
    local function startCleanerLoop()
        if cleanerLoop then return end
        cleanerLoop = task.spawn(function()
            while config.Enabled do
                task.wait(0.75)
                cleanScreenEffects()
                for orb in pairs(trackedOrbs) do
                    if orb and orb.Parent then applyOrbStyle(orb)
                    else trackedOrbs[orb] = nil end
                end
                for aura in pairs(trackedAuras) do
                    if aura and aura.Parent then applyAuraStyle(aura)
                    else trackedAuras[aura] = nil end
                end
            end
            cleanerLoop = nil
        end)
    end

    local function stopCleanerLoop()
        if cleanerLoop then
            pcall(function() task.cancel(cleanerLoop) end)
            cleanerLoop = nil
        end
    end

    function module:SetEnabled(val)
        config.Enabled = (val and true) or false
        if config.Enabled then
            cleanScreenEffects()
            for orb in pairs(trackedOrbs) do if orb and orb.Parent then applyOrbStyle(orb) end end
            for aura in pairs(trackedAuras) do if aura and aura.Parent then applyAuraStyle(aura) end end
            startCleanerLoop()
        else
            stopCleanerLoop()
            for orb in pairs(trackedOrbs) do if orb and orb.Parent then applyOrbStyle(orb) end end
        end
    end

    function module:GetEnabled() return config.Enabled end
    function module:GetConfig() return config end
    function module:SetOrbesVisibility(v) config.OrbesVisibility = mClamp(tonumber(v) or 100, 0, 100) end
    function module:SetAuraVisibility(v) config.AuraVisibility = mClamp(tonumber(v) or 15, 0, 100) end
    function module:SetShrinkOrbs(v) config.ShrinkOrbs = (v and true) or false end
    function module:SetRemoveAuraBeams(v) config.RemoveAuraBeams = (v and true) or false end
    function module:SetMuteAuraSound(v) config.MuteAuraSound = (v and true) or false end
    function module:SetRemoveScreenBurn(v) config.RemoveScreenBurn = (v and true) or false end
    function module:SetRemoveScreenTint(v) config.RemoveScreenTint = (v and true) or false end

    function module:Bind(tab)
        if not tab then return end
        local ok, section = pcall(function()
            return tab:CreateSection("Draco Cleaner", "rbxassetid://10734943777", "Right")
        end)
        if not ok or not section then return end

        section:AddToggle({
            Name = "Enable Draco Cleaner", Flag = "DracoToggle", Default = false,
            Callback = function(v) module:SetEnabled(v) end
        })
        section:AddSlider({
            Name = "Orbes Visibility", Flag = "DracoOrbes", Default = 100, Min = 0, Max = 100,
            Suffix = "%", Callback = function(v) module:SetOrbesVisibility(v) end
        })
        section:AddSlider({
            Name = "Aura Visibility", Flag = "DracoAura", Default = 15, Min = 0, Max = 100,
            Suffix = "%", Callback = function(v) module:SetAuraVisibility(v) end
        })
        section:AddToggle({
            Name = "Remove Aura Beams", Flag = "DracoBeams", Default = false,
            Callback = function(v) module:SetRemoveAuraBeams(v) end
        })
        section:AddToggle({
            Name = "Remove Screen Burn", Flag = "DracoBurn", Default = false,
            Callback = function(v) module:SetRemoveScreenBurn(v) end
        })
        section:AddToggle({
            Name = "Remove Screen Tint", Flag = "DracoTint", Default = false,
            Callback = function(v) module:SetRemoveScreenTint(v) end
        })
        section:AddToggle({
            Name = "Mute Aura Sound", Flag = "DracoSound", Default = false,
            Callback = function(v) module:SetMuteAuraSound(v) end
        })
    end

    getgenv().DracoCleaner = module
    module:SetEnabled(false)

end

do

    local Players   = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local Lighting  = game:GetService("Lighting")
    local Workspace = game:GetService("Workspace")

    local lp = Players.LocalPlayer
    local workspace = Workspace
    local camera = Workspace.CurrentCamera

    local C3       = Color3.fromRGB
    local V3zero   = Vector3.zero
    local sMatch   = string.match
    local sFind    = string.find
    local toStr    = tostring

    local module = {}

    local config = {
        Enabled          = false,
        Version          = "V1",
        RemoveGlobe      = false,
        RemoveBeams      = true,
        RemoveSpikes     = false,
        RemoveDust       = false,
        RemoveWindFlares = false,
        RemoveScreenTint = false,
        BlockRenderSteps = false,
        StopRoomAnims    = false,
    }

    local V2_CONFIG = {
        RoomColor        = C3(0, 180, 255),
        Transparency     = 0.55,
        Material         = Enum.Material.ForceField,
        DisableShadows   = true,
        RemoveLights     = true,
        RemoveParticles  = true,
    }

    local TARGET_CONTROL_IDS = {
        ["130002991386896"] = true,
        ["135584181153647"] = true,
        ["108802825433341"] = true,
    }

    local ROOM_RENDER_STEPS = {
        ["Room-Create"]                = true,
        ["Room-Wind"]                  = true,
        ["ControlRework-Domain"]       = true,
        ["ControlRework-DomainCharge"] = true,
    }

    local ROOM_ANIM_NAMES = {
        ["RoomBreathing"] = true,
        ["RoomOpen"]      = true,
        ["RoomPulse"]     = true,
    }

    local ROOM_ANIM_IDS = {
        ["92359776487822"]  = true,
        ["110251519497644"] = true,
        ["116778721264149"] = true,
    }

    local hooksInstalled = false
    local function installHooks()
        if hooksInstalled then return end
        hooksInstalled = true

        if type(hookfunction) == "function" and type(newcclosure) == "function" then
            local oldBind
            oldBind = hookfunction(RunService.BindToRenderStep, newcclosure(function(self, name, priority, callback)
                if config.Enabled and config.Version == "V1" and config.BlockRenderSteps and ROOM_RENDER_STEPS[toStr(name)] then
                    return
                end
                return oldBind(self, name, priority, callback)
            end))
        end

        if type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" and type(newcclosure) == "function" then
            local oldNamecall
            oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
                local method = getnamecallmethod()
                if method ~= "BindToRenderStep" then
                    return oldNamecall(self, ...)
                end
                local name = ...
                if config.Enabled and config.Version == "V1" and config.BlockRenderSteps and ROOM_RENDER_STEPS[toStr(name)] then
                    return
                end
                return oldNamecall(self, ...)
            end))
        end
    end

    pcall(installHooks)

    local function cleanLighting()
        if not config.Enabled or config.Version ~= "V1" or not config.RemoveScreenTint then return end
        local opeGlobe = Lighting:FindFirstChild("OpeGlobe")
        if opeGlobe then
            opeGlobe.Enabled = false
            pcall(function() opeGlobe:Destroy() end)
        end
        for _, child in ipairs(Lighting:GetChildren()) do
            if child.Name:find("Ope") or child.Name:find("ControlRoom") then
                if child:IsA("PostProcessEffect") then
                    child.Enabled = false
                    pcall(function() child:Destroy() end)
                end
            end
        end
    end

    Lighting.ChildAdded:Connect(function(child)
        if not config.Enabled or config.Version ~= "V1" or not config.RemoveScreenTint then return end
        if child.Name == "OpeGlobe" or child.Name:find("Ope") then
            task.defer(function()
                if child and child.Parent then
                    if child:IsA("PostProcessEffect") then child.Enabled = false end
                    pcall(function() child:Destroy() end)
                end
            end)
        end
    end)

    local function neutralizeRoomInstance(inst)
        if not inst or not config.Enabled or config.Version ~= "V1" then return end
        local name = inst.Name

        if (name == "Globe" or name:find("Globe") or name == "DomainGlobe") and config.RemoveGlobe then
            pcall(function()
                if inst:IsA("BasePart") then
                    inst.Transparency = 1
                    inst.CastShadow = false
                    inst.LocalTransparencyModifier = 1
                end
                for _, desc in ipairs(inst:GetDescendants()) do
                    if desc:IsA("Beam") then
                        desc.Enabled = false
                        desc.Transparency = NumberSequence.new(1)
                    elseif desc:IsA("ParticleEmitter") then
                        desc.Enabled = false
                        desc.Rate = 0
                        pcall(function() desc:Clear() end)
                    elseif desc:IsA("BasePart") then
                        desc.Transparency = 1
                        desc.CastShadow = false
                        desc.LocalTransparencyModifier = 1
                    end
                end
                inst:Destroy()
            end)
        end

        if (name == "SpikyWind" or name == "GlassSpike" or name == "SpikyRing" or name == "Spiky" or name == "Spiky2") and config.RemoveSpikes then
            pcall(function()
                if inst:IsA("BasePart") then inst.Transparency = 1 end
                for _, desc in ipairs(inst:GetDescendants()) do
                    if desc:IsA("ParticleEmitter") then desc.Enabled = false end
                    if desc:IsA("BasePart") then desc.Transparency = 1 end
                end
                inst:Destroy()
            end)
        end

        if (name == "WindFlare" or name == "WindFlare2" or name == "RingWind" or name == "SpikyFlare"
            or (name == "Wind" and inst.Parent and inst.Parent.Name:find("Room"))) and config.RemoveWindFlares then
            pcall(function()
                if inst:IsA("BasePart") then inst.Transparency = 1 end
                for _, desc in ipairs(inst:GetDescendants()) do
                    if desc:IsA("BasePart") then desc.Transparency = 1 end
                    if desc:IsA("SpecialMesh") then desc.Scale = V3zero end
                    if desc:IsA("Beam") then desc.Enabled = false end
                end
                inst:Destroy()
            end)
        end

        if (name == "DustCloud" or name:find("DustCloud")) and config.RemoveDust then
            pcall(function()
                if inst:IsA("BasePart") then inst.Transparency = 1 end
                for _, desc in ipairs(inst:GetDescendants()) do
                    if desc:IsA("ParticleEmitter") then desc.Enabled = false end
                    if desc:IsA("BasePart") then desc.Transparency = 1 end
                end
                inst:Destroy()
            end)
        end

        if inst:IsA("BasePart") and inst.Material == Enum.Material.Neon and inst.BrickColor == BrickColor.new("Bright blue") then
            local mesh = inst:FindFirstChildOfClass("SpecialMesh")
            if mesh and toStr(mesh.MeshId):find("4206036806") then
                pcall(function()
                    inst.Transparency = 1
                    inst:Destroy()
                end)
            end
        end
    end

    local TrackedDomes = {}
    local v2Connections = {}

    local function extractNumericId(assetStr)
        if not assetStr then return nil end
        return sMatch(toStr(assetStr), "%d+")
    end

    local function isControlComponent(inst)
        if not inst then return false end

        if inst:IsA("MeshPart") then
            local mId = extractNumericId(inst.MeshId)
            local tId = extractNumericId(inst.TextureID)
            if (mId and TARGET_CONTROL_IDS[mId]) or (tId and TARGET_CONTROL_IDS[tId]) then return true end
        elseif inst:IsA("SpecialMesh") then
            local mId = extractNumericId(inst.MeshId)
            local tId = extractNumericId(inst.TextureId)
            if (mId and TARGET_CONTROL_IDS[mId]) or (tId and TARGET_CONTROL_IDS[tId]) then return true end
        elseif inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail") then
            local tId = extractNumericId(inst.Texture)
            if tId and TARGET_CONTROL_IDS[tId] then return true end
        end

        local nameL = inst.Name:lower()
        local parentNameL = inst.Parent and inst.Parent.Name:lower() or ""
        return sFind(nameL, "room") or sFind(nameL, "control") or sFind(parentNameL, "room")
    end

    local function applyOldRoomOptimization(inst)
        if not inst or not inst.Parent then return end
        if not config.Enabled or config.Version ~= "V2" then return end
        if not isControlComponent(inst) then return end

        if inst:IsA("SurfaceAppearance") then
            task.defer(function() pcall(function() inst:Destroy() end) end)
            return
        end

        if V2_CONFIG.RemoveParticles and (inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail") or inst:IsA("Highlight")) then
            pcall(function()
                inst.Enabled = false
                inst:Destroy()
            end)
            return
        end

        if V2_CONFIG.RemoveLights and (inst:IsA("PointLight") or inst:IsA("SpotLight") or inst:IsA("SurfaceLight")) then
            pcall(function()
                inst.Enabled = false
                inst:Destroy()
            end)
            return
        end

        if inst:IsA("MeshPart") then
            pcall(function()
                inst.TextureID = ""
                inst.Material = V2_CONFIG.Material
                inst.Color = V2_CONFIG.RoomColor
                inst.Transparency = V2_CONFIG.Transparency
                if V2_CONFIG.DisableShadows then
                    inst.CastShadow = false
                end
                TrackedDomes[inst] = "MeshPart"
            end)
        elseif inst:IsA("SpecialMesh") then
            pcall(function()
                inst.TextureId = ""
                local parentPart = inst.Parent
                if parentPart and parentPart:IsA("BasePart") then
                    parentPart.Material = V2_CONFIG.Material
                    parentPart.Color = V2_CONFIG.RoomColor
                    parentPart.Transparency = V2_CONFIG.Transparency
                    if V2_CONFIG.DisableShadows then
                        parentPart.CastShadow = false
                    end
                    TrackedDomes[parentPart] = "BasePart"
                end
            end)
        end
    end

    local function startV2()
        for _, conn in ipairs(v2Connections) do pcall(function() conn:Disconnect() end) end
        table.clear(v2Connections)
        table.clear(TrackedDomes)

        for _, desc in ipairs(workspace:GetDescendants()) do
            applyOldRoomOptimization(desc)
        end

        local conn1 = workspace.DescendantAdded:Connect(function(desc)
            if config.Enabled and config.Version == "V2" then
                task.defer(function() applyOldRoomOptimization(desc) end)
            end
        end)
        table.insert(v2Connections, conn1)

        local thread = task.spawn(function()
            while config.Enabled and config.Version == "V2" do
                task.wait(0.5)
                for part, pType in pairs(TrackedDomes) do
                    if part and part.Parent then
                        if part.Transparency ~= V2_CONFIG.Transparency then
                            pcall(function()
                                part.Transparency = V2_CONFIG.Transparency
                                part.Color = V2_CONFIG.RoomColor
                                part.Material = V2_CONFIG.Material
                                if pType == "MeshPart" then
                                    part.TextureID = ""
                                end
                            end)
                        end
                    else
                        TrackedDomes[part] = nil
                    end
                end
            end
        end)
        table.insert(v2Connections, { Disconnect = function() pcall(function() task.cancel(thread) end) end })
    end

    local function stopV2()
        for _, conn in ipairs(v2Connections) do pcall(function() conn:Disconnect() end) end
        table.clear(v2Connections)
        table.clear(TrackedDomes)
    end

    local function hookContainer(container)
        if not container then return end
        for _, child in ipairs(container:GetChildren()) do
            neutralizeRoomInstance(child)
        end
        container.ChildAdded:Connect(function(child)
            if config.Enabled and config.Version == "V1" then
                neutralizeRoomInstance(child)
            end
        end)
    end

    local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
    if worldOrigin then hookContainer(worldOrigin) end

    workspace.ChildAdded:Connect(function(child)
        if child.Name == "_WorldOrigin" then
            worldOrigin = child
            hookContainer(worldOrigin)
        else
            if config.Enabled and config.Version == "V1" then
                neutralizeRoomInstance(child)
            end
        end
    end)

    local function hookHumanoid(humanoid)
        if not humanoid then return end
        humanoid.AnimationPlayed:Connect(function(track)
            if not config.Enabled or config.Version ~= "V1" or not config.StopRoomAnims then return end
            local anim = track.Animation
            if not anim then return end
            local animName = anim.Name
            local animId = toStr(anim.AnimationId or "")

            if animName:find("CRRoomOpening") then return end

            if ROOM_ANIM_NAMES[animName] then
                track:Stop(0)
                return
            end
            for id in pairs(ROOM_ANIM_IDS) do
                if animId:find(id) then
                    track:Stop(0)
                    return
                end
            end
        end)
    end

    local function checkChar(char)
        if not char then return end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then hookHumanoid(hum) end
        char.ChildAdded:Connect(function(c)
            if c:IsA("Humanoid") then hookHumanoid(c)
            elseif (c.Name == "WindFlare" or c.Name == "WindFlare2") and config.Enabled and config.Version == "V1" then
                neutralizeRoomInstance(c)
            end
        end)
    end

    if lp.Character then checkChar(lp.Character) end
    lp.CharacterAdded:Connect(checkChar)

    local v1Loop = nil
    local function startV1Loop()
        if v1Loop then return end
        v1Loop = task.spawn(function()
            while config.Enabled and config.Version == "V1" do
                task.wait(0.5)
                if config.RemoveScreenTint then cleanLighting() end
                if worldOrigin then
                    local globe = worldOrigin:FindFirstChild("Globe")
                    if globe then neutralizeRoomInstance(globe) end
                end
            end
            v1Loop = nil
        end)
    end

    local function stopV1Loop()
        if v1Loop then
            pcall(function() task.cancel(v1Loop) end)
            v1Loop = nil
        end
    end

    function module:Apply()
        if not config.Enabled then
            stopV2()
            stopV1Loop()
            return
        end

        if config.Version == "V1" then
            stopV2()
            cleanLighting()
            if config.BlockRenderSteps then
                for stepName in pairs(ROOM_RENDER_STEPS) do
                    pcall(function() RunService:UnbindFromRenderStep(stepName) end)
                end
            end
            if worldOrigin then
                for _, c in ipairs(worldOrigin:GetChildren()) do
                    neutralizeRoomInstance(c)
                end
            end
            startV1Loop()
        elseif config.Version == "V2" then
            stopV1Loop()
            startV2()
        end
    end

    function module:SetEnabled(val)
        config.Enabled = (val and true) or false
        module:Apply()
    end

    function module:SetVersion(ver)
        local vStr = toStr(ver or "V1")
        if vStr:find("V2") then
            config.Version = "V2"
        else
            config.Version = "V1"
        end
        module:Apply()
    end

    function module:GetEnabled() return config.Enabled end
    function module:GetVersion() return config.Version end
    function module:GetConfig() return config end

    function module:SetRemoveGlobe(v) config.RemoveGlobe = (v and true) or false end
    function module:SetRemoveSpikes(v) config.RemoveSpikes = (v and true) or false end
    function module:SetRemoveDust(v) config.RemoveDust = (v and true) or false end
    function module:SetRemoveWindFlares(v) config.RemoveWindFlares = (v and true) or false end
    function module:SetRemoveScreenTint(v) config.RemoveScreenTint = (v and true) or false end
    function module:SetBlockRenderSteps(v) config.BlockRenderSteps = (v and true) or false end
    function module:SetStopRoomAnims(v) config.StopRoomAnims = (v and true) or false end

    function module:Bind(tab)
        if not tab then return end
        local ok, section = pcall(function()
            return tab:CreateSection("Control Room Patch", "rbxassetid://10734943777", "Right")
        end)
        if not ok or not section then return end

        section:AddToggle({
            Name = "Enable Control Room", Flag = "ControlRoomToggle", Default = false,
            Callback = function(v) module:SetEnabled(v) end
        })
        section:AddDropdown({
            Name = "Version", Flag = "ControlRoomVersion",
            Options = { "V1 (Invisible)", "V2 (ForceField)" }, Default = "V1 (Invisible)",
            Callback = function(v) module:SetVersion(v) end
        })
    end

    getgenv().ControlRoom = module
    module:SetEnabled(false)

end

do

    local Players   = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local Debris    = game:GetService("Debris")
    local Workspace = game:GetService("Workspace")

    local lp = Players.LocalPlayer
    local RS = ReplicatedStorage
    local workspace = Workspace

    local mClamp = math.clamp
    local V3     = Vector3.new
    local newInst = Instance.new
    local tickNow = tick

    local module = {}
    local enabled = false
    local isExecuting = false
    local lastTrigger = 0

    local config = {
        Cooldown = 0.8,
        SanguineAnimId = "rbxassetid://13804825021",
        LeapDistance = 32,
        LeapVelocity = 1000,
        ResidualSpeed = 25,
    }

    local EffectModule = nil
    local UtilModule = nil

    local function getBloxFruitsModules()
        if not EffectModule then
            pcall(function()
                local eff = RS:FindFirstChild("Effect") or RS:WaitForChild("Effect", 2)
                if eff then EffectModule = require(eff) end
            end)
        end
        if not UtilModule then
            pcall(function()
                local ut = RS:FindFirstChild("Util") or RS:WaitForChild("Util", 2)
                if ut then UtilModule = require(ut) end
            end)
        end
        return EffectModule, UtilModule
    end

    local function executeNativePortalM1()
        local char = lp.Character
        if not char then return end
        local root = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not root or not hum or hum.Health <= 0 or hum.Sit or root.Anchored then return end

        local effectMod, utilMod = getBloxFruitsModules()

        local currentCam = Workspace.CurrentCamera
        local camLook = currentCam and currentCam.CFrame.LookVector or root.CFrame.LookVector
        local verticalOffset = mClamp(camLook.Y * 0.15, -0.1, 0.2)
        local dir = (camLook + V3(0, verticalOffset, 0)).Unit

        local startPos = root.Position
        local endPos = startPos + dir * config.LeapDistance

        local WorldOrigin = workspace:FindFirstChild("_WorldOrigin")
        local ignoreList = {}
        local chars = workspace:FindFirstChild("Characters")
        local enemies = workspace:FindFirstChild("Enemies")
        if chars then table.insert(ignoreList, chars) end
        if enemies then table.insert(ignoreList, enemies) end
        if WorldOrigin then table.insert(ignoreList, WorldOrigin) end

        local hitPart, hitPos, hitNormal = nil, nil, nil
        if utilMod and utilMod.Ray then
            pcall(function()
                hitPart, hitPos, hitNormal = utilMod.Ray(startPos, endPos - startPos, ignoreList, false)
            end)
        end

        local exitLook = dir
        if hitPart and hitPos and hitNormal then
            endPos = hitPos + 0.6 * hitNormal
        end

        if effectMod and effectMod.new then
            pcall(function()
                effectMod.new("Portal.CreatePortal"):replicate({
                    player = lp,
                    origin = startPos,
                    lookDir = -dir,
                    lastsFor = 0.5
                })
            end)

            pcall(function()
                effectMod.new("Portal.CreatePortal"):replicate({
                    player = lp,
                    origin = endPos,
                    lookDir = exitLook,
                    lastsFor = 0.5,
                    emitLightShockwave = true
                })
            end)
        end

        root.CFrame = CFrame.lookAt(endPos + exitLook * 0.5, endPos + exitLook * 2)

        if utilMod and utilMod.BodyMover then
            pcall(function()
                utilMod.BodyMover.new(char):Create("BodyVelocity", {
                    Duration = 0.15,
                    Priority = 2,
                    Velocity = dir * config.LeapVelocity
                })
            end)
        else
            local bv = newInst("BodyVelocity")
            bv.MaxForce = V3(1e6, 1e6, 1e6)
            bv.Velocity = dir * config.LeapVelocity
            bv.Parent = root
            Debris:AddItem(bv, 0.15)
        end

        if effectMod and effectMod.new then
            pcall(function()
                effectMod.new("Portal.PortalJump"):replicate({
                    hrp = root,
                    player = lp
                })
            end)
        end

        task.delay(0.15, function()
            if root and root.Parent then
                root.AssemblyLinearVelocity = dir * config.ResidualSpeed
            end
        end)
    end

    local function hookSanguineC(char)
        if not char then return end
        task.spawn(function()
            local hum = char:WaitForChild("Humanoid", 5)
            if not hum then return end
            local animator = hum:WaitForChild("Animator", 5)
            if not animator then return end

            animator.AnimationPlayed:Connect(function(track)
                if not enabled then return end
                local animId = track.Animation and track.Animation.AnimationId or ""
                if animId:find("13804825021") or animId == config.SanguineAnimId or (track.Name and track.Name == "TentacleFire") then
                    if not isExecuting and (tickNow() - lastTrigger > config.Cooldown) then
                        isExecuting = true
                        lastTrigger = tickNow()

                        executeNativePortalM1()

                        task.delay(config.Cooldown, function()
                            isExecuting = false
                        end)
                    end
                end
            end)
        end)
    end

    if lp.Character then
        task.spawn(hookSanguineC, lp.Character)
    end
    lp.CharacterAdded:Connect(hookSanguineC)

    function module:SetEnabled(state)
        enabled = (state and true) or false
        if not state then
            isExecuting = false
        end
    end

    function module:IsEnabled() return enabled end
    function module:SetCooldown(val) config.Cooldown = mClamp(tonumber(val) or 0.8, 0.1, 5) end
    function module:SetLeapDistance(val) config.LeapDistance = mClamp(tonumber(val) or 32, 5, 200) end
    function module:SetLeapVelocity(val) config.LeapVelocity = mClamp(tonumber(val) or 1000, 100, 5000) end
    function module:SetResidualSpeed(val) config.ResidualSpeed = mClamp(tonumber(val) or 25, 0, 500) end
    function module:GetConfig() return config end

    function module:Execute()
        if not isExecuting and (tickNow() - lastTrigger > config.Cooldown) then
            isExecuting = true
            lastTrigger = tickNow()
            executeNativePortalM1()
            task.delay(config.Cooldown, function()
                isExecuting = false
            end)
        end
    end

    function module:Bind(tab)
        if not tab then return end
        local ok, section = pcall(function()
            return tab:CreateSection("Desync Sanguine", "rbxassetid://10709790948", "Left")
        end)
        if not ok or not section then return end

        section:AddToggle({
            Name = "Enable Desync Sanguine", Flag = "DesyncSangToggle", Default = false,
            Callback = function(v) module:SetEnabled(v) end
        })
        section:AddSlider({
            Name = "Leap Distance", Flag = "DesyncDist", Default = 32, Min = 5, Max = 200,
            Suffix = " studs", Callback = function(v) module:SetLeapDistance(v) end
        })
        section:AddSlider({
            Name = "Cooldown", Flag = "DesyncCd", Default = 0.8, Min = 0.1, Max = 5, Decimals = 1,
            Suffix = "s", Callback = function(v) module:SetCooldown(v) end
        })
    end

    getgenv().DesyncSanguine = module
    module:SetEnabled(false)

end

-- ── Z dash extenders — Sanguine / Diamond / DTalon ──────────────────
-- Port of sangzBoost: the boost arms on the weapon's own dash animation,
-- waits Delay (or Hold before boost), then translates the HRP by CFrame
-- at Speed for Duration. No LinearVelocity, no BodyVelocity, no panel —
-- every control lives in the Modules tab below.
do

    local Players    = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local Workspace  = game:GetService("Workspace")

    local lp   = Players.LocalPlayer
    local GENV = (type(getgenv) == "function" and getgenv()) or _G

    local RAYCAST_EXCLUDE
    do
        local ok, value = pcall(function() return Enum.RaycastFilterType.Exclude end)
        if not ok or not value then
            ok, value = pcall(function() return Enum.RaycastFilterType.Blacklist end)
        end
        if ok then RAYCAST_EXCLUDE = value end
    end

    -- Animation ids: Sanguine measured in game; Diamond and DTalon from the
    -- extender dump. Only the dash set arms a burst — the C skills are not
    -- listed because they must never start one.
    local SPECS = {
        {
            key   = "SanguineBoost",
            flag  = "SangZ",
            label = "Sanguine Z",
            match = { "sanguine" },
            -- 13804825021 (TentacleFire) is the C: it must never arm the boost.
            dash = { [14418370048] = true },
            grab = { [14418371629] = true },
        },
        {
            key   = "DiamondBoost",
            flag  = "DiamZ",
            label = "Diamond Z",
            match = { "diamond" },
            -- 6922139258 is the tackle (Z). 6922257822 is the C: ignored.
            dash = { [6922139258] = true },
            grab = {},
        },
        {
            key   = "DTalonBoost",
            flag  = "DtalZ",
            label = "DTalon Z",
            match = { "dragon talon", "dtalon", "dragon" },
            dash = { [18839090707] = true },
            grab = { [18839092454] = true, [18839094056] = true },
        },
    }

    local MODULE_KEYS = {}
    for _, spec in ipairs(SPECS) do
        MODULE_KEYS[#MODULE_KEYS + 1] = spec.key
    end

    GENV.__SangZBoostCleanup = function()
        for _, key in ipairs(MODULE_KEYS) do
            local old = GENV[key]
            if type(old) == "table" and type(old.Destroy) == "function" then
                pcall(old.Destroy, old)
            end
        end
    end
    pcall(GENV.__SangZBoostCleanup)

    local function buildExtender(spec)

        local module = {}
        local config = {
            Enabled      = false,
            Mode         = "direct",
            Speed        = 260,
            Duration     = 0.36,
            HoldMin      = 0,
            Cooldown     = 0.35,
            StopOnHit    = false,
            StopOnAttack = false,
            RequireTool  = false,
        }

        -- Fixed, not exposed: window before the native dash mover shows up,
        -- and the gain of the hold curve.
        local DELAY     = 0.18
        local HOLD_GAIN = 40

        local connections   = {}
        local animConn      = nil
        local boundAnimator = nil

        local lastBurstAt     = 0
        local boostPendingEnd = 0
        local boostTimeLeft   = 0
        local boostElapsed    = 0
        local boostSpeed      = config.Speed
        local holdStart       = 0
        local hitSnapshots    = nil

        local function track(conn)
            if conn then connections[#connections + 1] = conn end
            return conn
        end

        local function toolMatches(tool)
            if not tool or not tool:IsA("Tool") then return false end
            local name = tool.Name:lower()
            for _, fragment in ipairs(spec.match) do
                if name:find(fragment, 1, true) then return true end
            end
            return false
        end

        local function equipped()
            local char = lp and lp.Character
            if not char then return false end
            return toolMatches(char:FindFirstChildOfClass("Tool"))
        end

        local function modeKey()
            local mode = tostring(config.Mode or "direct"):lower()
            if mode:sub(1, 1) == "p" then return "progressive" end
            if mode:sub(1, 1) == "h" then return "hold" end
            return "direct"
        end

        local function holdMin()
            return math.max(tonumber(config.HoldMin) or 0, 0)
        end

        local function cancel()
            boostPendingEnd = 0
            boostTimeLeft   = 0
            boostElapsed    = 0
            hitSnapshots    = nil
        end

        local function snapshotTargets()
            local snaps = {}
            local char = lp and lp.Character
            local myHrp = char and char:FindFirstChild("HumanoidRootPart")
            if not myHrp then return snaps end
            local myPos = myHrp.Position

            local function add(model)
                if not model or model == char or snaps[model] then return end
                local hum = model:FindFirstChildOfClass("Humanoid")
                local hrp = model:FindFirstChild("HumanoidRootPart")
                if not hum or not hrp or hum.Health <= 0 then return end
                if (hrp.Position - myPos).Magnitude > 90 then return end
                local stun = model:FindFirstChild("Stun")
                local busy = model:FindFirstChild("Busy")
                snaps[model] = {
                    hum       = hum,
                    hrp       = hrp,
                    hp        = hum.Health,
                    stun      = (stun and stun:IsA("NumberValue")) and stun or nil,
                    startStun = (stun and stun:IsA("NumberValue")) and stun.Value or 0,
                    busy      = (busy and busy:IsA("BoolValue")) and busy or nil,
                    startBusy = (busy and busy:IsA("BoolValue")) and busy.Value or false,
                }
            end

            local enemies = Workspace:FindFirstChild("Enemies")
            if enemies then
                for _, model in ipairs(enemies:GetChildren()) do
                    if model:IsA("Model") then add(model) end
                end
            end
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= lp and plr.Character then add(plr.Character) end
            end
            return snaps
        end

        local function trigger()
            if not config.Enabled then return end
            if config.RequireTool and not equipped() then
                cancel()
                return
            end
            local now = os.clock()
            if (now - lastBurstAt) < (tonumber(config.Cooldown) or 0.35) then return end
            lastBurstAt     = now
            holdStart       = now
            hitSnapshots    = config.StopOnHit and snapshotTargets() or nil
            boostTimeLeft   = 0
            boostElapsed    = 0
            local wait = math.max(0, DELAY)
            if holdMin() > wait then wait = holdMin() end
            boostPendingEnd = now + wait
        end

        local function watchCharacter(character)
            if not character then return end
            task.spawn(function()
                local hum = character:FindFirstChildOfClass("Humanoid")
                    or character:WaitForChild("Humanoid", 5)
                local animator = hum and (hum:FindFirstChildOfClass("Animator")
                    or hum:WaitForChild("Animator", 5))
                if not animator or animator == boundAnimator then return end
                if animConn then
                    pcall(function() animConn:Disconnect() end)
                    animConn = nil
                end
                boundAnimator = animator
                animConn = animator.AnimationPlayed:Connect(function(trackObj)
                    if not config.Enabled then return end
                    local ok, animId = pcall(function()
                        return trackObj.Animation and trackObj.Animation.AnimationId
                    end)
                    local num = ok and type(animId) == "string" and tonumber(animId:match("%d+"))
                    if not num then return end
                    if spec.grab[num] then
                        if config.StopOnHit then cancel() end
                        return
                    end
                    if spec.dash[num] then
                        trigger()
                    end
                end)
            end)
        end

        local boundTools = setmetatable({}, { __mode = "k" })

        local function bindTool(tool)
            if not tool or not tool:IsA("Tool") or boundTools[tool] then return end
            if not toolMatches(tool) then return end
            boundTools[tool] = true
            track(tool.Activated:Connect(function()
                if config.StopOnAttack and (boostPendingEnd > 0 or boostTimeLeft > 0) then
                    cancel()
                end
            end))
        end

        local function watchTools(character)
            if not character then return end
            for _, child in ipairs(character:GetChildren()) do bindTool(child) end
            track(character.ChildAdded:Connect(bindTool))
        end

        local function grabbedNear(myPos)
            if not config.StopOnHit or not hitSnapshots then return false end
            for model, info in pairs(hitSnapshots) do
                if model.Parent and info.hum.Parent and info.hrp.Parent then
                    if (info.hrp.Position - myPos).Magnitude <= 32 then
                        local hpDropped = info.hum.Health < (info.hp - 0.1)
                        local stunned = info.stun and info.stun.Parent
                            and info.stun.Value > info.startStun
                        local busied = info.busy and info.busy.Parent
                            and info.busy.Value == true and not info.startBusy
                        if hpDropped or stunned or busied then return true end
                    end
                end
            end
            return false
        end

        -- Pure CFrame step on Heartbeat: no LinearVelocity, no BodyVelocity.
        track(RunService.Heartbeat:Connect(function(dt)
            if boostPendingEnd <= 0 and boostTimeLeft <= 0 then return end
            if not config.Enabled or (config.RequireTool and not equipped()) then
                cancel()
                return
            end

            local char = lp and lp.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if not hrp or not hum or hum.Health <= 0 then
                cancel()
                return
            end

            if grabbedNear(hrp.Position) then
                cancel()
                return
            end

            if boostPendingEnd > 0 then
                if (os.clock() - holdStart) < holdMin() then return end
                local vel = hrp.AssemblyLinearVelocity
                local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
                local hasDashMover = hrp:FindFirstChildWhichIsA("BodyVelocity") ~= nil
                    or hrp:FindFirstChildWhichIsA("LinearVelocity") ~= nil
                if hasDashMover or flatSpeed >= 55 or os.clock() >= boostPendingEnd then
                    boostPendingEnd = 0
                    boostElapsed    = 0
                    boostSpeed      = math.clamp(tonumber(config.Speed) or 260, 0, 5000)
                    boostTimeLeft   = math.max(0.05, tonumber(config.Duration) or 0.36)
                else
                    return
                end
            end

            if boostTimeLeft <= 0 then return end

            local stepDt = math.min(dt or 0.016, boostTimeLeft, 0.05)
            boostTimeLeft = boostTimeLeft - (dt or 0.016)
            boostElapsed  = boostElapsed + (dt or 0.016)
            if boostTimeLeft <= 0 then hitSnapshots = nil end

            local dir = hrp.CFrame.LookVector
            if dir.Magnitude < 0.01 then dir = hum.MoveDirection end
            if dir.Magnitude < 0.01 then return end
            dir = dir.Unit

            local duration = math.max(tonumber(config.Duration) or 0.36, 0.01)
            local speed
            if modeKey() == "hold" then
                local base = math.clamp(tonumber(config.Speed) or 260, 0, 5000)
                speed = math.clamp(base + HOLD_GAIN * math.max(os.clock() - holdStart, 0), 0, 5000)
            elseif modeKey() == "progressive" then
                speed = boostSpeed * math.clamp(boostElapsed / duration, 0, 1)
            else
                speed = boostSpeed
            end

            local stepDist = speed * stepDt
            local delta = dir * stepDist

            local ignore = { char }
            local origin  = Workspace:FindFirstChild("_WorldOrigin")
            local enemies = Workspace:FindFirstChild("Enemies")
            local chars   = Workspace:FindFirstChild("Characters")
            if origin then ignore[#ignore + 1] = origin end
            if enemies then ignore[#ignore + 1] = enemies end
            if chars then ignore[#ignore + 1] = chars end

            local params = RaycastParams.new()
            if RAYCAST_EXCLUDE then params.FilterType = RAYCAST_EXCLUDE end
            params.FilterDescendantsInstances = ignore
            params.IgnoreWater = true
            pcall(function() params.RespectCanCollide = true end)

            local ok, hit = pcall(function()
                return Workspace:Raycast(hrp.Position, delta + dir * 2, params)
            end)
            if ok and hit then
                local safeDist = math.max(0, (hit.Position - hrp.Position).Magnitude - 2)
                if safeDist < 0.2 then
                    boostTimeLeft = 0
                    return
                end
                delta = dir * math.min(stepDist, safeDist)
            end

            hrp.CFrame = hrp.CFrame + delta
        end))

        -- API
        function module:SetEnabled(state)
            config.Enabled = state == true
            if not config.Enabled then cancel() end
        end
        function module:IsEnabled() return config.Enabled end

        function module:SetMode(value)
            local mode = tostring(value or "direct"):lower()
            if mode:sub(1, 1) == "p" then
                config.Mode = "progressive"
            elseif mode:sub(1, 1) == "h" then
                config.Mode = "hold"
            else
                config.Mode = "direct"
            end
        end
        function module:GetMode() return config.Mode end

        function module:SetSpeed(value) config.Speed = math.clamp(tonumber(value) or 260, 0, 5000) end
        function module:SetDuration(value) config.Duration = math.clamp(tonumber(value) or 0.36, 0.05, 3) end
        function module:SetHoldMin(value) config.HoldMin = math.clamp(tonumber(value) or 0, 0, 10) end
        function module:SetCooldown(value) config.Cooldown = math.clamp(tonumber(value) or 0.35, 0, 5) end
        function module:SetStopOnHit(value) config.StopOnHit = value == true end
        function module:SetStopOnAttack(value) config.StopOnAttack = value == true end
        function module:SetRequireTool(value) config.RequireTool = value == true end
        function module:GetConfig() return config end

        function module:Arm() trigger() end

        function module:Test()
            local char = lp and lp.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if not hrp then return false end
            hitSnapshots    = nil
            boostPendingEnd = 0
            boostElapsed    = 0
            boostSpeed      = math.clamp(tonumber(config.Speed) or 260, 0, 5000)
            boostTimeLeft   = math.max(0.05, tonumber(config.Duration) or 0.36)
            return true
        end

        function module:Probe()
            local char = lp and lp.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            local vel = hrp and hrp.AssemblyLinearVelocity or Vector3.new()
            local tool = char and char:FindFirstChildOfClass("Tool")
            return {
                tool    = tool and tool.Name or nil,
                mode    = config.Mode,
                speed   = boostSpeed,
                pending = boostPendingEnd,
                left    = boostTimeLeft,
                flat    = Vector3.new(vel.X, 0, vel.Z).Magnitude,
            }
        end

        function module:Destroy()
            cancel()
            if animConn then
                pcall(function() animConn:Disconnect() end)
                animConn = nil
            end
            boundAnimator = nil
            for _, conn in ipairs(connections) do
                pcall(function() conn:Disconnect() end)
            end
            connections = {}
        end

        function module:Bind(tab, side)
            if not tab then return end
            local ok, section = pcall(function()
                return tab:CreateSection(spec.label, "rbxassetid://10734943777", side == "Left" and "Left" or "Right")
            end)
            if not ok or not section then
                warn(("[boost] %s section failed: %s"):format(spec.label, tostring(section)))
                return
            end

            section:AddToggle({
                Name = "Enable " .. spec.label,
                Flag = spec.flag .. "Toggle",
                Default = false,
                Callback = function(v) module:SetEnabled(v) end,
            })

            section:AddDropdown({
                Name = "Mode",
                Flag = spec.flag .. "Mode",
                Options = { "Direct", "Progressive", "Hold" },
                Default = "Direct",
                Callback = function(v) module:SetMode(v) end,
            })

            section:AddSlider({
                Name = "Speed",
                Flag = spec.flag .. "Speed",
                Default = 260, Min = 0, Max = 1000, Decimals = 0, Suffix = " st/s",
                Callback = function(v) module:SetSpeed(v) end,
            })

            section:AddSlider({
                Name = "Duration",
                Flag = spec.flag .. "Duration",
                Default = 0.36, Min = 0.05, Max = 2, Decimals = 2, Suffix = " s",
                Callback = function(v) module:SetDuration(v) end,
            })

            section:AddSlider({
                Name = "Hold before boost",
                Flag = spec.flag .. "HoldMin",
                Default = 0, Min = 0, Max = 10, Decimals = 1, Suffix = " s",
                Callback = function(v) module:SetHoldMin(v) end,
            })

            section:AddSlider({
                Name = "Cooldown",
                Flag = spec.flag .. "Cooldown",
                Default = 0.35, Min = 0, Max = 5, Decimals = 2, Suffix = " s",
                Callback = function(v) module:SetCooldown(v) end,
            })

            section:AddToggle({
                Name = "Require tool",
                Flag = spec.flag .. "RequireTool",
                Default = false,
                Callback = function(v) module:SetRequireTool(v) end,
            })

            section:AddToggle({
                Name = "Stop on hit",
                Flag = spec.flag .. "StopOnHit",
                Default = false,
                Callback = function(v) module:SetStopOnHit(v) end,
            })

            section:AddToggle({
                Name = "Stop on attack",
                Flag = spec.flag .. "StopOnAttack",
                Default = false,
                Callback = function(v) module:SetStopOnAttack(v) end,
            })
        end

        if lp then
            if lp.Character then
                watchCharacter(lp.Character)
                watchTools(lp.Character)
            end
            track(lp.CharacterAdded:Connect(function(character)
                watchCharacter(character)
                watchTools(character)
            end))
        end

        GENV[spec.key] = module
        module:SetEnabled(false)
        return module
    end

    for _, spec in ipairs(SPECS) do
        buildExtender(spec)
    end

end

task.spawn(function()

    local GENV = (type(getgenv) == "function" and getgenv()) or _G
    if GENV.ESPX and GENV.ESPX.destroy then pcall(GENV.ESPX.destroy) end

    local Players = game:GetService("Players")
    local RS = game:GetService("ReplicatedStorage")
    local CollectionService = game:GetService("CollectionService")
    local UIS = game:GetService("UserInputService")
    local RunService = game:GetService("RunService")

    local LP = Players.LocalPlayer
    while not LP do
        Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
        LP = Players.LocalPlayer
    end
    local PG = LP:FindFirstChildOfClass("PlayerGui")
    local ProtectGui = protectgui or (syn and syn.protect_gui) or (function() end)

    local VAULT, VAULT_KIND

    local function resolveVault()
        local env = (type(getgenv) == "function" and getgenv()) or _G
        for _, name in ipairs({ "gethui", "get_hidden_gui" }) do
            local fn = env[name]
            if type(fn) == "function" then
                local ok, res = pcall(fn)
                if ok and typeof(res) == "Instance" then return res, name end
            end
        end
        local ok, core = pcall(function() return game:GetService("CoreGui") end)
        if ok and typeof(core) == "Instance" then return core, "CoreGui" end
        return PG, "PlayerGui"
    end

    VAULT, VAULT_KIND = resolveVault()

    local function pickName(pool)
        return pool[math.random(1, #pool)]
    end

    local NAMES = {
        gui = { "StatusFX", "HintLayer", "ChatBubbles", "NameTags", "DamageNumbers", "InteractPrompt" },
        menu = { "SettingsPanel", "DebugPanel", "ConfigUI", "OptionsMenu", "DevTools" },
        glow = { "Attachments", "Markers", "Indicators", "Guidance", "Waypoints", "TargetLocks" },
        hl = { "Outline", "Rim", "Silhouette", "Edge", "Aura", "Fresnel" },
    }

    local isMobileDevice = (UIS.TouchEnabled and not UIS.KeyboardEnabled) or false

    local CFG = {
        enabled = false,
        refresh = isMobileDevice and 0.08 or 0.05,
        maxDist = 9000000,
        minBox = 10,
        colourBy = "Crew",
        menuKey = Enum.KeyCode.Insert,
        toggleKey = Enum.KeyCode.F8,
        panicKey = Enum.KeyCode.Delete,
        studToMetre = 0.28,
        showSelf = false,
        showDummies = false,

        mobile = {
            enabled = false,
            scale = isMobileDevice and 1.35 or 1.0,
            thickness = isMobileDevice and 2 or 1,
            limitTargets = isMobileDevice and 16 or 28,
            batterySaver = isMobileDevice,
        },

        box = { enabled = false, fill = false, corners = false, shadow = false, thickness = 1 },
        health = { enabled = false, numbers = true },
        armor = { enabled = false, numbers = true },
        name = { enabled = false, upper = true, display = false },
        info = { enabled = false, weapon = false, distance = false, ammo = true, level = true, clan = true, kd = false, icons = false, iconSize = 56, iconBg = false, iconBgAlpha = 0.28, labels = true },
        flags = { enabled = false, safe = false, farm = true, shield = false, downed = true, low = false, crew = false, vehicle = true },
        skeleton = { enabled = false },
        headDot = { enabled = false, ring = true },
        snap = { enabled = false, origin = "Bas" },
        offscreen = { enabled = false },
        glow = { enabled = false, depth = "AlwaysOnTop", fill = 0.70, outline = 0.15 },
        cars = { enabled = false, dist = 900, own = true },

        loot = { enabled = false, dist = 400, names = true, icons = true, cash = true, box = true, weapons = true, items = true },
    }

    local COL = {
        enemy = Color3.fromRGB(255, 96, 96),
        team = Color3.fromRGB(120, 200, 255),
        self = Color3.fromRGB(150, 255, 180),
        dummy = Color3.fromRGB(210, 210, 220),
        accent = Color3.fromRGB(199, 140, 240),
        text = Color3.fromRGB(240, 240, 245),
        skeleton = Color3.fromRGB(255, 255, 255),
        shadow = Color3.fromRGB(0, 0, 0),
        armor = Color3.fromRGB(120, 190, 255),
        car = Color3.fromRGB(255, 200, 90),
        ownCar = Color3.fromRGB(150, 255, 180),
        loot = Color3.fromRGB(255, 232, 140),
        cash = Color3.fromRGB(130, 255, 170),
    }

    local FLAG_COL = {
        CREW = COL.team,
        SAFE = COL.accent,
        FARM = Color3.fromRGB(150, 255, 180),
        SHLD = COL.accent,
        DOWN = Color3.fromRGB(255, 170, 90),
        VEH = COL.car,
        LOW = COL.enemy,
    }

    local POOL = 28
    local CAR_POOL = 32
    local LOOT_POOL = 32
    local BONE_MAX = 17

    local BONE_PAIRS = {
        { "Head", "UpperTorso" }, { "Head", "Torso" },
        { "UpperTorso", "LowerTorso" }, { "Torso", "LowerTorso" },
        { "UpperTorso", "LeftUpperArm" }, { "UpperTorso", "RightUpperArm" },
        { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
        { "LeftUpperArm", "LeftLowerArm" }, { "RightUpperArm", "RightLowerArm" },
        { "LeftLowerArm", "LeftHand" }, { "RightLowerArm", "RightHand" },
        { "Left Arm", "Left Hand" }, { "Right Arm", "Right Hand" },
        { "LowerTorso", "LeftUpperLeg" }, { "LowerTorso", "RightUpperLeg" },
        { "UpperTorso", "LeftUpperLeg" }, { "UpperTorso", "RightUpperLeg" },
        { "LeftUpperLeg", "LeftLowerLeg" }, { "RightUpperLeg", "RightLowerLeg" },
        { "LeftLowerLeg", "LeftFoot" }, { "RightLowerLeg", "RightFoot" },
    }

    local crewSame, shieldActive
    do
        local ok, m = pcall(require, RS:FindFirstChild("CrewShared"))
        if ok and type(m) == "table" and type(m.Same) == "function" then crewSame = m.Same end

        local ok2, m2 = pcall(require, RS:FindFirstChild("SpawnShield"))
        if ok2 and type(m2) == "table" and type(m2.Active) == "function" then shieldActive = m2.Active end
    end

    local armorMax = 50
    do
        local ok, cfgMod = pcall(function()
            local W = RS:FindFirstChild("Weapons")
            return require(W:FindFirstChild("Config"))
        end)
        if ok and type(cfgMod) == "table" and type(cfgMod.Armor) == "table"
            and type(cfgMod.Armor.Max) == "number" and cfgMod.Armor.Max > 0 then
            armorMax = cfgMod.Armor.Max
        end
    end

    local ICONS = {}
    local ICON_SCALE = {}
    do
        local ok, mod = pcall(function()
            local W = RS:FindFirstChild("Weapons")
            return require(W:FindFirstChild("ItemRender"))
        end)
        if ok and type(mod) == "table" then
            if type(mod.ICONS) == "table" then
                for k, v in pairs(mod.ICONS) do
                    if type(k) == "string" and type(v) == "string" then ICONS[k] = v end
                end
            end
            if type(mod.ICON_SCALE) == "table" then
                for k, v in pairs(mod.ICON_SCALE) do
                    if type(k) == "string" and type(v) == "number" then ICON_SCALE[k] = v end
                end
            end
        end
    end

    local ICON_FALLBACK = {
        M4 = "rbxassetid://99230034321091",
        AK = "rbxassetid://88374083994003",
        MP5 = "rbxassetid://140584197844777",
        M60 = "rbxassetid://104919288730042",
        AWP = "rbxassetid://89754564093339",
        DRAGON = "rbxassetid://97967360537032",
        G15 = "rbxassetid://136966356782395",
        RPG = "rbxassetid://109522593682592",
        SPAS12 = "rbxassetid://121892310067592",
        Bandage = "rbxassetid://117244966359387",
        Medkit = "rbxassetid://89172443654483",
        EDrink = "rbxassetid://105091042625442",
        Kevlar = "rbxassetid://135892830255095",
        Batte = "rbxassetid://137307423034588",
        Bayonneta = "rbxassetid://106684487049093",
        BrokenBottle = "rbxassetid://78100922238638",
        Eagle = "rbxassetid://92279551134176",
        M9 = "rbxassetid://125607841667597",
        Uzi = "rbxassetid://99174387664305",
        SawedOff = "rbxassetid://110949306140610",
        Shovel = "rbxassetid://71776501655256",
        Baton = "rbxassetid://95862674796217",
        MetalPipe = "rbxassetid://138154683028157",
        Crowbar = "rbxassetid://121780567496410",
        BrassKnuckle = "rbxassetid://73254698789920",
        RiotShield = "rbxassetid://111379513821371",
        CashBag500K = "rbxassetid://114885548100231",
        CashBag1M = "rbxassetid://74794688886928",
        CashBag3M = "rbxassetid://100891724223164",
        CashBag5M = "rbxassetid://79256367605631",
    }
    for k, v in pairs(ICON_FALLBACK) do
        if ICONS[k] == nil then ICONS[k] = v end
    end

    local ICON_ALIAS = {
        M4A1 = "M4",
        Motor = "M4",
    }

    local iconCache = {}

    local function iconFor(name)
        if type(name) ~= "string" or name == "" then return nil end
        local hit = iconCache[name]
        if hit ~= nil then
            if hit == false then return nil end
            return hit, iconCache[name .. "#s"] or 1
        end

        local id = ICONS[name]
        if not id then
            local alias = ICON_ALIAS[name]
            if alias then id = ICONS[alias] end
        end
        if not id then

            local up = name:upper():gsub("[^%w]", "")
            for k, v in pairs(ICONS) do
                if k:upper():gsub("[^%w]", "") == up then
                    id = v
                    break
                end
            end
        end

        if not id then
            iconCache[name] = false
            return nil
        end
        iconCache[name] = id
        iconCache[name .. "#s"] = ICON_SCALE[name] or 1
        return id, ICON_SCALE[name] or 1
    end

    local LOOT = { tag = nil, colour = nil, cash = nil, ready = false }
    do
        local ok, mod = pcall(function()
            return require(RS:FindFirstChild("LootShared"))
        end)
        if ok and type(mod) == "table" then
            if type(mod.TAG) == "string" then LOOT.tag = mod.TAG end
            if type(mod.Color) == "function" then LOOT.colour = mod.Color end
            if type(mod.CASH_BAGS) == "table" then LOOT.cash = mod.CASH_BAGS end
            LOOT.ready = LOOT.tag ~= nil
        end
    end

    if not LOOT.tag then
        for _, guess in ipairs({ "Loot", "loot", "LootItem", "DroppedLoot" }) do
            if #CollectionService:GetTagged(guess) > 0 then
                LOOT.tag = guess
                break
            end
        end
    end

    local function lootInfo(part)
        local t = part:GetAttribute("T")
        local k = part:GetAttribute("K")
        if type(t) ~= "string" or type(k) ~= "string" then return nil end
        if part:GetAttribute("PickedBy") then return nil end
        return t, k
    end

    local function lootColour(t, k)
        if LOOT.colour then
            local ok, c = pcall(LOOT.colour, k)
            if ok and typeof(c) == "Color3" then return c end
        end
        if LOOT.cash and LOOT.cash[k] then return COL.cash end
        return COL.loot
    end

    local function shortMoney(n)
        n = math.floor(tonumber(n) or 0)
        if n >= 1000000 then
            local m = n / 1000000
            if m == math.floor(m) then return string.format("%dM", math.floor(m)) end
            return string.format("%.1fM", m)
        end
        if n >= 1000 then
            local k = n / 1000
            if k == math.floor(k) then return string.format("%dK", math.floor(k)) end
            return string.format("%.0fK", k)
        end
        return tostring(n)
    end

    local function escapeRich(s)
        return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
    end

    local function healthColour(frac)
        frac = math.clamp(frac, 0, 1)
        return Color3.fromRGB(math.floor(255 * (1 - frac)), math.floor(255 * frac), 70)
    end

    local function colourFor(rec)
        if rec.isSelf then return COL.self end
        if rec.isDummy then return COL.dummy end
        if CFG.colourBy == "Health" then
            return healthColour(rec.health / math.max(rec.maxHealth, 1))
        elseif CFG.colourBy == "Distance" then
            return COL.enemy:Lerp(COL.team, math.clamp(rec.dist / CFG.maxDist, 0, 1))
        end
        if rec.crew then return COL.team end
        if CFG.colourBy == "Team" then
            if rec.teamColour then return rec.teamColour end
            return COL.enemy
        end
        return COL.enemy
    end

    local running = true
    local folder
    local glowSlots = {}

    local function getGlowParent()
        local cam = workspace.CurrentCamera
        if cam and cam:IsDescendantOf(workspace) then return cam end
        return workspace
    end

    local function buildGlow()
        if folder and folder.Parent then return end

        pcall(function()
            local parentTarget = getGlowParent()
            folder = Instance.new("Folder")
            folder.Name = pickName(NAMES.glow)
            folder.Archivable = false
            folder.Parent = parentTarget

            for i = 1, POOL do
                local ok, hl = pcall(function()
                    local h = Instance.new("Highlight")
                    h.Name = pickName(NAMES.hl)
                    h.DepthMode = Enum.HighlightDepthMode.Occluded
                    h.FillColor = COL.enemy
                    h.FillTransparency = 1
                    h.OutlineColor = COL.enemy
                    h.OutlineTransparency = 1
                    h.Archivable = false
                    h.Enabled = false
                    h.Parent = folder
                    return h
                end)
                if ok and hl then
                    glowSlots[i] = hl
                end
            end
        end)
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = pickName(NAMES.gui)
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 2147483000 + math.random(0, 600)
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Archivable = false
    gui.Enabled = true

    pcall(ProtectGui, gui)

    local function mountGui()
        if gui and gui.Parent and gui.Parent.Parent then return true end
        if VAULT then
            local ok = pcall(function() gui.Parent = VAULT end)
            if ok and gui.Parent then return true end
        end
        local okCore, core = pcall(function() return game:GetService("CoreGui") end)
        if okCore and core then
            local ok2 = pcall(function() gui.Parent = core end)
            if ok2 and gui.Parent then return true end
        end
        if PG then
            local ok3 = pcall(function() gui.Parent = PG end)
            if ok3 and gui.Parent then return true end
        end
        return false
    end

    mountGui()

    local function newFrame(parent, z)
        local f = Instance.new("Frame")
        f.BorderSizePixel = 0
        f.BackgroundColor3 = Color3.new(1, 1, 1)
        f.BackgroundTransparency = 0
        f.Visible = false
        f.ZIndex = z or 2
        f.Parent = parent
        return f
    end

    local function strokeOn(f, thickness)
        local s = Instance.new("UIStroke")
        s.Thickness = thickness or 1
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        s.Color = Color3.new(1, 1, 1)
        s.Transparency = 0
        s.Parent = f
        return s
    end

    local function newLabel(parent, width, height, z)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.BorderSizePixel = 0
        l.Font = Enum.Font.GothamMedium
        l.TextSize = 12
        l.TextColor3 = COL.text
        l.TextXAlignment = Enum.TextXAlignment.Center
        l.TextYAlignment = Enum.TextYAlignment.Center
        l.TextStrokeTransparency = 0.45
        l.TextStrokeColor3 = Color3.new(0, 0, 0)
        l.Size = UDim2.fromOffset(width, height)
        l.Text = ""
        l.Visible = false
        l.ZIndex = z or 4
        l.Parent = parent
        return l
    end

    local slots = {}

    do
        for i = 1, POOL do
            local s = {}

            s.fill = newFrame(gui, 1)
            s.shadow = newFrame(gui, 1)
            s.shadow.BackgroundTransparency = 1
            s.shadowStroke = strokeOn(s.shadow, 3)
            s.shadowStroke.Color = COL.shadow
            s.shadowStroke.Transparency = 0.6

            s.box = newFrame(gui, 2)
            s.box.BackgroundTransparency = 1
            s.boxStroke = strokeOn(s.box, CFG.box.thickness)

            s.corners = {}
            for c = 1, 4 do
                s.corners[#s.corners + 1] = newFrame(gui, 3)
                s.corners[#s.corners + 1] = newFrame(gui, 3)
            end

            s.hpBg = newFrame(gui, 2)
            s.hpFill = newFrame(gui, 3)
            s.hpFill.AnchorPoint = Vector2.new(0, 1)
            s.hpText = newLabel(gui, 46, 12, 4)
            s.hpText.TextSize = 10
            s.hpText.RichText = true
            s.hpText.TextXAlignment = Enum.TextXAlignment.Right

            s.arBg = newFrame(gui, 2)
            s.arFill = newFrame(gui, 3)
            s.arFill.AnchorPoint = Vector2.new(0, 1)
            s.arText = newLabel(gui, 50, 12, 4)
            s.arText.TextSize = 10
            s.arText.RichText = true
            s.arText.TextXAlignment = Enum.TextXAlignment.Left

            s.name = newLabel(gui, 260, 15, 4)
            s.name.Font = Enum.Font.GothamBold
            s.name.TextSize = 12
            s.name.RichText = true

            s.info = newLabel(gui, 260, 12, 4)
            s.info.TextSize = 11
            s.info.RichText = true
            s.info.TextColor3 = Color3.fromRGB(220, 220, 228)

            s.wiconBg = Instance.new("Frame")
            s.wiconBg.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
            s.wiconBg.BackgroundTransparency = 0.28
            s.wiconBg.BorderSizePixel = 0
            s.wiconBg.AnchorPoint = Vector2.new(0.5, 1)
            s.wiconBg.Size = UDim2.fromOffset(40, 40)
            s.wiconBg.Position = UDim2.fromOffset(-9999, -9999)
            s.wiconBg.Visible = false
            s.wiconBg.ZIndex = 7
            s.wiconBg.Parent = gui

            local wcorner = Instance.new("UICorner")
            wcorner.CornerRadius = UDim.new(0, 4)
            wcorner.Parent = s.wiconBg

            local wstroke = Instance.new("UIStroke")
            wstroke.Color = Color3.fromRGB(0, 0, 0)
            wstroke.Thickness = 1
            wstroke.Transparency = 0.25
            wstroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            wstroke.Parent = s.wiconBg

            s.wicon = Instance.new("ImageLabel")
            s.wicon.BackgroundTransparency = 1
            s.wicon.BorderSizePixel = 0
            s.wicon.ImageTransparency = 0
            s.wicon.ScaleType = Enum.ScaleType.Fit
            s.wicon.AnchorPoint = Vector2.new(0.5, 1)
            s.wicon.Size = UDim2.fromOffset(32, 32)
            s.wicon.Position = UDim2.fromOffset(-9999, -9999)
            s.wicon.Visible = false
            s.wicon.ZIndex = 8
            s.wicon.Parent = gui

            s.flags = {}
            for f = 1, 7 do
                local fl = newLabel(gui, 64, 11, 4)
                fl.TextSize = 10
                fl.TextXAlignment = Enum.TextXAlignment.Left
                s.flags[f] = fl
            end

            s.head = newFrame(gui, 4)
            local uc = Instance.new("UICorner")
            uc.CornerRadius = UDim.new(0.5, 0)
            uc.Parent = s.head
            s.headStroke = strokeOn(s.head, 1)

            s.snap = newFrame(gui, 1)
            s.snap.AnchorPoint = Vector2.new(0.5, 0.5)

            s.bones = {}
            for b = 1, BONE_MAX do
                local seg = newFrame(gui, 2)
                seg.AnchorPoint = Vector2.new(0.5, 0.5)
                s.bones[b] = seg
            end

            s.arrow = newFrame(gui, 5)
            s.arrow.AnchorPoint = Vector2.new(0.5, 0.5)
            s.arrow.Rotation = 45
            s.arrowText = newLabel(gui, 60, 12, 5)
            s.arrowText.TextSize = 10

            s.model = nil
            s.bonePairs = nil
            s.colour = nil
            s.shown = false
            slots[i] = s
        end
    end

    local carSlots = {}
    do
        for i = 1, CAR_POOL do
            local s = {}
            s.dot = newFrame(gui, 2)
            s.dot.Size = UDim2.fromOffset(6, 6)
            s.dot.AnchorPoint = Vector2.new(0.5, 0.5)
            s.label = newLabel(gui, 150, 12, 4)
            s.label.TextSize = 10
            s.label.TextXAlignment = Enum.TextXAlignment.Left
            s.shown = false
            carSlots[i] = s
        end
    end

    local lootSlots = {}
    do
        for i = 1, LOOT_POOL do
            local s = {}
            s.box = newFrame(gui, 3)
            s.box.BackgroundTransparency = 1
            s.stroke = strokeOn(s.box, 1)
            s.label = newLabel(gui, 160, 12, 4)
            s.label.TextSize = 10
            s.label.TextXAlignment = Enum.TextXAlignment.Left
            s.icon = Instance.new("ImageLabel")
            s.icon.BackgroundTransparency = 1
            s.icon.BorderSizePixel = 0
            s.icon.ScaleType = Enum.ScaleType.Fit
            s.icon.Size = UDim2.fromOffset(18, 18)
            s.icon.Visible = false
            s.icon.ZIndex = 4
            s.icon.Parent = gui
            s.shown = false
            lootSlots[i] = s
        end
    end

    local function applyMobileScaling()
        local mob = CFG.mobile
        local sFactor = (mob and mob.enabled and mob.scale) or 1.0
        local th = (mob and mob.enabled and mob.thickness) or (CFG.box and CFG.box.thickness) or 1

        if CFG.box then
            CFG.box.thickness = th
        end

        for i = 1, #slots do
            local s = slots[i]
            if s then
                s.name.TextSize = math.floor(12 * sFactor)
                s.info.TextSize = math.floor(11 * sFactor)
                s.hpText.TextSize = math.floor(10 * sFactor)
                s.arText.TextSize = math.floor(10 * sFactor)
                s.arrowText.TextSize = math.floor(10 * sFactor)
                s.boxStroke.Thickness = th
                s.headStroke.Thickness = th
                for f = 1, #s.flags do
                    s.flags[f].TextSize = math.floor(10 * sFactor)
                end
            end
        end

        for i = 1, #carSlots do
            local c = carSlots[i]
            if c then
                c.label.TextSize = math.floor(10 * sFactor)
                c.dot.Size = UDim2.fromOffset(math.floor(6 * sFactor), math.floor(6 * sFactor))
            end
        end

        for i = 1, #lootSlots do
            local l = lootSlots[i]
            if l then
                l.label.TextSize = math.floor(10 * sFactor)
                l.stroke.Thickness = th
            end
        end
    end

    applyMobileScaling()

    local orderBuf = {}

    local function project(pos)
        local cam = workspace.CurrentCamera
        if not cam then return nil end
        local ok, p = pcall(cam.WorldToViewportPoint, cam, pos)
        if ok and typeof(p) == "Vector3" then
            if p.Z <= 0.15 then return nil end
            return Vector2.new(p.X, p.Y), p.Z
        end
        local rel = cam.CFrame:PointToObjectSpace(pos)
        local depth = -rel.Z
        if depth <= 0.15 then return nil end
        local vp = cam.ViewportSize
        local tanHalf = math.tan(math.rad(cam.FieldOfView) * 0.5)
        local scale = (vp.Y * 0.5) / math.max(tanHalf, 0.01)
        local x = vp.X * 0.5 + (rel.X / depth) * scale
        local y = vp.Y * 0.5 - (rel.Y / depth) * scale
        return Vector2.new(x, y), depth
    end

    local function findPart(model, name)
        local direct = model:FindFirstChild(name)
        if direct and direct:IsA("BasePart") then return direct end

        for _, child in ipairs(model:GetChildren()) do
            if child:IsA("Model") or child:IsA("Folder") then
                local nested = child:FindFirstChild(name)
                if nested and nested:IsA("BasePart") then return nested end
            end
        end
        return nil
    end

    local function resolveBones(model)
        local list = {}
        for _, pair in ipairs(BONE_PAIRS) do
            if #list >= BONE_MAX then break end
            local a = findPart(model, pair[1])
            local b = findPart(model, pair[2])
            if a and b then
                list[#list + 1] = { a, b }
            end
        end
        return list
    end

    local recs = {}
    local recCount = 0
    local boxList = {}
    local boxCount = 0
    local carList = {}
    local carCount = 0
    local lootList = {}
    local lootCount = 0
    local stats = { targets = 0, used = 0, ms = 0, cars = 0, loot = 0 }
    local seenModels = {}

    local function nextRec()
        recCount = recCount + 1
        local r = recs[recCount]
        if not r then
            r = {}
            recs[recCount] = r
        end
        return r
    end

    local function keyOfTool(tool)
        if not tool then return nil end
        local key = tool:GetAttribute("Weapon")
        if type(key) ~= "string" or key == "" then key = tool:GetAttribute("Melee") end
        if type(key) ~= "string" or key == "" then key = tool:GetAttribute("Item") end
        if type(key) ~= "string" or key == "" then key = tool.Name end
        return key
    end

    local function weaponOf(model)
        local tool = model:FindFirstChildOfClass("Tool")
        if not tool then

            local fx = model:FindFirstChild("GunFX")
            if fx then tool = fx:FindFirstChildOfClass("Tool") end
        end
        if tool then return keyOfTool(tool), tool end
        return nil
    end

    local function consider(model, plr, origin, isSelf)
        seenModels[model] = true
        local hrp = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso") or model.PrimaryPart
        local head = model:FindFirstChild("Head") or hrp
        local hum = model:FindFirstChildOfClass("Humanoid")
        if not (hrp and head) then return end
        if hum and hum.Health <= 0 then return end

        local d = (hrp.Position - origin).Magnitude
        if d > CFG.maxDist then return end

        local rec = nextRec()
        rec.model = model
        rec.root = hrp
        rec.head = head
        rec.humanoid = hum
        rec.health = hum and hum.Health or 0
        rec.maxHealth = hum and hum.MaxHealth or 0
        rec.dist = d
        rec.isSelf = isSelf == true
        rec.isDummy = plr == nil
        rec.name = plr and plr.Name or model.Name
        rec.display = plr and plr.DisplayName or model.Name

        local wname, tool = weaponOf(model)
        rec.weapon = wname

        rec.ammo = tool and tonumber(tool:GetAttribute("Ammo")) or nil
        rec.mag = tool and tonumber(tool:GetAttribute("MagSize")) or nil
        rec.reserve = tool and tonumber(tool:GetAttribute("Reserve")) or nil

        rec.armor = tonumber(model:GetAttribute("Armor")) or 0
        rec.farm = model:GetAttribute("InFarmZone") == true
        rec.pvpSafe = model:GetAttribute("PvPSafe") == true
        rec.sitting = hum and hum.Sit == true or false

        rec.level = plr and tonumber(plr:GetAttribute("Level")) or nil
        rec.bounty = nil
        rec.race = nil
        if plr then

            local data = plr:FindFirstChild("Data")
            if not rec.level and data then
                local lvl = data:FindFirstChild("Level")
                if lvl then rec.level = tonumber(lvl.Value) end
            end
            local stats = plr:FindFirstChild("leaderstats")
            local bounty = stats and stats:FindFirstChild("Bounty/Honor")
            if bounty then rec.bounty = tonumber(bounty.Value) end
            if data then
                local race = data:FindFirstChild("Race")
                if race and race:IsA("StringValue") then rec.race = race.Value end
            end
        end
        rec.kills = plr and tonumber(plr:GetAttribute("Stat_Kills")) or nil
        rec.deaths = plr and tonumber(plr:GetAttribute("Stat_Deaths")) or nil
        rec.clanTag = plr and plr:GetAttribute("ClanTag") or nil
        rec.clanColour = plr and plr:GetAttribute("ClanColor") or nil
        rec.crewName = plr and plr:GetAttribute("CrewName") or nil

        rec.teamColour = nil
        rec.crew = false
        if plr and not isSelf then
            if crewSame then
                local ok, same = pcall(crewSame, LP, model)
                rec.crew = (ok and same == true)
            end
            if plr.TeamColor then
                pcall(function() rec.teamColour = plr.TeamColor.Color end)
            end
        end

        rec.safe = model:GetAttribute("InSafeZone") == true
        rec.downed = model:GetAttribute("Downed") == true
        rec.shield = false
        if shieldActive then
            local ok, active = pcall(shieldActive, model)
            rec.shield = (ok and active == true)
        end

        rec.colour = colourFor(rec)
        return rec
    end

    local lootCandidates = {}
    local lootNextScan = 0

    local function refreshLoot()
        lootCandidates = {}
        if LOOT.tag then
            for _, inst in ipairs(CollectionService:GetTagged(LOOT.tag)) do
                if inst:IsA("BasePart") then
                    lootCandidates[#lootCandidates + 1] = inst
                end
            end
            return
        end

        local n = 0
        for _, child in ipairs(workspace:GetChildren()) do
            if n >= 400 then break end
            if child:IsA("BasePart") and child:GetAttribute("T") ~= nil then
                lootCandidates[#lootCandidates + 1] = child
                n = n + 1
            elseif child:IsA("Model") or child:IsA("Folder") then
                for _, sub in ipairs(child:GetChildren()) do
                    if n >= 400 then break end
                    if sub:IsA("BasePart") and sub:GetAttribute("T") ~= nil then
                        lootCandidates[#lootCandidates + 1] = sub
                        n = n + 1
                    end
                end
            end
        end
    end

    local lootTmp = {}

    local function tick()
        recCount = 0
        boxCount = 0
        stats.targets = 0
        stats.used = 0
        table.clear(seenModels)

        pcall(buildGlow)
        local cam = workspace.CurrentCamera
        if not cam then return end
        if folder and folder.Parent ~= cam then
            pcall(function() folder.Parent = cam end)
        end
        mountGui()
        if not CFG.enabled then
            for i = 1, POOL do
                local hl = glowSlots[i]
                if hl then
                    hl.Enabled = false
                    hl.Adornee = nil
                end
            end
            return
        end

        local origin = cam.CFrame.Position

        for _, plr in ipairs(Players:GetPlayers()) do
            local isSelf = plr == LP
            if (not isSelf) or CFG.showSelf then
                local char = plr.Character
                if char then consider(char, plr, origin, isSelf) end
            end
        end

        -- Player.Character can be nil or stale on streaming/reparenting games; scan live rigs too.
        local scanned = 0
        for _, model in ipairs(workspace:GetChildren()) do
            if scanned >= 400 then break end
            scanned = scanned + 1
            if model:IsA("Model") and not seenModels[model] and model:FindFirstChildOfClass("Humanoid") then
                local owner = Players:GetPlayerFromCharacter(model)
                if owner and (owner ~= LP or CFG.showSelf) then
                    consider(model, owner, origin, owner == LP)
                end
            end
        end

        if CFG.showDummies then
            local dummies = workspace:FindFirstChild("Dummies")
            if not dummies then
                local tz = workspace:FindFirstChild("TestZone")
                if tz then dummies = tz:FindFirstChild("Dummies") end
            end

            if not dummies then dummies = workspace:FindFirstChild("Enemies") end
            if dummies then
                for _, model in ipairs(dummies:GetChildren()) do
                    if model:IsA("Model") then consider(model, nil, origin, false) end
                end
            end
        end

        stats.targets = recCount

        local maxAllowed = (CFG.mobile and CFG.mobile.enabled and CFG.mobile.limitTargets) or POOL
        local maxT = math.min(recCount, maxAllowed)

        for r = 1, recCount do orderBuf[r] = recs[r] end
        for r = recCount + 1, #orderBuf do orderBuf[r] = nil end
        if recCount > 1 then
            table.sort(orderBuf, function(a, b) return a.dist < b.dist end)
        end
        local order = orderBuf

        for i = 1, POOL do
            local hl = glowSlots[i]
            local rec = order[i]
            if not hl then break end
            if rec and CFG.glow.enabled then
                if hl.Adornee ~= rec.model then hl.Adornee = rec.model end
                if hl.FillColor ~= rec.colour then
                    hl.FillColor = rec.colour
                    hl.OutlineColor = rec.colour
                end
                hl.FillTransparency = CFG.glow.fill
                hl.OutlineTransparency = CFG.glow.outline
                hl.DepthMode = CFG.glow.depth == "Occluded"
                    and Enum.HighlightDepthMode.Occluded
                    or Enum.HighlightDepthMode.AlwaysOnTop
                if not hl.Enabled then hl.Enabled = true end
            elseif hl.Enabled then
                hl.Enabled = false
                hl.Adornee = nil
            end
        end

        for r = 1, recCount do
            if boxCount >= POOL then break end
            local rec = order[r]
            boxCount = boxCount + 1
            local e = boxList[boxCount]
            if not e then
                e = {}
                boxList[boxCount] = e
            end
            e.model = rec.model
            e.root = rec.root
            e.head = rec.head
            e.humanoid = rec.humanoid
            e.health = rec.health
            e.maxHealth = rec.maxHealth
            e.armor = rec.armor
            e.dist = rec.dist
            e.metres = math.floor(rec.dist * CFG.studToMetre + 0.5)
            e.name = rec.name
            e.display = rec.display
            e.weapon = rec.weapon
            e.icon, e.iconScale = iconFor(rec.weapon)
            e.ammo = rec.ammo
            e.mag = rec.mag
            e.reserve = rec.reserve
            e.level = rec.level
            e.kills = rec.kills
            e.bounty = rec.bounty
            e.race = rec.race
            e.deaths = rec.deaths
            e.clanTag = rec.clanTag
            e.clanColour = rec.clanColour
            e.crew = rec.crew
            e.colour = rec.colour
            e.flags = e.flags or {}
            local n = 0
            if CFG.flags.enabled then
                if CFG.flags.crew and rec.crew then
                    n = n + 1
                    e.flags[n] = "CREW"
                end
                if CFG.flags.safe and rec.safe then
                    n = n + 1
                    e.flags[n] = "SAFE"
                end
                if CFG.flags.farm and rec.farm then
                    n = n + 1
                    e.flags[n] = "FARM"
                end
                if CFG.flags.shield and rec.shield then
                    n = n + 1
                    e.flags[n] = "SHLD"
                end
                if CFG.flags.downed and rec.downed then
                    n = n + 1
                    e.flags[n] = "DOWN"
                end
                if CFG.flags.vehicle and rec.sitting then
                    n = n + 1
                    e.flags[n] = "VEH"
                end
                if CFG.flags.low and rec.health < 30 then
                    n = n + 1
                    e.flags[n] = "LOW"
                end
            end
            e.flagCount = n
        end

        carCount = 0
        if CFG.cars.enabled then
            local cars = CollectionService:GetTagged("Vehicle")
            for i = 1, #cars do
                if carCount >= CAR_POOL then break end
                local car = cars[i]
                local pos
                if car:IsA("Model") then
                    local ok, pivot = pcall(function() return car:GetPivot().Position end)
                    if ok then pos = pivot end
                elseif car:IsA("BasePart") then
                    pos = car.Position
                end
                if pos then
                    local d = (pos - origin).Magnitude
                    if d <= CFG.cars.dist then
                        carCount = carCount + 1
                        local e = carList[carCount]
                        if not e then
                            e = {}
                            carList[carCount] = e
                        end
                        e.pos = pos
                        e.metres = math.floor(d * CFG.studToMetre + 0.5)
                        e.name = car.Name
                        e.own = CFG.cars.own and car:GetAttribute("OwnerId") == LP.UserId
                        e.colour = e.own and COL.ownCar or COL.car
                    end
                end
            end
        end
        stats.cars = carCount

        lootCount = 0
        if CFG.loot.enabled then
            local now = os.clock()
            if now >= lootNextScan then
                lootNextScan = now + 2
                pcall(refreshLoot)
            end

            local n = 0
            for i = 1, #lootCandidates do
                local part = lootCandidates[i]
                if part and part.Parent then
                    local t, k = lootInfo(part)
                    if t and k then
                        local isWeapon = t ~= "I"
                        if (isWeapon and CFG.loot.weapons) or (not isWeapon and CFG.loot.items) then
                            local pos = part.Position
                            local d = (pos - origin).Magnitude
                            if d <= CFG.loot.dist then
                                n = n + 1
                                local e = lootTmp[n]
                                if not e then
                                    e = {}
                                    lootTmp[n] = e
                                end
                                e.pos = pos
                                e.dist = d
                                e.metres = math.floor(d * CFG.studToMetre + 0.5)
                                e.t = t
                                e.k = k
                                e.cash = LOOT.cash and LOOT.cash[k] or nil
                                e.colour = lootColour(t, k)
                                e.icon = CFG.loot.icons and iconFor(k) or nil
                            end
                        end
                    end
                end
            end

            if n > 0 then
                local keep = math.min(n, LOOT_POOL)
                local picked = {}
                for i = 1, n do picked[i] = lootTmp[i] end
                table.sort(picked, function(a, b) return a.dist < b.dist end)
                for i = 1, keep do lootList[i] = picked[i] end
                lootCount = keep
            end
        end
        stats.loot = lootCount
    end

    local function hideSlot(s)

        if s.wicon.Visible then
            s.wicon.Visible = false
            s.wicon.Position = UDim2.fromOffset(-9999, -9999)
            s.wiconBg.Visible = false
            s.wiconBg.Position = UDim2.fromOffset(-9999, -9999)
        end
        if not s.shown then return end
        s.shown = false
        s.box.Visible = false
        s.fill.Visible = false
        s.shadow.Visible = false
        for i = 1, #s.corners do s.corners[i].Visible = false end
        s.hpBg.Visible = false
        s.hpFill.Visible = false
        s.hpText.Visible = false
        s.arBg.Visible = false
        s.arFill.Visible = false
        s.arText.Visible = false
        s.name.Visible = false
        s.info.Visible = false
        s.wicon.Visible = false
        for i = 1, #s.flags do s.flags[i].Visible = false end
        s.head.Visible = false
        s.snap.Visible = false
        s.arrow.Visible = false
        s.arrowText.Visible = false
        for i = 1, BONE_MAX do s.bones[i].Visible = false end
        s.model = nil
        s.bonePairs = nil
    end

    local function setPos(f, x, y, w, h)
        f.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
        f.Size = UDim2.fromOffset(math.max(math.floor(w), 1), math.max(math.floor(h), 1))
    end

    local function drawSlot(s, e)
        local cam = workspace.CurrentCamera
        if not cam then
            hideSlot(s)
            return
        end

        local vp = cam.ViewportSize
        local headPos = e.head.Position + Vector3.new(0, e.head.Size.Y * 0.5 + 0.35, 0)
        local hipHeight = (e.humanoid and e.humanoid.HipHeight) or 2
        local footPos = e.root.Position - Vector3.new(0, hipHeight + e.root.Size.Y * 0.5, 0)

        local top = project(headPos)
        local bottom = project(footPos)

        if not (top and bottom) then
            if CFG.offscreen.enabled then
                local rel = cam.CFrame:PointToObjectSpace(e.root.Position)
                local dx, dy = rel.X, -rel.Y
                if -rel.Z < 0 then dx, dy = -dx, -dy end
                local len = math.max(math.sqrt(dx * dx + dy * dy), 0.001)
                local cx, cy = vp.X * 0.5, vp.Y * 0.5
                local radius = math.min(cx, cy) - 46
                local ax = cx + (dx / len) * radius
                local ay = cy + (dy / len) * radius
                s.arrow.Visible = true
                s.arrow.BackgroundColor3 = e.colour
                setPos(s.arrow, ax - 4, ay - 4, 8, 8)
                s.arrowText.Visible = true
                s.arrowText.Text = string.format("%dm", e.metres or 0)
                s.arrowText.TextColor3 = e.colour
                s.arrowText.Position = UDim2.fromOffset(math.floor(ax - 30), math.floor(ay + 8))
                s.arrowText.Size = UDim2.fromOffset(60, 12)
                s.box.Visible = false
                s.fill.Visible = false
                s.shadow.Visible = false
                s.snap.Visible = false
                s.name.Visible = false
                s.info.Visible = false
                s.wicon.Visible = false
                s.hpBg.Visible = false
                s.hpFill.Visible = false
                s.hpText.Visible = false
                s.arBg.Visible = false
                s.arFill.Visible = false
                s.arText.Visible = false
                s.head.Visible = false
                for i = 1, #s.corners do s.corners[i].Visible = false end
                for i = 1, #s.flags do s.flags[i].Visible = false end
                for i = 1, BONE_MAX do s.bones[i].Visible = false end
                s.shown = false
                return
            end
            hideSlot(s)
            return
        end

        s.arrow.Visible = false
        s.arrowText.Visible = false

        local boxH = bottom.Y - top.Y

        if boxH < CFG.minBox then boxH = CFG.minBox end

        local w = boxH * 0.42
        local x = top.X - w * 0.5
        local y = top.Y
        local colour = e.colour

        s.shown = true
        s.model = e.model

        if CFG.box.enabled and CFG.box.fill then
            s.fill.Visible = true
            s.fill.BackgroundColor3 = colour
            s.fill.BackgroundTransparency = 0.82
            setPos(s.fill, x, y, w, boxH)
        else
            s.fill.Visible = false
        end

        if CFG.box.enabled and CFG.box.shadow then
            s.shadow.Visible = true
            s.shadowStroke.Color = COL.shadow
            setPos(s.shadow, x - 1, y - 1, w + 2, boxH + 2)
        else
            s.shadow.Visible = false
        end

        if CFG.box.enabled then
            s.box.Visible = true
            s.boxStroke.Thickness = CFG.box.thickness
            s.boxStroke.Color = colour
            s.boxStroke.Transparency = 0
            setPos(s.box, x, y, w, boxH)
        else
            s.box.Visible = false
        end

        if CFG.box.enabled and CFG.box.corners then
            local arm = math.min(math.max(boxH * 0.12, 5), 12)
            local t = CFG.box.thickness
            local gx, gy = math.floor(x), math.floor(y)
            local gw, gh = math.floor(w), math.floor(boxH)
            local pts = {
                { gx, gy },
                { gx + gw - arm, gy },
                { gx, gy + gh - t },
                { gx + gw - arm, gy + gh - t },
            }
            for c = 1, 4 do
                local hf = s.corners[(c - 1) * 2 + 1]
                local vf = s.corners[(c - 1) * 2 + 2]
                hf.Visible = true
                vf.Visible = true
                hf.BackgroundColor3 = colour
                vf.BackgroundColor3 = colour
                setPos(hf, pts[c][1], pts[c][2], arm, t)
                local vy = (c <= 2) and pts[c][2] or (pts[c][2] - (arm - t))
                local vx = (c % 2 == 1) and pts[c][1] or (pts[c][1] + (arm - t))
                setPos(vf, vx, vy, t, arm)
            end
        else
            for i = 1, #s.corners do s.corners[i].Visible = false end
        end

        if CFG.health.enabled then
            local frac = math.clamp(e.health / math.max(e.maxHealth, 1), 0, 1)
            s.hpBg.Visible = true
            s.hpBg.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
            s.hpBg.BackgroundTransparency = 0.35
            setPos(s.hpBg, x - 6, y, 3, boxH)
            s.hpFill.Visible = true
            s.hpFill.BackgroundColor3 = healthColour(frac)
            s.hpFill.BackgroundTransparency = 0
            s.hpFill.Position = UDim2.fromOffset(math.floor(x - 6), math.floor(y + boxH))
            s.hpFill.Size = UDim2.fromOffset(3, math.max(math.floor(boxH * frac), 0))

            if CFG.health.numbers then

                local hpTxt = tostring(math.floor(e.health))
                if CFG.info.labels then
                    hpTxt = "<font color='#8A8A96'>PV</font> " .. hpTxt
                end
                s.hpText.Visible = true
                s.hpText.Text = hpTxt
                s.hpText.TextColor3 = healthColour(frac)
                s.hpText.Position = UDim2.fromOffset(math.floor(x - 54), math.floor(y + boxH * 0.5 - 6))
                s.hpText.Size = UDim2.fromOffset(46, 12)
            else
                s.hpText.Visible = false
            end
        else
            s.hpBg.Visible = false
            s.hpFill.Visible = false
            s.hpText.Visible = false
        end

        local armor = e.armor or 0
        if CFG.armor.enabled and armor > 0 then
            local frac = math.clamp(armor / armorMax, 0, 1)
            s.arBg.Visible = true
            s.arBg.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
            s.arBg.BackgroundTransparency = 0.35
            setPos(s.arBg, x + w + 3, y, 3, boxH)
            s.arFill.Visible = true
            s.arFill.BackgroundColor3 = COL.armor
            s.arFill.AnchorPoint = Vector2.new(0, 1)
            s.arFill.Position = UDim2.fromOffset(math.floor(x + w + 3), math.floor(y + boxH))
            s.arFill.Size = UDim2.fromOffset(3, math.max(math.floor(boxH * frac), 0))

            if CFG.armor.numbers then
                local arTxt = tostring(math.floor(armor))
                if CFG.info.labels then
                    arTxt = "<font color='#8A8A96'>ARM</font> " .. arTxt
                end
                s.arText.Visible = true
                s.arText.Text = arTxt
                s.arText.TextColor3 = COL.armor
                s.arText.Position = UDim2.fromOffset(math.floor(x + w + 8), math.floor(y + boxH * 0.5 - 6))
                s.arText.Size = UDim2.fromOffset(50, 12)
            else
                s.arText.Visible = false
            end
        else
            s.arBg.Visible = false
            s.arFill.Visible = false
            s.arText.Visible = false
        end

        if CFG.name.enabled then
            s.name.Visible = true
            local nm = (CFG.name.display and e.display) or e.name or ""
            if #nm > 18 then nm = nm:sub(1, 18) end
            if CFG.name.upper then nm = nm:upper() end

            local txt = escapeRich(nm)
            if CFG.info.level and e.level then
                if CFG.info.labels then
                    txt = string.format("<font color='#8A8A96'>NIV %d</font>  %s", e.level, txt)
                else
                    txt = string.format("<font color='#8A8A96'>[%d]</font> %s", e.level, txt)
                end
            end
            if CFG.info.race ~= false and type(e.race) == "string" and e.race ~= "" then
                txt = "<font color='#7FB2FF'>" .. escapeRich(e.race) .. "</font> " .. txt
            end
            if CFG.info.clan and type(e.clanTag) == "string" and e.clanTag ~= "" then
                local hex = "C78CF0"
                local cc = e.clanColour
                if typeof(cc) == "Color3" then
                    local ok, hexOut = pcall(function() return cc:ToHex() end)
                    if ok and type(hexOut) == "string" and #hexOut == 6 then hex = hexOut end
                end
                txt = "<font color='#" .. hex .. "'>[" .. escapeRich(e.clanTag) .. "]</font> " .. txt
            end

            s.name.Text = txt
            s.name.TextColor3 = COL.text
            s.name.Position = UDim2.fromOffset(math.floor(x + w * 0.5 - 130), math.floor(y - 16))
            s.name.Size = UDim2.fromOffset(260, 14)
        else
            s.name.Visible = false
        end

        if CFG.info.enabled then
            local SEP = "  <font color='#5C5C68'>|</font>  "
            local lab = CFG.info.labels
            local parts = {}
            if CFG.info.weapon and e.weapon then
                parts[#parts + 1] = escapeRich(e.weapon)
            end
            if CFG.info.ammo and e.ammo then
                local a = tostring(e.ammo)
                if e.mag then a = a .. "/" .. tostring(e.mag) end
                if lab then a = "<font color='#8A8A96'>MUN</font> " .. a end
                parts[#parts + 1] = a
            end
            if CFG.info.kd and e.bounty then
                local bt = tostring(e.bounty)
                if lab then bt = "<font color='#8A8A96'>BOUNTY</font> " .. bt end
                parts[#parts + 1] = bt
            elseif CFG.info.kd and e.kills then
                local kd = tostring(e.kills)
                if e.deaths then kd = kd .. "/" .. tostring(e.deaths) end
                if lab then kd = "<font color='#8A8A96'>K/D</font> " .. kd end
                parts[#parts + 1] = kd
            end
            if CFG.info.distance then
                parts[#parts + 1] = string.format("%dm", e.metres or 0)
            end

            if #parts > 0 then
                s.info.Visible = true
                s.info.Text = table.concat(parts, SEP)
                s.info.Position = UDim2.fromOffset(math.floor(x + w * 0.5 - 180), math.floor(y + boxH + 2))
                s.info.Size = UDim2.fromOffset(360, 12)
            else
                s.info.Visible = false
            end
        else
            s.info.Visible = false
        end

        if CFG.info.icons and e.icon then
            local sz = math.max(math.floor(CFG.info.iconSize or 56), 12)
            local pad = math.max(math.floor(sz * 0.16), 4)
            local cx = math.floor(x + w * 0.5)
            local cy = math.floor(y - 18)

            s.wiconBg.Visible = CFG.info.iconBg ~= false
            s.wiconBg.Size = UDim2.fromOffset(sz + pad * 2, sz + pad * 2)
            s.wiconBg.Position = UDim2.fromOffset(cx, cy + pad)
            s.wiconBg.BackgroundTransparency = CFG.info.iconBgAlpha or 0.28

            s.wicon.Visible = true
            s.wicon.Image = e.icon
            s.wicon.Size = UDim2.fromOffset(sz, sz)
            s.wicon.Position = UDim2.fromOffset(cx, cy)
        elseif s.wicon.Visible then
            s.wicon.Visible = false
            s.wiconBg.Visible = false
        end

        if CFG.flags.enabled and e.flagCount > 0 then
            for i = 1, #s.flags do
                local fl = s.flags[i]
                if i <= e.flagCount then
                    local tag = e.flags[i]
                    fl.Visible = true
                    fl.Text = tag
                    fl.TextColor3 = FLAG_COL[tag] or COL.text
                    fl.Position = UDim2.fromOffset(math.floor(x + w + 42), math.floor(y + (i - 1) * 11))
                    fl.Size = UDim2.fromOffset(64, 11)
                else
                    fl.Visible = false
                end
            end
        else
            for i = 1, #s.flags do s.flags[i].Visible = false end
        end

        if CFG.headDot.enabled then
            local hp = project(headPos)
            if hp then
                local r = math.max(2.5, boxH * 0.045)
                s.head.Visible = true
                s.head.BackgroundColor3 = colour
                if CFG.headDot.ring then
                    s.headStroke.Transparency = 0
                    s.headStroke.Color = Color3.fromRGB(255, 255, 255)
                    s.headStroke.Thickness = 1
                else
                    s.headStroke.Transparency = 1
                end
                s.head.Position = UDim2.fromOffset(math.floor(hp.X - r), math.floor(hp.Y - r))
                s.head.Size = UDim2.fromOffset(math.floor(r * 2), math.floor(r * 2))
            else
                s.head.Visible = false
            end
        else
            s.head.Visible = false
        end

        if CFG.snap.enabled then
            local anchorY, edgeY
            if CFG.snap.origin == "Haut" then
                anchorY = 0
                edgeY = y
            elseif CFG.snap.origin == "Milieu" then
                anchorY = vp.Y * 0.5
                edgeY = y + boxH * 0.5
            else
                anchorY = vp.Y
                edgeY = y + boxH
            end
            local cx = vp.X * 0.5
            local bx = x + w * 0.5
            local dx, dy = bx - cx, edgeY - anchorY
            local len = math.sqrt(dx * dx + dy * dy)
            if len >= 2 then
                s.snap.Visible = true
                s.snap.BackgroundColor3 = colour
                s.snap.BackgroundTransparency = 0.55
                s.snap.Size = UDim2.fromOffset(math.floor(len), 1)
                s.snap.Position = UDim2.fromOffset(math.floor((cx + bx) * 0.5), math.floor((anchorY + edgeY) * 0.5))
                s.snap.Rotation = math.deg(math.atan2(dy, dx))
            else
                s.snap.Visible = false
            end
        else
            s.snap.Visible = false
        end

        if CFG.skeleton.enabled then
            if s.bonePairs == nil or s.boneModel ~= e.model then
                s.bonePairs = resolveBones(e.model)
                s.boneModel = e.model
            end
            for i = 1, BONE_MAX do
                local seg = s.bones[i]
                local pair = s.bonePairs[i]
                if pair then
                    local p1 = project(pair[1].Position)
                    local p2 = project(pair[2].Position)
                    if p1 and p2 then
                        local dx, dy = p2.X - p1.X, p2.Y - p1.Y
                        local len = math.sqrt(dx * dx + dy * dy)
                        if len >= 2 then
                            seg.Visible = true
                            seg.BackgroundColor3 = COL.skeleton
                            seg.BackgroundTransparency = 0.1
                            seg.Size = UDim2.fromOffset(math.floor(len), CFG.box.thickness)
                            seg.Position = UDim2.fromOffset(math.floor((p1.X + p2.X) * 0.5), math.floor((p1.Y + p2.Y) * 0.5))
                            seg.Rotation = math.deg(math.atan2(dy, dx))
                        else
                            seg.Visible = false
                        end
                    else
                        seg.Visible = false
                    end
                elseif seg.Visible then
                    seg.Visible = false
                end
            end
        else
            for i = 1, BONE_MAX do s.bones[i].Visible = false end
        end
    end

    local function hideCars()
        for i = 1, CAR_POOL do
            local s = carSlots[i]
            if s.shown then
                s.shown = false
                s.dot.Visible = false
                s.label.Visible = false
            end
        end
    end

    local function renderCars()
        if not (CFG.enabled and CFG.cars.enabled) then
            hideCars()
            return
        end
        for i = 1, CAR_POOL do
            local s = carSlots[i]
            local e = (i <= carCount) and carList[i] or nil
            local p = e and project(e.pos) or nil
            if p then
                s.shown = true
                s.dot.Visible = true
                s.dot.BackgroundColor3 = e.colour
                s.dot.Position = UDim2.fromOffset(math.floor(p.X - 3), math.floor(p.Y - 3))
                s.dot.Size = UDim2.fromOffset(6, 6)
                s.label.Visible = true
                s.label.Text = string.format("%s  %dm", e.name, e.metres)
                s.label.TextColor3 = e.colour
                s.label.Position = UDim2.fromOffset(math.floor(p.X + 7), math.floor(p.Y - 6))
            elseif s.shown then
                s.shown = false
                s.dot.Visible = false
                s.label.Visible = false
            end
        end
    end

    local function hideLoot()
        for i = 1, LOOT_POOL do
            local s = lootSlots[i]
            if s.shown then
                s.shown = false
                s.box.Visible = false
                s.label.Visible = false
                s.icon.Visible = false
            end
        end
    end

    local function renderLoot()
        if not (CFG.enabled and CFG.loot.enabled) then
            hideLoot()
            return
        end
        for i = 1, LOOT_POOL do
            local s = lootSlots[i]
            local e = (i <= lootCount) and lootList[i] or nil
            local p = e and project(e.pos) or nil
            if p then
                s.shown = true
                local sz = 14
                s.box.Visible = CFG.loot.box
                s.box.Position = UDim2.fromOffset(math.floor(p.X - sz * 0.5), math.floor(p.Y - sz * 0.5))
                s.box.Size = UDim2.fromOffset(sz, sz)
                s.stroke.Color = e.colour

                if e.icon and CFG.loot.icons then
                    s.icon.Visible = true
                    s.icon.Image = e.icon
                    s.icon.Position = UDim2.fromOffset(math.floor(p.X - 30), math.floor(p.Y - 9))
                else
                    s.icon.Visible = false
                end

                local txt
                if CFG.loot.names then
                    if e.cash then
                        txt = string.format("%s  %s  %dm", e.k, shortMoney(e.cash), e.metres)
                    else
                        txt = string.format("%s  %dm", e.k, e.metres)
                    end
                else
                    txt = string.format("%dm", e.metres)
                end

                s.label.Visible = true
                s.label.Text = txt
                s.label.TextColor3 = e.colour
                s.label.Position = UDim2.fromOffset(math.floor(p.X + 10), math.floor(p.Y - 6))
            elseif s.shown then
                s.shown = false
                s.box.Visible = false
                s.label.Visible = false
                s.icon.Visible = false
            end
        end
    end

    local function render()
        if not running then return end
        if not CFG.enabled then
            for i = 1, POOL do hideSlot(slots[i]) end
            hideCars()
            hideLoot()
            return
        end
        local maxAllowed = (CFG.mobile and CFG.mobile.enabled and CFG.mobile.limitTargets) or POOL
        local maxDraw = math.min(boxCount, maxAllowed)
        for i = 1, POOL do
            if i <= maxDraw then
                drawSlot(slots[i], boxList[i])
            else
                hideSlot(slots[i])
            end
        end
        renderCars()
        renderLoot()
    end

    RunService.RenderStepped:Connect(function()
        local ok = pcall(render)
        if not ok then stats.renderErrors = (stats.renderErrors or 0) + 1 end
    end)

    local inputConn = UIS.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode == CFG.toggleKey then
            CFG.enabled = not CFG.enabled
        elseif input.KeyCode == CFG.panicKey then
            if GENV.ESPX and GENV.ESPX.destroy then GENV.ESPX.destroy() end
        end
    end)

    task.spawn(function()
        while running do
            local t0 = os.clock()
            local ok = pcall(tick)
            stats.ms = (os.clock() - t0) * 1000
            if not ok then stats.tickErrors = (stats.tickErrors or 0) + 1 end
                    task.wait(CFG.refresh)
        end
    end)

    GENV.ESPX = {
        cfg = CFG,
        col = COL,
        flagCol = FLAG_COL,

        setColour = function(key, color)
            if type(key) ~= "string" or typeof(color) ~= "Color3" then return false end
            if COL[key] == nil then return false end
            COL[key] = color
            if key == "team" then
                FLAG_COL.CREW = color
            elseif key == "accent" then
                FLAG_COL.SAFE = color
                FLAG_COL.SHLD = color
            elseif key == "car" then
                FLAG_COL.VEH = color
            elseif key == "enemy" then
                FLAG_COL.LOW = color
            end
            return true
        end,
        setFlagColour = function(tag, color)
            if type(tag) ~= "string" or typeof(color) ~= "Color3" then return false end
            if FLAG_COL[tag] == nil then return false end
            FLAG_COL[tag] = color
            return true
        end,
        setMobile = function(on, scale, thickness, limit, battery)
            local mob = CFG.mobile
            if on ~= nil then mob.enabled = (on == true) end
            if type(scale) == "number" and scale > 0 then mob.scale = scale end
            if type(thickness) == "number" and thickness >= 1 then mob.thickness = math.floor(thickness) end
            if type(limit) == "number" and limit >= 4 then mob.limitTargets = math.floor(limit) end
            if battery ~= nil then
                mob.batterySaver = (battery == true)
                CFG.refresh = mob.batterySaver and 0.09 or 0.04
            end
            applyMobileScaling()
            return mob
        end,
        state = function()
            return {
                targets = stats.targets,
                boxes = boxCount,
                cars = stats.cars,
                loot = stats.loot,
                ms = stats.ms,
                enabled = CFG.enabled,
                glow = #glowSlots,
                menuOpen = false,
            }
        end,
        on = function() CFG.enabled = true end,
        off = function() CFG.enabled = false end,
        menu = function(on) end,
        dist = function(v)
            if type(v) == "number" then CFG.maxDist = v end
            return CFG.maxDist
        end,
        skeleton = function(on)
            CFG.skeleton.enabled = (on ~= false)
            return CFG.skeleton.enabled
        end,
        cars = function(on, dist)
            CFG.cars.enabled = (on ~= false)
            if type(dist) == "number" and dist > 0 then CFG.cars.dist = dist end
            return CFG.cars.enabled, CFG.cars.dist
        end,

        stealth = function()
            local inWorkspace = false
            if folder then
                local ok, res = pcall(function() return folder:IsDescendantOf(workspace) end)
                inWorkspace = (ok and res == true)
            end
            local guiInPlayerGui = false
            if gui then
                local ok, res = pcall(function() return gui:IsDescendantOf(PG) end)
                guiInPlayerGui = (ok and res == true)
            end
            return {
                container = VAULT_KIND,
                highlightsInWorkspace = inWorkspace,
                guiInPlayerGui = guiInPlayerGui,
                tagged = 0,
                prints = 0,
            }
        end,
        panic = function()
            if GENV.ESPX and GENV.ESPX.destroy then GENV.ESPX.destroy() end
        end,
        destroy = function()
            running = false
            pcall(function() inputConn:Disconnect() end)
                    UIS.MouseBehavior = Enum.MouseBehavior.Default
            UIS.MouseIconEnabled = true
            for i = 1, #glowSlots do
                local hl = glowSlots[i]
                hl.Adornee = nil
                hl.Enabled = false
                pcall(function() hl:Destroy() end)
            end
            glowSlots = {}
            if folder then
                folder:Destroy()
                folder = nil
            end
            if gui then
                gui:Destroy()
                gui = nil
            end
            GENV.ESPX = nil
        end,
    }

end)

local ICON_COMBAT   = 'crosshair'
local ICON_ESP      = 'eye'
local ICON_VISUAL   = 'sparkles'
local ICON_MACRO    = 'keyboard'
local ICON_AHK      = 'bot'
local ICON_MOVEMENT = 'move'
local ICON_SETTINGS = 'sliders'

local Window = Library:CreateWindow({
    Title = 'desync.cc',
    Footer = 'desync.cc  ·  private',
    Icon = Library.Logo,
    IconSize = UDim2.fromOffset(20, 20),
    Font = PROGGY_FACE,
    Size = UDim2.fromOffset(720, 600),
    Center = true,
    AutoShow = true,
    Resizable = true,
    CornerRadius = 12,
    NotifySide = 'Right',
    ShowCustomCursor = true,
    TabIconOnly = false,
    TabButtonsStyle = {
        CornerRadius = 4,
        Gap = 2,
        Padding = 4,
    },
    ShowMobileButtons = false,
})

-- Titlebar wordmark: "desync" white, ".cc" at 45% like the mockup's
-- .brand / .brand-sub pair. WindowTitle is retired so the library cannot
-- resize a duplicate label over the custom group.
do
    local TopBar = Window.MainFrame:FindFirstChild('TopBar')
    local TitleHolder = TopBar and TopBar:FindFirstChild('TitleHolder')
    local Title = TitleHolder and TitleHolder:FindFirstChild('WindowTitle')
    local WindowIcon = TitleHolder and TitleHolder:FindFirstChild('WindowIcon')

    if WindowIcon then
        WindowIcon.LayoutOrder = 1
    end

    if Title then
        Title.Visible = false
    end

    if TitleHolder then
        -- Two labels in a zero-gap list: RichText auto-size measures the raw
        -- markup, which would push the separator and breadcrumb off the bar.
        local Brand = Instance.new('Frame')
        Brand.Name = 'LayoutBrand'
        Brand.BackgroundTransparency = 1
        Brand.AutomaticSize = Enum.AutomaticSize.X
        Brand.Size = UDim2.fromOffset(0, 24)
        Brand.LayoutOrder = 2
        Brand.Parent = TitleHolder

        local BrandList = Instance.new('UIListLayout')
        BrandList.FillDirection = Enum.FillDirection.Horizontal
        BrandList.HorizontalAlignment = Enum.HorizontalAlignment.Left
        BrandList.VerticalAlignment = Enum.VerticalAlignment.Center
        BrandList.Padding = UDim.new(0, 0)
        BrandList.Parent = Brand

        local Name = Instance.new('TextLabel')
        Name.Name = 'BrandName'
        Name.BackgroundTransparency = 1
        Name.AutomaticSize = Enum.AutomaticSize.X
        Name.Size = UDim2.fromOffset(0, 24)
        Name.FontFace = PROGGY_FACE
        Name.TextSize = 12
        Name.Text = 'DESYNC'
        Name.TextColor3 = Color3.fromRGB(255, 255, 255)
        Name.TextXAlignment = Enum.TextXAlignment.Left
        Name.TextYAlignment = Enum.TextYAlignment.Center
        Name.LayoutOrder = 1
        Name.Parent = Brand

        local Suffix = Instance.new('TextLabel')
        Suffix.Name = 'BrandSuffix'
        Suffix.BackgroundTransparency = 1
        Suffix.AutomaticSize = Enum.AutomaticSize.X
        Suffix.Size = UDim2.fromOffset(0, 24)
        Suffix.FontFace = PROGGY_FACE
        Suffix.TextSize = 12
        Suffix.Text = '.CC'
        Suffix.TextColor3 = Color3.fromRGB(115, 115, 115)
        Suffix.TextXAlignment = Enum.TextXAlignment.Left
        Suffix.TextYAlignment = Enum.TextYAlignment.Center
        Suffix.LayoutOrder = 2
        Suffix.Parent = Brand

        local Sep = Instance.new('TextLabel')
        Sep.Name = 'LayoutSep'
        Sep.BackgroundTransparency = 1
        Sep.AutomaticSize = Enum.AutomaticSize.X
        Sep.Size = UDim2.fromOffset(0, 24)
        Sep.FontFace = PROGGY_FACE
        Sep.TextSize = 12
        Sep.Text = '/'
        Sep.TextColor3 = Color3.fromRGB(42, 42, 42)
        Sep.TextXAlignment = Enum.TextXAlignment.Left
        Sep.TextYAlignment = Enum.TextYAlignment.Center
        Sep.LayoutOrder = 3
        Sep.Parent = TitleHolder
    end
end

-- ── Window layout modes + gradient themes ────────────────────────────
-- Obsidian hard-codes the TopBar / sidebar / container offsets. The modes
-- below reposition those frames, and a slow watchdog re-applies them so a
-- library-side rewrite (resize, compact snap, tab rebuild) cannot undo it.
local Layout = (function()
    local MainFrame = Window.MainFrame
    local TopBar = MainFrame and MainFrame:FindFirstChild('TopBar')
    local TitleHolder = TopBar and TopBar:FindFirstChild('TitleHolder')
    local SearchBox = TopBar and TopBar:FindFirstChildWhichIsA('TextBox', true)
    local RightWrapper = SearchBox and SearchBox.Parent
    local Container = Library.WindowContainer

    local Tabs = nil
    if MainFrame then
        for _, Child in ipairs(MainFrame:GetChildren()) do
            if Child:IsA('ScrollingFrame') then
                Tabs = Child
                break
            end
        end
    end

    local MODES = { top = true, centered = true, content = true }
    local State = { mode = 'content', width = 160, theme = 'site' }

    local Applying = false
    local OrigSetSidebarWidth = Window.SetSidebarWidth

    local Breadcrumb
    local BreadcrumbDivider
    local HeaderSep
    local Gradient

    -- Accent = text/slider/toggle colour, A -> B = window background gradient.
    -- site is flat: A and B are the same, so the backdrop renders one solid black.
    local THEMES = {
        site   = { Accent = '#ffffff', A = '#000000', B = '#000000', Bg = '#000000', Main = '#0d0d0d', Outline = '#1c1c1c', Font = '#ffffff' },
        mono   = { Accent = '#f4f4fa', A = '#1b1b22', B = '#050507', Bg = '#0f0f0f', Main = '#191919', Outline = '#282828', Font = '#ffffff' },
        void   = { Accent = '#e6e6ee', A = '#0c0c10', B = '#000000', Bg = '#000000', Main = '#08080a', Outline = '#16161a', Font = '#ffffff' },
        ghost  = { Accent = '#ffffff', A = '#2a2a33', B = '#0e0e12', Bg = '#0e0e12', Main = '#1a1a20', Outline = '#2a2a33', Font = '#ffffff' },
        blood  = { Accent = '#ff4a4a', A = '#2a0a0d', B = '#080203', Bg = '#080203', Main = '#160507', Outline = '#3a1014', Font = '#ffffff' },
        chrome = { Accent = '#cfd6e2', A = '#2b3039', B = '#090a0c', Bg = '#090a0c', Main = '#14161a', Outline = '#2b3039', Font = '#ffffff' },
        violet = { Accent = '#a78bfa', A = '#1b1030', B = '#05030a', Bg = '#05030a', Main = '#120a20', Outline = '#2a1c45', Font = '#ffffff' },
        ember  = { Accent = '#ff9440', A = '#2a1309', B = '#080302', Bg = '#080302', Main = '#170a05', Outline = '#3a1c0d', Font = '#ffffff' },
        ice    = { Accent = '#7dd3fc', A = '#0d1b26', B = '#04080c', Bg = '#04080c', Main = '#0a141c', Outline = '#16303f', Font = '#ffffff' },
    }

    local function ensureHeader()
        if not TopBar then
            return
        end

        HeaderSep = TitleHolder and TitleHolder:FindFirstChild('LayoutSep')

        if not Breadcrumb then
            Breadcrumb = Instance.new('TextLabel')
            Breadcrumb.Name = 'LayoutBreadcrumb'
            Breadcrumb.BackgroundTransparency = 1
            Breadcrumb.AutomaticSize = Enum.AutomaticSize.X
            Breadcrumb.Size = UDim2.fromOffset(0, 24)
            Breadcrumb.FontFace = PROGGY_FACE
            Breadcrumb.TextSize = 11
            Breadcrumb.TextColor3 = Color3.fromRGB(180, 180, 180)
            Breadcrumb.TextXAlignment = Enum.TextXAlignment.Left
            Breadcrumb.TextYAlignment = Enum.TextYAlignment.Center
            Breadcrumb.TextTruncate = Enum.TextTruncate.AtEnd
            Breadcrumb.Text = ''
            Breadcrumb.LayoutOrder = 4
            Breadcrumb.Visible = false
            Breadcrumb.Parent = TitleHolder or TopBar

            local Cap = Instance.new('UISizeConstraint')
            Cap.MaxSize = Vector2.new(180, 24)
            Cap.Parent = Breadcrumb
        end

        if not BreadcrumbDivider then
            BreadcrumbDivider = Instance.new('Frame')
            BreadcrumbDivider.Name = 'LayoutHeaderDivider'
            BreadcrumbDivider.BackgroundColor3 = Library.Scheme.OutlineColor
            BreadcrumbDivider.BorderSizePixel = 0
            BreadcrumbDivider.AnchorPoint = Vector2.new(0, 1)
            BreadcrumbDivider.Position = UDim2.new(0, 0, 1, 0)
            BreadcrumbDivider.Size = UDim2.new(1, 0, 0, 1)
            BreadcrumbDivider.Visible = false
            BreadcrumbDivider.Parent = TopBar
        end
    end

    local function ensureGradient()
        if Gradient or not MainFrame then
            return
        end

        -- UIGradient multiplies its parent's BackgroundColor3, so the backdrop
        -- is pure white and the gradient therefore renders its exact colours.
        local Backdrop = Instance.new('Frame')
        Backdrop.Name = 'LayoutBackdrop'
        Backdrop.BackgroundColor3 = Color3.new(1, 1, 1)
        Backdrop.BorderSizePixel = 0
        Backdrop.Position = UDim2.fromScale(0, 0)
        Backdrop.Size = UDim2.fromScale(1, 1)
        Backdrop.ZIndex = 0
        Backdrop.Parent = MainFrame

        local Corner = Instance.new('UICorner')
        Corner.CornerRadius = UDim.new(0, Library.CornerRadius or 12)
        Corner.Parent = Backdrop
        -- Corner Radius slider updates every entry in this list.
        table.insert(Library.Corners, Corner)

        Gradient = Instance.new('UIGradient')
        Gradient.Name = 'LayoutGradient'
        Gradient.Rotation = 90
        Gradient.Color = ColorSequence.new(
            Color3.fromHex(THEMES.mono.A),
            Color3.fromHex(THEMES.mono.B)
        )
        Gradient.Parent = Backdrop

        -- Let the window gradient show through the two flat panels.
        if Container then
            Container.BackgroundTransparency = 0.55
        end
        if Tabs then
            Tabs.BackgroundTransparency = 0.55
        end
    end

    local function setAlignment(Alignment)
        if not TitleHolder then
            return
        end

        local List = TitleHolder:FindFirstChildWhichIsA('UIListLayout')
        if List then
            List.HorizontalAlignment = Alignment
        end
    end

    local function apply()
        if Applying then
            return
        end
        Applying = true

        local ok, err = pcall(function()
            local Mode = State.mode
            local W = State.width

            ensureGradient()
            if OrigSetSidebarWidth then
                OrigSetSidebarWidth(Window, W)
            end
            ensureHeader()

            if TopBar then
                TopBar.Position = UDim2.fromOffset(0, 0)
                TopBar.Size = UDim2.new(1, 0, 0, Mode == 'centered' and 80 or 44)
            end

            if TitleHolder then
                TitleHolder.Visible = true

                if Mode == 'content' then
                    TitleHolder.Position = UDim2.fromOffset(0, 0)
                    TitleHolder.Size = UDim2.new(0, 300, 1, 0)
                    setAlignment(Enum.HorizontalAlignment.Left)
                elseif Mode == 'centered' then
                    TitleHolder.Position = UDim2.new(0, 0, 0, 44)
                    TitleHolder.Size = UDim2.new(1, 0, 0, 30)
                    setAlignment(Enum.HorizontalAlignment.Center)
                else
                    TitleHolder.Position = UDim2.fromOffset(0, 0)
                    TitleHolder.Size = UDim2.new(0, W, 1, 0)
                    setAlignment(Enum.HorizontalAlignment.Left)
                end
            end

            if RightWrapper then
                if Mode == 'centered' then
                    RightWrapper.AnchorPoint = Vector2.new(0.5, 0)
                    RightWrapper.Position = UDim2.new(0.5, 0, 0, 6)
                    RightWrapper.Size = UDim2.new(0.62, 0, 0, 32)
                else
                    RightWrapper.AnchorPoint = Vector2.new(1, 0.5)
                    RightWrapper.Position = UDim2.new(1, -12, 0.5, 0)
                    RightWrapper.Size = UDim2.new(0.42, 0, 1, -14)
                end
            end

            if Tabs then
                if Mode == 'centered' then
                    Tabs.Position = UDim2.fromOffset(0, 81)
                    Tabs.Size = UDim2.new(0, W, 1, -102)
                elseif Mode == 'content' then
                    Tabs.Position = UDim2.fromOffset(0, 46)
                    Tabs.Size = UDim2.new(0, W, 1, -67)
                else
                    Tabs.Position = UDim2.fromOffset(0, 49)
                    Tabs.Size = UDim2.new(0, W, 1, -70)
                end
            end

            if Container then
                if Mode == 'centered' then
                    Container.Position = UDim2.new(1, 0, 0, 81)
                    Container.Size = UDim2.new(1, -W - 1, 1, -102)
                elseif Mode == 'content' then
                    Container.Position = UDim2.new(1, 0, 0, 44)
                    Container.Size = UDim2.new(1, -W - 1, 1, -65)
                else
                    Container.Position = UDim2.new(1, 0, 0, 49)
                    Container.Size = UDim2.new(1, -W - 1, 1, -70)
                end
            end

            if Breadcrumb then
                Breadcrumb.Visible = Mode == 'content'
            end
            if HeaderSep then
                HeaderSep.Visible = Mode == 'content'
            end
            if BreadcrumbDivider then
                BreadcrumbDivider.Visible = Mode == 'content'
            end
        end)

        Applying = false

        if not ok then
            warn('[layout] apply failed: ' .. tostring(err))
        end
    end

    local function applyTheme(Name)
        local Theme = THEMES[Name] or THEMES.site
        State.theme = Name

        Library.Scheme.BackgroundColor = Color3.fromHex(Theme.Bg or '#0f0f0f')
        Library.Scheme.MainColor = Color3.fromHex(Theme.Main or '#191919')
        Library.Scheme.OutlineColor = Color3.fromHex(Theme.Outline or '#282828')
        Library.Scheme.FontColor = Color3.fromHex(Theme.Font or '#ffffff')
        Library.Scheme.AccentColor = Color3.fromHex(Theme.Accent)
        if Library.UpdateColorsUsingRegistry then
            pcall(function()
                Library:UpdateColorsUsingRegistry()
            end)
        end

        local Brand = TitleHolder and TitleHolder:FindFirstChild('LayoutBrand')
        local BrandName = Brand and Brand:FindFirstChild('BrandName')
        if BrandName then
            BrandName.TextColor3 = Color3.fromHex(Theme.Accent)
        end
        if BreadcrumbDivider then
            BreadcrumbDivider.BackgroundColor3 = Color3.fromHex(Theme.Outline or '#282828')
        end

        ensureGradient()
        if Gradient then
            Gradient.Rotation = 90
            Gradient.Color = ColorSequence.new(
                Color3.fromHex(Theme.A),
                Color3.fromHex(Theme.B)
            )
        end
    end

    function Window:SetSidebarWidth(Width)
        OrigSetSidebarWidth(self, Width)
        State.width = self:GetSidebarWidth()
        apply()
    end

    local Api = {}

    function Api.setMode(Mode)
        if not MODES[Mode] then
            return
        end
        State.mode = Mode
        apply()
    end

    function Api.setWidth(Width)
        Width = tonumber(Width)
        if not Width then
            return
        end
        State.width = math.clamp(math.floor(Width), 132, 220)
        apply()
    end

    function Api.setTheme(Name)
        applyTheme(Name)
    end

    function Api.getMode()
        return State.mode
    end

    function Api.getWidth()
        return State.width
    end

    function Api.getTheme()
        return State.theme
    end

    function Api.setTitle(TabName)
        if not Breadcrumb or not TabName then
            return
        end
        Breadcrumb.Text = tostring(TabName)
    end

    function Api.refresh()
        apply()
    end

    -- Watchdog: a single cheap re-apply four times a second keeps the mode
    -- authoritative even if the library rewrites geometry behind our back.
    task.spawn(function()
        while not Library.Unloaded do
            task.wait(0.35)
            apply()
        end
    end)

    return Api
end)()

Layout.refresh()
Layout.setTheme(Layout.getTheme())

-- Breadcrumb follows the active tab without hooking every Tab:Show.
do
    local LastName
    task.spawn(function()
        while not Library.Unloaded do
            local ActiveTab = Library.ActiveTab
            local Name = ActiveTab and ActiveTab.Name
            if Name and Name ~= LastName then
                LastName = Name
                Layout.setTitle(Name)
            end
            task.wait(0.2)
        end
    end)
end

Library:SetWatermarkVisibility(true)

local FrameTimer = tick()
local FrameCounter = 0
local FPS = 60

local WatermarkConnection = RunService.RenderStepped:Connect(function()
    FrameCounter = FrameCounter + 1

    if (tick() - FrameTimer) >= 1 then
        FPS = FrameCounter
        FrameCounter = 0
        FrameTimer = tick()

        local Ping = math.floor(LocalPlayer:GetNetworkPing() * 1000)
        Library:SetWatermark(string.format('desync.cc | %s fps | %s ms', FPS, Ping))
    end
end)
Library:GiveSignal(WatermarkConnection)

local function api(name)
    local env = (type(getgenv) == 'function' and getgenv()) or _G
    return env[name]
end

local function playerNames()
    local list = { 'None' }
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            list[#list + 1] = plr.Name
        end
    end
    return list
end

local TabCombat = Window:AddTab('Combat', ICON_COMBAT)

local CombatTabs = TabCombat:AddLeftTabbox('Silent Aim')

local SubAim = CombatTabs:AddTab('Aim')

SubAim:AddToggle('SilentAimEnabled', {
    Text = 'Enable silent aim',
    Default = Config.SilentAimEnabled,
    Callback = function(Value)
        Config.SilentAimEnabled = Value
    end,
})

SubAim:AddDropdown('SilentAimMode', {
    Text = 'Aim angle mode',
    Values = { '360°', '180°', 'FOV' },
    Default = Config.SilentAimMode,
    Callback = function(Value)
        Config.SilentAimMode = Value
    end,
})

SubAim:AddDropdown('SilentAimPriority', {
    Text = 'Target priority',
    Values = { 'Nearest', 'Low HP', 'Looking At Me', 'Lock Player' },
    Default = Config.TargetPriority,
    Callback = function(Value)
        Config.TargetPriority = Value
    end,
})

SubAim:AddSlider('SilentAimFOVRadius', {
    Text = 'Selection radius',
    Min = 10,
    Max = 800,
    Default = Config.FOVRadius,
    Rounding = 0,
    Suffix = ' px',
    Callback = function(Value)
        Config.FOVRadius = Value
    end,
})

SubAim:AddDropdown('SilentAimPart', {
    Text = 'Hit part',
    Values = { 'HumanoidRootPart', 'Head', 'UpperTorso', 'Torso' },
    Default = Config.LockedPartName,
    Callback = function(Value)
        Config.LockedPartName = Value
    end,
})

SubAim:AddDropdown('SilentAimPredictionMode', {
    Text = 'Prediction',
    Values = { 'Current', 'Direct Aim' },
    Default = Config.PredictionMode,
    Callback = function(Value)
        Config.PredictionMode = Value
    end,
})

local SubTargets = CombatTabs:AddTab('Targets')

SubTargets:AddDropdown('SilentAimLockedPlayer', {
    Text = 'Lock player',
    Values = playerNames(),
    Default = Config.LockedPlayer or 'None',
    Callback = function(Value)
        Config.LockedPlayer = Value
    end,
})

SubTargets:AddDropdown('SilentAimPlayerBlacklist', {
    Text = 'Blacklisted players',
    Values = playerNames(),
    Default = {},
    Multi = true,
    Callback = function(Value)
        local list = {}
        for name, state in pairs(Value) do
            if state then
                list[name] = true
            end
        end
        Config.PlayerBlacklist = list
    end,
})

SubTargets:AddSlider('SilentAimMaxDistance', {
    Text = 'Max distance',
    Min = 100,
    Max = 5000,
    Default = Config.MaxDistance,
    Rounding = 0,
    Suffix = ' studs',
    Callback = function(Value)
        Config.MaxDistance = Value
    end,
})

SubTargets:AddToggle('SilentAimGrabRelease', {
    Text = 'Grab release',
    Default = Config.ReleaseOnGrab,
    Callback = function(Value)
        Config.ReleaseOnGrab = Value
    end,
})

local VisualBox = TabCombat:AddRightGroupbox('Visuals')

VisualBox:AddToggle('SilentAimFOVCircle', {
    Text = 'Show FOV circle',
    Default = Config.ShowFOV,
    Callback = function(Value)
        Config.ShowFOV = Value
    end,
})

VisualBox:AddDropdown('SilentAimFOVPosition', {
    Text = 'FOV circle position',
    Values = { 'Middle', 'Mouse/Touch' },
    Default = Config.FOVPositionMode,
    Callback = function(Value)
        Config.FOVPositionMode = Value
    end,
})

VisualBox:AddDivider()

VisualBox:AddToggle('SilentAimTracer', {
    Text = 'Show tracer',
    Default = Config.ShowTracer,
    Callback = function(Value)
        Config.ShowTracer = Value
    end,
})

VisualBox:AddDropdown('SilentAimTracerOrigin', {
    Text = 'Tracer start',
    Values = { 'Center', 'Bottom', 'Character' },
    Default = Config.TracerOrigin,
    Callback = function(Value)
        Config.TracerOrigin = Value
    end,
})

VisualBox:AddSlider('SilentAimTracerThickness', {
    Text = 'Tracer thickness',
    Min = 0.5,
    Max = 4,
    Default = Config.TracerThickness,
    Rounding = 1,
    Callback = function(Value)
        Config.TracerThickness = Value
    end,
})

VisualBox:AddSlider('SilentAimTracerOpacity', {
    Text = 'Tracer opacity',
    Min = 0.1,
    Max = 1,
    Default = Config.TracerTransparency,
    Rounding = 2,
    Callback = function(Value)
        Config.TracerTransparency = Value
    end,
})

Library:GiveSignal(Players.PlayerAdded:Connect(function()
    task.delay(0.5, function()
        local lock = Options.SilentAimLockedPlayer
        if lock and lock.SetValues then
            lock:SetValues(playerNames())
        end
        local blacklist = Options.SilentAimPlayerBlacklist
        if blacklist and blacklist.SetValues then
            blacklist:SetValues(playerNames())
        end
    end)
end))

Library:GiveSignal(Players.PlayerRemoving:Connect(function()
    task.delay(0.5, function()
        local lock = Options.SilentAimLockedPlayer
        if lock and lock.SetValues then
            lock:SetValues(playerNames())
        end
        local blacklist = Options.SilentAimPlayerBlacklist
        if blacklist and blacklist.SetValues then
            blacklist:SetValues(playerNames())
        end
    end)
end))

local TabESP = Window:AddTab('ESP', ICON_ESP)

local espMirror = {
    enabled = false,
    maxDist = 900,
    colourBy = 'Crew',
    showSelf = false,
    showDummies = false,
    refresh = 0.05,
    mobile = { enabled = false },
    box = { enabled = false, fill = false, corners = false, shadow = false, thickness = 1 },
    health = { enabled = false, numbers = true },
    armor = { enabled = false, numbers = true },
    name = { enabled = false, level = true, clan = true },
    info = { enabled = false, weapon = false, icons = false, distance = false, ammo = true, level = true, clan = true, kd = false },
    flags = { enabled = false, crew = false, safe = false, farm = true, shield = false, downed = true, low = false, vehicle = true },
    skeleton = { enabled = false },
    headDot = { enabled = false },
    snap = { enabled = false },
    offscreen = { enabled = false },
    glow = { enabled = false, depth = 'AlwaysOnTop', fill = 0.7, outline = 0.15 },
    cars = { enabled = false, dist = 900 },
    loot = { enabled = false, dist = 400, weapons = true, items = true, cash = true },
}

local function espWalk(rootTable, path, create)
    if type(rootTable) ~= 'table' then return nil end
    local node = rootTable
    for key in tostring(path):gmatch('[^%.]+') do
        if type(node) ~= 'table' then return nil end
        if node[key] == nil then
            if not create then return nil end
            node[key] = {}
        end
        node = node[key]
    end
    return node
end

local function espGet(path)
    return espWalk(espMirror, path, false)
end

local espModule = nil

local function espResolve()
    if espModule then return espModule end
    local env = (type(getgenv) == 'function' and getgenv()) or _G
    espModule = env.ESPX
    return espModule
end

local function espPush()
    local live = espModule and espModule.cfg
    if not live then return end
    for key, value in pairs(espMirror) do
        if type(value) == 'table' then
            local target = live[key]
            if type(target) ~= 'table' then
                target = {}
                live[key] = target
            end
            for subKey, subValue in pairs(value) do
                target[subKey] = subValue
            end
        else
            live[key] = value
        end
    end
end

local function espSet(path, value)
    path = tostring(path)
    local leaf = path:match('([^%.]+)$')
    if not leaf then return end
    -- espWalk resolves the leaf itself; writes must land on its parent table
    local parentPath = (#path > #leaf) and path:sub(1, #path - #leaf - 1) or nil

    local node = parentPath and espWalk(espMirror, parentPath, true) or espMirror
    if type(node) ~= 'table' then return end
    node[leaf] = value

    local live = espResolve()
    local liveCfg = live and live.cfg
    if type(liveCfg) == 'table' then
        local target = parentPath and espWalk(liveCfg, parentPath, true) or liveCfg
        if type(target) == 'table' then target[leaf] = value end
    end
    if path == 'mobile.enabled' and live and live.setMobile then
        live.setMobile(value)
    end
end

task.spawn(function()
    local env = (type(getgenv) == 'function' and getgenv()) or _G
    for _ = 1, 240 do
        if env.ESPX then break end
        task.wait(0.25)
    end
    if not env.ESPX then return end
    espModule = env.ESPX
    espPush()
end)

local ESP_VISUAL_PATHS = {
    'box.enabled', 'health.enabled', 'name.enabled', 'info.enabled',
    'flags.enabled', 'skeleton.enabled', 'headDot.enabled', 'snap.enabled',
    'offscreen.enabled', 'glow.enabled', 'cars.enabled', 'loot.enabled',
}

local function espAnyVisual()
    for i = 1, #ESP_VISUAL_PATHS do
        if espGet(ESP_VISUAL_PATHS[i]) == true then return true end
    end
    return false
end

local EspMain = TabESP:AddLeftGroupbox('ESP')

EspMain:AddToggle('ESP_Enabled', {
    Text = 'Enable ESP',
    Default = espGet('enabled'),
    Callback = function(Value)
        espSet('enabled', Value)
        if Value and not espAnyVisual() then
            espSet('box.enabled', true)
            local opt = Library.Options and Library.Options.ESP_Box
            if opt and opt.SetValue then pcall(function() opt:SetValue(true) end) end
        end
    end,
})

EspMain:AddSlider('ESP_MaxDist', {
    Text = 'Max distance',
    Min = 50,
    Max = 5000,
    Default = espGet('maxDist'),
    Rounding = 0,
    Suffix = ' studs',
    Callback = function(Value) espSet('maxDist', Value) end,
})

EspMain:AddDropdown('ESP_ColourBy', {
    Text = 'Colour by',
    Values = { 'Crew', 'Team', 'Health', 'Distance' },
    Default = espGet('colourBy'),
    Callback = function(Value) espSet('colourBy', Value) end,
})

EspMain:AddToggle('ESP_ShowSelf', {
    Text = 'Show self',
    Default = espGet('showSelf'),
    Callback = function(Value) espSet('showSelf', Value) end,
})

EspMain:AddToggle('ESP_ShowDummies', {
    Text = 'Show dummies',
    Default = espGet('showDummies'),
    Callback = function(Value) espSet('showDummies', Value) end,
})

EspMain:AddDivider()

EspMain:AddButton({
    Text = 'PANIC — destroy ESP',
    Func = function()
        local live = espResolve()
        if live and live.destroy then
            live.destroy()
            espModule = nil
        end
    end,
})

local EspBox = TabESP:AddLeftGroupbox('Box')

EspBox:AddToggle('ESP_Box', {
    Text = 'Box',
    Default = espGet('box.enabled'),
    Callback = function(Value) espSet('box.enabled', Value) end,
})

EspBox:AddToggle('ESP_BoxFill', {
    Text = 'Fill',
    Default = espGet('box.fill'),
    Callback = function(Value) espSet('box.fill', Value) end,
})

EspBox:AddToggle('ESP_BoxCorners', {
    Text = 'L corners',
    Default = espGet('box.corners'),
    Callback = function(Value) espSet('box.corners', Value) end,
})

EspBox:AddToggle('ESP_BoxShadow', {
    Text = 'Shadow',
    Default = espGet('box.shadow'),
    Callback = function(Value) espSet('box.shadow', Value) end,
})

EspBox:AddSlider('ESP_BoxThickness', {
    Text = 'Outline thickness',
    Min = 1,
    Max = 4,
    Default = espGet('box.thickness'),
    Rounding = 0,
    Suffix = ' px',
    Callback = function(Value) espSet('box.thickness', Value) end,
})

EspBox:AddDivider()

EspBox:AddToggle('ESP_Health', {
    Text = 'Health bar',
    Default = espGet('health.enabled'),
    Callback = function(Value) espSet('health.enabled', Value) end,
})

EspBox:AddToggle('ESP_Skeleton', {
    Text = 'Skeleton',
    Default = espGet('skeleton.enabled'),
    Callback = function(Value) espSet('skeleton.enabled', Value) end,
})

EspBox:AddToggle('ESP_HeadDot', {
    Text = 'Head dot',
    Default = espGet('headDot.enabled'),
    Callback = function(Value) espSet('headDot.enabled', Value) end,
})

EspBox:AddToggle('ESP_Snap', {
    Text = 'Snap line',
    Default = espGet('snap.enabled'),
    Callback = function(Value) espSet('snap.enabled', Value) end,
})

EspBox:AddToggle('ESP_Offscreen', {
    Text = 'Off-screen arrows',
    Default = espGet('offscreen.enabled'),
    Callback = function(Value) espSet('offscreen.enabled', Value) end,
})

local EspInfo = TabESP:AddRightGroupbox('Info')

EspInfo:AddToggle('ESP_Info', {
    Text = 'Info line',
    Default = espGet('info.enabled'),
    Callback = function(Value) espSet('info.enabled', Value) end,
})

EspInfo:AddToggle('ESP_InfoName', {
    Text = 'Name + level + clan',
    Default = espGet('name.enabled'),
    Callback = function(Value)
        espSet('name.enabled', Value)
        espSet('info.level', Value)
        espSet('info.clan', Value)
    end,
})

EspInfo:AddToggle('ESP_InfoWeapon', {
    Text = 'Weapon icon',
    Default = espGet('info.weapon'),
    Callback = function(Value)
        espSet('info.weapon', Value)
        espSet('info.icons', Value)
    end,
})

EspInfo:AddToggle('ESP_InfoDistance', {
    Text = 'Distance',
    Default = espGet('info.distance'),
    Callback = function(Value) espSet('info.distance', Value) end,
})

EspInfo:AddToggle('ESP_InfoBounty', {
    Text = 'Bounty / Honor',
    Default = espGet('info.kd'),
    Callback = function(Value) espSet('info.kd', Value) end,
})

EspInfo:AddToggle('ESP_InfoRace', {
    Text = 'Race',
    Default = espGet('info.race') == true,
    Callback = function(Value) espSet('info.race', Value) end,
})

EspInfo:AddDivider()

EspInfo:AddToggle('ESP_Flags', {
    Text = 'Flags',
    Default = espGet('flags.enabled'),
    Callback = function(Value) espSet('flags.enabled', Value) end,
})

EspInfo:AddToggle('ESP_FlagsCrew', {
    Text = 'CREW',
    Default = espGet('flags.crew'),
    Callback = function(Value) espSet('flags.crew', Value) end,
})

EspInfo:AddToggle('ESP_FlagsSafe', {
    Text = 'SAFE / FARM',
    Default = espGet('flags.safe'),
    Callback = function(Value)
        espSet('flags.safe', Value)
        espSet('flags.farm', Value)
    end,
})

EspInfo:AddToggle('ESP_FlagsShield', {
    Text = 'SHLD / DOWN',
    Default = espGet('flags.shield'),
    Callback = function(Value)
        espSet('flags.shield', Value)
        espSet('flags.downed', Value)
    end,
})

EspInfo:AddToggle('ESP_FlagsLow', {
    Text = 'LOW / VEH',
    Default = espGet('flags.low'),
    Callback = function(Value)
        espSet('flags.low', Value)
        espSet('flags.vehicle', Value)
    end,
})

local EspGlow = TabESP:AddRightGroupbox('Glow / Chams')

EspGlow:AddToggle('ESP_Glow', {
    Text = 'Glow',
    Default = espGet('glow.enabled'),
    Callback = function(Value) espSet('glow.enabled', Value) end,
})

EspGlow:AddDropdown('ESP_GlowDepth', {
    Text = 'Depth mode',
    Values = { 'AlwaysOnTop', 'Occluded' },
    Default = espGet('glow.depth'),
    Callback = function(Value) espSet('glow.depth', Value) end,
})

EspGlow:AddSlider('ESP_GlowFill', {
    Text = 'Fill transparency',
    Min = 0,
    Max = 1,
    Default = espGet('glow.fill'),
    Rounding = 2,
    Callback = function(Value) espSet('glow.fill', Value) end,
})

EspGlow:AddSlider('ESP_GlowOutline', {
    Text = 'Outline transparency',
    Min = 0,
    Max = 1,
    Default = espGet('glow.outline'),
    Rounding = 2,
    Callback = function(Value) espSet('glow.outline', Value) end,
})

local EspPerf = TabESP:AddRightGroupbox('Performance')

EspPerf:AddSlider('ESP_Refresh', {
    Text = 'Refresh interval',
    Min = 0.02,
    Max = 0.20,
    Default = espGet('refresh'),
    Rounding = 2,
    Suffix = ' s',
    Callback = function(Value) espSet('refresh', Value) end,
})

EspPerf:AddToggle('ESP_Mobile', {
    Text = 'Mobile scaling',
    Default = espGet('mobile.enabled'),
    Callback = function(Value) espSet('mobile.enabled', Value) end,
})

local TabVisual = Window:AddTab('Visual', ICON_VISUAL)

local SkyAura = api('SkyAura')
local Stretched = api('Stretched')
local FakeHeadless = api('FakeHeadless')
local FakeKorblox = api('FakeKorblox')
local DracoCleaner = api('DracoCleaner')
local ControlRoom = api('ControlRoom')

local skyCfg = SkyAura and SkyAura:GetConfig() or {}
local dracoCfg = DracoCleaner and DracoCleaner:GetConfig() or {}
local roomCfg = ControlRoom and ControlRoom:GetConfig() or {}

local stretchedCfg = {
    Enabled    = Stretched and Stretched:GetEnabled() or false,
    Resolution = Stretched and Stretched:GetResolution() or 0.75,
    ApplyFOV   = true,
    CustomFOV  = 80,
}

local SkyBox = TabVisual:AddLeftGroupbox('Sky Aura')

SkyBox:AddToggle('SkyAuraToggle', {
    Text = 'Angel V4 Sky Aura',
    Default = SkyAura and SkyAura:IsEnabled() or false,
    Callback = function(Value)
        if SkyAura then SkyAura:SetEnabled(Value) end
    end,
})

SkyBox:AddToggle('SkyAuraHighlight', {
    Text = 'Highlight targets',
    Default = skyCfg.Highlight == true,
    Callback = function(Value)
        if SkyAura then SkyAura:SetHighlight(Value) end
    end,
})

SkyBox:AddSlider('SkyAuraRadius', {
    Text = 'Damage radius',
    Min = 5,
    Max = 200,
    Default = skyCfg.DamageRadius or 25,
    Rounding = 0,
    Suffix = ' studs',
    Callback = function(Value)
        if SkyAura then SkyAura:SetDamageRadius(Value) end
    end,
})

SkyBox:AddToggle('SkyAuraFPS', {
    Text = 'Unlock 400 FPS',
    Default = skyCfg.FPSCap == true,
    Callback = function(Value)
        if SkyAura then SkyAura:SetFPSCap(Value) end
    end,
})

local StretchBox = TabVisual:AddLeftGroupbox('Stretched Screen')

StretchBox:AddToggle('StretchedToggle', {
    Text = 'Enable stretched screen',
    Default = stretchedCfg.Enabled == true,
    Callback = function(Value)
        if Stretched then Stretched:SetEnabled(Value) end
    end,
})

StretchBox:AddSlider('StretchedRatio', {
    Text = 'Stretch ratio',
    Min = 0.4,
    Max = 1.2,
    Default = stretchedCfg.Resolution or 0.75,
    Rounding = 2,
    Suffix = 'x',
    Callback = function(Value)
        if Stretched then Stretched:SetResolution(Value) end
    end,
})

StretchBox:AddToggle('StretchedFOV', {
    Text = 'Custom FOV',
    Default = stretchedCfg.ApplyFOV == true,
    Callback = function(Value)
        if Stretched then Stretched:SetApplyFOV(Value) end
    end,
})

StretchBox:AddSlider('StretchedFOVValue', {
    Text = 'Field of view',
    Min = 60,
    Max = 120,
    Default = stretchedCfg.CustomFOV or 80,
    Rounding = 0,
    Suffix = '°',
    Callback = function(Value)
        if Stretched then Stretched:SetFOV(Value) end
    end,
})

local HeadlessBox = TabVisual:AddLeftGroupbox('Fake Headless')

HeadlessBox:AddToggle('HeadlessToggle', {
    Text = 'Enable fake headless',
    Default = false,
    Callback = function(Value)
        if FakeHeadless then FakeHeadless:SetEnabled(Value) end
    end,
})

HeadlessBox:AddDropdown('HeadlessVersion', {
    Text = 'Version',
    Values = { 'V1', 'V2' },
    Default = FakeHeadless and FakeHeadless:GetVersion() or 'V1',
    Callback = function(Value)
        if FakeHeadless then FakeHeadless:SetVersion(Value) end
    end,
})

local KorbloxBox = TabVisual:AddRightGroupbox('Fake Korblox')

KorbloxBox:AddToggle('KorbloxToggle', {
    Text = 'Enable fake korblox',
    Default = false,
    Callback = function(Value)
        if FakeKorblox then FakeKorblox:SetEnabled(Value) end
    end,
})

KorbloxBox:AddDropdown('KorbloxVersion', {
    Text = 'Version',
    Values = { 'V1', 'V2' },
    Default = FakeKorblox and FakeKorblox:GetVersion() or 'V1',
    Callback = function(Value)
        if FakeKorblox then FakeKorblox:SetVersion(Value) end
    end,
})

local DracoBox = TabVisual:AddRightGroupbox('Draco Cleaner')

DracoBox:AddToggle('DracoToggle', {
    Text = 'Enable draco cleaner',
    Default = false,
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetEnabled(Value) end
    end,
})

DracoBox:AddSlider('DracoOrbes', {
    Text = 'Orbes visibility',
    Min = 0,
    Max = 100,
    Default = dracoCfg.OrbesVisibility or 100,
    Rounding = 0,
    Suffix = '%',
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetOrbesVisibility(Value) end
    end,
})

DracoBox:AddSlider('DracoAura', {
    Text = 'Aura visibility',
    Min = 0,
    Max = 100,
    Default = dracoCfg.AuraVisibility or 15,
    Rounding = 0,
    Suffix = '%',
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetAuraVisibility(Value) end
    end,
})

DracoBox:AddToggle('DracoBeams', {
    Text = 'Remove aura beams',
    Default = dracoCfg.RemoveAuraBeams == true,
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetRemoveAuraBeams(Value) end
    end,
})

DracoBox:AddToggle('DracoBurn', {
    Text = 'Remove screen burn',
    Default = dracoCfg.RemoveScreenBurn == true,
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetRemoveScreenBurn(Value) end
    end,
})

DracoBox:AddToggle('DracoTint', {
    Text = 'Remove screen tint',
    Default = dracoCfg.RemoveScreenTint == true,
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetRemoveScreenTint(Value) end
    end,
})

DracoBox:AddToggle('DracoSound', {
    Text = 'Mute aura sound',
    Default = dracoCfg.MuteAuraSound == true,
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetMuteAuraSound(Value) end
    end,
})

local RoomBox = TabVisual:AddRightGroupbox('Control Room')

RoomBox:AddToggle('ControlRoomToggle', {
    Text = 'Enable control room patch',
    Default = false,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetEnabled(Value) end
    end,
})

RoomBox:AddDropdown('ControlRoomVersion', {
    Text = 'Version',
    Values = { 'V1 (Invisible)', 'V2 (ForceField)' },
    Default = (roomCfg.Version == 'V2') and 'V2 (ForceField)' or 'V1 (Invisible)',
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetVersion(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomGlobe', {
    Text = 'Remove globe',
    Default = roomCfg.RemoveGlobe == true,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveGlobe(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomSpikes', {
    Text = 'Remove spikes',
    Default = roomCfg.RemoveSpikes == true,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveSpikes(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomDust', {
    Text = 'Remove dust',
    Default = roomCfg.RemoveDust == true,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveDust(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomWind', {
    Text = 'Remove wind flares',
    Default = roomCfg.RemoveWindFlares == true,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveWindFlares(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomTint', {
    Text = 'Remove screen tint',
    Default = roomCfg.RemoveScreenTint == true,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveScreenTint(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomSteps', {
    Text = 'Block render steps',
    Default = roomCfg.BlockRenderSteps == true,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetBlockRenderSteps(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomAnims', {
    Text = 'Stop room animations',
    Default = roomCfg.StopRoomAnims == true,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetStopRoomAnims(Value) end
    end,
})

local TabMacro = Window:AddTab('Macro', ICON_MACRO)
local TabAhk = Window:AddTab({
    Name = 'AHK',
    Icon = ICON_AHK,
    SubTabs = true,
})

local SubCombo  = TabAhk:AddSubTab('Combo')
local SubSkills = TabAhk:AddSubTab('Skills')
local SubConfig = TabAhk:AddSubTab('Config')

local SoruBox = TabMacro:AddLeftGroupbox('Soru')

SoruBox:AddToggle('SoruSilentEnabled', {
    Text = 'Soru silent aim',
    Default = Config.SoruSilentEnabled,
    Callback = function(Value)
        Config.SoruSilentEnabled = Value
    end,
})

local Desync = api('DesyncSanguine')

local DesyncBox = TabMacro:AddRightGroupbox('Desync Sanguine')

DesyncBox:AddToggle('DesyncSangToggle', {
    Text = 'Enable desync sanguine',
    Default = Desync and Desync:IsEnabled() or false,
    Callback = function(Value)
        if Desync then Desync:SetEnabled(Value) end
    end,
})

DesyncBox:AddSlider('DesyncDist', {
    Text = 'Leap distance',
    Min = 5,
    Max = 200,
    Default = Desync and Desync:GetConfig().LeapDistance or 32,
    Rounding = 0,
    Suffix = ' studs',
    Callback = function(Value)
        if Desync then Desync:SetLeapDistance(Value) end
    end,
})

DesyncBox:AddSlider('DesyncCd', {
    Text = 'Cooldown',
    Min = 0.1,
    Max = 5,
    Default = Desync and Desync:GetConfig().Cooldown or 0.8,
    Rounding = 1,
    Suffix = ' s',
    Callback = function(Value)
        if Desync then Desync:SetCooldown(Value) end
    end,
})

DesyncBox:AddSlider('DesyncSpeed', {
    Text = 'Leap velocity',
    Min = 100,
    Max = 5000,
    Default = Desync and Desync:GetConfig().LeapVelocity or 1000,
    Rounding = 0,
    Callback = function(Value)
        if Desync then Desync:SetLeapVelocity(Value) end
    end,
})

DesyncBox:AddSlider('DesyncResidual', {
    Text = 'Residual speed',
    Min = 0,
    Max = 500,
    Default = Desync and Desync:GetConfig().ResidualSpeed or 25,
    Rounding = 0,
    Callback = function(Value)
        if Desync then Desync:SetResidualSpeed(Value) end
    end,
})

-- ============================================================================
-- Soru AHK V2 — engine ported from `ahk module/soruahkV2.lua`.
-- The standalone ScreenGui is gone: every control lives in this Macro tab.
-- Runtime state stays on getgenv() under the Ahk_* names, and configs keep the
-- NamelessWare JSON shape, so files written by the standalone build still load.
-- ============================================================================

do
    local previous = Config.__AHK
    if type(previous) == 'table' and type(previous.destroy) == 'function' then
        pcall(previous.destroy)
    end
end

AHK = (function()
    local TweenService        = game:GetService('TweenService')
    local ReplicatedStorage   = game:GetService('ReplicatedStorage')
    local VirtualInputManager = game:GetService('VirtualInputManager')
    local HttpService         = game:GetService('HttpService')
    local genv                = (type(getgenv) == 'function' and getgenv()) or _G

    local API = {
        Enabled            = false,
        EquipMode          = 'V2',
        AdaptiveFlex       = false,
        Retry              = true,
        CooldownMultiplier = 1.0,
        VerifyDelay        = 0.08,
        RetryDelay         = 0.05,
        ComboCooldown      = 0.08,

        Queue     = {},
        Signal    = false,
        IsActive  = false,
        Alive     = true,

        Connections = {},
    }

    local Folders = {
        Directory = 'NamelessWare',
        Configs   = 'NamelessWare/Configs',
        AutoLoad  = 'NamelessWare/AutoLoadConfig.json',
    }
    API.Folders = Folders

    pcall(function()
        if type(isfolder) == 'function' and type(makefolder) == 'function' then
            if not isfolder(Folders.Directory) then makefolder(Folders.Directory) end
            if not isfolder(Folders.Configs) then makefolder(Folders.Configs) end
        end
    end)

    genv.Ahk_SelectedMod = API.EquipMode
    genv.Ahk_AdaptiveFlex = API.AdaptiveFlex
    genv.Ahk_isComboActive = false
    genv.Ahk_WasMobileBeforeCombo = false
    genv.Ahk_isVSkillPaused = false

    local baselinePing = 0.05
    local lastDeltaTime = 0.016

    table.insert(API.Connections, RunService.RenderStepped:Connect(function(dt)
        lastDeltaTime = dt
    end))

    local function microWait(seconds)
        if not seconds or seconds <= 0 then return end
        if seconds <= 0.02 then
            RunService.Stepped:Wait()
            return
        end
        local started = os.clock()
        while (os.clock() - started) < seconds do
            RunService.Stepped:Wait()
        end
    end

    local function getLivePing()
        local ping = 0.05
        pcall(function()
            ping = LocalPlayer:GetNetworkPing()
        end)
        if type(ping) ~= 'number' or ping <= 0 then
            ping = 0.05
        end
        return ping
    end

    local function smartAdaptiveWait(baseDelay)
        if not baseDelay or baseDelay <= 0 then
            baseDelay = 0.01
        end

        local pingDiff = math.max(0, getLivePing() - baselinePing)
        local freezeCompensation = 0
        if lastDeltaTime > 0.033 then
            freezeCompensation = lastDeltaTime * 0.75
        end

        microWait(baseDelay + (pingDiff * 1.15) + freezeCompensation)
    end

    local WeaponCache = { Melee = nil, Fruit = nil, Sword = nil, Gun = nil }
    local toolDataCache = {}
    local toolCooldownTimers = {}

    local function matchToolCategory(tool, cat)
        if not tool or not tool:IsA('Tool') then return false end

        local weaponType = tool:GetAttribute('WeaponType')
        if weaponType then
            if cat == 'Fruit' and (weaponType == 'Demon Fruit' or weaponType == 'Fruit' or weaponType == 'Blox Fruit') then
                return true
            end
            if weaponType == cat then return true end
        end

        local tip = tool.ToolTip
        if tip and tip ~= '' then
            if cat == 'Fruit' and (tip == 'Blox Fruit' or tip == 'Fruit' or tip:find('Fruit')) then
                return true
            end
            if tip == cat then return true end
        end

        local name = string.lower(tool.Name)
        if cat == 'Melee' then
            return name:find('combat') or name:find('step') or name:find('electro')
                or name:find('fishman') or name:find('dragon') or name:find('human')
                or name:find('karate') or name:find('claw') or name:find('sanguine')
                or name:find('melee')
        elseif cat == 'Fruit' then
            return name:find('fruit') or name:find('-')
        elseif cat == 'Gun' then
            return name:find('gun') or name:find('rifle') or name:find('musket')
                or name:find('cannon') or name:find('kabucha') or name:find('guitar')
                or name:find('slingshot') or name:find('bazooka')
        elseif cat == 'Sword' then
            local isNotOther = not (name:find('fruit') or name:find('-') or name:find('gun')
                or name:find('rifle') or name:find('musket') or name:find('cannon') or name:find('guitar'))
            local isNotMelee = not (name:find('combat') or name:find('step') or name:find('electro')
                or name:find('fishman') or name:find('dragon') or name:find('human')
                or name:find('karate') or name:find('claw') or name:find('sanguine'))
            return isNotOther and isNotMelee
        end
        return false
    end

    local function refreshWeaponPointers()
        local character = LocalPlayer.Character
        local backpack = LocalPlayer:FindFirstChild('Backpack')
        local pool = {}

        if character then
            for _, child in ipairs(character:GetChildren()) do
                if child:IsA('Tool') then table.insert(pool, child) end
            end
        end
        if backpack then
            for _, child in ipairs(backpack:GetChildren()) do
                if child:IsA('Tool') then table.insert(pool, child) end
            end
        end

        for _, cat in ipairs({ 'Melee', 'Fruit', 'Sword', 'Gun' }) do
            local found = nil
            for _, tool in ipairs(pool) do
                if matchToolCategory(tool, cat) then
                    found = tool
                    break
                end
            end
            WeaponCache[cat] = found
        end
    end

    local function hookInventoryListeners()
        local function connectCharacter(character)
            if not character then return end
            table.insert(API.Connections, character.ChildAdded:Connect(function(child)
                if child:IsA('Tool') then refreshWeaponPointers() end
            end))
            table.insert(API.Connections, character.ChildRemoved:Connect(function(child)
                if child:IsA('Tool') then refreshWeaponPointers() end
            end))
        end

        local function connectBackpack(backpack)
            if not backpack then return end
            table.insert(API.Connections, backpack.ChildAdded:Connect(function(child)
                if child:IsA('Tool') then refreshWeaponPointers() end
            end))
            table.insert(API.Connections, backpack.ChildRemoved:Connect(function(child)
                if child:IsA('Tool') then refreshWeaponPointers() end
            end))
        end

        if LocalPlayer.Character then connectCharacter(LocalPlayer.Character) end
        table.insert(API.Connections, LocalPlayer.CharacterAdded:Connect(function(character)
            connectCharacter(character)
            task.delay(0.2, refreshWeaponPointers)
        end))

        local backpack = LocalPlayer:FindFirstChild('Backpack') or LocalPlayer:WaitForChild('Backpack', 5)
        if backpack then connectBackpack(backpack) end
        table.insert(API.Connections, LocalPlayer.ChildAdded:Connect(function(child)
            if child.Name == 'Backpack' then connectBackpack(child) end
        end))
    end

    hookInventoryListeners()
    refreshWeaponPointers()

    -- the equip is only real once the tool is parented to the character (or a
    -- tool of the right category is already in hand), so confirm before firing
    local function waitEquipped(category, tool, timeout)
        local deadline = os.clock() + (timeout or 0.35)
        repeat
            local character = LocalPlayer.Character
            if character then
                if tool and tool.Parent == character then
                    return true
                end
                local held = character:FindFirstChildOfClass('Tool')
                if held and matchToolCategory(held, category) then
                    return true
                end
            end
            RunService.Heartbeat:Wait()
        until os.clock() >= deadline
        return false
    end

    local CATEGORY_SLOT_KEY = {
        Melee = Enum.KeyCode.One,
        Fruit = Enum.KeyCode.Two,
        Sword = Enum.KeyCode.Three,
        Gun   = Enum.KeyCode.Four,
    }

    local function InstantEquipTool(category)
        local character = LocalPlayer.Character
        if not character then return false end
        local humanoid = character:FindFirstChildOfClass('Humanoid')
        if not humanoid then return false end

        local current = character:FindFirstChildOfClass('Tool')
        if current and matchToolCategory(current, category) then
            return true
        end

        local tool = WeaponCache[category]
        if not tool or not tool.Parent then
            refreshWeaponPointers()
            tool = WeaponCache[category]
        end

        if tool and tool.Parent then
            pcall(function() humanoid:EquipTool(tool) end)
            if waitEquipped(category, tool, 0.35) then
                return true
            end
            pcall(function()
                if tool.Parent ~= character then tool.Parent = character end
            end)
            if waitEquipped(category, tool, 0.15) then
                return true
            end
        end

        local slotKey = CATEGORY_SLOT_KEY[category]
        if slotKey then
            VirtualInputManager:SendKeyEvent(true, slotKey, false, game)
            microWait(0.005)
            VirtualInputManager:SendKeyEvent(false, slotKey, false, game)
            return waitEquipped(category, nil, 0.35)
        end

        return false
    end

    local function findAndRequireData(tool)
        if not tool then return nil end
        if toolDataCache[tool.Name] then return toolDataCache[tool.Name] end

        local dataModule = tool:FindFirstChild('Data')
        if not dataModule then
            for _, child in ipairs(tool:GetChildren()) do
                if child:IsA('ModuleScript') and child.Name == 'Data' then
                    dataModule = child
                    break
                end
            end
        end

        if dataModule and dataModule:IsA('ModuleScript') then
            local data = nil
            pcall(function() data = require(dataModule) end)
            if (not data or type(data) ~= 'table') and type(getrenv) == 'function' then
                pcall(function()
                    local renv = getrenv()
                    if renv and type(renv.require) == 'function' then
                        data = renv.require(dataModule)
                    end
                end)
            end
            if type(data) == 'table' and type(data.Cooldown) == 'table' then
                toolDataCache[tool.Name] = data.Cooldown
                return data.Cooldown
            end
        end
        return nil
    end

    local function checkSkillCooldown(cat, skillKey)
        local tool = WeaponCache[cat]
        if not tool then return true, 0 end

        local cooldowns = toolDataCache[tool.Name] or findAndRequireData(tool)
        if not cooldowns then return true, 0 end

        local normalizedKey = (skillKey == 'Tap') and 'TAP' or string.upper(skillKey)
        local duration = cooldowns[normalizedKey]
        if not duration then return true, 0 end

        local timers = toolCooldownTimers[tool.Name]
        if timers and timers[normalizedKey] then
            local remaining = timers[normalizedKey] - tick()
            if remaining > 0.35 then
                return false, remaining
            elseif remaining > 0 then
                microWait(remaining)
                return true, 0
            end
        end

        return true, 0
    end

    local function GetKeyCode(str)
        str = string.upper(str)
        if str == '1' then return Enum.KeyCode.One
        elseif str == '2' then return Enum.KeyCode.Two
        elseif str == '3' then return Enum.KeyCode.Three
        elseif str == '4' then return Enum.KeyCode.Four
        end
        local ok, keyCode = pcall(function() return Enum.KeyCode[str] end)
        if ok then return keyCode end
        return nil
    end

    local function GetSlotFromCategory(cat)
        if cat == 'Melee' then return '1'
        elseif cat == 'Fruit' then return '2'
        elseif cat == 'Sword' then return '3'
        elseif cat == 'Gun' then return '4'
        end
        return '1'
    end

    local function pressKeyInstant(keyCode)
        VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
        microWait(0.005)
        VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
    end

    local activeFakeUseButtons = {}

    local function detectMobile()
        local isMobile = false
        pcall(function()
            local LastInput = require(ReplicatedStorage.Modules.LastInput)
            if LastInput and LastInput.IsMobile then
                isMobile = LastInput:IsMobile()
            elseif LastInput and LastInput.Get then
                isMobile = (LastInput:Get() == 'Touch')
            else
                isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
            end
        end)
        return isMobile
    end

    local function isMobilePlayer()
        if genv.Ahk_WasMobileBeforeCombo ~= nil then
            return genv.Ahk_WasMobileBeforeCombo == true
        end
        return detectMobile()
    end

    local function getOfficialUseButton()
        local pg = PlayerGui or (LocalPlayer and LocalPlayer:FindFirstChild('PlayerGui'))
        if not pg then return nil end

        local mobileButtons = pg:FindFirstChild('MobileContextButtons')
        local frame = mobileButtons and mobileButtons:FindFirstChild('ContextButtonFrame')
        if frame then
            for _, child in ipairs(frame:GetChildren()) do
                if child:IsA('GuiButton') and (child.Name == 'Use' or child.Name == 'Attack'
                    or child.Name:find('Use') or child.Name:find('Attack')) then
                    return child
                end
            end
        end

        local main = pg:FindFirstChild('Main')
        local bottomList = main and main:FindFirstChild('BottomHUDList')
        local universal = bottomList and bottomList:FindFirstChild('UniversalContextButtons')
        if universal then
            for _, child in ipairs(universal:GetChildren()) do
                if child:IsA('GuiButton') and (child.Name == 'Use' or child.Name == 'Attack'
                    or child.Name:find('Use') or child.Name:find('Attack')) then
                    return child
                end
            end
        end

        local contextGui = pg:FindFirstChild('ContextActionGui')
        local contextFrame = contextGui and contextGui:FindFirstChild('ContextButtonFrame')
        if contextFrame then
            for _, child in ipairs(contextFrame:GetChildren()) do
                if child:IsA('GuiButton') and (child.Name:find('Use') or child.Name:find('Attack')) then
                    return child
                end
            end
        end

        return nil
    end

    local function fakeInputUseButton()
        pcall(function()
            local useBtn = getOfficialUseButton()
            if not useBtn then return end

            useBtn.Visible = true

            local uiScale = useBtn:FindFirstChildWhichIsA('UIScale')
            local originalScale = uiScale and uiScale.Scale or 1
            if not uiScale then
                uiScale = Instance.new('UIScale')
                uiScale.Parent = useBtn
                originalScale = 1
            end

            TweenService:Create(uiScale, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                Scale = originalScale * 0.88,
            }):Play()

            local glow = useBtn:FindFirstChild('SelectedGlow')
            if glow then
                glow.ImageColor3 = Color3.fromRGB(0, 255, 230)
                glow.ImageTransparency = 0.05
            end

            task.delay(0.1, function()
                if uiScale and uiScale.Parent then
                    TweenService:Create(uiScale, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                        Scale = originalScale,
                    }):Play()
                end
                if glow and glow.Parent then
                    TweenService:Create(glow, TweenInfo.new(0.2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
                        ImageTransparency = 1,
                    }):Play()
                end
                useBtn.Visible = true
            end)
        end)
    end

    local function fakeMobileSkillUse(skillKeyStr, state, category)
        if not isMobilePlayer() then return end
        if not skillKeyStr or skillKeyStr == 'Tap' then
            if state then
                task.spawn(fakeInputUseButton)
            end
            return
        end
        local normalizedKey = string.upper(tostring(skillKeyStr))

        pcall(function()
            local character = LocalPlayer.Character
            local tool = character and character:FindFirstChildOfClass('Tool')
            if not tool and category and WeaponCache[category] then
                tool = WeaponCache[category]
            end

            local skillsGui = PlayerGui and PlayerGui:FindFirstChild('Main') and PlayerGui.Main:FindFirstChild('Skills')

            if skillsGui then
                local toolContainer = nil
                if tool then
                    toolContainer = skillsGui:FindFirstChild(tool.Name)
                end

                if not toolContainer then
                    for _, child in ipairs(skillsGui:GetChildren()) do
                        if child:IsA('Frame') and child.Visible and child.Name ~= 'Container'
                            and (child:FindFirstChild(normalizedKey) or child:FindFirstChild('Skill_' .. normalizedKey)) then
                            toolContainer = child
                            break
                        end
                    end
                end
                if not toolContainer then
                    for _, child in ipairs(skillsGui:GetChildren()) do
                        if child:IsA('Frame') and child.Name ~= 'Container'
                            and (child:FindFirstChild(normalizedKey) or child:FindFirstChild('Skill_' .. normalizedKey)) then
                            toolContainer = child
                            break
                        end
                    end
                end
                if not toolContainer and skillsGui:FindFirstChild('Container') then
                    local container = skillsGui.Container
                    if tool then
                        toolContainer = container:FindFirstChild(tool.Name)
                    end
                    if not toolContainer then
                        for _, child in ipairs(container:GetChildren()) do
                            if child:IsA('Frame') and child.Name ~= 'Template'
                                and (child:FindFirstChild(normalizedKey) or child:FindFirstChild('Skill_' .. normalizedKey)) then
                                toolContainer = child
                                break
                            end
                        end
                    end
                end

                local keyFrame = toolContainer and (toolContainer:FindFirstChild(normalizedKey)
                    or toolContainer:FindFirstChild('Skill_' .. normalizedKey))
                local mobileBtn = keyFrame and (keyFrame:FindFirstChild('Mobile') or keyFrame:FindFirstChild('_Mobile'))

                if mobileBtn then
                    if state then
                        if activeFakeUseButtons[mobileBtn] == nil then
                            activeFakeUseButtons[mobileBtn] = {
                                Visible = true,
                                BgColor = mobileBtn.BackgroundColor3,
                                BgTrans = mobileBtn.BackgroundTransparency,
                            }
                        end
                        mobileBtn.Visible = true
                        mobileBtn.BackgroundColor3 = Color3.fromRGB(0, 255, 255)
                        mobileBtn.BackgroundTransparency = 0.15

                        local uiScale = mobileBtn:FindFirstChildWhichIsA('UIScale')
                        if not uiScale then
                            uiScale = Instance.new('UIScale')
                            uiScale.Parent = mobileBtn
                        end
                        uiScale.Scale = 0.88
                        TweenService:Create(uiScale, TweenInfo.new(0.08, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                            Scale = 1.0,
                        }):Play()

                        task.delay(0.12, function()
                            local original = activeFakeUseButtons[mobileBtn]
                            if original then
                                mobileBtn.BackgroundColor3 = original.BgColor
                                mobileBtn.BackgroundTransparency = original.BgTrans
                                activeFakeUseButtons[mobileBtn] = nil
                            else
                                mobileBtn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
                                mobileBtn.BackgroundTransparency = 0.5
                            end
                            mobileBtn.Visible = true
                        end)
                    else
                        local original = activeFakeUseButtons[mobileBtn]
                        if original then
                            mobileBtn.BackgroundColor3 = original.BgColor
                            mobileBtn.BackgroundTransparency = original.BgTrans
                            activeFakeUseButtons[mobileBtn] = nil
                        else
                            mobileBtn.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
                            mobileBtn.BackgroundTransparency = 0.5
                        end
                        mobileBtn.Visible = true
                    end
                end
            end

            local controllers = ReplicatedStorage:FindFirstChild('Controllers')
            local uiController = controllers and controllers:FindFirstChild('UI')
            local MobileUIController = uiController and require(uiController.MobileUIController)

            if MobileUIController and MobileUIController.GetContextButton then
                local contextBtn = MobileUIController:GetContextButton('Skill_' .. normalizedKey)
                    or MobileUIController:GetContextButton(normalizedKey)
                if contextBtn then
                    contextBtn:SetAttribute('Selected', state)
                    if state then
                        task.delay(0.12, function()
                            contextBtn:SetAttribute('Selected', false)
                        end)
                    end
                end
            end

            local mobileButtons = PlayerGui and PlayerGui:FindFirstChild('MobileContextButtons')
            local frame = mobileButtons and mobileButtons:FindFirstChild('ContextButtonFrame')
            local contextGuiBtn = frame and (frame:FindFirstChild('Skill_' .. normalizedKey) or frame:FindFirstChild(normalizedKey))
            if contextGuiBtn then
                contextGuiBtn:SetAttribute('Selected', state)
                local glow = contextGuiBtn:FindFirstChild('SelectedGlow')
                if glow then
                    glow.ImageColor3 = Color3.fromRGB(0, 255, 230)
                    glow.ImageTransparency = state and 0.05 or 1
                    if state then
                        task.delay(0.12, function()
                            glow.ImageTransparency = 1
                        end)
                    end
                end
                if state then
                    task.delay(0.12, function()
                        contextGuiBtn:SetAttribute('Selected', false)
                    end)
                end
            end

            if state then
                task.spawn(fakeInputUseButton)
            end
        end)
    end

    local function resetAllFakeMobileSkillUse()
        pcall(function()
            for button, original in pairs(activeFakeUseButtons) do
                if button and button.Parent then
                    button.BackgroundColor3 = original.BgColor
                    button.BackgroundTransparency = original.BgTrans
                    button.Visible = true
                end
            end
            table.clear(activeFakeUseButtons)

            local useBtn = getOfficialUseButton()
            if useBtn then
                useBtn.Visible = true
            end
        end)
    end

    -- the Cooldown frame under Main.Skills.<Tool>.<Slot> is the client's own
    -- proof a skill went off: its Visible/Size signature moves on every cast
    local function cooldownSlotFrame(skillKeyStr)
        local skillsGui = PlayerGui and PlayerGui:FindFirstChild('Main') and PlayerGui.Main:FindFirstChild('Skills')
        if not skillsGui then return nil end

        local key = string.upper(skillKeyStr)
        local candidates = { key, 'Skill_' .. key }
        local character = LocalPlayer.Character
        local tool = character and character:FindFirstChildOfClass('Tool')

        if tool then
            local container = skillsGui:FindFirstChild(tool.Name)
            if container then
                for _, name in ipairs(candidates) do
                    local frame = container:FindFirstChild(name)
                    if frame then return frame end
                end
            end
        end

        for _, child in ipairs(skillsGui:GetChildren()) do
            if child:IsA('Frame') and child.Name ~= 'Container' then
                for _, name in ipairs(candidates) do
                    local frame = child:FindFirstChild(name)
                    local mobile = frame and frame:FindFirstChild('Mobile')
                    if mobile and mobile:IsA('GuiButton') and mobile.Visible then
                        return frame
                    end
                end
            end
        end

        return nil
    end

    local function cooldownSignature(frame)
        if not (frame and frame.Parent) then return nil end
        local ok, value = pcall(function()
            return tostring(frame.Visible) .. '|' .. tostring(frame.Size)
        end)
        return ok and value or nil
    end

    local function waitCooldownChange(frame, before, timeout)
        local deadline = os.clock() + (timeout or API.VerifyDelay)
        repeat
            local now = cooldownSignature(frame)
            if now == nil then
                return false
            end
            if now ~= before then
                return true
            end
            RunService.Heartbeat:Wait()
        until os.clock() >= deadline
        return false
    end

    -- blind = a second press with no readable overlay; only used when the
    -- overlay is missing, otherwise the verify path retries on evidence
    local function pressSkillKey(skillKey, holdDuration, blind)
        if holdDuration and holdDuration > 0 then
            VirtualInputManager:SendKeyEvent(true, skillKey, false, game)
            smartAdaptiveWait(holdDuration)
            VirtualInputManager:SendKeyEvent(false, skillKey, false, game)
            if blind then
                RunService.RenderStepped:Wait()
                VirtualInputManager:SendKeyEvent(true, skillKey, false, game)
                smartAdaptiveWait(holdDuration)
                VirtualInputManager:SendKeyEvent(false, skillKey, false, game)
            end
            return
        end

        VirtualInputManager:SendKeyEvent(true, skillKey, false, game)
        VirtualInputManager:SendKeyEvent(false, skillKey, false, game)

        if blind then
            RunService.RenderStepped:Wait()
            VirtualInputManager:SendKeyEvent(true, skillKey, false, game)
            VirtualInputManager:SendKeyEvent(false, skillKey, false, game)
        end
    end

    local function castSkillStrictSequence(skillKeyStr, holdDuration, category)
        if skillKeyStr == 'Tap' then
            if isMobilePlayer() then
                task.spawn(fakeInputUseButton)
            end
            local character = LocalPlayer.Character
            local tool = character and character:FindFirstChildOfClass('Tool')
            if tool then
                tool:Activate()
                if holdDuration and holdDuration > 0 then
                    smartAdaptiveWait(holdDuration)
                    if tool.Deactivate then pcall(function() tool:Deactivate() end) end
                end
            else
                if mousemoveabs then mousemoveabs(0, 0) else VirtualInputManager:SendMouseMoveEvent(0, 0, game) end
                VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
                if holdDuration and holdDuration > 0 then
                    smartAdaptiveWait(holdDuration)
                    VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
                else
                    VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
                    VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
                    RunService.RenderStepped:Wait()
                    VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
                end
            end
            return true
        end

        local skillKey = GetKeyCode(skillKeyStr)
        if not skillKey then return false end

        if isMobilePlayer() then
            task.spawn(function()
                fakeMobileSkillUse(skillKeyStr, true, category)
            end)
        end

        local slotFrame = API.Retry and cooldownSlotFrame(skillKeyStr) or nil
        local cooldownFrame = slotFrame and slotFrame:FindFirstChild('Cooldown') or nil
        local before = cooldownSignature(cooldownFrame)

        pressSkillKey(skillKey, holdDuration, before == nil)

        if before and genv.Ahk_isComboActive then
            if not waitCooldownChange(cooldownFrame, before, API.VerifyDelay) then
                microWait(API.RetryDelay)
                pressSkillKey(skillKey, holdDuration, false)
            end
        end

        return true
    end

    function API.addStep(cat, key, delay, hold)
        for _, item in ipairs(API.Queue) do
            if item.cat == cat and item.key == key then
                item.delay = delay or item.delay
                item.hold = hold or item.hold
                return item
            end
        end

        local item = {
            cat = cat,
            key = key,
            delay = delay or 0.08,
            hold = hold or 0,
            switchDelay = 0.08,
        }
        table.insert(API.Queue, item)
        return item
    end

    function API.updateStep(cat, key, delay, hold)
        for _, item in ipairs(API.Queue) do
            if item.cat == cat and item.key == key then
                if delay ~= nil then item.delay = delay end
                if hold ~= nil then item.hold = hold end
                return
            end
        end
    end

    function API.removeStep(cat, key)
        for index, item in ipairs(API.Queue) do
            if item.cat == cat and item.key == key then
                table.remove(API.Queue, index)
                return
            end
        end
    end

    function API.clearQueue()
        table.clear(API.Queue)
    end

    function API.setEquipMode(mode)
        API.EquipMode = (mode == 'V1') and 'V1' or 'V2'
        genv.Ahk_SelectedMod = API.EquipMode
    end

    function API.stop()
        API.Signal = false
        genv.Ahk_isComboActive = false
        genv.Ahk_WasMobileBeforeCombo = false
    end

    function API.runNow()
        if API.Enabled then
            API.Signal = true
        end
    end

    local function runCombo()
        if not API.Enabled or API.IsActive or #API.Queue == 0 then return end

        API.IsActive = true
        genv.Ahk_isComboActive = true
        genv.Ahk_WasMobileBeforeCombo = detectMobile()

        local initialMouseLocked = false
        local initialMobileMode = 1
        pcall(function()
            local CameraModule = require(LocalPlayer.PlayerScripts.PlayerModule.CameraModule)
            if CameraModule.activeCameraController and CameraModule.activeCameraController.GetIsMouseLocked then
                initialMouseLocked = CameraModule.activeCameraController:GetIsMouseLocked()
            end
        end)
        pcall(function()
            local events = ReplicatedStorage:FindFirstChild('Events')
            local remote = events and events:FindFirstChild('GetCurrentMobileMouseLockMode')
            if remote then
                initialMobileMode = remote:Invoke()
            end
        end)

        local guard = nil
        if not initialMouseLocked then
            guard = RunService.RenderStepped:Connect(function()
                if not genv.Ahk_isComboActive then return end
                pcall(function()
                    local CameraModule = require(LocalPlayer.PlayerScripts.PlayerModule.CameraModule)
                    if CameraModule.activeCameraController and CameraModule.activeCameraController:GetIsMouseLocked() then
                        CameraModule.activeCameraController:SetIsMouseLocked(false)
                    end
                end)
            end)
        end

        local lastCategory = nil
        for index, item in ipairs(API.Queue) do
            if not API.Enabled or not genv.Ahk_isComboActive then break end

            local isAny = item.cat == 'AnyTool'
            local ready = (API.AdaptiveFlex or isAny) and true or checkSkillCooldown(item.cat, item.key)

            if ready then
                if not API.AdaptiveFlex and not isAny and lastCategory ~= item.cat then
                    if lastCategory and item.switchDelay and item.switchDelay > 0 then
                        smartAdaptiveWait(item.switchDelay)
                    end

                    if API.EquipMode == 'V2' then
                        InstantEquipTool(item.cat)
                    else
                        local character = LocalPlayer.Character
                        local current = character and character:FindFirstChildOfClass('Tool')
                        if not current or not matchToolCategory(current, item.cat) then
                            local slotKey = GetKeyCode(GetSlotFromCategory(item.cat))
                            if slotKey then
                                pressKeyInstant(slotKey)
                                RunService.RenderStepped:Wait()
                            end
                        end
                    end
                    lastCategory = item.cat
                end

                if index == 1 then
                    local needed = 0.05
                    if item.delay and item.delay > 0 then
                        needed = math.max(0, needed - item.delay)
                    end
                    if needed > 0 then
                        microWait(needed)
                    end
                end

                if item.delay and item.delay > 0 then
                    smartAdaptiveWait(item.delay)
                end

                castSkillStrictSequence(item.key, item.hold, item.cat)
            end
        end

        microWait(0.04)
        genv.Ahk_isComboActive = false
        genv.Ahk_WasMobileBeforeCombo = false
        resetAllFakeMobileSkillUse()

        if guard then
            guard:Disconnect()
            guard = nil
        end

        pcall(function()
            local CameraModule = require(LocalPlayer.PlayerScripts.PlayerModule.CameraModule)
            if CameraModule.activeCameraController then
                CameraModule.activeCameraController:SetIsMouseLocked(initialMouseLocked)
            end
            local events = ReplicatedStorage:FindFirstChild('Events')
            local remote = events and events:FindFirstChild('SetMobileMouseLockMode')
            if remote then
                remote:Fire(initialMobileMode)
            end
        end)

        task.wait(API.ComboCooldown)
        API.IsActive = false
    end

    table.insert(API.Connections, RunService.Stepped:Connect(function()
        if not API.Enabled then return end
        if API.Signal then
            API.Signal = false
            task.spawn(runCombo)
        end
    end))

    -- called from the app's __namecall hook: one metamethod hook, two jobs —
    -- the CommE Soru trigger and the per-tool cooldown bookkeeping
    function API.observe(method, self, ...)
        if method ~= 'FireServer' and method ~= 'InvokeServer' then return end

        local first = select(1, ...)

        if method == 'FireServer' and self and self.Name == 'CommE' and first == 'Soru' then
            if API.Enabled and not API.IsActive then
                API.Signal = true
            end
        end

        if type(first) ~= 'string' then return end

        local character = LocalPlayer.Character
        local tool = character and character:FindFirstChildOfClass('Tool')
        if not tool then return end

        task.spawn(function()
            if not API.Alive then return end

            local cooldowns = toolDataCache[tool.Name] or findAndRequireData(tool)
            if not cooldowns then return end

            local skillKey = string.upper(first)
            local duration = tonumber(cooldowns[skillKey] or cooldowns[first])
            if not duration then return end

            if skillKey == 'V' then
                duration = character:GetAttribute('DimensionSpawned') and 16 or 8
            elseif skillKey == 'TAP' then
                local inArena = LocalPlayer:FindFirstChild('PvpSessionDirectorComponent')
                    or workspace:GetAttribute('MAP') == 'Dungeons'
                if inArena then duration = 0.8 end
            end

            duration = duration * API.CooldownMultiplier
            microWait(0.04)
            toolCooldownTimers[tool.Name] = toolCooldownTimers[tool.Name] or {}
            toolCooldownTimers[tool.Name][skillKey] = tick() + duration
        end)
    end

    function API.serialize()
        local out = {
            SelectedMod = API.EquipMode,
            AdaptiveFlex = API.AdaptiveFlex,
            Queue = {},
        }
        for _, item in ipairs(API.Queue) do
            table.insert(out.Queue, {
                cat = item.cat,
                key = item.key,
                delay = item.delay,
                hold = item.hold,
                switchDelay = item.switchDelay,
            })
        end
        return HttpService:JSONEncode(out)
    end

    function API.deserialize(raw)
        local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
        if not ok or type(decoded) ~= 'table' then return false end

        API.clearQueue()

        if decoded.SelectedMod == 'V1' or decoded.SelectedMod == 'V2' then
            API.setEquipMode(decoded.SelectedMod)
        end
        if decoded.AdaptiveFlex ~= nil then
            API.AdaptiveFlex = decoded.AdaptiveFlex == true
            genv.Ahk_AdaptiveFlex = API.AdaptiveFlex
        end

        if type(decoded.Queue) == 'table' then
            for _, item in ipairs(decoded.Queue) do
                if type(item) == 'table' and type(item.cat) == 'string' and type(item.key) == 'string' then
                    table.insert(API.Queue, {
                        cat = item.cat,
                        key = item.key,
                        delay = tonumber(item.delay) or 0,
                        hold = tonumber(item.hold) or 0,
                        switchDelay = tonumber(item.switchDelay) or 0.08,
                    })
                end
            end
        end

        if type(API.onQueueChanged) == 'function' then
            API.onQueueChanged()
        end
        return true
    end

    local function configPath(name)
        return Folders.Configs .. '/' .. name .. '.json'
    end

    function API.saveConfig(name)
        if type(writefile) ~= 'function' then return false end
        return (pcall(writefile, configPath(name), API.serialize()))
    end

    function API.loadConfig(name)
        if type(isfile) ~= 'function' or type(readfile) ~= 'function' then return false end
        local path = configPath(name)
        if not isfile(path) then return false end
        local ok, raw = pcall(readfile, path)
        if not ok then return false end
        return API.deserialize(raw)
    end

    function API.deleteConfig(name)
        if type(isfile) ~= 'function' or type(delfile) ~= 'function' then return false end
        local path = configPath(name)
        if not isfile(path) then return false end
        return (pcall(delfile, path))
    end

    function API.listConfigs()
        local list = {}
        if type(listfiles) ~= 'function' then return list end
        local ok, files = pcall(listfiles, Folders.Configs)
        if not ok or type(files) ~= 'table' then return list end
        for _, path in ipairs(files) do
            local name = tostring(path):match('([^/\\]+)%.json$')
            if name then
                table.insert(list, name)
            end
        end
        table.sort(list)
        return list
    end

    function API.destroy()
        API.Alive = false
        API.Enabled = false
        API.Signal = false
        genv.Ahk_isComboActive = false
        for _, connection in ipairs(API.Connections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(API.Connections)
        pcall(resetAllFakeMobileSkillUse)
    end

    return API
end)()

-- ---------------------------------------------------------------------------
-- AHK tab controls
-- Built inside a function so the widget handles stay scoped to the tab build
-- instead of living on the main chunk for the whole session.
-- ---------------------------------------------------------------------------
local function buildAhkMacroTab()

local AhkBox = SubCombo:AddLeftGroupbox('Soru AHK')

AhkBox:AddToggle('AhkEnabled', {
    Text = 'Enable Soru AHK',
    Default = false,
    Callback = function(Value)
        AHK.Enabled = Value
        if not Value then
            AHK.stop()
        end
    end,
})

AhkBox:AddDropdown('AhkEquipMode', {
    Text = 'Mode',
    Values = { ['V2 — instant'] = 'V2', ['V1 — hotbar'] = 'V1' },
    Default = 'V2',
    Callback = function(Value)
        AHK.setEquipMode(Value)
    end,
})

local AhkActionBox = SubCombo:AddRightGroupbox('Action editor')

local function notify(text)
    pcall(function() Library:Notify(text, 3) end)
end

local AhkQueueLabel = AhkActionBox:AddLabel({ Text = 'Queue: empty', DoesWrap = true })

local function renderQueue()
    if #AHK.Queue == 0 then
        AhkQueueLabel:SetText('Queue: empty — toggle a key in Skills')
        return
    end

    local out = { string.format('Queue: %d step%s', #AHK.Queue, #AHK.Queue == 1 and '' or 's') }
    for index, item in ipairs(AHK.Queue) do
        out[#out + 1] = string.format(
            '%d. %s · %s   d %.2f  h %.2f',
            index,
            item.cat,
            item.key,
            item.delay or 0,
            item.hold or 0
        )
    end
    AhkQueueLabel:SetText(table.concat(out, '\n'))
end

local refreshQueueLabel = renderQueue

AhkActionBox:AddLabel('Manual run'):AddKeyPicker('AhkRunKey', {
    Default = 'None',
    Mode = 'Press',
    Text = 'Run combo',
    NoUI = false,
    Callback = function()
        AHK.runNow()
    end,
})

AhkActionBox:AddButton({
    Text = 'Clear combo',
    Func = function()
        AHK.clearQueue()
        if type(AHK.onQueueChanged) == 'function' then
            AHK.onQueueChanged()
        end
    end,
})

AhkActionBox:AddButton({
    Text = 'Calculate delays',
    Func = function()
        if #AHK.Queue == 0 then
            notify('AHK: queue is empty')
            return
        end
        local ping = 0.05
        pcall(function()
            ping = LocalPlayer:GetNetworkPing()
        end)
        if type(ping) ~= 'number' or ping <= 0 then ping = 0.05 end
        local prevCat = nil
        for index, item in ipairs(AHK.Queue) do
            local delay
            if index == 1 then
                delay = math.max(0.04, ping * 1.1)
            elseif prevCat ~= item.cat then
                delay = math.max(0.14, ping * 1.6)
                item.switchDelay = math.max(0.08, ping * 1.2)
            else
                delay = math.max(0.03, ping * 0.8)
            end
            item.delay = math.floor(delay * 100 + 0.5) / 100
            prevCat = item.cat
        end
        if type(AHK.onQueueChanged) == 'function' then
            AHK.onQueueChanged()
        end
        notify('AHK: delays recalculated')
    end,
})

AhkActionBox:AddButton({
    Text = 'Export code',
    Func = function()
        local raw = AHK.serialize()
        pcall(function()
            if type(setclipboard) == 'function' then
                setclipboard(raw)
            elseif type(toclipboard) == 'function' then
                toclipboard(raw)
            end
        end)
        notify('AHK: config copied')
    end,
})

local SkillTabs = SubSkills:AddLeftTabbox('Skills')

local SKILL_SETS = {
    { Name = 'Melee', Keys = { 'Z', 'X', 'C' } },
    { Name = 'Fruit', Keys = { 'Z', 'X', 'C', 'V', 'F', 'Tap' } },
    { Name = 'Sword', Keys = { 'Z', 'X' } },
    { Name = 'Gun', Keys = { 'Z', 'X' } },
    { Name = 'AnyTool', Keys = { 'Z', 'X', 'C', 'V', 'F', 'Tap' } },
}

local skillControls = {}
local syncing = false

for _, set in ipairs(SKILL_SETS) do
    local page = SkillTabs:AddTab(set.Name)

    for _, key in ipairs(set.Keys) do
        local id = set.Name .. '_' .. key
        local controls = {}

        controls.toggle = page:AddToggle('Ahk_' .. id, {
            Text = key,
            Default = false,
            Callback = function(Value)
                if syncing then return end
                if Value then
                    local delay = tonumber(controls.delay.Value) or 0.08
                    local hold = tonumber(controls.hold.Value) or 0
                    AHK.addStep(set.Name, key, delay, hold)
                else
                    AHK.removeStep(set.Name, key)
                end
                refreshQueueLabel()
            end,
        })

        controls.delay = page:AddInput('Ahk_' .. id .. '_Delay', {
            Text = key .. ' delay',
            Default = '0.08',
            Placeholder = '0.08',
            Numeric = true,
            Finished = true,
            AllowEmpty = false,
            EmptyReset = '0.08',
            ClearTextOnFocus = false,
            Callback = function(Value)
                if syncing then return end
                local delay = math.clamp(tonumber(Value) or 0.08, 0, 1)
                AHK.updateStep(set.Name, key, delay, nil)
                renderQueue()
            end,
        })

        controls.hold = page:AddInput('Ahk_' .. id .. '_Hold', {
            Text = key .. ' hold',
            Default = '0.00',
            Placeholder = '0.00',
            Numeric = true,
            Finished = true,
            AllowEmpty = false,
            EmptyReset = '0',
            ClearTextOnFocus = false,
            Callback = function(Value)
                if syncing then return end
                local hold = math.clamp(tonumber(Value) or 0, 0, 1)
                AHK.updateStep(set.Name, key, nil, hold)
                renderQueue()
            end,
        })

        skillControls[id] = controls
    end
end

SkillTabs:SetMaxHeight(520)

AHK.onQueueChanged = function()
    syncing = true
    local wanted = {}
    for _, item in ipairs(AHK.Queue) do
        wanted[item.cat .. '_' .. item.key] = item
    end
    for id, controls in pairs(skillControls) do
        local item = wanted[id]
        controls.delay:SetValue(string.format('%.2f', item and item.delay or 0.08))
        controls.hold:SetValue(string.format('%.2f', item and item.hold or 0))
        controls.toggle:SetValue(item ~= nil)
    end
    syncing = false
    refreshQueueLabel()
end

local AhkConfigBox = SubConfig:AddLeftGroupbox('Config profile')

local autoLoadName = ''
pcall(function()
    if type(isfile) == 'function' and type(readfile) == 'function' and isfile(AHK.Folders.AutoLoad) then
        autoLoadName = readfile(AHK.Folders.AutoLoad) or ''
    end
end)

local ConfigName = AhkConfigBox:AddInput('AhkConfigName', {
    Text = 'Config name',
    Default = autoLoadName ~= '' and autoLoadName or 'default',
    Placeholder = 'default',
    Finished = true,
    ClearTextOnFocus = false,
})

local ConfigList = AhkConfigBox:AddDropdown('AhkConfigList', {
    Text = 'Saved configs',
    Values = { 'default' },
    Default = autoLoadName ~= '' and autoLoadName or 'default',
    Callback = function(Value)
        ConfigName:SetValue(Value)
    end,
})

local function cleanConfigName()
    local name = tostring(ConfigName.Value or ''):gsub('[^%w_%-]', '')
    if name == '' then name = 'default' end
    return name
end

local function refreshConfigList()
    local list = AHK.listConfigs()
    if #list == 0 then list = { 'default' } end
    ConfigList:SetValues(list)
end

AhkConfigBox:AddButton({
    Text = 'Save config',
    Func = function()
        local name = cleanConfigName()
        if AHK.saveConfig(name) then
            notify('AHK config saved: ' .. name)
            refreshConfigList()
        else
            notify('AHK config: writefile unavailable')
        end
    end,
})

AhkConfigBox:AddButton({
    Text = 'Load config',
    Func = function()
        local name = cleanConfigName()
        if AHK.loadConfig(name) then
            notify('AHK config loaded: ' .. name)
        else
            notify('AHK config not found: ' .. name)
        end
    end,
})

AhkConfigBox:AddButton({
    Text = 'Delete config',
    Func = function()
        local name = cleanConfigName()
        if AHK.deleteConfig(name) then
            notify('AHK config deleted: ' .. name)
            refreshConfigList()
        else
            notify('AHK config not found: ' .. name)
        end
    end,
})

AhkConfigBox:AddToggle('AhkAutoLoad', {
    Text = 'Auto-load on inject',
    Default = autoLoadName ~= '',
    Callback = function(Value)
        pcall(function()
            if type(writefile) ~= 'function' then return end
            writefile(AHK.Folders.AutoLoad, Value and cleanConfigName() or '')
        end)
    end,
})

refreshConfigList()

if autoLoadName ~= '' then
    task.spawn(function()
        task.wait(0.6)
        if AHK.loadConfig(autoLoadName) then
            ConfigName:SetValue(autoLoadName)
        end
    end)
end

Config.__AHK = AHK

end

buildAhkMacroTab()

local bunnyHopEnabled = false
local bunnyHopConn = nil

local function applyBunnyHop(character)
    if bunnyHopConn then
        bunnyHopConn:Disconnect()
        bunnyHopConn = nil
    end
    if not character then
        return
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
    if not humanoid then
        return
    end

    bunnyHopConn = humanoid.AnimationPlayed:Connect(function(track)
        local anim = track.Animation
        local id = anim and tostring(anim.AnimationId):match("%d+")
        local animName = string.lower(anim and anim.Name or "")
        if bunnyHopEnabled and (string.find(animName, "dash") or string.find(animName, "flashstep") or id == "17555632156" or id == "1846164274" or id == "1846163351") then
            task.spawn(function()
                task.wait(0.05)
                if humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
                    humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
                end
            end)
        end
    end)
end

if LocalPlayer then
    if LocalPlayer.Character then
        task.spawn(applyBunnyHop, LocalPlayer.Character)
    end
    LocalPlayer.CharacterAdded:Connect(function(character)
        task.wait(0.2)
        applyBunnyHop(character)
    end)
end
local TabMovement = Window:AddTab('Movement', ICON_MOVEMENT)

local MoveBox = TabMovement:AddLeftGroupbox('Bunny Hop')

MoveBox:AddToggle('BunnyHopToggle', {
    Text = 'Bunny Hop',
    Default = false,
    Callback = function(Value)
        bunnyHopEnabled = Value
    end,
})

local TabSettings = Window:AddTab('UI Settings', ICON_SETTINGS)
local SettingsMenu = TabSettings:AddLeftGroupbox('Menu')

SettingsMenu:AddSlider('UICornerSlider', {
    Text = 'Corner Radius',
    Default = Library.CornerRadius,
    Min = 0,
    Max = 20,
    Rounding = 0,
    Callback = function(Value)
        Window:SetCornerRadius(Value)
    end,
})

SettingsMenu:AddDivider()

-- KeyPicker lives on Label/Button/SubButton, never on a Groupbox.
SettingsMenu:AddLabel('Menu bind'):AddKeyPicker('MenuKeybind', {
    Default = 'RightShift',
    NoUI = true,
    Text = 'Menu keybind',
})

SettingsMenu:AddButton({
    Text = 'Unload',
    Func = function()
        Library:Unload()
    end,
})

-- Layout controls live in their own pcall: a failure here must never stop the
-- ThemeManager / SaveManager sections from being built further down.
do
    local built, buildError = pcall(function()
        local SettingsLayout = TabSettings:AddRightGroupbox('Layout', 'panel-top')

        SettingsLayout:AddDropdown('LayoutHeaderMode', {
            Text = 'Title bar',
            Values = {
                ['Top left'] = 'top',
                ['Top centered'] = 'centered',
                ['Inside content'] = 'content',
            },
            Default = Layout.getMode(),
            Callback = function(Value)
                Layout.setMode(Value)
            end,
        })

        SettingsLayout:AddDropdown('LayoutTheme', {
            Text = 'Theme',
            Values = {
                ['Sex'] = 'site',
                ['Mono'] = 'mono',
                ['Void'] = 'void',
                ['Ghost'] = 'ghost',
                ['Blood'] = 'blood',
                ['Chrome'] = 'chrome',
                ['Violet'] = 'violet',
                ['Ember'] = 'ember',
                ['Ice'] = 'ice',
            },
            Default = Layout.getTheme(),
            Callback = function(Value)
                Layout.setTheme(Value)
            end,
        })

        SettingsLayout:AddSlider('LayoutSidebarWidth', {
            Text = 'Sidebar width',
            Default = Layout.getWidth(),
            Min = 132,
            Max = 220,
            Rounding = 0,
            Suffix = ' px',
            Callback = function(Value)
                Layout.setWidth(Value)
            end,
        })

        SettingsLayout:AddLabel('Icon + name — 132 px keeps the labels readable.', true)
    end)

    if not built then
        warn('[layout] settings box failed: ' .. tostring(buildError))
    end
end

-- Legacy module adapter: modules built against the old API use
-- tab:CreateSection(name, icon, side) and {Name, Flag} element tables.
-- Obsidian exposes Tab:AddGroupbox + Funcs:AddToggle(Idx, Info) instead.
local function legacySectionProxy(tab, icon)
    local proxy = {}
    local counter = 0

    local function nextIdx(flag)
        counter = counter + 1
        return flag or ('legacy_' .. counter)
    end

    function proxy:CreateSection(name, _iconAsset, side)
        local ok, box = pcall(function()
            return tab:AddGroupbox({
                Name = tostring(name),
                IconName = icon,
                Side = (type(side) == 'string' and side) or 'Left',
            })
        end)
        if not ok or not box then
            warn('[modules] groupbox failed: ' .. tostring(name) .. ' -> ' .. tostring(box))
            return nil
        end

        local section = {}

        function section:AddToggle(info)
            if type(info) ~= 'table' then return nil end
            return box:AddToggle(nextIdx(info.Flag), {
                Text = info.Name,
                Default = info.Default == true,
                Callback = info.Callback,
            })
        end

        function section:AddSlider(info)
            if type(info) ~= 'table' then return nil end
            return box:AddSlider(nextIdx(info.Flag), {
                Text = info.Name,
                Default = tonumber(info.Default) or 0,
                Min = tonumber(info.Min) or 0,
                Max = tonumber(info.Max) or 100,
                Rounding = tonumber(info.Decimals) or 0,
                Suffix = info.Suffix,
                Callback = info.Callback,
            })
        end

        function section:AddDropdown(info)
            if type(info) ~= 'table' then return nil end
            return box:AddDropdown(nextIdx(info.Flag), {
                Text = info.Name,
                Values = info.Options,
                Default = info.Default,
                Multi = info.Multi == true,
                Searchable = info.Searchable == true,
                Callback = info.Callback,
            })
        end

        return section
    end

    return proxy
end

local ModulesTab = Window:AddTab('Modules', 'puzzle')

-- Tab rail paint: mockup values — #0e0e0e hover, #111 active row, 4 px corner
-- and a 1 px accent bar with a vertical fade on the active tab. The library
-- only tweens BackgroundTransparency, so the colour and the bar live here.
do
    local TweenService = game:GetService('TweenService')
    local ACTIVE_BG = Color3.fromRGB(17, 17, 17)
    local HOVER_BG = Color3.fromRGB(14, 14, 14)

    local function isActive(tab)
        return Library.ActiveTab == tab
    end

    local function paint(tab)
        local button = tab.Button
        if not button then
            return
        end

        local registry = Library.Registry[button]
        if registry then
            -- Keep the active fill fixed through UpdateColorsUsingRegistry.
            registry.BackgroundColor3 = function()
                return ACTIVE_BG
            end
        end
        button.BackgroundColor3 = ACTIVE_BG

        local bar = button:FindFirstChild('TabAccent')
        if not bar then
            bar = Instance.new('Frame')
            bar.Name = 'TabAccent'
            bar.AnchorPoint = Vector2.new(0, 0.5)
            bar.Position = UDim2.new(0, 0, 0.5, 0)
            bar.Size = UDim2.fromOffset(1, 20)
            bar.BackgroundColor3 = Color3.new(1, 1, 1)
            bar.BackgroundTransparency = 1
            bar.BorderSizePixel = 0
            bar.Parent = button

            local fade = Instance.new('UIGradient')
            fade.Rotation = 90
            fade.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(0.5, 0),
                NumberSequenceKeypoint.new(1, 1),
            })
            fade.Parent = bar
        end

        button.MouseEnter:Connect(function()
            if isActive(tab) then
                return
            end
            button.BackgroundColor3 = HOVER_BG
            TweenService:Create(button, Library.TweenInfo, {
                BackgroundTransparency = 0,
            }):Play()
        end)

        button.MouseLeave:Connect(function()
            if isActive(tab) then
                return
            end
            TweenService:Create(button, Library.TweenInfo, {
                BackgroundTransparency = 1,
            }):Play()
        end)

        button.MouseButton1Click:Connect(function()
            button.BackgroundColor3 = ACTIVE_BG
        end)
    end

    for _, tab in pairs(Library.Tabs) do
        paint(tab)
    end

    task.spawn(function()
        while not Library.Unloaded do
            local accent = Library.Scheme.AccentColor
            for _, tab in pairs(Library.Tabs) do
                local button = tab.Button
                local bar = button and button:FindFirstChild('TabAccent')
                if bar then
                    bar.BackgroundColor3 = accent
                    bar.BackgroundTransparency = (Library.ActiveTab == tab) and 0 or 1
                end
            end
            task.wait(0.15)
        end
    end)
end

local MODULE_BINDINGS = {
    { key = 'SkyAura',        icon = 'sparkles' },
    { key = 'Stretched',      icon = 'monitor' },
    { key = 'FakeHeadless',   icon = 'user-x' },
    { key = 'FakeKorblox',    icon = 'bone' },
    { key = 'DracoCleaner',   icon = 'flame' },
    { key = 'ControlRoom',    icon = 'door-closed' },
}

for _, entry in ipairs(MODULE_BINDINGS) do
    local mod = api(entry.key)
    if type(mod) == 'table' and type(mod.Bind) == 'function' then
        local ok, err = pcall(mod.Bind, mod, legacySectionProxy(ModulesTab, entry.icon))
        if not ok then
            warn(('[modules] %s bind failed: %s'):format(entry.key, tostring(err)))
        end
    else
        warn(('[modules] %s missing from getgenv'):format(entry.key))
    end
end

-- The three dash extenders live in Movement: their groupboxes are created on
-- the right column so Bunny Hop keeps the left one.
local MOVEMENT_BINDINGS = {
    { key = 'DiamondBoost',  icon = 'gem',    side = 'Left' },
    { key = 'SanguineBoost', icon = 'swords', side = 'Right' },
    { key = 'DTalonBoost',   icon = 'zap',    side = 'Right' },
}

for _, entry in ipairs(MOVEMENT_BINDINGS) do
    local mod = api(entry.key)
    if type(mod) == 'table' and type(mod.Bind) == 'function' then
        local ok, err = pcall(mod.Bind, mod, legacySectionProxy(TabMovement, entry.icon), entry.side)
        if not ok then
            warn(('[movement] %s bind failed: %s'):format(entry.key, tostring(err)))
        end
    else
        warn(('[movement] %s missing from getgenv'):format(entry.key))
    end
end

-- Mobile menu button: logo only, transparent, draggable.
-- Replaces the library's Toggle/Lock pair (ShowMobileButtons = false above).
do
    -- Logo comes straight from the repo. Executors with getcustomasset load the
    -- PNG bytes; otherwise fall back to a Roblox asset id.
    local LOGO_URL = repo .. 'assets/logo.png'
    local LOGO_FALLBACK = 'rbxassetid://0' -- FILL: decal id, only used if getcustomasset is missing

    local function resolveLogo()
        if type(getcustomasset) == 'function' and type(writefile) == 'function' then
            local ok, asset = pcall(function()
                local fileName = 'desync_logo.png'
                writefile(fileName, game:HttpGet(LOGO_URL))
                return getcustomasset(fileName)
            end)
            if ok and type(asset) == 'string' and asset ~= '' then
                return asset
            end
        end
        if LOGO_FALLBACK ~= 'rbxassetid://0' then
            return LOGO_FALLBACK
        end
        return nil
    end

    local host = Library.ScreenGui
    if not host then
        local ok, core = pcall(function() return game:GetService('CoreGui') end)
        host = ok and core or nil
    end

    local logo = resolveLogo()

    if host and logo then
        local gui = Instance.new('ScreenGui')
        gui.Name = 'MenuButton'
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 2147483000
        gui.Parent = host

        local button = Instance.new('ImageButton')
        button.Name = 'MenuToggle'
        button.Size = UDim2.fromOffset(52, 52)
        button.Position = UDim2.new(0, 12, 0.5, -26)
        button.AnchorPoint = Vector2.new(0, 0.5)
        button.BackgroundTransparency = 1
        button.BorderSizePixel = 0
        button.AutoButtonColor = false
        button.Image = logo
        button.ImageTransparency = 0
        button.ScaleType = Enum.ScaleType.Fit
        button.Parent = gui

        local pressedAt, dragging, moved, origin, startPos = 0, false, 0, nil, nil

        button.InputBegan:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.Touch
                and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
                return
            end
            pressedAt = os.clock()
            dragging = true
            moved = 0
            origin = Vector2.new(input.Position.X, input.Position.Y)
            startPos = button.Position
        end)

        UserInputService.InputChanged:Connect(function(input)
            if not dragging then return end
            if input.UserInputType ~= Enum.UserInputType.Touch
                and input.UserInputType ~= Enum.UserInputType.MouseMovement then
                return
            end

            local now = Vector2.new(input.Position.X, input.Position.Y)
            if not origin then return end

            local delta = now - origin
            moved = math.max(moved, delta.Magnitude)
            if moved < 6 then return end

            local viewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
                or Vector2.new(1280, 720)

            local x = math.clamp(startPos.X.Offset + delta.X, 0, viewport.X - button.AbsoluteSize.X)
            local y = math.clamp(startPos.Y.Offset + delta.Y, 0, viewport.Y - button.AbsoluteSize.Y)
            button.Position = UDim2.fromOffset(x, y)
        end)

        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.Touch
                and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
                return
            end
            if not dragging then return end

            dragging = false
            local held = os.clock() - pressedAt
            if moved < 6 and held < 1.2 then
                Library:Toggle()
            end
        end)
    end
end

Library.ToggleKeybind = Options.MenuKeybind

-- Manager setup is guarded per step: a broken addon must not silence the rest.
local function guard(Label, Fn)
    local ok, err = pcall(Fn)
    if not ok then
        warn(('[%s] %s'):format(Label, tostring(err)))
    end
    return ok
end

if ThemeManager then
    guard('theme', function()
        ThemeManager:SetLibrary(Library)
        ThemeManager:SetFolder('desync')
    end)
else
    warn('[theme] ThemeManager not loaded from the pinned commit')
end

if SaveManager then
    guard('config', function()
        SaveManager:SetLibrary(Library)
        SaveManager:IgnoreThemeSettings()
        SaveManager:SetIgnoreIndexes({ 'MenuKeybind' })
        SaveManager:SetFolder('desync/configs')
    end)
else
    warn('[config] SaveManager not loaded from the pinned commit')
end

if SaveManager then
    guard('config', function()
        SaveManager:BuildConfigSection(TabSettings)
    end)
end

if ThemeManager then
    guard('theme', function()
        ThemeManager:ApplyToTab(TabSettings)
    end)
end

Window:SetFooter('desync.cc  ·  loaded')

Library:Notify('desync.cc loaded', 5)
