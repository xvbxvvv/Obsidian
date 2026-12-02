print('[desync] boot')
-- ==============================================================================
-- metaWin.cc — Private Edition (Noir & Blanc)
-- ------------------------------------------------------------------------------
-- Assemblage :
--   1. silent-aim-fixed.lua — Silent Aim complet (FOV / 180° / 360°, ciblage,
--      prédiction, tracer)
--   2. soru.lua            — Silent Aim Soru uniquement (__namecall + __index)
--   3. sangzBoost.lua      — Sanguine Art Z dash extender (onglet Movement)
--   4. esp.lua             — ESP Mango.WTF (onglet ESP, module verbatim)
--   5. exemple.lua         — Squelette d'interface Library / Linoria
-- ==============================================================================

local Players = game:GetService('Players')
local RunService = game:GetService('RunService')
local UserInputService = game:GetService('UserInputService')
local LocalPlayer = Players.LocalPlayer

-- Sources de la bibliothèque, essayées dans l'ordre. Le premier raw qui répond
-- et qui compile gagne : un hôte qui bloque les IP de datacenter (403 Cloudflare)
-- ou qui tombe ne bloque plus le chargement.
local repo = 'https://raw.githubusercontent.com/xvbxvvv/Obsidian/main/'
local Library = loadstring(game:HttpGet(repo .. 'Library.lua'))()
local ThemeManager = loadstring(game:HttpGet(repo .. 'addons/ThemeManager.lua'))()
local SaveManager = loadstring(game:HttpGet(repo .. 'addons/SaveManager.lua'))()

local Options = Library.Options
local Toggles = Library.Toggles
print('[desync] library + addons ok')

-- Thème noir & blanc : anneau FOV / tracer blancs
_G.FOVThemeColor = Color3.fromRGB(255, 255, 255)

-- ---------------------------------------------------------------------------
-- MODULE 1+2 : SILENT AIM COMPLET + SORU (silent-aim-fixed.lua / soru.lua)
-- ---------------------------------------------------------------------------

--[[
    Reconstruction — Module Silent Aim (Dynasty Hub / Blox Fruits)
    ------------------------------------------------------------------
    Obfuscateur source : LuaObfuscator.com (Alpha 0.10.9) — CFF + renommage
    Déob de travail    : lua-x.online (dynastydeobf.lua, 5093 lignes)
    Runtime            : Roblox / Luau — Blox Fruits
    Périmètre          : Silent Aim uniquement (hook namecall, ciblage,
                         prédiction, FOV, blacklist, tracer)
    Confiance          : HIGH — chaque constante perdue par lua-x a été
                         relue dans le blob original (original-raw.lua),
                         qui conserve les littéraux malgré l'obfuscation.

    Variables non résolues : 0. Les 17 déclarations que lua-x avait
    supprimées sont restaurées avec leur valeur d'origine, voir le bloc
    « GLOBALES RESTAURÉES » ci-dessous.

    Sources :
      - dynastydeobf.lua  : déob lua-x (structure, logique)
      - original-raw.lua  : blob LuaObfuscator (valeurs exactes)
]]

-- ============================================================
-- SERVICES
-- ============================================================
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

-- Références de méthodes (évite les appels récursifs dans le hook)
local FindFirstChild          = clonefunction(game.FindFirstChild)
local FindFirstChildOfClass   = clonefunction(game.FindFirstChildOfClass)
local GetAttribute            = clonefunction(game.GetAttribute)
local GetPlayerFromCharacter  = clonefunction(Players.GetPlayerFromCharacter)
local getnamecallmethod       = clonefunction(getnamecallmethod)
local checkcaller             = clonefunction(checkcaller)

local Config = getgenv()  -- v13 : table de configuration globale du hub

-- ============================================================
-- CONFIG PAR DÉFAUT (lignes 190-204 du déob)
-- ============================================================
Config.FOVRadius          = Config.FOVRadius or 130
Config.MaxDistance        = Config.MaxDistance or 2000
Config.SilentAimEnabled   = (Config.SilentAimEnabled ~= false) and true
Config.SoruSilentEnabled  = (Config.SoruSilentEnabled ~= false) and true
Config.TargetPriority     = Config.TargetPriority or "Nearest"
Config.LockedPlayer       = Config.LockedPlayer
Config.PlayerBlacklist    = Config.PlayerBlacklist or {}
Config.ShowFOV            = (Config.ShowFOV ~= false) and true
Config.ShowTracer         = (Config.ShowTracer ~= false) and true
Config.CurrentTarget      = nil
Config.FOVPositionMode    = Config.FOVPositionMode or "Middle"
Config.LockedPartName     = Config.LockedPartName or "HumanoidRootPart"
Config.PredictionEnabled  = (Config.PredictionEnabled ~= false) and true
Config.PredictionFactor   = Config.PredictionFactor or 0.115
-- Suivi de slam : cible en chute (X Shark Anchor, tout skill qui plaque)
-- -> l'aim vise le point d'impact sous la cible au lieu de sa position aérienne.
Config.SlamFollow         = (Config.SlamFollow ~= false) and true
Config.SlamVelThreshold   = Config.SlamVelThreshold or -8
Config.SlamLeadMax        = Config.SlamLeadMax or 0.30
Config.GroundSnap         = Config.GroundSnap or 2.5
Config.TargetMode         = Config.TargetMode or "Both"
Config.HitboxEnabled      = (Config.HitboxEnabled ~= false) and true
Config.HitboxSize         = Config.HitboxSize or 15
Config.SilentAimMode      = Config.SilentAimMode or "FOV"
Config.TracerOrigin       = Config.TracerOrigin or "Center"
Config.TracerThickness    = Config.TracerThickness or 1.5
Config.TracerTransparency = Config.TracerTransparency or 1
Config.BlacklistIgnoreM1  = Config.BlacklistIgnoreM1 == true
Config.BlacklistPortalTap = (Config.BlacklistPortalTap ~= false) and true
Config.ReleaseOnGrab      = (Config.ReleaseOnGrab ~= false) and true
Config.SkillBlacklist     = Config.SkillBlacklist or {
    Melee = {Z = false, X = false, C = false},
    Sword = {Z = false, X = false},
    Gun   = {Z = false, X = false},
    Fruit = {Z = false, X = false, C = false, V = false, F = false},
}

-- ============================================================
-- GLOBALES PERDUES PAR LUA-X — VALEURS RÉCUPÉRÉES
-- lua-x a supprimé les déclarations `local v140x = ...` mais gardé les
-- usages. Chaque valeur ci-dessous est lue dans le blob original
-- (original-raw.lua) : la colonne de droite donne l'identifiant source.
-- Plus aucun __UNKNOWN sur ce bloc.
-- ============================================================
local lastM1At             = 0       -- v1407  <- blob v148
local equippedWeaponType   = nil     -- v1408  <- blob v152
local m1Held               = false   -- v1409  <- blob v149
local M1_RELEASE_WINDOW    = 0.65    -- v1410  <- blob v150
local aimBlocked           = false   -- v1411  <- blob v153
local SKILL_RELEASE_WINDOW = 0.85    -- v1412  <- blob v151
local instantSoruSpam      = false   -- v1413  <- blob v132  (toggle "Instant Soru")
local soruSpamGuard        = false   -- v1414  <- blob v134
local soruCooldown         = 0.05    -- v1415  <- blob v133  (défaut du slider)
local targetCandidate      = nil     -- v1416  <- blob v166
local lastScanAt           = 0       -- v1417  <- blob v167
local SCAN_INTERVAL        = 0.05    -- v1418  <- blob v168
-- v1419 (blob v1624) est locale au scan : réinitialisée à math.huge à chaque passe.
local dodgeEnabled         = false   -- v1403  <- blob v135
local dodgeInProgress      = false   -- v1404  <- blob v137
local dodgeStrength        = 2       -- v1405  <- blob v136
local dodgeElapsed         = 0       -- v1406  <- blob v2072

-- ============================================================
-- INTERFACE — cercle FOV + tracer
-- (lignes 216-270 du déob ; lua-x avait perdu les références v44/v45/v50
--  en écrivant Instance.new("ScreenGui").Name = ... au lieu de v44)
-- ============================================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "MobileAimbotGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = (type(gethui) == "function" and gethui()) or CoreGui or PlayerGui

local fovFrame = Instance.new("Frame")       -- v45
fovFrame.Name = "FOVCircle"
fovFrame.AnchorPoint = Vector2.new(0.5, 0.5)
fovFrame.BackgroundTransparency = 1
fovFrame.Visible = false
fovFrame.Parent = screenGui

local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(1, 0)
fovCorner.Parent = fovFrame

local fovStroke = Instance.new("UIStroke")   -- v47
fovStroke.Thickness = 2
fovStroke.Color = _G.FOVThemeColor or Color3.fromRGB(88, 101, 242)
fovStroke.Transparency = 0.2
fovStroke.Parent = fovFrame

local centerDot = Instance.new("Frame")      -- v48
centerDot.Name = "CenterDot"
centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
centerDot.Position = UDim2.new(0.5, 0, 0.5, 0)
centerDot.BackgroundColor3 = _G.FOVThemeColor or Color3.fromRGB(88, 101, 242)
centerDot.BackgroundTransparency = 0.1
centerDot.Parent = fovFrame

local dotCorner = Instance.new("UICorner")
dotCorner.CornerRadius = UDim.new(1, 0)
dotCorner.Parent = centerDot

local tracerFrame = Instance.new("Frame")    -- v50
tracerFrame.Name = "AimTracerLine"
tracerFrame.AnchorPoint = Vector2.new(0.5, 0.5)
tracerFrame.BorderSizePixel = 0
tracerFrame.BackgroundColor3 = _G.FOVThemeColor or Color3.fromRGB(88, 101, 242)
tracerFrame.BackgroundTransparency = 0
tracerFrame.ZIndex = 10
tracerFrame.Visible = false
tracerFrame.Parent = screenGui

-- v51 : dernière position connue du pointeur
local pointerPosition = (camera and Vector2.new(
    camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)) or Vector2.new(400, 300)

-- v52 : positionne le cercle FOV
local function updateFOVPosition(position)
    -- Blob v111 : sortie si le cadre n'existe pas, est caché, ou sans caméra.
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

-- Le déob remplace v43 (WorldToViewportPoint) si la caméra change
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    if workspace.CurrentCamera then
        camera = workspace.CurrentCamera
        WorldToViewportPoint = clonefunction(camera.WorldToViewportPoint)
    end
end)

-- ============================================================
-- HELPERS DE BASE
-- ============================================================

-- v67 : le cercle FOV suit-il la souris/le doigt ?
local function fovFollowsPointer()
    local mode = Config.FOVPositionMode
    return (mode == "Mouse/Touch") or (mode == "Mouse") or (mode == "Touch")
end

-- v68 : centre du FOV en pixels (souris ou centre viewport)
local function getFOVCenter()
    if fovFollowsPointer() then
        return pointerPosition
    end
    local size = (camera and camera.ViewportSize) or Vector2.new(800, 600)
    return Vector2.new(size.X * 0.5, size.Y * 0.5)
end

-- Sol de la cible, échantillonné hors hook (Heartbeat), cache 0.25 s.
-- Le raycast est marqué pour que le __namecall hook ne le réécrive pas.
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

-- v69 : prédiction de position (velocity * facteur, réduit sous 25 studs)
-- Cible en chute / plaquée (vy <= SlamVelThreshold) : l'aim vise sous elle,
-- au point d'impact, au lieu de sa position encore en l'air.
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

    if close then
        factor = factor * 0.45
    end
    return pos + (velocity * factor)
end

-- v75 : ne réécrit que les arguments à plus de 14 studs du joueur
local function isBeyondRewriteRadius(point, reference)
    if not reference then
        return true
    end
    return (point - reference).Magnitude >= 14
end

-- Un argument est réécrit s'il est loin du joueur, ou s'il colle déjà à la
-- cible : après un slam, la cible est à moins de 14 studs et le grab doit
-- quand même recevoir le point visé.
local function shouldRewritePoint(point, reference, targetPart)
    if isBeyondRewriteRadius(point, reference) then
        return true
    end
    return targetPart ~= nil and (point - targetPart.Position).Magnitude <= 8
end

-- Cible en chute / plaquée : le lock ne se relâche pas pendant le slam,
-- même si elle sort du cercle FOV en tombant.
local function isSlamActive(part)
    if not Config.SlamFollow or not part or not part:IsA("BasePart") then
        return false
    end
    local velocity = part.AssemblyLinearVelocity
    return velocity ~= nil and velocity.Y <= (Config.SlamVelThreshold or -8)
end

-- v43 wrapper : screen position + onScreen
local function worldToScreen(worldPos)
    local screen, onScreen = WorldToViewportPoint(camera, worldPos)
    return screen, onScreen
end

-- ============================================================
-- VALIDATION DE CIBLE
-- ============================================================

-- v57 : cache des zones sûres (sphères/parts), rafraîchi toutes les 5 s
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

-- v58 : le personnage est-il physiquement dans une zone sûre ?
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

-- v59 : le joueur est-il en combat (attribut, composant PvP, ou dégâts récents) ?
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

-- v60 : le joueur est-il en zone sûre (attribut ou géométrie) ?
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

-- v61 : true = cible à IGNORER
local function isInvalidTarget(part, player, bypassSafeZone)
    if not part or not part.Parent then
        return true
    end
    local humanoid = FindFirstChildOfClass(part, "Humanoid")
    if not humanoid or humanoid.Health <= 0 then
        return true
    end
    -- Les modèles du dossier Enemies sont toujours valides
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

-- v91 : part candidate encore valide pour le tick courant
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

-- ============================================================
-- PRIORITE DE CIBLAGE
-- Nearest / Low HP / Looking At Me / Lock Player
-- ============================================================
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

-- ============================================================
-- COLLECTE DES CANDIDATS
-- ============================================================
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

-- v65 : miroir du dossier Enemies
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

-- v66 : reconstruit la liste selon TargetMode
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

-- ============================================================
-- SÉLECTION DE CIBLE (mode FOV)
-- v70 : scoring = distance écran * 0.7 + distance monde * 0.006
-- ============================================================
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

-- ============================================================
-- BLACKLIST (skills + M1)
-- ============================================================
local skillKeyFromCode = {
    [Enum.KeyCode.Z] = "Z", [Enum.KeyCode.X] = "X", [Enum.KeyCode.C] = "C",
    [Enum.KeyCode.V] = "V", [Enum.KeyCode.F] = "F",
}
local keyCodeForSkill = {
    Z = Enum.KeyCode.Z, X = Enum.KeyCode.X, C = Enum.KeyCode.C,
    V = Enum.KeyCode.V, F = Enum.KeyCode.F,
}
local skillHeld        = {}  -- v78
local skillReleasedAt  = {}  -- v79
local lastSkillAt      = 0

local fightingStyles = {
    combat = true, ["black leg"] = true, electro = true, ["fishman karate"] = true,
    ["dragon claw"] = true, superhuman = true, ["death step"] = true,
    ["sharkman karate"] = true, ["electric claw"] = true, ["dragon talon"] = true,
    godhuman = true, ["sanguine art"] = true,
}

-- v81 : type d'arme équipée, déduit du Tool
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

-- v82 : un TextBox a-t-il le focus ? (évite d'aimer pendant la saisie)
local function isTextBoxFocused()
    local ok, focused = pcall(function()
        return UserInputService:GetFocusedTextBox()
    end)
    return ok and focused ~= nil
end

-- v83 : horodate le M1 sur chaque Tool
local function bindToolM1(tool)
    pcall(function()
        tool:SetAttribute("__BlacklistBound", true)
    end)
    tool.Activated:Connect(function()
        lastM1At = os.clock()
    end)
end

-- v84 : surveille les Tools du personnage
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

-- v85 : retrouve la touche (Z/X/C/V/F) associée à un bouton GUI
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

-- v86 : le GUI est-il dans un conteneur de skills mobile ?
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

-- v87 : branche les événements d'un bouton de skill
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

-- Inputs clavier/souris → blacklist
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

-- ============================================================
-- GRAB RELEASE BYPASS (Shark Anchor Z / CDK Z)
-- Si l'ennemi est attrapé pendant le hold du Z, le relâchement part
-- là où le joueur vise ; sinon Silent Aim continue de viser la cible.
-- ============================================================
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

-- Signal serveur exact de Shark Anchor Z (EffectContainer.Anchor.Z ID == 3, Chars)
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

-- v88 : l'aim est-il bloqué (M1 ou skill en cours / récent) ?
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

-- v89 : même verdict, mais sur les arguments d'un namecall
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

-- ============================================================
-- SORU / DODGE (présents dans le hook namecall)
-- ============================================================
-- v73 : retrouve l'objet "Soru" du personnage
local function getSoru()
    local character = LocalPlayer.Character
    local soru = character and FindFirstChild(character, "Soru")
    if soru then return soru end
    local chars = FindFirstChild(workspace, "Characters")
    local mine = chars and FindFirstChild(chars, LocalPlayer.Name)
    return mine and FindFirstChild(mine, "Soru")
end

-- v72 : active/désactive un objet (Soru) via Enabled ou Disabled
local function setSoruEnabled(soru, state)
    pcall(function() soru.Enabled = state end)
    pcall(function() soru.Disabled = not state end)
end

-- v74 : impulsion de dodge (translate le personnage)
local function doDodge()
    -- Blob : `if not v135 or v137 or (v136<=1) then return end`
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
                -- [FIXED: lua-x artifact] branche vide dans le déob.
                direction = Vector3.new(humanoid.MoveDirection.X, 0, humanoid.MoveDirection.Z).Unit
            else
                -- [FIXED: lua-x artifact] 3e branche perdue : repli sur le LookVector.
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

-- ============================================================
-- HOOK __namecall
-- ============================================================
local originalIndex
local localMouse = LocalPlayer and LocalPlayer:GetMouse()

-- v73 : retrouve l'objet "Soru" du personnage -- appelant = script Soru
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
    if not Config.SilentAimEnabled and not Config.SoruSilentEnabled and not instantSoruSpam and not dodgeEnabled then
        return originalNamecall(self, ...)
    end

    local method = getnamecallmethod()

    -- Spam Instant Soru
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

    -- Dodge sur l'event Dodge
    if dodgeEnabled and not dodgeInProgress
        and method == "FireServer" and self and self.Name == "CommE"
        and select(1, ...) == "Dodge" then
        doDodge()
    end

    -- SILENT AIM : SORU UNIQUEMENT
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

    -- SILENT AIM
    if Config.SilentAimEnabled then
        local target = Config.CurrentTarget
        if target and target.Parent then
            if (method == "FireServer" or method == "InvokeServer") and not skipNamecall[self.Name] then
                local args = {...}
                if not isNamecallBlocked(args) then
                    local character = LocalPlayer.Character
                    local hrp = character and FindFirstChild(character, "HumanoidRootPart")
                    local reference = hrp and hrp.Position
                    local aimPosition = nil   -- v314
                    local rewrote = false     -- v315

                    for i = 1, #args do
                        local arg = args[i]
                        local argType = typeof(arg)
                        if argType == "Vector3"
                            and shouldRewritePoint(arg, reference, target) then
                            -- [FIXED: lua-x artifact] v314 (position prédite) était
                            -- utilisée mais jamais calculée dans le déob.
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

                    -- [FIXED: lua-x artifact] v315 n'était jamais assigné : le déob
                    -- renvoyait toujours le namecall d'origine, même après réécriture.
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

-- ============================================================
-- BOUCLE DE CIBLAGE — Heartbeat
-- ============================================================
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
            -- Mode FOV
            -- [FIXED: lua-x artifact] v1420 = getTarget(...) était assigné puis
            -- jamais lu ; l'affectation utile de targetCandidate avait disparu.
            targetCandidate = getTarget(getFOVCenter())
        end
    end

    -- Slam : rafraîchit le sol sous la cible quand elle chute / est plaquée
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

-- ============================================================
-- RENDU — cercle FOV, tracer
-- ============================================================
RunService.RenderStepped:Connect(function(dt)
    local active = Config.SilentAimEnabled
    if not active then
        if fovFrame and fovFrame.Visible then fovFrame.Visible = false end
        if tracerFrame and tracerFrame.Visible then tracerFrame.Visible = false end
        return
    end

    local target = Config.CurrentTarget

    -- Cercle FOV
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

    -- Tracer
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

-- ---------------------------------------------------------------------------
-- MODULE 3 : SANGUINE ART Z — sangzBoost.lua
-- ---------------------------------------------------------------------------

do
    --[[
        sangzBoost.lua — Sanguine Art Z Dash Extender (CFrame pur)
        ---------------------------------------------------------
        Allonge la distance parcourue lors du Z de Sanguine Art par
        translation CFrame progressive (sans LinearVelocity / BodyVelocity).
        Compatible PC & Mobile (Animator).
    ]]

    local Players           = game:GetService("Players")
    local RunService        = game:GetService("RunService")
    local UserInputService  = game:GetService("UserInputService")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local workspace         = game:GetService("Workspace")

    local env = (type(getgenv) == "function" and getgenv()) or _G

    -- Nettoyage si le script est ré-exécuté dans la même session
    if type(env.__SangZBoostCleanup) == "function" then
        pcall(env.__SangZBoostCleanup)
    end

    env.SangZBoost = env.SangZBoost or {}
    local Config = env.SangZBoost
    if Config.Enabled == nil then Config.Enabled = false end
    Config.Delay     = Config.Delay or 0.18      -- attente max avant le boost (démarre dès que le perso avance)
    Config.Duration  = Config.Duration or 0.36   -- durée du boost en secondes (indépendant des FPS)
    Config.Speed     = Config.Speed or 260       -- studs/sec ajoutés en CFrame
    Config.Cooldown  = Config.Cooldown or 0.35
    if Config.StopOnHit == nil then Config.StopOnHit = true end -- coupe le boost dès qu'une cible proche est touchée/grab

    local TOOL_NAME = "Sanguine Art"
    local SANGUINE_ANIMS = {
        [13804825021] = true,
        [14418370048] = true,
    }

    local LocalPlayer = Players.LocalPlayer
    local PlayerGui   = LocalPlayer and (LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 15))

    local connections = {}
    local animConn = nil
    local boundAnimator = nil

    local lastBurstAt     = 0
    local boostPendingEnd = 0
    local boostTimeLeft   = 0
    local hitSnapshots  = nil

    local raycastExclude
    do
        local ok, val = pcall(function() return Enum.RaycastFilterType.Exclude end)
        if not ok or not val then
            ok, val = pcall(function() return Enum.RaycastFilterType.Blacklist end)
        end
        if ok then
            raycastExclude = val
        end
    end

    local function track(conn)
        if conn then
            connections[#connections + 1] = conn
        end
        return conn
    end

    local function isSanguineEquipped()
        local char = LocalPlayer and LocalPlayer.Character
        if not char then return false end
        local tool = char:FindFirstChildOfClass("Tool")
        return tool ~= nil and tool.Name == TOOL_NAME
    end

    local function cancelBoost()
        boostPendingEnd = 0
        boostTimeLeft = 0
        hitSnapshots = nil
    end

    local function snapshotNearbyTargets()
        local snaps = {}
        local char = LocalPlayer and LocalPlayer.Character
        local myHrp = char and char:FindFirstChild("HumanoidRootPart")
        if not myHrp then return snaps end
        local myPos = myHrp.Position

        local function addModel(model)
            if not model or model == char or snaps[model] then return end
            local hum = model:FindFirstChildOfClass("Humanoid")
            local hrp = model:FindFirstChild("HumanoidRootPart")
            if hum and hrp and hum.Health > 0 and (hrp.Position - myPos).Magnitude <= 90 then
                local stun = model:FindFirstChild("Stun")
                local busy = model:FindFirstChild("Busy")
                snaps[model] = {
                    hum = hum,
                    hrp = hrp,
                    hp = hum.Health,
                    stun = (stun and stun:IsA("NumberValue")) and stun or nil,
                    startStun = (stun and stun:IsA("NumberValue")) and stun.Value or 0,
                    busy = (busy and busy:IsA("BoolValue")) and busy or nil,
                    startBusy = (busy and busy:IsA("BoolValue")) and busy.Value or false,
                }
            end
        end

        local enemies = workspace:FindFirstChild("Enemies")
        if enemies then
            for _, m in ipairs(enemies:GetChildren()) do
                if m:IsA("Model") then addModel(m) end
            end
        end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                addModel(plr.Character)
            end
        end
        return snaps
    end

    -- Déclenchement unique : l'animation réelle du Z de Sanguine Art.
    -- Aucune touche, aucun clic, aucun bouton de GUI ne peut armer le boost.
    local function triggerBoost()
        if not Config.Enabled then return end
        if not isSanguineEquipped() then
            cancelBoost()
            return
        end
        local now = os.clock()
        if (now - lastBurstAt) < (Config.Cooldown or 0.35) then
            return
        end
        lastBurstAt = now
        hitSnapshots = Config.StopOnHit and snapshotNearbyTargets() or nil
        boostTimeLeft = 0
        boostPendingEnd = now + math.max(0, Config.Delay or 0.18)
    end

    local function watchCharacter(character)
        if not character then return end
        local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
        local animator = humanoid and (humanoid:FindFirstChildOfClass("Animator") or humanoid:WaitForChild("Animator", 5))
        if not animator or animator == boundAnimator then return end

        if animConn then
            animConn:Disconnect()
            animConn = nil
        end
        boundAnimator = animator
        animConn = animator.AnimationPlayed:Connect(function(trackObj)
            if not Config.Enabled or not isSanguineEquipped() then return end
            local ok, animId = pcall(function()
                return trackObj.Animation and trackObj.Animation.AnimationId
            end)
            local num = ok and type(animId) == "string" and tonumber(animId:match("%d+"))
            if num and SANGUINE_ANIMS[num] then
                triggerBoost()
            end
        end)
    end

    if LocalPlayer then
        if LocalPlayer.Character then
            task.spawn(watchCharacter, LocalPlayer.Character)
        end
        track(LocalPlayer.CharacterAdded:Connect(watchCharacter))
    end

    -- Aucun hook clavier / tactile : le boost ne se déclenche que sur
    -- l'animation du Z (AnimationPlayed ci-dessus), PC comme mobile.
    -- Les taps sur le menu ou sur n'importe quel bouton d'interface
    -- ne peuvent donc plus lancer le dash.

    local function hasGrabbedTarget(myPos)
        if not Config.StopOnHit or not hitSnapshots then
            return false
        end
        for model, info in pairs(hitSnapshots) do
            if model.Parent and info.hum.Parent and info.hrp.Parent then
                if (info.hrp.Position - myPos).Magnitude <= 32 then
                    local hpDropped = info.hum.Health < (info.hp - 0.1)
                    local stunned = info.stun and info.stun.Parent and info.stun.Value > info.startStun
                    local busied = info.busy and info.busy.Parent and info.busy.Value == true and not info.startBusy
                    if hpDropped or stunned or busied then
                        return true
                    end
                end
            end
        end
        return false
    end

    -- Step CFrame pur sur Heartbeat (après physique, zéro LinearVelocity / BodyVelocity)
    track(RunService.Heartbeat:Connect(function(dt)
        if boostPendingEnd <= 0 and boostTimeLeft <= 0 then return end
        if not Config.Enabled or not isSanguineEquipped() then
            cancelBoost()
            return
        end

        local char = LocalPlayer and LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not char or not hrp or not hum or hum.Health <= 0 then
            cancelBoost()
            return
        end

        -- Stoppe instantanément si une cible proche est grab / touchée (même pendant l'attente)
        if hasGrabbedTarget(hrp.Position) then
            cancelBoost()
            return
        end

        if boostPendingEnd > 0 then
            local vel = hrp.AssemblyLinearVelocity
            local flatSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
            local hasDashMover = hrp:FindFirstChildWhichIsA("BodyVelocity") ~= nil
                or hrp:FindFirstChildWhichIsA("LinearVelocity") ~= nil
            if hasDashMover or flatSpeed >= 55 or os.clock() >= boostPendingEnd then
                boostPendingEnd = 0
                boostTimeLeft = math.max(0.05, Config.Duration or 0.36)
            else
                return
            end
        end

        if boostTimeLeft <= 0 then return end

        local stepDt = math.min(dt or 0.016, boostTimeLeft, 0.05)
        boostTimeLeft = boostTimeLeft - (dt or 0.016)
        if boostTimeLeft <= 0 then
            hitSnapshots = nil
        end

        local dir = hrp.CFrame.LookVector
        if dir.Magnitude < 0.01 then
            dir = hum.MoveDirection
        end
        if dir.Magnitude < 0.01 then
            return
        end
        dir = dir.Unit

        local stepDist = (Config.Speed or 260) * stepDt
        local delta = dir * stepDist

        local ignoreList = { char }
        local originFolder = workspace:FindFirstChild("_WorldOrigin")
        local enemiesFolder = workspace:FindFirstChild("Enemies")
        local charsFolder = workspace:FindFirstChild("Characters")
        if originFolder then ignoreList[#ignoreList + 1] = originFolder end
        if enemiesFolder then ignoreList[#ignoreList + 1] = enemiesFolder end
        if charsFolder then ignoreList[#ignoreList + 1] = charsFolder end

        local params = RaycastParams.new()
        if raycastExclude then
            params.FilterType = raycastExclude
        end
        params.FilterDescendantsInstances = ignoreList
        params.IgnoreWater = true
        pcall(function()
            params.RespectCanCollide = true
        end)

        local ok, hit = pcall(function()
            return workspace:Raycast(hrp.Position, delta + dir * 2, params)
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

    env.__SangZBoostCleanup = function()
        cancelBoost()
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
end

-- ---------------------------------------------------------------------------
-- MODULE 4 : SKY AURA — sky_aura.lua
-- ---------------------------------------------------------------------------

do
    --[[
        sky_aura.lua — Angel V4 Sky Aura + Unlock 400 FPS (Blox Fruits)
        Source : xxxxxxxxxxx_original.lua, lignes 3430..3693 + 3303..3312 + 6252..6260
        Standalone. Vortex d'ailes dorées Sky/Piea + highlight des cibles proches,
        et le déverrouillage du cap FPS qui vivait dans la même section du menu.

        API : getgenv().SkyAura:SetEnabled(bool)
              getgenv().SkyAura:SetFPSCap(bool)
    ]]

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
        Enabled      = true,
        SpeedMult    = 1.0,
        Highlight    = true,
        DamageRadius = 25,
        FPSCap       = true,
        FPSValue     = 400,
    }

    -- Unlock 400 FPS (source : applyFPSCap, ligne 3303)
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
            Name = "Unlock 400 FPS", Flag = "SkyAura400FPS", Default = true,
            Callback = function(v) module:SetFPSCap(v) end
        })
        section:AddToggle({
            Name = "Angel V4 Sky Aura", Flag = "SkyAuraToggle", Default = true,
            Callback = function(v) module:SetEnabled(v) end
        })
        section:AddToggle({
            Name = "Highlight Targets", Flag = "SkyAuraHighlight", Default = true,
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
    module:SetEnabled(true)

end

-- ---------------------------------------------------------------------------
-- MODULE 5 : STRETCHED SCREEN — stretched_screen.lua
-- ---------------------------------------------------------------------------

do
    --[[
        stretched_screen.lua — Stretched Screen (Blox Fruits)
        Source : xxxxxxxxxxx_original.lua, lignes 1508..2144
        Standalone. Étire la caméra sur l'axe Y (matrice de projection), applique
        un FOV custom, étire les armes équipées, la hotbar et compense les
        BillboardGui pour qu'ils ne se déforment pas.

        API : getgenv().Stretched:SetEnabled(bool)
              getgenv().Stretched:SetResolution(0.40..1.20)
              getgenv().Stretched:SetApplyFOV(bool)
              getgenv().Stretched:SetFOV(60..120)
    ]]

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
        ApplyFOV         = true,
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
            Name = "Custom FOV", Flag = "StretchedApplyFOV", Default = true,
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

-- ---------------------------------------------------------------------------
-- MODULE 6 : FAKE HEADLESS — fake_headless.lua
-- ---------------------------------------------------------------------------

do
    --[[
        fake_headless.lua — Fake Headless (Blox Fruits)
        Source : xxxxxxxxxxx_original.lua, lignes 800..801 + 838..880
        Standalone.
          V1 : tête + face invisibles.
          V2 : tête + face + tous les accessoires (Handle) invisibles.

        API : getgenv().FakeHeadless:SetEnabled(bool)
              getgenv().FakeHeadless:SetVersion("V1"|"V2")
    ]]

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

-- ---------------------------------------------------------------------------
-- MODULE 7 : FAKE KORBLOX — fake_korblox.lua
-- ---------------------------------------------------------------------------

do
    --[[
        fake_korblox.lua — Fake Korblox (Blox Fruits)
        Source : xxxxxxxxxxx_original.lua, lignes 800..837 + 872..880
        Standalone.
          V1 : jambe droite Korblox (UpperLeg + LowerLeg + Foot).
          V2 : les deux jambes.

        API : getgenv().FakeKorblox:SetEnabled(bool)
              getgenv().FakeKorblox:SetVersion("V1"|"V2")
    ]]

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

-- ---------------------------------------------------------------------------
-- MODULE 8 : DRACO CLEANER — draco_cleaner.lua
-- ---------------------------------------------------------------------------

do
    --[[
        draco_cleaner.lua — Draco Cleaner (Blox Fruits)
        Source : xxxxxxxxxxx_original.lua, lignes 2633..3023
        Standalone. Allège les orbes Dracorb, les auras, le burn caméra et le tint écran.

        API : getgenv().DracoCleaner:SetEnabled(bool)
    ]]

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
        RemoveScreenBurn = true,
        RemoveScreenTint = true,
        RemoveAuraBeams  = true,
        CleanRoarEffects = false,
        CleanStepEffects = false,
        MuteAuraSound    = true,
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
            Name = "Remove Aura Beams", Flag = "DracoBeams", Default = true,
            Callback = function(v) module:SetRemoveAuraBeams(v) end
        })
        section:AddToggle({
            Name = "Remove Screen Burn", Flag = "DracoBurn", Default = true,
            Callback = function(v) module:SetRemoveScreenBurn(v) end
        })
        section:AddToggle({
            Name = "Remove Screen Tint", Flag = "DracoTint", Default = true,
            Callback = function(v) module:SetRemoveScreenTint(v) end
        })
        section:AddToggle({
            Name = "Mute Aura Sound", Flag = "DracoSound", Default = true,
            Callback = function(v) module:SetMuteAuraSound(v) end
        })
    end

    getgenv().DracoCleaner = module
    module:SetEnabled(false)

end

-- ---------------------------------------------------------------------------
-- MODULE 9 : CONTROL ROOM — control_room.lua
-- ---------------------------------------------------------------------------

do
    --[[
        control_room.lua — Control Room Patch (Blox Fruits)
        Source : xxxxxxxxxxx_original.lua, lignes 2168..2631
        Standalone.
          V1 : neutralisation des effets de la salle (globe, beams, spikes, dust,
               windflares), coupure du tint écran, blocage des render steps et des
               animations de salle.
          V2 : ForceField — la salle est repeinte en Material.ForceField, textures
               retirées, particules et lumières supprimées.

        Dépend de l'executor pour V1 : hookfunction / hookmetamethod.
        API : getgenv().ControlRoom:SetEnabled(bool)
              getgenv().ControlRoom:SetVersion("V1"|"V2")
    ]]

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
        RemoveGlobe      = true,
        RemoveBeams      = true,
        RemoveSpikes     = true,
        RemoveDust       = true,
        RemoveWindFlares = true,
        RemoveScreenTint = true,
        BlockRenderSteps = true,
        StopRoomAnims    = true,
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

-- ---------------------------------------------------------------------------
-- MODULE 10 : DESYNC SANGUINE — desync_sanguine.lua
-- ---------------------------------------------------------------------------

do
    --[[
        desync_sanguine.lua — Desync Sanguine (Blox Fruits)
        Source : xxxxxxxxxxx_original.lua, lignes 5777..5958 + 5966
        Standalone. Portail natif sur le C de Sanguine, avec fallback BodyVelocity.

        API : getgenv().DesyncSanguine:SetEnabled(bool)
    ]]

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

-- ---------------------------------------------------------------------------
-- MODULE 11 : ESP — Mango.WTF esp.lua
-- ---------------------------------------------------------------------------

task.spawn(function()
    -- esp_gs.lua — Mango.WTF — v3.0 "silent"
    --
    -- Surface de détection : NetBeatClient.lua, fonction suspiciousESP (ligne 760),
    -- alimentée par watchChar (ligne 828). Ce qu'elle regarde, exactement :
    --
    --   * t_14 (ligne 716) = { Highlight, BillboardGui, BoxHandleAdornment,
    --     SphereHandleAdornment, CylinderHandleAdornment, ConeHandleAdornment,
    --     LineHandleAdornment, SelectionBox, SelectionSphere }
    --   * uniquement les descendants d'un Character d'un AUTRE joueur
    --     (`arg24:GetDescendants()` ligne 843, `arg24.DescendantAdded` ligne 894)
    --   * uniquement ceux dont onTop() est vrai : Highlight.AlwaysOnTop,
    --     BillboardGui.AlwaysOnTop, HandleAdornment.AlwaysOnTop, SelectionBox
    --   * sautés si l'instance porte le tag "OwnFX" (ligne 771 et 787)
    --   * LocalPlayer est explicitement exclu (ligne 839)
    --
    -- Donc : aucun scan de workspace, aucun scan de la caméra, aucun scan de
    -- PlayerGui, aucun scan des autres joueurs pour eux-mêmes. Tout ce fichier vit
    -- hors des Character :
    --   * les Highlights sont parentés à workspace.CurrentCamera, en Adornee sur le
    --     modèle — Adornee n'est pas une parenté, donc pas un descendant ;
    --   * le rendu 2D est un ScreenGui sous PlayerGui ;
    --   * chaque Highlight reçoit le tag "OwnFX" en ceinture et bretelles.
    --
    -- Rendu imite gamesense : contour 1 px + ombre, remplissage léger, coins en L,
    -- barre de vie verticale à gauche + chiffres, barre d'armure à droite + chiffres,
    -- pseudo avec niveau et tag de clan, arme · munitions · K/D · distance,
    -- drapeaux empilés (CREW/SAFE/FARM/SHLD/DOWN/VEH/LOW), squelette 17 segments,
    -- head dot cerclé, snap line, flèches hors-écran, marqueurs véhicules.
    --
    -- v3.0 "silent" — la surface ci-dessus est traitée, plus le reste :
    --   * plus rien de notre arbre dans workspace : les Highlights ne sont plus
    --     parentés à la caméra (donc plus dans workspace:GetDescendants), ils
    --     vivent dans le conteneur protégé de l'executeur et gardent un Adornee ;
    --   * plus aucun tag CollectionService : un tag "OwnFX" posé sur une instance
    --     qui n'est pas un FX du jeu est une signature à lui tout seul, et
    --     GetTagged("OwnFX") reste énumérable par un LocalScript du jeu ;
    --   * zéro print/warn : LogService.MessageOut est lisible par le jeu ;
    --   * noms d'instances tirés au hasard dans des pools plausibles, Archivable
    --     = false sur tout ce qu'on crée ;
    --   * DisplayOrder dans le haut de la plage mais jamais la valeur exacte
    --     2147483647, qui est la signature des ESP publics ;
    --   * watchdog : respawn, purge de PlayerGui, AC qui détruit les ScreenGui
    --     inconnus — tout est remis en place une seconde plus tard ;
    --   * panic (Suppr) : disconnect, destroy, plus une seule instance.
    --
    -- Tout est à true au démarrage. INSERT = menu, F8 = on/off, Suppr = panic.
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

    -- Conteneur cache et securise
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

    -- Noms d'instances : un ScreenGui nommé "gs_overlay" est un aveu. On tire dans
    -- des pools qui ressemblent à du contenu de jeu, différent à chaque exécution.
    local function pickName(pool)
        return pool[math.random(1, #pool)]
    end

    local NAMES = {
        gui = { "StatusFX", "HintLayer", "ChatBubbles", "NameTags", "DamageNumbers", "InteractPrompt" },
        menu = { "SettingsPanel", "DebugPanel", "ConfigUI", "OptionsMenu", "DevTools" },
        glow = { "Attachments", "Markers", "Indicators", "Guidance", "Waypoints", "TargetLocks" },
        hl = { "Outline", "Rim", "Silhouette", "Edge", "Aura", "Fresnel" },
    }

    --------------------------------------------------------------------------------
    -- 0. Config — tout allumé
    --------------------------------------------------------------------------------
    local isMobileDevice = (UIS.TouchEnabled and not UIS.KeyboardEnabled) or false

    local CFG = {
        enabled = false,
        refresh = isMobileDevice and 0.08 or 0.05,
        maxDist = 9000000,          -- studs, portee de test maximale
        minBox = 10,                -- hauteur mini de la boite, pour le test grande portee
        colourBy = "Crew",          -- "Crew" | "Team" | "Health" | "Distance"
        menuKey = Enum.KeyCode.Insert,
        toggleKey = Enum.KeyCode.F8,
        panicKey = Enum.KeyCode.Delete,
        studToMetre = 0.28,
        showSelf = false,
        showDummies = true,

        -- Optimisation mobile & ecran tactile
        mobile = {
            enabled = isMobileDevice,
            scale = isMobileDevice and 1.35 or 1.0,
            thickness = isMobileDevice and 2 or 1,
            limitTargets = isMobileDevice and 16 or 28,
            batterySaver = isMobileDevice,
        },

        box = { enabled = false, fill = true, corners = true, shadow = true, thickness = 1 },
        health = { enabled = false, numbers = true },
        armor = { enabled = false, numbers = true },
        name = { enabled = false, upper = true, display = false },
        info = { enabled = false, weapon = true, distance = true, ammo = true, level = true, clan = true, kd = true, icons = true, iconSize = 56, iconBg = false, iconBgAlpha = 0.28, labels = true },
        flags = { enabled = false, safe = true, farm = true, shield = true, downed = true, low = true, crew = true, vehicle = true },
        skeleton = { enabled = false },
        headDot = { enabled = false, ring = true },
        snap = { enabled = false, origin = "Bas" },
        offscreen = { enabled = false },
        glow = { enabled = false, depth = "AlwaysOnTop", fill = 0.70, outline = 0.15 },
        cars = { enabled = false, dist = 900, own = true },
        -- Loot au sol. Les objets sont des BasePart taggees par LootShared.TAG, avec
        -- deux attributs : T (type) et K (kind). Une fois ramasse, PickedBy est pose
        -- et l'objet disparait du sol : on le filtre.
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

    --------------------------------------------------------------------------------
    -- 1. Modules du jeu (optionnels, jamais bloquants)
    --------------------------------------------------------------------------------
    local crewSame, shieldActive
    do
        local ok, m = pcall(require, RS:FindFirstChild("CrewShared"))
        if ok and type(m) == "table" and type(m.Same) == "function" then crewSame = m.Same end

        local ok2, m2 = pcall(require, RS:FindFirstChild("SpawnShield"))
        if ok2 and type(m2) == "table" and type(m2.Active) == "function" then shieldActive = m2.Active end
    end

    -- Plafond d'armure réel du jeu : Config.Armor.Max (50 dans le dump). La barre
    -- de l'ESP divisait par 100, donc elle affichait toujours une demi-barre.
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

    --------------------------------------------------------------------------------
    -- 1b. Icones d'armes
    --------------------------------------------------------------------------------
    -- Le jeu expose deja ses propres vignettes : ReplicatedStorage.Weapons.ItemRender
    -- contient ICONS (nom -> rbxassetid) et ICON_SCALE (facteur de zoom). On les lit
    -- au runtime plutot que de les figer, donc une nouvelle arme ajoutee par les
    -- devs apparait toute seule. Le repli ci-dessous reprend les ids du dump, au cas
    -- ou le require echoue (jeu mis a jour, module deplace).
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

    -- M4A1 est dans RARITY mais pas dans ICONS : meme arme, meme vignette.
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
            -- Comparaison normalisee : le Tool peut s'appeler "M4 " ou "M4-Tier2".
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

    --------------------------------------------------------------------------------
    -- 1c. Loot au sol
    --------------------------------------------------------------------------------
    -- Le jeu expose LootShared dans ReplicatedStorage. Trois choses utiles :
    --   TAG       le tag CollectionService pose sur chaque objet au sol
    --   Color(K)  la couleur par type d'objet, celle que le jeu utilise
    --   CASH_BAGS la valeur en argent de chaque sac
    -- Si le require echoue (module deplace), on retombe sur une liste de tags
    -- candidates plutot que de tout desactiver.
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

    -- Repli : on ne connait pas le nom du tag, on teste les candidats plausibles.
    if not LOOT.tag then
        for _, guess in ipairs({ "Loot", "loot", "LootItem", "DroppedLoot" }) do
            if #CollectionService:GetTagged(guess) > 0 then
                LOOT.tag = guess
                break
            end
        end
    end

    -- Un objet au sol porte T (type) et K (kind). K est la cle de l'arme ou de
    -- l'objet : "M4", "Bandage", "CashBag1M". C'est la meme cle que ItemRender.ICONS.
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

    -- 1M, 500K, 5K : lisible en un coup d'oeil sur une etiquette de 12 px.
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

    --------------------------------------------------------------------------------
    -- 2. Couleurs
    --------------------------------------------------------------------------------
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

    --------------------------------------------------------------------------------
    -- 3. Pool de Highlights (chams) - conteneur protégé, Adornee seul
    --------------------------------------------------------------------------------
    local running = true
    local folder
    local glowSlots = {}

    -- Highlight n'a pas besoin d'être dans workspace : seul Adornee compte pour le
    -- rendu. Le parenter au conteneur protégé le sort de workspace:GetDescendants,
    -- de CurrentCamera:GetChildren et de toute énumération du jeu.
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

    --------------------------------------------------------------------------------
    -- 4. Overlay 2D
    --------------------------------------------------------------------------------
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

            -- Vignette d'arme : ImageLabel, pas dans la liste t_14 scannee par le AC
            -- (Highlight, BillboardGui, HandleAdornment, SelectionBox/Sphere). Rien
            -- a voir avec un personnage non plus, elle vit dans le ScreenGui.
            -- ZIndex 8 : au-dessus de tout le reste du slot, qui plafonne a 5.
            -- Le fond sombre derriere est la pour la lisibilite : les vignettes du
            -- jeu sont des illustrations claires, sur une map claire elles
            -- disparaissent. Un plateau neutre donne le meme contraste partout.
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

            -- 7 emplacements : CREW, SAFE, FARM, SHLD, DOWN, VEH, LOW. Un de moins
            -- et le dernier drapeau tombait quand les sept se declenchaient.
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

    -- Marqueurs véhicules : mêmes contraintes que le reste, aucun objet parenté à
    -- un personnage. Deux instances par voiture (point + étiquette), pool fixe.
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

    --------------------------------------------------------------------------------
    -- 5. Projection maison (FOV-aware)
    --------------------------------------------------------------------------------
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
        -- Certains rigs rangent les membres dans un dossier (armures, accessoires,
        -- rigs custom). Deux niveaux suffisent et restent bornes.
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

    --------------------------------------------------------------------------------
    -- 6. Collecte — 10 Hz
    --------------------------------------------------------------------------------
    local recs = {}
    local recCount = 0
    local boxList = {}
    local boxCount = 0
    local carList = {}
    local carCount = 0
    local lootList = {}
    local lootCount = 0
    local stats = { targets = 0, used = 0, ms = 0, cars = 0, loot = 0 }

    local function nextRec()
        recCount = recCount + 1
        local r = recs[recCount]
        if not r then
            r = {}
            recs[recCount] = r
        end
        return r
    end

    -- Le Tool porte l'identite de l'arme dans un attribut, pas dans son Name :
    -- WeaponClient.lua:1825 filtre sur child:GetAttribute("Weapon"). On lit donc
    -- Weapon, puis Melee, puis Item, et le Name seulement en dernier recours.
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
            -- Certains rigs rangent l'arme dans un modele GunFX (WeaponClient:2589).
            local fx = model:FindFirstChild("GunFX")
            if fx then tool = fx:FindFirstChildOfClass("Tool") end
        end
        if tool then return keyOfTool(tool), tool end
        return nil
    end

    local function consider(model, plr, origin, isSelf)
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
        rec.health = hum.Health
        rec.maxHealth = hum.MaxHealth
        rec.dist = d
        rec.isSelf = isSelf == true
        rec.isDummy = plr == nil
        rec.name = plr and plr.Name or model.Name
        rec.display = plr and plr.DisplayName or model.Name

        local wname, tool = weaponOf(model)
        rec.weapon = wname

        -- Munitions : l'attribut Ammo n'est écrit que sur l'arme du joueur local
        -- (WeaponClient.lua:906), donc nil pour les autres — l'affichage saute.
        rec.ammo = tool and tonumber(tool:GetAttribute("Ammo")) or nil
        rec.mag = tool and tonumber(tool:GetAttribute("MagSize")) or nil
        rec.reserve = tool and tonumber(tool:GetAttribute("Reserve")) or nil

        -- Attributs réellement posés sur le personnage (ArmorBreakClient.lua:95,
        -- PlayerGlowClient.lua:62, WeaponClient.lua:575).
        rec.armor = tonumber(model:GetAttribute("Armor")) or 0
        rec.farm = model:GetAttribute("InFarmZone") == true
        rec.pvpSafe = model:GetAttribute("PvPSafe") == true
        rec.sitting = hum.Sit == true

        -- Attributs posés sur le Player (ClanClient.lua:1253, PlayerProfileClient).
        rec.level = plr and tonumber(plr:GetAttribute("Level")) or nil
        rec.bounty = nil
        rec.race = nil
        if plr then
            -- Blox Fruits : Player.Data.Level / Player.Data.Race, et la bounty
            -- vit dans leaderstats["Bounty/Honor"].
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

    -- Le loot change en permanence (ramasse, drop, respawn). Rebalayer a chaque
    -- tick couterait cher : on rafraichit la liste toutes les 2 s et on ne garde
    -- que des BasePart. En mode tag c'est GetTagged (gratuit) ; en mode repli on
    -- descend deux niveaux sous workspace, borne a 400 instances.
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

        if CFG.showDummies then
            local dummies = workspace:FindFirstChild("Dummies")
            if not dummies then
                local tz = workspace:FindFirstChild("TestZone")
                if tz then dummies = tz:FindFirstChild("Dummies") end
            end
            -- Blox Fruits : les PNJ hostiles vivent dans workspace.Enemies.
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

        -- glow : un Highlight par cible retenue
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

        -- copie de rendu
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

        -- véhicules taggés "Vehicle" (CollectionService), position via GetPivot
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

        -- loot au sol : T = type, K = kind. Le jeu considere T ~= "I" comme une arme
        -- (LootClient:573 construit le modele depuis WeaponVisuals), le reste comme
        -- un objet. On trie par distance et on ne garde que LOOT_POOL entrees.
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

            -- insertion triee, bornee a LOOT_POOL : pas d'allocation, pas de
            -- table.sort sur un tableau qui contient des trous.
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

    --------------------------------------------------------------------------------
    -- 7. Rendu — 60 Hz
    --------------------------------------------------------------------------------
    local function hideSlot(s)
        -- La vignette est coupee avant le garde-fou : si un slot a ete dessine puis
        -- marque comme non-affiche, elle ne doit jamais rester accrochee a l'ecran.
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
        local footPos = e.root.Position - Vector3.new(0, e.humanoid.HipHeight + e.root.Size.Y * 0.5, 0)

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
        -- A 9 000 000 de studs un personnage projette moins d'un pixel : la boite
        -- serait invisible et on croirait le rendu casse. On impose un plancher
        -- pour que la cible reste marquee meme de tres loin.
        if boxH < CFG.minBox then boxH = CFG.minBox end

        local w = boxH * 0.42
        local x = top.X - w * 0.5
        local y = top.Y
        local colour = e.colour

        s.shown = true
        s.model = e.model

        -- remplissage
        if CFG.box.enabled and CFG.box.fill then
            s.fill.Visible = true
            s.fill.BackgroundColor3 = colour
            s.fill.BackgroundTransparency = 0.82
            setPos(s.fill, x, y, w, boxH)
        else
            s.fill.Visible = false
        end

        -- ombre
        if CFG.box.enabled and CFG.box.shadow then
            s.shadow.Visible = true
            s.shadowStroke.Color = COL.shadow
            setPos(s.shadow, x - 1, y - 1, w + 2, boxH + 2)
        else
            s.shadow.Visible = false
        end

        -- contour
        if CFG.box.enabled then
            s.box.Visible = true
            s.boxStroke.Thickness = CFG.box.thickness
            s.boxStroke.Color = colour
            s.boxStroke.Transparency = 0
            setPos(s.box, x, y, w, boxH)
        else
            s.box.Visible = false
        end

        -- coins en L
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

        -- vie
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
                -- "PV" en gris devant le chiffre : sans prefixe, un 100 pose a
                -- gauche de la boite ne dit rien a personne.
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

        -- armure : attribut Armor sur le Character (ArmorBreakClient.lua:95),
        -- plafond réel Config.Armor.Max — 50, pas 100.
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

        -- pseudo : niveau + tag de clan en préfixe (attributs sur le Player)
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

        -- arme, munitions, K/D, distance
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

        -- vignette d'arme : au-dessus de la boite, centree sur la ligne de pseudo,
        -- taille fixe en pixels pour qu'elle ne grossisse pas quand la cible colle.
        -- Recalculee a chaque frame depuis x/y, donc elle suit forcement la cible ;
        -- et cachee hors ecran par le meme chemin que le reste.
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

        -- drapeaux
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

        -- head dot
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

        -- snap line : point d'ancrage ecran -> bord de la boite faisant face.
        -- CFG.snap.origin choisit l'ancrage : Bas (defaut), Milieu, Haut.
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

        -- squelette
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

    -- Le loot n'a pas de boite de personnage : un carre fixe de 14 px autour du
    -- point projete, la vignette de l'objet a gauche, le nom et la distance a
    -- droite. shortMoney donne la valeur reelle d'un sac, pas son nom interne.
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

    -- Une frame qui throw tuerait le rendu sans rien dire. On garde la frame
    -- suivante vivante, compteur seulement : warn() se lit dans MessageOut.
    RunService.RenderStepped:Connect(function()
        local ok = pcall(render)
        if not ok then stats.renderErrors = (stats.renderErrors or 0) + 1 end
    end)

    --------------------------------------------------------------------------------
    -- 8. Entrees (F8 on/off, Delete panic - aucun menu F10)
    --------------------------------------------------------------------------------
    local inputConn = UIS.InputBegan:Connect(function(input, processed)
        if processed then return end
        if input.KeyCode == CFG.toggleKey then
            CFG.enabled = not CFG.enabled
        elseif input.KeyCode == CFG.panicKey then
            if GENV.ESPX and GENV.ESPX.destroy then GENV.ESPX.destroy() end
        end
    end)

    --------------------------------------------------------------------------------
    -- 9. Boucle
    --------------------------------------------------------------------------------
    task.spawn(function()
        while running do
            local t0 = os.clock()
            local ok = pcall(tick)
            stats.ms = (os.clock() - t0) * 1000
            if not ok then stats.tickErrors = (stats.tickErrors or 0) + 1 end
                    task.wait(CFG.refresh)
        end
    end)

    --------------------------------------------------------------------------------
    -- 11. API
    --------------------------------------------------------------------------------
    GENV.ESPX = {
        cfg = CFG,
        col = COL,
        flagCol = FLAG_COL,
        -- Les drapeaux gardent une copie de la couleur au démarrage : sans ce
        -- remappage, changer COL.team laissait CREW en bleu d'origine.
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
        -- Auto-audit : où vit réellement l'arbre. Toute valeur fausse veut dire que
        -- le rendu est détectable par un scan de workspace ou de PlayerGui.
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

    -- Rien n'est écrit dans la console : MessageOut est une source d'évidence.
end)

-- ---------------------------------------------------------------------------
-- MODULE 12 : UI (exemple.lua / Library)
-- ---------------------------------------------------------------------------

-- ==============================================================================
-- FENÊTRE PRINCIPALE — desync.cc
-- ==============================================================================
-- Icônes : noms Lucide, rendues par la bibliothèque.
local ICON_COMBAT   = 'crosshair'
local ICON_ESP      = 'eye'
local ICON_VISUAL   = 'sparkles'
local ICON_MACRO    = 'keyboard'
local ICON_MOVEMENT = 'move'
local ICON_SETTINGS = 'settings'

local Window = Library:CreateWindow({
    Title = 'desync.cc',
    Footer = 'desync.cc  ·  private',
    Icon = Library.Logo,
    IconSize = UDim2.fromOffset(40, 40),
    Size = UDim2.fromOffset(720, 600),
    Center = true,
    AutoShow = true,
    Resizable = true,
    CornerRadius = 12,
    NotifySide = 'Right',
    ShowCustomCursor = true,
    TabIconOnly = true,
})

-- Titre : blanc -> onyx, dans la barre du haut de la fenêtre.
do
    local TopBar = Window.MainFrame:FindFirstChild('TopBar')
    local TitleHolder = TopBar and TopBar:FindFirstChild('TitleHolder')
    local Title = TitleHolder and TitleHolder:FindFirstChild('WindowTitle')

    if Title then
        Title.Text = 'desync.cc'
        Title.TextSize = 30
        Title.FontFace = Font.fromEnum(Enum.Font.GothamBlack)

        Library:MakeGradientText(Title, {
            ColorSequenceKeypoint.new(0.00, Color3.fromHex('#ffffff')),
            ColorSequenceKeypoint.new(0.18, Color3.fromHex('#f2f2f6')),
            ColorSequenceKeypoint.new(0.46, Color3.fromHex('#b9b9c4')),
            ColorSequenceKeypoint.new(0.76, Color3.fromHex('#4a4a58')),
            ColorSequenceKeypoint.new(1.00, Color3.fromHex('#17171f')),
        }, { Rotation = 90, Stroke = 0 })

        Window:RefreshTitleSize()
    end
end

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)

SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ 'MenuKeybind' })

ThemeManager:SetFolder('desync')
SaveManager:SetFolder('desync/configs')

-- ==============================================================================
-- WATERMARK
-- ==============================================================================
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

-- ==============================================================================
-- ACCÈS AUX MODULES (getgenv)
-- ==============================================================================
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

-- ==============================================================================
-- ONGLET COMBAT — Silent Aim
-- ==============================================================================
local TabCombat = Window:AddTab('Combat', ICON_COMBAT)
print('[desync] tab: Combat')

local CombatTabs = TabCombat:AddLeftTabbox('Silent Aim')

------------------------------------------------------------------
-- Sub-tab Aim
------------------------------------------------------------------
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

------------------------------------------------------------------
-- Sub-tab Targets
------------------------------------------------------------------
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

------------------------------------------------------------------
-- Panneau Visuals (cote droit du Combat, hors tabbox)
------------------------------------------------------------------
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

-- ==============================================================================
-- ONGLET ESP — Mango.WTF (esp.lua, module verbatim)
-- ==============================================================================
local TabESP = Window:AddTab('ESP', ICON_ESP)
print('[desync] tab: ESP')

-- esp.lua est charge dans un thread : ses cinq WaitForChild bloquants gèleraient
-- le chargement du menu hors du jeu cible. L'UI tient donc un miroir de CFG et
-- le pousse dans ESPX.cfg dès que le module se publie.
local espMirror = {
    enabled = false,
    maxDist = 900,
    colourBy = 'Crew',
    showSelf = false,
    showDummies = true,
    refresh = 0.05,
    mobile = { enabled = false },
    box = { enabled = false, fill = true, corners = true, shadow = true, thickness = 1 },
    health = { enabled = false, numbers = true },
    armor = { enabled = false, numbers = true },
    name = { enabled = false, level = true, clan = true },
    info = { enabled = false, weapon = true, icons = true, distance = true, ammo = true, level = true, clan = true },
    flags = { enabled = false, crew = true, safe = true, farm = true, shield = true, downed = true, low = true, vehicle = true },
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
    local node = espWalk(espMirror, path, true)
    if type(node) ~= 'table' then return end
    local leaf = tostring(path):match('([^%.]+)$')
    node[leaf] = value

    local live = espResolve()
    local target = live and live.cfg and espWalk(live.cfg, path, true)
    if type(target) == 'table' then
        target[leaf] = value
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

-- ---------------------------------------------------------------- gauche
local EspMain = TabESP:AddLeftGroupbox('ESP')

EspMain:AddToggle('ESP_Enabled', {
    Text = 'Enable ESP',
    Default = espGet('enabled'),
    Callback = function(Value) espSet('enabled', Value) end,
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

-- ---------------------------------------------------------------- droite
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
    Default = espGet('info.race') ~= false,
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

-- ==============================================================================
-- ONGLET VISUAL
-- ==============================================================================
local TabVisual = Window:AddTab('Visual', ICON_VISUAL)
print('[desync] tab: Visual')

local SkyAura = api('SkyAura')
local Stretched = api('Stretched')
local FakeHeadless = api('FakeHeadless')
local FakeKorblox = api('FakeKorblox')
local DracoCleaner = api('DracoCleaner')
local ControlRoom = api('ControlRoom')

local skyCfg = SkyAura and SkyAura:GetConfig() or {}
local dracoCfg = DracoCleaner and DracoCleaner:GetConfig() or {}
local roomCfg = ControlRoom and ControlRoom:GetConfig() or {}

-- Stretched n'expose pas de GetConfig : on relit les accesseurs publics.
local stretchedCfg = {
    Enabled    = Stretched and Stretched:GetEnabled() or false,
    Resolution = Stretched and Stretched:GetResolution() or 0.75,
    ApplyFOV   = true,
    CustomFOV  = 80,
}

-- ---------------------------------------------------------------- gauche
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
    Default = skyCfg.Highlight ~= false,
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
    Default = skyCfg.FPSCap ~= false,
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
    Default = stretchedCfg.ApplyFOV ~= false,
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

-- ---------------------------------------------------------------- droite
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
    Default = dracoCfg.RemoveAuraBeams ~= false,
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetRemoveAuraBeams(Value) end
    end,
})

DracoBox:AddToggle('DracoBurn', {
    Text = 'Remove screen burn',
    Default = dracoCfg.RemoveScreenBurn ~= false,
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetRemoveScreenBurn(Value) end
    end,
})

DracoBox:AddToggle('DracoTint', {
    Text = 'Remove screen tint',
    Default = dracoCfg.RemoveScreenTint ~= false,
    Callback = function(Value)
        if DracoCleaner then DracoCleaner:SetRemoveScreenTint(Value) end
    end,
})

DracoBox:AddToggle('DracoSound', {
    Text = 'Mute aura sound',
    Default = dracoCfg.MuteAuraSound ~= false,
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
    Default = roomCfg.RemoveGlobe ~= false,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveGlobe(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomSpikes', {
    Text = 'Remove spikes',
    Default = roomCfg.RemoveSpikes ~= false,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveSpikes(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomDust', {
    Text = 'Remove dust',
    Default = roomCfg.RemoveDust ~= false,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveDust(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomWind', {
    Text = 'Remove wind flares',
    Default = roomCfg.RemoveWindFlares ~= false,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveWindFlares(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomTint', {
    Text = 'Remove screen tint',
    Default = roomCfg.RemoveScreenTint ~= false,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetRemoveScreenTint(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomSteps', {
    Text = 'Block render steps',
    Default = roomCfg.BlockRenderSteps ~= false,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetBlockRenderSteps(Value) end
    end,
})

RoomBox:AddToggle('ControlRoomAnims', {
    Text = 'Stop room animations',
    Default = roomCfg.StopRoomAnims ~= false,
    Callback = function(Value)
        if ControlRoom then ControlRoom:SetStopRoomAnims(Value) end
    end,
})

-- ==============================================================================
-- ONGLET MACRO
-- ==============================================================================
local TabMacro = Window:AddTab('Macro', ICON_MACRO)
print('[desync] tab: Macro')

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

-- ==============================================================================
-- ONGLET MOVEMENT
-- ==============================================================================
local TabMovement = Window:AddTab('Movement', ICON_MOVEMENT)
print('[desync] tab: Movement')

local SangZ = api('SangZBoost')

local ZBox = TabMovement:AddLeftGroupbox('Sanguine Art Z')

ZBox:AddToggle('SangZ_Enabled', {
    Text = 'Enable Z boost',
    Default = SangZ and SangZ.Enabled == true or false,
    Callback = function(Value)
        SangZ.Enabled = Value
    end,
})

ZBox:AddSlider('SangZ_Delay', {
    Text = 'Delay before boost',
    Min = 0,
    Max = 10,
    Default = SangZ and SangZ.Delay or 0.18,
    Rounding = 2,
    Suffix = ' s',
    Callback = function(Value)
        if SangZ then SangZ.Delay = Value end
    end,
})

ZBox:AddSlider('SangZ_Duration', {
    Text = 'Boost duration',
    Min = 0.05,
    Max = 10,
    Default = SangZ and SangZ.Duration or 0.36,
    Rounding = 2,
    Suffix = ' s',
    Callback = function(Value)
        if SangZ then SangZ.Duration = Value end
    end,
})

local TuneBox = TabMovement:AddRightGroupbox('Tuning')

TuneBox:AddSlider('SangZ_Speed', {
    Text = 'Boost speed',
    Min = 10,
    Max = 5000,
    Default = SangZ and SangZ.Speed or 260,
    Rounding = 0,
    Suffix = ' sps',
    Callback = function(Value)
        if SangZ then SangZ.Speed = Value end
    end,
})

TuneBox:AddSlider('SangZ_Cooldown', {
    Text = 'Cooldown',
    Min = 0,
    Max = 30,
    Default = SangZ and SangZ.Cooldown or 0.35,
    Rounding = 2,
    Suffix = ' s',
    Callback = function(Value)
        if SangZ then SangZ.Cooldown = Value end
    end,
})

TuneBox:AddToggle('SangZ_StopOnHit', {
    Text = 'Stop on hit',
    Default = SangZ and SangZ.StopOnHit or false,
    Callback = function(Value)
        if SangZ then SangZ.StopOnHit = Value end
    end,
})

-- ==============================================================================
-- ONGLET SETTINGS
-- ==============================================================================
local TabSettings = Window:AddTab('UI Settings', ICON_SETTINGS)
print('[desync] tab: UI Settings')
local SettingsMenu = TabSettings:AddLeftGroupbox('Menu')

SettingsMenu:AddKeyPicker('MenuKeybind', {
    Default = 'RightControl',
    NoUI = true,
    Text = 'Menu keybind',
})

SettingsMenu:AddButton('Unload', function()
    Library:Unload()
end)

Library.ToggleKeybind = Options.MenuKeybind

SaveManager:BuildConfigSection(TabSettings)
ThemeManager:ApplyToTab(TabSettings)

-- ==============================================================================
-- CHARGEMENT
-- ==============================================================================
Library:Notify('desync.cc loaded', 5)
