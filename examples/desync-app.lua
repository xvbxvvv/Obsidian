local repo = 'https://raw.githubusercontent.com/xvbxvvv/Obsidian/main/'

-- Re-exec guard. Obsidian paints a fresh ScreenGui per run, so the previous
-- window kept its own Desync box next to the new one (portal build + F build =
-- two toggles). Tear the last run down before this one builds anything. The
-- legacy autoload exposes its menu teardown as __DESYNC_MENU_UNLOAD; this app
-- publishes its own as __DESYNC_APP_UNLOAD further down.
do
    local env = (type(getgenv) == 'function' and getgenv()) or _G
    local teardowns = { '__DESYNC_APP_UNLOAD', '__DESYNC_MENU_UNLOAD' }
    for _, key in ipairs(teardowns) do
        local fn = env[key]
        if type(fn) == 'function' then
            pcall(fn)
        end
    end

    -- A run from before this guard existed left its window parented with no
    -- teardown handle. Sweep the library's ScreenGui name off every host.
    local hosts = {}
    if type(gethui) == 'function' then
        local ok, hui = pcall(gethui)
        if ok and typeof(hui) == 'Instance' then table.insert(hosts, hui) end
    end
    pcall(function() table.insert(hosts, game:GetService('CoreGui')) end)
    pcall(function() table.insert(hosts, game:GetService('Players').LocalPlayer:FindFirstChildOfClass('PlayerGui')) end)
    for _, host in ipairs(hosts) do
        if typeof(host) == 'Instance' then
            for _, inst in ipairs(host:GetChildren()) do
                if inst:IsA('ScreenGui') and inst.Name == 'Obsidian' then
                    pcall(inst.Destroy, inst)
                end
            end
        end
    end
end

-- Fetch + compile each remote chunk with a readable failure. A 404/429 body
-- ("404: Not Found") is not Lua, so loadstring returns nil and calling the
-- result used to die with a bare "attempt to call a nil value" on line 1.
local function fetchModule(name)
    local url = repo .. name
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if not ok or type(body) ~= 'string' or body == '' then
        error(('[desync] %s: fetch failed (%s)'):format(name, tostring(body)), 0)
    end
    local fn, compileErr = loadstring(body)
    if type(fn) ~= 'function' then
        error(('[desync] %s: compile failed (%s) — body starts: %q')
            :format(name, tostring(compileErr), body:sub(1, 80)), 0)
    end
    local value = fn()
    if value == nil then
        error(('[desync] %s: chunk returned nil'):format(name), 0)
    end
    return value
end

local Library = fetchModule('Library.lua')
local ThemeManager = fetchModule('addons/ThemeManager.lua')
local SaveManager = fetchModule('addons/SaveManager.lua')

-- ProggyClean look via the built-in monospace face: Font.new() only accepts
-- a font family, never a raw .ttf asset, so the embedded payload is gone.

local PROGGY_FACE = (Font and type(Font.fromEnum) == 'function'
    and Font.fromEnum(Enum.Font.Code)) or Enum.Font.Code


local Options = Library.Options
Toggles = Library.Toggles

Library.ForceCheckbox = true
Library.ShowToggleFrameInKeybinds = false

-- Groupboxes and tabboxes can be dragged out of the layout by their header
-- (hold 0.15 s, then drag). That leaves holes in the tab and floats over the
-- game, so pop-out is switched off for every box the app creates.
do
    local MakeBoxPopOut = Library.MakeBoxPopOut
    if type(MakeBoxPopOut) == 'function' then
        Library.MakeBoxPopOut = function(self, box, options)
            options = options or {}
            options.Enabled = false
            return MakeBoxPopOut(self, box, options)
        end
    end
end

_G.FOVThemeColor = Color3.fromRGB(255, 255, 255)

local Players            = game:GetService("Players")
local UserInputService   = game:GetService("UserInputService")
local RunService         = game:GetService("RunService")
local CollectionService  = game:GetService("CollectionService")
CoreGui = game:GetService("CoreGui")
local workspace          = game:GetService("Workspace")

local LocalPlayer        = Players.LocalPlayer
PlayerGui = LocalPlayer:FindFirstChildWhichIsA("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 30)

local camera             = workspace.CurrentCamera

-- Executor surface varies (Delta, Velocity, ...). clonefunction is optional:
-- without it we keep the plain function reference, which is enough because
-- only __namecall / __index are hooked.
local clone = (type(clonefunction) == 'function') and clonefunction
    or function(fn) return fn end

local WorldToViewportPoint = clone(camera.WorldToViewportPoint)

local FindFirstChild          = clone(game.FindFirstChild)
local FindFirstChildOfClass   = clone(game.FindFirstChildOfClass)
local GetAttribute            = clone(game.GetAttribute)
local GetPlayerFromCharacter  = clone(Players.GetPlayerFromCharacter)
local getnamecallmethod       = clone(getnamecallmethod)

local checkcaller = (type(checkcaller) == 'function') and clone(checkcaller)
    or function() return false end

-- Soru (the game's flash-step LocalScript) keeps its own aim in the embedded
-- Soru block at the bottom of this file. Every rewrite this app does has to
-- skip when Soru is the caller, otherwise both would fight over Mouse.Hit
-- and the remote payload.
local getcallingscript = (type(getcallingscript) == 'function') and getcallingscript or nil
local function isSoruScript()
    if not getcallingscript then return false end
    local ok, caller = pcall(getcallingscript)
    return ok and caller ~= nil and caller.Name == 'Soru'
end

-- The flash-step is a LocalScript inside the character model
-- (Workspace.Characters.<name>.Soru). Resolving the instance beats a name
-- match on executors where getcallingscript returns a wrapper, and the source
-- id fallback covers the ones where it returns nil for game scripts.
local soruScriptRef = nil
local function resolveSoruScript()
    if soruScriptRef and soruScriptRef.Parent then return soruScriptRef end
    soruScriptRef = nil
    local character = LocalPlayer.Character
    local probe = character and FindFirstChild(character, "Soru")
    if not probe then
        local holders = FindFirstChild(workspace, "Characters")
        local holder = holders and FindFirstChild(holders, LocalPlayer.Name)
        probe = holder and FindFirstChild(holder, "Soru")
    end
    if probe and probe:IsA("LocalScript") then
        soruScriptRef = probe
        return probe
    end
    return nil
end

local function isSoruCaller()
    local ref = resolveSoruScript()
    if getcallingscript then
        local ok, caller = pcall(getcallingscript)
        if ok and caller then
            if ref then return caller == ref end
            return caller.Name == 'Soru'
        end
    end
    -- Level 1 is debug.info's caller, so the reading frame sits at 3.
    if debug and type(debug.info) == 'function' then
        local refName = ref and select(2, pcall(function() return ref:GetFullName() end)) or nil
        for level = 3, 5 do
            local ok, src = pcall(debug.info, level, 's')
            if ok and type(src) == 'string' then
                if src:find('%.Soru$') then return true end
                if refName and src:find(refName, 1, true) then return true end
            end
        end
    end
    return false
end

-- The hook must never throw: an error raised inside `__index` lands in the
-- caller (the game's own Mouse/Soru code) and looks exactly like a dead skill.
local function isSoruCallerSafe()
    local ok, value = pcall(isSoruCaller)
    return ok and value == true
end

-- Filled in by the embedded Soru block at the bottom of this file. The app
-- keeps exactly one __index hook on `game`; a second hook on the same
-- metamethod is what turns every property read into a recursion on executors
-- that hand back the new trap as the "original" one.
local SoruAim = nil

CAN_HOOK = type(hookmetamethod) == 'function'
    and type(newcclosure) == 'function'
    and type(checkcaller) == 'function'

local Config = (type(getgenv) == 'function' and getgenv()) or _G

Config.FOVRadius          = Config.FOVRadius or 130
Config.MaxDistance        = Config.MaxDistance or 2000
-- Defaults, not overrides. A bare `= false` here turned the aim and both
-- overlays off on every re-exec even when the saved config had them on.
Config.SilentAimEnabled   = Config.SilentAimEnabled == true
-- Owned by the embedded Soru block; the menu toggle below only flips this flag.
Config.SoruSilentEnabled  = Config.SoruSilentEnabled ~= false
-- Arrival gap for the Soru dash. 0 keeps the old predicted point; >0 stops
-- that many studs short of (or past) the locked target.
Config.SoruGapDistance    = Config.SoruGapDistance or 0
Config.SoruGapSide        = Config.SoruGapSide or "Devant"
Config.SoruGapOnlyAngel   = Config.SoruGapOnlyAngel ~= false
-- Soru target profile. The dash aims with its own selector instead of reusing
-- the gun's values: a flash-step wants a different radius and priority than a
-- projectile. Unset keys fall back to the general aim values above.
Config.SoruTargetMode    = Config.SoruTargetMode or "Both"
Config.SoruPriority      = Config.SoruPriority or "Nearest"
Config.SoruAimMode       = Config.SoruAimMode or "FOV"
Config.SoruFOVRadius     = Config.SoruFOVRadius or 130
Config.SoruMaxDistance   = Config.SoruMaxDistance or 2000
Config.SoruLockedPart    = Config.SoruLockedPart or "HumanoidRootPart"
Config.SoruUsePrediction = Config.SoruUsePrediction ~= false
Config.TargetPriority     = Config.TargetPriority or "Nearest"
Config.LockedPlayer       = Config.LockedPlayer
Config.PlayerBlacklist    = Config.PlayerBlacklist or {}
Config.ShowFOV            = Config.ShowFOV == true
Config.ShowTracer         = Config.ShowTracer == true
Config.CurrentTarget      = nil
Config.FOVPositionMode    = Config.FOVPositionMode or "Middle"
Config.LockedPartName     = Config.LockedPartName or "HumanoidRootPart"
-- Preserve what the menu/config wrote. This line used to be a bare `= false`,
-- so every re-exec wiped the prediction toggle back off and the lead point
-- never moved: silent aim read as "hits nothing on a running target".
Config.PredictionEnabled  = Config.PredictionEnabled ~= false
Config.PredictionFactor   = Config.PredictionFactor or 0.115
-- 'Off' is a real mode now: prediction enabled with no lead still costs a
-- velocity read, and the dropdown needs a way to express "enable, no lead".
Config.PredictionMode     = Config.PredictionMode or 'Current'

-- Ground slam aim: when a ground-slam tool (Shark Anchor) is equipped the aim
-- point drops to the floor under the target, unless the target is already
-- falling — then SlamFollow's fall prediction owns it. Fully automatic: no
-- menu controls, the weapon gate decides.
Config.SlamGroundEnabled  = true
Config.SlamGroundOffset   = Config.SlamGroundOffset or 2.5
Config.SlamGroundTools    = Config.SlamGroundTools or {
    ['Shark Anchor'] = true,
}

-- SlamFollow was ON by default in the build where Shark Anchor X landed every
-- time (4bfe1dee). A later pass hardcoded it to false, which left the X aiming
-- at the torso instead of the fall path. Force it back on at load.
Config.SlamFollow         = true
Config.SlamVelThreshold   = Config.SlamVelThreshold or -8
Config.SlamLeadMax        = Config.SlamLeadMax or 0.30
Config.GroundSnap         = Config.GroundSnap or 2.5
Config.TargetMode         = Config.TargetMode or "Both"

-- Older builds wrote the dropdown's display label into the flag; map it back so
-- a stale saved config cannot silently kill target collection.
local function normalizeTargetMode(mode)
    if mode == 'Players + NPC' then return 'Both' end
    if mode == 'Players only' then return 'Players Only' end
    if mode == 'NPC / enemies only' then return 'Enemies Only' end
    if mode == 'Players Only' or mode == 'Enemies Only' or mode == 'Both' then return mode end
    return 'Both'
end
Config.TargetMode = normalizeTargetMode(Config.TargetMode)
Config.SilentAimMode      = Config.SilentAimMode or "FOV"
-- Shape only changes the FOV outline, not the scan: the selection test stays a
-- radial distance so a square outline would otherwise claim area it cannot
-- reach. The corner toggle keeps the drawn shape honest with the radius.
Config.FOVShape           = Config.FOVShape or 'Circle'
-- Floor on engagement range: keeps aim from snapping to a player standing on
-- top of the local character (barber shops, spawn platforms, portal crowds).
Config.MinDistance        = Config.MinDistance or 0
-- Target stickiness in seconds: holds the current lock before allowing a
-- closer candidate to steal it. 0 switches on every scan.
Config.TargetSticky       = Config.TargetSticky or 0
Config.TracerOrigin       = Config.TracerOrigin or "Center"
Config.TracerThickness    = Config.TracerThickness or 1.5
Config.TracerTransparency = Config.TracerTransparency or 1
Config.BlacklistPortalTap = (Config.BlacklistPortalTap ~= false) and true
-- Grab release correction: on unless a saved config says otherwise. It only
-- fires on the three tools in GRAB_RELEASE_TOOLS, only while silent aim is
-- enabled, and only for the short release window, so a grab's throw keeps the
-- game's own direction.
Config.ReleaseOnGrab      = (Config.ReleaseOnGrab ~= false)

lastM1At = 0
local m1DownAt             = 0
equippedWeaponType = nil
local m1Held               = false
M1_RELEASE_WINDOW = 0.65
aimBlocked = false
local aimBlockReason       = nil
SKILL_RELEASE_WINDOW = 0.85
local targetCandidate      = nil
-- Sticky lock state: the part held across scans and the clock deadline for the
-- hold. Both are cleared wherever targetCandidate is cleared so a respawn or an
-- aim-off cannot resurrect a stale part handle.
local stickyPart           = nil
local stickyUntil          = 0
local lastScanAt           = 0
local lastMyPos            = nil
local SCAN_INTERVAL        = 0.05

screenGui = Instance.new("ScreenGui")
screenGui.Name = "MobileAimbotGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.Parent = (type(gethui) == "function" and gethui()) or CoreGui or PlayerGui

-- Every ScreenGui the app creates registers here. `/e hide` disables the whole
-- set (menu, aim overlay, ESP, preview, mobile button) and `/e show` restores
-- each gui to the state it had before the hide.
Config.UI = { guis = {}, saved = {}, hidden = false }
Config.UI.register = function(gui)
    if gui and typeof(gui) == "Instance" and gui:IsA("ScreenGui") then
        local ui = Config.UI
        -- A gui built while the ui is hidden starts hidden too, otherwise the
        -- ESP preview or a late toast pops up alone in the middle of /e hide.
        if ui.hidden then
            ui.saved[gui] = gui.Enabled
            gui.Enabled = false
        end
        ui.guis[gui] = true
    end
end
Config.UI.register(screenGui)

local fovFrame = Instance.new("Frame")
fovFrame.Name = "FOVCircle"
fovFrame.AnchorPoint = Vector2.new(0.5, 0.5)
fovFrame.BackgroundTransparency = 1
fovFrame.Visible = false
fovFrame.Parent = screenGui

fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(1, 0)
fovCorner.Parent = fovFrame

fovStroke = Instance.new("UIStroke")
fovStroke.Thickness = 2
fovStroke.Color = _G.FOVThemeColor or Color3.fromRGB(88, 101, 242)
fovStroke.Transparency = 0.2
fovStroke.Parent = fovFrame

centerDot = Instance.new("Frame")
centerDot.Name = "CenterDot"
centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
centerDot.Position = UDim2.new(0.5, 0, 0.5, 0)
centerDot.BackgroundColor3 = _G.FOVThemeColor or Color3.fromRGB(88, 101, 242)
centerDot.BackgroundTransparency = 0.1
centerDot.Parent = fovFrame

dotCorner = Instance.new("UICorner")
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

pointerPosition = (camera and Vector2.new(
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
        -- `clonefunction` is optional on Delta/Velocity; the raw reference was
        -- used here while line 75 already had the safe fallback, so a camera
        -- swap on an executor without it threw out of this connection.
        WorldToViewportPoint = clone(camera.WorldToViewportPoint)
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

internalRaycast = false
groundCache = {}
groundPruneAt = 0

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

local function isSlamGroundWeapon()
    if not Config.SlamGroundEnabled then
        return false
    end
    local character = LocalPlayer and LocalPlayer.Character
    local tool = character and FindFirstChildOfClass(character, "Tool")
    local name = tool and tostring(tool.Name)
    if not name then
        return false
    end
    for pattern in pairs(Config.SlamGroundTools or {}) do
        if name:find(pattern, 1, true) then
            return true
        end
    end
    return false
end

local function groundAimPosition(target)
    local pos = target.Position
    local model = target.Parent
    if not model then
        return pos
    end
    refreshGroundSample(model, target)
    local floorY = cachedGroundY(model, target)
    if not floorY then
        return pos
    end
    return Vector3.new(pos.X, floorY + (Config.SlamGroundOffset or 2.5), pos.Z)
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

    if not Config.PredictionEnabled or Config.PredictionMode == 'Off' then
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

-- Defined further down; aimPointFor needs it before the definition lands.
local isPortalEquipped

-- Single entry point for the rewrite paths. Smart split: a target already
-- falling is handled by SlamFollow's fall prediction, a target standing on
-- the floor is handled by the ground projection — only for slam tools.
local function aimPointFor(target)
    -- Portal Z sends a destination, not a projectile: the velocity lead and
    -- the ground snap put the point above a jumping target or under a falling
    -- one, and the skill teleports exactly there. Raw torso lands.
    if isPortalEquipped and isPortalEquipped() then
        return target.Position
    end

    local predicted = predictPosition(target)
    if isSlamGroundWeapon() then
        local velocity = target.AssemblyLinearVelocity
        local falling = velocity ~= nil and velocity.Y <= (Config.SlamVelThreshold or -8)
        if not falling then
            return groundAimPosition(target)
        end
    end
    return predicted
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
safeZonesFolder = nil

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
    if player == LocalPlayer then
        return true
    end
    if not player then
        -- Humanoid model with no owning player: an NPC. Rejecting those unless
        -- they sat under workspace.Enemies killed NPC aim the moment the game
        -- moved or recreated that folder.
        return false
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

local function isPlayerBlacklisted(player, profile)
    if player == nil then
        return false
    end
    local list = (profile and profile.blacklist) or Config.PlayerBlacklist
    if list == nil then
        return false
    end
    return list[player.Name] == true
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

local function passesPriorityFilter(model, player, myPos, profile)
    if isPlayerBlacklisted(player, profile) then
        return false
    end
    local priority = (profile and profile.priority) or Config.TargetPriority or "Nearest"
    if priority == "Lock Player" then
        local lock = (profile and profile.lockedPlayer) or Config.LockedPlayer
        local hasLock = type(lock) == 'string' and lock ~= '' and lock ~= 'None'
        -- An empty lock (or one that left the server) used to reject every
        -- candidate, which read as "silent aim stopped". With no live lock the
        -- filter is a no-op instead of a wall.
        if not hasLock or not Players:FindFirstChild(lock) then
            return true
        end
        return player ~= nil and player.Name == lock
    end
    if priority == "Looking At Me" then
        return facingMe(model, myPos)
    end
    return true
end

local function priorityRank(model, distanceSq, profile, myPos, aimDot)
    local priority = (profile and profile.priority) or Config.TargetPriority or "Nearest"
    if priority == "Low HP" then
        local humanoid = FindFirstChildOfClass(model, "Humanoid")
        local health = humanoid and humanoid.Health or 1e9
        return health * 1e6 + distanceSq
    end
    if priority == "Threat" then
        -- An enemy facing the player is the one that can punish a missed skill.
        -- 0.55/1.35 lets a nearby hostile outrank an unaware player without
        -- letting a distant one dominate the whole list; the HP term is a tie
        -- breaker, not a second distance.
        local humanoid = FindFirstChildOfClass(model, "Humanoid")
        local health = humanoid and humanoid.Health or 1e9
        local weight = (myPos and facingMe(model, myPos)) and 0.55 or 1.35
        return distanceSq * weight + math.min(health, 1000) * 25
    end
    if priority == "Crosshair" then
        -- aimDot is the camera look vector dotted with the direction to the
        -- part: 1 is dead centre, -1 is behind. Ranking on it keeps the
        -- 360/180 sweep favouring whatever the player is looking at.
        return 1 - (aimDot or -1)
    end
    return distanceSq
end

otherPlayers = {}
enemyModels = {}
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

-- Blox Fruits destroys and recreates workspace.Enemies when the player sails
-- between islands. A one-shot bind leaves the list stale and NPC aim dies
-- silently, so the folder is rebound on every workspace change and re-checked
-- once a second as a safety net.
enemyFolder = nil
enemyConnections = {}

local function unbindEnemies()
    for _, conn in ipairs(enemyConnections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(enemyConnections)
end

local function bindEnemies(folder)
    if folder == enemyFolder and #enemyConnections > 0 then
        return
    end
    unbindEnemies()
    enemyFolder = folder
    table.clear(enemyModels)
    if not folder then
        return
    end
    for _, child in ipairs(folder:GetChildren()) do
        if child:IsA("Model") then
            enemyModels[#enemyModels + 1] = child
        end
    end
    enemyConnections[#enemyConnections + 1] = folder.ChildAdded:Connect(function(child)
        if child:IsA("Model") then
            enemyModels[#enemyModels + 1] = child
        end
    end)
    enemyConnections[#enemyConnections + 1] = folder.ChildRemoved:Connect(function(child)
        for i = #enemyModels, 1, -1 do
            if enemyModels[i] == child then
                table.remove(enemyModels, i)
                break
            end
        end
    end)
end

local function refreshEnemyFolder()
    bindEnemies(FindFirstChild(workspace, "Enemies"))
end

refreshEnemyFolder()
workspace.ChildAdded:Connect(function(child)
    if child.Name == "Enemies" then
        bindEnemies(child)
    end
end)
workspace.ChildRemoved:Connect(function(child)
    if child == enemyFolder then
        refreshEnemyFolder()
    end
end)
task.spawn(function()
    while task.wait(1) do
        refreshEnemyFolder()
    end
end)

local function collectCandidates(profile)
    table.clear(candidates)
    local mode = normalizeTargetMode((profile and profile.targetMode) or Config.TargetMode)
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

local function getTarget(fovCenter, profile)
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
    local maxDistance = (profile and profile.maxDistance) or Config.MaxDistance or 2000
    local maxDistSq = maxDistance ^ 2
    local minDistance = (profile and profile.minDistance) or Config.MinDistance or 0
    local minDistSq = minDistance * minDistance
    local fovRadius = (profile and profile.fovRadius) or Config.FOVRadius or 130
    local fovSq = fovRadius * fovRadius
    local lockedName = (profile and profile.hitPart) or Config.LockedPartName or "HumanoidRootPart"
    local cx, cy = fovCenter.X, fovCenter.Y
    local lookVector = (camera.CFrame.LookVector)

    collectCandidates(profile)
    for i = 1, #candidates do
        local model = candidates[i]
        local part = FindFirstChild(model, lockedName)
            or FindFirstChild(model, "HumanoidRootPart")
            or FindFirstChild(model, "Head")
        if part then
            local pos = part.Position
            local dx, dy, dz = pos.X - origin.X, pos.Y - origin.Y, pos.Z - origin.Z
            local worldDistSq = dx * dx + dy * dy + dz * dz
            if worldDistSq <= maxDistSq and worldDistSq >= minDistSq then
                local screen, onScreen = worldToScreen(pos)
                if onScreen and screen.Z > 0 then
                    local sx, sy = screen.X - cx, screen.Y - cy
                    local screenDistSq = sx * sx + sy * sy
                    if screenDistSq <= fovSq then
                        local player = GetPlayerFromCharacter(Players, model)
                        if not isInvalidTarget(model, player)
                            and passesPriorityFilter(model, player, origin, profile) then
                            local score = (math.sqrt(screenDistSq) * 0.7)
                                + (math.sqrt(worldDistSq) * 0.02 * 0.3)
                            local priority = (profile and profile.priority) or Config.TargetPriority or "Nearest"
                            if priority == "Low HP" then
                                local humanoid = FindFirstChildOfClass(model, "Humanoid")
                                score = (humanoid and humanoid.Health or 1e9) * 1000 + score
                            elseif priority == "Crosshair" then
                                -- Same meaning as the 360/180 path: centre of
                                -- the camera wins. Without this the FOV scan
                                -- ignored the dropdown and ranked on distance.
                                local toPart = pos - camera.CFrame.Position
                                local dot = (toPart.Magnitude > 0.001)
                                    and lookVector:Dot(toPart.Unit) or 1
                                score = (1 - dot) * 1000 + score
                            elseif priority == "Threat" then
                                -- Same weighting the 360/180 path uses, scaled to
                                -- the screen-distance score: a hostile facing the
                                -- player wins ties against an unaware one.
                                local humanoid = FindFirstChildOfClass(model, "Humanoid")
                                local health = humanoid and humanoid.Health or 1e9
                                score = score * (facingMe(model, origin) and 0.55 or 1.35)
                                    + math.min(health, 1000) * 0.5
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

-- Every aim path rides the same target: one scan, one CurrentTarget, no
-- second profile.
local function scanTarget(profile)
    local character = LocalPlayer.Character
    local myPart = character and (FindFirstChild(character, "HumanoidRootPart")
        or FindFirstChild(character, "Torso"))
    if not myPart or not camera then
        return nil
    end
    local myPos = myPart.Position
    local mode = (profile and profile.mode) or Config.SilentAimMode
    local priority = (profile and profile.priority) or Config.TargetPriority or "Nearest"

    -- Lock Player is a hard lock: it bypasses the radius sweep entirely. The
    -- filter alone made the lock useless whenever the locked body stood outside
    -- the FOV circle — the scan rejected every candidate and aim went dead.
    if priority == "Lock Player" then
        local name = (profile and profile.lockedPlayer) or Config.LockedPlayer
        if type(name) == 'string' and name ~= '' and name ~= 'None' then
            local locked = Players:FindFirstChild(name)
            local model = locked and locked.Character
            if model and model.Parent then
                local hitName = (profile and profile.hitPart) or Config.LockedPartName
                local part = (hitName and FindFirstChild(model, hitName))
                    or FindFirstChild(model, "HumanoidRootPart")
                    or FindFirstChild(model, "Head")
                if part and isValidTarget(part, myPos) then
                    return part
                end
            end
        end
    end

    if mode == "360°" or mode == "180°" then
        local maxDistance = (profile and profile.maxDistance) or Config.MaxDistance or 2000
        local maxDistSq = maxDistance * maxDistance
        local minDistance = (profile and profile.minDistance) or Config.MinDistance or 0
        local minDistSq = minDistance * minDistance
        local bestRank = math.huge
        local bestPart = nil
        local lookVector = camera.CFrame.LookVector
        local camPos = camera.CFrame.Position
        local hitName = (profile and profile.hitPart) or Config.LockedPartName

        collectCandidates(profile)
        for i = 1, #candidates do
            local model = candidates[i]
            if model ~= character then
                local part = (hitName and FindFirstChild(model, hitName))
                    or FindFirstChild(model, "HumanoidRootPart")
                    or FindFirstChild(model, "Head")
                if part then
                    local p = part.Position
                    local dx, dy, dz = p.X - myPos.X, p.Y - myPos.Y, p.Z - myPos.Z
                    local distSq = dx * dx + dy * dy + dz * dz
                    if distSq <= maxDistSq and distSq >= minDistSq then
                        local toPart = p - camPos
                        -- A part sitting on the camera has no direction; treat it
                        -- as dead centre instead of feeding a NaN dot into the rank.
                        local aimDot = (toPart.Magnitude > 0.001)
                            and lookVector:Dot(toPart.Unit) or 1
                        if mode ~= "180°" or aimDot > 0 then
                            local player = GetPlayerFromCharacter(Players, model)
                            if not isInvalidTarget(model, player)
                                and passesPriorityFilter(model, player, myPos, profile) then
                                local rank = priorityRank(model, distSq, profile, myPos, aimDot)
                                if rank < bestRank then
                                    bestRank = rank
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

    return getTarget(getFOVCenter(), profile)
end

-- Shared with the embedded Soru block: the dash runs the exact same scan with
-- its own profile instead of carrying a second, drifting copy of the code.
Config.__scanTarget = scanTarget
skillKeyFromCode = {
    [Enum.KeyCode.Z] = "Z", [Enum.KeyCode.X] = "X", [Enum.KeyCode.C] = "C",
    [Enum.KeyCode.V] = "V", [Enum.KeyCode.F] = "F",
}
keyCodeForSkill = {
    Z = Enum.KeyCode.Z, X = Enum.KeyCode.X, C = Enum.KeyCode.C,
    V = Enum.KeyCode.V, F = Enum.KeyCode.F,
}
local skillHeld        = {}
local skillHeldAt      = {}
skillReleasedAt = {}
lastSkillAt = 0

fightingStyles = {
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
    local prefixKey = name:match("^SKILL_([A-Z])$")
    if prefixKey and keyCodeForSkill[prefixKey] then return prefixKey end
    if gui.Parent then
        local parentName = string.upper(tostring(gui.Parent.Name or ""))
        if keyCodeForSkill[parentName] then return parentName end
        local parentPrefixKey = parentName:match("^SKILL_([A-Z])$")
        if parentPrefixKey and keyCodeForSkill[parentPrefixKey] then return parentPrefixKey end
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

portalTapBypass = false
hookedPortalTapFns = setmetatable({}, { __mode = "k" })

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

-- Defined further down. Declared here so the input hooks that reference them
-- bind to these locals instead of resolving globals that are still nil.
local startGrabMonitor
local markGrabRelease
local isGrabStartSkill
local isGrabReleaseSkill
local getEquippedToolName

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
        gui:SetAttribute("__SkillGuiBound", true)
    end)

    if skillKey then
        gui.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch
                or input.UserInputType == Enum.UserInputType.MouseButton1 then
                if not skillHeld[skillKey] then
                    skillHeldAt[skillKey] = os.clock()
                end
                skillHeld[skillKey] = true
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if isGrabStartSkill(skillKey) then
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
                if isGrabReleaseSkill(skillKey) then
                    markGrabRelease()
                end
            end
        end)
        if gui:IsA("GuiButton") then
            gui.MouseButton1Down:Connect(function()
                if not skillHeld[skillKey] then
                    skillHeldAt[skillKey] = os.clock()
                end
                skillHeld[skillKey] = true
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if isGrabStartSkill(skillKey) then
                    startGrabMonitor(getEquippedToolName())
                end
            end)
            gui.MouseButton1Up:Connect(function()
                skillHeld[skillKey] = nil
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if isGrabReleaseSkill(skillKey) then
                    markGrabRelease()
                end
            end)
            gui.Activated:Connect(function()
                lastSkillAt = os.clock()
                skillReleasedAt[skillKey] = lastSkillAt
                if isGrabReleaseSkill(skillKey) then
                    markGrabRelease()
                end
            end)
        end
    elseif isAttackButton then
        gui.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.Touch
                or input.UserInputType == Enum.UserInputType.MouseButton1 then
                m1Held = true
                m1DownAt = os.clock()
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
        m1DownAt = os.clock()
        lastM1At = os.clock()
    else
        local skillKey = skillKeyFromCode[input.KeyCode]
        if skillKey then
            if not skillHeld[skillKey] then
                skillHeldAt[skillKey] = os.clock()
            end
            skillHeld[skillKey] = true
            lastSkillAt = os.clock()
            skillReleasedAt[skillKey] = lastSkillAt
            if isGrabStartSkill(skillKey) then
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
            if isGrabReleaseSkill(skillKey) then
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

function isPortalEquipped()
    local character = LocalPlayer and LocalPlayer.Character
    if not character then return false end
    local tool = FindFirstChildOfClass(character, "Tool")
    return tool ~= nil and tool.Name == "Portal-Portal"
end

-- Tool -> grab key. Exact names only, on purpose: a substring match would fire
-- the bypass on a "Dough" sword while you are holding the Dough fruit, and the
-- release would go out unrewritten on the wrong skill.
GRAB_RELEASE_TOOLS = {
    ["Shark Anchor"] = "Z",
    ["Cursed Dual Katana"] = "Z",
    ["Dough"] = "V",
}

-- GPO names some fruit tools "<Fruit>-<Fruit>" (Portal-Portal) and others bare.
-- Accept the doubled form for the same entry without ever matching a prefix:
-- both halves must be identical and the name must have no other hyphen.
local function grabKeyFor(toolName)
    if not toolName then return nil end
    local key = GRAB_RELEASE_TOOLS[toolName]
    if key then return key end
    local left, right = tostring(toolName):match("^([^%-]+)%-([^%-]+)$")
    if left and left == right then
        return GRAB_RELEASE_TOOLS[left]
    end
    return nil
end
activeGrabSession = nil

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

getEquippedToolName = function()
    local character = LocalPlayer and LocalPlayer.Character
    if not character then return nil end
    local tool = FindFirstChildOfClass(character, "Tool")
    return tool and tool.Name or nil
end

isGrabStartSkill = function(skillKey)
    local equipped = getEquippedToolName()
    return equipped ~= nil and skillKey == grabKeyFor(equipped)
end

isGrabReleaseSkill = function(skillKey)
    if activeGrabSession and skillKey == (activeGrabSession.grabKey or grabKeyFor(activeGrabSession.tool)) then
        return true
    end
    local equipped = getEquippedToolName()
    return equipped ~= nil and skillKey == grabKeyFor(equipped)
end

startGrabMonitor = function(toolName)
    if Config.ReleaseOnGrab == false or not Config.SilentAimEnabled then
        return
    end
    local grabKey = grabKeyFor(toolName)
    if not toolName or not grabKey then
        return
    end
    local now = os.clock()
    if activeGrabSession and activeGrabSession.tool == toolName
        and (now - activeGrabSession.startedAt) < 0.25 then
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
        if hum and hrp and hum.Health > 0 and (hrp.Position - myPos).Magnitude <= 90 then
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
        grabKey = grabKey,
        skillName = nil,
        startedAt = now,
        releasedAt = nil,
        sawHolding = false,
        grabbed = false,
        snapshots = snapshots,
    }
end

markGrabRelease = function()
    local session = activeGrabSession
    if session and not session.releasedAt then
        session.releasedAt = os.clock()
        if session.grabbed then
            task.spawn(refreshRealMouseHit)
        end
    end
end

local function updateGrabMonitor()
    local session = activeGrabSession
    if not session then
        return
    end
    local now = os.clock()
    local equipped = getEquippedToolName()
    local maxHoldAge = (session.grabKey == "V") and 5.2 or 3.5
    local expired = (session.releasedAt and (now - session.releasedAt) > 0.9)
        or (not session.releasedAt and (now - session.startedAt) > maxHoldAge)
    if Config.ReleaseOnGrab == false
        or equipped ~= session.tool
        or expired then
        activeGrabSession = nil
        return
    end

    local character = LocalPlayer and LocalPlayer.Character
    local toolInst = character and FindFirstChild(character, session.tool)
    local holdingVal = toolInst and FindFirstChild(toolInst, "Holding")
    if holdingVal and holdingVal:IsA("BoolValue") then
        if holdingVal.Value then
            session.sawHolding = true
        elseif session.sawHolding and not session.releasedAt then
            markGrabRelease()
        end
    end

    if session.grabbed then
        return
    end

    local myHrp = character and FindFirstChild(character, "HumanoidRootPart")
    if not myHrp then
        return
    end
    local myPos = myHrp.Position

    -- Damage is not proof of a grab. Typhoon Toss tapped on a target drops its
    -- HP without ever holding it, and the snapshot check below armed the bypass
    -- from that damage: silent aim stayed dead for the whole release window, so
    -- the X that followed a tapped Z came out unaimed and read as blocked. The
    -- effect path above still arms a real grab; this fallback only runs once the
    -- tool actually exposed Holding.
    if not session.sawHolding then
        return
    end

    for model, info in pairs(session.snapshots) do
        if model.Parent and info.hum.Parent and info.hrp.Parent then
            if (info.hrp.Position - myPos).Magnitude <= 95 and info.hum.Health < (info.hp - 0.1) then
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
        bindable.Event:Connect(function(ev, mod, payload)
            local session = activeGrabSession
            if ev ~= "spawn" or not session or session.grabbed or type(payload) ~= "table" then
                return
            end
            if payload.ID == 3 and type(payload.Chars) == "table" then
                local character = LocalPlayer and LocalPlayer.Character
                local myHrp = character and FindFirstChild(character, "HumanoidRootPart")
                local myPos = myHrp and myHrp.Position
                for _, c in pairs(payload.Chars) do
                    if typeof(c) == "Instance" and c ~= character then
                        local hrp = FindFirstChild(c, "HumanoidRootPart")
                        if not myPos or not hrp or (hrp.Position - myPos).Magnitude <= 85 then
                            session.grabbed = true
                            task.spawn(refreshRealMouseHit)
                            return
                        end
                    end
                end
            end
            local root = payload.Root
            if typeof(root) == "Instance" and root:IsA("BasePart")
                and root.Parent and session.snapshots[root.Parent]
                and (mod == nil or (typeof(mod) == "Instance" and mod.Name == "Damage")) then
                session.grabbed = true
                task.spawn(refreshRealMouseHit)
                return
            end
        end)
    end

    local events = rs and rs:FindFirstChild("Events")
    local activated = events and events:FindFirstChild("ActivatedSkill")
    if activated and activated:IsA("BindableEvent") then
        activated.Event:Connect(function(a1, a2)
            local equipped = getEquippedToolName()
            local expectedKey = grabKeyFor(equipped)
            if expectedKey and (a1 == expectedKey or a2 == expectedKey) then
                startGrabMonitor(equipped)
                if activeGrabSession and activeGrabSession.tool == equipped
                    and a2 == expectedKey and type(a1) == "string" then
                    activeGrabSession.skillName = a1
                end
            end
        end)
    end
    local deactivated = events and events:FindFirstChild("DeactivatedSkill")
    if deactivated and deactivated:IsA("BindableEvent") then
        deactivated.Event:Connect(function(a1, a2)
            local session = activeGrabSession
            if not session then
                return
            end
            local expectedKey = session.grabKey or grabKeyFor(session.tool)
            local matchesKey = expectedKey and (a1 == expectedKey or a2 == expectedKey)
            local matchesTool = (a1 == session.tool)
                and (not session.skillName or a2 == session.skillName or a2 == nil)
            if matchesKey or matchesTool then
                markGrabRelease()
            end
        end)
    end
end)

local function isAimBlocked()
    if portalTapBypass then
        aimBlockReason = 'portal tap'
        return true
    end
    if isGrabReleaseBypass() then
        aimBlockReason = 'grab release'
        return true
    end
    equippedWeaponType = getEquippedWeaponType()

    aimBlocked = false
    aimBlockReason = nil
    return false
end

local function isNamecallBlocked(args)
    if portalTapBypass or isGrabReleaseBypass() then
        return true
    end

    if Config.BlacklistPortalTap ~= false and isPortalEquipped() and type(args) == "table" then
        for i = 1, math.min(2, #args) do
            local arg = args[i]
            if type(arg) == "string" and string.upper(arg) == "TAP" then
                return true
            end
        end
    end
    return false
end

local originalIndex
local localMouse = LocalPlayer and LocalPlayer:GetMouse()

skipNamecall = {CommE = true}
local originalNamecall

-- No hookmetamethod/newcclosure (or no checkcaller to break the recursion):
-- skip the hooks entirely so the menu still loads instead of dying on line 1.
if CAN_HOOK then
originalNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
    if checkcaller() then
        return originalNamecall(self, ...)
    end
    if internalRaycast then
        return originalNamecall(self, ...)
    end
    if isSoruScript() then
        return originalNamecall(self, ...)
    end
    if not Config.SilentAimEnabled then
        return originalNamecall(self, ...)
    end

    local method = getnamecallmethod()

    if Config.SilentAimEnabled then
        local target = Config.CurrentTarget
        if target and target.Parent then
            -- Grab release and portal tap pull the hook for the skill window;
            -- FireServer was the one path that skipped that gate, so a grab's
            -- throw still got rewritten while the toggle said otherwise.
            if (method == "FireServer" or method == "InvokeServer")
                and not skipNamecall[self.Name] and not isAimBlocked() then
                local args = {...}
                if not isNamecallBlocked(args) then
                    local character = LocalPlayer.Character
                    local hrp = character and FindFirstChild(character, "HumanoidRootPart")
                    local reference = hrp and hrp.Position
                    local aimPosition = nil
                    local rewrote = false
                    local aimPoint = aimPointFor(target)

                    for i = 1, #args do
                        local arg = args[i]
                        local argType = typeof(arg)
                        if argType == "Vector3"
                            and shouldRewritePoint(arg, reference, target) then

                            aimPosition = aimPosition or aimPoint
                            args[i] = aimPosition
                            rewrote = true
                        elseif argType == "CFrame"
                            and shouldRewritePoint(arg.Position, reference, target) then
                            aimPosition = aimPosition or aimPoint
                            -- Two shapes of CFrame arrive here. One is an aim
                            -- frame built on the character (eye = our root), the
                            -- other is a spot on the target. lookAt(eye, eye)
                            -- has no direction: feeding that back is what throws
                            -- the enemy sideways instead of down the aim line.
                            local eye = reference and (arg.Position - reference).Magnitude <= 12
                            if eye and (arg.Position - aimPosition).Magnitude > 1 then
                                args[i] = CFrame.lookAt(arg.Position, aimPosition)
                                rewrote = true
                            elseif (arg.Position - aimPosition).Magnitude > 1 then
                                -- Position of the effect: move it, keep the
                                -- original rotation.
                                args[i] = CFrame.new(aimPosition) * (arg - arg.Position)
                                rewrote = true
                            end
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
                        local predicted = aimPointFor(target)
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
                    return Ray.new(camPos, (aimPointFor(target) - camPos).Unit * 2000)
                end
            end
        end
    end

    return originalNamecall(self, ...)
end))
end

-- Every GPO moveset resolves its aim through MovesetClientRunner's `aim()`,
-- which is just ReplicatedStorage.Mouse.Hit.Position. That module wraps
-- LocalPlayer:GetMouse() and forwards property reads to it, so rewriting
-- Hit here changes aim() at the source: the syncAim instance, the per-frame
-- FireServer feed and the InvokeServer payload all inherit the new value.
-- One target for every path, same as the standalone script.
if localMouse and CAN_HOOK then
    originalIndex = hookmetamethod(game, "__index", newcclosure(function(t, k)
        -- Soru's flash-step reads LocalPlayer:GetMouse().Hit once per dash and
        -- ships that point to the server; it is the same mouse object this hook
        -- already owns. Serve Soru here instead of stacking a second hook on
        -- the same metamethod (the embedded block does the targeting).
        if not checkcaller() and t == localMouse and SoruAim and Config.SoruSilentEnabled
            and isSoruCallerSafe() then
            local soruTarget = SoruAim.getTarget()
            if soruTarget and soruTarget.Parent then
                if k == "Hit" then
                    local ok, point = pcall(SoruAim.getPoint, soruTarget)
                    if ok and typeof(point) == "Vector3" then
                        -- Soru reads `Hit.p` (the frame's position), so this must
                        -- be the dash point itself. CFrame.lookAt(origin, point)
                        -- would put .p on our own head and dash us into
                        -- ourselves, which the server drops.
                        return CFrame.new(point)
                    end
                elseif k == "Target" then
                    return soruTarget
                end
            end
            return originalIndex(t, k)
        end

        if not checkcaller() and t == localMouse
            and Config.SilentAimEnabled and not isSoruScript() then
            local target = Config.CurrentTarget
            if target and target.Parent and not isAimBlocked() then
                if k == "Hit" then
                    -- Hit carries two different contracts at once: Missile and
                    -- melee code read `.Position` as the cast destination, while
                    -- look-direction skills read `.LookVector`. Serving the frame
                    -- at our own head put `.p` on the player (Shark Anchor X/Z
                    -- cast into self and the server dropped the request) and an
                    -- identity rotation pointed at world -Z. Put the frame on the
                    -- aim point (ground projection for slam tools) and rotate it
                    -- along the player -> point line.
                    local aimPos = aimPointFor(target)
                    local char = LocalPlayer.Character
                    local originPart = char and (FindFirstChild(char, "Head")
                        or FindFirstChild(char, "HumanoidRootPart"))
                    local originPos = (originPart and originPart.Position)
                        or (camera and camera.CFrame.Position)
                        or aimPos
                    local delta = aimPos - originPos
                    if delta.Magnitude > 0.001 then
                        return CFrame.lookAt(aimPos, aimPos + delta.Unit)
                    end
                    return CFrame.new(aimPos)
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

    -- InputEnded can be missed (touch dragged off a button, character reset
    -- mid-press). Left alone, that keeps skillHeld/m1Held true forever and the
    -- blacklist blocks silent aim until the script is re-executed.
    local now = os.clock()
    if m1Held and (now - m1DownAt) > 4 then
        m1Held = false
    end
    for key, heldAt in pairs(skillHeldAt) do
        if not skillHeld[key] then
            skillHeldAt[key] = nil
        elseif (now - heldAt) > 3 then
            skillHeld[key] = nil
            skillHeldAt[key] = nil
        end
    end

    if isAimBlocked() or not Config.SilentAimEnabled then
        Config.CurrentTarget = nil
        targetCandidate = nil
        stickyPart = nil
        if not Config.SilentAimEnabled then
            Config.__aimStatus = 'aim: off'
        else
            Config.__aimStatus = 'aim: blocked · ' .. tostring(aimBlockReason or 'input')
        end
        return
    end

    local character = LocalPlayer.Character
    local myPart = character and (FindFirstChild(character, "HumanoidRootPart")
        or FindFirstChild(character, "Torso"))
    if not myPart then
        Config.CurrentTarget = nil
        targetCandidate = nil
        stickyPart = nil
        Config.__aimStatus = 'aim: no character'
        return
    end

    local myPos = myPart.Position

    -- Soru flash-step moves the character in one frame. Re-scan immediately:
    -- the Z fires on the next input tick, and a 50ms-old lock can still point
    -- at the enemy the player teleported away from.
    if lastMyPos and (myPos - lastMyPos).Magnitude > 40 then
        lastScanAt = 0
    end
    lastMyPos = myPos

    local keepSlamLock = isSlamActive(targetCandidate)
        and isValidTarget(targetCandidate, myPos)
    if not keepSlamLock
        and (not isValidTarget(targetCandidate, myPos) or (now - lastScanAt) >= SCAN_INTERVAL) then
        lastScanAt = now
        targetCandidate = scanTarget(nil)
    end

    -- Sticky lock: a fresh scan can pick a marginally closer body while the
    -- player is already committed to a combo. Holding the previous part for
    -- TargetSticky seconds keeps the skill landing where the hands expected,
    -- as long as that part is alive and still passes the priority filter.
    local stickySeconds = Config.TargetSticky or 0
    if stickySeconds <= 0 then
        stickyPart = nil
    elseif not stickyPart or stickyPart == targetCandidate then
        stickyPart = targetCandidate
        stickyUntil = now + stickySeconds
    else
        local stickyModel = stickyPart.Parent
        local stickyPlayer = stickyModel and GetPlayerFromCharacter(Players, stickyModel)
        if now < stickyUntil and isValidTarget(stickyPart, myPos)
            and passesPriorityFilter(stickyModel, stickyPlayer, myPos, nil) then
            targetCandidate = stickyPart
        else
            stickyPart = targetCandidate
            stickyUntil = now + stickySeconds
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
    local model = targetCandidate and targetCandidate.Parent
    local slamTag = (Config.SlamGroundEnabled and not Config.SlamFollow
        and isSlamGroundWeapon()) and ' · slam' or ''
    if model then
        Config.__aimStatus = string.format('aim: on · %s · %d cand · %s%s',
            model.Name, #candidates, tostring(Config.SilentAimMode or 'FOV'), slamTag)
    else
        Config.__aimStatus = string.format('aim: on · no target · %d cand · %s%s',
            #candidates, tostring(Config.SilentAimMode or 'FOV'), slamTag)
    end
end

local aimErrorLogged = false
RunService.Heartbeat:Connect(function()
    local ok, err = pcall(heartbeatTick)
    if not ok then
        Config.CurrentTarget = nil
        targetCandidate = nil
        stickyPart = nil
        Config.__aimStatus = 'aim: error · ' .. tostring(err)
        if not aimErrorLogged then
            aimErrorLogged = true
            warn('[silent aim] ' .. tostring(err))
        end
    else
        aimErrorLogged = false
    end
end)

-- A respawn resets the character but not the input tables: drop anything that
-- was held at the moment of death so the blacklist cannot wedge the next life.
LocalPlayer.CharacterAdded:Connect(function()
    m1Held = false
    m1DownAt = 0
    table.clear(skillHeld)
    table.clear(skillHeldAt)
    Config.CurrentTarget = nil
    targetCandidate = nil
    stickyPart = nil
    lastScanAt = 0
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
            -- The outline shape only: the scan stays radial, so a square frame
            -- is a visual readout of the radius box, not a different hit area.
            local cornerRadius = (Config.FOVShape == 'Square') and UDim.new(0, 0) or UDim.new(1, 0)
            if fovCorner and fovCorner.CornerRadius ~= cornerRadius then
                fovCorner.CornerRadius = cornerRadius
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
    local GENV = (type(getgenv) == "function" and getgenv()) or _G
    if GENV.SkyAura and type(GENV.SkyAura.Destroy) == "function" then
        pcall(function() GENV.SkyAura:Destroy() end)
    end
    GENV.SkyAura = nil
    if GENV.Ruban and type(GENV.Ruban.Destroy) == "function" then
        pcall(function() GENV.Ruban:Destroy() end)
    end

    local Players           = game:GetService("Players")
    local RunService        = game:GetService("RunService")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local AssetService      = game:GetService("AssetService")

    local lp = Players.LocalPlayer

    local SEGMENTS    = 96
    local MAX_SAMPLES = 240
    local IMG_W, IMG_H = 64, 128

    local config = {
        Enabled       = false,
        Speed         = 3.0,   -- vitesse fixe a 3.00x
        Lifetime      = 2.15 / 3.0,
        AutoClose     = true,  -- boucle fermee (~387 deg)
        BodyFollow    = false, -- false = Trail (par defaut) ; true = Elastique/Fixe
        FollowElastic = true,  -- Elastique (~0.06s) vs Fixe
        OnlyV4        = true,  -- true = "In V4" ; false = "Always"
        HookV4        = true,  -- coupe le vrai TrailPart du jeu en V4
        KneelRange    = 25,    -- KneelRange exact du jeu
    }

    local style = {
        Texture        = "rbxassetid://8271975883",
        Width          = 1.85,
        LightEmission  = 0.5,
        Brightness     = 2,
        ColorKeypoints = {
            { t = 0,                 c = Color3.fromRGB(255, 239, 121) },
            { t = 0.783737063407898, c = Color3.fromRGB(255, 138, 54)  },
            { t = 1,                 c = Color3.fromRGB(255, 121, 43)  },
        },
    }

    local state = {
        angle         = 0,
        height        = 0,
        radius        = config.KneelRange,
        localPos      = Vector3.new(0, 0, config.KneelRange),
        prevPos       = Vector3.new(0, 0, config.KneelRange),
        simAccum      = 0,
        history       = {},
        followNodes   = {},
        editableMesh  = nil,
        editableImage = nil,
        meshPart      = nil,
        surfaceApp    = nil,
        vTop          = {},
        vBot          = {},
        colorIds      = {},
        trailPart     = nil,
        trailObj      = nil,
        mutedTrails   = {},
        connections   = {},
        running       = false,
        destroyed     = false,
        realSynced    = false,
    }

    local crossProfile = nil
    local samplePoints = {}
    local lastScan = 0
    local updateMeshColorsAndTexture

    local function getWorldOrigin()
        return workspace:FindFirstChild("_WorldOrigin") or workspace
    end

    local function purgeOrphanRibbons(keepMesh, keepTrail)
        local roots = { workspace }
        local wo = workspace:FindFirstChild("_WorldOrigin")
        if wo then table.insert(roots, wo) end
        for _, parent in ipairs(roots) do
            for _, child in ipairs(parent:GetChildren()) do
                if child ~= keepMesh and child ~= keepTrail then
                    if child.Name == "AngelV4_Ruban"
                        or child.Name == "AngelV4_SkyAura_Vortex"
                        or child:GetAttribute("RubanOwned") == true then
                        pcall(function() child:Destroy() end)
                    end
                end
            end
        end
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr.Character then
                local hl = plr.Character:FindFirstChild("AngelV4_SkyAuraTarget")
                if hl then pcall(function() hl:Destroy() end) end
            end
        end
    end

    purgeOrphanRibbons()

    local function getRoot()
        local char = lp and lp.Character
        if not char then return nil, nil, nil end
        return char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid"), char
    end

    local function sampleColor(t)
        local kps = style.ColorKeypoints
        if t <= kps[1].t then return kps[1].c end
        for i = 1, #kps - 1 do
            local a, b = kps[i], kps[i + 1]
            if t >= a.t and t <= b.t then
                local alpha = (b.t > a.t) and ((t - a.t) / (b.t - a.t)) or 0
                return a.c:Lerp(b.c, alpha)
            end
        end
        return kps[#kps].c
    end

    local function getEffectiveSeconds()
        if config.AutoClose then
            return math.clamp(2.15 / math.max(config.Speed, 0.1), 0.15, 12.0)
        end
        return config.Lifetime
    end

    local function getActiveSampleCount()
        local subSec = config.AutoClose and 2.15 or (config.Lifetime * config.Speed)
        return math.clamp(math.floor(subSec * 60 + 0.5), 10, MAX_SAMPLES)
    end

    local function isV4Active(char)
        if not char then return false end
        if char:GetAttribute("RaceTransformed") == true then return true end
        local rt = char:FindFirstChild("RaceTransformed")
        if rt and rt:IsA("BoolValue") and rt.Value == true then return true end
        if char:GetAttribute("KneelFX") == true or char:GetAttribute("KneelRange") ~= nil then return true end
        for _, ch in ipairs(char:GetChildren()) do
            local n = string.lower(ch.Name)
            if string.find(n, "angelwings", 1, true) or string.find(n, "v4", 1, true) then
                return true
            end
        end
        return false
    end

    local function unmuteAllGameTrails()
        for trailObj, info in pairs(state.mutedTrails) do
            if info.conn then pcall(function() info.conn:Disconnect() end) end
            if trailObj and trailObj.Parent then pcall(function() trailObj.Enabled = true end) end
        end
        state.mutedTrails = {}
    end

    local function tryMuteGameTrailPart(part)
        if not config.HookV4 or not config.Enabled then return end
        if not part or not part.Parent or not part:IsA("BasePart") then return end
        if part:GetAttribute("RubanOwned") or part.Name ~= "TrailPart" then return end

        local root = getRoot()
        if root and (part.Position - root.Position).Magnitude > 80 then return end

        local tr = part:FindFirstChild("Trail") or part:FindFirstChildOfClass("Trail")
        if not tr or state.mutedTrails[tr] then return end

        local conn
        pcall(function()
            conn = tr:GetPropertyChangedSignal("Enabled"):Connect(function()
                if state.destroyed or not config.HookV4 or not config.Enabled then return end
                if tr.Parent and tr.Enabled then tr.Enabled = false end
            end)
        end)
        state.mutedTrails[tr] = { conn = conn }
        pcall(function() tr.Enabled = false end)
    end

    local function scanAndMuteGameTrails()
        if not config.HookV4 or not config.Enabled then
            unmuteAllGameTrails()
            return
        end
        local wo = workspace:FindFirstChild("_WorldOrigin")
        if not wo then return end
        for _, child in ipairs(wo:GetChildren()) do
            if child.Name == "TrailPart" and not child:GetAttribute("RubanOwned") then
                tryMuteGameTrailPart(child)
            end
        end
    end

    local function stepSimulationOnce()
        state.prevPos = state.localPos
        state.angle = (state.angle + 3) % 360
        state.height = state.height + (math.cos(state.angle / 12) * 10 - state.height) * 0.1
        local baseR = config.KneelRange - 5
        state.radius = state.radius + (baseR + math.cos(state.angle / 20) * 15 - state.radius) * 0.1

        local rad = math.rad(state.angle)
        local goal = Vector3.new(math.sin(rad) * state.radius, state.height, math.cos(rad) * state.radius)
        state.localPos = state.localPos:Lerp(goal, 0.2)

        table.insert(state.history, 1, state.localPos)
        if #state.history > MAX_SAMPLES then
            table.remove(state.history)
        end
    end

    local function prewarmHistory()
        state.angle = 0
        state.height = 0
        state.radius = config.KneelRange
        state.localPos = Vector3.new(0, 0, config.KneelRange)
        state.prevPos = state.localPos
        state.simAccum = 0
        state.history = {}
        state.followNodes = {}
        for _ = 1, MAX_SAMPLES do
            stepSimulationOnce()
        end
    end

    local function sampleHistoryAt(indexFloat)
        local count = #state.history
        if count == 0 then return state.localPos end
        local idx = math.clamp(indexFloat, 1, count)
        local i0 = math.floor(idx)
        local i1 = math.min(i0 + 1, count)
        return state.history[i0]:Lerp(state.history[i1], idx - i0)
    end

    local function getCrossAlpha(nx)
        if crossProfile then
            local idx = math.clamp(math.floor(nx * (#crossProfile - 1) + 0.5) + 1, 1, #crossProfile)
            return crossProfile[idx]
        end
        local dx = nx * 2 - 1
        return math.exp(-((dx / 0.19) ^ 2))
    end

    local function fetchRealAlphaProfileAsync()
        if crossProfile then return end
        task.spawn(function()
            local ok, src = pcall(function()
                return AssetService:CreateEditableImageAsync(Content.fromUri(style.Texture))
            end)
            if not ok or not src then return end
            local okRead, prof = pcall(function()
                local sz = src.Size
                local midY = math.floor(sz.Y * 0.5)
                local buf = src:ReadPixelsBuffer(Vector2.new(0, midY), Vector2.new(sz.X, 1))
                local arr = table.create(IMG_W)
                for x = 0, IMG_W - 1 do
                    local sx = math.clamp(math.floor((x / (IMG_W - 1)) * (sz.X - 1) + 0.5), 0, sz.X - 1)
                    arr[x + 1] = buffer.readu8(buf, sx * 4 + 3) / 255
                end
                return arr
            end)
            pcall(function() src:Destroy() end)
            if okRead and prof and not state.destroyed then
                crossProfile = prof
                if config.BodyFollow and state.surfaceApp and updateMeshColorsAndTexture then
                    updateMeshColorsAndTexture()
                end
            end
        end)
    end

    local function bakeRibbonTextureToSurface(sa)
        if not sa then return end
        if not state.editableImage then
            local ok, ei = pcall(function()
                return AssetService:CreateEditableImage({ Size = Vector2.new(IMG_W, IMG_H) })
            end)
            if ok and ei then state.editableImage = ei end
        end

        local ei = state.editableImage
        if ei then
            local okBake = pcall(function()
                local buf = buffer.create(IMG_W * IMG_H * 4)
                local rowCol = table.create(IMG_H)
                local rowAlpha = table.create(IMG_H)
                for y = 0, IMG_H - 1 do
                    local v = y / (IMG_H - 1)
                    rowCol[y + 1] = sampleColor(v)
                    local headA = math.clamp(v / 0.03, 0.35, 1.0)
                    local tailA = config.AutoClose
                        and (1 - math.clamp((v - 0.68) / 0.32, 0, 1))
                        or (1 - v)
                    rowAlpha[y + 1] = headA * tailA
                end
                local colA = table.create(IMG_W)
                for x = 0, IMG_W - 1 do
                    colA[x + 1] = getCrossAlpha(x / (IMG_W - 1))
                end
                local offset = 0
                for y = 1, IMG_H do
                    local c = rowCol[y]
                    local r = math.clamp(math.floor(c.R * 255 + 0.5), 0, 255)
                    local g = math.clamp(math.floor(c.G * 255 + 0.5), 0, 255)
                    local b = math.clamp(math.floor(c.B * 255 + 0.5), 0, 255)
                    local ra = rowAlpha[y]
                    for x = 1, IMG_W do
                        local a = math.clamp(math.floor(colA[x] * ra * 255 + 0.5), 0, 255)
                        buffer.writeu8(buf, offset, r)
                        buffer.writeu8(buf, offset + 1, g)
                        buffer.writeu8(buf, offset + 2, b)
                        buffer.writeu8(buf, offset + 3, a)
                        offset += 4
                    end
                end
                ei:WritePixelsBuffer(Vector2.zero, Vector2.new(IMG_W, IMG_H), buf)
            end)

            if okBake then
                pcall(function()
                    local content = Content.fromObject(ei)
                    sa.ColorMapContent = content
                    sa.Color = Color3.fromRGB(255, 255, 255)
                    sa.EmissiveMaskContent = content
                    sa.EmissiveTint = Color3.fromRGB(255, 248, 195)
                    sa.EmissiveStrength = 2.65
                end)
                return
            end
        end

        pcall(function()
            sa.ColorMap = style.Texture
            sa.Color = Color3.fromRGB(255, 248, 190)
            sa.EmissiveMaskContent = Content.fromUri(style.Texture)
            sa.EmissiveStrength = 2.65
            sa.EmissiveTint = Color3.fromRGB(255, 242, 165)
        end)
    end

    updateMeshColorsAndTexture = function()
        local em = state.editableMesh
        if em and #state.colorIds == SEGMENTS + 1 then
            for i = 1, SEGMENTS + 1 do
                local u = (i - 1) / SEGMENTS
                local col = sampleColor(u)
                local alpha = config.AutoClose and (1 - math.clamp((u - 0.7) / 0.3, 0, 1)) or (1 - u)
                pcall(function()
                    em:SetColor(state.colorIds[i], col)
                    em:SetColorAlpha(state.colorIds[i], alpha)
                end)
            end
        end
        if state.surfaceApp then
            bakeRibbonTextureToSurface(state.surfaceApp)
        end
    end

    local function syncFromTemplate(tpl)
        if not tpl then return end
        local tr = tpl:FindFirstChild("Trail") or tpl:FindFirstChildOfClass("Trail")
        if not tr then return end
        pcall(function()
            if tr.Texture and tr.Texture ~= "" then style.Texture = tr.Texture end
            style.LightEmission = tr.LightEmission
            style.Brightness = tr.Brightness
            local at0 = tpl:FindFirstChild("At0")
            local at1 = tpl:FindFirstChild("At1")
            if at0 and at1 then
                local w = (at1.Position - at0.Position).Magnitude
                if w > 0.05 then style.Width = math.min(w * 0.85, 1.85) end
            end
        end)
        updateMeshColorsAndTexture()
    end

    local function fetchRealTemplateAsync()
        if state.realSynced then return end
        task.spawn(function()
            local ok, tpl = pcall(function()
                local fxMod = ReplicatedStorage:FindFirstChild("FX")
                if not fxMod then return nil end
                local fxLib = require(fxMod)
                local race = fxLib:WaitForChild("RaceAwakenings", 5)
                local skypiean = race and race:FindFirstChild("Skypiean")
                return skypiean and skypiean:FindFirstChild("TrailPart")
            end)
            if ok and tpl and not state.destroyed then
                state.realSynced = true
                syncFromTemplate(tpl)
            end
        end)
    end

    local function destroyMeshRig()
        if state.meshPart then pcall(function() state.meshPart:Destroy() end); state.meshPart = nil end
        state.surfaceApp = nil
        if state.editableImage then pcall(function() state.editableImage:Destroy() end); state.editableImage = nil end
        if state.editableMesh then pcall(function() state.editableMesh:Destroy() end); state.editableMesh = nil end
        state.vTop, state.vBot, state.colorIds = {}, {}, {}
        purgeOrphanRibbons(nil, state.trailPart)
    end

    local function destroyWorldTrail()
        if state.trailPart then pcall(function() state.trailPart:Destroy() end); state.trailPart = nil end
        state.trailObj = nil
        purgeOrphanRibbons(state.meshPart, nil)
    end

    local function buildEditableMeshRig()
        destroyMeshRig()
        destroyWorldTrail()
        local ok, em = pcall(function() return AssetService:CreateEditableMesh() end)
        if not ok or not em then return false end

        local dMin1 = em:AddVertex(Vector3.new(-90, -60, -90))
        local dMin2 = em:AddVertex(Vector3.new(-90, -60, -90))
        local dMin3 = em:AddVertex(Vector3.new(-90, -60, -90))
        local dMax1 = em:AddVertex(Vector3.new(90, 60, 90))
        local dMax2 = em:AddVertex(Vector3.new(90, 60, 90))
        local dMax3 = em:AddVertex(Vector3.new(90, 60, 90))
        em:AddTriangle(dMin1, dMin2, dMin3)
        em:AddTriangle(dMax1, dMax2, dMax3)

        local uvTop, uvBot = {}, {}
        local vTop, vBot, colorIds = {}, {}, {}
        for i = 1, SEGMENTS + 1 do
            local u = (i - 1) / SEGMENTS
            local col = sampleColor(u)
            local alpha = config.AutoClose and (1 - math.clamp((u - 0.7) / 0.3, 0, 1)) or (1 - u)
            vTop[i] = em:AddVertex(state.localPos + Vector3.new(0, 1, 0))
            vBot[i] = em:AddVertex(state.localPos + Vector3.new(0, -1, 0))
            uvTop[i] = em:AddUV(Vector2.new(0, u))
            uvBot[i] = em:AddUV(Vector2.new(1, u))
            colorIds[i] = em:AddColor(col, alpha)
        end

        for i = 1, SEGMENTS do
            local f1 = em:AddTriangle(vTop[i], vBot[i], vTop[i + 1])
            em:SetFaceUVs(f1, { uvTop[i], uvBot[i], uvTop[i + 1] })
            em:SetFaceColors(f1, { colorIds[i], colorIds[i], colorIds[i + 1] })
            local f2 = em:AddTriangle(vBot[i], vBot[i + 1], vTop[i + 1])
            em:SetFaceUVs(f2, { uvBot[i], uvBot[i + 1], uvTop[i + 1] })
            em:SetFaceColors(f2, { colorIds[i], colorIds[i + 1], colorIds[i + 1] })
        end

        local okMp, mp = pcall(function() return AssetService:CreateMeshPartAsync(Content.fromObject(em)) end)
        if not okMp or not mp then
            pcall(function() em:Destroy() end)
            return false
        end

        mp.Name = "AngelV4_Ruban"
        mp:SetAttribute("RubanOwned", true)
        mp.Anchored = true
        mp.CanCollide = false
        mp.CanQuery = false
        mp.CanTouch = false
        mp.CastShadow = false
        mp.DoubleSided = true
        mp.RenderFidelity = Enum.RenderFidelity.Precise
        mp.Color = Color3.fromRGB(255, 239, 121)
        mp.Transparency = 0

        local sa = Instance.new("SurfaceAppearance")
        sa.Name = "RibbonAppearance"
        sa.AlphaMode = Enum.AlphaMode.Transparency
        bakeRibbonTextureToSurface(sa)
        sa.Parent = mp

        state.editableMesh = em
        state.meshPart = mp
        state.surfaceApp = sa
        state.vTop, state.vBot, state.colorIds = vTop, vBot, colorIds
        fetchRealAlphaProfileAsync()
        return true
    end

    local function buildExactTrailPartFallback()
        local part = Instance.new("Part")
        part.Name = "TrailPart"
        part.Size = Vector3.new(1, 1, 1)
        part.Color = Color3.fromRGB(163, 162, 165)
        part.Material = Enum.Material.Plastic
        part.Transparency = 1
        part.Anchored = true
        part.CanCollide = false
        part.CanQuery = false
        part.CanTouch = false
        part.CastShadow = false

        local at0 = Instance.new("Attachment")
        at0.Name = "At0"
        at0.Position = Vector3.new(0, -1, 0)
        at0.Parent = part

        local at1 = Instance.new("Attachment")
        at1.Name = "At1"
        at1.Position = Vector3.new(0, 1, 0)
        at1.Parent = part

        local trail = Instance.new("Trail")
        trail.Name = "Trail"
        trail.Attachment0 = at0
        trail.Attachment1 = at1
        trail.Texture = style.Texture
        trail.TextureLength = 1
        trail.TextureMode = Enum.TextureMode.Stretch
        trail.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 239, 121)),
            ColorSequenceKeypoint.new(0.783737063407898, Color3.fromRGB(255, 138, 54)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 121, 43)),
        })
        trail.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1),
        })
        trail.WidthScale = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(1, 1),
        })
        trail.FaceCamera = true
        trail.Lifetime = 0.5
        trail.LightEmission = 0.5
        trail.LightInfluence = 0
        trail.Brightness = 2
        trail.MinLength = 0.05
        trail.MaxLength = 0
        trail.Enabled = false
        trail.Parent = part
        return part
    end

    local function applyWorldTrailProps()
        if not state.trailObj then return end
        local tr = state.trailObj
        tr.Lifetime = getEffectiveSeconds()
        tr.MaxLength = 0
        tr.MinLength = 0.05
        if config.AutoClose then
            tr.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(0.7, 0),
                NumberSequenceKeypoint.new(1, 1),
            })
        else
            tr.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(1, 1),
            })
        end
    end

    local function buildWorldTrail()
        destroyMeshRig()
        destroyWorldTrail()

        local fx = ReplicatedStorage:FindFirstChild("FX")
        local race = fx and fx:FindFirstChild("RaceAwakenings")
        local skypiean = race and race:FindFirstChild("Skypiean")
        local tpl = skypiean and skypiean:FindFirstChild("TrailPart")

        local part = tpl and tpl:Clone() or buildExactTrailPartFallback()
        part.Name = "AngelV4_Ruban"
        part:SetAttribute("RubanOwned", true)
        part.Anchored = true
        part.CanCollide = false
        part.CanQuery = false
        part.CanTouch = false
        part.Transparency = 1

        local root = getRoot()
        if root then
            part.CFrame = CFrame.new(root.Position + state.localPos)
        end

        state.trailPart = part
        state.trailObj = part:FindFirstChild("Trail") or part:FindFirstChildOfClass("Trail")
        applyWorldTrailProps()
        if state.trailObj then state.trailObj.Enabled = false end
        part.Parent = getWorldOrigin()
    end

    local function rebuildActiveRig()
        if state.destroyed or not config.Enabled then return end
        purgeOrphanRibbons()
        if config.BodyFollow then
            if not buildEditableMeshRig() then
                config.BodyFollow = false
                buildWorldTrail()
            end
        else
            buildWorldTrail()
        end
        local fx = ReplicatedStorage:FindFirstChild("FX")
        local race = fx and fx:FindFirstChild("RaceAwakenings")
        local skypiean = race and race:FindFirstChild("Skypiean")
        local cached = skypiean and skypiean:FindFirstChild("TrailPart")
        if cached then
            state.realSynced = true
            syncFromTemplate(cached)
        else
            fetchRealTemplateAsync()
        end
    end

    local function setVisible(visible)
        if config.BodyFollow and state.meshPart then
            local targetParent = visible and getWorldOrigin() or nil
            if state.meshPart.Parent ~= targetParent then
                state.meshPart.Parent = targetParent
            end
        elseif state.trailObj then
            if state.trailObj.Enabled ~= visible then
                state.trailObj.Enabled = visible
                if not visible and not config.Enabled then
                    pcall(function() state.trailObj:Clear() end)
                end
            end
        end
    end

    local function updateFollowNodes(rootPos, dt)
        local nodes = state.followNodes
        if #nodes ~= SEGMENTS + 1 or (rootPos - nodes[1]).Magnitude > 80 or not config.FollowElastic then
            for i = 1, SEGMENTS + 1 do
                nodes[i] = rootPos
            end
            return
        end
        nodes[1] = rootPos
        for i = 2, SEGMENTS + 1 do
            local u = (i - 1) / SEGMENTS
            local rate = 95 - 55 * u
            local nextPos = nodes[i]:Lerp(rootPos, 1 - math.exp(-dt * rate))
            local delta = nextPos - rootPos
            local maxLag = 14 * u
            if delta.Magnitude > maxLag and maxLag > 0 then
                nextPos = rootPos + delta.Unit * maxLag
            end
            nodes[i] = nextPos
        end
    end

    local function updateEditableMeshRibbon(rootPos, headPos, dt)
        local em = state.editableMesh
        if not em then return end

        updateFollowNodes(rootPos, dt)
        local activeCount = getActiveSampleCount()
        samplePoints[1] = headPos
        for i = 1, SEGMENTS do
            local frac = i / SEGMENTS
            local sampleIdx = 1 + frac * (activeCount - 1) + state.simAccum
            samplePoints[i + 1] = sampleHistoryAt(sampleIdx) + (state.followNodes[i + 1] - rootPos)
        end

        local cam = workspace.CurrentCamera
        local camLocal = cam and (cam.CFrame.Position - rootPos) or Vector3.new(0, 30, 30)
        local halfWidth = style.Width * 0.5

        for i = 1, SEGMENTS + 1 do
            local p = samplePoints[i]
            local pPrev = samplePoints[math.max(1, i - 1)]
            local pNext = samplePoints[math.min(SEGMENTS + 1, i + 1)]
            local dir = pNext - pPrev
            dir = (dir.Magnitude < 1e-4) and Vector3.xAxis or dir.Unit
            local toCam = camLocal - p
            toCam = (toCam.Magnitude < 1e-4) and Vector3.yAxis or toCam.Unit
            local side = dir:Cross(toCam)
            if side.Magnitude < 1e-4 then side = dir:Cross(Vector3.yAxis) end
            if side.Magnitude < 1e-4 then side = Vector3.zAxis end
            side = side.Unit * halfWidth

            local u = (i - 1) / SEGMENTS
            local tailTaper = config.AutoClose
                and (1 - math.clamp((u - 0.68) / 0.32, 0, 0.94))
                or (1 - u * 0.94)
            local headTaper = math.clamp(u / 0.04, 0.35, 1.0)
            local scaledSide = side * (tailTaper * headTaper)

            em:SetPosition(state.vTop[i], p + scaledSide)
            em:SetPosition(state.vBot[i], p - scaledSide)
        end
    end

    local function stepRibbon(dt)
        if not config.Enabled or state.destroyed then
            setVisible(false)
            return
        end

        local now = os.clock()
        if now - lastScan >= 0.25 then
            lastScan = now
            scanAndMuteGameTrails()
        end

        local root, hum, char = getRoot()
        if not root or not hum or hum.Health <= 0 then
            setVisible(false)
            return
        end

        if config.OnlyV4 and not isV4Active(char) then
            setVisible(false)
            return
        end

        local v41 = math.clamp(dt * 60, 0.02, 4)
        state.simAccum = state.simAccum + v41 * config.Speed
        local substeps = 0
        while state.simAccum >= 1.0 and substeps < 32 do
            state.simAccum -= 1.0
            stepSimulationOnce()
            substeps += 1
        end
        if state.simAccum >= 1.0 then
            state.simAccum = state.simAccum % 1.0
        end

        local headPos = state.prevPos:Lerp(state.localPos, state.simAccum)
        if config.BodyFollow then
            if not state.meshPart or not state.editableMesh then
                rebuildActiveRig()
                if not state.meshPart then return end
            end
            state.meshPart.CFrame = CFrame.new(root.Position)
            updateEditableMeshRibbon(root.Position, headPos, dt)
            setVisible(true)
        else
            if not state.trailPart or not state.trailPart.Parent then
                buildWorldTrail()
                if not state.trailPart then return end
            end
            state.trailPart.CFrame = CFrame.new(root.Position + headPos)
            setVisible(true)
        end
    end

    local function start()
        if state.running then return end
        state.running = true
        state.destroyed = false
        prewarmHistory()
        rebuildActiveRig()
        scanAndMuteGameTrails()

        local wo = workspace:FindFirstChild("_WorldOrigin")
        if wo then
            table.insert(state.connections, wo.ChildAdded:Connect(function(child)
                task.defer(function() tryMuteGameTrailPart(child) end)
            end))
        end
        table.insert(state.connections, workspace.ChildAdded:Connect(function(child)
            if child.Name == "_WorldOrigin" then
                table.insert(state.connections, child.ChildAdded:Connect(function(sub)
                    task.defer(function() tryMuteGameTrailPart(sub) end)
                end))
            end
        end))
        table.insert(state.connections, RunService.RenderStepped:Connect(stepRibbon))
        if lp then
            table.insert(state.connections, lp.CharacterAdded:Connect(function()
                task.wait(0.5)
                if state.running and not state.destroyed then
                    rebuildActiveRig()
                    scanAndMuteGameTrails()
                end
            end))
        end
    end

    local function stop()
        state.running = false
        unmuteAllGameTrails()
        for _, conn in ipairs(state.connections) do
            pcall(function() conn:Disconnect() end)
        end
        state.connections = {}
        destroyMeshRig()
        destroyWorldTrail()
        purgeOrphanRibbons()
    end

    local module = {}

    function module:SetEnabled(v)
        config.Enabled = (v and true) or false
        if config.Enabled then start() else stop() end
    end

    function module:IsEnabled() return config.Enabled end

    function module:SetActivationMode(mode)
        config.OnlyV4 = (tostring(mode) ~= "Always")
    end

    function module:GetActivationMode()
        return config.OnlyV4 and "In V4" or "Always"
    end

    function module:SetRenderMode(mode)
        local m = tostring(mode)
        if m == "Elastique" then
            config.BodyFollow = true
            config.FollowElastic = true
        elseif m == "Fixe" then
            config.BodyFollow = true
            config.FollowElastic = false
        else
            config.BodyFollow = false
        end
        state.followNodes = {}
        if state.running then rebuildActiveRig() end
    end

    function module:GetRenderMode()
        if not config.BodyFollow then return "Trail" end
        return config.FollowElastic and "Elastique" or "Fixe"
    end

    function module:SetSpeed(v)
        config.Speed = math.clamp(tonumber(v) or 3.0, 0.1, 15.0)
        if not config.BodyFollow then applyWorldTrailProps() end
    end

    function module:GetSpeed() return config.Speed end
    function module:GetConfig() return config end

    function module:Destroy()
        state.destroyed = true
        stop()
        if GENV.Ruban == module then GENV.Ruban = nil end
    end

    GENV.Ruban = module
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
                StudsOffsetWorldSpace = bbg.StudsOffsetWorldSpace,
                Size = bbg.Size,
            }
        end
        local orig = originalBillboardOffsets[bbg]
        local compFactor = (config.Enabled and config.Resolution > 0) and (1 / config.Resolution) or 1.0

        pcall(function()
            bbg.StudsOffset = V3(orig.StudsOffset.X, orig.StudsOffset.Y * compFactor, orig.StudsOffset.Z)
            bbg.StudsOffsetWorldSpace = V3(orig.StudsOffsetWorldSpace.X, orig.StudsOffsetWorldSpace.Y * compFactor, orig.StudsOffsetWorldSpace.Z)
            bbg.Size = UDim2_new(orig.Size.X.Scale, orig.Size.X.Offset, orig.Size.Y.Scale * compFactor, mFloor(orig.Size.Y.Offset * compFactor))
        end)
    end

    local function restoreBillboard(bbg)
        if not bbg:IsA("BillboardGui") then return end
        if originalBillboardOffsets[bbg] then
            pcall(function()
                bbg.StudsOffset = originalBillboardOffsets[bbg].StudsOffset
                bbg.StudsOffsetWorldSpace = originalBillboardOffsets[bbg].StudsOffsetWorldSpace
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

    local Lighting   = game:GetService("Lighting")
    local RunService = game:GetService("RunService")
    local Workspace  = game:GetService("Workspace")
    local LocalPlayer = game:GetService("Players").LocalPlayer

    local module = {}

    local config = {
        Mode   = "Off",
        FpsCap = true,
    }

    local NO_GFX_TEXTURE = "rbxassetid://84308155859778"

    local noGfxConnections = {}
    local noGfxModifiedObjects = {}
    local hotbarIconsOriginals = {}

    local function applyFPSCap(target)
        if type(setfpscap) == "function" then
            pcall(setfpscap, target)
        elseif type(set_fps_cap) == "function" then
            pcall(set_fps_cap, target)
        end
    end

    local originalLightingSettings = {
        GlobalShadows = Lighting.GlobalShadows,
    }

    local function applyGraphicOptimizations(enable)
        if enable then
            if config.FpsCap then applyFPSCap(400) end
            pcall(function() Lighting.GlobalShadows = false end)
            pcall(function() Workspace.Terrain.Decoration = false end)
            for _, effect in ipairs(Lighting:GetChildren()) do
                if effect:IsA("DepthOfFieldEffect") or effect:IsA("SunRaysEffect") or effect:IsA("BlurEffect") then
                    effect.Enabled = false
                elseif effect:IsA("Atmosphere") then
                    pcall(function() effect.Density = 0 end)
                end
            end
        else
            pcall(function() Lighting.GlobalShadows = originalLightingSettings.GlobalShadows end)
            pcall(function() Workspace.Terrain.Decoration = true end)
            for _, effect in ipairs(Lighting:GetChildren()) do
                if effect:IsA("DepthOfFieldEffect") or effect:IsA("SunRaysEffect") or effect:IsA("BlurEffect") then
                    effect.Enabled = true
                end
            end
        end
    end

    local function restoreNoGfx()
        for obj, data in pairs(noGfxModifiedObjects) do
            pcall(function()
                if data.Texture ~= nil then obj.Texture = data.Texture end
                if data.Enabled ~= nil then obj.Enabled = data.Enabled end
            end)
        end
        noGfxModifiedObjects = {}

        for iconLabel, oldImage in pairs(hotbarIconsOriginals) do
            pcall(function() iconLabel.Image = oldImage or "" end)
        end
        hotbarIconsOriginals = {}

        if noGfxConnections.DescendantAdded then
            noGfxConnections.DescendantAdded:Disconnect()
            noGfxConnections.DescendantAdded = nil
        end
        if noGfxConnections.HotbarChildAdded then
            noGfxConnections.HotbarChildAdded:Disconnect()
            noGfxConnections.HotbarChildAdded = nil
        end

        applyGraphicOptimizations(false)
    end

    local function processObject(inst)
        if inst.Name == "AngelV4_Ruban" or inst:GetAttribute("RubanOwned") == true then return end
        local p = inst.Parent
        if p and (p.Name == "AngelV4_Ruban" or p:GetAttribute("RubanOwned") == true) then return end

        local className = inst.ClassName
        if className == "Beam" or className == "Trail" then
            if not noGfxModifiedObjects[inst] then
                noGfxModifiedObjects[inst] = {Texture = inst.Texture}
                inst.Texture = NO_GFX_TEXTURE
            end
        elseif className == "ParticleEmitter" then
            if not noGfxModifiedObjects[inst] then
                noGfxModifiedObjects[inst] = {Texture = inst.Texture, Enabled = inst.Enabled}
                inst.Texture = ""
                inst.Enabled = false
            end
        end
    end

    local function sweepWorld()
        task.spawn(function()
            local descendants = Workspace:GetDescendants()
            for i = 1, #descendants do
                local inst = descendants[i]
                if not inst:IsA("Terrain") and not inst:IsA("Camera") then
                    processObject(inst)
                end
                if i % 100 == 0 then RunService.Heartbeat:Wait() end
            end
        end)
        noGfxConnections.DescendantAdded = Workspace.DescendantAdded:Connect(processObject)
    end

    -- V2 only: the hotbar thumbnails become the blank sprite, same as the
    -- standalone mod. V1 leaves the UI untouched.
    local function bindHotbar()
        task.spawn(function()
            local playerGui = LocalPlayer:WaitForChild("PlayerGui", 20)
            local backpack  = playerGui and playerGui:WaitForChild("Backpack", 20)
            local hotbar    = backpack and backpack:WaitForChild("Hotbar", 20)
            local container = hotbar and hotbar:WaitForChild("Container", 20)
            if not container then return end

            local function updateHotbarIconSilent()
                for _, slot in ipairs(container:GetChildren()) do
                    local iconLabel = slot:FindFirstChild("Icon")
                        or slot:FindFirstChild("Image")
                        or slot:FindFirstChildOfClass("ImageLabel")
                    if iconLabel and iconLabel:IsA("ImageLabel") then
                        if not hotbarIconsOriginals[iconLabel] then
                            hotbarIconsOriginals[iconLabel] = iconLabel.Image
                        end
                        iconLabel.Image = NO_GFX_TEXTURE
                        iconLabel.ImageColor3 = Color3.fromRGB(255, 255, 255)
                    end
                end
            end

            updateHotbarIconSilent()
            noGfxConnections.HotbarChildAdded = container.ChildAdded:Connect(function()
                task.defer(updateHotbarIconSilent)
            end)
        end)
    end

    local function startNoGfxV1()
        restoreNoGfx()
        applyGraphicOptimizations(true)
        sweepWorld()
    end

    local function startNoGfxV2()
        restoreNoGfx()
        applyGraphicOptimizations(true)
        sweepWorld()
        bindHotbar()
    end

    function module:SetMode(mode)
        if mode ~= "V1" and mode ~= "V2" then mode = "Off" end
        if mode == config.Mode then return end
        config.Mode = mode
        restoreNoGfx()
        if mode == "V1" then
            startNoGfxV1()
        elseif mode == "V2" then
            startNoGfxV2()
        end
    end

    function module:GetMode() return config.Mode end
    function module:GetConfig() return config end

    getgenv().NoGfx = module

end


do

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")
local Lighting          = game:GetService("Lighting")
local RunService        = game:GetService("RunService")
local Players           = game:GetService("Players")

local module = {}

local config = {
    Enabled            = false,
    HideRing           = true,   -- le rond au sol
    HideCrows          = true,   -- les oiseaux
    HideBursts         = true,   -- les explosions de plumes
    RemoveDarkGradient = true,   -- le voile sombre
    RemoveScreenTint   = true,   -- le ColorCorrection rouge
    MuteSounds         = true,   -- PortalLoop / CrowWingFlap
    FreezeTransform    = true,   -- l'animation de transformation
    SpeedSkillAnims    = true,   -- accelere les anims de skill
    SkillAnimSpeed     = 1.5,    -- multiplicateur applique
    RingTransparency   = 1,
}

local BURST_NAMES = {
    FeatherSpawn = true,
    FeatherHitEffect = true,
    GhoulProjectile = true,
}

local AURA_SOUNDS = {
    PortalLoop = true,
    CrowWingFlap = true,
    WingFlaps = true,
}

-- weak keys: quand le jeu detruit un effet, l'entree part toute seule
local tracked = {
    rings  = setmetatable({}, { __mode = "k" }),
    crows  = setmetatable({}, { __mode = "k" }),
    bursts = setmetatable({}, { __mode = "k" }),
    darks  = setmetatable({}, { __mode = "k" }),
    sounds = setmetatable({}, { __mode = "k" }),
}
local originals = setmetatable({}, { __mode = "k" })

local hiddenFolder
local function hidden()
    if hiddenFolder and hiddenFolder.Parent then return hiddenFolder end
    hiddenFolder = ReplicatedStorage:FindFirstChild("GhoulCleanerHidden")
    if not hiddenFolder then
        hiddenFolder = Instance.new("Folder")
        hiddenFolder.Name = "GhoulCleanerHidden"
        hiddenFolder.Parent = ReplicatedStorage
    end
    return hiddenFolder
end

local function remember(inst, prop, value)
    local bag = originals[inst]
    if not bag then
        bag = {}
        originals[inst] = bag
    end
    if bag[prop] == nil then
        bag[prop] = value
    end
end

local function original(inst, prop, fallback)
    local bag = originals[inst]
    if bag and bag[prop] ~= nil then return bag[prop] end
    return fallback
end

local function forget(inst)
    originals[inst] = nil
end

-- ---------------------------------------------------------------- detection

-- le rond : part large portant Smoke + Blobs. le nom "Plane" sert de secours
-- quand le module clone le template avant d'attacher ses emitters.
local function looksLikeRing(part)
    if not part:IsA("BasePart") then return false end
    if part.Name == "Plane" then return true end
    return part:FindFirstChild("Smoke") ~= nil
        and part:FindFirstChild("Blobs") ~= nil
end

local function looksLikeCrow(model)
    return model:IsA("Model")
        and model:FindFirstChild("Root") ~= nil
        and model:FindFirstChild("Left Wing") ~= nil
end

-- ------------------------------------------------------------------- hiding

local function hidePart(part)
    remember(part, "Transparency", part.Transparency)
    remember(part, "CastShadow", part.CastShadow)
    part.Transparency = config.RingTransparency
    part.CastShadow = false

    for _, desc in ipairs(part:GetDescendants()) do
        if desc:IsA("ParticleEmitter") then
            remember(desc, "Enabled", desc.Enabled)
            remember(desc, "Rate", desc.Rate)
            desc.Enabled = false
            desc.Rate = 0
        elseif desc:IsA("Beam") or desc:IsA("Trail") then
            remember(desc, "Enabled", desc.Enabled)
            desc.Enabled = false
        elseif desc:IsA("Light") then
            remember(desc, "Enabled", desc.Enabled)
            desc.Enabled = false
        end
    end
end

-- le module d'effet remet Transparency=0 et Enabled=true a chaque frame :
-- une passe de maintien est obligatoire, sinon le rond revient tout seul
local function enforceRing(ring)
    if ring.Transparency ~= config.RingTransparency then
        ring.Transparency = config.RingTransparency
    end
    if ring.CastShadow then
        ring.CastShadow = false
    end
    for _, desc in ipairs(ring:GetDescendants()) do
        if desc:IsA("ParticleEmitter") then
            if desc.Enabled then desc.Enabled = false end
            if desc.Rate ~= 0 then desc.Rate = 0 end
        end
    end
end

local function restore(inst)
    local bag = originals[inst]
    if not bag then return end
    pcall(function()
        if bag.Transparency ~= nil then inst.Transparency = bag.Transparency end
        if bag.CastShadow ~= nil then inst.CastShadow = bag.CastShadow end
        if bag.Enabled ~= nil then inst.Enabled = bag.Enabled end
        if bag.Rate ~= nil then inst.Rate = bag.Rate end
        if bag.Volume ~= nil then inst.Volume = bag.Volume end
    end)
    for _, desc in ipairs(inst:GetDescendants()) do
        local childBag = originals[desc]
        if childBag then
            pcall(function()
                if childBag.Enabled ~= nil then desc.Enabled = childBag.Enabled end
                if childBag.Rate ~= nil then desc.Rate = childBag.Rate end
                if childBag.Volume ~= nil then desc.Volume = childBag.Volume end
            end)
            forget(desc)
        end
    end
    forget(inst)
end

-- --------------------------------------------------------------- registering

local function registerRing(part)
    if tracked.rings[part] then return end
    tracked.rings[part] = true
    if config.Enabled and config.HideRing then
        hidePart(part)
        enforceRing(part)
    end
end

local function registerCrow(model)
    if tracked.crows[model] then return end
    tracked.crows[model] = true
    if config.Enabled and config.HideCrows then
        model.Parent = hidden()
    end
end

local function registerBurst(part)
    if tracked.bursts[part] then return end
    tracked.bursts[part] = true
    if config.Enabled and config.HideBursts then
        part.Parent = hidden()
    end
end

local function registerDark(inst)
    if tracked.darks[inst] then return end
    tracked.darks[inst] = true
    if config.Enabled and config.RemoveDarkGradient then
        if inst:IsA("ScreenGui") then
            remember(inst, "Enabled", inst.Enabled)
            inst.Enabled = false
        elseif inst:IsA("LayerCollector") then
            remember(inst, "Enabled", inst.Enabled)
            inst.Enabled = false
        else
            inst.Parent = hidden()
        end
    end
end

local function registerSound(sound)
    if tracked.sounds[sound] then return end
    tracked.sounds[sound] = true
    if config.Enabled and config.MuteSounds then
        remember(sound, "Volume", sound.Volume)
        sound.Volume = 0
    end
end

local function handle(inst)
    if looksLikeRing(inst) then
        registerRing(inst)
        return
    end
    if looksLikeCrow(inst) then
        registerCrow(inst)
        return
    end
    if BURST_NAMES[inst.Name] then
        registerBurst(inst)
        return
    end
    if inst.Name:find("Dark.Gradient", 1, true) then
        registerDark(inst)
        return
    end
    if inst:IsA("Sound") and AURA_SOUNDS[inst.Name] then
        registerSound(inst)
    end
end

-- --------------------------------------------------------------- containers

-- les connexions sont gardees : re-hook sur un _WorldOrigin recree ne doit pas
-- empiler les listeners (chaque spawn d'aura en fabrique un nouveau)
local worldConnections = {}

local function unhookWorld()
    for _, connection in ipairs(worldConnections) do
        pcall(function() connection:Disconnect() end)
    end
    table.clear(worldConnections)
end

local worldConnection
local function hookWorld(origin)
    if not origin or not origin.Parent then return end
    unhookWorld()

    local function scan(inst)
        if looksLikeRing(inst) or looksLikeCrow(inst) or BURST_NAMES[inst.Name]
            or inst.Name:find("Dark.Gradient", 1, true)
            or (inst:IsA("Sound") and AURA_SOUNDS[inst.Name]) then
            handle(inst)
        end
    end

    for _, child in ipairs(origin:GetChildren()) do
        scan(child)
    end

    worldConnections[#worldConnections + 1] = origin.ChildAdded:Connect(scan)
    -- le rond peut arriver emboite dans un Model (le module clone puis reparente)
    worldConnections[#worldConnections + 1] = origin.DescendantAdded:Connect(function(desc)
        if desc:IsA("Sound") and AURA_SOUNDS[desc.Name] then
            registerSound(desc)
        elseif desc:IsA("BasePart") or desc:IsA("Model") then
            scan(desc)
        end
    end)
end

local function attachWorld()
    local origin = Workspace:FindFirstChild("_WorldOrigin")
    if origin then
        hookWorld(origin)
    end
end

if worldConnection then worldConnection:Disconnect() end
worldConnection = Workspace.ChildAdded:Connect(function(child)
    if child.Name == "_WorldOrigin" then
        hookWorld(child)
    end
end)

attachWorld()

-- ------------------------------------------------------------- animations

-- l'awakening joue une animation de transformation. on l'attrape sur
-- Animator.AnimationPlayed et on la coupe net ; les anims de mouvement
-- (idle/walk/run/tool) ne matchent pas les motifs, elles passent.
local ANIM_PATTERNS = { "ghoul", "awaken", "transform", "racev4", "race v4", "v4" }

-- anims de skill : on ne les coupe pas, on les accelere. le lock d'animation
-- dure moins longtemps, le combat repond plus vite
local SKILL_PATTERNS = {
    "m1", "m2", "attack", "slash", "punch", "kick", "skill", "grab",
    "pull", "lifesteal", "tentacle", "crow", "ghoul",
}

-- anims de base du personnage : jamais touchees, ni coupees ni accelerees
local CORE_MOVEMENT = {
    idle = true, walk = true, run = true, jump = true, fall = true,
    climb = true, swim = true, swimidle = true, sit = true,
    toolnone = true, toolslash = true, toollunge = true, strafe = true,
}

local anims = {
    seen        = {},   -- [Animation] = { name, id, blocked }
    order       = {},   -- ordre d'apparition pour l'UI
    blocked     = {},   -- [name] = true, persiste entre sessions
    animator    = nil,
    connections = {},
}

local function matchesPattern(name)
    if type(name) ~= "string" or name == "" then return false end
    local lower = string.lower(name)
    for _, pattern in ipairs(ANIM_PATTERNS) do
        if string.find(lower, pattern, 1, true) then return true end
    end
    return false
end

local function shouldBlock(entry)
    if not entry then return false end
    -- choix manuel dans le menu : il passe avant tout le reste
    if entry.blocked ~= nil then return entry.blocked end
    if anims.blocked[entry.name] then return true end
    return config.Enabled and config.FreezeTransform and matchesPattern(entry.name)
end

local function isCoreMovement(name)
    if type(name) ~= "string" then return false end
    return CORE_MOVEMENT[string.lower(name)] == true
end

local function matchesSkill(name)
    if type(name) ~= "string" or name == "" then return false end
    local lower = string.lower(name)
    for _, pattern in ipairs(SKILL_PATTERNS) do
        if string.find(lower, pattern, 1, true) then return true end
    end
    return false
end

local function shouldSpeed(entry)
    if not entry then return false end
    if not config.Enabled or not config.SpeedSkillAnims then return false end
    if isCoreMovement(entry.name) then return false end
    if config.FreezeTransform and matchesPattern(entry.name) then return false end
    return matchesSkill(entry.name)
end

local function rememberAnim(anim)
    local entry = anims.seen[anim]
    local name = anim.Name
    if type(name) ~= "string" or name == "" then
        name = anim.AnimationId
    end
    if not entry then
        entry = { name = name, id = anim.AnimationId }
        anims.seen[anim] = entry
        anims.order[#anims.order + 1] = anim
    else
        entry.name = name
        entry.id = anim.AnimationId
    end
    return entry
end

local function stopTrack(track)
    pcall(function() track:Stop(0) end)
end

local animRefreshQueued = false
local function queueAnimRefresh()
    if animRefreshQueued then return end
    animRefreshQueued = true
    task.delay(0.4, function()
        animRefreshQueued = false
        if module.RefreshAnims then module:RefreshAnims() end
    end)
end

local function onAnimationPlayed(track)
    local anim = track.Animation
    if not anim then return end
    local entry = rememberAnim(anim)
    if shouldBlock(entry) then
        stopTrack(track)
    elseif shouldSpeed(entry) then
        pcall(function() track:AdjustSpeed(config.SkillAnimSpeed) end)
    end
    queueAnimRefresh()
end

local function applyAnimSpeeds(multiplier)
    local animator = anims.animator
    if not animator then return end
    local ok, tracks = pcall(function() return animator:GetPlayingAnimationTracks() end)
    if not ok or not tracks then return end
    for _, track in ipairs(tracks) do
        local anim = track.Animation
        if anim then
            local entry = rememberAnim(anim)
            if matchesSkill(entry.name) then
                local speed = multiplier or config.SkillAnimSpeed
                pcall(function() track:AdjustSpeed(speed) end)
            end
        end
    end
end

local function stripCurrent()
    local animator = anims.animator
    if not animator then return end
    local ok, tracks = pcall(function() return animator:GetPlayingAnimationTracks() end)
    if not ok or not tracks then return end
    for _, track in ipairs(tracks) do
        local anim = track.Animation
        if anim then
            local entry = rememberAnim(anim)
            if shouldBlock(entry) then
                stopTrack(track)
            elseif shouldSpeed(entry) then
                pcall(function() track:AdjustSpeed(config.SkillAnimSpeed) end)
            end
        end
    end
end

local function bindCharacter(character)
    if not character then return end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
        or character:WaitForChild("Humanoid", 8)
    if not humanoid then return end

    local animator = humanoid:FindFirstChildOfClass("Animator")
        or humanoid:WaitForChild("Animator", 8)
    if not animator or animator == anims.animator then return end

    anims.animator = animator
    anims.connections[#anims.connections + 1] = animator.AnimationPlayed:Connect(onAnimationPlayed)
    task.defer(stripCurrent)
end

local function watchCharacter()
    local player = Players.LocalPlayer
    if not player then return end
    anims.connections[#anims.connections + 1] = player.CharacterAdded:Connect(function(character)
        task.spawn(bindCharacter, character)
    end)
    if player.Character then
        task.spawn(bindCharacter, player.Character)
    end
end

watchCharacter()

-- ----------------------------------------------------------------- runtime

local renderConnection
local function startRender()
    if renderConnection then return end
    renderConnection = RunService.RenderStepped:Connect(function()
        if not config.Enabled or not config.HideRing then return end
        for ring in pairs(tracked.rings) do
            if ring.Parent then
                enforceRing(ring)
            else
                tracked.rings[ring] = nil
            end
        end
    end)
end

local function stopRender()
    if renderConnection then
        renderConnection:Disconnect()
        renderConnection = nil
    end
end

local loopThread
local function startLoop()
    if loopThread then return end
    loopThread = task.spawn(function()
        while config.Enabled do
            task.wait(0.5)
            if not config.Enabled then break end

            if config.RemoveScreenTint then
                for _, inst in ipairs(Lighting:GetChildren()) do
                    if inst:IsA("ColorCorrectionEffect") then
                        local tint = inst.TintColor
                        if tint and (tint.R - tint.G) > 0.45 and inst.Saturation < -0.05 then
                            pcall(function() inst:Destroy() end)
                        end
                    end
                end
            end

            if config.MuteSounds then
                for sound in pairs(tracked.sounds) do
                    if sound.Parent then
                        if sound.Volume ~= 0 then sound.Volume = 0 end
                    else
                        tracked.sounds[sound] = nil
                    end
                end
            end

            if config.HideCrows then
                for crow in pairs(tracked.crows) do
                    if crow.Parent and crow.Parent ~= hidden() then
                        crow.Parent = hidden()
                    end
                end
            end

            if config.HideBursts then
                for burst in pairs(tracked.bursts) do
                    if burst.Parent and burst.Parent ~= hidden() then
                        burst.Parent = hidden()
                    end
                end
            end
        end
        loopThread = nil
    end)
end

local function stopLoop()
    if loopThread then
        pcall(function() task.cancel(loopThread) end)
        loopThread = nil
    end
end

-- --------------------------------------------------------------------- api

function module:Apply()
    if not config.Enabled then return end
    for ring in pairs(tracked.rings) do
        if ring.Parent then
            hidePart(ring)
            enforceRing(ring)
        end
    end
    for crow in pairs(tracked.crows) do
        if crow.Parent and config.HideCrows then crow.Parent = hidden() end
    end
    for burst in pairs(tracked.bursts) do
        if burst.Parent and config.HideBursts then burst.Parent = hidden() end
    end
    for dark in pairs(tracked.darks) do
        if config.RemoveDarkGradient then registerDark(dark) end
    end
    for sound in pairs(tracked.sounds) do
        if sound.Parent and config.MuteSounds then
            remember(sound, "Volume", sound.Volume)
            sound.Volume = 0
        end
    end
    startRender()
end

function module:SetEnabled(val)
    config.Enabled = (val and true) or false
    if config.Enabled then
        attachWorld()
        self:Apply()
        startLoop()
        startRender()
        if config.FreezeTransform then
            task.defer(stripCurrent)
        end
    else
        stopRender()
        stopLoop()

        for ring in pairs(tracked.rings) do
            if ring.Parent then restore(ring) end
        end
        for crow in pairs(tracked.crows) do
            if crow.Parent == hidden() then
                local origin = Workspace:FindFirstChild("_WorldOrigin")
                if origin then crow.Parent = origin end
            end
        end
        for burst in pairs(tracked.bursts) do
            if burst.Parent == hidden() then
                local origin = Workspace:FindFirstChild("_WorldOrigin")
                if origin then burst.Parent = origin end
            end
        end
        for dark in pairs(tracked.darks) do
            if dark.Parent == hidden() then
                local origin = Workspace:FindFirstChild("_WorldOrigin")
                if origin then dark.Parent = origin end
            elseif dark:IsA("LayerCollector") then
                restore(dark)
            end
        end
        for sound in pairs(tracked.sounds) do
            if sound.Parent then restore(sound) end
        end
    end

    if module.SaveConfig then module:SaveConfig() end
    if module.SyncMenu then module:SyncMenu() end
end

function module:GetEnabled() return config.Enabled end
function module:GetConfig() return config end

-- --------------------------------------------------------------- options

-- les options booleennes, celles que le menu et SetOption savent piloter
local BOOL_OPTIONS = {
    HideRing           = true,
    HideCrows          = true,
    HideBursts         = true,
    RemoveScreenTint   = true,
    RemoveDarkGradient = true,
    MuteSounds         = true,
    FreezeTransform    = true,
    SpeedSkillAnims    = true,
}

local function backToOrigin(inst)
    local origin = Workspace:FindFirstChild("_WorldOrigin")
    if origin and inst.Parent == hidden() then
        inst.Parent = origin
    end
end

-- chaque toggle a son propre retour en arriere : couper une option remet
-- l'effet en place sans attendre un SetEnabled(false) global
local OPTION_APPLY = {
    HideRing = function(on)
        for ring in pairs(tracked.rings) do
            if ring.Parent then
                if on and config.Enabled then
                    hidePart(ring)
                    enforceRing(ring)
                else
                    restore(ring)
                end
            end
        end
    end,

    HideCrows = function(on)
        for crow in pairs(tracked.crows) do
            if on and config.Enabled then
                if crow.Parent and crow.Parent ~= hidden() then crow.Parent = hidden() end
            else
                backToOrigin(crow)
            end
        end
    end,

    HideBursts = function(on)
        for burst in pairs(tracked.bursts) do
            if on and config.Enabled then
                if burst.Parent and burst.Parent ~= hidden() then burst.Parent = hidden() end
            else
                backToOrigin(burst)
            end
        end
    end,

    RemoveDarkGradient = function(on)
        for dark in pairs(tracked.darks) do
            if on and config.Enabled then
                if dark:IsA("LayerCollector") then
                    remember(dark, "Enabled", dark.Enabled)
                    dark.Enabled = false
                elseif dark.Parent then
                    dark.Parent = hidden()
                end
            elseif dark:IsA("LayerCollector") then
                restore(dark)
            else
                backToOrigin(dark)
            end
        end
    end,

    MuteSounds = function(on)
        for sound in pairs(tracked.sounds) do
            if sound.Parent then
                if on and config.Enabled then
                    remember(sound, "Volume", sound.Volume)
                    sound.Volume = 0
                else
                    restore(sound)
                end
            end
        end
    end,

    -- couper l'anim de transformation : on arrete ce qui joue tout de suite,
    -- le hook AnimationPlayed bloque le reste
    FreezeTransform = function()
        stripCurrent()
    end,

    -- reduire les anims de skill : AdjustSpeed sur les tracks en cours,
    -- et remise a 1x quand on coupe l'option
    SpeedSkillAnims = function(on)
        if on and config.Enabled then
            applyAnimSpeeds()
        else
            applyAnimSpeeds(1)
        end
    end,
}

function module:SetOption(key, value)
    if not BOOL_OPTIONS[key] then return false, "unknown option " .. tostring(key) end
    config[key] = (value and true) or false
    local apply = OPTION_APPLY[key]
    if apply then apply(config[key]) end
    if module.SyncMenu then module.SyncMenu() end
    return true
end

function module:GetOption(key) return config[key] end

function module:SetHideRing(v) return self:SetOption("HideRing", v) end
function module:SetHideCrows(v) return self:SetOption("HideCrows", v) end
function module:SetHideBursts(v) return self:SetOption("HideBursts", v) end
function module:SetMuteSounds(v) return self:SetOption("MuteSounds", v) end
function module:SetRemoveScreenTint(v) return self:SetOption("RemoveScreenTint", v) end
function module:SetRemoveDarkGradient(v) return self:SetOption("RemoveDarkGradient", v) end
function module:SetFreezeTransform(v) return self:SetOption("FreezeTransform", v) end
function module:SetSpeedSkillAnims(v) return self:SetOption("SpeedSkillAnims", v) end

function module:SetSkillAnimSpeed(value)
    local multiplier = math.clamp(tonumber(value) or 1, 1, 5)
    config.SkillAnimSpeed = multiplier
    if config.SpeedSkillAnims and config.Enabled then
        applyAnimSpeeds(multiplier)
    end
    if module.SyncMenu then module:SyncMenu() end
    if module.SaveConfig then module:SaveConfig() end
    return multiplier
end

function module:Probe()
    local ghoul = ReplicatedStorage:FindFirstChild("FX")
        and ReplicatedStorage.FX:FindFirstChild("RaceAwakenings")
        and ReplicatedStorage.FX.RaceAwakenings:FindFirstChild("Ghoul")

    local counts = {
        rings = 0, crows = 0, bursts = 0, darks = 0, sounds = 0,
        templateRing = false, templateCrow = false,
    }
    for _ in pairs(tracked.rings) do counts.rings = counts.rings + 1 end
    for _ in pairs(tracked.crows) do counts.crows = counts.crows + 1 end
    for _ in pairs(tracked.bursts) do counts.bursts = counts.bursts + 1 end
    for _ in pairs(tracked.darks) do counts.darks = counts.darks + 1 end
    for _ in pairs(tracked.sounds) do counts.sounds = counts.sounds + 1 end

    if ghoul then
        local plane = ghoul:FindFirstChild("Plane")
        counts.templateRing = plane ~= nil and looksLikeRing(plane)
        local crow = ghoul:FindFirstChild("Crow")
        local model = crow and crow:FindFirstChild("Model")
        counts.templateCrow = model ~= nil and looksLikeCrow(model)
    end

    counts.enabled = config.Enabled
    counts.freezeTransform = config.FreezeTransform
    counts.animations = #anims.order
    counts.blockedAnims = 0
    for _, value in pairs(anims.blocked) do
        if value then counts.blockedAnims = counts.blockedAnims + 1 end
    end
    return counts
end

function module:Bind(tab)
    if not tab then return end
    local ok, section = pcall(function()
        return tab:CreateSection("Ghoul Cleaner", "rbxassetid://10734943777", "Right")
    end)
    if not ok or not section then return end

    section:AddToggle({
        Name = "Enable Ghoul Cleaner", Flag = "GhoulToggle", Default = false,
        Callback = function(v) module:SetEnabled(v) end,
    })
    section:AddToggle({
        Name = "Hide Ring", Flag = "GhoulRing", Default = true,
        Callback = function(v) module:SetHideRing(v) end,
    })
    section:AddToggle({
        Name = "Hide Crows", Flag = "GhoulCrows", Default = true,
        Callback = function(v) module:SetHideCrows(v) end,
    })
    section:AddToggle({
        Name = "Hide Feather Bursts", Flag = "GhoulBursts", Default = true,
        Callback = function(v) module:SetHideBursts(v) end,
    })
    section:AddToggle({
        Name = "Remove Screen Tint", Flag = "GhoulTint", Default = true,
        Callback = function(v) module:SetRemoveScreenTint(v) end,
    })
    section:AddToggle({
        Name = "Remove Dark Gradient", Flag = "GhoulDark", Default = true,
        Callback = function(v) module:SetRemoveDarkGradient(v) end,
    })
    section:AddToggle({
        Name = "Mute Aura Sounds", Flag = "GhoulSound", Default = true,
        Callback = function(v) module:SetMuteSounds(v) end,
    })
end

    getgenv().GhoulCleaner = module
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

    -- A previous execution leaves its AnimationPlayed hook alive on the same
    -- Animator. That closure keeps its own `enabled` value, so an old ON toggle
    -- kept firing the portal leap on every Sanguine C even after a re-exec with
    -- the toggle off. Kill the old module before binding a new one.
    do
        local env = (type(getgenv) == "function" and getgenv()) or _G
        local old = env.DesyncSanguine
        if type(old) == "table" then
            if type(old.Destroy) == "function" then
                pcall(old.Destroy, old)
            elseif type(old.SetEnabled) == "function" then
                pcall(old.SetEnabled, old, false)
            end
        end
    end

    local module = {}
    local enabled = false
    local isExecuting = false
    local lastTrigger = 0
    local animConn = nil
    local boundAnimator = nil
    local charConn = nil

    local config = {
        Cooldown = 0.8,
        SanguineAnimId = "rbxassetid://13804825021",
        PortalRange = 100,
        PortalLifetime = 12,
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

    local function executeNativePortalF()
        local char = lp.Character
        if not char then return end
        local root = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not root or not hum or hum.Health <= 0 or hum.Sit or root.Anchored then return end

        local effectMod, utilMod = getBloxFruitsModules()

        local currentCam = Workspace.CurrentCamera
        local camLook = currentCam and currentCam.CFrame.LookVector or root.CFrame.LookVector

        local startPos = root.Position
        local target = nil

        -- Silent aim owns the C: the Sanguine payload gets rewritten to the
        -- lock target, so the portal has to land on that same point or the
        -- replica teleports wherever the raw cursor happens to sit. The mouse
        -- read below stays as the fallback for aim-off play.
        local aimTarget = Config.CurrentTarget
        if Config.SilentAimEnabled and aimTarget and aimTarget.Parent
            and not isAimBlocked() then
            target = aimPointFor(aimTarget)
        end

        if not target then
            local mouse = lp:GetMouse()
            if mouse and mouse.Hit then
                target = mouse.Hit.Position
            end
        end
        if not target then
            target = startPos + camLook * config.PortalRange
        end

        local delta = target - startPos
        if delta.Magnitude > config.PortalRange then
            target = startPos + delta.Unit * config.PortalRange
        end

        local exitLook = target - startPos
        if exitLook.Magnitude < 0.1 then
            exitLook = camLook
        end
        exitLook = exitLook.Unit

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
                hitPart, hitPos, hitNormal = utilMod.Ray(startPos, target - startPos, ignoreList, false)
            end)
        end
        if hitPart and hitPos and hitNormal then
            target = hitPos + 0.6 * hitNormal
        end

        if (target - startPos).Magnitude < 3 then
            return
        end

        if effectMod and effectMod.new then
            pcall(function()
                effectMod.new("Portal.CreatePortal"):replicate({
                    player = lp,
                    origin = startPos,
                    lookDir = -exitLook,
                    lastsFor = config.PortalLifetime
                })
            end)

            pcall(function()
                effectMod.new("Portal.CreatePortal"):replicate({
                    player = lp,
                    origin = target,
                    lookDir = exitLook,
                    lastsFor = config.PortalLifetime,
                    emitLightShockwave = true
                })
            end)
        end

        root.CFrame = CFrame.lookAt(target + exitLook * 0.5, target + exitLook * 2)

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
                root.AssemblyLinearVelocity = exitLook * config.ResidualSpeed
            end
        end)
    end

    local function hookSanguineC(char)
        if not char then return end
        task.spawn(function()
            local hum = char:WaitForChild("Humanoid", 5)
            if not hum then return end
            local animator = hum:WaitForChild("Animator", 5)
            if not animator or animator == boundAnimator then return end
            if animConn then
                pcall(function() animConn:Disconnect() end)
                animConn = nil
            end
            boundAnimator = animator

            animConn = animator.AnimationPlayed:Connect(function(track)
                if not enabled then return end
                local animId = track.Animation and track.Animation.AnimationId or ""
                if animId:find("13804825021") or animId == config.SanguineAnimId or (track.Name and track.Name == "TentacleFire") then
                    if not isExecuting and (tickNow() - lastTrigger > config.Cooldown) then
                        isExecuting = true
                        lastTrigger = tickNow()

                        executeNativePortalF()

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
    charConn = lp.CharacterAdded:Connect(hookSanguineC)

    function module:SetEnabled(state)
        enabled = (state and true) or false
        if not state then
            isExecuting = false
        end
    end

    function module:Destroy()
        enabled = false
        isExecuting = false
        if animConn then
            pcall(function() animConn:Disconnect() end)
            animConn = nil
        end
        if charConn then
            pcall(function() charConn:Disconnect() end)
            charConn = nil
        end
        boundAnimator = nil
    end

    function module:IsEnabled() return enabled end
    function module:SetCooldown(val) config.Cooldown = mClamp(tonumber(val) or 0.8, 0.1, 5) end
    function module:SetPortalRange(val) config.PortalRange = mClamp(tonumber(val) or 100, 10, 1000) end
    function module:SetPortalLifetime(val) config.PortalLifetime = mClamp(tonumber(val) or 12, 0, 60) end
    function module:SetResidualSpeed(val) config.ResidualSpeed = mClamp(tonumber(val) or 25, 0, 500) end
    function module:GetConfig() return config end

    function module:Execute()
        if not isExecuting and (tickNow() - lastTrigger > config.Cooldown) then
            isExecuting = true
            lastTrigger = tickNow()
            executeNativePortalF()
            task.delay(config.Cooldown, function()
                isExecuting = false
            end)
        end
    end

    -- No module:Bind here on purpose. The Macro tab owns the only Desync box
    -- (adds controls to DesyncBox); a second binder was painting a duplicate
    -- "Desync Sanguine" section with its own toggle.
    getgenv().DesyncSanguine = module
    module:SetEnabled(false)

end

-- ── Desync Sang — tap portal replica on Sanguine C ──────────────────
-- Same trigger as Long C Sanguine, same destination rule: a silent-aim lock
-- wins, then the raw cursor, then the camera axis. Portals live 0.5 s, the
-- dash keeps the BodyMover velocity and the residual throw.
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

    -- Re-exec leaves the old AnimationPlayed closure alive on the same
    -- Animator; kill the previous module before binding another.
    do
        local env = (type(getgenv) == "function" and getgenv()) or _G
        local old = env.DesyncSangTap
        if type(old) == "table" then
            if type(old.Destroy) == "function" then
                pcall(old.Destroy, old)
            elseif type(old.SetEnabled) == "function" then
                pcall(old.SetEnabled, old, false)
            end
        end
    end

    local module = {}
    local enabled = false
    local isExecuting = false
    local lastTrigger = 0
    local animConn = nil
    local boundAnimator = nil
    local charConn = nil

    local config = {
        Cooldown = 0.8,
        SanguineAnimId = "rbxassetid://13804825021",
        LeapDistance = 32,
        LeapVelocity = 1000,
        ResidualSpeed = 25,
        MaxLeap = 100,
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

    -- Destination shared with Long C Sanguine: the lock point when silent aim
    -- holds one, the real cursor otherwise, the camera axis as the last resort.
    local function destinationPoint(startPos, camLook)
        local aimTarget = Config.CurrentTarget
        if Config.SilentAimEnabled and aimTarget and aimTarget.Parent
            and not isAimBlocked() then
            return aimPointFor(aimTarget)
        end
        local mouse = lp:GetMouse()
        if mouse and mouse.Hit then
            return mouse.Hit.Position
        end
        return startPos + camLook * config.LeapDistance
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

        local startPos = root.Position
        local destination = destinationPoint(startPos, camLook)

        local delta = destination - startPos
        if delta.Magnitude < 0.1 then
            delta = camLook * config.LeapDistance
        elseif delta.Magnitude > config.MaxLeap then
            delta = delta.Unit * config.MaxLeap
        end

        local dir = delta.Unit
        local endPos = startPos + delta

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
                root.AssemblyLinearVelocity = exitLook * config.ResidualSpeed
            end
        end)
    end

    local function hookSanguineC(char)
        if not char then return end
        task.spawn(function()
            local hum = char:WaitForChild("Humanoid", 5)
            if not hum then return end
            local animator = hum:WaitForChild("Animator", 5)
            if not animator or animator == boundAnimator then return end
            if animConn then
                pcall(function() animConn:Disconnect() end)
                animConn = nil
            end
            boundAnimator = animator

            animConn = animator.AnimationPlayed:Connect(function(track)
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
    charConn = lp.CharacterAdded:Connect(hookSanguineC)

    function module:SetEnabled(state)
        enabled = (state and true) or false
        if not state then
            isExecuting = false
        end
    end

    function module:Destroy()
        enabled = false
        isExecuting = false
        if animConn then
            pcall(function() animConn:Disconnect() end)
            animConn = nil
        end
        if charConn then
            pcall(function() charConn:Disconnect() end)
            charConn = nil
        end
        boundAnimator = nil
    end

    function module:IsEnabled() return enabled end
    function module:SetCooldown(val) config.Cooldown = mClamp(tonumber(val) or 0.8, 0.1, 5) end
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

    -- One binder only: the Macro tab owns the toggle and the cooldown slider.
    getgenv().DesyncSangTap = module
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
            -- Forced on, no longer in the menu: a boost that keeps pushing after
            -- the hit or after a new attack overshoots the target. Both are part
            -- of the mechanic, not a preference.
            StopOnHit    = true,
            StopOnAttack = true,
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
        local boostDir        = nil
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
            boostDir        = nil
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
                    boostDir        = nil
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

            -- Lock the heading once, at the first frame of the burst. Reading
            -- LookVector every frame let the native dash rotation (or a camera
            -- flick) bend the boost mid-flight.
            if not boostDir then
                local look = hrp.CFrame.LookVector
                if look.Magnitude < 0.01 then look = hum.MoveDirection end
                if look.Magnitude < 0.01 then return end
                boostDir = look.Unit
            end
            local dir = boostDir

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
            boostDir        = nil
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
        colourBy = "Gamesense",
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

        -- Every visual starts dark. The app's toggles and the saved config are
        -- the only things allowed to light them up: a module default of `true`
        -- draws boxes and skeletons on spawn even while the menu reads off.
        box = { enabled = false, fill = false, corners = false, shadow = true, thickness = 1 },
        health = { enabled = false, numbers = true },
        armor = { enabled = false, numbers = true },
        name = { enabled = false, upper = true, display = false },
        info = { enabled = false, weapon = false, distance = false, icons = false, iconSize = 56, iconBg = false, iconBgAlpha = 0.28, labels = true },
        flags = { enabled = false, safe = false, shield = false, low = false, crew = false },
        skeleton = { enabled = false },
        headDot = { enabled = false, ring = true },
        snap = { enabled = false, origin = "Bas" },
        offscreen = { enabled = false },
        glow = { enabled = false, depth = "AlwaysOnTop", fill = 0.70, outline = 0.15 },
        cars = { enabled = false, dist = 900, own = true },

        loot = { enabled = false, dist = 400, names = true, icons = true, cash = true, box = true, weapons = true, items = true },

        preview = { enabled = false, mode = "Both" },
    }

    local COL = {
        gamesense = Color3.fromRGB(255, 255, 255),
        enemy = Color3.fromRGB(255, 96, 96),
        team = Color3.fromRGB(120, 200, 255),
        self = Color3.fromRGB(150, 255, 180),
        dummy = Color3.fromRGB(210, 210, 220),
        accent = Color3.fromRGB(199, 140, 240),
        text = Color3.fromRGB(245, 245, 245),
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
        SHLD = COL.accent,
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

    -- GPO ships no ReplicatedStorage.Weapons/ItemRender, so ICONS above stays
    -- empty and every weapon icon resolved to nil. Real icons live in
    -- ReplicatedStorage.SpriteMap: each category entry is { Image = "rbxassetid://" }
    -- keyed by display name plus a variant digit ("Dragon Trident1"). Normalise
    -- both sides to lowercase alphanumerics so "sanguineart" hits "Sanguine Art".
    local SPRITE_ICONS

    local function buildSpriteIcons()
        SPRITE_ICONS = {}
        local ok, sm = pcall(require, RS:FindFirstChild("SpriteMap"))
        if not ok or type(sm) ~= "table" then return end
        local cats = {
            "All", "MovesetsFruit", "MovesetsSword", "MovesetsGun",
            "MovesetsFightingStyle", "PhysicalMovesets", "Materials", "Consumables",
        }
        for _, cat in ipairs(cats) do
            local group = sm[cat]
            if type(group) == "table" then
                for key, value in pairs(group) do
                    if type(key) == "string" and type(value) == "table"
                        and type(value.Image) == "string" then
                        local norm = key:lower():gsub("%s*%d+$", ""):gsub("[^%w]", "")
                        if norm ~= "" and SPRITE_ICONS[norm] == nil then
                            SPRITE_ICONS[norm] = value.Image
                        end
                    end
                end
            end
        end
    end

    local function spriteIcon(name)
        if SPRITE_ICONS == nil then buildSpriteIcons() end
        return SPRITE_ICONS[name:lower():gsub("[^%w]", "")]
    end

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
            id = spriteIcon(name)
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
        if CFG.colourBy == "Gamesense" then
            return COL.gamesense
        end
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
    if Config.UI then Config.UI.register(gui) end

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
            s.hpBgStroke = strokeOn(s.hpBg, 1)
            s.hpBgStroke.Color = COL.shadow
            s.hpBgStroke.Transparency = 0.35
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
            s.name.Font = Enum.Font.GothamMedium
            s.name.TextSize = 11
            s.name.TextStrokeTransparency = 0.1
            s.name.RichText = true

            s.info = newLabel(gui, 260, 12, 4)
            s.info.TextSize = 10
            s.info.TextStrokeTransparency = 0.2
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
                s.name.TextSize = math.floor(11 * sFactor)
                s.info.TextSize = math.floor(10 * sFactor)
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
        -- GPO publishes SAFE/FARM on the Player (InSafeZone / InDangerZone), not
        -- on the character model. Read both so the flag works on respawn frames.
        rec.farm = (plr and plr:GetAttribute("InDangerZone") == true)
            or model:GetAttribute("InFarmZone") == true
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
            -- ReplicatedStorage.CrewShared does not exist in this place, so
            -- crewSame is nil and CREW never lit. Compare the replicated
            -- Player.Data.CrewID strings instead; an empty id is a crewless player.
            if not rec.crew then
                local mineData = LP and LP:FindFirstChild("Data")
                local theirData = plr:FindFirstChild("Data")
                local mineId = mineData and mineData:FindFirstChild("CrewID")
                local theirId = theirData and theirData:FindFirstChild("CrewID")
                if mineId and theirId then
                    local a, b = tostring(mineId.Value or ""), tostring(theirId.Value or "")
                    if a ~= "" and a == b then
                        rec.crew = true
                    end
                end
            end
            if plr.TeamColor then
                pcall(function() rec.teamColour = plr.TeamColor.Color end)
            end
        end

        rec.safe = (plr and plr:GetAttribute("InSafeZone") == true)
            or model:GetAttribute("InSafeZone") == true
        rec.downed = model:GetAttribute("Downed") == true
            or (hum and hum.Health <= 0)
            or (hum and hum.PlatformStand == true)
        rec.shield = false
        if shieldActive then
            local ok, active = pcall(shieldActive, model)
            rec.shield = (ok and active == true)
        end
        -- No SpawnShield module in this place; shields that actually exist are
        -- accessories/models on the character (LeviathanShield ships by default).
        -- Scanning is gated on the flag so it costs nothing while it is off.
        if not rec.shield and CFG.flags.shield and model then
            for _, d in ipairs(model:GetDescendants()) do
                local lower = string.lower(d.Name)
                if (d:IsA("Model") or d:IsA("Accessory") or d:IsA("BasePart"))
                    and (string.find(lower, "shield", 1, true) or string.find(lower, "barrier", 1, true)) then
                    rec.shield = true
                    break
                end
            end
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
                if CFG.flags.shield and rec.shield then
                    n = n + 1
                    e.flags[n] = "SHLD"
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
            s.shadowStroke.Thickness = 2
            s.shadowStroke.Transparency = 0
            setPos(s.shadow, x - 2, y - 2, w + 4, boxH + 4)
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
            local hpCol = healthColour(frac)
            s.hpBg.Visible = true
            s.hpBg.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
            s.hpBg.BackgroundTransparency = 0.15
            setPos(s.hpBg, x - 6, y, 3, boxH)
            s.hpFill.Visible = true
            s.hpFill.BackgroundColor3 = hpCol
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
                s.hpText.TextColor3 = hpCol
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
            if CFG.info.race ~= false and type(e.race) == "string" and e.race ~= "" then
                txt = "<font color='#7FB2FF'>" .. escapeRich(e.race) .. "</font> " .. txt
            end

            s.name.Text = txt
            s.name.TextColor3 = COL.text
            s.name.Position = UDim2.fromOffset(math.floor(x + w * 0.5 - 130), math.floor(y - 15))
            s.name.Size = UDim2.fromOffset(260, 14)
        else
            s.name.Visible = false
        end

        if CFG.info.enabled then
            local SEP = "  <font color='#5C5C68'>|</font>  "
            local parts = {}
            if CFG.info.weapon and e.weapon then
                parts[#parts + 1] = escapeRich(e.weapon)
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
                    fl.Position = UDim2.fromOffset(math.floor(x + w + 4), math.floor(y + (i - 1) * 11))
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
                            seg.BackgroundTransparency = 0
                            seg.Size = UDim2.fromOffset(math.floor(len), 1)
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

    ------------------------------------------------------------------
    -- ESP preview
    --
    -- Two surfaces, both driven by the player's own character clone:
    --   Outside  - a draggable ScreenGui panel over the game
    --   In menu  - the same stage embedded in the ESP tab
    -- The clone keeps accessories, clothing and body colours, and is
    -- rebuilt on respawn / appearance changes.
    ------------------------------------------------------------------
    local PREVIEW_FOV = 55
    local PREVIEW_FLAG_MAX = 7
    local PREVIEW_BONE_MAX = BONE_MAX
    -- Mobile screens cannot carry the desktop 258x312 panel: the overlay text
    -- and offsets are laid out in pixels, so the whole widget is scaled by 0.55
    -- instead of shrinking only the viewport.
    local PREVIEW_SCALE = isMobileDevice and 0.55 or 1
    local previewStore = {
        widgets = {},
        outsideGui = nil,
        outsideWidget = nil,
        menuWidget = nil,
        overlayGui = nil,
        overlayRoot = nil,
        conn = nil,
        charConn = nil,
        kidConn = nil,
        appearConn = nil,
        token = 0,
    }

    local function previewColour()
        if CFG.colourBy == "Gamesense" then return COL.gamesense end
        return COL.self
    end

    -- ViewportFrame draws its 3D content in a separate pass and can ignore the
    -- ZIndex of its 2D siblings, which left the ESP box, flags and skeleton
    -- behind the character. Every preview overlay lives in one top-most
    -- ScreenGui instead; each frame the holder's AbsolutePosition converts the
    -- projected local coordinates to screen space.
    local function previewOverlayRoot()
        if previewStore.overlayGui and previewStore.overlayGui.Parent
            and previewStore.overlayRoot then
            return previewStore.overlayRoot
        end
        local sGui = Instance.new("ScreenGui")
        sGui.Name = pickName(NAMES.gui)
        sGui.ResetOnSpawn = false
        sGui.IgnoreGuiInset = true
        sGui.DisplayOrder = 2147483647
        sGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        sGui.Archivable = false
        pcall(ProtectGui, sGui)
        local ok = pcall(function() sGui.Parent = VAULT end)
        if not (ok and sGui.Parent) then
            pcall(function() sGui.Parent = PG end)
        end
        if Config.UI then Config.UI.register(sGui) end
        if not sGui.Parent then
            pcall(function() sGui.Parent = PG end)
        end
        local root = Instance.new("Frame")
        root.Name = "PreviewOverlay"
        root.BackgroundTransparency = 1
        root.BorderSizePixel = 0
        root.Size = UDim2.fromScale(1, 1)
        root.Position = UDim2.fromOffset(0, 0)
        root.ClipsDescendants = false
        root.ZIndex = 1
        root.Parent = sGui
        previewStore.overlayGui = sGui
        previewStore.overlayRoot = root
        return root
    end

    -- The overlay is no longer a descendant of the holder, so a closed menu or
    -- an inactive tab no longer hides it by inheritance. Walk the ancestors.
    local function previewShown(inst)
        local node = inst
        while node do
            if node:IsA("ScreenGui") then return node.Enabled end
            if node:IsA("GuiObject") and not node.Visible then return false end
            node = node.Parent
        end
        return true
    end

    -- Visible screen rect: start at the viewport, intersect every clipping
    -- ancestor (scrolling tab content, groupbox, ...). nil means fully clipped.
    local function previewClipRect(inst)
        -- AbsolutePosition is reported in one shared space across every
        -- ScreenGui, inset or not: a frame at 0,0 inside an IgnoreGuiInset gui
        -- reports (0, -inset). So the visible rect is the gui's own reported
        -- origin and size, and every ancestor clip below already shares it.
        local gui = inst:FindFirstAncestorWhichIsA("ScreenGui")
        local vp = (gui and gui.AbsoluteSize) or Vector2.new(1920, 1080)
        local ox = (gui and gui.AbsolutePosition.X) or 0
        local oy = (gui and gui.AbsolutePosition.Y) or 0
        if vp.X < 4 or vp.Y < 4 then
            local cam = workspace.CurrentCamera
            vp = (cam and cam.ViewportSize) or Vector2.new(1920, 1080)
            ox, oy = 0, 0
        end
        local x, y, w, h = ox, oy, vp.X, vp.Y
        local node = inst.Parent
        while node and not node:IsA("ScreenGui") do
            if node:IsA("GuiObject") and node.ClipsDescendants then
                local ax, ay = node.AbsolutePosition.X, node.AbsolutePosition.Y
                local as = node.AbsoluteSize
                local x2, y2 = x + w, y + h
                local nx, ny = math.max(x, ax), math.max(y, ay)
                local nx2, ny2 = math.min(x2, ax + as.X), math.min(y2, ay + as.Y)
                x, y, w, h = nx, ny, nx2 - nx, ny2 - ny
                if w <= 0 or h <= 0 then return nil end
            end
            node = node.Parent
        end
        return { x = x, y = y, w = w, h = h }
    end

    local function previewInClip(clip, x, y, w, h)
        if not clip then return false end
        return x + w > clip.x and x < clip.x + clip.w
            and y + h > clip.y and y < clip.y + clip.h
    end

    local function previewCloneAvatar()
        local char = LP.Character
        if not char or not char.Parent then return nil end
        -- GPO spawns characters with Archivable = false, so :Clone() returns nil
        -- and the viewport stays empty. Flip it just for the clone, then restore.
        local wasArchivable = char.Archivable
        if not wasArchivable then
            pcall(function() char.Archivable = true end)
        end
        local ok, clone = pcall(function() return char:Clone() end)
        if not wasArchivable then
            pcall(function() char.Archivable = false end)
        end
        if not ok or not clone then return nil end

        for _, d in ipairs(clone:GetDescendants()) do
            if d:IsA("Humanoid") or d:IsA("BaseScript") or d:IsA("Tool")
                or d:IsA("Sound") or d:IsA("Dialog") or d:IsA("Highlight")
                or d:IsA("BillboardGui") or d:IsA("SurfaceGui") or d:IsA("SelectionBox")
                or d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam")
                or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles") then
                pcall(function() d:Destroy() end)
            end
        end

        for _, d in ipairs(clone:GetDescendants()) do
            if d:IsA("BasePart") then
                d.Anchored = true
                d.CanCollide = false
                d.CanQuery = false
                d.CanTouch = false
                d.Massless = true
            end
        end

        clone.PrimaryPart = clone:FindFirstChild("HumanoidRootPart")
            or clone:FindFirstChild("UpperTorso")
            or clone:FindFirstChild("Torso")
            or clone:FindFirstChild("Head")

        local okPivot = pcall(function()
            clone:PivotTo(CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, 1)))
        end)
        if not okPivot then
            pcall(function() clone:MoveTo(Vector3.new(0, 0, 0)) end)
        end
        return clone
    end

    -- ViewportFrame cameras never answer WorldToViewportPoint (it returns 0),
    -- so the projection is manual. The frame is forced square further down:
    -- with a 1:1 aspect the vertical and max-axis readings of the camera FOV
    -- are identical, which removes the drift between render and box.
    local function previewProject(giz, worldPos)
        local vp, cam = giz.viewport, giz.cam
        if not (vp and cam) then return nil end
        local vpSize = vp.AbsoluteSize
        if vpSize.X < 4 or vpSize.Y < 4 then return nil end
        local rel = cam.CFrame:PointToObjectSpace(worldPos)
        local depth = -rel.Z
        if depth <= 0.05 then return nil end
        local tanHalf = math.tan(math.rad(cam.FieldOfView) * 0.5)
        if tanHalf <= 0.001 then return nil end
        local scale = (vpSize.Y * 0.5) / tanHalf
        local px = vpSize.X * 0.5 + (rel.X / depth) * scale
        local py = vpSize.Y * 0.5 - (rel.Y / depth) * scale
        local vpPos = vp.AbsolutePosition
        local hPos = giz.holder.AbsolutePosition
        return Vector2.new(vpPos.X - hPos.X + px, vpPos.Y - hPos.Y + py)
    end

    local function previewFrameAvatar(giz)
        if not giz or not giz.world then return end
        if giz.avatar then
            pcall(function() giz.avatar:Destroy() end)
            giz.avatar = nil
        end
        giz.bones = nil

        local clone = previewCloneAvatar()
        if not clone then return end
        clone.Parent = giz.world
        giz.avatar = clone
        giz.bones = resolveBones(clone)

        local ok, bbCF, bbSize = pcall(function()
            local cf, sz = clone:GetBoundingBox()
            return cf, sz
        end)

        local centerY, height
        if ok and bbCF and bbSize then
            centerY = bbCF.Position.Y
            height = math.max(bbSize.Y, 1)
        else
            local head = clone:FindFirstChild("Head")
            local hrp = clone:FindFirstChild("HumanoidRootPart") or clone.PrimaryPart
            local topY = (head and head.Position.Y + 1) or 2.5
            local botY = (hrp and hrp.Position.Y - 3) or -3
            centerY = (topY + botY) * 0.5
            height = math.max(topY - botY, 1)
        end

        giz.bbCF = ok and bbCF or CFrame.new(0, centerY, 0)
        giz.bbSize = (ok and bbSize) or Vector3.new(2, height, 1)

        -- Cache every part corner in world space. The union of the projected
        -- part boxes is the real silhouette. Sweeping one global bounding box
        -- instead adds the empty corners of a single AABB (hat planes make it
        -- 7.5 studs deep on this avatar) and the frame ends up 50+ px wider and
        -- taller than the body it is supposed to hug.
        local pts = {}
        for _, part in ipairs(clone:GetDescendants()) do
            if part:IsA("BasePart") then
                local cf, sz = part.CFrame, part.Size
                local hx, hy, hz = sz.X * 0.5, sz.Y * 0.5, sz.Z * 0.5
                for sx = -1, 1, 2 do
                    for sy = -1, 1, 2 do
                        for sz2 = -1, 1, 2 do
                            pts[#pts + 1] = cf * Vector3.new(sx * hx, sy * hy, sz2 * hz)
                        end
                    end
                end
                if #pts >= 4096 then break end
            end
        end
        giz.boxPoints = pts

        -- Aim at the bbox centre in X as well, otherwise an accessory that sits
        -- a fraction of a stud to one side leaves the whole preview off-centre.
        local camX = (ok and bbCF and bbCF.Position.X) or 0
        local dist = (height * 0.5) / math.tan(math.rad(PREVIEW_FOV * 0.5)) * 1.30
        pcall(function() giz.cam.FieldOfViewMode = Enum.FieldOfViewMode.Vertical end)
        giz.cam.FieldOfView = PREVIEW_FOV
        giz.cam.CFrame = CFrame.lookAt(
            Vector3.new(camX, centerY + height * 0.03, dist),
            Vector3.new(camX, centerY, 0)
        )
        giz.topWorld = Vector3.new(camX, centerY + height * 0.5 + height * 0.015, 0)
        giz.bottomWorld = Vector3.new(camX, centerY - height * 0.5, 0)
    end

    local function previewNewWidget(parent, size, uiScale)
        local overlay = previewOverlayRoot()
        local S = uiScale or 1
        local holder = Instance.new("Frame")
        holder.Name = "EspPreview"
        holder.BackgroundTransparency = 1
        holder.BorderSizePixel = 0
        holder.ClipsDescendants = false
        holder.Size = size
        holder.LayoutOrder = -1
        holder.ZIndex = 2
        holder.Parent = parent

        local stage = Instance.new("Frame")
        stage.Name = "Stage"
        stage.BorderSizePixel = 0
        stage.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        stage.Size = UDim2.fromScale(1, 1)
        stage.ZIndex = 1
        stage.Parent = holder
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 6)
        corner.Parent = stage
        local edge = Instance.new("UIStroke")
        edge.Color = Color3.fromRGB(38, 38, 46)
        edge.Thickness = 1
        edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        edge.Parent = stage
        local grad = Instance.new("UIGradient")
        grad.Rotation = 90
        grad.Color = ColorSequence.new(Color3.fromRGB(26, 26, 31), Color3.fromRGB(7, 7, 10))
        grad.Parent = stage

        local viewport = Instance.new("ViewportFrame")
        viewport.Name = "World"
        viewport.BackgroundTransparency = 1
        viewport.BorderSizePixel = 0
        -- Square, centred. Vertical and max-axis FOV readings agree only on a
        -- 1:1 frame, so the manual projection can never drift from the render.
        viewport.Size = UDim2.fromScale(1, 1)
        viewport.AnchorPoint = Vector2.new(0.5, 0.5)
        viewport.Position = UDim2.fromScale(0.5, 0.5)
        viewport.ZIndex = 2
        viewport.Ambient = Color3.fromRGB(190, 190, 200)
        viewport.LightColor = Color3.fromRGB(255, 255, 255)
        viewport.LightDirection = Vector3.new(-0.45, -1, -0.55)
        viewport.Parent = holder
        local aspect = Instance.new("UIAspectRatioConstraint")
        aspect.AspectRatio = 1
        aspect.AspectType = Enum.AspectType.FitWithinMaxSize
        aspect.DominantAxis = Enum.DominantAxis.Height
        aspect.Parent = viewport

        local world = Instance.new("WorldModel")
        world.Parent = viewport

        local cam = Instance.new("Camera")
        cam.FieldOfView = PREVIEW_FOV
        cam.Parent = viewport
        viewport.CurrentCamera = cam

        local fill = newFrame(overlay, 3)
        local shadow = newFrame(overlay, 4)
        shadow.BackgroundColor3 = COL.shadow
        local box = newFrame(overlay, 5)
        box.BackgroundTransparency = 1
        local boxStroke = strokeOn(box, 1)
        boxStroke.Color = COL.gamesense

        local corners = {}
        for i = 1, 8 do corners[i] = newFrame(overlay, 5) end

        local hpBg = newFrame(overlay, 4)
        hpBg.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
        hpBg.BackgroundTransparency = 0.15
        local hpBgStroke = strokeOn(hpBg, 1)
        hpBgStroke.Color = COL.shadow
        hpBgStroke.Transparency = 0.35
        local hpFill = newFrame(overlay, 5)
        hpFill.AnchorPoint = Vector2.new(0, 1)
        local hpText = newLabel(overlay, 46 * S, 12 * S, 6)
        hpText.TextSize = 10 * S
        hpText.RichText = true

        local nameLabel = newLabel(overlay, 220 * S, 14 * S, 6)
        nameLabel.Font = Enum.Font.GothamMedium
        nameLabel.TextSize = 11 * S
        nameLabel.TextStrokeTransparency = 0.1
        nameLabel.RichText = true

        local flags = {}
        for i = 1, PREVIEW_FLAG_MAX do
            local fl = newLabel(overlay, 64 * S, 11 * S, 6)
            fl.TextSize = 10 * S
            fl.TextXAlignment = Enum.TextXAlignment.Left
            fl.TextStrokeTransparency = 0.15
            flags[i] = fl
        end

        local boneFrames = {}
        for i = 1, PREVIEW_BONE_MAX do
            local bf = newFrame(overlay, 6)
            bf.AnchorPoint = Vector2.new(0.5, 0.5)
            bf.BackgroundColor3 = COL.skeleton
            bf.BackgroundTransparency = 0
            bf.Size = UDim2.fromOffset(1, 1)
            boneFrames[i] = bf
        end

        local headDot = newFrame(overlay, 6)
        headDot.Size = UDim2.fromOffset(4 * S, 4 * S)
        local hdStroke = strokeOn(headDot, 1)
        hdStroke.Color = COL.shadow

        local caption = newLabel(overlay, 180 * S, 12 * S, 7)
        caption.Text = "DESYNC.CC  \194\183  PREVIEW"
        caption.TextSize = 9 * S
        caption.TextColor3 = Color3.fromRGB(255, 255, 255)
        caption.TextTransparency = 0.62
        caption.TextStrokeTransparency = 1
        caption.TextXAlignment = Enum.TextXAlignment.Left

        local giz = {
            holder = holder,
            stage = stage,
            viewport = viewport,
            world = world,
            cam = cam,
            avatar = nil,
            bones = nil,
            fill = fill,
            shadow = shadow,
            box = box,
            boxStroke = boxStroke,
            corners = corners,
            hpBg = hpBg,
            hpFill = hpFill,
            hpText = hpText,
            name = nameLabel,
            flags = flags,
            boneFrames = boneFrames,
            headDot = headDot,
            caption = caption,
            conns = {},
            scale = S,
            topWorld = nil,
            bottomWorld = nil,
        }

        previewStore.widgets[#previewStore.widgets + 1] = giz
        previewFrameAvatar(giz)
        return giz
    end

    local function previewMakeDraggable(giz)
        local holder = giz.holder
        local dragging = false
        local dragStart, startPos
        giz.conns[#giz.conns + 1] = holder.InputBegan:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1
                and input.UserInputType ~= Enum.UserInputType.Touch then return end
            dragging = true
            dragStart = input.Position
            startPos = holder.AbsolutePosition
            holder.AnchorPoint = Vector2.new(0, 0)
            holder.Position = UDim2.fromOffset(startPos.X, startPos.Y)
        end)
        giz.conns[#giz.conns + 1] = UIS.InputChanged:Connect(function(input)
            if not dragging then return end
            if input.UserInputType ~= Enum.UserInputType.MouseMovement
                and input.UserInputType ~= Enum.UserInputType.Touch then return end
            local delta = input.Position - dragStart
            holder.Position = UDim2.fromOffset(startPos.X + delta.X, startPos.Y + delta.Y)
        end)
        giz.conns[#giz.conns + 1] = UIS.InputEnded:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1
                and input.UserInputType ~= Enum.UserInputType.Touch then return end
            dragging = false
        end)
    end

    local function previewAttach(container)
        if not container or previewStore.menuWidget then return end
        local ok, giz = pcall(previewNewWidget, container,
            UDim2.new(1, 0, 0, 236 * PREVIEW_SCALE), PREVIEW_SCALE)
        if ok and giz then previewStore.menuWidget = giz end
    end

    local function previewEnsureOutside()
        if previewStore.outsideWidget then return end
        local sGui = Instance.new("ScreenGui")
        sGui.Name = pickName(NAMES.gui)
        sGui.ResetOnSpawn = false
        sGui.IgnoreGuiInset = true
        sGui.DisplayOrder = 2147482400 + math.random(0, 500)
        sGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        sGui.Archivable = false
        pcall(ProtectGui, sGui)
        local ok = pcall(function() sGui.Parent = VAULT end)
        if not (ok and sGui.Parent) then
            pcall(function() sGui.Parent = PG end)
        end
        if Config.UI then Config.UI.register(sGui) end
        if not sGui.Parent then
            pcall(function() sGui.Parent = PG end)
        end
        previewStore.outsideGui = sGui
        local giz = previewNewWidget(sGui,
            UDim2.fromOffset(258 * PREVIEW_SCALE, 312 * PREVIEW_SCALE), PREVIEW_SCALE)
        giz.holder.AnchorPoint = Vector2.new(1, 0)
        giz.holder.Position = UDim2.new(1, -18 * PREVIEW_SCALE, 0, 54 * PREVIEW_SCALE)
        giz.holder.Active = true
        previewMakeDraggable(giz)
        previewStore.outsideWidget = giz
    end

    local function previewHideAll(giz)
        giz.fill.Visible = false
        giz.shadow.Visible = false
        giz.box.Visible = false
        giz.hpBg.Visible = false
        giz.hpFill.Visible = false
        giz.hpText.Visible = false
        giz.name.Visible = false
        giz.headDot.Visible = false
        giz.caption.Visible = false
        for i = 1, #giz.corners do giz.corners[i].Visible = false end
        for i = 1, #giz.flags do giz.flags[i].Visible = false end
        for i = 1, #giz.boneFrames do giz.boneFrames[i].Visible = false end
    end

    local function previewUpdateWidget(giz)
        local holder = giz.holder
        if not holder or not holder.Parent then return end
        local S = giz.scale or 1
        local size = holder.AbsoluteSize
        local vpAbs = giz.viewport.AbsoluteSize
        if size.X < 24 or size.Y < 24 or vpAbs.X < 4 or vpAbs.Y < 4 then
            previewHideAll(giz)
            return
        end

        if not previewShown(holder) then
            previewHideAll(giz)
            return
        end

        if not giz.avatar or not giz.topWorld or not giz.bottomWorld then
            previewHideAll(giz)
            return
        end

        local top = previewProject(giz, giz.topWorld)
        local bottom = previewProject(giz, giz.bottomWorld)
        if not (top and bottom) then
            previewHideAll(giz)
            return
        end

        -- Box hugs the rendered body: every BasePart corner in world space,
        -- projected. The top/bottom projections only cover the fallback path.
        local x, y, w, boxH
        local pts = giz.boxPoints
        if pts and #pts > 0 then
            local minX, maxX, minY, maxY
            for i = 1, #pts do
                local p = previewProject(giz, pts[i])
                if p then
                    minX = math.min(minX or p.X, p.X)
                    maxX = math.max(maxX or p.X, p.X)
                    minY = math.min(minY or p.Y, p.Y)
                    maxY = math.max(maxY or p.Y, p.Y)
                end
            end
            if minX then
                x, y = minX, minY
                w, boxH = maxX - minX, maxY - minY
            end
        end
        if not x then
            local bbCF, bbSize = giz.bbCF, giz.bbSize
            if bbCF and bbSize then
                local half = Vector3.new(bbSize.X * 0.5, bbSize.Y * 0.5, bbSize.Z * 0.5)
                local minX, maxX, minY, maxY
                for sx = -1, 1, 2 do
                    for sy = -1, 1, 2 do
                        for sz = -1, 1, 2 do
                            local p = previewProject(giz,
                                bbCF * Vector3.new(sx * half.X, sy * half.Y, sz * half.Z))
                            if p then
                                minX = math.min(minX or p.X, p.X)
                                maxX = math.max(maxX or p.X, p.X)
                                minY = math.min(minY or p.Y, p.Y)
                                maxY = math.max(maxY or p.Y, p.Y)
                            end
                        end
                    end
                end
                if minX then
                    x, y = minX, minY
                    w, boxH = maxX - minX, maxY - minY
                end
            end
        end

        if not x then
            boxH = bottom.Y - top.Y
            if boxH < (CFG.minBox or 10) then boxH = CFG.minBox or 10 end
            w = boxH * 0.42
            x = top.X - w * 0.5
            y = top.Y
        else
            if boxH < (CFG.minBox or 10) then
                local pad = ((CFG.minBox or 10) - boxH) * 0.5
                y, boxH = y - pad, CFG.minBox or 10
            end
            if w < 1 then w = boxH * 0.42 end
        end
        local colour = previewColour()

        -- AbsolutePosition is reported in one shared space, but the overlay
        -- frame lives in its own ScreenGui and is positioned relative to that
        -- gui's reported origin (IgnoreGuiInset reports a negative Y). Subtract
        -- it so a frame at holder.AbsolutePosition + local reports exactly that.
        local oGui = previewStore.overlayGui
        local ox = holder.AbsolutePosition.X
            - (oGui and oGui.AbsolutePosition.X or 0)
        local oy = holder.AbsolutePosition.Y
            - (oGui and oGui.AbsolutePosition.Y or 0)
        local clip = previewClipRect(holder)
        local function place(f, lx, ly, lw, lh)
            -- Clip test in holder-gui space, placement in overlay space.
            local gx, gy = holder.AbsolutePosition.X + lx, holder.AbsolutePosition.Y + ly
            local sx, sy = ox + lx, oy + ly
            f.Position = UDim2.fromOffset(math.floor(sx), math.floor(sy))
            f.Size = UDim2.fromOffset(
                math.max(math.floor(lw), 1),
                math.max(math.floor(lh), 1))
            if not previewInClip(clip, gx, gy, lw, lh) then
                f.Visible = false
            end
        end

        if CFG.box.enabled and CFG.box.fill then
            giz.fill.Visible = true
            giz.fill.BackgroundColor3 = colour
            giz.fill.BackgroundTransparency = 0.82
            place(giz.fill, x, y, w, boxH)
        else
            giz.fill.Visible = false
        end

        if CFG.box.enabled and CFG.box.shadow then
            giz.shadow.Visible = true
            place(giz.shadow, x - 2, y - 2, w + 4, boxH + 4)
        else
            giz.shadow.Visible = false
        end

        if CFG.box.enabled then
            giz.box.Visible = true
            giz.boxStroke.Thickness = CFG.box.thickness
            giz.boxStroke.Color = colour
            place(giz.box, x, y, w, boxH)
        else
            giz.box.Visible = false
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
                local hf = giz.corners[(c - 1) * 2 + 1]
                local vf = giz.corners[(c - 1) * 2 + 2]
                hf.Visible = true
                vf.Visible = true
                hf.BackgroundColor3 = colour
                vf.BackgroundColor3 = colour
                place(hf, pts[c][1], pts[c][2], arm, t)
                local vy = (c <= 2) and pts[c][2] or (pts[c][2] - (arm - t))
                local vx = (c % 2 == 1) and pts[c][1] or (pts[c][1] + (arm - t))
                place(vf, vx, vy, t, arm)
            end
        else
            for i = 1, #giz.corners do giz.corners[i].Visible = false end
        end

        if CFG.health.enabled then
            local frac = 0.70 + 0.30 * math.sin(os.clock() * 0.55)
            local hpCol = healthColour(frac)
            giz.hpBg.Visible = true
            place(giz.hpBg, x - 6 * S, y, 3 * S, boxH)
            giz.hpFill.Visible = true
            giz.hpFill.BackgroundColor3 = hpCol
            place(giz.hpFill, x - 6 * S, y + boxH, 3 * S, math.max(boxH * frac, 1))
            if CFG.health.numbers then
                local hpTxt = tostring(math.floor(frac * 100))
                if CFG.info.labels then
                    hpTxt = "<font color='#8A8A96'>PV</font> " .. hpTxt
                end
                giz.hpText.Visible = true
                giz.hpText.Text = hpTxt
                giz.hpText.TextColor3 = hpCol
                place(giz.hpText, x - 54 * S, y + boxH * 0.5 - 6 * S, 46 * S, 12 * S)
            else
                giz.hpText.Visible = false
            end
        else
            giz.hpBg.Visible = false
            giz.hpFill.Visible = false
            giz.hpText.Visible = false
        end

        if CFG.name.enabled then
            local nm = escapeRich((CFG.name.display and LP.DisplayName) or LP.Name or "")
            if #nm > 18 then nm = nm:sub(1, 18) end
            if CFG.name.upper ~= false then nm = nm:upper() end
            local txt = nm
            giz.name.Visible = true
            giz.name.Text = txt
            giz.name.TextColor3 = COL.text
            place(giz.name, x + w * 0.5 - 110 * S, y - 15 * S, 220 * S, 14 * S)
        else
            giz.name.Visible = false
        end

        local flagList = {}
        if CFG.flags.enabled then
            if CFG.flags.crew then flagList[#flagList + 1] = { "CREW", FLAG_COL.CREW } end
            if CFG.flags.safe then flagList[#flagList + 1] = { "SAFE", FLAG_COL.SAFE } end
            if CFG.flags.shield then flagList[#flagList + 1] = { "SHLD", FLAG_COL.SHLD } end
            if CFG.flags.low then flagList[#flagList + 1] = { "LOW", FLAG_COL.LOW } end
        end
        for i = 1, #giz.flags do
            local fl = giz.flags[i]
            local item = flagList[i]
            if item then
                fl.Visible = true
                fl.Text = item[1]
                fl.TextColor3 = item[2]
                place(fl, x + w + 4 * S, y + (i - 1) * 11 * S, 64 * S, 11 * S)
            else
                fl.Visible = false
            end
        end

        local boneCount = 0
        if CFG.skeleton.enabled and giz.bones then
            for i = 1, #giz.bones do
                if boneCount >= PREVIEW_BONE_MAX then break end
                local a, b = giz.bones[i][1], giz.bones[i][2]
                local pa = previewProject(giz, a.Position)
                local pb = previewProject(giz, b.Position)
                if pa and pb then
                    boneCount = boneCount + 1
                    local bf = giz.boneFrames[boneCount]
                    local dx, dy = pb.X - pa.X, pb.Y - pa.Y
                    local len = math.sqrt(dx * dx + dy * dy)
                    bf.Visible = true
                    place(bf, (pa.X + pb.X) * 0.5, (pa.Y + pb.Y) * 0.5, math.max(len, 1), 1)
                    bf.Rotation = math.deg(math.atan2(dy, dx))
                end
            end
        end
        for i = boneCount + 1, #giz.boneFrames do giz.boneFrames[i].Visible = false end

        local headPart = giz.avatar:FindFirstChild("Head")
        if CFG.headDot.enabled and headPart then
            local hp = previewProject(giz, headPart.Position)
            if hp then
                giz.headDot.Visible = true
                place(giz.headDot, hp.X - 2 * S, hp.Y - 2 * S, 4 * S, 4 * S)
            else
                giz.headDot.Visible = false
            end
        else
            giz.headDot.Visible = false
        end

        place(giz.caption, 9 * S, size.Y - 17 * S, 180 * S, 12 * S)
        giz.caption.Visible = true
    end

    local function previewRefreshAll()
        for i = 1, #previewStore.widgets do
            local giz = previewStore.widgets[i]
            if giz.holder.Parent then pcall(previewFrameAvatar, giz) end
        end
    end

    local function previewScheduleRefresh()
        previewStore.token = previewStore.token + 1
        local token = previewStore.token
        local function run()
            if previewStore.token ~= token then return end
            previewRefreshAll()
        end
        task.delay(0.5, run)
        task.delay(2.2, run)
    end

    local function previewBindCharacter(char)
        if not char then return end
        if previewStore.kidConn then pcall(function() previewStore.kidConn:Disconnect() end) end
        previewStore.kidConn = char.ChildAdded:Connect(function(child)
            if child:IsA("Accessory") or child:IsA("Shirt") or child:IsA("Pants")
                or child:IsA("BodyColors") or child:IsA("CharacterMesh")
                or child:IsA("Decal") then
                previewStore.token = previewStore.token + 1
                local token = previewStore.token
                task.delay(0.45, function()
                    if previewStore.token ~= token then return end
                    previewRefreshAll()
                end)
            end
        end)
    end

    previewStore.conn = RunService.RenderStepped:Connect(function()
        local pv = CFG.preview
        local enabled = pv and pv.enabled == true
        local mode = pv and pv.mode or "Off"
        local outsideOn = enabled and (mode == "Both" or mode == "Outside")
        local menuOn = enabled and (mode == "Both" or mode == "In menu")

        local outside = previewStore.outsideWidget
        if outside then outside.holder.Visible = outsideOn end
        local menu = previewStore.menuWidget
        if menu then menu.holder.Visible = menuOn end

        for i = 1, #previewStore.widgets do
            local giz = previewStore.widgets[i]
            if giz.holder.Visible and giz.holder.Parent then
                pcall(previewUpdateWidget, giz)
            else
                pcall(previewHideAll, giz)
            end
        end
    end)

    pcall(previewEnsureOutside)
    previewBindCharacter(LP.Character)

    previewStore.charConn = LP.CharacterAdded:Connect(function(char)
        previewBindCharacter(char)
        previewScheduleRefresh()
    end)

    pcall(function()
        previewStore.appearConn = LP.CharacterAppearanceLoaded:Connect(function()
            previewScheduleRefresh()
        end)
    end)

    local function previewDestroy()
        if previewStore.conn then pcall(function() previewStore.conn:Disconnect() end) end
        previewStore.conn = nil
        if previewStore.charConn then pcall(function() previewStore.charConn:Disconnect() end) end
        previewStore.charConn = nil
        if previewStore.kidConn then pcall(function() previewStore.kidConn:Disconnect() end) end
        previewStore.kidConn = nil
        if previewStore.appearConn then pcall(function() previewStore.appearConn:Disconnect() end) end
        previewStore.appearConn = nil

        for i = #previewStore.widgets, 1, -1 do
            local giz = previewStore.widgets[i]
            for c = 1, #giz.conns do
                pcall(function() giz.conns[c]:Disconnect() end)
            end
            if giz.avatar then pcall(function() giz.avatar:Destroy() end) end
            pcall(function() giz.holder:Destroy() end)
            previewStore.widgets[i] = nil
        end
        if previewStore.outsideGui then pcall(function() previewStore.outsideGui:Destroy() end) end
        previewStore.outsideGui = nil
        if previewStore.overlayGui then pcall(function() previewStore.overlayGui:Destroy() end) end
        previewStore.overlayGui = nil
        previewStore.overlayRoot = nil
        previewStore.outsideWidget = nil
        previewStore.menuWidget = nil
    end

    local previewApi = {
        attach = function(container) previewAttach(container) end,
        rebuild = function() previewScheduleRefresh() end,
        destroy = previewDestroy,
        state = function()
            return {
                enabled = (CFG.preview and CFG.preview.enabled) or false,
                mode = (CFG.preview and CFG.preview.mode) or "Off",
                widgets = #previewStore.widgets,
            }
        end,
    }

    GENV.ESPX = {
        cfg = CFG,
        col = COL,
        flagCol = FLAG_COL,
        preview = previewApi,

        setColour = function(key, color)
            if type(key) ~= "string" or typeof(color) ~= "Color3" then return false end
            if COL[key] == nil then return false end
            COL[key] = color
            if key == "team" then
                FLAG_COL.CREW = color
            elseif key == "accent" then
                FLAG_COL.SAFE = color
                FLAG_COL.SHLD = color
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
            pcall(previewDestroy)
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
    ShowCustomCursor = false,
    TabIconOnly = false,
    TabButtonsStyle = {
        CornerRadius = 4,
        Gap = 2,
        Padding = 4,
    },
    ShowMobileButtons = false,
})

-- Published so the next execution (or another desync build) can drop this
-- window instead of stacking a second set of toggles on top of it.
getgenv().__DESYNC_APP_UNLOAD = function()
    pcall(Library.Unload, Library)
end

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

    -- The library centres the frame once at creation with the viewport it sees
    -- then; a rotation, a notch inset or a touch-drag can leave it half off
    -- screen with only the close button reachable. This puts it back.
    local function fitToViewport()
        local Frame = Window.MainFrame
        local Cam = workspace.CurrentCamera
        if not Frame or not Cam then
            return
        end

        local vp = Cam.ViewportSize
        if vp.X < 64 or vp.Y < 64 then
            return
        end

        local margin = 8
        local w = math.max(math.min(Frame.Size.X.Offset, vp.X - margin * 2), 240)
        local h = math.max(math.min(Frame.Size.Y.Offset, vp.Y - margin * 2), 200)

        if Frame.Size.X.Offset ~= w or Frame.Size.Y.Offset ~= h then
            Frame.Size = UDim2.fromOffset(w, h)
            apply()
        end

        local ax, ay = Frame.AbsolutePosition.X, Frame.AbsolutePosition.Y
        local maxX = math.max(margin, vp.X - w - margin)
        local maxY = math.max(margin, vp.Y - h - margin)
        local x = math.clamp(ax, margin, maxX)
        local y = math.clamp(ay, margin, maxY)

        if math.abs(x - ax) > 0.5 or math.abs(y - ay) > 0.5 then
            Frame.Position = UDim2.fromOffset(x, y)
        end
    end

    function Api.fit()
        fitToViewport()
    end

    -- Watchdog: a single cheap re-apply four times a second keeps the mode
    -- authoritative even if the library rewrites geometry behind our back.
    task.spawn(function()
        while not Library.Unloaded do
            task.wait(0.35)
            apply()
            fitToViewport()
        end
    end)

    task.delay(1, function()
        fitToViewport()

        local Frame = Window.MainFrame
        local Cam = workspace.CurrentCamera
        if Frame and Cam then
            local vp = Cam.ViewportSize
            print(('[desync] viewport %dx%d | frame %dx%d at %d,%d | mobile=%s | toggled=%s')
                :format(vp.X, vp.Y, Frame.AbsoluteSize.X, Frame.AbsoluteSize.Y,
                    Frame.AbsolutePosition.X, Frame.AbsolutePosition.Y,
                    tostring(Library.IsMobile), tostring(Library.Toggled)))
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

-- Menu construction gets its own frame: the main chunk carries ~150 live
-- locals, and Luau caps a function at 200 registers including expression
-- temporaries. Building the tabs inline pushed the chunk over that ceiling,
-- loadstring returned nil ("Out of local registers") and the loader's `()`
-- call surfaced as a bare "attempt to call a nil value" on line 1.
local function buildMenu()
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

-- Both the Combat copies and the Settings copies write the same Config keys.
-- Player list refreshes walk these tables so every lock/blacklist dropdown
-- stays current, not just whichever one Options happens to point at.
local aimMirrors = { locks = {}, blacklists = {} }

local SubAim = CombatTabs:AddTab('Aim')

SubAim:AddToggle('SilentAimEnabled', {
    Text = 'Enable silent aim',
    Default = Config.SilentAimEnabled,
    Callback = function(Value)
        Config.SilentAimEnabled = Value
    end,
})

-- Live state readout: tells you whether the scan is off, blocked (and by what)
-- or holding a target, instead of silent aim dying with no visible reason.
local AimStatus = SubAim:AddLabel('aim: off', true)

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
    Values = { 'Nearest', 'Low HP', 'Looking At Me', 'Crosshair', 'Threat', 'Lock Player' },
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

SubAim:AddDropdown('SilentAimFOVShape', {
    Text = 'FOV shape',
    Values = { 'Circle', 'Square' },
    Default = Config.FOVShape,
    Callback = function(Value)
        Config.FOVShape = Value
    end,
})

SubAim:AddSlider('SilentAimMinDistance', {
    Text = 'Minimum distance',
    Min = 0,
    Max = 200,
    Default = Config.MinDistance,
    Rounding = 0,
    Suffix = ' studs',
    Callback = function(Value)
        Config.MinDistance = Value
    end,
})

SubAim:AddSlider('SilentAimSticky', {
    Text = 'Sticky target',
    Min = 0,
    Max = 1.5,
    Default = Config.TargetSticky,
    Rounding = 1,
    Suffix = ' s',
    Callback = function(Value)
        Config.TargetSticky = Value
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
    Values = { 'Off', 'Current', 'Direct Aim' },
    -- The old dropdown had no Off and never flipped PredictionEnabled, so
    -- changing it did nothing on a fresh load. The mode owns the flag now.
    Default = (Config.PredictionEnabled == false) and 'Off'
        or (Config.PredictionMode or 'Current'),
    Callback = function(Value)
        Config.PredictionMode = Value
        Config.PredictionEnabled = Value ~= 'Off'
    end,
})

-- Slam aim is automatic: the weapon gate and the target's fall state decide.
-- No menu controls here on purpose.

-- Poll the status the heartbeat writes; only touch the label when the string
-- actually changes so Obsidian is not re-laying out the tab four times a second.
task.spawn(function()
    local lastStatus
    while task.wait(0.25) do
        local status = Config.__aimStatus
        if type(status) == 'string' and status ~= lastStatus and AimStatus then
            lastStatus = status
            pcall(function() AimStatus:SetText(status) end)
        end
    end
end)

local SubTargets = CombatTabs:AddTab('Targets')

SubTargets:AddDropdown('SilentAimTargetMode', {
    Text = 'Target mode',
    Values = {
        ['Players Only'] = 'Players only',
        ['Enemies Only'] = 'NPC / enemies only',
        ['Both'] = 'Players + NPC',
    },
    Default = normalizeTargetMode(Config.TargetMode),
    Callback = function(Value)
        Config.TargetMode = normalizeTargetMode(Value)
    end,
})

aimMirrors.locks[#aimMirrors.locks + 1] = SubTargets:AddDropdown('SilentAimLockedPlayer', {
    Text = 'Lock player',
    Values = playerNames(),
    Default = Config.LockedPlayer or 'None',
    Callback = function(Value)
        Config.LockedPlayer = Value
    end,
})

aimMirrors.blacklists[#aimMirrors.blacklists + 1] = SubTargets:AddDropdown('SilentAimPlayerBlacklist', {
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
        local names = playerNames()
        for _, lock in ipairs(aimMirrors.locks) do
            if lock and lock.SetValues then
                pcall(function() lock:SetValues(names) end)
            end
        end
        for _, blacklist in ipairs(aimMirrors.blacklists) do
            if blacklist and blacklist.SetValues then
                pcall(function() blacklist:SetValues(names) end)
            end
        end
    end)
end))

Library:GiveSignal(Players.PlayerRemoving:Connect(function()
    task.delay(0.5, function()
        local names = playerNames()
        for _, lock in ipairs(aimMirrors.locks) do
            if lock and lock.SetValues then
                pcall(function() lock:SetValues(names) end)
            end
        end
        for _, blacklist in ipairs(aimMirrors.blacklists) do
            if blacklist and blacklist.SetValues then
                pcall(function() blacklist:SetValues(names) end)
            end
        end
    end)
end))

local TabESP = Window:AddTab('ESP', ICON_ESP)

local espMirror = {
    enabled = false,
    maxDist = 900,
    colourBy = 'Gamesense',
    showSelf = false,
    showDummies = false,
    refresh = 0.05,
    mobile = { enabled = false },
    box = { enabled = false, fill = false, corners = false, shadow = true, thickness = 1 },
    health = { enabled = false, numbers = true },
    armor = { enabled = false, numbers = true },
    name = { enabled = false },
    info = { enabled = false, weapon = false, icons = false, distance = false },
    flags = { enabled = false, crew = false, safe = false, shield = false, low = false },
    skeleton = { enabled = false },
    headDot = { enabled = false },
    snap = { enabled = false },
    offscreen = { enabled = false },
    glow = { enabled = false, depth = 'AlwaysOnTop', fill = 0.7, outline = 0.15 },
    cars = { enabled = false, dist = 900 },
    loot = { enabled = false, dist = 400, weapons = true, items = true, cash = true },
    preview = { enabled = false, mode = 'Both' },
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
            espSet('box.shadow', true)
            espSet('health.enabled', true)
            espSet('name.enabled', true)
            espSet('skeleton.enabled', true)
            local opts = Library.Options or {}
            for _, key in ipairs({ 'ESP_Box', 'ESP_BoxShadow', 'ESP_Health', 'ESP_InfoName', 'ESP_Skeleton' }) do
                local opt = opts[key]
                if opt and opt.SetValue then pcall(function() opt:SetValue(true) end) end
            end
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
    Values = { 'Gamesense', 'Crew', 'Team', 'Health', 'Distance' },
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

local EspPreview = TabESP:AddRightGroupbox('Preview')

EspPreview:AddToggle('ESP_Preview', {
    Text = 'ESP preview',
    Default = espGet('preview.enabled'),
    Callback = function(Value) espSet('preview.enabled', Value) end,
})

EspPreview:AddDropdown('ESP_PreviewMode', {
    Text = 'Preview position',
    Values = { 'Both', 'Outside', 'In menu' },
    Default = espGet('preview.mode'),
    Callback = function(Value) espSet('preview.mode', Value) end,
})

EspPreview:AddLabel('Outside: drag the panel anywhere')

task.spawn(function()
    local env = (type(getgenv) == 'function' and getgenv()) or _G
    for _ = 1, 240 do
        local live = env.ESPX
        if live and live.preview and live.preview.attach then
            pcall(live.preview.attach, EspPreview.Container)
            return
        end
        task.wait(0.25)
    end
end)

local EspInfo = TabESP:AddRightGroupbox('Info')

EspInfo:AddToggle('ESP_Info', {
    Text = 'Info line',
    Default = espGet('info.enabled'),
    Callback = function(Value) espSet('info.enabled', Value) end,
})

EspInfo:AddToggle('ESP_InfoName', {
    Text = 'Name',
    Default = espGet('name.enabled'),
    Callback = function(Value)
        espSet('name.enabled', Value)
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
    Text = 'SAFE',
    Default = espGet('flags.safe'),
    Callback = function(Value) espSet('flags.safe', Value) end,
})

EspInfo:AddToggle('ESP_FlagsShield', {
    Text = 'SHLD',
    Default = espGet('flags.shield'),
    Callback = function(Value) espSet('flags.shield', Value) end,
})

EspInfo:AddToggle('ESP_FlagsLow', {
    Text = 'LOW',
    Default = espGet('flags.low'),
    Callback = function(Value) espSet('flags.low', Value) end,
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

-- ── Skin unlocker engine ─────────────────────────────────────────────
-- Embedded whole from the standalone build: Modification hooks, palette
-- writer, VFX folders, native configurator tiles. The only change is the
-- tail: the original menu is gone and the engine is exported as
-- getgenv().__DESYNC_SKINS for the Optimizer tab to drive.
do
    local GENV = (type(getgenv) == 'function' and getgenv()) or _G
    -- Re-exec guard: the engine patches Modification, ModificationController
    -- and event signals. Running it twice would stack every wrapper, so the
    -- first run owns the module and later runs reuse its export table.
    if not GENV.__DESYNC_SKINS then
        local engineOk, engineErr = pcall(function()
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local CoreGui = game:GetService("CoreGui")
    local TweenService = game:GetService("TweenService")

    local LocalPlayer = Players.LocalPlayer
    if not LocalPlayer then
    	pcall(function()
    		LocalPlayer = Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    	end)
    	if not LocalPlayer then
    		LocalPlayer = Players.LocalPlayer
    	end
    end

    local function getSafeParent()
    	local target = nil
    	pcall(function()
    		if LocalPlayer then
    			target = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 2)
    		end
    	end)
    	if not target then
    		pcall(function()
    			if gethui then target = gethui() end
    		end)
    	end
    	if not target then
    		pcall(function()
    			target = CoreGui
    		end)
    	end
    	return target or (LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")) or CoreGui
    end

    local parentTarget = getSafeParent()

    pcall(function()
    	local toClean = {"WarzoneSkinChangerLiquid", "WarzoneSkinChangerCompact", "UtopiaSkinChanger", "NamelessSkinChangerUI", "namelessWare_SkinChanger", "SkinChangerKeyPrompt"}
    	for _, name in ipairs(toClean) do
    		pcall(function()
    			if parentTarget and parentTarget:FindFirstChild(name) then parentTarget[name]:Destroy() end
    			local h = gethui and gethui()
    			if h and h:FindFirstChild(name) then h[name]:Destroy() end
    			if CoreGui:FindFirstChild(name) then CoreGui[name]:Destroy() end
    			if LocalPlayer then
    				local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    				if pg and pg:FindFirstChild(name) then pg[name]:Destroy() end
    			end
    		end)
    	end
    end)

    local ItemConfig = nil
    local Modification = nil
    local SkinVFX = nil
    local SkinAppearance = nil
    local ModificationController = nil
    local ModificationsMenu = nil
    local ItemReplicationService = nil
    local SharedSignals = nil

    pcall(function() ItemConfig = require(ReplicatedStorage:WaitForChild("ItemConfig", 3)) end)
    pcall(function() Modification = require(ReplicatedStorage.Util:WaitForChild("Modification", 3)) end)
    pcall(function() SkinVFX = require(ReplicatedStorage.Util:WaitForChild("SkinVFX", 3)) end)
    pcall(function() SkinAppearance = require(ReplicatedStorage.Definitions.Skin:WaitForChild("Appearance", 3)) end)
    pcall(function() ModificationController = require(ReplicatedStorage.Controllers:WaitForChild("ModificationController", 3)) end)
    pcall(function() ModificationsMenu = require(ReplicatedStorage.Controllers.UI:WaitForChild("ModificationsMenu", 3)) end)
    pcall(function() ItemReplicationService = require(ReplicatedStorage:WaitForChild("ItemReplicationService", 3)) end)
    pcall(function() SharedSignals = require(ReplicatedStorage:WaitForChild("SharedSignals", 3)) end)

    local VIOLET = {
        MainBg        = Color3.fromRGB(15, 13, 21),
        SectionBg     = Color3.fromRGB(20, 17, 28),
        CardBg        = Color3.fromRGB(26, 22, 37),
        InputBg       = Color3.fromRGB(12, 10, 17),
        Accent        = Color3.fromRGB(160, 130, 235),
        AccentGlow    = Color3.fromRGB(185, 155, 255),
        AccentDark    = Color3.fromRGB(55, 40, 80),
        BorderMain    = Color3.fromRGB(48, 40, 68),
        BorderSub     = Color3.fromRGB(36, 30, 52),
        BorderBright  = Color3.fromRGB(85, 68, 120),
        TextActive    = Color3.fromRGB(245, 240, 255),
        TextDim       = Color3.fromRGB(175, 165, 195),
        TextMuted     = Color3.fromRGB(125, 115, 145),
        GreenReady    = Color3.fromRGB(140, 225, 175),
        RedStop       = Color3.fromRGB(245, 110, 130),
        RedStopBg     = Color3.fromRGB(36, 20, 28),
        RedStopBorder = Color3.fromRGB(75, 35, 52),
    }

    local TweenFast = TweenInfo.new(0.18, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

    local FruitDefaultColors = {
        ["Dragon (West)"] = {
            Default_Color1 = Color3.fromRGB(255, 85, 0),
            Default_Color2 = Color3.fromRGB(0, 0, 255),
            Default_Color3 = Color3.fromRGB(255, 89, 0),
        },
        ["Dragon (East)"] = {
            Default_Color1 = Color3.fromRGB(255, 85, 0),
            Default_Color2 = Color3.fromRGB(0, 0, 255),
            Default_Color3 = Color3.fromRGB(255, 89, 0),
        },
        ["Portal"] = {
            Default_Color1 = Color3.fromRGB(176, 255, 246),
            Default_Color2 = Color3.fromRGB(84, 189, 255),
            Default_Color3 = Color3.fromRGB(74, 131, 255),
            Default_Color4 = Color3.fromRGB(0, 60, 255),
            Default_Color5 = Color3.fromRGB(102, 118, 255),
            Default_Color6 = Color3.fromRGB(0, 0, 255),
            Default_Color7 = Color3.fromRGB(110, 63, 248),
        },
        ["Lightning (Rumble)"] = {
            Default_Color1 = Color3.fromRGB(0, 255, 255),
            Default_Color2 = Color3.fromRGB(255, 204, 0),
            Default_Color3 = Color3.fromRGB(2, 230, 255),
            Default_Color4 = Color3.fromRGB(153, 241, 255),
            Default_Color5 = Color3.fromRGB(38, 186, 255),
            Default_Color6 = Color3.fromRGB(87, 252, 255),
            Default_Color7 = Color3.fromRGB(57, 219, 255),
        },
        ["Diamond"] = {
            Default_Color1 = Color3.fromRGB(170, 207, 255),
            Default_Color2 = Color3.fromRGB(253, 254, 255),
            Default_Color3 = Color3.fromRGB(180, 220, 255),
        },
        ["Kitsune"] = {
            Default_Color1 = Color3.fromRGB(38, 61, 255),
            Default_Color2 = Color3.fromRGB(61, 103, 255),
            Default_Color3 = Color3.fromRGB(63, 131, 255),
            Default_Color4 = Color3.fromRGB(38, 38, 255),
            Default_Color5 = Color3.fromRGB(214, 109, 38),
            Default_Color6 = Color3.fromRGB(84, 40, 255),
            Default_Color7 = Color3.fromRGB(93, 255, 249),
            Default_Color8 = Color3.fromRGB(255, 33, 36),
            Default_Color9 = Color3.fromRGB(117, 255, 49),
        },
        ["Pain"] = {
            Default_Color1 = Color3.fromRGB(255, 55, 58),
            Default_Color2 = Color3.fromRGB(95, 14, 14),
            Default_Color3 = Color3.fromRGB(255, 114, 112),
        },
        ["Bomb"] = {
            Default_Color1 = Color3.fromRGB(255, 105, 50),
            Default_Color2 = Color3.fromRGB(254, 59, 33),
            Default_Color3 = Color3.fromRGB(255, 144, 70),
        },
        ["Eagle (Falcon)"] = {
            Default_Color1 = Color3.fromRGB(255, 102, 56),
            Default_Color2 = Color3.fromRGB(255, 109, 51),
            Default_Color3 = Color3.fromRGB(253, 115, 58),
        },
        ["Gravity"] = {
            Default_Color1 = Color3.fromRGB(120, 79, 255),
            Default_Color2 = Color3.fromRGB(217, 75, 28),
            Default_Color3 = Color3.fromRGB(29, 113, 50),
            Default_Color4 = Color3.fromRGB(67, 63, 54),
            Default_Color5 = Color3.fromRGB(103, 136, 255),
            Default_Color6 = Color3.fromRGB(221, 135, 255),
            Default_Color7 = Color3.fromRGB(44, 101, 29),
            Default_Color8 = Color3.fromRGB(255, 0, 191),
        },
        ["Ghost"] = {
            Default_Color1 = Color3.fromRGB(81, 255, 0),
            Default_Color2 = Color3.fromRGB(0, 255, 64),
            Default_Color3 = Color3.fromRGB(0, 255, 115),
            Default_Color4 = Color3.fromRGB(35, 255, 174),
            Default_Color5 = Color3.fromRGB(1, 255, 200),
            Default_Color6 = Color3.fromRGB(19, 255, 239),
            Default_Color7 = Color3.fromRGB(0, 240, 255),
            Default_Color8 = Color3.fromRGB(0, 208, 255),
            Default_Color9 = Color3.fromRGB(0, 115, 255),
        },
        ["Magnet"] = {
            Default_Color1 = Color3.fromRGB(23, 46, 255),
            Default_Color2 = Color3.fromRGB(214, 109, 39),
            Default_Color3 = Color3.fromRGB(255, 46, 130),
            Default_Color4 = Color3.fromRGB(105, 35, 255),
            Default_Color5 = Color3.fromRGB(84, 255, 249),
            Default_Color6 = Color3.fromRGB(89, 255, 52),
        },
        ["Blade (Chop)"] = {
            Default_Color1 = Color3.fromRGB(187, 181, 255),
            Default_Color2 = Color3.fromRGB(96, 56, 255),
            Default_Color3 = Color3.fromRGB(92, 42, 255),
            Default_Color4 = Color3.fromRGB(104, 58, 255),
            Default_Color5 = Color3.fromRGB(126, 87, 255),
            Default_Color6 = Color3.fromRGB(92, 42, 255),
            Default_Color7 = Color3.fromRGB(120, 66, 255),
            Default_Color8 = Color3.fromRGB(255, 166, 76),
            Default_Color9 = Color3.fromRGB(120, 66, 255),
        },
        ["Tiger"] = {
            Default_Color1 = Color3.fromRGB(253, 61, 26),
            Default_Color2 = Color3.fromRGB(165, 4, 198),
            Default_Color3 = Color3.fromRGB(154, 86, 255),
            Default_Color4 = Color3.fromRGB(175, 80, 255),
            Default_Color5 = Color3.fromRGB(105, 35, 255),
            Default_Color6 = Color3.fromRGB(195, 45, 255),
            Default_Color7 = Color3.fromRGB(58, 4, 75),
            Default_Color8 = Color3.fromRGB(170, 0, 255),
            Default_Color9 = Color3.fromRGB(56, 11, 109),
        },
        ["Yeti"] = {
            Default_Color1 = Color3.fromRGB(180, 220, 255),
            Default_Color2 = Color3.fromRGB(100, 160, 255),
            Default_Color3 = Color3.fromRGB(240, 250, 255),
        },
        ["Aura"] = {
            Default_Color1 = Color3.fromRGB(255, 255, 255),
            Default_Color2 = Color3.fromRGB(180, 150, 255),
            Default_Color3 = Color3.fromRGB(120, 80, 255),
        }
    }

    local CustomColorways = {
        {
            Name = "Frost Diamond",
            IconColor = Color3.fromRGB(130, 235, 255),
            Colors = { Color3.fromRGB(130, 235, 255) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Cyber Neon",
            IconColor = Color3.fromRGB(255, 10, 140),
            Colors = { Color3.fromRGB(255, 10, 140) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Solar Flare",
            IconColor = Color3.fromRGB(255, 120, 0),
            Colors = { Color3.fromRGB(255, 120, 0) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Toxic Lime",
            IconColor = Color3.fromRGB(180, 255, 20),
            Colors = { Color3.fromRGB(180, 255, 20) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Abyssal Mint",
            IconColor = Color3.fromRGB(0, 255, 185),
            Colors = { Color3.fromRGB(0, 255, 185) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Sakura Bloom",
            IconColor = Color3.fromRGB(255, 175, 215),
            Colors = { Color3.fromRGB(255, 175, 215) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Obsidian Void",
            IconColor = Color3.fromRGB(35, 30, 48),
            Colors = { Color3.fromRGB(35, 30, 48) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Blood Crimson",
            IconColor = Color3.fromRGB(165, 0, 35),
            Colors = { Color3.fromRGB(165, 0, 35) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Rose Gold",
            IconColor = Color3.fromRGB(240, 150, 150),
            Colors = { Color3.fromRGB(240, 150, 150) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Celestial Lavender",
            IconColor = Color3.fromRGB(215, 180, 255),
            Colors = { Color3.fromRGB(215, 180, 255) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Midnight Teal",
            IconColor = Color3.fromRGB(10, 130, 160),
            Colors = { Color3.fromRGB(10, 130, 160) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Molten Copper",
            IconColor = Color3.fromRGB(210, 85, 25),
            Colors = { Color3.fromRGB(210, 85, 25) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Glacial Opal",
            IconColor = Color3.fromRGB(170, 255, 235),
            Colors = { Color3.fromRGB(170, 255, 235) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Phantom Violet",
            IconColor = Color3.fromRGB(110, 15, 210),
            Colors = { Color3.fromRGB(110, 15, 210) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Sunset Amber",
            IconColor = Color3.fromRGB(255, 80, 20),
            Colors = { Color3.fromRGB(255, 80, 20) },
            IsGradient = false,
            Rotation = 0,
        },
        {
            Name = "Shadow Smoke",
            IconColor = Color3.fromRGB(75, 75, 90),
            Colors = { Color3.fromRGB(75, 75, 90) },
            IsGradient = false,
            Rotation = 0,
        }
    }

    local function generateShiftedPalette(cw, defaultMap)
        local count = 0
        for k in pairs(defaultMap) do
            local n = tonumber(k:match("%d+"))
            if n and n > count then count = n end
        end
        if count == 0 then count = 3 end

        local color = (cw.Colors and cw.Colors[1]) or cw.IconColor or Color3.fromRGB(255, 255, 255)
        local shifted = {}
        for i = 1, count do
            shifted["Shifted_Color" .. i] = color
        end
        return shifted, count
    end

    local function makeCustomFruitSkins(fruitKey, fruitName)
        local defs = FruitDefaultColors[fruitName] or FruitDefaultColors["Portal"]
        local list = {}
        for i, cw in ipairs(CustomColorways) do
            local shiftedColors, count = generateShiftedPalette(cw, defs)
            list[#list + 1] = {
                Name = cw.Name,
                Id = "CUSTOM_" .. fruitKey .. "_" .. i,
                IconColor = cw.IconColor,
                Colors = cw.Colors,
                ShiftedColors = shiftedColors,
                ColorCount = count,
                IsGradient = false,
                Rotation = 0,
            }
        end
        return list
    end

    local SkinDB = {
        {
            Fruit = "Dragon (West)",
            AdorneeId = 1435,
            ExactKeys = {"dragon-dragon", "dragon (west)-dragon (west)", "dragon (west)", "dragon"},
            FruitKeys = {"dragon-dragon", "dragon (west)-dragon (west)", "dragon (west)", "dragon"},
            VFXFolderName = "DragonFruitVFXColor",
            CharacterAttribute = "DragonSkin",
            AssetId = "80065135231779",
            Skins = makeCustomFruitSkins("DragonWest", "Dragon (West)"),
        },
        {
            Fruit = "Dragon (East)",
            AdorneeId = 1436,
            ExactKeys = {"dragon-dragon", "dragon (east)-dragon (east)", "dragon (east)", "dragon"},
            FruitKeys = {"dragon-dragon", "dragon (east)-dragon (east)", "dragon (east)", "dragon"},
            VFXFolderName = "DragonFruitVFXColor",
            CharacterAttribute = "DragonSkin",
            AssetId = "80065135231779",
            Skins = makeCustomFruitSkins("DragonEast", "Dragon (East)"),
        },
        {
            Fruit = "Portal",
            AdorneeId = 170,
            ExactKeys = {"portal-portal", "portal"},
            FruitKeys = {"portal-portal", "portal"},
            VFXFolderName = "PortalFruitVFXColor",
            CharacterAttribute = "PortalSkin",
            AssetId = "127042725520668",
            Skins = makeCustomFruitSkins("Portal", "Portal"),
        },
        {
            Fruit = "Lightning (Rumble)",
            AdorneeId = 448,
            ExactKeys = {"lightning-lightning", "rumble-rumble", "lightning", "rumble"},
            FruitKeys = {"lightning-lightning", "rumble-rumble", "lightning", "rumble"},
            VFXFolderName = "LightningFruitVFXColor",
            CharacterAttribute = "LightningSkin",
            Skins = makeCustomFruitSkins("Lightning", "Lightning (Rumble)"),
        },
        {
            Fruit = "Diamond",
            AdorneeId = 208,
            ExactKeys = {"diamond-diamond", "diamond"},
            FruitKeys = {"diamond-diamond", "diamond"},
            VFXFolderName = "DiamondFruitVFXColor",
            CharacterAttribute = "DiamondSkin",
            Skins = makeCustomFruitSkins("Diamond", "Diamond"),
        },
        {
            Fruit = "Kitsune",
            AdorneeIds = {221, 1433},
            ExactKeys = {"kitsune-kitsune", "kitsune"},
            FruitKeys = {"kitsune-kitsune", "kitsune"},
            VFXFolderName = "KitsuneFruitVFXColor",
            CharacterAttribute = "KitsuneSkin",
            Skins = makeCustomFruitSkins("Kitsune", "Kitsune"),
        },
        {
            Fruit = "Pain",
            AdorneeId = 57,
            ExactKeys = {"pain-pain", "pain"},
            FruitKeys = {"pain-pain", "pain"},
            VFXFolderName = "PainFruitVFXColor",
            CharacterAttribute = "PainSkin",
            Skins = makeCustomFruitSkins("Pain", "Pain"),
        },
        {
            Fruit = "Bomb",
            AdorneeId = 25,
            ExactKeys = {"bomb-bomb", "bomb"},
            FruitKeys = {"bomb-bomb", "bomb"},
            VFXFolderName = "BombFruitVFXColor",
            CharacterAttribute = "BombSkin",
            Skins = makeCustomFruitSkins("Bomb", "Bomb"),
        },
        {
            Fruit = "Eagle (Falcon)",
            AdorneeId = 400,
            ExactKeys = {"eagle-eagle", "falcon-falcon", "eagle", "falcon"},
            FruitKeys = {"eagle-eagle", "falcon-falcon", "eagle", "falcon"},
            VFXFolderName = "EagleFruitVFXColor",
            CharacterAttribute = "EagleSkin",
            Skins = makeCustomFruitSkins("Eagle", "Eagle (Falcon)"),
        },
        {
            Fruit = "Gravity",
            AdorneeId = 54,
            ExactKeys = {"gravity-gravity", "gravity"},
            FruitKeys = {"gravity-gravity", "gravity"},
            VFXFolderName = "GravityFruitVFXColor",
            CharacterAttribute = "GravitySkin",
            Skins = makeCustomFruitSkins("Gravity", "Gravity"),
        },
        {
            Fruit = "Ghost",
            AdorneeId = 158,
            ExactKeys = {"ghost-ghost", "ghost"},
            FruitKeys = {"ghost-ghost", "ghost"},
            VFXFolderName = "GhostFruitVFXColor",
            CharacterAttribute = "GhostSkin",
            Skins = makeCustomFruitSkins("Ghost", "Ghost"),
        },
        {
            Fruit = "Magnet",
            AdorneeId = 1515,
            ExactKeys = {"magnet-magnet", "magnet"},
            FruitKeys = {"magnet-magnet", "magnet"},
            VFXFolderName = "MagnetFruitVFXColor",
            CharacterAttribute = "MagnetSkin",
            Skins = makeCustomFruitSkins("Magnet", "Magnet"),
        },
        {
            Fruit = "Blade (Chop)",
            AdorneeId = 31,
            ExactKeys = {"blade-blade", "chop-chop", "blade", "chop"},
            FruitKeys = {"blade-blade", "chop-chop", "blade", "chop"},
            VFXFolderName = "BladeFruitVFXColor",
            CharacterAttribute = "BladeSkin",
            Skins = makeCustomFruitSkins("Blade", "Blade (Chop)"),
        },
        {
            Fruit = "Tiger",
            AdorneeIds = {833, 1432},
            ExactKeys = {"tiger-tiger", "leopard-leopard", "werewolf-werewolf", "tiger", "leopard", "werewolf"},
            FruitKeys = {"tiger-tiger", "leopard-leopard", "werewolf-werewolf", "tiger", "leopard", "werewolf"},
            VFXFolderName = "TigerFruitVFXColor",
            CharacterAttribute = "TigerSkin",
            Skins = makeCustomFruitSkins("Tiger", "Tiger"),
        },
        {
            Fruit = "Yeti",
            AdorneeIds = {229, 1434},
            ExactKeys = {"yeti-yeti", "yeti"},
            FruitKeys = {"yeti-yeti", "yeti"},
            VFXFolderName = "YetiFruitVFXColor",
            CharacterAttribute = "YetiSkin",
            Skins = makeCustomFruitSkins("Yeti", "Yeti"),
        },
        {
            Fruit = "Aura",
            AdorneeId = 1445,
            ExactKeys = {"aura"},
            FruitKeys = {"aura"},
            VFXFolderName = "AuraFruitVFXColor",
            CharacterAttribute = "AuraSkin",
            Skins = makeCustomFruitSkins("Aura", "Aura"),
        }
    }

    local COLOR_MAP = {
        ["pink"] = Color3.fromRGB(255, 130, 210),
        ["orange"] = Color3.fromRGB(255, 150, 40),
        ["blue"] = Color3.fromRGB(80, 160, 255),
        ["red"] = Color3.fromRGB(255, 65, 65),
        ["yellow"] = Color3.fromRGB(255, 225, 50),
        ["green"] = Color3.fromRGB(70, 220, 90),
        ["purple"] = Color3.fromRGB(180, 90, 255),
        ["violet"] = Color3.fromRGB(165, 75, 240),
        ["cyan"] = Color3.fromRGB(85, 230, 255),
        ["frost"] = Color3.fromRGB(90, 230, 255),
        ["frostbite"] = Color3.fromRGB(90, 230, 255),
        ["emerald"] = Color3.fromRGB(45, 225, 125),
        ["ruby"] = Color3.fromRGB(255, 55, 75),
        ["topaz"] = Color3.fromRGB(255, 190, 45),
        ["blood"] = Color3.fromRGB(230, 45, 60),
        ["ember"] = Color3.fromRGB(255, 110, 30),
        ["divine"] = Color3.fromRGB(255, 255, 255),
        ["white"] = Color3.fromRGB(255, 255, 255),
    }

    local OfficialSkinsByAdornee = {}
    local AllOfficialSkinsList = {}

    local function populateOfficialSkins()
        if not ItemConfig then
            pcall(function() ItemConfig = require(ReplicatedStorage:WaitForChild("ItemConfig", 3)) end)
        end
        if not ItemConfig then return end
        table.clear(OfficialSkinsByAdornee)
        table.clear(AllOfficialSkinsList)
        for id = 1, 3000 do
            local ok, itemOpt = pcall(ItemConfig.match, id)
            if ok and itemOpt and itemOpt.asNullable then
                local item = itemOpt:asNullable()
                if item and item.Index and (item.Index.IdType == "Skin" or item.Index.IdType == "Mutation" or item.Index.IdType == "Equipment") then
                    local ad = (item.Skin and item.Skin.Adornee) or (item.Mutation and item.Mutation.Adornee) or (item.Equipment and item.Equipment.Adornee)
                    if ad then
                        local isChrom = item.Skin and item.Skin.IsChromatic or false
                        local dName = (item.Display and item.Display.Name) or item.Index.StorageKey or ("Skin #" .. id)
                        local iconCol = nil
                        local dLower = dName:lower()
                        local sKeyLower = (item.Index and item.Index.StorageKey or ""):lower()

                        if dLower:find("divine") or sKeyLower:find("divine") or dLower:find("white") then
                            iconCol = Color3.fromRGB(255, 255, 255)
                        elseif isChrom then
                            iconCol = Color3.fromRGB(255, 120, 220)
                        else
                            for k, c in pairs(COLOR_MAP) do
                                if dLower:find(k, 1, true) or sKeyLower:find(k, 1, true) then
                                    iconCol = c
                                    break
                                end
                            end
                            if not iconCol and SkinAppearance and SkinAppearance.match then
                                local okApp, aOpt = pcall(SkinAppearance.match, id)
                                if okApp and aOpt and aOpt.asNullable then
                                    local a = aOpt:asNullable()
                                    if a and a.Palette and (a.Palette.Shifted_Color2 or a.Palette.Shifted_Color1) then
                                        iconCol = a.Palette.Shifted_Color2 or a.Palette.Shifted_Color1
                                    end
                                end
                            end
                        end
                        iconCol = iconCol or Color3.fromRGB(160, 130, 235)
                        local skinEntry = {
                            Id = id,
                            ModId = id,
                            Name = dName .. (isChrom and " (Chromatic)" or ""),
                            RawName = dName,
                            IsOfficial = true,
                            IsChromatic = isChrom,
                            AdorneeId = ad,
                            StorageKey = item.Index.StorageKey,
                            IconColor = iconCol,
                            DisplaySprite = (item.Display and item.Display.Sprite) or (item.Skin and item.Skin.EquippedAdorneeSprite),
                            EquippedAdorneeSprite = item.Skin and item.Skin.EquippedAdorneeSprite,
                        }
                        if not OfficialSkinsByAdornee[ad] then
                            OfficialSkinsByAdornee[ad] = {}
                        end
                        table.insert(OfficialSkinsByAdornee[ad], skinEntry)
                        table.insert(AllOfficialSkinsList, skinEntry)
                    end
                end
            end
        end
    end

    pcall(populateOfficialSkins)

    local function getDefaultFruitSprite(fruitData)
        if not fruitData then return nil end
        local targetAd = fruitData.AdorneeId or (fruitData.AdorneeIds and fruitData.AdorneeIds[1])
        if targetAd and ItemConfig then
            local ok, adItem = pcall(function() return ItemConfig.match(targetAd):asNullable() end)
            if ok and adItem and adItem.Display and adItem.Display.Sprite then
                return adItem.Display.Sprite
            end
        end
        return nil
    end

    local function getSkinCardSprite(modId)
        if not modId or not ItemConfig then return nil end
        local item = nil
        pcall(function() item = ItemConfig.match(modId):asNullable() end)
        if item and item.Display and item.Display.Sprite then
            return item.Display.Sprite
        end
        return nil
    end

    local function findFruitByModId(modId)
        if not modId then return nil end
        local item = nil
        pcall(function()
            if ItemConfig then item = ItemConfig.match(modId):asNullable() end
        end)
        local adorneeId = (item and item.Skin and item.Skin.Adornee) or (item and item.Mutation and item.Mutation.Adornee) or (item and item.Equipment and item.Equipment.Adornee)
        for _, f in ipairs(SkinDB) do
            if adorneeId and (f.AdorneeId == adorneeId or (f.AdorneeIds and table.find(f.AdorneeIds, adorneeId))) then
                return f
            end
        end
        local fruitRaw = LocalPlayer:FindFirstChild("Data") and LocalPlayer.Data:FindFirstChild("DevilFruit") and LocalPlayer.Data.DevilFruit.Value or ""
        if fruitRaw ~= "" then
            for _, f in ipairs(SkinDB) do
                for _, k in ipairs(f.ExactKeys or f.FruitKeys or {}) do
                    if fruitRaw:lower():find(k:lower(), 1, true) then
                        return f
                    end
                end
            end
        end
        return SkinDB[selectedFruitIndex]
    end

    local function findFruitByToolName(toolName)
        if not toolName or toolName == "" then return nil end
        local tLower = toolName:lower()
        for _, f in ipairs(SkinDB) do
            for _, k in ipairs(f.ExactKeys or f.FruitKeys or {f.Fruit}) do
                local kl = k:lower()
                if tLower == kl or tLower == kl .. "-" .. kl or tLower:find(kl, 1, true) then
                    return f
                end
            end
        end
        return nil
    end

    local function getSkinColor(skinOrModId)
        if not skinOrModId then return Color3.fromRGB(255, 255, 255) end
        if type(skinOrModId) == "table" then
            if skinOrModId.IconColor then return skinOrModId.IconColor end
            if skinOrModId.Colors and #skinOrModId.Colors > 0 then return skinOrModId.Colors[1] end
        end
        local modId = type(skinOrModId) == "table" and (skinOrModId.ModId or skinOrModId.Id) or (type(skinOrModId) == "number" and skinOrModId)
        if modId then
            for _, s in ipairs(AllOfficialSkinsList or {}) do
                if s.ModId == modId and s.IconColor then
                    return s.IconColor
                end
            end
            if ItemConfig then
                local ok, itemOpt = pcall(ItemConfig.match, modId)
                if ok and itemOpt and itemOpt.asNullable then
                    local item = itemOpt:asNullable()
                    if item then
                        local dName = (item.Display and item.Display.Name or ""):lower()
                        local sKey = (item.Index and item.Index.StorageKey or ""):lower()
                        if dName:find("divine") or sKey:find("divine") or dName:find("white") then
                            return Color3.fromRGB(255, 255, 255)
                        end
                        for k, c in pairs(COLOR_MAP) do
                            if dName:find(k, 1, true) or sKey:find(k, 1, true) then
                                return c
                            end
                        end
                        if SkinAppearance and SkinAppearance.match then
                            local okApp, aOpt = pcall(SkinAppearance.match, modId)
                            if okApp and aOpt and aOpt.asNullable then
                                local a = aOpt:asNullable()
                                if a and a.Palette and (a.Palette.Shifted_Color2 or a.Palette.Shifted_Color1) then
                                    return a.Palette.Shifted_Color2 or a.Palette.Shifted_Color1
                                end
                            end
                        end
                    end
                end
            end
        end
        if IconCustomActive and CustomIconColor then
            return CustomIconColor
        end
        return Color3.fromRGB(255, 255, 255)
    end

    local function getSkinFruitVisual(skinOrModId, targetFruit)
        local modId = type(skinOrModId) == "table" and (skinOrModId.ModId or skinOrModId.Id) or (type(skinOrModId) == "number" and skinOrModId)
        local activeSkinObj = type(skinOrModId) == "table" and skinOrModId or nil
        if not targetFruit and modId then
            targetFruit = findFruitByModId(modId)
        end
        if not targetFruit then
            targetFruit = SkinDB[selectedFruitIndex]
        end

        local defaultSprite = getDefaultFruitSprite(targetFruit)
        if not skinOrModId then
            return defaultSprite, Color3.fromRGB(255, 255, 255)
        end

        if modId and ItemConfig and type(modId) == "number" then
            local item = nil
            pcall(function() item = ItemConfig.match(modId):asNullable() end)
            if item then
                local isPortalDivine = (modId == 1049) or ((item.Display and item.Display.Name or ""):lower():find("divine"))
                if isPortalDivine then
                    local divineSprite = {
                        Image = "rbxassetid://135130168384195",
                        ImageRectOffset = Vector2.new(153, 1),
                        ImageRectSize = Vector2.new(150, 150),
                    }
                    return divineSprite, Color3.fromRGB(255, 255, 255)
                end

                local eqSprite = item.Skin and item.Skin.EquippedAdorneeSprite
                if eqSprite and eqSprite.Image and eqSprite.Image ~= "" then
                    return eqSprite, Color3.fromRGB(255, 255, 255)
                end

                if item.Display and item.Display.Sprite and item.Display.Sprite.Image and item.Display.Sprite.Image ~= "" then
                    return item.Display.Sprite, Color3.fromRGB(255, 255, 255)
                end
            end
        end

        local isPortal = targetFruit and (targetFruit.Fruit == "Portal" or tostring(targetFruit):find("Portal"))
        local isDivine = (modId == 1049) or (activeSkinObj and tostring(activeSkinObj.Name):lower():find("divine"))
        if isPortal and isDivine then
            local divineSprite = {
                Image = "rbxassetid://135130168384195",
                ImageRectOffset = Vector2.new(153, 1),
                ImageRectSize = Vector2.new(150, 150),
            }
            return divineSprite, Color3.fromRGB(255, 255, 255)
        end

        local skinCol = getSkinColor(skinOrModId)
        return defaultSprite, skinCol
    end

    local function getBestSpriteForSkin(skinOrModId)
        local sprite, _ = getSkinFruitVisual(skinOrModId)
        return sprite
    end

    local function getSkinEatenToolVisual(skinOrModId, targetFruit)
        if not skinOrModId then return nil, Color3.fromRGB(255, 255, 255) end

        local modId = type(skinOrModId) == "table" and (skinOrModId.ModId or skinOrModId.Id) or (type(skinOrModId) == "number" and skinOrModId)
        local activeSkinObj = type(skinOrModId) == "table" and skinOrModId or nil

        local isPortal = targetFruit and (targetFruit.Fruit == "Portal" or tostring(targetFruit):find("Portal"))
        local isDivine = (modId == 1049) or (activeSkinObj and tostring(activeSkinObj.Name):lower():find("divine"))

        if isPortal and isDivine then
            local divinePortalSprite = {
                Image = "rbxassetid://128233754541330",
                ImageRectOffset = Vector2.new(761, 457),
                ImageRectSize = Vector2.new(150, 150),
            }
            return divinePortalSprite, Color3.fromRGB(255, 255, 255)
        end

        if modId and ItemConfig and type(modId) == "number" then
            local item = nil
            pcall(function() item = ItemConfig.match(modId):asNullable() end)
            if item and item.Skin and item.Skin.EquippedAdorneeSprite then
                local eqSprite = item.Skin.EquippedAdorneeSprite
                if eqSprite.Image and eqSprite.Image ~= "" then
                    return eqSprite, Color3.fromRGB(255, 255, 255)
                end
            end
        end

        return nil, getSkinColor(skinOrModId)
    end

    local function getOfficialSkinsForFruit(fruitData)
        local list = {}
        local targetAdornees = {}
        if fruitData.AdorneeId then table.insert(targetAdornees, fruitData.AdorneeId) end
        if fruitData.AdorneeIds then
            for _, ad in ipairs(fruitData.AdorneeIds) do table.insert(targetAdornees, ad) end
        end
        for _, targetAd in ipairs(targetAdornees) do
            local skins = OfficialSkinsByAdornee[targetAd]
            if skins then
                for _, s in ipairs(skins) do
                    table.insert(list, s)
                end
            end
        end
        return list
    end

    pcall(populateOfficialSkins)

    for _, fd in ipairs(SkinDB) do
        fd.OfficialSkins = getOfficialSkinsForFruit(fd)
        fd.CustomSkins = fd.Skins
    end

    local IconCustomActive = false
    local CustomIconColor = Color3.fromRGB(255, 255, 255)
    local CurrentActiveSkin = nil

    local VfxActive = false
    local ColorConns = {}
    local TrackedEffects = {}
    local SessionId = 0

    local selectedFruitIndex = 1
    local activeFruitIndex = nil
    local activeSkinData = nil

    local IconHue, IconSat, IconVal = 0.8, 0.85, 1.0
    local CurrentIconColor = Color3.fromHSV(IconHue, IconSat, IconVal)
    local CurrentFruitColor = CurrentIconColor

    local VfxHue, VfxSat, VfxVal = 0.75, 0.85, 1.0
    local CurrentVfxColor = Color3.fromHSV(VfxHue, VfxSat, VfxVal)
    local VfxSecHue, VfxSecSat, VfxSecVal = 0.52, 0.85, 1.0
    local CurrentVfxSecColor = Color3.fromHSV(VfxSecHue, VfxSecSat, VfxSecVal)

    local IGNORED_NAMES = { ["Border"] = true, ["OutterGlow"] = true, ["InnerGlow"] = true, ["More"] = true }

    local function getAssetIdNumber(assetStr)
        if not assetStr then return "" end
        return string.match(tostring(assetStr), "%d+") or ""
    end

    local function getToolByName(name)
        if not name or name == "" then return nil end
        local char = LocalPlayer.Character
        if char then
            local t = char:FindFirstChild(name)
            if t and t:IsA("Tool") then return t end
        end
        local bp = LocalPlayer:FindFirstChild("Backpack")
        if bp then
            local t = bp:FindFirstChild(name)
            if t and t:IsA("Tool") then return t end
        end
        return nil
    end

    local NON_FRUIT_TOOLTIPS = {
        ["Sword"] = true,
        ["Gun"] = true,
        ["Melee"] = true,
        ["Wear"] = true,
    }

    local WEAPON_NAMES_LIST = {
        -- Melee fighting styles
        "godhuman", "sanguine", "dragon talon", "electric claw", "sharkman karate", "sharkman",
        "death step", "superhuman", "dragon breath", "water kung fu", "dark step", "electro",
        "combat", "kung fu", "black leg", "karate",
        -- Swords
        "cursed dual", "cdk", "dark blade", "yoru", "true triple", "triple katana",
        "dual katana", "katana", "cutlass", "iron mace", "shark saw", "pipe", "warden",
        "dual-headed", "bisento", "soul cane", "saber", "gravity cane", "jitte",
        "longsword", "rengoku", "wando", "shisui", "saddi", "midnight blade",
        "hallow scythe", "yama", "tushita", "shark anchor", "fox lamp", "spikey trident",
        "dragon trident", "buddy sword", "canvander", "twin hooks", "koko",
        "sword", "scythe", "trident", "dagger",
        -- Guns
        "soul guitar", "acidum", "kabucha", "serpent bow", "bizarre rifle", "slingshot",
        "musket", "flintlock", "cannon", "bazooka", "rifle", "pistol", "blaster", "bullet",
        "muzzle", "gun", "bow",
        -- Weapon equipment folders / parts / attacks
        "equippedweapon", "unequippedweapon", "sheath", "holster", "weapon", "melee",
        "slash", "slice", "thrust", "pierce", "arrow", "pellet", "punch", "kick",
        "fist", "combo", "shot"
    }

    local function isToolBloxFruit(tool)
        if not tool or not tool:IsA("Tool") then return false end
        if NON_FRUIT_TOOLTIPS[tool.ToolTip] then return false end
        if tool.ToolTip == "Blox Fruit" then return true end

        local tName = tool.Name:lower()
        for _, wName in ipairs(WEAPON_NAMES_LIST) do
            if tName:find(wName, 1, true) then
                return false
            end
        end

        if string.find(tool.Name, "^[%w%s%(%)]+%-[%w%s%(%)]+$") and not tool.Name:find("V2") then
            return true
        end
        return false
    end

    local function isFruitHeldInHand(fruitData)
        if not fruitData then return false end
        local char = LocalPlayer.Character
        if not char then return false end

        local tool = char:FindFirstChildOfClass("Tool")
        if tool and isToolBloxFruit(tool) then
            local tName = tool.Name:lower()
            for _, key in ipairs(fruitData.ExactKeys or fruitData.FruitKeys or {fruitData.Fruit}) do
                local keyLower = key:lower()
                if tName == keyLower or tName == keyLower .. "-" .. keyLower then
                    return true
                end
            end
        end

        if fruitData.Fruit:find("Dragon") then
            if char:FindFirstChild("WesternDragonRig") or char:FindFirstChild("EasternBloxfruitsDragon")
               or char:FindFirstChild("DragonTransformation") then
                return true
            end
            local cChar = workspace:FindFirstChild("Characters") and workspace.Characters:FindFirstChild(LocalPlayer.Name)
            if cChar and (cChar:FindFirstChild("WesternDragonRig") or cChar:FindFirstChild("EasternBloxfruitsDragon")) then
                return true
            end
        elseif fruitData.Fruit:find("Kitsune") then
            if char:FindFirstChild("KitsuneRig") or char:FindFirstChild("Empyrean") then
                return true
            end
        end

        return false
    end

    local function hasFruitEaten(fruitData)
        if not fruitData then return false end
        local df = LocalPlayer:FindFirstChild("Data") and LocalPlayer.Data:FindFirstChild("DevilFruit") and LocalPlayer.Data.DevilFruit.Value
        if df and df ~= "" then
            local dfLower = df:lower()
            for _, key in ipairs(fruitData.ExactKeys or fruitData.FruitKeys or {fruitData.Fruit}) do
                local keyLower = key:lower()
                if dfLower == keyLower or dfLower == keyLower .. "-" .. keyLower or dfLower:find(keyLower, 1, true) then
                    return true
                end
            end
        end
        return false
    end

    local function hasFruitInBackpack(fruitData)
        if not fruitData then return false end
        local bp = LocalPlayer:FindFirstChild("Backpack")
        if bp then
            for _, t in ipairs(bp:GetChildren()) do
                if isToolBloxFruit(t) then
                    local tName = t.Name:lower()
                    for _, key in ipairs(fruitData.ExactKeys or fruitData.FruitKeys or {fruitData.Fruit}) do
                        local keyLower = key:lower()
                        if tName == keyLower or tName == keyLower .. "-" .. keyLower then
                            return true
                        end
                    end
                end
            end
        end
        return false
    end

    local function isFruitMatching(fruitData)
        return isFruitHeldInHand(fruitData) or hasFruitEaten(fruitData) or hasFruitInBackpack(fruitData)
    end

    local function slotMatchesFruit(slot, fruitData)
        if not slot or not fruitData then return false end
        local itemName = slot:GetAttribute("ItemName") or ""
        if itemName == "" then return false end

        local tool = getToolByName(itemName)
        if tool then
            if not isToolBloxFruit(tool) then
                return false
            end
        end

        local itemLower = itemName:lower()
        for _, key in ipairs(fruitData.ExactKeys or fruitData.FruitKeys or {}) do
            local keyLower = key:lower()
            if itemLower == keyLower or itemLower == keyLower .. "-" .. keyLower or itemLower:find(keyLower, 1, true) then
                return true
            end
        end

        if fruitData.Fruit and itemLower:find(fruitData.Fruit:lower(), 1, true) then
            return true
        end

        if fruitData.AssetId then
            local img = slot:FindFirstChild("Image") or slot:FindFirstChildWhichIsA("ImageLabel")
            local currentAsset = img and getAssetIdNumber(img.Image)
            if currentAsset ~= "" and currentAsset == fruitData.AssetId then
                return true
            end
        end

        return false
    end

    local EXACT_BLACKLIST = {
        ["Handle"] = true, ["Blade"] = true, ["HitBox"] = true,
        ["LeftHand"] = true, ["RightHand"] = true, ["LeftFoot"] = true, ["RightFoot"] = true,
        ["LeftArm"] = true, ["RightArm"] = true, ["LeftLeg"] = true, ["RightLeg"] = true,
        ["LowerTorso"] = true, ["UpperTorso"] = true, ["HumanoidRootPart"] = true, ["Head"] = true,
    }

    local weaponCheckCache = setmetatable({}, { __mode = "k" })

    local function isWeaponRelated(inst, targetFruit)
        if not inst then return false end
        local cached = weaponCheckCache[inst]
        if cached ~= nil then return cached end

        -- 1. Check if inside ANY Tool that is not a Blox Fruit
        local tool = inst:FindFirstAncestorOfClass("Tool")
        if tool then
            if not isToolBloxFruit(tool) then
                weaponCheckCache[inst] = true
                return true
            end
        end

        -- 2. Accessories are never fruit visual effects
        if inst:FindFirstAncestorOfClass("Accessory") then
            weaponCheckCache[inst] = true
            return true
        end

        -- 3. Check ancestry names up to 10 levels for weapon keywords
        local isChop = targetFruit and (targetFruit.Fruit == "Blade (Chop)" or (targetFruit.Name and targetFruit.Name:find("Chop")))
        local cur = inst
        local depth = 0
        while cur and cur ~= workspace and depth < 10 do
            if cur:IsA("Tool") and not isToolBloxFruit(cur) then
                weaponCheckCache[inst] = true
                return true
            end

            local cName = cur.Name:lower()
            for _, wName in ipairs(WEAPON_NAMES_LIST) do
                if not (isChop and (wName == "slice" or wName == "slash")) then
                    if cName:find(wName, 1, true) then
                        weaponCheckCache[inst] = true
                        return true
                    end
                end
            end

            cur = cur.Parent
            depth = depth + 1
        end

        weaponCheckCache[inst] = false
        return false
    end

    local function isBlacklisted(inst, targetFruit)
        if not inst then return true end
        if EXACT_BLACKLIST[inst.Name] then return true end
        if isWeaponRelated(inst, targetFruit) then return true end
        return false
    end

    local FruitVFXKeywords = {
        ["Dragon (West)"] = { "dragon", "heatwave", "fireshower", "draco", "western", "eastern" },
        ["Dragon (East)"] = { "dragon", "heatwave", "fireshower", "draco", "western", "eastern" },
        ["Portal"] = { "portal", "rift", "dimension", "worldwarp", "parallel" },
        ["Lightning (Rumble)"] = { "lightning", "rumble", "thunder", "spark", "electric" },
        ["Diamond"] = { "diamond", "encase", "shard" },
        ["Kitsune"] = { "kitsune", "foxfire", "empyrean", "tails" },
        ["Pain"] = { "pain", "repel" },
        ["Bomb"] = { "bomb", "explode", "landmine" },
        ["Eagle (Falcon)"] = { "eagle", "falcon", "feather" },
        ["Gravity"] = { "gravity", "meteor", "push", "pull" },
        ["Ghost"] = { "ghost", "spirit", "haunt", "wander" },
        ["Magnet"] = { "magnet", "magnetic" },
        ["Blade (Chop)"] = { "chop", "blade", "slice" },
        ["Tiger"] = { "tiger", "werewolf", "leopard", "claw", "pounce" },
        ["Yeti"] = { "yeti", "blizzard", "frost", "avalanche" },
        ["Aura"] = { "aura" },
    }

    local LastPlayerActionTime = 0
    local function recordPlayerAction()
        LastPlayerActionTime = os.clock()
    end

    pcall(function()
        UserInputService.InputBegan:Connect(function(input, gpe)
            if gpe then return end
            local k = input.KeyCode
            if k == Enum.KeyCode.Z or k == Enum.KeyCode.X or k == Enum.KeyCode.C or k == Enum.KeyCode.V or k == Enum.KeyCode.F then
                recordPlayerAction()
            elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                recordPlayerAction()
            end
        end)
    end)

    local function bindActionWatcher(c)
        if not c then return end
        pcall(function()
            local h = c:FindFirstChildOfClass("Humanoid") or c:WaitForChild("Humanoid", 2)
            if h then
                h.AnimationPlayed:Connect(function()
                    recordPlayerAction()
                end)
            end
            c.ChildAdded:Connect(function(child)
                if child:IsA("Tool") then
                    child.Activated:Connect(function()
                        recordPlayerAction()
                    end)
                end
            end)
            for _, t in ipairs(c:GetChildren()) do
                if t:IsA("Tool") then
                    t.Activated:Connect(function()
                        recordPlayerAction()
                    end)
                end
            end
        end)
    end

    if LocalPlayer.Character then
        bindActionWatcher(LocalPlayer.Character)
    end
    LocalPlayer.CharacterAdded:Connect(function(ch)
        bindActionWatcher(ch)
    end)

    local function isEffectFromOtherPlayer(inst)
        if not inst then return false end

        local inWorldOrigin = workspace:FindFirstChild("_WorldOrigin") and inst:IsDescendantOf(workspace._WorldOrigin)

        if not inWorldOrigin then
            for _, pl in ipairs(Players:GetPlayers()) do
                if pl ~= LocalPlayer and pl.Character then
                    if inst == pl.Character or inst:IsDescendantOf(pl.Character) then
                        return true
                    end
                end
            end

            local charsFolder = workspace:FindFirstChild("Characters")
            if charsFolder then
                for _, c in ipairs(charsFolder:GetChildren()) do
                    if c ~= LocalPlayer.Character and c.Name ~= LocalPlayer.Name then
                        if inst == c or inst:IsDescendantOf(c) then
                            return true
                        end
                    end
                end
            end
        end

        local cur = inst
        local depth = 0
        while cur and cur ~= workspace and depth < 8 do
            local cAttr = cur:GetAttribute("Creator") or cur:GetAttribute("User") or cur:GetAttribute("Owner") or cur:GetAttribute("Player") or cur:GetAttribute("PlayerName") or cur:GetAttribute("Attacker")
            if cAttr then
                local strAttr = tostring(cAttr)
                if strAttr ~= LocalPlayer.Name and strAttr ~= tostring(LocalPlayer.UserId) then
                    return true
                end
            end

            for _, tagVal in ipairs({"Creator", "User", "Owner", "Player", "OriginalPlayer", "Attacker"}) do
                local child = cur:FindFirstChild(tagVal)
                if child then
                    if child:IsA("ObjectValue") and child.Value then
                        if child.Value ~= LocalPlayer and child.Value ~= LocalPlayer.Character then
                            return true
                        end
                    elseif child:IsA("StringValue") and child.Value ~= "" then
                        if child.Value ~= LocalPlayer.Name then
                            return true
                        end
                    end
                end
            end

            local cName = cur.Name
            if cName ~= LocalPlayer.Name and not cName:find(LocalPlayer.Name, 1, true) then
                for _, pl in ipairs(Players:GetPlayers()) do
                    if pl ~= LocalPlayer and pl.Name ~= "" and pl.Name:len() >= 3 then
                        if cName == pl.Name or cName:find(pl.Name, 1, true) then
                            return true
                        end
                    end
                end
            end

            cur = cur.Parent
            depth = depth + 1
        end

        return false
    end

    local function isFruitRigOrFolder(inst, targetFruit)
        if not inst then return false end
        local tf = targetFruit or (activeFruitIndex and SkinDB[activeFruitIndex]) or SkinDB[selectedFruitIndex]
        local cur = inst
        local depth = 0
        while cur and cur ~= workspace and depth < 8 do
            local n = cur.Name
            if n == "FruitVFXColor" or n == "DracoRaceVFXColors"
               or n == "WesternDragonRig" or n == "EasternBloxfruitsDragon"
               or n == "DragonTransformation" or n == "WingV2"
               or n == "KitsuneRig" or n == "Empyrean" or n == "KitsuneTail" then
                return true
            end
            if tf and tf.VFXFolderName and n == tf.VFXFolderName then
                return true
            end
            cur = cur.Parent
            depth = depth + 1
        end
        return false
    end

    local function matchesFruitKeywords(inst, targetFruit)
        if not inst then return false end
        local tf = targetFruit or (activeFruitIndex and SkinDB[activeFruitIndex]) or SkinDB[selectedFruitIndex]
        if not tf then return false end

        local fruitName = tf.Fruit or ""
        local kwList = FruitVFXKeywords[fruitName]
        if not kwList then
            kwList = {}
            for _, k in ipairs(tf.ExactKeys or tf.FruitKeys or {fruitName}) do
                local baseK = string.split(k, "-")[1] or k
                table.insert(kwList, baseK:lower())
            end
        end

        local cur = inst
        local depth = 0
        while cur and cur ~= workspace and depth < 6 do
            local cName = cur.Name:lower()
            for _, kw in ipairs(kwList) do
                if cName:find(kw, 1, true) then
                    return true
                end
            end
            cur = cur.Parent
            depth = depth + 1
        end
        return false
    end

    local function isEffectMine(inst, targetFruit)
        if not inst then return false end

        local tf = targetFruit or (activeFruitIndex and SkinDB[activeFruitIndex]) or SkinDB[selectedFruitIndex]
        local char = LocalPlayer.Character
        local charsFolder = workspace:FindFirstChild("Characters")
        local myCChar = charsFolder and charsFolder:FindFirstChild(LocalPlayer.Name)

        -- 1. If inside Character
        local inChar = (char and inst:IsDescendantOf(char)) or (myCChar and inst:IsDescendantOf(myCChar))
        if inChar then
            if isWeaponRelated(inst, tf) then
                return false
            end
            local tool = inst:FindFirstAncestorOfClass("Tool")
            if tool then
                return isToolBloxFruit(tool)
            end
            if inst:FindFirstAncestorOfClass("Accessory") then
                return false
            end
            if isFruitRigOrFolder(inst, tf) then
                return true
            end
            local equippedTool = (char and char:FindFirstChildOfClass("Tool")) or (myCChar and myCChar:FindFirstChildOfClass("Tool"))
            if equippedTool and not isToolBloxFruit(equippedTool) then
                return false
            end
            return matchesFruitKeywords(inst, tf)
        end

        -- 2. If outside character: player must have performed an action recently (within 3s)
        if os.clock() - LastPlayerActionTime > 3.0 then
            return false
        end

        if not inst:IsDescendantOf(workspace) then
            return false
        end

        -- 3. Outside attacks MUST match target fruit keywords (Fast-rejection!)
        if not matchesFruitKeywords(inst, tf) then
            return false
        end

        -- 4. Check weapons & accessories exclusion
        if isWeaponRelated(inst, tf) then
            return false
        end

        -- 5. Check if explicitly mine via tag or name
        local isExplicitlyMine = false
        local cur = inst
        local depth = 0
        while cur and cur ~= workspace and depth < 8 do
            local cName = cur.Name
            if cName:find(LocalPlayer.Name, 1, true) then
                isExplicitlyMine = true
                break
            end
            local cAttr = cur:GetAttribute("Creator") or cur:GetAttribute("User") or cur:GetAttribute("Owner") or cur:GetAttribute("Player") or cur:GetAttribute("PlayerName")
            if cAttr and (tostring(cAttr) == LocalPlayer.Name or tostring(cAttr) == tostring(LocalPlayer.UserId)) then
                isExplicitlyMine = true
                break
            end
            for _, tagVal in ipairs({"Creator", "User", "Owner", "Player", "OriginalPlayer"}) do
                local child = cur:FindFirstChild(tagVal)
                if child then
                    if (child:IsA("ObjectValue") and (child.Value == LocalPlayer or child.Value == char or (myCChar and child.Value == myCChar)))
                       or (child:IsA("StringValue") and child.Value == LocalPlayer.Name) then
                        isExplicitlyMine = true
                        break
                    end
                end
            end
            if isExplicitlyMine then break end
            cur = cur.Parent
            depth = depth + 1
        end

        if isExplicitlyMine then
            return true
        end

        -- 6. Check if belongs to another player
        if isEffectFromOtherPlayer(inst) then
            return false
        end

        -- 7. Distance check against other players
        local myHrp = (char and char:FindFirstChild("HumanoidRootPart")) or (myCChar and myCChar:FindFirstChild("HumanoidRootPart"))
        if not myHrp then return false end

        local instPos = nil
        if inst.Parent:IsA("Attachment") then
            instPos = inst.Parent.WorldPosition
        elseif inst.Parent:IsA("BasePart") then
            instPos = inst.Parent.Position
        elseif inst.Parent and inst.Parent.Parent and inst.Parent.Parent:IsA("BasePart") then
            instPos = inst.Parent.Parent.Position
        end

        if instPos then
            local myDist = (instPos - myHrp.Position).Magnitude
            for _, pl in ipairs(Players:GetPlayers()) do
                if pl ~= LocalPlayer and pl.Character then
                    local otherHrp = pl.Character:FindFirstChild("HumanoidRootPart")
                    if otherHrp then
                        local otherDist = (instPos - otherHrp.Position).Magnitude
                        if otherDist < myDist and otherDist < 35 then
                            return false
                        end
                    end
                end
            end
            if myDist > 75 then
                return false
            end
        end

        return true
    end

    local function makeColorSeq(colors)
        if not colors then return nil end
        local col = nil
        if typeof(colors) == "Color3" then
            col = colors
        elseif type(colors) == "table" then
            if #colors == 0 then return nil end
            col = colors[1]
        end
        if not col then return nil end
        return ColorSequence.new(col)
    end

    local function updateFruitIconVisual(fruitData, skinData)
        local gui = LocalPlayer:FindFirstChild("PlayerGui")
        if not gui then return end
        local bp = gui:FindFirstChild("Backpack")
        if not bp then return end

        local activeSkin = skinData
        if not activeSkin and EquippedModId then
            activeSkin = activeSkinData or { ModId = EquippedModId, IsOfficial = true }
        elseif not activeSkin and IconCustomActive then
            activeSkin = { IconColor = CustomIconColor, IsCustom = true }
        end

        local targetFruit = fruitData
        if not targetFruit and activeSkin then
            if activeSkin.ModId or activeSkin.Id then
                targetFruit = findFruitByModId(activeSkin.ModId or activeSkin.Id)
            elseif activeFruitIndex then
                targetFruit = SkinDB[activeFruitIndex]
            end
        end

        local containers = {}
        pcall(function()
            if bp:FindFirstChild("Hotbar") and bp.Hotbar:FindFirstChild("Container") then
                table.insert(containers, bp.Hotbar.Container)
            end
            if bp:FindFirstChild("Inventory") and bp.Inventory:FindFirstChild("Container") then
                table.insert(containers, bp.Inventory.Container)
            end
        end)

        local fruitSprite, fruitColor = nil, nil
        if activeSkin and targetFruit then
            fruitSprite, fruitColor = getSkinFruitVisual(activeSkin, targetFruit)
        end

        for _, container in ipairs(containers) do
            for _, slot in ipairs(container:GetChildren()) do
                if slot:IsA("GuiObject") and not IGNORED_NAMES[slot.Name] then
                    local img = slot:FindFirstChild("Image") or slot:FindFirstChildWhichIsA("ImageLabel")
                    if img and img:IsA("ImageLabel") and not IGNORED_NAMES[img.Name] then
                        local itemName = slot:GetAttribute("ItemName") or ""
                        local isMatch = targetFruit and slotMatchesFruit(slot, targetFruit)

                        if isMatch and activeSkin then
                            local isEatenWeapon = (itemName:find("-") ~= nil)

                            if img:GetAttribute("OrigItemName") ~= itemName then
                                img:SetAttribute("OrigImage", img.Image)
                                img:SetAttribute("OrigRectOffset", img.ImageRectOffset)
                                img:SetAttribute("OrigRectSize", img.ImageRectSize)
                                img:SetAttribute("OrigItemName", itemName)
                                img:SetAttribute("OrigSaved", true)
                            end

                            local oldGrad = img:FindFirstChild("FruitSkinGradient")
                            if oldGrad then oldGrad:Destroy() end

                            if isEatenWeapon then
                                local eatenSprite, eatenColor = getSkinEatenToolVisual(activeSkin, targetFruit)
                                if eatenSprite and eatenSprite.Image and eatenSprite.Image ~= "" then
                                    img.Image = eatenSprite.Image
                                    img.ImageRectOffset = eatenSprite.ImageRectOffset or Vector2.new(0, 0)
                                    img.ImageRectSize = eatenSprite.ImageRectSize or Vector2.new(150, 150)
                                else
                                    local defSpr = getDefaultFruitSprite(targetFruit)
                                    local baseImage = (defSpr and defSpr.Image) or (img:GetAttribute("OrigItemName") == itemName and img:GetAttribute("OrigImage")) or img.Image
                                    local baseOffset = (defSpr and defSpr.ImageRectOffset) or (img:GetAttribute("OrigItemName") == itemName and img:GetAttribute("OrigRectOffset")) or img.ImageRectOffset
                                    local baseSize = (defSpr and defSpr.ImageRectSize) or (img:GetAttribute("OrigItemName") == itemName and img:GetAttribute("OrigRectSize")) or img.ImageRectSize
                                    img.Image = baseImage
                                    img.ImageRectOffset = baseOffset
                                    img.ImageRectSize = baseSize
                                end
                                img.ImageTransparency = 0
                                img.Visible = true
                                img.ImageColor3 = eatenColor or Color3.fromRGB(255, 255, 255)
                                img:SetAttribute("IsCustomFruitSlot", targetFruit.Fruit)
                                img:SetAttribute("IsSkinCustomSprite", true)
                            else
                                if fruitSprite and fruitSprite.Image and fruitSprite.Image ~= "" then
                                    img.Image = fruitSprite.Image
                                    img.ImageRectOffset = fruitSprite.ImageRectOffset or Vector2.new(0, 0)
                                    img.ImageRectSize = fruitSprite.ImageRectSize or Vector2.new(150, 150)
                                    img.ImageColor3 = fruitColor or Color3.fromRGB(255, 255, 255)
                                    img.ImageTransparency = 0
                                    img.Visible = true
                                    img:SetAttribute("IsCustomFruitSlot", targetFruit.Fruit)
                                    img:SetAttribute("IsSkinCustomSprite", true)
                                end
                            end
                        elseif img:GetAttribute("IsSkinCustomSprite") then
                            local oldGrad = img:FindFirstChild("FruitSkinGradient")
                            if oldGrad then oldGrad:Destroy() end

                            if img:GetAttribute("OrigItemName") == itemName and img:GetAttribute("OrigImage") then
                                img.Image = img:GetAttribute("OrigImage")
                                img.ImageRectOffset = img:GetAttribute("OrigRectOffset") or Vector2.new(0, 0)
                                img.ImageRectSize = img:GetAttribute("OrigRectSize") or Vector2.new(150, 150)
                            else
                                local slotFruit = findFruitByToolName(itemName)
                                local defSpr = slotFruit and getDefaultFruitSprite(slotFruit)
                                if defSpr and defSpr.Image and defSpr.Image ~= "" then
                                    img.Image = defSpr.Image
                                    img.ImageRectOffset = defSpr.ImageRectOffset or Vector2.new(0, 0)
                                    img.ImageRectSize = defSpr.ImageRectSize or Vector2.new(150, 150)
                                end
                            end

                            img.ImageColor3 = Color3.fromRGB(255, 255, 255)
                            img:SetAttribute("IsCustomFruitSlot", nil)
                            img:SetAttribute("IsSkinCustomSprite", nil)
                            img:SetAttribute("OrigSaved", nil)
                            img:SetAttribute("OrigImage", nil)
                            img:SetAttribute("OrigRectOffset", nil)
                            img:SetAttribute("OrigRectSize", nil)
                            img:SetAttribute("OrigItemName", nil)
                        end
                    end
                end
            end
        end
    end

    local function updateFruitConfiguratorTiles(fruitData, skinData)
        local pGui = LocalPlayer:FindFirstChild("PlayerGui")
        if not pGui then return end

        local targetFruit = fruitData or SkinDB[selectedFruitIndex]
        if not targetFruit then return end

        local activeSkin = skinData
        if not activeSkin and EquippedModId then
            activeSkin = { ModId = EquippedModId, IsOfficial = true }
        end

        local fruitSprite, fruitColor = nil, nil
        if activeSkin then
            fruitSprite, fruitColor = getSkinFruitVisual(activeSkin, targetFruit)
        end
        local defaultSprite = getDefaultFruitSprite(targetFruit)

        local targetGuis = { pGui:FindFirstChild("Inventory"), pGui:FindFirstChild("FruitShopAndDealer"), pGui:FindFirstChild("ModificationsMenuRoot") }
        local hasAnyActive = false
        for _, gui in ipairs(targetGuis) do
            if gui and ((gui:IsA("ScreenGui") and gui.Enabled) or (gui:IsA("GuiObject") and gui.Visible)) then
                hasAnyActive = true
                break
            end
        end
        if not hasAnyActive then return end

        for _, gui in ipairs(targetGuis) do
            if gui and ((gui:IsA("ScreenGui") and gui.Enabled) or (gui:IsA("GuiObject") and gui.Visible)) then
                for _, desc in ipairs(gui:GetDescendants()) do
                    if desc:IsA("GuiObject") and (desc.Name:find("Tile") or desc.Name:find("Slot") or desc.Name:find("ItemCard")) then
                        local isMatch = false
                        for _, t in ipairs(desc:GetDescendants()) do
                            if t:IsA("TextLabel") and t.Text ~= "" then
                                local textLower = t.Text:lower()
                                if textLower == targetFruit.Fruit:lower() or textLower:find(targetFruit.Fruit:lower(), 1, true) then
                                    isMatch = true
                                    break
                                end
                            end
                        end

                        if isMatch and activeSkin and fruitSprite then
                            local icon = desc:FindFirstChild("Icon", true) or desc:FindFirstChild("Image", true)
                            if icon and icon:IsA("ImageLabel") then
                                if icon:GetAttribute("OrigFruitName") ~= targetFruit.Fruit then
                                    icon:SetAttribute("OrigImage", icon.Image)
                                    icon:SetAttribute("OrigRectOffset", icon.ImageRectOffset)
                                    icon:SetAttribute("OrigRectSize", icon.ImageRectSize)
                                    icon:SetAttribute("OrigFruitName", targetFruit.Fruit)
                                    icon:SetAttribute("OrigSaved", true)
                                end

                                icon.Image = fruitSprite.Image
                                icon.ImageRectOffset = fruitSprite.ImageRectOffset
                                icon.ImageRectSize = fruitSprite.ImageRectSize or Vector2.new(150, 150)
                                icon.ImageColor3 = fruitColor or Color3.fromRGB(255, 255, 255)
                                icon.ImageTransparency = 0
                                icon.Visible = true
                                icon:SetAttribute("IsSkinCustomSprite", true)
                            end
                        elseif not activeSkin then
                            local icon = desc:FindFirstChild("Icon", true) or desc:FindFirstChild("Image", true)
                            if icon and icon:IsA("ImageLabel") and icon:GetAttribute("IsSkinCustomSprite") then
                                if icon:GetAttribute("OrigFruitName") == targetFruit.Fruit and icon:GetAttribute("OrigImage") then
                                    icon.Image = icon:GetAttribute("OrigImage")
                                    icon.ImageRectOffset = icon:GetAttribute("OrigRectOffset") or Vector2.new(0, 0)
                                    icon.ImageRectSize = icon:GetAttribute("OrigRectSize") or Vector2.new(150, 150)
                                else
                                    local defSpr = getDefaultFruitSprite(targetFruit)
                                    if defSpr and defSpr.Image and defSpr.Image ~= "" then
                                        icon.Image = defSpr.Image
                                        icon.ImageRectOffset = defSpr.ImageRectOffset or Vector2.new(0, 0)
                                        icon.ImageRectSize = defSpr.ImageRectSize or Vector2.new(150, 150)
                                    end
                                end
                                icon.ImageColor3 = Color3.fromRGB(255, 255, 255)
                                icon:SetAttribute("IsSkinCustomSprite", nil)
                                icon:SetAttribute("OrigSaved", nil)
                                icon:SetAttribute("OrigImage", nil)
                                icon:SetAttribute("OrigRectOffset", nil)
                                icon:SetAttribute("OrigRectSize", nil)
                                icon:SetAttribute("OrigFruitName", nil)
                            end
                        end
                    end
                end
            end
        end
    end

    local function setIconColorOnly(color, fruitData, skinData)
        IconCustomActive = true
        CustomIconColor = color
        if skinData then
            CurrentActiveSkin = skinData
        end
        pcall(function() updateFruitIconVisual(fruitData or SkinDB[selectedFruitIndex], skinData) end)
    end

    local function resetIconColorOnly(fruitData)
        IconCustomActive = false
        CustomIconColor = Color3.fromRGB(255, 255, 255)
        CurrentActiveSkin = nil
        pcall(function() updateFruitIconVisual(fruitData or SkinDB[selectedFruitIndex], nil) end)
    end

    local function updateNativeConfiguratorUI(modId, isEquipped)
        pcall(function()
            local gui = LocalPlayer:FindFirstChild("PlayerGui")
            local root = gui and gui:FindFirstChild("ModificationsMenuRoot")
            local menu = root and root:FindFirstChild("ModificationsMenu")
            if not menu or not menu.Visible then return end

            local skinItem = ItemConfig and ItemConfig.match(modId):asNullable()
            local skinRawName = (skinItem and skinItem.Display and skinItem.Display.Name) or ""
            local skinSprite = getSkinCardSprite(modId)

            for _, tile in ipairs(menu:GetDescendants()) do
                if tile:IsA("ImageButton") and tile.Name:find("Tile") then
                    local isThisTile = false
                    local line1 = tile:FindFirstChild("Line-1", true)
                    if line1 and line1:IsA("TextLabel") and skinRawName ~= "" and line1.Text:lower() == skinRawName:lower() then
                        isThisTile = true
                    end
                    local icon = tile:FindFirstChild("Icon", true)
                    if not isThisTile and icon and icon:IsA("ImageLabel") and skinSprite then
                        if icon.Image == skinSprite.Image and icon.ImageRectOffset == skinSprite.ImageRectOffset then
                            isThisTile = true
                        end
                    end

                    local above = tile:FindFirstChild("AboveText") or tile
                    local badge = tile:FindFirstChild("UpperRightCornerBadge", true)
                    local sel = tile:FindFirstChild("SelectionOutline")

                    if isThisTile and isEquipped then
                        if not badge then
                            badge = Instance.new("ImageLabel")
                            badge.Name = "UpperRightCornerBadge"
                            badge.BackgroundTransparency = 1
                            badge.Size = UDim2.fromScale(0.27, 0.27)
                            badge.Position = UDim2.fromScale(1, 0)
                            badge.AnchorPoint = Vector2.new(1, 0)
                            badge.ZIndex = 12
                            badge.Image = "rbxassetid://127195761526982"
                            badge.ImageRectOffset = Vector2.new(305, 433)
                            badge.ImageRectSize = Vector2.new(150, 150)
                            badge.Parent = above
                        end
                        if badge then badge.Visible = true end

                        if sel then
                            local stroke = sel:FindFirstChildWhichIsA("UIStroke")
                            if stroke then
                                stroke.Color = Color3.fromRGB(140, 225, 175)
                                stroke.Transparency = 0
                            end
                            sel.Visible = true
                        end
                    else
                        if isThisTile and not isEquipped then
                            if badge then badge.Visible = false end
                            if sel then sel.Visible = false end
                        elseif isEquipped then
                            if badge then badge.Visible = false end
                        end
                    end
                end
            end
        end)
    end

    local ImageUtil = nil
    pcall(function() ImageUtil = require(ReplicatedStorage.Modules.Asset:WaitForChild("ImageUtil", 5)) end)
    if ImageUtil then
        local oldGetImageForToolInstance = ImageUtil.getImageForToolInstance
        ImageUtil.getImageForToolInstance = function(tool, skinId)
            local ok, res = pcall(oldGetImageForToolInstance, tool, skinId)
            if tool and isToolBloxFruit(tool) then
                local activeSkin = activeSkinData or CurrentActiveSkin
                local activeModId = EquippedModId or (activeSkin and (activeSkin.ModId or activeSkin.Id))
                local targetFruit = (activeFruitIndex and SkinDB[activeFruitIndex]) or (activeModId and findFruitByModId(activeModId))
                if targetFruit and (activeModId or IconCustomActive or activeSkin) then
                    local matchesThisFruit = false
                    local tName = tool.Name:lower()
                    for _, key in ipairs(targetFruit.ExactKeys or targetFruit.FruitKeys or {targetFruit.Fruit}) do
                        local keyLower = key:lower()
                        if tName == keyLower or tName == keyLower .. "-" .. keyLower or tName:find(keyLower, 1, true) then
                            matchesThisFruit = true
                            break
                        end
                    end
                    if not matchesThisFruit and targetFruit.Fruit and tName:find(targetFruit.Fruit:lower(), 1, true) then
                        matchesThisFruit = true
                    end
                    if matchesThisFruit then
                        local fruitSprite, fruitColor = getSkinFruitVisual(activeSkin or { ModId = activeModId, IsOfficial = true }, targetFruit)
                        if fruitSprite then
                            res = res or { Icon = {} }
                            res.Icon = res.Icon or {}
                            res.Icon.Image = fruitSprite.Image
                            res.Icon.ImageRectOffset = fruitSprite.ImageRectOffset
                            res.Icon.ImageRectSize = fruitSprite.ImageRectSize or Vector2.new(150, 150)
                            res.Icon.ImageColor3 = fruitColor or Color3.fromRGB(255, 255, 255)
                            res.Icon.ImageTransparency = 0
                            return res
                        end
                    end
                end
            end
            return res
        end

        local oldGetImageForTool = ImageUtil.getImageForTool
        ImageUtil.getImageForTool = function(p1, p2, p3)
            local ok, res = pcall(oldGetImageForTool, p1, p2, p3)
            if p2 == "Fruit" or p2 == "Item" then
                local activeSkin = activeSkinData or CurrentActiveSkin
                local activeModId = EquippedModId or (activeSkin and (activeSkin.ModId or activeSkin.Id))
                local targetFruit = (activeFruitIndex and SkinDB[activeFruitIndex]) or (activeModId and findFruitByModId(activeModId))
                if targetFruit and (activeModId or IconCustomActive or activeSkin) then
                    local matchesThisFruit = false
                    local tName = tostring(p1):lower()
                    for _, key in ipairs(targetFruit.ExactKeys or targetFruit.FruitKeys or {targetFruit.Fruit}) do
                        local keyLower = key:lower()
                        if tName == keyLower or tName == keyLower .. "-" .. keyLower or tName:find(keyLower, 1, true) then
                            matchesThisFruit = true
                            break
                        end
                    end
                    if not matchesThisFruit and targetFruit.Fruit and tName:find(targetFruit.Fruit:lower(), 1, true) then
                        matchesThisFruit = true
                    end
                    if matchesThisFruit then
                        local fruitSprite, fruitColor = getSkinFruitVisual(activeSkin or { ModId = activeModId, IsOfficial = true }, targetFruit)
                        if fruitSprite then
                            res = res or { Icon = {} }
                            res.Icon = res.Icon or {}
                            res.Icon.Image = fruitSprite.Image
                            res.Icon.ImageRectOffset = fruitSprite.ImageRectOffset
                            res.Icon.ImageRectSize = fruitSprite.ImageRectSize or Vector2.new(150, 150)
                            res.Icon.ImageColor3 = fruitColor or Color3.fromRGB(255, 255, 255)
                            res.Icon.ImageTransparency = 0
                            return res
                        end
                    end
                end
            end
            return res
        end
    end

    local function injectVFXColors(fruitData, skinData)
        if not fruitData or not skinData then return end
        local char = LocalPlayer.Character
        local folderName = fruitData.VFXFolderName or "FruitVFXColor"
        local skinAttr = fruitData.CharacterAttribute or "FruitSkin"
        local skinStorageKey = "WSTDSKIN" .. skinData.Name:gsub("%s+", ""):lower()

        local defaultColors = FruitDefaultColors[fruitData.Fruit] or FruitDefaultColors["Portal"]
        local shiftedColors = skinData.ShiftedColors
        if not shiftedColors then
            shiftedColors = generateShiftedPalette(skinData, defaultColors)
        end

        local function applyToTargetFolder(parentFolder)
            if not parentFolder then return end
            local f = parentFolder:FindFirstChild(folderName) or Instance.new("Folder", parentFolder)
            f.Name = folderName

            local def = f:FindFirstChild("Default") or Instance.new("Configuration", f)
            def.Name = "Default"
            local shifted = f:FindFirstChild("Shifted") or Instance.new("Configuration", f)
            shifted.Name = "Shifted"

            for k, v in pairs(defaultColors) do
                pcall(function()
                    def:SetAttribute(k, v)
                    f:SetAttribute(k, v)
                end)
            end

            for k, v in pairs(shiftedColors) do
                pcall(function()
                    shifted:SetAttribute(k, v)
                    f:SetAttribute(k, v)
                end)
            end

            pcall(function()
                f:SetAttribute("SkinStorageKey", skinStorageKey)
                f:SetAttribute("ItemId", 9999)
                f:SetAttribute("PaletteVersion", (f:GetAttribute("PaletteVersion") or 0) + 1)
            end)
        end

        if char then applyToTargetFolder(char) end
        applyToTargetFolder(LocalPlayer)

        if fruitData.Fruit:find("Dragon") and char then
            local draco = char:FindFirstChild("DracoRaceVFXColors") or Instance.new("Folder", char)
            draco.Name = "DracoRaceVFXColors"
            local dDef = draco:FindFirstChild("Default") or Instance.new("Configuration", draco)
            dDef.Name = "Default"
            local dShifted = draco:FindFirstChild("Shifted") or Instance.new("Configuration", draco)
            dShifted.Name = "Shifted"

            for k, v in pairs(FruitDefaultColors["Dragon (West)"]) do
                pcall(function()
                    dDef:SetAttribute(k, v)
                    draco:SetAttribute(k, v)
                end)
            end
            for k, v in pairs(shiftedColors) do
                pcall(function()
                    dShifted:SetAttribute(k, v)
                    draco:SetAttribute(k, v)
                end)
            end
            draco:SetAttribute("SkinStorageKey", skinStorageKey)
            draco:SetAttribute("ItemId", 9999)
            draco:SetAttribute("PaletteVersion", (draco:GetAttribute("PaletteVersion") or 0) + 1)
        end

        if char then
            pcall(function()
                char:SetAttribute(skinAttr, skinStorageKey)
                char:SetAttribute("SkinStorageKey", skinStorageKey)
                char:SetAttribute("PaletteVersion", (char:GetAttribute("PaletteVersion") or 0) + 1)
            end)
        end

        if fruitData.Fruit:find("Dragon") and char then
            local w = char:FindFirstChild("UpperTorso") and char.UpperTorso:FindFirstChild("WingV2")
            if w then
                local seq = makeColorSeq(skinData.Colors)
                for _, d in ipairs(w:GetDescendants()) do
                    if d:IsA("ParticleEmitter") or d:IsA("Trail") then
                        pcall(function() d.Color = seq end)
                        TrackedEffects[d] = seq
                    end
                end
            end
        end

        pcall(function()
            local RS = game:GetService("ReplicatedStorage")
            local SkinVFXMod = require(RS.Util.SkinVFX)
            if SkinVFXMod and SkinVFXMod.updateVFXFolder and char and char:FindFirstChild(folderName) then
                SkinVFXMod.updateVFXFolder(char[folderName], 9999)
            end
        end)
    end

    local function trackEffect(inst, seq, mySession, targetFruit)
        if not (inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail") or inst:IsA("Highlight") or inst:IsA("Light")) then return end
        if isBlacklisted(inst, targetFruit) then return end
        if not isEffectMine(inst, targetFruit) then return end

        local colVal = (seq.Keypoints and seq.Keypoints[1] and seq.Keypoints[1].Value) or Color3.fromRGB(255, 255, 255)
        pcall(function()
            if inst:IsA("Highlight") then
                inst.FillColor = colVal
                inst.OutlineColor = colVal
            elseif inst:IsA("Light") then
                inst.Color = colVal
            else
                inst.Color = seq
            end
        end)
        TrackedEffects[inst] = seq
    end

    local function startVFXOnly(fruitData, colorsList, vfxData, skinData)
        if not fruitData then fruitData = SkinDB[selectedFruitIndex] end
        if not isFruitMatching(fruitData) then return end

        for _, c in pairs(ColorConns) do pcall(function() c:Disconnect() end) end
        ColorConns = {}
        TrackedEffects = {}

        SessionId = SessionId + 1
        local mySession = SessionId
        VfxActive = true

        if fruitData and skinData then
            injectVFXColors(fruitData, skinData)
        end

        if colorsList then
            local seq = makeColorSeq(colorsList)

            local function scanCharacterEffects(ch)
                if not ch then return end
                pcall(function()
                    for _, d in ipairs(ch:GetDescendants()) do
                        if d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Highlight") or d:IsA("Light") then
                            trackEffect(d, seq, nil, fruitData)
                        end
                    end
                end)
            end

            local function bindCharacterEffects(ch)
                if not ch then return end
                scanCharacterEffects(ch)
                local cDesc = ch.DescendantAdded:Connect(function(d)
                    if not VfxActive or SessionId ~= mySession then return end
                    if not (d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Highlight") or d:IsA("Light")) then return end
                    trackEffect(d, seq, mySession, fruitData)
                end)
                ColorConns[#ColorConns + 1] = cDesc
            end

            bindCharacterEffects(LocalPlayer.Character)

            local cChar = LocalPlayer.CharacterAdded:Connect(function(ch)
                if not VfxActive or SessionId ~= mySession then return end
                task.wait(0.2)
                bindCharacterEffects(ch)
                if skinData then injectVFXColors(fruitData, skinData) end
            end)
            ColorConns[#ColorConns + 1] = cChar

            local wo = workspace:FindFirstChild("_WorldOrigin")
            if wo then
                local cWo = wo.DescendantAdded:Connect(function(d)
                    if not VfxActive or SessionId ~= mySession then return end
                    if not (d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Highlight") or d:IsA("Light")) then return end
                    trackEffect(d, seq, mySession, fruitData)
                end)
                ColorConns[#ColorConns + 1] = cWo
            end

            local c2 = RunService.Heartbeat:Connect(function()
                if not VfxActive or SessionId ~= mySession then return end
                for inst, s in pairs(TrackedEffects) do
                    if not inst or not inst.Parent then
                        TrackedEffects[inst] = nil
                    else
                        pcall(function()
                            local colVal = (s.Keypoints and s.Keypoints[1] and s.Keypoints[1].Value) or Color3.fromRGB(255, 255, 255)
                            if inst:IsA("Highlight") then
                                inst.FillColor = colVal
                                inst.OutlineColor = colVal
                            elseif inst:IsA("Light") then
                                inst.Color = colVal
                            else
                                inst.Color = s
                            end
                        end)
                    end
                end
            end)
            ColorConns[#ColorConns + 1] = c2
        end
    end

    local function stopVFXOnly(fruitData)
        SessionId = SessionId + 1
        for _, c in pairs(ColorConns) do pcall(function() c:Disconnect() end) end
        ColorConns = {}
        TrackedEffects = {}
        VfxActive = false

        local targetFruit = fruitData or (activeFruitIndex and SkinDB[activeFruitIndex]) or SkinDB[selectedFruitIndex]
        if targetFruit then
            local folderName = targetFruit.VFXFolderName or "FruitVFXColor"
            local skinAttr = targetFruit.CharacterAttribute or "FruitSkin"
            local char = LocalPlayer.Character
            if char then
                local f = char:FindFirstChild(folderName)
                if f then pcall(function() f:Destroy() end) end
                if targetFruit.Fruit:find("Dragon") then
                    local draco = char:FindFirstChild("DracoRaceVFXColors")
                    if draco then pcall(function() draco:Destroy() end) end
                end
                pcall(function()
                    char:SetAttribute(skinAttr, nil)
                    char:SetAttribute("SkinStorageKey", nil)
                    char:SetAttribute("PaletteVersion", (char:GetAttribute("PaletteVersion") or 0) + 1)
                end)
            end
            local pf = LocalPlayer:FindFirstChild(folderName)
            if pf then pcall(function() pf:Destroy() end) end
            pcall(function()
                LocalPlayer:SetAttribute(skinAttr, nil)
                LocalPlayer:SetAttribute("SkinStorageKey", nil)
            end)
        end
    end



    local VisualEngine = {}
    local EquippedModId = nil
    local AllUnlockedModIds = {}
    local allSkinsUnlocked = false
    local syncMenuUIOnNativeEquip = nil
    local LegitOwnedModIds = {}
    local LegitEquippedModByAdornee = {}
    local LegitEquippedModByFruit = {}

    local function recordLegitState()
        local k = ItemReplicationService and ItemReplicationService.KEYS
        if ItemReplicationService and k and ItemReplicationService.ReadItem then
            for id = 1, 3000 do
                pcall(function()
                    if not AllUnlockedModIds[id] and ItemReplicationService:ReadItem(k.IS_OWNED, id) then
                        LegitOwnedModIds[id] = true
                    end
                end)
            end
        end

        if Modification then
            pcall(function()
                local list = Modification.getEquipped and Modification.getEquipped()
                if list then
                    for _, modId in ipairs(list) do
                        local item = ItemConfig and ItemConfig.match(modId):asNullable()
                        local ad = (item and item.Skin and item.Skin.Adornee) 
                            or (item and item.Mutation and item.Mutation.Adornee)
                            or (item and item.Equipment and item.Equipment.Adornee)
                        if ad and not LegitEquippedModByAdornee[ad] then
                            LegitEquippedModByAdornee[ad] = modId
                        end
                    end
                end
            end)

            for _, f in ipairs(SkinDB) do
                local foundMod = nil
                if f.AdorneeId then
                    if LegitEquippedModByAdornee[f.AdorneeId] then
                        foundMod = LegitEquippedModByAdornee[f.AdorneeId]
                    else
                        pcall(function()
                            local m = Modification.getPreferredModification(f.AdorneeId, "Skin") 
                                or Modification.getPreferredModification(f.AdorneeId, "Mutation")
                            if m then foundMod = m end
                        end)
                    end
                end
                if not foundMod and f.AdorneeIds then
                    for _, ad in ipairs(f.AdorneeIds) do
                        if LegitEquippedModByAdornee[ad] then
                            foundMod = LegitEquippedModByAdornee[ad]
                            break
                        else
                            pcall(function()
                                local m = Modification.getPreferredModification(ad, "Skin") 
                                    or Modification.getPreferredModification(ad, "Mutation")
                                if m then foundMod = m end
                            end)
                            if foundMod then break end
                        end
                    end
                end
                if foundMod then
                    LegitEquippedModByFruit[f.Fruit] = foundMod
                    if f.AdorneeId and not LegitEquippedModByAdornee[f.AdorneeId] then
                        LegitEquippedModByAdornee[f.AdorneeId] = foundMod
                    end
                end
            end
        end
    end

    function VisualEngine.applyModification(modId)
        local char = LocalPlayer.Character
        if not char then return false end
        local fruitRaw = LocalPlayer:FindFirstChild("Data") and LocalPlayer.Data:FindFirstChild("DevilFruit") and LocalPlayer.Data.DevilFruit.Value or ""

        local item = nil
        pcall(function() if ItemConfig then item = ItemConfig.match(modId):asNullable() end end)
        local targetKey = (item and item.Index and item.Index.StorageKey) or ""
        local displayName = (item and item.Display and item.Display.Name) or targetKey
        local adorneeId = (item and item.Skin and item.Skin.Adornee) or (item and item.Mutation and item.Mutation.Adornee) or (item and item.Equipment and item.Equipment.Adornee)

        local targetFruit = findFruitByModId(modId)
        local isDragon = fruitRaw:find("Dragon") or (adorneeId == 1435 or adorneeId == 1436) or (targetFruit and targetFruit.Fruit and targetFruit.Fruit:find("Dragon"))
        local fName = (targetFruit and targetFruit.VFXFolderName) or (isDragon and "DragonFruitVFXColor") or ((string.split(fruitRaw, "-")[1] or "Fruit") .. "FruitVFXColor")
        local charAttr = (targetFruit and targetFruit.CharacterAttribute) or (isDragon and "DragonSkin") or "FruitSkin"

        local officialPalette = nil
        if SkinAppearance and SkinAppearance.match then
            local ok, appOpt = pcall(SkinAppearance.match, modId)
            if ok and appOpt and appOpt.asNullable then
                local app = appOpt:asNullable()
                if app and app.Type == "Palette" and app.Palette then
                    officialPalette = app.Palette
                elseif app and app.Type == "ColorSet" and app.Color3 then
                    local c3 = app.Color3
                    local fade = app.FadeColor3 or c3
                    local defs = FruitDefaultColors[targetFruit and targetFruit.Fruit or "Portal"] or FruitDefaultColors["Portal"]
                    officialPalette = {}
                    for k, v in pairs(defs) do officialPalette[k] = v end
                    officialPalette.Shifted_Color1 = c3:Lerp(Color3.new(0, 0, 0), 0.4)
                    officialPalette.Shifted_Color2 = c3
                    officialPalette.Shifted_Color3 = fade
                    officialPalette.GrayscaleToColorStrength = 1
                    officialPalette.GrayscaleToColorSequence = ColorSequence.new(c3)
                end
            end
        end

        local isPortalDivine = (modId == 1049) or (targetKey and targetKey:lower():find("divine") ~= nil) or (displayName and displayName:lower():find("divine") ~= nil)
        if not officialPalette and isPortalDivine then
            local defs = FruitDefaultColors["Portal"]
            officialPalette = {}
            for k, v in pairs(defs) do officialPalette[k] = v end
            local gold = Color3.fromRGB(255, 215, 0)
            local celestialWhite = Color3.fromRGB(255, 255, 240)
            officialPalette.Shifted_Color1 = Color3.fromRGB(200, 140, 0)
            officialPalette.Shifted_Color2 = gold
            officialPalette.Shifted_Color3 = celestialWhite
            officialPalette.Shifted_Color4 = Color3.fromRGB(255, 230, 80)
            officialPalette.Shifted_Color5 = Color3.fromRGB(255, 250, 210)
            officialPalette.Shifted_Color6 = Color3.fromRGB(180, 120, 10)
            officialPalette.Shifted_Color7 = celestialWhite
            officialPalette.GrayscaleToColorStrength = 1
            officialPalette.GrayscaleToColorSequence = ColorSequence.new({
                ColorSequenceKeypoint.new(0, gold),
                ColorSequenceKeypoint.new(0.5, celestialWhite),
                ColorSequenceKeypoint.new(1, gold),
            })
        end

        local function populateFolderWithPalette(folder)
            if not folder then return end
            local def = folder:FindFirstChild("Default") or Instance.new("Configuration", folder)
            def.Name = "Default"
            local shifted = folder:FindFirstChild("Shifted") or Instance.new("Configuration", folder)
            shifted.Name = "Shifted"
            if officialPalette then
                for k, v in pairs(officialPalette) do
                    if k:match("^Default_") then
                        def:SetAttribute(k, v)
                    elseif k:match("^Shifted_") or k:match("^Grayscale") then
                        shifted:SetAttribute(k, v)
                    end
                    folder:SetAttribute(k, v)
                end
            end
            folder:SetAttribute("SkinStorageKey", targetKey)
            folder:SetAttribute("ItemId", modId)
            folder:SetAttribute("PaletteVersion", (folder:GetAttribute("PaletteVersion") or 0) + 1)
        end

        local vfxFolder = char:FindFirstChild(fName) or Instance.new("Folder", char)
        vfxFolder.Name = fName
        populateFolderWithPalette(vfxFolder)

        local lpVfx = LocalPlayer:FindFirstChild(fName) or Instance.new("Folder", LocalPlayer)
        lpVfx.Name = fName
        populateFolderWithPalette(lpVfx)

        if SkinVFX and SkinVFX.updateVFXFolder then
            pcall(SkinVFX.updateVFXFolder, vfxFolder, modId)
            pcall(SkinVFX.updateVFXFolder, lpVfx, modId)
        end

        if isDragon then
            local dracoF = char:FindFirstChild("DracoRaceVFXColors") or Instance.new("Folder", char)
            dracoF.Name = "DracoRaceVFXColors"
            populateFolderWithPalette(dracoF)

            local lpDraco = LocalPlayer:FindFirstChild("DracoRaceVFXColors") or Instance.new("Folder", LocalPlayer)
            lpDraco.Name = "DracoRaceVFXColors"
            populateFolderWithPalette(lpDraco)

            if SkinVFX and SkinVFX.updateVFXFolder then
                pcall(SkinVFX.updateVFXFolder, dracoF, modId)
                pcall(SkinVFX.updateVFXFolder, lpDraco, modId)
            end
            char:SetAttribute("DragonSkin", targetKey)
            LocalPlayer:SetAttribute("DragonSkin", targetKey)
        end

        char:SetAttribute(charAttr, targetKey)
        char:SetAttribute("SkinStorageKey", targetKey)
        char:SetAttribute("ItemId", modId)
        char:SetAttribute("PaletteVersion", (char:GetAttribute("PaletteVersion") or 0) + 1)

        LocalPlayer:SetAttribute(charAttr, targetKey)
        LocalPlayer:SetAttribute("SkinStorageKey", targetKey)
        LocalPlayer:SetAttribute("ItemId", modId)
        LocalPlayer:SetAttribute("PaletteVersion", (LocalPlayer:GetAttribute("PaletteVersion") or 0) + 1)

        if isDragon then
            local upperTorso = char:FindFirstChild("UpperTorso")
            local wingV2 = upperTorso and upperTorso:FindFirstChild("WingV2")
            if wingV2 then
                local dracoMod = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("SkinnedRigs") and ReplicatedStorage.Assets.SkinnedRigs:FindFirstChild("Wings") and ReplicatedStorage.Assets.SkinnedRigs.Wings:FindFirstChild("DracoWings")
                if dracoMod then
                    local dracoData = nil
                    pcall(function() dracoData = require(dracoMod) end)
                    local dracoTable = dracoData and (dracoData[displayName] or dracoData[targetKey] or dracoData["Green"])
                    if dracoTable then
                        for pName, pDef in pairs(dracoTable) do
                            local wPart = wingV2:FindFirstChild(pName, true)
                            if wPart and wPart:IsA("BasePart") then
                                if pDef.Properties then
                                    if pDef.Properties.Color then wPart.Color = pDef.Properties.Color end
                                    if pDef.Properties.Material then wPart.Material = pDef.Properties.Material end
                                end
                                local saDef = pDef.Children and pDef.Children.SurfaceAppearance
                                if saDef and saDef.Properties and saDef.Properties.Color then
                                    local sa = wPart:FindFirstChildOfClass("SurfaceAppearance")
                                    if sa then
                                        pcall(function() sa.Color = saDef.Properties.Color end)
                                    end
                                end
                            end
                        end
                    end
                end
                local isChrom = item and item.Skin and item.Skin.IsChromatic
                local wingColor = (officialPalette and officialPalette.Shifted_Color2) or Color3.fromRGB(255, 120, 0)
                local chromSeq = isChrom and ColorSequence.new({
                    ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 60, 120)),
                    ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 220)),
                    ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 60, 255))
                }) or ColorSequence.new(wingColor)
                for _, d in ipairs(wingV2:GetDescendants()) do
                    if d:IsA("ParticleEmitter") or d:IsA("Trail") then
                        pcall(function() d.Color = chromSeq end)
                    end
                end
            end

            local isEast = (adorneeId == 1436) or fruitRaw:find("East")
            local skinnedTrans = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("SkinnedRigs") and ReplicatedStorage.Assets.SkinnedRigs:FindFirstChild("Transformations")
            local rigPath = isEast and "Transformations.Dragon (East)-Dragon (East)" or "Transformations.Dragon (West)-Dragon (West)"
            local rigModuleScript = skinnedTrans and (isEast and skinnedTrans:FindFirstChild("Dragon (East)-Dragon (East)") or skinnedTrans:FindFirstChild("Dragon (West)-Dragon (West)"))
            local rigData = nil
            pcall(function() if rigModuleScript then rigData = require(rigModuleScript) end end)
            local skinTable = rigData and (rigData[displayName] or rigData[targetKey] or rigData["Green"])

            local function applyExactDragonSkin(dModel)
                if not dModel then return end
                pcall(function()
                    if SkinVFX and SkinVFX.applySkin and modId then
                        SkinVFX.applySkin(modId, { [dModel] = rigPath })
                    end
                end)
                if skinTable then
                    for partName, partDef in pairs(skinTable) do
                        local part = dModel:FindFirstChild(partName, true)
                        if part and (part:IsA("MeshPart") or part:IsA("BasePart")) then
                            if partDef.Properties then
                                if partDef.Properties.Color then part.Color = partDef.Properties.Color end
                                if partDef.Properties.Material then part.Material = partDef.Properties.Material end
                            end
                            local saDef = partDef.Children and partDef.Children.SurfaceAppearance
                            if saDef and saDef.Properties and saDef.Properties.Color then
                                local sa = part:FindFirstChildOfClass("SurfaceAppearance")
                                if sa then
                                    pcall(function() sa.Color = saDef.Properties.Color end)
                                end
                            end
                        end
                    end
                end
            end

            local myCChar = workspace:FindFirstChild("Characters") and workspace.Characters:FindFirstChild(LocalPlayer.Name)
            local containers = { char, myCChar }
            for _, container in ipairs(containers) do
                if container then
                    for _, dModel in ipairs(container:GetChildren()) do
                        if (dModel:IsA("Model") or dModel:IsA("Folder")) and not dModel:IsA("Accessory") then
                            local n = dModel.Name
                            if n:find("Dragon") or n:find("Western") or n:find("Eastern") or n:find("Trans") then
                                applyExactDragonSkin(dModel)
                            end
                        end
                    end
                end
            end

            for _, dModel in ipairs(workspace:GetChildren()) do
                if (dModel:IsA("Model") or dModel:IsA("Folder")) and not dModel:IsA("Accessory") then
                    local n = dModel.Name
                    if n:find("Dragon") or n:find("Western") or n:find("Eastern") or n:find("Trans") then
                        if not isEffectFromOtherPlayer(dModel) then
                            local isMyModel = (char and dModel:IsDescendantOf(char))
                                or (myCChar and dModel:IsDescendantOf(myCChar))
                                or n:find(LocalPlayer.Name, 1, true)
                                or (dModel:GetAttribute("Owner") == LocalPlayer.Name)
                                or (dModel:GetAttribute("User") == LocalPlayer.Name)
                                or (dModel:FindFirstChild("Owner") and dModel.Owner:IsA("ObjectValue") and dModel.Owner.Value == LocalPlayer)
                            if isMyModel then
                                applyExactDragonSkin(dModel)
                            end
                        end
                    end
                end
            end
        end

        if fruitRaw:find("Diamond") or adorneeId == 208 then
            local diamondCol = (officialPalette and officialPalette.Shifted_Color2) or Color3.fromRGB(180, 220, 255)
            for _, c in ipairs(char:GetChildren()) do
                if c.Name == "DiamondBody" or c.Name == "__DiamondShard" then
                    for _, part in ipairs(c:GetDescendants()) do
                        if part:IsA("BasePart") then
                            part.Material = Enum.Material.DiamondPlate
                            part.Color = diamondCol
                        end
                    end
                end
            end
        end

        return true
    end

    function VisualEngine.clearModification(modId)
        local char = LocalPlayer.Character
        local fruitRaw = LocalPlayer:FindFirstChild("Data") and LocalPlayer.Data:FindFirstChild("DevilFruit") and LocalPlayer.Data.DevilFruit.Value or ""
        local targetFruit = findFruitByModId(modId)
        local fName = (targetFruit and targetFruit.VFXFolderName) or "FruitVFXColor"
        local charAttr = (targetFruit and targetFruit.CharacterAttribute) or "FruitSkin"
        local eatenFruitBase = (fruitRaw ~= "" and string.split(fruitRaw, "-")[1]) or nil
        local eatenFName = eatenFruitBase and (eatenFruitBase .. "FruitVFXColor")
        local eatenCharAttr = eatenFruitBase and (eatenFruitBase .. "Skin")

        local function clearTarget(parent, name, attr)
            if not parent or not name then return end
            local f = parent:FindFirstChild(name)
            if f then pcall(function() f:Destroy() end) end
            if attr then pcall(function() parent:SetAttribute(attr, nil) end) end
        end

        if char then
            clearTarget(char, fName, charAttr)
            if eatenFName and eatenFName ~= fName then clearTarget(char, eatenFName, eatenCharAttr) end
            local draco = char:FindFirstChild("DracoRaceVFXColors")
            if draco then pcall(function() draco:Destroy() end) end
            pcall(function()
                char:SetAttribute("SkinStorageKey", nil)
                char:SetAttribute("ItemId", nil)
                char:SetAttribute("PaletteVersion", (char:GetAttribute("PaletteVersion") or 0) + 1)
            end)
        end
        clearTarget(LocalPlayer, fName, charAttr)
        if eatenFName and eatenFName ~= fName then clearTarget(LocalPlayer, eatenFName, eatenCharAttr) end
        local lpDraco = LocalPlayer:FindFirstChild("DracoRaceVFXColors")
        if lpDraco then pcall(function() lpDraco:Destroy() end) end
        pcall(function()
            LocalPlayer:SetAttribute("SkinStorageKey", nil)
            LocalPlayer:SetAttribute("ItemId", nil)
            LocalPlayer:SetAttribute("PaletteVersion", (LocalPlayer:GetAttribute("PaletteVersion") or 0) + 1)
        end)
    end

    local function equipSkin(modId, isEquipped)
        if isEquipped == nil then isEquipped = true end

        local k = ItemReplicationService and ItemReplicationService.KEYS
        local item = nil
        pcall(function()
            if ItemConfig then item = ItemConfig.match(modId):asNullable() end
        end)

        local adorneeId = (item and item.Skin and item.Skin.Adornee) or (item and item.Mutation and item.Mutation.Adornee) or (item and item.Equipment and item.Equipment.Adornee)

        if isEquipped then
            local prevTarget = (activeFruitIndex and SkinDB[activeFruitIndex]) or findFruitByModId(modId) or SkinDB[selectedFruitIndex]
            if activeSkinData or activeFruitIndex or VfxActive or IconCustomActive then
                stopVFXOnly(prevTarget)
                resetIconColorOnly(prevTarget)
                activeFruitIndex = nil
                activeSkinData = nil
            end

            if EquippedModId and EquippedModId ~= modId then
                local prevMod = EquippedModId
                VisualEngine.clearModification(prevMod)
                pcall(function()
                    if ModificationController then
                        local up = debug.getupvalues(getmetatable(ModificationController).__index)
                        if up and up[1] and up[1].OnUnequip then
                            up[1].OnUnequip:Fire(prevMod)
                        end
                    end
                end)
                updateNativeConfiguratorUI(prevMod, false)
            end

            EquippedModId = modId
            if k and ItemReplicationService and ItemReplicationService.WriteTempItem then
                if adorneeId and OfficialSkinsByAdornee[adorneeId] then
                    for _, s in ipairs(OfficialSkinsByAdornee[adorneeId]) do
                        local otherId = s.ModId
                        if otherId and otherId ~= modId then
                            pcall(function()
                                ItemReplicationService:WriteTempItem(k.IS_PREFERRED, otherId, nil, false)
                                ItemReplicationService:WriteTempItem(k.IS_EQUIPPED, otherId, nil, false)
                            end)
                        end
                    end
                end

                ItemReplicationService:WriteTempItem(k.IS_OWNED, modId, nil, true)
                ItemReplicationService:WriteTempItem(k.IS_PREFERRED, modId, nil, true)
                ItemReplicationService:WriteTempItem(k.IS_EQUIPPED, modId, nil, true)

                if adorneeId then
                    local altAdornee = (adorneeId == 448 and 50) or (adorneeId == 50 and 448) or nil
                    if item and item.Mutation then
                        ItemReplicationService:WriteTempItem(k.PREFERRED_MUTATION, adorneeId, nil, modId)
                        if altAdornee then ItemReplicationService:WriteTempItem(k.PREFERRED_MUTATION, altAdornee, nil, modId) end
                    else
                        ItemReplicationService:WriteTempItem(k.EQUIPPED_SKIN, adorneeId, nil, modId)
                        if altAdornee then ItemReplicationService:WriteTempItem(k.EQUIPPED_SKIN, altAdornee, nil, modId) end
                    end
                    ItemReplicationService:WriteTempItem(k.IS_EQUIPPED, adorneeId, nil, true)
                    if altAdornee then ItemReplicationService:WriteTempItem(k.IS_EQUIPPED, altAdornee, nil, true) end
                end
            end

            pcall(function()
                if ModificationController then
                    local up = debug.getupvalues(getmetatable(ModificationController).__index)
                    if up and up[1] and up[1].OnEquip then
                        up[1].OnEquip:Fire(modId)
                    end
                end
            end)

            VisualEngine.applyModification(modId)
            pcall(function()
                local targetFruit = findFruitByModId(modId)
                stopVFXOnly(targetFruit)
                updateFruitIconVisual(targetFruit, { ModId = modId, Id = modId, IsOfficial = true })
                updateNativeConfiguratorUI(modId, true)
                if syncMenuUIOnNativeEquip then
                    syncMenuUIOnNativeEquip(modId, true)
                end
            end)
        else
            if EquippedModId == modId then
                EquippedModId = nil
            end
            if k and ItemReplicationService and ItemReplicationService.WriteTempItem then
                ItemReplicationService:WriteTempItem(k.IS_PREFERRED, modId, nil, false)
                ItemReplicationService:WriteTempItem(k.IS_EQUIPPED, modId, nil, false)
                if adorneeId then
                    local altAdornee = (adorneeId == 448 and 50) or (adorneeId == 50 and 448) or nil
                    if item and item.Mutation then
                        ItemReplicationService:WriteTempItem(k.PREFERRED_MUTATION, adorneeId, nil, nil)
                        if altAdornee then ItemReplicationService:WriteTempItem(k.PREFERRED_MUTATION, altAdornee, nil, nil) end
                    else
                        ItemReplicationService:WriteTempItem(k.EQUIPPED_SKIN, adorneeId, nil, nil)
                        if altAdornee then ItemReplicationService:WriteTempItem(k.EQUIPPED_SKIN, altAdornee, nil, nil) end
                    end
                    ItemReplicationService:WriteTempItem(k.IS_EQUIPPED, adorneeId, nil, false)
                    if altAdornee then ItemReplicationService:WriteTempItem(k.IS_EQUIPPED, altAdornee, nil, false) end
                end
            end
            pcall(function()
                if ModificationController then
                    local up = debug.getupvalues(getmetatable(ModificationController).__index)
                    if up and up[1] and up[1].OnUnequip then
                        up[1].OnUnequip:Fire(modId)
                    end
                end
            end)
            VisualEngine.clearModification(modId)
            pcall(function()
                local targetFruit = findFruitByModId(modId)
                updateFruitIconVisual(targetFruit, nil)
                updateNativeConfiguratorUI(modId, false)
                if syncMenuUIOnNativeEquip then
                    syncMenuUIOnNativeEquip(modId, false)
                end
            end)
        end
        return true
    end

    local RELEVANT_TRANSFORMATION_NAMES = {
        ["WesternDragonRig"] = true,
        ["EasternBloxfruitsDragon"] = true,
        ["DragonTransformation"] = true,
        ["WingV2"] = true,
        ["KitsuneRig"] = true,
        ["Empyrean"] = true,
        ["KitsuneTail"] = true,
        ["DiamondBody"] = true,
        ["__DiamondShard"] = true,
    }

    local lastCharApplyTime = 0
    local function setupCharacterWatcher(char)
        if not char then return end
        char.ChildAdded:Connect(function(child)
            if not EquippedModId then return end
            local isRig = RELEVANT_TRANSFORMATION_NAMES[child.Name]
            local isFruitTool = child:IsA("Tool") and isToolBloxFruit(child)
            if not (isRig or isFruitTool) then
                return
            end

            local now = os.clock()
            if now - lastCharApplyTime < 0.5 then return end
            lastCharApplyTime = now

            task.delay(0.1, function()
                if EquippedModId and char and char.Parent then
                    VisualEngine.applyModification(EquippedModId)
                    local targetFruit = findFruitByModId(EquippedModId)
                    updateFruitIconVisual(targetFruit, { ModId = EquippedModId, Id = EquippedModId, IsOfficial = true })
                end
            end)
        end)
    end

    if LocalPlayer.Character then
        setupCharacterWatcher(LocalPlayer.Character)
    end
    LocalPlayer.CharacterAdded:Connect(function(char)
        task.wait(0.4)
        setupCharacterWatcher(char)
        if EquippedModId then
            VisualEngine.applyModification(EquippedModId)
            local targetFruit = findFruitByModId(EquippedModId)
            updateFruitIconVisual(targetFruit, { ModId = EquippedModId, Id = EquippedModId, IsOfficial = true })
        end
    end)

    pcall(function()
        if LocalPlayer:FindFirstChild("Backpack") then
            LocalPlayer.Backpack.ChildAdded:Connect(function(child)
                if EquippedModId and child:IsA("Tool") and isToolBloxFruit(child) then
                    task.delay(0.1, function()
                        local targetFruit = findFruitByModId(EquippedModId)
                        updateFruitIconVisual(targetFruit, { ModId = EquippedModId, Id = EquippedModId, IsOfficial = true })
                    end)
                end
            end)
        end
    end)

    pcall(function()
        if SharedSignals and SharedSignals.TransformationChanged then
            SharedSignals.TransformationChanged():Connect(function()
                if not EquippedModId then return end
                local now = os.clock()
                if now - lastCharApplyTime < 0.5 then return end
                lastCharApplyTime = now

                task.delay(0.1, function()
                    if EquippedModId and LocalPlayer.Character then
                        VisualEngine.applyModification(EquippedModId)
                        local targetFruit = findFruitByModId(EquippedModId)
                        updateFruitIconVisual(targetFruit, { ModId = EquippedModId, Id = EquippedModId, IsOfficial = true })
                    end
                end)
            end)
        end
    end)

    local function unlockAllSkins()
        pcall(recordLegitState)
        local k = ItemReplicationService and ItemReplicationService.KEYS
        local count = 0

        if ItemConfig then
            for id = 1, 3000 do
                local ok, itemOpt = pcall(ItemConfig.match, id)
                if ok and itemOpt and itemOpt.asNullable then
                    local item = itemOpt:asNullable()
                    if item then
                        local isMod = (item.Index and (item.Index.IdType == "Skin" or item.Index.IdType == "Mutation" or item.Index.IdType == "Equipment"))
                            or (item.State and item.State.StorageMethod == "Modifications")
                        if isMod then
                            AllUnlockedModIds[id] = true
                            count = count + 1
                            if k and ItemReplicationService and ItemReplicationService.WriteTempItem then
                                pcall(function()
                                    ItemReplicationService:WriteTempItem(k.IS_OWNED, id, nil, true)
                                    ItemReplicationService:WriteTempItem("Quantity", id, nil, 1)
                                end)
                            end
                        end
                    end
                end
            end
        end

        local KNOWN_SKIN_IDS = {
            256, 258, 261, 263, 264, 268, 269, 271, 272, 273, 274, 278, 281, 286, 289, 290, 294, 298, 299, 300,
            1439, 1440, 1441, 1442, 1443, 1444, 452, 455, 456, 472, 473, 1043, 1044, 1045, 1046, 1061, 1062, 1063,
            1532, 815, 816, 818, 453, 457, 466, 1049, 448, 451, 461, 464, 465, 537, 406, 408, 409, 410, 497, 499,
            501, 474, 480, 489, 490, 500, 538, 506, 527, 528, 529, 536, 1533, 1534, 1535, 1536, 1537, 1538, 1539, 1540
        }
        for _, id in ipairs(KNOWN_SKIN_IDS) do
            if not AllUnlockedModIds[id] then
                AllUnlockedModIds[id] = true
                count = count + 1
            end
            if k and ItemReplicationService and ItemReplicationService.WriteTempItem then
                pcall(function()
                    ItemReplicationService:WriteTempItem(k.IS_OWNED, id, nil, true)
                    ItemReplicationService:WriteTempItem("Quantity", id, nil, 1)
                end)
            end
        end

        if Modification then
            local oldGetIfUnlocked = Modification.getIfUnlocked
            Modification.getIfUnlocked = function(p1, p2, p3)
                if AllUnlockedModIds[p1] or p1 == 50 or p1 == 448 or p1 == 451 or p1 == 461 or p1 == 464 or p1 == 465 or p1 == 537 then return true end
                local ok, res = pcall(oldGetIfUnlocked, p1, p2, p3)
                return ok and res or false
            end

            local oldGetIfCanUse = Modification.getIfCanUse
            Modification.getIfCanUse = function(p1, p2, p3)
                if AllUnlockedModIds[p1] or p1 == 50 or p1 == 448 or p1 == 451 or p1 == 461 or p1 == 464 or p1 == 465 or p1 == 537 then return true end
                local ok, res = pcall(oldGetIfCanUse, p1, p2, p3)
                return ok and res or false
            end

            local oldGetIfCanEquip = Modification.getIfCanEquip
            Modification.getIfCanEquip = function(p1, p2, p3)
                if AllUnlockedModIds[p1] or p1 == 451 or p1 == 461 or p1 == 464 or p1 == 465 or p1 == 537 then
                    return EquippedModId ~= p1
                end
                local ok, res = pcall(oldGetIfCanEquip, p1, p2, p3)
                return ok and res or false
            end

            local oldGetIfCanUnequip = Modification.getIfCanUnequip
            Modification.getIfCanUnequip = function(p1, p2, p3)
                if AllUnlockedModIds[p1] then
                    return EquippedModId == p1
                end
                local ok, res = pcall(oldGetIfCanUnequip, p1, p2, p3)
                return ok and res or false
            end

            local oldGetIfEquipped = Modification.getIfEquipped
            Modification.getIfEquipped = function(p1, p2, p3)
                if EquippedModId and p1 == EquippedModId then return true end
                if AllUnlockedModIds[p1] then return false end
                local ok, res = pcall(oldGetIfEquipped, p1, p2, p3)
                return ok and res or false
            end

            local oldGetEquipped = Modification.getEquipped
            Modification.getEquipped = function(adorneeId, ...)
                local ok, list = pcall(oldGetEquipped, adorneeId, ...)
                if not ok or not list then list = {} end
                local res = {}
                for _, id in ipairs(list) do
                    if not (EquippedModId and AllUnlockedModIds[id]) then
                        table.insert(res, id)
                    end
                end
                if EquippedModId then
                    local item = ItemConfig and ItemConfig.match(EquippedModId):asNullable()
                    local ad = (item and item.Skin and item.Skin.Adornee) or (item and item.Mutation and item.Mutation.Adornee) or (item and item.Equipment and item.Equipment.Adornee)
                    if not adorneeId or ad == adorneeId or (adorneeId == 50 and ad == 448) or (adorneeId == 448 and ad == 50) then
                        table.insert(res, EquippedModId)
                    end
                end
                return res
            end

            local oldGetPref = Modification.getPreferredModification
            Modification.getPreferredModification = function(adorneeId, modType, ...)
                if EquippedModId and (modType == "Skin" or modType == "Mutation") then
                    local item = ItemConfig and ItemConfig.match(EquippedModId):asNullable()
                    local ad = (item and item.Skin and item.Skin.Adornee) or (item and item.Mutation and item.Mutation.Adornee) or (item and item.Equipment and item.Equipment.Adornee)
                    if ad and (ad == adorneeId or (adorneeId == 50 and ad == 448) or (adorneeId == 448 and ad == 50)) then
                        return EquippedModId
                    end
                end
                if oldGetPref then
                    local ok, res = pcall(oldGetPref, adorneeId, modType, ...)
                    return ok and res or nil
                end
                return nil
            end

            if Modification.Data and Modification.Data.Modification and Modification.Data.Modification.fromItemReplication then
                local oldFromRep = Modification.Data.Modification.fromItemReplication
                Modification.Data.Modification.fromItemReplication = function(player)
                    local buf = oldFromRep(player)
                    pcall(function()
                        for modId, _ in pairs(AllUnlockedModIds) do
                            buf = Modification.Data.Modification.setUnlock(modId, buf, true)
                        end
                    end)
                    return buf
                end
            end
        end

        pcall(function()
            if ModificationController then
                if ModificationController.SetEquipAsync then
                    local oldDirect = ModificationController.SetEquipAsync
                    ModificationController.SetEquipAsync = function(self, modId, isEquipped)
                        if isEquipped == nil then isEquipped = true end
                        equipSkin(modId, isEquipped)
                        if AllUnlockedModIds[modId] then
                            return { Success = true, Type = "Generic" }
                        end
                        return oldDirect(self, modId, isEquipped)
                    end
                end
                local up = debug.getupvalues(getmetatable(ModificationController).__index)
                local realController = up and up[1]
                local realMt = realController and getmetatable(realController)
                if realMt and realMt.SetEquipAsync then
                    local oldSetEquipReal = realMt.SetEquipAsync
                    realMt.SetEquipAsync = function(self, modId, isEquipped)
                        if isEquipped == nil then isEquipped = true end
                        equipSkin(modId, isEquipped)
                        if AllUnlockedModIds[modId] then
                            return { Success = true, Type = "Generic" }
                        end
                        return oldSetEquipReal(self, modId, isEquipped)
                    end
                end
                if realController and realController.OnEquip then
                    pcall(function()
                        realController.OnEquip.Event:Connect(function(modId)
                            if LegitOwnedModIds[modId] then
                                local item = ItemConfig and ItemConfig.match(modId):asNullable()
                                local ad = (item and item.Skin and item.Skin.Adornee) 
                                    or (item and item.Mutation and item.Mutation.Adornee)
                                    or (item and item.Equipment and item.Equipment.Adornee)
                                if ad then
                                    LegitEquippedModByAdornee[ad] = modId
                                end
                            end
                            if EquippedModId ~= modId then
                                equipSkin(modId, true)
                            end
                        end)
                    end)
                end
                if realController and realController.OnUnequip then
                    pcall(function()
                        realController.OnUnequip.Event:Connect(function(modId)
                            if EquippedModId == modId then
                                equipSkin(modId, false)
                            end
                        end)
                    end)
                end
            end
        end)

        allSkinsUnlocked = true
        return count
    end

    task.spawn(function()
    	pcall(function() ItemConfig = require(ReplicatedStorage:WaitForChild("ItemConfig", 3)) end)
    	pcall(function() Modification = require(ReplicatedStorage.Util:WaitForChild("Modification", 3)) end)
    	pcall(function() SkinVFX = require(ReplicatedStorage.Util:WaitForChild("SkinVFX", 3)) end)
    	pcall(function() SkinAppearance = require(ReplicatedStorage.Definitions.Skin:WaitForChild("Appearance", 3)) end)
    	pcall(function() ModificationController = require(ReplicatedStorage.Controllers:WaitForChild("ModificationController", 3)) end)
    	pcall(function() ModificationsMenu = require(ReplicatedStorage.Controllers.UI:WaitForChild("ModificationsMenu", 3)) end)
    	pcall(function() ItemReplicationService = require(ReplicatedStorage:WaitForChild("ItemReplicationService", 3)) end)
    	pcall(function() SharedSignals = require(ReplicatedStorage:WaitForChild("SharedSignals", 3)) end)
    	pcall(populateOfficialSkins)
    	pcall(unlockAllSkins)
    end)

            -- ── Bridge to the app menu ──────────────────────────────
            -- The original menu is gone; every control in the Optimizer tab
            -- calls through this table. Engine state stays owned here.
            local function resetAllSkinState()
                if EquippedModId then
                    local prev = EquippedModId
                    EquippedModId = nil
                    pcall(VisualEngine.clearModification, prev)
                    pcall(updateNativeConfiguratorUI, prev, false)
                end
                local char = LocalPlayer.Character
                for _, f in ipairs(SkinDB) do
                    pcall(stopVFXOnly, f)
                    pcall(resetIconColorOnly, f)
                    local attr = f.CharacterAttribute
                    if attr and char then
                        pcall(function() char:SetAttribute(attr, nil) end)
                    end
                    if attr then
                        pcall(function() LocalPlayer:SetAttribute(attr, nil) end)
                    end
                    local fName = f.VFXFolderName
                    if fName then
                        if char then
                            local fol = char:FindFirstChild(fName)
                            if fol then pcall(function() fol:Destroy() end) end
                        end
                        local lpFol = LocalPlayer:FindFirstChild(fName)
                        if lpFol then pcall(function() lpFol:Destroy() end) end
                    end
                end
            end

            local function fruitByName(name)
                for _, f in ipairs(SkinDB) do
                    if f.Fruit == name then return f end
                end
                return nil
            end

            -- Custom colorways first, then the official skins published by the
            -- game data. OfficialSkins is filled by populateOfficialSkins and
            -- refreshed lazily if the first scan ran before ItemConfig loaded.
            local function allSkinsFor(f)
                local out = {}
                for _, s in ipairs(f.CustomSkins or f.Skins or {}) do
                    out[#out + 1] = s
                end
                if not f.OfficialSkins or #f.OfficialSkins == 0 then
                    f.OfficialSkins = getOfficialSkinsForFruit(f)
                end
                for _, s in ipairs(f.OfficialSkins or {}) do
                    out[#out + 1] = s
                end
                return out
            end

            local function resolveSkin(f, key)
                if type(key) ~= "string" then return nil end
                if key:sub(1, 2) == "o:" then
                    local id = tonumber(key:sub(3))
                    if not id then return nil end
                    for _, s in ipairs(allSkinsFor(f)) do
                        if s.IsOfficial and s.ModId == id then return s end
                    end
                    return nil
                end
                if key:sub(1, 2) == "c:" then
                    local want = key:sub(3)
                    for _, s in ipairs(allSkinsFor(f)) do
                        if not s.IsOfficial and s.Name == want then return s end
                    end
                    return nil
                end
                return nil
            end

            local function applyEntry(f, skin)
                if skin.IsOfficial and skin.ModId then
                    if EquippedModId and EquippedModId ~= skin.ModId then
                        pcall(equipSkin, EquippedModId, false)
                    end
                    pcall(stopVFXOnly, f)
                    pcall(resetIconColorOnly, f)
                    equipSkin(skin.ModId, true)
                    pcall(updateFruitIconVisual, f, skin)
                else
                    if EquippedModId then
                        pcall(equipSkin, EquippedModId, false)
                    end
                    setIconColorOnly(skin.IconColor or Color3.fromRGB(255, 255, 255), f, skin)
                    startVFXOnly(f, skin.Colors, skin.ShiftedColors, skin)
                end
                return true
            end

            local function skinKey(skin)
                if skin.IsOfficial and skin.ModId then
                    return "o:" .. tostring(skin.ModId)
                end
                return "c:" .. tostring(skin.Name)
            end

            GENV.__DESYNC_SKINS = {
                UnlockAll = unlockAllSkins,
                ResetAll = resetAllSkinState,
                Apply = function(modId) return equipSkin(tonumber(modId) or modId, true) end,
                Clear = function(modId) return equipSkin(tonumber(modId) or modId, false) end,
                GetEquipped = function() return EquippedModId end,
                IsUnlocked = function() return allSkinsUnlocked end,
                Count = function()
                    local n = 0
                    for _ in pairs(AllUnlockedModIds) do n = n + 1 end
                    return n
                end,
                SkinDB = SkinDB,
                FindFruit = findFruitByModId,

                FruitNames = function()
                    local list = {}
                    for _, f in ipairs(SkinDB) do
                        list[#list + 1] = f.Fruit
                    end
                    return list
                end,

                -- Ordered { key, label } pairs for the skin dropdown. Custom
                -- entries first (they are always available), official after.
                SkinEntries = function(fruitName)
                    local f = fruitByName(fruitName)
                    local list = {}
                    if not f then return list end
                    for _, s in ipairs(allSkinsFor(f)) do
                        list[#list + 1] = {
                            key = skinKey(s),
                            label = (s.IsOfficial and "official · " or "custom · ") .. tostring(s.Name),
                        }
                    end
                    return list
                end,

                ApplySkin = function(fruitName, key)
                    local f = fruitByName(fruitName)
                    if not f then return false end
                    local skin = resolveSkin(f, key)
                    if not skin then return false end
                    return applyEntry(f, skin)
                end,

                ClearSkin = function(fruitName)
                    local f = fruitByName(fruitName)
                    if not f then return false end
                    if EquippedModId then
                        pcall(equipSkin, EquippedModId, false)
                    end
                    pcall(stopVFXOnly, f)
                    pcall(resetIconColorOnly, f)
                    return true
                end,

                SetIconColor = function(fruitName, color)
                    local f = fruitByName(fruitName)
                    if not f or typeof(color) ~= "Color3" then return false end
                    setIconColorOnly(color, f, nil)
                    return true
                end,

                SetVfxColor = function(fruitName, color)
                    local f = fruitByName(fruitName)
                    if not f or typeof(color) ~= "Color3" then return false end
                    startVFXOnly(f, { color }, nil, {
                        Name = "custom solid",
                        IconColor = color,
                        Colors = { color },
                        IsGradient = false,
                    })
                    return true
                end,

                StopVfx = function(fruitName)
                    local f = fruitByName(fruitName)
                    if not f then return false end
                    pcall(stopVFXOnly, f)
                    return true
                end,

                ResetIcon = function(fruitName)
                    local f = fruitByName(fruitName)
                    if not f then return false end
                    pcall(resetIconColorOnly, f)
                    return true
                end,

                IsFruitMatching = function(fruitName)
                    local f = fruitByName(fruitName)
                    return f and isFruitMatching(f) or false
                end,

                ApplyRaw = VisualEngine.applyModification,
                ClearRaw = VisualEngine.clearModification,
            }
        end)
        if not engineOk and type(warn) == 'function' then
            warn('[skin unlocker] ' .. tostring(engineErr))
        end
    end
end

local TabVisual = Window:AddTab({ Name = 'Visual', Icon = ICON_VISUAL, SubTabs = true })

local Ruban = api('Ruban')
local Stretched = api('Stretched')
local FakeHeadless = api('FakeHeadless')
local FakeKorblox = api('FakeKorblox')
local DracoCleaner = api('DracoCleaner')
local GhoulCleaner = api('GhoulCleaner')
local ControlRoom = api('ControlRoom')
local NoGfx = api('NoGfx')

-- Two real sub-tabs: Misc keeps the avatar tools, Optimizer holds every
-- cleaner so the Visual tab stays short and fits without scrolling.
local VisualMisc = TabVisual:AddSubTab('Misc', 'user')
local VisualOptimizer = TabVisual:AddSubTab('Optimizer', 'settings')

local dracoCfg = DracoCleaner and DracoCleaner:GetConfig() or {}
local ghoulCfg = GhoulCleaner and GhoulCleaner:GetConfig() or {}
local roomCfg = ControlRoom and ControlRoom:GetConfig() or {}

local stretchedCfg = {
    Enabled    = Stretched and Stretched:GetEnabled() or false,
    Resolution = Stretched and Stretched:GetResolution() or 0.75,
    ApplyFOV   = true,
    CustomFOV  = 80,
}

local RubanBox = VisualOptimizer:AddLeftGroupbox('Angel V4 Ruban')

RubanBox:AddToggle('RubanToggle', {
    Text = 'Angel V4 Ruban',
    Default = Ruban and Ruban:IsEnabled() or false,
    Callback = function(Value)
        if Ruban then Ruban:SetEnabled(Value) end
    end,
})

RubanBox:AddDropdown('RubanActivation', {
    Text = 'Activation',
    Values = { 'In V4', 'Always' },
    Default = Ruban and Ruban:GetActivationMode() or 'In V4',
    Callback = function(Value)
        if Ruban then Ruban:SetActivationMode(Value) end
    end,
})

RubanBox:AddDropdown('RubanMode', {
    Text = 'Mode',
    Values = { 'Trail', 'Elastique', 'Fixe' },
    Default = Ruban and Ruban:GetRenderMode() or 'Trail',
    Callback = function(Value)
        if Ruban then Ruban:SetRenderMode(Value) end
    end,
})

local GfxBox = VisualOptimizer:AddLeftGroupbox('No GFX')

GfxBox:AddDropdown('NoGfxMode', {
    Text = 'No GFX mode',
    Values = { 'Off', 'V1', 'V2' },
    Default = NoGfx and NoGfx:GetMode() or 'Off',
    Callback = function(Value)
        if NoGfx then NoGfx:SetMode(Value) end
    end,
})

local StretchBox = VisualMisc:AddLeftGroupbox('Stretched Screen')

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

local HeadlessBox = VisualMisc:AddRightGroupbox('Fake Headless')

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

local KorbloxBox = VisualMisc:AddRightGroupbox('Fake Korblox')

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

-- Skin unlocker. The engine above owns every Modification hook and palette
-- write; this box only calls the export table so a re-exec reuses the live
-- engine instead of wrapping it a second time.
local SkinApi = getgenv().__DESYNC_SKINS

local SkinBox = VisualOptimizer:AddRightGroupbox('Skin Unlocker')

SkinBox:AddToggle('SkinUnlockAll', {
    Text = 'Unlock all skins',
    Default = SkinApi ~= nil,
    Callback = function(Value)
        if Value and SkinApi then
            task.spawn(function()
                pcall(SkinApi.UnlockAll)
            end)
        end
    end,
})

local SkinStatus = SkinBox:AddLabel('skins: ready', true)

SkinBox:AddLabel('unlocked ids: ' .. (SkinApi and SkinApi.Count() or 0), true)

-- Fruit picker + skin picker. Values are labels; the key map keeps the
-- engine key ("o:<modId>" / "c:<name>") next to each label so the apply
-- button never has to parse display text.
local skinFruits = SkinApi and SkinApi.FruitNames() or {}
local skinFruitName = skinFruits[1] or 'none'
local skinKeysByLabel = {}

local SkinVariant

local function refreshVariantLabels(fruitName)
    local entries = SkinApi and SkinApi.SkinEntries(fruitName) or {}
    skinKeysByLabel = {}
    local labels = {}
    for i, e in ipairs(entries) do
        labels[i] = e.label
        skinKeysByLabel[e.label] = e.key
    end
    if #labels == 0 then
        labels[1] = 'none'
    end
    return labels
end

local initialLabels = refreshVariantLabels(skinFruitName)

SkinBox:AddDropdown('SkinFruit', {
    Text = 'Fruit',
    Values = (#skinFruits > 0) and skinFruits or { 'none' },
    Default = skinFruitName,
    Callback = function(Value)
        skinFruitName = Value
        local labels = refreshVariantLabels(Value)
        if SkinVariant then
            SkinVariant:SetValues(labels)
            SkinVariant:SetValue(labels[1])
        end
        pcall(function()
            local match = SkinApi and SkinApi.IsFruitMatching(Value)
            SkinStatus:SetText(Value .. (match and ': in hand' or ': not held'))
        end)
    end,
})

SkinVariant = SkinBox:AddDropdown('SkinVariant', {
    Text = 'Skin',
    Values = initialLabels,
    Default = initialLabels[1],
    Callback = function(Value)
        SkinStatus:SetText('selected: ' .. tostring(Value))
    end,
})

SkinBox:AddButton({
    Text = 'Apply selected skin',
    Func = function()
        if not SkinApi then return end
        local label = SkinVariant and SkinVariant.Value or nil
        local key = label and skinKeysByLabel[label] or nil
        if not key then
            pcall(function() SkinStatus:SetText('pick a skin first') end)
            return
        end
        task.spawn(function()
            local ok = SkinApi.ApplySkin(skinFruitName, key)
            pcall(function()
                SkinStatus:SetText(ok and (skinFruitName .. ': ' .. tostring(label))
                    or (skinFruitName .. ': apply failed'))
            end)
        end)
    end,
})

SkinBox:AddButton({
    Text = 'Clear skin from fruit',
    Func = function()
        if not SkinApi then return end
        task.spawn(function()
            pcall(SkinApi.ClearSkin, skinFruitName)
            pcall(function() SkinStatus:SetText(skinFruitName .. ': cleared') end)
        end)
    end,
})

SkinBox:AddColorPicker('SkinIconColor', {
    Title = 'Icon color',
    Default = Color3.fromRGB(160, 130, 235),
    Callback = function(color)
        if not SkinApi then return end
        pcall(SkinApi.SetIconColor, skinFruitName, color)
        pcall(function() SkinStatus:SetText(skinFruitName .. ': icon recolored') end)
    end,
})

SkinBox:AddColorPicker('SkinVfxColor', {
    Title = 'VFX color',
    Default = Color3.fromRGB(160, 130, 235),
    Callback = function(color)
        if not SkinApi then return end
        pcall(SkinApi.SetVfxColor, skinFruitName, color)
        pcall(function() SkinStatus:SetText(skinFruitName .. ': VFX recolored') end)
    end,
})

SkinBox:AddButton({
    Text = 'Stop VFX',
    Func = function()
        if SkinApi then
            task.spawn(function() pcall(SkinApi.StopVfx, skinFruitName) end)
        end
    end,
})

SkinBox:AddInput('SkinApplyId', {
    Text = 'Apply skin by item ID',
    Placeholder = 'e.g. 1049',
    Numeric = true,
    Finished = true,
    Callback = function(Value)
        if not SkinApi then return end
        local id = tonumber(Value)
        if not id then return end
        task.spawn(function()
            local ok = SkinApi.Apply(id)
            local text = ok and ('skin ' .. id .. ' applied') or ('skin ' .. id .. ' not found')
            pcall(function() SkinStatus:SetText(text) end)
        end)
    end,
})

SkinBox:AddButton({
    Text = 'Reset equipped skin',
    Func = function()
        if SkinApi then
            task.spawn(function()
                pcall(SkinApi.ResetAll)
                pcall(function() SkinStatus:SetText('skins: reset') end)
            end)
        end
    end,
})

local DracoBox = VisualOptimizer:AddRightGroupbox('Draco Cleaner')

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

local GhoulBox = VisualOptimizer:AddRightGroupbox('Ghoul Cleaner')

GhoulBox:AddToggle('GhoulToggle', {
    Text = 'Enable ghoul cleaner',
    Default = GhoulCleaner and GhoulCleaner:GetEnabled() or false,
    Callback = function(Value)
        if GhoulCleaner then GhoulCleaner:SetEnabled(Value) end
    end,
})

GhoulBox:AddToggle('GhoulRing', {
    Text = 'Hide ring',
    Default = ghoulCfg.HideRing ~= false,
    Callback = function(Value)
        if GhoulCleaner then GhoulCleaner:SetHideRing(Value) end
    end,
})

GhoulBox:AddToggle('GhoulCrows', {
    Text = 'Hide crows',
    Default = ghoulCfg.HideCrows ~= false,
    Callback = function(Value)
        if GhoulCleaner then GhoulCleaner:SetHideCrows(Value) end
    end,
})

GhoulBox:AddToggle('GhoulBursts', {
    Text = 'Hide feather bursts',
    Default = ghoulCfg.HideBursts ~= false,
    Callback = function(Value)
        if GhoulCleaner then GhoulCleaner:SetHideBursts(Value) end
    end,
})

GhoulBox:AddToggle('GhoulDark', {
    Text = 'Remove dark gradient',
    Default = ghoulCfg.RemoveDarkGradient ~= false,
    Callback = function(Value)
        if GhoulCleaner then GhoulCleaner:SetRemoveDarkGradient(Value) end
    end,
})

GhoulBox:AddToggle('GhoulTint', {
    Text = 'Remove screen tint',
    Default = ghoulCfg.RemoveScreenTint ~= false,
    Callback = function(Value)
        if GhoulCleaner then GhoulCleaner:SetRemoveScreenTint(Value) end
    end,
})

GhoulBox:AddToggle('GhoulSound', {
    Text = 'Mute aura sounds',
    Default = ghoulCfg.MuteSounds ~= false,
    Callback = function(Value)
        if GhoulCleaner then GhoulCleaner:SetMuteSounds(Value) end
    end,
})

GhoulBox:AddToggle('GhoulFreeze', {
    Text = 'Freeze transform anim',
    Default = ghoulCfg.FreezeTransform ~= false,
    Callback = function(Value)
        if GhoulCleaner then GhoulCleaner:SetOption('FreezeTransform', Value) end
    end,
})

local RoomBox = VisualOptimizer:AddLeftGroupbox('Control Room')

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

local Desync = api('DesyncSanguine')
local DesyncTap = api('DesyncSangTap')

-- One box, two replicas, toggles only. Range, lifetime and cooldown keep their
-- tuned defaults inside the modules — nothing else to configure here.
local DesyncBox = TabMacro:AddRightGroupbox('Desync Sanguine')

DesyncBox:AddToggle('DesyncTapToggle', {
    Text = 'Desync Sang — tap replica',
    Default = DesyncTap and DesyncTap:IsEnabled() or false,
    Callback = function(Value)
        if DesyncTap then DesyncTap:SetEnabled(Value) end
    end,
})

DesyncBox:AddToggle('DesyncSangToggle', {
    Text = 'Long C Sanguine — portal F',
    Default = Desync and Desync:IsEnabled() or false,
    Callback = function(Value)
        if Desync then Desync:SetEnabled(Value) end
    end,
})

-- Soru silent aim is embedded at the bottom of this file (search for
-- "Soru silent aim: our build"). This box only flips its flag: targeting,
-- prediction and the remote rewrite all live in that block.
local SoruBox = TabMacro:AddLeftGroupbox('Soru')

SoruBox:AddToggle('SoruSilentEnabled', {
    Text = 'Soru silent aim',
    Default = Config.SoruSilentEnabled ~= false,
    Callback = function(Value)
        Config.SoruSilentEnabled = Value
    end,
})

-- Arrival gap: the dash stops that many studs from the locked target instead
-- of on top of it. 0 leaves the old behaviour (dash straight onto the point).
SoruBox:AddSlider('SoruGapDistance', {
    Text = 'Dash gap',
    Min = 0,
    Max = 200,
    Default = Config.SoruGapDistance,
    Rounding = 0,
    Suffix = ' studs',
    Callback = function(Value)
        Config.SoruGapDistance = Value
    end,
})

SoruBox:AddDropdown('SoruGapSide', {
    Text = 'Gap side',
    Values = { 'Devant', 'Derrière', 'Sur lui' },
    Default = Config.SoruGapSide,
    Callback = function(Value)
        Config.SoruGapSide = Value
    end,
})

SoruBox:AddToggle('SoruGapOnlyAngel', {
    Text = 'Gap only as Angel V4',
    Default = Config.SoruGapOnlyAngel ~= false,
    Callback = function(Value)
        Config.SoruGapOnlyAngel = Value
    end,
})

-- Soru's own target selector. Kept separate from the Combat tab so a dash
-- radius can be tight while the gun keeps its wide scan.
local SoruTargets = TabMacro:AddRightGroupbox('Soru target')

SoruTargets:AddDropdown('SoruTargetMode', {
    Text = 'Targets',
    Values = { 'Both', 'Players Only', 'Enemies Only' },
    Default = Config.SoruTargetMode or Config.TargetMode,
    Callback = function(Value)
        Config.SoruTargetMode = Value
    end,
})

SoruTargets:AddDropdown('SoruPriority', {
    Text = 'Priority',
    Values = { 'Nearest', 'Crosshair', 'Low HP', 'Looking At Me', 'Lock Player' },
    Default = Config.SoruPriority or Config.TargetPriority,
    Callback = function(Value)
        Config.SoruPriority = Value
    end,
})

SoruTargets:AddDropdown('SoruAimMode', {
    Text = 'Search area',
    Values = { 'FOV', '360', '180' },
    Default = Config.SoruAimMode or 'FOV',
    Callback = function(Value)
        Config.SoruAimMode = Value
    end,
})

SoruTargets:AddSlider('SoruFOVRadius', {
    Text = 'Selection radius',
    Min = 10,
    Max = 800,
    Default = Config.SoruFOVRadius or Config.FOVRadius,
    Rounding = 0,
    Suffix = ' px',
    Callback = function(Value)
        Config.SoruFOVRadius = Value
    end,
})

SoruTargets:AddSlider('SoruMaxDistance', {
    Text = 'Max distance',
    Min = 20,
    Max = 5000,
    Default = Config.SoruMaxDistance or Config.MaxDistance,
    Rounding = 0,
    Suffix = ' studs',
    Callback = function(Value)
        Config.SoruMaxDistance = Value
    end,
})

SoruTargets:AddDropdown('SoruLockedPart', {
    Text = 'Aim part',
    Values = { 'HumanoidRootPart', 'Head', 'Torso' },
    Default = Config.SoruLockedPart or Config.LockedPartName,
    Callback = function(Value)
        Config.SoruLockedPart = Value
    end,
})

SoruTargets:AddToggle('SoruUsePrediction', {
    Text = 'Prediction',
    Default = Config.SoruUsePrediction ~= false,
    Callback = function(Value)
        Config.SoruUsePrediction = Value
    end,
})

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

-- Shiftlock: the game re-locks the camera after a mobile skill because the
-- restore in stopMove() never runs, and 0425's reflectMode ignores
-- SHIFTLOCK_DISABLED (SetIsMouseLocked(2 <= v5)). This box owns the mode
-- instead of fighting the lock every frame: the skill lock is allowed, then
-- the player's own mode comes back (see installShiftlockFix below).
local ShiftBox = TabMovement:AddRightGroupbox('Shiftlock')

ShiftBox:AddToggle('ShiftlockFix', {
    Text = 'Fix auto shiftlock',
    Default = Config.ShiftlockFix ~= false,
    Callback = function(Value)
        Config.ShiftlockFix = Value
    end,
})

ShiftBox:AddDropdown('ShiftlockMode', {
    Text = 'Camera mode',
    Values = { 'Keep current', 'Unlocked', 'Shiftlock' },
    Default = Config.ShiftlockMode or 'Keep current',
    Callback = function(Value)
        Config.ShiftlockMode = Value
        Config.__shiftlockDirty = true
    end,
})

ShiftBox:AddSlider('ShiftlockStuck', {
    Text = 'Stuck timeout',
    Min = 0.5,
    Max = 5,
    Default = Config.ShiftlockStuck or 1.25,
    Rounding = 2,
    Suffix = ' s',
    Callback = function(Value)
        Config.ShiftlockStuck = Value
    end,
})

ShiftBox:AddToggle('ShiftlockBlockSkills', {
    Text = 'Block during skills',
    Default = Config.ShiftlockBlockSkills == true,
    Callback = function(Value)
        Config.ShiftlockBlockSkills = Value
    end,
})

Config.__shiftlockLabel = ShiftBox:AddLabel('shiftlock: idle', true)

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
                top = 'Top left',
                centered = 'Top centered',
                content = 'Inside content',
            },
            Default = Layout.getMode(),
            Callback = function(Value)
                Layout.setMode(Value)
            end,
        })

        SettingsLayout:AddDropdown('LayoutTheme', {
            Text = 'Theme',
            Values = {
                site = 'Sex',
                mono = 'Mono',
                void = 'Void',
                ghost = 'Ghost',
                blood = 'Blood',
                chrome = 'Chrome',
                violet = 'Violet',
                ember = 'Ember',
                ice = 'Ice',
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

        SettingsLayout:AddButton({
            Text = 'Recentrer la fenêtre',
            Func = function()
                Layout.fit()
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
        if Config.UI then Config.UI.register(gui) end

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

    return TabSettings
end

local TabSettings = buildMenu()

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
    -- Autoload in its own guard, one frame late. The saved flags are replayed
    -- through the option callbacks, so every toggle has to exist first; and a
    -- failure in BuildConfigSection must not swallow the load.
    task.spawn(function()
        task.wait()
        guard('config-autoload', function()
            if type(SaveManager.LoadAutoloadConfig) == 'function' then
                SaveManager:LoadAutoloadConfig()
            end
        end)
    end)
end

if ThemeManager then
    guard('theme', function()
        ThemeManager:ApplyToTab(TabSettings)
    end)
end

Window:SetFooter('desync.cc  ·  loaded')

Library:Notify('desync.cc loaded', 5)

-- Soru silent aim: our build, embedded. The app never rewrites a Soru call
-- itself (see isSoruScript guards); this block owns targeting, prediction
-- and the remote rewrite. Same file that runs standalone.
--
-- Wrapped in a function on purpose: the chunk already carries ~190 live
-- locals, and a bare do-block shares the chunk's 200-register budget with
-- them. Luau fails to compile with "Out of local registers" once the Soru
-- locals are added, so the block gets its own frame.
local function installSoruSilentAim()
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
Config.SoruGapDistance   = Config.SoruGapDistance or 0
Config.SoruGapSide       = Config.SoruGapSide or "Devant"
Config.SoruGapOnlyAngel  = Config.SoruGapOnlyAngel ~= false
Config.FOVRadius         = Config.FOVRadius or 130
Config.MaxDistance       = Config.MaxDistance or 2000
Config.LockedPartName   = Config.LockedPartName or "HumanoidRootPart"
-- Defaults, not overrides: the menu toggles and the autoloaded config write
-- these two flags before this block runs. A bare `= true` here re-armed
-- prediction and slam-follow on every re-exec no matter what was saved.
if Config.PredictionEnabled == nil then Config.PredictionEnabled = true end
Config.PredictionFactor = Config.PredictionFactor or 0.115
if Config.SlamFollow == nil then Config.SlamFollow = true end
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

    -- The Soru toggle leads: a dash wants lead even when the gun's prediction
    -- is off, and SoruUsePrediction=false keeps it raw regardless.
    if not (Config.PredictionEnabled or Config.SoruUsePrediction) then return pos end
    if close then factor = factor * 0.45 end
    return pos + (velocity * factor)
end

-- Angel V4 gate. RaceTransformed is the shared V4 flag; the race name lives
-- in one of several places depending on the game build, so every source is
-- tried before falling back to "unknown".
local function soruRaceName()
    local character = LocalPlayer.Character
    if not character then return nil end
    local attr = character:GetAttribute("Race") or LocalPlayer:GetAttribute("Race")
    if type(attr) == "string" and attr ~= "" then return attr end
    local value = FindFirstChild(character, "Race") or FindFirstChild(LocalPlayer, "Race")
    if value and value:IsA("StringValue") then return value.Value end
    return nil
end

local function soruGapActive()
    local character = LocalPlayer.Character
    if not character then return false end
    local transformed = FindFirstChild(character, "RaceTransformed")
    if not (transformed and transformed:IsA("BoolValue") and transformed.Value) then
        return false
    end
    if not Config.SoruGapOnlyAngel then return true end
    local race = soruRaceName()
    -- Unreadable race: keep the gap working instead of silently disabling it.
    if not race then return true end
    race = string.lower(race)
    return race:find("ange", 1, true) ~= nil or race:find("skypi", 1, true) ~= nil
end

-- Stops the dash `SoruGapDistance` studs short of the target (or past it on
-- "Derrière"). The Y stays the predicted one; only the horizontal approach
-- changes. A gap wider than the actual separation collapses to the body so
-- the dash never crosses through the target.
local function soruGapPoint(target, base)
    local gap = tonumber(Config.SoruGapDistance) or 0
    if gap <= 0 or not soruGapActive() then return base end
    local side = Config.SoruGapSide or "Devant"
    if side == "Sur lui" then return base end
    local character = LocalPlayer.Character
    local myPart = character and (FindFirstChild(character, "HumanoidRootPart")
        or FindFirstChild(character, "Torso"))
    if not myPart then return base end
    local myPos = myPart.Position
    local flat = Vector3.new(base.X - myPos.X, 0, base.Z - myPos.Z)
    local separation = (base - myPos).Magnitude
    if flat.Magnitude < 0.01 or separation < 0.01 then return base end
    if gap >= separation then return base end
    local dir = flat.Unit
    if side == "Derrière" then
        return base + dir * gap
    end
    return base - dir * gap
end

-- Single entry for every Soru write: prediction first, gap applied on top.
-- Both the Mouse.Hit hook and the FireServer/InvokeServer rewrite use this so
-- the dash point can never disagree with itself mid-cast.
local function soruAimPoint(target)
    if Config.SoruUsePrediction == false then
        return soruGapPoint(target, target.Position)
    end
    return soruGapPoint(target, predictPosition(target))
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

local function collectCandidates(targetMode)
    table.clear(candidates)
    local mode = targetMode or Config.TargetMode or "Both"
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

-- The dash runs the shared scanner with its own profile: same selection maths
-- as the gun, different radius / priority / part. One table, reused, because
-- the heartbeat calls this 20 times a second.
local soruProfile = {}
local function soruTarget()
    local scan = Config.__scanTarget
    if not scan then return nil end
    local mode = Config.SoruAimMode or Config.SilentAimMode or "FOV"
    -- The shared scanner keys on the degree-suffixed names; the menu stores
    -- ASCII so the dropdown stays portable across editors.
    if mode == "360" then mode = "360\194\176"
    elseif mode == "180" then mode = "180\194\176" end
    local profile = soruProfile
    profile.mode = mode
    profile.maxDistance = Config.SoruMaxDistance or Config.MaxDistance
    profile.fovRadius = Config.SoruFOVRadius or Config.FOVRadius
    profile.hitPart = Config.SoruLockedPart or Config.LockedPartName
    profile.targetMode = Config.SoruTargetMode or Config.TargetMode
    profile.priority = Config.SoruPriority or Config.TargetPriority
    return scan(profile)
end

-- The dash point is served by the app's single __index hook (see "Every GPO
-- moveset" higher up): that hook recognises the game's Soru LocalScript and asks
-- this table for the point. No second hook here, and no remote rewrite —
-- CommE("Soru") is written by the game with the position we hand it, and
-- rewriting the payload server-side is what desynced the character and killed
-- held skills the moment the toggle went on.
SoruAim = {
    getTarget = function() return currentTarget end,
    getPoint  = function(target) return soruAimPoint(target) end,
}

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
        targetCandidate = soruTarget()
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
end

-- /e hide and /e show. The emote prefix never reaches the server, so the chat
-- input box itself is watched: the exact text is matched on submit, the box is
-- cleared and the command never turns into an emote or a chat line.
do
    local ui = Config.UI

    local function setHidden(hidden)
        if not ui or ui.hidden == hidden then return end
        if Library and Library.ScreenGui then ui.guis[Library.ScreenGui] = true end
        for gui in pairs(ui.guis) do
            if typeof(gui) ~= "Instance" or not gui.Parent then
                ui.guis[gui] = nil
            elseif hidden then
                ui.saved[gui] = gui.Enabled
                gui.Enabled = false
            else
                gui.Enabled = ui.saved[gui] ~= false
            end
        end
        ui.hidden = hidden
        if not hidden and Library and Library.Notify then
            Library:Notify('ui shown')
        end
    end
    if ui then ui.setHidden = setHidden end

    local function matchCommand(text)
        local cmd = string.lower(tostring(text or '')):match('^%s*(.-)%s*$')
        if cmd == '/e hide' or cmd == '/hide' then return true end
        if cmd == '/e show' or cmd == '/show' then return false end
        return nil
    end

    local watched = {}
    local function watchBox(box)
        if watched[box] or not box:IsA('TextBox') then return end
        watched[box] = true
        box.FocusLost:Connect(function()
            local hidden = matchCommand(box.Text)
            if hidden == nil then return end
            box.Text = ''
            setHidden(hidden)
        end)
    end

    local function watchBranch(root)
        if not root then return end
        pcall(function()
            if root:IsA('TextBox') then watchBox(root) end
            for _, descendant in ipairs(root:GetDescendants()) do
                if descendant:IsA('TextBox') then watchBox(descendant) end
            end
            root.DescendantAdded:Connect(function(descendant)
                if descendant:IsA('TextBox') then watchBox(descendant) end
            end)
        end)
    end

    watchBranch(LocalPlayer:FindFirstChildOfClass('PlayerGui'))
    pcall(function() watchBranch(game:GetService('CoreGui')) end)
    pcall(function() if gethui then watchBranch(gethui()) end end)
    if Library and Library.ScreenGui then watchBranch(Library.ScreenGui) end

    -- Fallback for builds whose chat still routes the line to the server.
    LocalPlayer.Chatted:Connect(function(message)
        local hidden = matchCommand(message)
        if hidden ~= nil then setHidden(hidden) end
    end)

    -- Enter is handled through the focused box: works on every chat UI, even
    -- when CoreGui is not readable for the descendant scan above.
    UserInputService.InputBegan:Connect(function(input)
        if input.KeyCode ~= Enum.KeyCode.Return
            and input.KeyCode ~= Enum.KeyCode.KeypadEnter then
            return
        end
        local box = UserInputService:GetFocusedTextBox()
        if not box then return end
        local hidden = matchCommand(box.Text)
        if hidden == nil then return end
        box.Text = ''
        setHidden(hidden)
    end)
end

-- Shiftlock fix (mobile). Kept in its own function frame on purpose: the
-- watchdog and its closures would otherwise eat into the chunk's 200-register
-- budget, the same reason installSoruSilentAim() is wrapped.
(function()
    local players = game:GetService('Players')
    local replicated = game:GetService('ReplicatedStorage')
    local localPlayer = players.LocalPlayer
    if not localPlayer then
        return
    end

    local state = {
        desired = nil,
        lastTap = -math.huge,
        lastBusyAt = 0,
        busySince = nil,
        lastApplyAt = -math.huge,
        restoreDelay = 0.15,
        maxSkillSeconds = 8,
        reapplyCooldown = 0.5,
        controller = nil,
        cameraModule = nil,
        getMode = nil,
        setMode = nil,
        global = nil,
        firstPatch = false,
        status = '',
    }

    local function clock()
        return os.clock()
    end

    local function enabled()
        return Config.ShiftlockFix ~= false
    end

    local function skillBlocked()
        return Config.ShiftlockBlockSkills == true
    end

    local function setStatus(text)
        if state.status == text then
            return
        end
        state.status = text
        Config.__shiftlockStatus = text
        local label = Config.__shiftlockLabel
        if label and label.SetText then
            pcall(function()
                label:SetText(text)
            end)
        end
    end

    -- Lazily resolve the game services: the loader can run before
    -- PlayerScripts/PlayerModule exist, and a hard WaitForChild here would
    -- block the whole app on a game that is not Blox Fruits.
    local function resolve()
        if not state.cameraModule then
            local scripts = localPlayer:FindFirstChild('PlayerScripts')
            local playerModule = scripts and scripts:FindFirstChild('PlayerModule')
            local cameraModule = playerModule and playerModule:FindFirstChild('CameraModule')
            if cameraModule then
                local ok, required = pcall(require, cameraModule)
                if ok and type(required) == 'table' then
                    state.cameraModule = required
                end
            end
        end

        local events = replicated:FindFirstChild('Events')
        if events then
            state.getMode = state.getMode or events:FindFirstChild('GetCurrentMobileMouseLockMode')
            state.setMode = state.setMode or events:FindFirstChild('SetMobileMouseLockMode')
        end

        if not state.global then
            local globalModule = replicated:FindFirstChild('Global')
            if globalModule then
                local ok, required = pcall(require, globalModule)
                if ok and type(required) == 'table' then
                    state.global = required
                end
            end
        end
    end

    local function readMode()
        local event = state.getMode
        if not event then
            return nil
        end
        local ok, mode = pcall(function()
            return event:Invoke()
        end)
        if ok and typeof(mode) == 'number' then
            return mode
        end
        return nil
    end

    local function requestMode(mode)
        local event = state.setMode
        if not event or mode == nil then
            return
        end
        if clock() - state.lastApplyAt < state.reapplyCooldown then
            return
        end
        state.lastApplyAt = clock()
        pcall(function()
            event:Fire(mode)
        end)
    end

    local function shiftlockDisabled()
        local value = localPlayer:GetAttribute('SHIFTLOCK_DISABLED')
        return typeof(value) == 'number' and value > 0
    end

    -- An equipped tool using a move keeps a BoolValue "Holding" at true.
    local function toolHolding()
        local character = localPlayer.Character
        if not character then
            return false
        end
        for _, child in ipairs(character:GetChildren()) do
            local holding = child:FindFirstChild('Holding')
            if holding and holding:IsA('BoolValue') and holding.Value then
                return true
            end
        end
        return false
    end

    local function skillActive()
        if toolHolding() then
            return true
        end
        local global = state.global
        if global then
            if global.busy ~= nil and global.busy ~= false then
                return true
            end
            if global.mobileSelection ~= nil then
                return true
            end
        end
        return false
    end

    local function wantsLock()
        return (state.desired or 1) >= 2
    end

    -- The only write that really moves the camera: patch it instead of
    -- re-asserting a mode every frame (which fought the skill aim lock).
    local function patch(controller)
        if not controller or controller.__desyncShiftlock then
            return
        end
        controller.__desyncShiftlock = true

        local oldSet = controller.SetIsMouseLocked
        controller.__desyncOldSet = oldSet

        controller.SetIsMouseLocked = function(self, want)
            if not enabled() then
                return oldSet(self, want)
            end
            if want then
                if shiftlockDisabled() then
                    -- 0425 l.70: the flag must win over the stored mode.
                    want = false
                elseif (clock() - state.lastTap) <= 0.9 then
                    -- A real tap on the in-game button: keep the player's choice.
                elseif wantsLock() then
                    -- The player asked for the lock, let the game apply it.
                elseif not skillBlocked() and skillActive() then
                    -- Skill aim lock: allowed, the watchdog restores after.
                else
                    -- Automatic re-lock (respawn echo, attribute update, event).
                    want = false
                end
            end
            return oldSet(self, want)
        end

        if not state.firstPatch then
            state.firstPatch = true
            if not wantsLock() then
                pcall(function()
                    oldSet(controller, false)
                end)
            end
        end
    end

    local function bindButton()
        local playerGui = localPlayer:FindFirstChild('PlayerGui')
        if not playerGui then
            return
        end
        local gui = playerGui:FindFirstChild('MobileMouselock')
        local frame = gui and gui:FindFirstChild('Frame')
        if not frame or frame.__desyncShiftlockBound then
            return
        end
        frame.__desyncShiftlockBound = true

        local function markTap()
            state.lastTap = clock()
        end

        pcall(function()
            frame.Activated:Connect(markTap)
        end)
        pcall(function()
            frame.MouseButton1Click:Connect(markTap)
        end)
    end

    local function tick()
        resolve()

        local label = Config.ShiftlockMode or 'Keep current'
        local requested = (label == 'Unlocked' and 1) or (label == 'Shiftlock' and 3) or nil
        if requested then
            state.desired = requested
        elseif state.desired == nil then
            state.desired = readMode() or 1
        end
        if Config.__shiftlockDirty then
            Config.__shiftlockDirty = false
            state.lastApplyAt = -math.huge
        end

        if not enabled() then
            setStatus('shiftlock: off')
            return
        end

        local controller = state.cameraModule and state.cameraModule.activeCameraController
        state.controller = controller
        if not controller then
            setStatus(state.cameraModule and 'shiftlock: awaiting camera' or 'shiftlock: not available')
            return
        end

        patch(controller)
        bindButton()

        local now = clock()
        local tapAge = now - state.lastTap
        if tapAge <= 0.9 and tapAge >= 0.05 then
            local mode = readMode()
            if mode then
                state.desired = mode
            end
        end

        local busy = skillActive()
        if busy then
            if not state.busySince then
                state.busySince = now
            end
            if now - state.busySince > state.maxSkillSeconds then
                busy = false
            end
        else
            state.busySince = nil
        end

        if busy then
            state.lastBusyAt = now
            setStatus('shiftlock: skill lock')
            return
        end

        if shiftlockDisabled() then
            setStatus('shiftlock: disabled by game')
            return
        end

        local sinceBusy = now - state.lastBusyAt
        if tapAge <= 0.9 or sinceBusy < state.restoreDelay then
            setStatus('shiftlock: ' .. string.lower(label))
            return
        end

        if wantsLock() then
            setStatus('shiftlock: ' .. string.lower(label))
            return
        end

        -- Wanted mode is unlocked: undo a camera left locked, then repair a
        -- mode 3 the game forgot about once it has clearly stuck.
        if controller.GetIsMouseLocked then
            local ok, locked = pcall(function()
                return controller:GetIsMouseLocked()
            end)
            if ok and locked then
                pcall(function()
                    controller:SetIsMouseLocked(false)
                end)
            end
        end

        local mode = readMode()
        if mode and mode >= 2 and sinceBusy >= (tonumber(Config.ShiftlockStuck) or 1.25) then
            requestMode(state.desired or 1)
        end
        setStatus('shiftlock: unlocked')
    end

    task.spawn(function()
        while not Library.Unloaded do
            local ok, err = pcall(tick)
            if not ok then
                setStatus('shiftlock: error - ' .. tostring(err))
                task.wait(1)
            end
            task.wait(0.1)
        end
    end)

    -- Respawn: the game replays its memorised mode, so re-apply ours.
    Library:GiveSignal(localPlayer.CharacterAdded:Connect(function()
        task.wait(1.2)
        if not enabled() then
            return
        end
        resolve()
        state.controller = state.cameraModule and state.cameraModule.activeCameraController or nil
        patch(state.controller)
        if state.desired and not shiftlockDisabled() then
            state.lastApplyAt = -math.huge
            requestMode(state.desired)
        end
    end))
end)()

installSoruSilentAim()
