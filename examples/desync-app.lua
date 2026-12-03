
if not LPH_OBFUSCATED then
    LPH_OBFUSCATED  = false
    LPH_ATTRIBUTES  = function(...) end
    LPH_ENCSTR      = function(...) return (...) end
    LPH_ENCFUNC     = function(...) return (...) end
    LPH_CRASH       = function() while true do end end
    LPH_HOOK        = function(...) return (...) end
    VM              = function(...) end
    NONE            = nil
    FAST            = nil
    MEDIUM          = nil
    HIGH            = nil
    MAXIMUM         = nil
    SUPER           = nil
    MINIMUM         = nil
    ERROR_HANDLING  = function(...) end
    PRESET          = function(...) end
    TRANSFORM       = function(...) end
    CONTROL_FLOW    = nil
    EXTRACT         = nil
end

local cloneref      = cloneref or function(obj) return obj end
local clonefunction = clonefunction or function(fn) return fn end
local newcclosure   = newcclosure or function(fn) return fn end
local getgenv       = getgenv or function() return _G end

local _rawHWID = _G.NamelessHWID
if not _G.NamelessLoaded or type(_rawHWID) ~= "string" or #_rawHWID < 5 then
    local Players = cloneref(game:GetService("Players"))
    local lp = Players.LocalPlayer or Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    if lp then
        lp:Kick("\n[Nameless Security]\nDirect execution forbidden!\nYou must launch NamelessWare via the official Loader.")
    end
    return
end

if _G.NamelessWareRunning then
    warn("[NamelessWare] Script is already running!")
    return
end
_G.NamelessLoaded = true
_G.NamelessWareRunning = true
local _genv = (getgenv and getgenv()) or _G
_genv.NamelessLoaded = true
_genv.NamelessWareRunning = true
_genv.NamelessHWID = _rawHWID
if _genv._G and type(_genv._G) == "table" then
    _genv._G.NamelessLoaded = true
    _genv._G.NamelessWareRunning = true
    _genv._G.NamelessHWID = _rawHWID
end
if shared and type(shared) == "table" then
    shared.NamelessLoaded = true
    shared.NamelessWareRunning = true
    shared.NamelessHWID = _rawHWID
end

local _SessionHWID = _rawHWID

local _rawLoadstring = clonefunction(loadstring)

task.spawn(function()
    local HttpService = cloneref(game:GetService("HttpService"))
    local Players = cloneref(game:GetService("Players"))
    local lp = Players.LocalPlayer or Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    local safeHttpGet = clonefunction(game.HttpGet)
    local safeJSONDecode = clonefunction(HttpService.JSONDecode)

    local ALLOW_LIST_URL = "http://195.95.144.231:25571/allow.js"

    local function getClientHWID()
        local hwid
        pcall(function()
            local rbxAnalytics = cloneref(game:GetService("RbxAnalyticsService"))
            if rbxAnalytics and rbxAnalytics.GetClientId then
                hwid = rbxAnalytics:GetClientId()
            end
        end)
        if not hwid then
            pcall(function()
                if gethwid then hwid = gethwid() end
            end)
        end
        if not hwid then
            hwid = (lp and tostring(lp.UserId) or "0") .. "-" .. HttpService:GenerateGUID(false):sub(1, 12)
        end
        return tostring(hwid)
    end

    local function checkWhitelist(hwidToCheck)
        local ok, response = pcall(function()
            return safeHttpGet(game, ALLOW_LIST_URL)
        end)
        if not ok or type(response) ~= "string" or response == "" then
            return nil
        end

        local directOk, parsed = pcall(function()
            return safeJSONDecode(HttpService, response)
        end)
        if directOk and type(parsed) == "table" then
            for _, h in ipairs(parsed) do
                if tostring(h) == tostring(hwidToCheck) then
                    return true
                end
            end
            return false
        end

        local startIdx = response:find("%[")
        local endIdx = response:match(".*()%]")
        if startIdx and endIdx and endIdx > startIdx then
            local arrStr = response:sub(startIdx, endIdx)
            local arrOk, arr = pcall(function()
                return safeJSONDecode(HttpService, arrStr)
            end)
            if arrOk and type(arr) == "table" then
                for _, h in ipairs(arr) do
                    if tostring(h) == tostring(hwidToCheck) then
                        return true
                    end
                end
                return false
            end
        end

        for line in response:gmatch("[^\r\n]+") do
            local trimmed = line:match("^%s*(.-)%s*$")
            if trimmed then
                trimmed = trimmed:gsub("^[\"']", ""):gsub("[\"',;%s]*$", "")
                if tostring(trimmed) == tostring(hwidToCheck) then
                    return true
                end
            end
        end

        return false
    end

    local actualHWID = getClientHWID()
    if actualHWID and #actualHWID > 5 and _SessionHWID and #_SessionHWID > 5 then
        if actualHWID ~= _SessionHWID then
            _G.NamelessLoaded = false
            _G.NamelessWareRunning = false
            if lp then
                lp:Kick("\n[Nameless Security]\nHWID Mismatch detected!\nYou must launch NamelessWare via the official Loader.")
            end
            return
        end
    end

    local initialAllowed = checkWhitelist(_SessionHWID)
    if initialAllowed == false then
        _G.NamelessLoaded = false
        _G.NamelessWareRunning = false
        if lp then
            lp:Kick("\n[Nameless Security]\nAccess Denied!\nYour HWID is not in the whitelist.")
        end
        return
    end

    local failedAttempts = 0
    while _G.NamelessLoaded and task.wait(30) do
        local status = checkWhitelist(_SessionHWID)
        if status == false then
            failedAttempts = failedAttempts + 1
            if failedAttempts >= 2 then
                _G.NamelessLoaded = false
                _G.NamelessWareRunning = false
                if lp then
                    lp:Kick("\n[Nameless Security]\nYour HWID access has been revoked or expired.")
                end
                break
            end
        elseif status == true then
            failedAttempts = 0
        end
    end
end)

local pcall         = pcall
local type          = type
local typeof        = typeof
local tostring      = tostring
local tonumber      = tonumber
local ipairs        = ipairs
local pairs         = pairs
local unpack        = unpack or table.unpack
local select        = select
local rawget        = rawget
local rawset        = rawset
local setmetatable  = setmetatable
local getmetatable  = getmetatable

local _math        = math
local _mathClamp   = math.clamp
local _mathFloor   = math.floor
local _mathMax     = math.max
local _mathMin     = math.min
local _mathAbs     = math.abs
local _mathCos     = math.cos
local _mathSin     = math.sin
local _mathPi      = math.pi
local _mathHuge    = math.huge
local _mathRandom  = math.random
local _mathSqrt    = math.sqrt
local _osClock     = os.clock
local _stringFind  = string.find
local _stringLower = string.lower
local _stringFormat = string.format
local _stringSub   = string.sub
local _stringMatch = string.match
local _tableClear  = table.clear
local _tableInsert = table.insert
local _tableFind   = table.find
local _tableSort   = table.sort
local _tonumber    = tonumber
local _tostring    = tostring
local _type        = type
local _typeof      = typeof
local _pcall       = pcall
local _ipairs      = ipairs
local _pairs       = pairs
local _tick        = tick
local _unpack      = unpack
local _select      = select
local _rawget      = rawget
local _rawset      = rawset
local _setmetatable = setmetatable
local _V3New       = Vector3.new
local _V3zero      = Vector3.zero
local _V2New       = Vector2.new
local _CFrameNew   = CFrame.new
local _CFrameLookAt = CFrame.lookAt
local _C3fromRGB   = Color3.fromRGB
local _C3fromHSV   = Color3.fromHSV
local _UDim2New    = UDim2.new
local _Instance    = Instance.new

local BASE = "https://raw.githubusercontent.com/xvbxvvv/Obsidian/189de409147fb647406327322c9695a2cdfbb927/"

local Obsidian = loadstring(game:HttpGet(BASE .. "Library.lua"))()

local SaveManager, ThemeManager
do
    local ok, res = pcall(function()
        return loadstring(game:HttpGet(BASE .. "addons/SaveManager.lua"))()
    end)
    SaveManager = ok and res or nil
end
do
    local ok, res = pcall(function()
        return loadstring(game:HttpGet(BASE .. "addons/ThemeManager.lua"))()
    end)
    ThemeManager = ok and res or nil
end

local RealWindow = Obsidian:CreateWindow({
    Title = "desync.cc",
    Icon = Obsidian.Logo,
    Size = UDim2.fromOffset(720, 600),
    Center = true,
    AutoShow = true,
    Resizable = true,
    CornerRadius = 12,
    NotifySide = "Right",
    TabIconOnly = true,
})

local function PushNotify(args, duration)
    if type(args) == "table" then
        Obsidian:Notify(tostring(args.Content or args.Title or ""), args.Duration or 3)
    else
        Obsidian:Notify(tostring(args), duration or 3)
    end
end

local Library = {}
Library.ScreenGui = Obsidian.ScreenGui
Library.SaveManager = SaveManager
Library.ThemeManager = ThemeManager
Library.Notify = PushNotify

function Library:Notify(args, duration)
    PushNotify(args, duration)
end

function Library:Unload()
    pcall(function()
        Obsidian:Unload()
    end)
end

function Library:CreateWindow()
    return setmetatable({}, WindowAPI)
end

local SectionAPI = {}
SectionAPI.__index = SectionAPI

function SectionAPI:AddToggle(o)
    local el = self.groupbox:AddToggle(o.Flag or o.Name, {
        Text = o.Name,
        Default = o.Default == true,
        Callback = o.Callback,
        Disabled = o.Disabled == true,
        Risky = o.Risky == true,
    })

    if o.Keybind then
        el:AddKeyPicker((o.Flag or o.Name) .. "Keybind", {
            Text = o.Name,
            Default = o.Keybind,
            Mode = "Toggle",
            SyncToggleState = true,
        })
    end

    return el
end

function SectionAPI:AddSlider(o)
    return self.groupbox:AddSlider(o.Flag or o.Name, {
        Text = o.Name,
        Min = o.Min,
        Max = o.Max,
        Default = o.Default,
        Suffix = o.Suffix,
        Rounding = o.Decimals or 0,
        Callback = o.Callback,
    })
end

function SectionAPI:AddDropdown(o)
    local el = self.groupbox:AddDropdown(o.Flag or o.Name, {
        Text = o.Name,
        Values = o.Options or {},
        Default = o.Default,
        Multi = o.Multi == true,
        Callback = o.Callback,
    })
    el.Refresh = function(_, values)
        el:SetValues(values)
    end
    return el
end

function SectionAPI:AddButton(o)
    return self.groupbox:AddButton({
        Text = o.Name,
        Func = o.Callback,
    })
end

function SectionAPI:AddColorPicker(o)
    return self.groupbox:AddColorPicker(o.Flag or o.Name, {
        Title = o.Name,
        Default = o.Default,
        Callback = o.Callback,
    })
end

function SectionAPI:AddInput(o)
    return self.groupbox:AddInput(o.Flag or o.Name, {
        Text = o.Name,
        Default = o.Default or "",
        Placeholder = o.Placeholder,
        Callback = o.Callback,
    })
end

function SectionAPI:AddSubHeader(text)
    return self.groupbox:AddLabel(text)
end

local TabAPI = {}
TabAPI.__index = TabAPI

function TabAPI:CreateSection(name, icon, side)
    local groupbox = if side == "Right"
        then self.tab:AddRightGroupbox(name)
        else self.tab:AddLeftGroupbox(name)
    return setmetatable({ groupbox = groupbox, tab = self.tab }, SectionAPI)
end

local WindowAPI = {}
WindowAPI.__index = WindowAPI
WindowAPI.ScreenGui = Obsidian.ScreenGui

function WindowAPI:AddCategory() end

function WindowAPI:CreateTab(info)
    local tab = RealWindow:AddTab(info.Name, info.Icon)
    return setmetatable({ tab = tab }, TabAPI)
end

WindowAPI.SetVisible = function(state)
    local frame = RealWindow.MainFrame
    if not frame then
        return
    end
    if state == nil then
        state = not frame.Visible
    end
    frame.Visible = state
end

Window = Library:CreateWindow({
    Title = 'NAMELESS <font color="#A55FFF">WARE</font>',
    SubTitle = "Macro - default hotkeys",
    Accent = _C3fromRGB(165, 95, 255),
    LogoUrl = "https://raw.githubusercontent.com/ApparentlyZen/image-namelessWare/main/165abdd521328d77324b02ce8a77e090_1780162334922.webp"
})

Window:AddCategory("Main")
Tabs = {
    Macro       = Window:CreateTab({ Name = "Macro", Icon = "rbxassetid://119681778821452", Subtitle = "Macro - Speed & Key Repeat Tweaks" }),
    SilentAim   = Window:CreateTab({ Name = "Silent Aim", Icon = "rbxassetid://10734975692", Subtitle = "Silent Aim - Targets & Accuracy" }),
    SABlacklist = Window:CreateTab({ Name = "SA Blacklist", Icon = "rbxassetid://10723415903", Subtitle = "SA Blacklist - Filters & Ignore List" }),
    Glitch      = Window:CreateTab({ Name = "Glitch", Icon = "rbxassetid://84630028414530", Subtitle = "Glitch - Physics & Ability Boosts" }),
}

Window:AddCategory("Player")
Tabs.Movement   = Window:CreateTab({ Name = "Movement", Icon = "rbxassetid://103201682357056", Subtitle = "Player - Speed, Jump & Flight" })
Tabs.Visuals    = Window:CreateTab({ Name = "Visuals", Icon = "rbxassetid://10723346959", Subtitle = "Visuals - ESP & Appearance" })

Window:AddCategory("More")
Tabs.Misc       = Window:CreateTab({ Name = "Misc", Icon = "rbxassetid://136365218255099", Subtitle = "More - Tools, Performance & Utilities" })
Tabs.Settings   = Window:CreateTab({ Name = "Settings", Icon = "rbxassetid://10734950309", Subtitle = "Settings - Profiles, Themes & Menu Controls" })

Players = cloneref(game:GetService("Players"))
lp = Players.LocalPlayer
RunService = cloneref(game:GetService("RunService"))
UserInputService = cloneref(game:GetService("UserInputService"))
camera = workspace.CurrentCamera
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    camera = workspace.CurrentCamera or camera
end)
RS = cloneref(game:GetService("ReplicatedStorage"))
ReplicatedStorage = RS
Lighting = cloneref(game:GetService("Lighting"))
Debris = cloneref(game:GetService("Debris"))

pcall(function()
    local RS2 = cloneref(game:GetService("ReplicatedStorage"))
    local CM = require(RS2:WaitForChild("CameraModule", 10))
    RunService.RenderStepped:Connect(function()
        if CM and CM.activeCameraController and CM.activeCameraController.GetIsMouseLocked then
            if CM.activeCameraController:GetIsMouseLocked() then
                CM.activeCameraController:SetIsMouseLocked(false)
            end
        end
        if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
            UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        end
    end)
end)

SilentAimModule = nil
ESPModule = nil
StretchedModule = nil
InvisibleControlRoomModule = nil
DracoCleanerModule = nil

function getSafeGuiParent(gui)
    local parent = nil
    if gethui then
        parent = gethui()
    elseif syn and syn.protect_gui then
        if gui then syn.protect_gui(gui) end
        parent = cloneref(game:GetService("CoreGui"))
    elseif getgui then
        parent = getgui()
    else
        parent = lp:FindFirstChild("PlayerGui") or cloneref(game:GetService("CoreGui"))
    end
    if gui and parent then
        gui.Parent = parent
    end
    return parent
end

_isScriptHidden = false

function setNamelessHidden(shouldHide)
    _isScriptHidden = shouldHide

    if Window then
        if Window.ScreenGui then
            Window.ScreenGui.Enabled = not shouldHide
        end
        if shouldHide then
            if Window.SetVisible then pcall(Window.SetVisible, false) end
        else
            if Window.SetVisible then pcall(Window.SetVisible, true) end
        end
    end

    if SilentAimModule and SilentAimModule.ScreenGui then
        SilentAimModule.ScreenGui.Enabled = not shouldHide
    end

    local containers = {}
    if gethui then pcall(function() table.insert(containers, gethui()) end) end
    pcall(function() table.insert(containers, cloneref(game:GetService("CoreGui"))) end)
    pcall(function()
        local pgui = lp:FindFirstChild("PlayerGui")
        if pgui then table.insert(containers, pgui) end
    end)

    local targetNames = {
        ["NamelessWare_UI"] = true,
        ["NamelessWare_TGSoru_UI"] = true,
        ["NamelessWare_TGMacro_UI"] = true,
        ["FOV_System_Linoria"] = true,
        ["SuperJumpBtn"] = true,
        ["ESPMiniToggle"] = true,
        ["StretchedMiniToggle"] = true,
        ["MiniToggle"] = true,
    }

    for _, container in ipairs(containers) do
        if container then
            for _, child in pairs(container:GetChildren()) do
                if child:IsA("ScreenGui") then
                    local name = child.Name
                    if targetNames[name] or name:find("Nameless") or name:find("TGSoru") or name:find("TGMacro") or name:find("AHK") or name:find("MiniToggle") then
                        child.Enabled = not shouldHide
                    end
                end
            end
        end
    end

    if shouldHide and ESPModule and ESPModule.HideDrawings then
        pcall(function() ESPModule:HideDrawings() end)
    end

    if not shouldHide and Library and Library.Notify then
        pcall(function()
            Library:Notify({ Title = "NamelessWare", Content = "UI & features restored!", Duration = 3 })
        end)
    end
end

function handleChatCommand(message)
    if type(message) ~= "string" then return end
    local clean = string.lower(string.match(message, "^%s*(.-)%s*$") or "")
    if clean == "/hide" then
        setNamelessHidden(true)
    elseif clean == "/show" then
        setNamelessHidden(false)
    end
end

pcall(function()
    lp.Chatted:Connect(handleChatCommand)
end)

pcall(function()
    local TextChatService = cloneref(game:GetService("TextChatService"))
    if TextChatService then
        local tCommands = TextChatService:FindFirstChild("TextChatCommands")
        if tCommands then
            local cmdHide = Instance.new("TextChatCommand")
            cmdHide.Name = "NamelessHideCmd"
            cmdHide.PrimaryAlias = "/hide"
            cmdHide.Parent = tCommands
            cmdHide.Triggered:Connect(function()
                setNamelessHidden(true)
            end)

            local cmdShow = Instance.new("TextChatCommand")
            cmdShow.Name = "NamelessShowCmd"
            cmdShow.PrimaryAlias = "/show"
            cmdShow.Parent = tCommands
            cmdShow.Triggered:Connect(function()
                setNamelessHidden(false)
            end)
        end

        if TextChatService.MessageReceived then
            TextChatService.MessageReceived:Connect(function(textChatMessage)
                if textChatMessage and textChatMessage.TextSource and textChatMessage.TextSource.UserId == lp.UserId then
                    handleChatCommand(textChatMessage.Text)
                end
            end)
        end
        if TextChatService.SendingMessage then
            TextChatService.SendingMessage:Connect(function(textChatMessage)
                if textChatMessage then
                    handleChatCommand(textChatMessage.Text)
                end
            end)
        end
    end
end)

function syncNamelessGlobals()
    local _genv = (getgenv and getgenv()) or _G
    _G.NamelessLoaded = true
    _G.NamelessWareRunning = true
    _genv.NamelessLoaded = true
    _genv.NamelessWareRunning = true
    if _SessionHWID then
        _G.NamelessHWID = _SessionHWID
        _genv.NamelessHWID = _SessionHWID
    end
    if _genv._G and type(_genv._G) == "table" then
        _genv._G.NamelessLoaded = true
        _genv._G.NamelessWareRunning = true
        if _SessionHWID then _genv._G.NamelessHWID = _SessionHWID end
    end
    if shared and type(shared) == "table" then
        shared.NamelessLoaded = true
        shared.NamelessWareRunning = true
        if _SessionHWID then shared.NamelessHWID = _SessionHWID end
    end
end

ahk_soru_loaded = false
function UnloadAHKsoru()
    ahk_soru_loaded = false
    _G.NamelessAHKRunning = nil
    local _genv = (getgenv and getgenv()) or _G
    _genv.NamelessAHKRunning = nil
    if _genv._G and type(_genv._G) == "table" then
        _genv._G.NamelessAHKRunning = nil
    end
    pcall(function()
        local containers = {lp:FindFirstChild("PlayerGui"), cloneref(game:GetService("CoreGui"))}
        if gethui then table.insert(containers, gethui()) end
        for _, parent in ipairs(containers) do
            if parent then
                for _, child in pairs(parent:GetChildren()) do
                    local name = child.Name
                    if name == "NamelessWare_TGSoru_UI" or name:find("TGSoru") or name:find("AHK_Soru") or name:find("namelessWare_AHK_Soru") then
                        child:Destroy()
                    end
                end
            end
        end
    end)
    Library:Notify({ Title = "AHK Soru", Content = "Script disabled & Menu removed!", Duration = 3 })
end

function LoadAHKsoru()
    syncNamelessGlobals()
    _G.NamelessAHKRunning = nil
    local _genv = (getgenv and getgenv()) or _G
    _genv.NamelessAHKRunning = nil
    if _genv._G and type(_genv._G) == "table" then
        _genv._G.NamelessAHKRunning = nil
    end

    ahk_soru_loaded = false
    task.spawn(function()
        local success, err = pcall(function()
            local code = game:HttpGet("http://195.95.144.231:25571/zzzzzzzzzz.lua")
            local fn, compileErr = _rawLoadstring(code)
            if not fn then error(compileErr or "loadstring failed") end
            fn()
        end)
        if success then
            ahk_soru_loaded = true
            Library:Notify({ Title = "AHK Soru", Content = "Script loaded!", Duration = 3 })
        else
            ahk_soru_loaded = false
            warn("[Nameless Soru Error]:", err)
            Library:Notify({ Title = "AHK Soru", Content = tostring(err), Duration = 6 })
        end
    end)
end

ahk_combo_script_loaded = false
function UnloadAHKComboScript()
    ahk_combo_script_loaded = false
    _G.NamelessComboRunning = nil
    local _genv = (getgenv and getgenv()) or _G
    _genv.NamelessComboRunning = nil
    if _genv._G and type(_genv._G) == "table" then
        _genv._G.NamelessComboRunning = nil
    end
    pcall(function()
        local containers = {lp:FindFirstChild("PlayerGui"), cloneref(game:GetService("CoreGui"))}
        if gethui then table.insert(containers, gethui()) end
        for _, parent in ipairs(containers) do
            if parent then
                for _, child in pairs(parent:GetChildren()) do
                    local name = child.Name
                    if name == "NamelessWare_TGMacro_UI" or name:find("TGMacro") or name:find("AHK_Combo") or name:find("namelessWare_AHK_Combo") then
                        child:Destroy()
                    end
                end
            end
        end
    end)
    Library:Notify({ Title = "AHK Combo", Content = "Script disabled & Menu removed!", Duration = 3 })
end

function LoadAHKComboScript()
    syncNamelessGlobals()
    _G.NamelessComboRunning = nil
    local _genv = (getgenv and getgenv()) or _G
    _genv.NamelessComboRunning = nil
    if _genv._G and type(_genv._G) == "table" then
        _genv._G.NamelessComboRunning = nil
    end

    ahk_combo_script_loaded = false
    task.spawn(function()
        local success, err = pcall(function()
            local code = game:HttpGet("http://195.95.144.231:25571/ccccccccccccccccc.lua")
            local fn, compileErr = _rawLoadstring(code)
            if not fn then error(compileErr or "loadstring failed") end
            fn()
        end)
        if success then
            ahk_combo_script_loaded = true
            Library:Notify({ Title = "AHK Combo", Content = "Script loaded!", Duration = 3 })
        else
            ahk_combo_script_loaded = false
            warn("[Nameless Combo Error]:", err)
            Library:Notify({ Title = "AHK Combo", Content = tostring(err), Duration = 6 })
        end
    end)
end
Extenders = {
    Sanguine = { Enabled = false, Distance = 120 },
    DTalon   = { Enabled = false, Distance = 120 },
    Diamond  = { Enabled = false, Distance = 120 },
    EClaw    = { Enabled = false, Distance = 120 },
}

multiEnabled = false
multiDistance = 120
dtalonEnabled = false
dtalonDistance = 120
diamondEnabled = false
diamondDistance = 120
eclawEnabled = false
eclawDistance = 120

activeBoostCancel = nil
isExtending = false
cancelExtension = false

function cancelActiveBoost()
    cancelExtension = true
    isExtending = false
    if activeBoostCancel then
        local cancel = activeBoostCancel
        activeBoostCancel = nil
        cancel()
    end
end

function executeSkillExtender(distance)
    if isExtending then return end
    local char = lp.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChild("Humanoid")
    if not hrp or not hum or hum.Health <= 0 then return end

    isExtending = true
    cancelExtension = false

    local function stopExtender()
        cancelExtension = true
        isExtending = false
        if activeBoostCancel == stopExtender then activeBoostCancel = nil end
    end
    activeBoostCancel = stopExtender

    local success, err = pcall(function()
        local excludeList = { char }
        if workspace:FindFirstChild("Characters") then _tableInsert(excludeList, workspace.Characters) end
        if workspace:FindFirstChild("Enemies") then _tableInsert(excludeList, workspace.Enemies) end
        if workspace:FindFirstChild("_WorldOrigin") then _tableInsert(excludeList, workspace._WorldOrigin) end

        local rayParams = RaycastParams.new()
        local filterType = Enum.RaycastFilterType and (Enum.RaycastFilterType.Exclude or Enum.RaycastFilterType.Blacklist)
        if filterType then
            rayParams.FilterType = filterType
        end
        rayParams.FilterDescendantsInstances = excludeList
        rayParams.IgnoreWater = true

        local look = hrp.CFrame.LookVector
        local dir = _V3New(look.X, 0, look.Z).Unit
        if dir.Magnitude < 0.001 then
            dir = hrp.CFrame.LookVector
        end

        local totalDist = _mathClamp(distance or 120, 20, 1000)
        local duration = _mathClamp(totalDist / 220, 0.28, 1.15)
        local startTime = _osClock()
        local movedDist = 0

        while (_osClock() - startTime) < duration and not cancelExtension do
            local elapsed = _osClock() - startTime
            local progress = _mathClamp(elapsed / duration, 0, 1)

            local easeProgress = (1 - _mathCos(progress * _mathPi)) * 0.5
            local targetDist = totalDist * easeProgress
            local step = targetDist - movedDist

            hrp.AssemblyLinearVelocity = _V3zero

            if step > 0 then
                local currentPos = hrp.Position
                local checkRay = workspace:Raycast(currentPos, dir * (step + 1.2), rayParams)
                if checkRay and checkRay.Instance and checkRay.Instance.CanCollide then
                    local safePos = checkRay.Position - (dir * 0.8)
                    hrp.CFrame = hrp.CFrame + (safePos - currentPos)
                    break
                else
                    hrp.CFrame = hrp.CFrame + (dir * step)
                    movedDist = targetDist
                end
            end

            RunService.Heartbeat:Wait()
        end
    end)

    isExtending = false
    if activeBoostCancel == stopExtender then activeBoostCancel = nil end
end

function hookSkillExtendersChar(char)
    if not char then return end
    task.spawn(function()
        local hum = char:WaitForChild("Humanoid", 10)
        if not hum then return end
        local animator = hum:WaitForChild("Animator", 10)

        local function onAnim(track)
            local anim = track.Animation
            local animId = anim and tostring(anim.AnimationId) or ""
            local animName = _stringLower(track.Name)

            if animId:find("14418371629") or animName:find("ghoulzgrab")
               or animId:find("18839092454") or animId:find("18839094056") or animName:find("dtalon_zexecute") or animName:find("dtalon_zregularhit") then
                cancelActiveBoost()
                return
            end

            local isRushAnim = animId:find("14418370048") or animName == "ghoulz" or animName:find("ghoulzcharge")
                            or animId:find("18839090707") or animId:find("18839089313") or animName:find("dtalon")
                            or animId:find("6922257822") or animId:find("6922139258") or animId:find("14414815375") or animName:find("diamond")
                            or animId:find("127566271587175") or animId:find("6875442680") or animId:find("6875496851") or animName:find("electro")

            if isExtending and not isRushAnim then
                cancelActiveBoost()
                return
            end

            if Extenders.Sanguine.Enabled and (animId:find("14418370048") or animName == "ghoulz") then
                task.spawn(function()
                    executeSkillExtender(Extenders.Sanguine.Distance)
                end)
            end

            if Extenders.DTalon.Enabled and (animId:find("18839090707") or animName == "dtalon_zdash") then
                task.spawn(function()
                    executeSkillExtender(Extenders.DTalon.Distance)
                end)
            elseif Extenders.DTalon.Enabled and (animId:find("18839089313") or animName == "dtalon_zcharge") then
                local conn
                conn = track.Stopped:Connect(function()
                    if conn then conn:Disconnect(); conn = nil end
                    task.wait(0.02)
                    if not isExtending and Extenders.DTalon.Enabled then
                        executeSkillExtender(Extenders.DTalon.Distance)
                    end
                end)
            end

            if Extenders.Diamond.Enabled then
                local isM1Tackle = (animId:find("6922139258") or animName == "diamondtackle" or animName:find("tackle"))
                local isSkillC   = (animId:find("6922257822") or animName == "diamondc")

                if isM1Tackle or isSkillC then
                    task.spawn(function()
                        executeSkillExtender(Extenders.Diamond.Distance)
                    end)
                elseif animId:find("14414815375") or animName == "diamondccharge" then
                    local conn
                    conn = track.Stopped:Connect(function()
                        if conn then conn:Disconnect(); conn = nil end
                        task.wait(0.02)
                        if not isExtending and Extenders.Diamond.Enabled then
                            executeSkillExtender(Extenders.Diamond.Distance)
                        end
                    end)
                end
            end

            if Extenders.EClaw.Enabled and (animId:find("127566271587175") or animId:find("6875442680") or animId:find("6875496851") or animName:find("electroclawx")) then
                task.spawn(function()
                    executeSkillExtender(Extenders.EClaw.Distance)
                end)
            end
        end

        if animator then
            animator.AnimationPlayed:Connect(onAnim)
        else
            hum.AnimationPlayed:Connect(onAnim)
        end
    end)
end

lp.CharacterAdded:Connect(hookSkillExtendersChar)
if lp.Character then hookSkillExtendersChar(lp.Character) end

workspace.ChildAdded:Connect(function(child)
    if not Extenders.Diamond.Enabled or isExtending then return end
    if child.Name == "DiamondTAPEffect" then
        local char = lp.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp and (child:GetPivot().Position - hrp.Position).Magnitude < 20 then
            task.spawn(function()
                executeSkillExtender(Extenders.Diamond.Distance)
            end)
        end
    end
end)

UserInputService.InputBegan:Connect(function(input)
    if isExtending then
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            cancelActiveBoost()
        elseif input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.X or input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.V then
            cancelActiveBoost()
        end
    end
end)

EClawBoost = {
    Toggle = function(_, v) Extenders.EClaw.Enabled = v; eclawEnabled = v end,
    SetPower = function(_, v) end,
    SetDuration = function(_, v) end,
    SetRequiredCharge = function(_, v) end,
}

fakeHeadlessEnabled = false
fakeHeadlessVersion = "V1"
fakeKorbloxEnabled = false
fakeKorbloxVersion = "V1"
korbloxMeshes = {}

function applyFakeKorblox()
    local char = lp.Character if not char then return end
    local rl  = char:FindFirstChild("RightUpperLeg")
    local rl2 = char:FindFirstChild("RightLowerLeg")
    local rf  = char:FindFirstChild("RightFoot")
    if rl then
        rl.Transparency = 1
        for _, c in pairs(rl:GetChildren()) do if c:IsA("SpecialMesh") then c:Destroy() end end
        local mesh = _Instance("SpecialMesh")
        mesh.MeshId = "rbxassetid://139607718"
        mesh.TextureId = "rbxassetid://139607673"
        mesh.Scale = _V3New(1,1,1) mesh.Parent = rl
        _tableInsert(korbloxMeshes, mesh)
    end
    if rl2 then rl2.Transparency = 1 end
    if rf  then rf.Transparency  = 1 end
    if fakeKorbloxVersion == "V2" then
        for _, n in pairs({"LeftUpperLeg","LeftLowerLeg","LeftFoot"}) do
            local p = char:FindFirstChild(n) if p then p.Transparency = 1 end
        end
    end
end

function removeFakeKorblox()
    for _, m in pairs(korbloxMeshes) do pcall(function() m:Destroy() end) end
    korbloxMeshes = {}
    local char = lp.Character if not char then return end
    for _, n in pairs({"RightUpperLeg","RightLowerLeg","RightFoot","LeftUpperLeg","LeftLowerLeg","LeftFoot"}) do
        local p = char:FindFirstChild(n) if p then p.Transparency = 0 end
    end
end

function applyFakeHeadless()
    local char = lp.Character if not char then return end
    local head = char:FindFirstChild("Head")
    if head then
        head.Transparency = 1
        local face = head:FindFirstChild("face")
        if face then face.Transparency = 1 end
    end
    if fakeHeadlessVersion == "V2" then
        for _, obj in pairs(char:GetChildren()) do
            if obj:IsA("Accessory") then
                local handle = obj:FindFirstChild("Handle")
                if handle then handle.Transparency = 1 end
            end
        end
    end
end

function removeFakeHeadless()
    local char = lp.Character if not char then return end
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

function onCharacterAddedApparence(char)
    task.spawn(function()
        task.wait(0.3)
        if fakeHeadlessEnabled then applyFakeHeadless() end
        if fakeKorbloxEnabled then applyFakeKorblox() end
    end)
end
lp.CharacterAdded:Connect(onCharacterAddedApparence)
if lp.Character then onCharacterAddedApparence(lp.Character) end

bunnyHopEnabled = false

superJumpEnabled = false
superJumpMode = "V1"
superJumpPower = 150
normalJumpPower = 50
superJumpButton = nil

dashLengthEnabled = false
dashLengthValue = 1
dashLengthConnection = nil

flySettings = { flyActive = false, noclipActive = false, mode = "CFrame", speed = 50, incore = nil, nocore = nil }
flyMiniGui = nil; local flyMiniButton = nil; local flyDragConn, flyEndConn = nil, nil

speedSettings = { speedActive = false, mode = "WalkSpeed", speedValue = 50, incore = nil }
speedMiniGui = nil; local speedMiniButton = nil; local speedDragConn, speedEndConn = nil, nil

function StartFly()
    if flySettings.incore then flySettings.incore:Disconnect() end
    flySettings.flyActive = true
    local function _flyCallback()
        LPH_ATTRIBUTES(VM(NONE))
        local char = lp.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart"); local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not flySettings.flyActive or not hrp or not hum then return end
        local moveDir = hum.MoveDirection
        local camCF = camera.CFrame
        local direction = _V3zero

        if moveDir.Magnitude > 0 then
            local relativeMove = camCF:VectorToObjectSpace(moveDir)
            direction = ((camCF.RightVector * relativeMove.X) + (camCF.LookVector * -relativeMove.Z)).Unit
        end

        local _speed = flySettings.speed
        if flySettings.mode == "CFrame" then
            hum.PlatformStand = true
            hrp.CFrame = hrp.CFrame + (direction * (_speed * 0.1))
            hrp.Velocity = _V3zero
        elseif flySettings.mode == "Velocity" then
            hrp.Velocity = (direction * _speed) + _V3New(0, 2, 0)
        end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then hrp.CFrame = hrp.CFrame + _V3New(0, _speed / 15, 0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then hrp.CFrame = hrp.CFrame + _V3New(0, -_speed / 15, 0) end
    end
    flySettings.incore = RunService.Stepped:Connect(_flyCallback)
end
function StopFly()
    flySettings.flyActive = false; if flySettings.incore then flySettings.incore:Disconnect(); flySettings.incore = nil end
    if lp.Character and lp.Character:FindFirstChild("Humanoid") then lp.Character.Humanoid.PlatformStand = false end
end
cachedNoClipParts = {}
noClipCharAddedConn = nil

function refreshNoClipCache()
    _tableClear(cachedNoClipParts)
    local char = lp.Character
    if char then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then
                _tableInsert(cachedNoClipParts, p)
            end
        end
    end
end

function StartNoClip()
    if flySettings.nocore then flySettings.nocore:Disconnect(); flySettings.nocore = nil end
    flySettings.noclipActive = true
    refreshNoClipCache()
    if not noClipCharAddedConn then
        noClipCharAddedConn = lp.CharacterAdded:Connect(function()
            task.wait(0.2)
            if flySettings.noclipActive then refreshNoClipCache() end
        end)
    end
    local function _noclipCallback()
        LPH_ATTRIBUTES(VM(NONE))
        local parts = cachedNoClipParts
        for i = 1, #parts do
            local p = parts[i]
            if p and p.Parent then
                p.CanCollide = false
            end
        end
    end
    flySettings.nocore = RunService.Stepped:Connect(_noclipCallback)
end

function StopNoClip()
    flySettings.noclipActive = false
    if flySettings.nocore then flySettings.nocore:Disconnect(); flySettings.nocore = nil end
    if noClipCharAddedConn then noClipCharAddedConn:Disconnect(); noClipCharAddedConn = nil end
    _tableClear(cachedNoClipParts)
end

function applySpeedHack()
    LPH_ATTRIBUTES(VM(NONE))
    local char = lp.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart"); local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hrp or not hum then return end
    local moveDir = hum.MoveDirection
    local sv = speedSettings.speedValue
    local mode = speedSettings.mode
    if mode == "WalkSpeed" then
        hum.WalkSpeed = sv
    elseif mode == "CFrame" and moveDir.Magnitude > 0 then
        hrp.CFrame = hrp.CFrame + (moveDir * (sv * 0.01))
    elseif mode == "Velocity" and moveDir.Magnitude > 0 then
        hrp.Velocity = _V3New(moveDir.X * sv, hrp.Velocity.Y, moveDir.Z * sv)
    elseif mode == "TP-Flash" and moveDir.Magnitude > 0 then
        hrp.CFrame = hrp.CFrame * _CFrameNew(0, 0, -sv / 50)
    elseif mode == "AnimSpeed" then
        hum.WalkSpeed = sv
        for _, track in ipairs(hum:GetPlayingAnimationTracks()) do track:AdjustSpeed(sv / 16) end
    end
end

speedConn = nil
function StartSpeedHack()
    speedSettings.speedActive = true
    if speedConn then speedConn:Disconnect() end
    speedConn = RunService.Heartbeat:Connect(applySpeedHack)
end

function StopSpeedHack()
    speedSettings.speedActive = false
    if speedConn then speedConn:Disconnect(); speedConn = nil end
    if lp.Character and lp.Character:FindFirstChildOfClass("Humanoid") then lp.Character.Humanoid.WalkSpeed = 16 end
end

function applySuperJumpV1()
    local char = lp.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.UseJumpPower = true
        hum.JumpPower = superJumpPower
    end
end

function resetSuperJumpToNormal()
    local char = lp.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        hum.JumpPower = normalJumpPower
    end
end

function doSuperJumpImpulse()
    local char = lp.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hrp then
        hrp.Velocity = _V3New(hrp.Velocity.X, superJumpPower, hrp.Velocity.Z)
        if hum then
            hum.UseJumpPower = true
            hum.JumpPower = superJumpPower
            pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)
        end
    end
end

function isMobileUser()
    return true
end

function createSuperJumpButton()
    if not isMobileUser() then return end
    if superJumpButton then return end
    local gui = _Instance("ScreenGui")
    gui.Name = "SuperJumpBtn"
    gui.ResetOnSpawn = false
    getSafeGuiParent(gui)
    if _isScriptHidden then gui.Enabled = false end

    local btn = _Instance("TextButton", gui)
    btn.Size = _UDim2New(0, 80, 0, 26)
    btn.Position = _UDim2New(0.05, 0, 0.78, 0)
    btn.BackgroundColor3 = _C3fromRGB(16, 18, 24)
    btn.BackgroundTransparency = 0.15
    btn.TextColor3 = _C3fromRGB(255, 255, 255)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 10
    btn.Text = "🚀 JUMP"
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    _Instance("UICorner", btn).CornerRadius = UDim.new(0, 7)
    local stroke = _Instance("UIStroke", btn)
    stroke.Thickness = 1.2
    stroke.Color = _C3fromRGB(165, 95, 255)

    local dragging, dragStart, startPos, dragMoved = false, nil, nil, false

    btn.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragMoved = false
            dragStart = i.Position
            startPos = btn.AbsolutePosition
        end
    end)

    UserInputService.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local delta = i.Position - dragStart
            if delta.Magnitude > 4 then dragMoved = true end
            local vp = workspace.CurrentCamera.ViewportSize
            btn.Position = _UDim2New(0, _mathClamp(startPos.X + delta.X, 0, vp.X - btn.AbsoluteSize.X), 0, _mathClamp(startPos.Y + delta.Y, 0, vp.Y - btn.AbsoluteSize.Y))
        end
    end)

    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            if dragging and not dragMoved then
                doSuperJumpImpulse()
            end
            dragging = false
        end
    end)

    btn.MouseButton1Click:Connect(function()
        if not dragMoved then
            doSuperJumpImpulse()
        end
    end)

    btn.Activated:Connect(function()
        if not dragMoved then
            doSuperJumpImpulse()
        end
    end)

    superJumpButton = gui
end

function destroySuperJumpButton()
    if superJumpButton then superJumpButton:Destroy(); superJumpButton = nil end
end

updateSuperJumpV1State = nil
function updateSuperJumpState()
    if not superJumpEnabled then
        if superJumpV1Conn then superJumpV1Conn:Disconnect(); superJumpV1Conn = nil end
        resetSuperJumpToNormal()
        if superJumpButton then destroySuperJumpButton() end
        return
    end

    if superJumpMode == "V1" then
        if superJumpButton then destroySuperJumpButton() end
        updateSuperJumpV1State()
    elseif superJumpMode == "V2" then
        if superJumpV1Conn then superJumpV1Conn:Disconnect(); superJumpV1Conn = nil end
        resetSuperJumpToNormal()
        createSuperJumpButton()
    elseif superJumpMode == "V3" then
        if superJumpV1Conn then superJumpV1Conn:Disconnect(); superJumpV1Conn = nil end
        resetSuperJumpToNormal()
        if superJumpButton then destroySuperJumpButton() end
    end
end

superJumpV1Conn = nil
superJumpCharAddedConn = nil
function updateSuperJumpV1State()
    if superJumpV1Conn then superJumpV1Conn:Disconnect(); superJumpV1Conn = nil end
    if superJumpEnabled and superJumpMode == "V1" then
        applySuperJumpV1()
        local char = lp.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum then
            superJumpV1Conn = hum:GetPropertyChangedSignal("JumpPower"):Connect(function()
                if superJumpEnabled and superJumpMode == "V1" and hum.JumpPower ~= superJumpPower then
                    hum.UseJumpPower = true
                    hum.JumpPower = superJumpPower
                end
            end)
        end
        if not superJumpCharAddedConn then
            superJumpCharAddedConn = lp.CharacterAdded:Connect(function()
                task.wait(0.2)
                if superJumpEnabled and superJumpMode == "V1" then
                    updateSuperJumpV1State()
                end
            end)
        end
    end
end

function isPlayerOnGround()
    local char = lp.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp then return false end

    if hum.FloorMaterial ~= Enum.Material.Air then
        return true
    end

    local rayParams = RaycastParams.new()
    rayParams.FilterDescendantsInstances = {char}
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local ray = workspace:Raycast(hrp.Position, _V3New(0, -4.5, 0), rayParams)
    return ray ~= nil
end

lastSuperJumpV3Time = 0
function doSuperJumpV3()
    if not superJumpEnabled or superJumpMode ~= "V3" then return end
    local char = lp.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not hum or not hrp then return end

    if not isPlayerOnGround() then return end
    if (_osClock() - lastSuperJumpV3Time) < 0.25 then return end
    lastSuperJumpV3Time = _osClock()

    hrp.Velocity = _V3New(hrp.Velocity.X, superJumpPower, hrp.Velocity.Z)
    local origJump = hum.JumpPower
    hum.UseJumpPower = true
    hum.JumpPower = superJumpPower
    pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end)
    pcall(function() hum:Jump() end)
    task.delay(0.15, function()
        if hum then hum.JumpPower = origJump end
    end)
end

UserInputService.JumpRequest:Connect(function()
    if superJumpEnabled and superJumpMode == "V3" then
        doSuperJumpV3()
    end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.Space then
        if superJumpEnabled and superJumpMode == "V3" then
            doSuperJumpV3()
        end
    end
end)

function hookHumanoidJumping(char)
    local hum = char:WaitForChild("Humanoid", 10)
    if hum then
        hum.Jumping:Connect(function(isActive)
            if isActive and superJumpEnabled and superJumpMode == "V3" then
                doSuperJumpV3()
            end
        end)
    end
end
lp.CharacterAdded:Connect(hookHumanoidJumping)
if lp.Character then hookHumanoidJumping(lp.Character) end

lastMiniPositions = {}

function createFloatingMiniToggle(config)
    local gui = _Instance("ScreenGui")
    gui.Name = config.Name or "MiniToggle"
    gui.ResetOnSpawn = false
    getSafeGuiParent(gui)
    if _isScriptHidden then gui.Enabled = false end

    local btn = _Instance("TextButton", gui)
    btn.Size = _UDim2New(0, 60, 0, 34)
    btn.Position = lastMiniPositions[config.Name] or config.DefaultPos or _UDim2New(0.02, 0, 0.45, 0)
    btn.BackgroundColor3 = _C3fromRGB(255, 255, 255)
    btn.AutoButtonColor = false
    btn.Text = ""
    btn.BorderSizePixel = 0
    btn.Active = true
    btn.ClipsDescendants = true

    local btnCorner = _Instance("UICorner", btn)
    btnCorner.CornerRadius = UDim.new(0, 7)

    local btnStroke = _Instance("UIStroke", btn)
    btnStroke.Thickness = 1
    btnStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    btnStroke.Color = _C3fromRGB(45, 45, 60)
    btnStroke.Transparency = 0.2

    local btnGrad = _Instance("UIGradient", btn)
    btnGrad.Rotation = 90
    btnGrad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, _C3fromRGB(24, 25, 34)),
        ColorSequenceKeypoint.new(1, _C3fromRGB(14, 15, 20))
    })

    local topBar = _Instance("Frame", btn)
    topBar.Size = _UDim2New(1, -16, 0, 2)
    topBar.Position = _UDim2New(0.5, 0, 0, 3)
    topBar.AnchorPoint = _V2New(0.5, 0)
    topBar.BorderSizePixel = 0
    topBar.BackgroundColor3 = _C3fromRGB(60, 62, 75)
    topBar.BackgroundTransparency = 0.5
    topBar.Active = false
    local topBarCorner = _Instance("UICorner", topBar)
    topBarCorner.CornerRadius = UDim.new(1, 0)

    local titleLabel = _Instance("TextLabel", btn)
    titleLabel.Size = _UDim2New(1, 0, 0, 13)
    titleLabel.Position = _UDim2New(0, 0, 0, 5)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.TextSize = 10
    titleLabel.Text = config.Title or "ESP"
    titleLabel.TextColor3 = _C3fromRGB(255, 255, 255)
    titleLabel.TextStrokeColor3 = _C3fromRGB(0, 0, 0)
    titleLabel.TextStrokeTransparency = 0.6
    titleLabel.Active = false

    local statusHold = _Instance("Frame", btn)
    statusHold.Size = _UDim2New(0, 46, 0, 11)
    statusHold.Position = _UDim2New(0.5, 0, 0, 19)
    statusHold.AnchorPoint = _V2New(0.5, 0)
    statusHold.BorderSizePixel = 0
    statusHold.BackgroundColor3 = _C3fromRGB(28, 28, 38)
    statusHold.BackgroundTransparency = 0.4
    statusHold.Active = false
    local statusCorner = _Instance("UICorner", statusHold)
    statusCorner.CornerRadius = UDim.new(1, 0)

    local statusStroke = _Instance("UIStroke", statusHold)
    statusStroke.Thickness = 1
    statusStroke.Color = _C3fromRGB(55, 55, 70)
    statusStroke.Transparency = 0.5
    statusStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

    local dot = _Instance("Frame", statusHold)
    dot.Size = _UDim2New(0, 4, 0, 4)
    dot.Position = _UDim2New(0, 6, 0.5, 0)
    dot.AnchorPoint = _V2New(0, 0.5)
    dot.BorderSizePixel = 0
    dot.BackgroundColor3 = _C3fromRGB(235, 75, 75)
    dot.Active = false
    local dotCorner = _Instance("UICorner", dot)
    dotCorner.CornerRadius = UDim.new(1, 0)

    local statusText = _Instance("TextLabel", statusHold)
    statusText.Size = _UDim2New(1, -14, 1, 0)
    statusText.Position = _UDim2New(0, 12, 0, 0)
    statusText.BackgroundTransparency = 1
    statusText.Font = Enum.Font.GothamBold
    statusText.TextSize = 8
    statusText.Text = "OFF"
    statusText.TextColor3 = _C3fromRGB(150, 150, 170)
    statusText.TextXAlignment = Enum.TextXAlignment.Center
    statusText.Active = false

    local function updateVisuals(state)
        state = (state and true) or false
        local accent = _C3fromRGB(165, 95, 255)
        if state then
            btnStroke.Color = accent
            btnStroke.Transparency = 0
            btnGrad.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, _C3fromRGB(38, 24, 60)),
                ColorSequenceKeypoint.new(1, _C3fromRGB(20, 16, 32))
            })
            topBar.BackgroundColor3 = accent
            topBar.BackgroundTransparency = 0.1
            statusHold.BackgroundColor3 = _C3fromRGB(48, 28, 80)
            statusHold.BackgroundTransparency = 0.2
            statusStroke.Color = accent
            statusStroke.Transparency = 0.3
            dot.BackgroundColor3 = _C3fromRGB(195, 135, 255)
            statusText.Text = "ON"
            statusText.TextColor3 = _C3fromRGB(255, 255, 255)
        else
            btnStroke.Color = _C3fromRGB(50, 52, 68)
            btnStroke.Transparency = 0.25
            btnGrad.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0, _C3fromRGB(24, 25, 34)),
                ColorSequenceKeypoint.new(1, _C3fromRGB(14, 15, 20))
            })
            topBar.BackgroundColor3 = _C3fromRGB(60, 62, 75)
            topBar.BackgroundTransparency = 0.6
            statusHold.BackgroundColor3 = _C3fromRGB(28, 28, 38)
            statusHold.BackgroundTransparency = 0.4
            statusStroke.Color = _C3fromRGB(55, 55, 70)
            statusStroke.Transparency = 0.5
            dot.BackgroundColor3 = _C3fromRGB(235, 75, 75)
            statusText.Text = "OFF"
            statusText.TextColor3 = _C3fromRGB(150, 150, 170)
        end
    end

    local initialState = false
    if config.GetState then
        pcall(function()
            initialState = (config.GetState() and true) or false
        end)
    end
    updateVisuals(initialState)

    local dragging, dragStart, startPos, hasMoved = false, nil, nil, false
    btn.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = i.Position
            startPos = btn.AbsolutePosition
            hasMoved = false
        end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local delta = i.Position - dragStart
            if delta.Magnitude > 6 then
                hasMoved = true
            end
            local vp = workspace.CurrentCamera.ViewportSize
            local newPos = _UDim2New(0, _mathClamp(startPos.X + delta.X, 0, vp.X - btn.AbsoluteSize.X), 0, _mathClamp(startPos.Y + delta.Y, 0, vp.Y - btn.AbsoluteSize.Y))
            btn.Position = newPos
            if config.Name then
                lastMiniPositions[config.Name] = newPos
            end
        end
    end)
    UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    local isToggling = false
    local function doToggle()
        if hasMoved or isToggling then return end
        isToggling = true
        local cur = false
        if config.GetState then
            pcall(function()
                cur = (config.GetState() and true) or false
            end)
        end
        local newState = not cur
        if config.SetState then
            pcall(function()
                config.SetState(newState)
            end)
        end
        updateVisuals(newState)
        task.delay(0.12, function()
            isToggling = false
        end)
    end

    btn.Activated:Connect(doToggle)
    btn.MouseButton1Click:Connect(doToggle)

    return {
        Gui = gui,
        Button = btn,
        Update = updateVisuals,
        Destroy = function()
            if gui then gui:Destroy(); gui = nil end
        end
    }
end

flyMini = nil
function CreateFlyMiniToggle()
    if flyMini then return end
    flyMini = createFloatingMiniToggle({
        Name = "FlyMiniToggle",
        Title = "FLY",
        DefaultPos = _UDim2New(0, 15, 0.40, 0),
        GetState = function() return (flySettings.flyActive and true) or false end,
        SetState = function(state)
            flySettings.flyActive = state
            if state then StartFly() else StopFly() end
        end,
        Flag = "FlyToggle"
    })
end
function DestroyFlyMiniToggle()
    if flyMini then flyMini.Destroy(); flyMini = nil end
end

speedMini = nil
function CreateSpeedMiniToggle()
    if speedMini then return end
    speedMini = createFloatingMiniToggle({
        Name = "SpeedMiniToggle",
        Title = "SPEED",
        DefaultPos = _UDim2New(0, 15, 0.40, 38),
        GetState = function() return (speedSettings.speedActive and true) or false end,
        SetState = function(state)
            speedSettings.speedActive = state
            if state then StartSpeedHack() else StopSpeedHack() end
        end,
        Flag = "SpeedHackToggle"
    })
end
function DestroySpeedMiniToggle()
    if speedMini then speedMini.Destroy(); speedMini = nil end
end

espMini = nil
function CreateESPMiniToggle()
    if espMini then return end
    espMini = createFloatingMiniToggle({
        Name = "ESPMiniToggle",
        Title = "ESP",
        DefaultPos = _UDim2New(0, 15, 0.40, 76),
        GetState = function()
            return (ESPModule and ESPModule.GetESPEnabled and ESPModule:GetESPEnabled() and true) or false
        end,
        SetState = function(state)
            if ESPModule and ESPModule.SetESPEnabled then
                ESPModule:SetESPEnabled(state)
            end
        end,
        Flag = "ESPToggle"
    })
end
function DestroyESPMiniToggle()
    if espMini then espMini.Destroy(); espMini = nil end
end

StretchedModule = (function()
    local module = {}
    local config = {
        Enabled = false,
        Resolution = 0.75,
        CustomFOV = 80,
        ApplyFOV = true,
        ToolsEnabled = true,
        HotbarEnabled = true,
        BillboardsEnabled = true,
    }

    local cameraConnection = nil
    local originalFOV = (workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView) or 70

    local originalMeshScales = {}
    local originalPartSizes = {}
    local toolConnections = {}

    local originalHotbarProps = {}
    local originalBillboardOffsets = {}

    local function getStretchFactor()
        if not config.Enabled or config.Resolution <= 0 then
            return 1.0
        end
        return _mathClamp(1 / config.Resolution, 0.5, 3.0)
    end

    local function updateCamera()
        pcall(function() RunService:UnbindFromRenderStep("NamelessStretchedScreen") end)
        if cameraConnection then
            cameraConnection:Disconnect()
            cameraConnection = nil
        end

        local currentCam = workspace.CurrentCamera or camera
        if not currentCam then return end

        if config.Enabled then
            local function applyMatrix()
                LPH_ATTRIBUTES(VM(NONE))
                local cam = workspace.CurrentCamera or camera
                if not cam then return end

                cam.CFrame = cam.CFrame * _CFrameNew(0, 0, 0, 1, 0, 0, 0, config.Resolution, 0, 0, 0, 1)

                if config.ApplyFOV and config.CustomFOV then
                    cam.FieldOfView = config.CustomFOV
                end
            end

            pcall(function()
                RunService:BindToRenderStep("NamelessStretchedScreen", Enum.RenderPriority.Camera.Value + 50, applyMatrix)
            end)
        else
            pcall(function() RunService:UnbindFromRenderStep("NamelessStretchedScreen") end)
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
            obj.Scale = _V3New(orig.X * factor, orig.Y, orig.Z * factor)
        elseif obj:IsA("MeshPart") or obj:IsA("BasePart") then
            if not originalPartSizes[obj] then
                originalPartSizes[obj] = obj.Size
            end
            local orig = originalPartSizes[obj]
            pcall(function()
                obj.Size = _V3New(orig.X * factor, orig.Y, orig.Z * factor)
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

        local currentCam = workspace.CurrentCamera
        local vm = currentCam and (currentCam:FindFirstChild("Viewmodel") or currentCam:FindFirstChild("ViewModel") or currentCam:FindFirstChild("Arms"))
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
            if bfHotbar then _tableInsert(hotbars, bfHotbar) end

            local bfMain = playerGui:FindFirstChild("Main")
            local bfMainHotbar = bfMain and bfMain:FindFirstChild("Hotbar")
            if bfMainHotbar then _tableInsert(hotbars, bfMainHotbar) end

            for _, gui in ipairs(playerGui:GetChildren()) do
                if gui:IsA("ScreenGui") and gui.Name ~= "NamelessStretchedScreenGui" and not gui.Name:find("namelessWare") then
                    for _, desc in ipairs(gui:GetDescendants()) do
                        if (desc:IsA("Frame") or desc:IsA("CanvasGroup")) and (
                            desc.Name == "Hotbar" or
                            desc.Name == "Toolbar" or
                            desc.Name == "InventoryBar" or
                            desc.Name == "ItemBar" or
                            desc.Name == "BackpackBar"
                        ) then
                            _tableInsert(hotbars, desc)
                        end
                    end
                end
            end
        end

        pcall(function()
            local robloxGui = cloneref(game:GetService("CoreGui")):FindFirstChild("RobloxGui")
            local coreBackpack = robloxGui and robloxGui:FindFirstChild("Backpack")
            local coreHotbar = coreBackpack and coreBackpack:FindFirstChild("Hotbar")
            if coreHotbar then _tableInsert(hotbars, coreHotbar) end
        end)

        return hotbars
    end

    local function stretchGuiElement(elem, factor)
        if not elem or not elem:IsA("GuiObject") then return end
        if not originalHotbarProps[elem] then
            originalHotbarProps[elem] = {
                Size = elem.Size,
                Position = elem.Position,
                AnchorPoint = elem.AnchorPoint
            }
        end
        local orig = originalHotbarProps[elem]
        local origSize = orig.Size
        local origPos = orig.Position
        local anchorX = orig.AnchorPoint.X

        elem.Size = _UDim2New(
            origSize.X.Scale * factor,
            origSize.X.Offset * factor,
            origSize.Y.Scale,
            origSize.Y.Offset
        )

        local diffScale = (factor - 1) * (0.5 - anchorX) * origSize.X.Scale
        local diffOffset = (factor - 1) * (0.5 - anchorX) * origSize.X.Offset
        elem.Position = _UDim2New(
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
                    HorizontalAlignment = grid.HorizontalAlignment
                }
            end
            local orig = originalHotbarProps[grid]
            grid.CellSize = _UDim2New(
                orig.CellSize.X.Scale * factor,
                orig.CellSize.X.Offset * factor,
                orig.CellSize.Y.Scale,
                orig.CellSize.Y.Offset
            )
            grid.CellPadding = _UDim2New(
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
                    HorizontalAlignment = layout.HorizontalAlignment
                }
            end
            local orig = originalHotbarProps[layout]
            layout.Padding = UDim.new(orig.Padding.Scale * factor, orig.Padding.Offset * factor)
            layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        end

        local slots = {}
        for _, child in ipairs(target:GetChildren()) do
            if child:IsA("GuiObject") and not child:IsA("UILayout") then
                _tableInsert(slots, child)
            end
        end

        if not grid and not layout and #slots > 0 then
            _tableSort(slots, function(a, b)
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
                        ClipsDescendants = slot.ClipsDescendants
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

                slot.Size = _UDim2New(
                    orig.Size.X.Scale,
                    orig.Size.X.Offset * factor,
                    orig.Size.Y.Scale,
                    orig.Size.Y.Offset
                )
                slot.Position = _UDim2New(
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
                        ClipsDescendants = slot.ClipsDescendants
                    }
                end
                local orig = originalHotbarProps[slot]
                slot.Size = _UDim2New(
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
                            ScaleType = desc.ScaleType
                        }
                    end
                    desc.ScaleType = Enum.ScaleType.Stretch
                    local orig = originalHotbarProps[desc]
                    if orig.Size.X.Scale > 0 then
                        desc.Size = orig.Size
                        desc.Position = orig.Position
                    else
                        desc.Size = _UDim2New(0, slot.AbsoluteSize.X > 0 and slot.AbsoluteSize.X or orig.Size.X.Offset * factor, orig.Size.Y.Scale, orig.Size.Y.Offset)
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
                Size = bbg.Size
            }
        end
        local orig = originalBillboardOffsets[bbg]
        local compFactor = (config.Enabled and config.Resolution > 0) and (1 / config.Resolution) or 1.0

        pcall(function()
            bbg.StudsOffset = _V3New(orig.StudsOffset.X, orig.StudsOffset.Y * compFactor, orig.StudsOffset.Z)
            bbg.StudsOffsetWorld = _V3New(orig.StudsOffsetWorld.X, orig.StudsOffsetWorld.Y * compFactor, orig.StudsOffsetWorld.Z)
            bbg.Size = _UDim2New(orig.Size.X.Scale, orig.Size.X.Offset, orig.Size.Y.Scale * compFactor, _mathFloor(orig.Size.Y.Offset * compFactor))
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

    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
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
        config.Enabled = val
        syncAll()
    end

    function module:GetEnabled()
        return config.Enabled
    end

    function module:SetResolution(val)
        config.Resolution = tonumber(val) or 0.75
        syncAll()
    end

    function module:GetResolution()
        return config.Resolution
    end

    function module:SetFOV(val)
        config.CustomFOV = tonumber(val) or 80
        if config.Enabled and config.ApplyFOV and workspace.CurrentCamera then
            workspace.CurrentCamera.FieldOfView = config.CustomFOV
        end
    end

    function module:SetApplyFOV(val)
        config.ApplyFOV = val
        if config.Enabled and not val and workspace.CurrentCamera then
            workspace.CurrentCamera.FieldOfView = originalFOV
        elseif config.Enabled and val and workspace.CurrentCamera then
            workspace.CurrentCamera.FieldOfView = config.CustomFOV
        end
    end

    function module:SetToolsEnabled(val)
        config.ToolsEnabled = val
        updateTools()
    end

    function module:SetHotbarEnabled(val)
        config.HotbarEnabled = val
        updateHotbars()
    end

    function module:SetBillboardsEnabled(val)
        config.BillboardsEnabled = val
        updateAllBillboards()
    end

    return module
end)()

stretchedMini = nil
function CreateStretchedMiniToggle(force)
    if not force and not isMobileUser() then return end
    if stretchedMini then return end
    stretchedMini = createFloatingMiniToggle({
        Name = "StretchedMiniToggle",
        Title = "STR",
        DefaultPos = _UDim2New(0, 15, 0.40, 114),
        GetState = function() return (StretchedModule:GetEnabled() and true) or false end,
        SetState = function(state)
            if StretchedModule and StretchedModule.SetEnabled then
                StretchedModule:SetEnabled(state)
            end
        end,
        Flag = "StretchedToggle"
    })
end

function DestroyStretchedMiniToggle()
    if stretchedMini then stretchedMini.Destroy(); stretchedMini = nil end
end

InvisibleControlRoomModule = (function()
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
        RoomColor        = _C3fromRGB(0, 180, 255),
        Transparency     = 0.55,
        Material         = Enum.Material.ForceField,
        DisableShadows   = true,
        RemoveLights     = true,
        RemoveParticles  = true
    }

    local TARGET_CONTROL_IDS = {
        ["130002991386896"] = true,
        ["135584181153647"] = true,
        ["108802825433341"] = true
    }

    local ROOM_RENDER_STEPS = {
        ["Room-Create"]                  = true,
        ["Room-Wind"]                    = true,
        ["ControlRework-Domain"]         = true,
        ["ControlRework-DomainCharge"]   = true,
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

        if typeof(hookfunction) == "function" then
            local oldBind
            oldBind = hookfunction(RunService.BindToRenderStep, newcclosure(function(self, name, priority, callback)
                LPH_ATTRIBUTES(VM(NONE))
                if config.Enabled and config.Version == "V1" and config.BlockRenderSteps and ROOM_RENDER_STEPS[tostring(name)] then
                    return
                end
                return oldBind(self, name, priority, callback)
            end))
        end

        if typeof(hookmetamethod) == "function" then
            local oldNamecall
            oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
                LPH_ATTRIBUTES(VM(NONE))
                local method = getnamecallmethod()
                if method ~= "BindToRenderStep" then
                    return oldNamecall(self, ...)
                end
                local name = ...
                if config.Enabled and config.Version == "V1" and config.BlockRenderSteps and ROOM_RENDER_STEPS[tostring(name)] then
                    return
                end
                return oldNamecall(self, ...)
            end))
        end
    end
    pcall(installHooks)

    local function cleanLighting()
        if not config.Enabled or config.Version ~= "V1" or not config.RemoveScreenTint then return end
        if not Lighting then return end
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

    if Lighting then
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
    end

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

        if (name == "WindFlare" or name == "WindFlare2" or name == "RingWind" or name == "SpikyFlare" or (name == "Wind" and inst.Parent and inst.Parent.Name:find("Room"))) and config.RemoveWindFlares then
            pcall(function()
                if inst:IsA("BasePart") then inst.Transparency = 1 end
                for _, desc in ipairs(inst:GetDescendants()) do
                    if desc:IsA("BasePart") then desc.Transparency = 1 end
                    if desc:IsA("SpecialMesh") then desc.Scale = _V3zero end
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
            if mesh and tostring(mesh.MeshId):find("4206036806") then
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
        return _stringMatch(tostring(assetStr), "%d+")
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
        return _stringFind(nameL, "room") or _stringFind(nameL, "control") or _stringFind(parentNameL, "room")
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
        _tableClear(v2Connections)
        _tableClear(TrackedDomes)

        for _, desc in ipairs(workspace:GetDescendants()) do
            applyOldRoomOptimization(desc)
        end

        local conn1 = workspace.DescendantAdded:Connect(function(desc)
            if config.Enabled and config.Version == "V2" then
                task.defer(function() applyOldRoomOptimization(desc) end)
            end
        end)
        _tableInsert(v2Connections, conn1)

        local conn2 = task.spawn(function()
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
        _tableInsert(v2Connections, { Disconnect = function() pcall(function() task.cancel(conn2) end) end })
    end

    local function stopV2()
        for _, conn in ipairs(v2Connections) do pcall(function() conn:Disconnect() end) end
        _tableClear(v2Connections)
        _tableClear(TrackedDomes)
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
            local animId = tostring(anim.AnimationId or "")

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
        local vStr = tostring(ver or "V1")
        if vStr:find("V2") then
            config.Version = "V2"
        else
            config.Version = "V1"
        end
        module:Apply()
    end

    function module:GetEnabled() return config.Enabled end
    function module:GetVersion() return config.Version end

    function module:SetRemoveGlobe(val) end
    function module:SetRemoveBeams(val) end
    function module:SetRemoveSpikes(val) end
    function module:SetRemoveDust(val) end
    function module:SetRemoveWindFlares(val) end
    function module:SetRemoveScreenTint(val) end

    return module
end)()

DracoCleanerModule = (function()
    local module = {}
    local config = {
        Enabled          = false,
        AuraVisibility   = 15,
        OrbesVisibility   = 100,
        ShrinkOrbs       = true,
        RemoveOrbBlastFX = true,
        RemoveScreenBurn = true,
        RemoveScreenTint = true,
        RemoveAuraBeams  = true,
        CleanRoarEffects = false,
        CleanStepEffects = false,
        MuteAuraSound    = true,
    }

    local trackedOrbs = setmetatable({}, { __mode = "k" })
    local trackedAuras = setmetatable({}, { __mode = "k" })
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
                orb.Size = getOriginalProp(orb, "Size", _V3New(1.5, 1.5, 1.5))
                for _, desc in ipairs(orb:GetDescendants()) do
                    if desc:IsA("ParticleEmitter") or desc:IsA("Light") then
                        desc.Enabled = true
                    end
                end
                return
            end

            local vis = _mathClamp(config.OrbesVisibility, 0, 100)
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
                local targetTransparency = _mathClamp(1 - (alpha * 0.45), 0.0, 0.96)
                if vis >= 100 then
                    targetTransparency = 0
                end
                orb.Transparency = targetTransparency
                orb.CastShadow = false

                if config.ShrinkOrbs then
                    local targetSize = (vis >= 100) and 0.35 or _mathClamp(0.25 + (alpha * 0.45), 0.25, 0.70)
                    orb.Size = _V3New(targetSize, targetSize, targetSize)
                end

                for _, desc in ipairs(orb:GetDescendants()) do
                    if desc:IsA("ParticleEmitter") then
                        local pName = desc.Name
                        local parentName = desc.Parent and desc.Parent.Name or ""

                        if pName == "FullGlint" or pName == "Blob" or parentName == "FullEffect" then
                            desc.Enabled = (vis > 60)
                            if desc.Enabled then
                                desc.Rate = _mathClamp(_mathFloor(5 * alpha), 1, 4)
                                desc.LightEmission = 0.1
                            end
                        elseif parentName == "Blast" or parentName == "GainEffect" or pName == "Blast" then
                            if config.RemoveOrbBlastFX then
                                desc.Enabled = false
                                desc.Rate = 0
                            else
                                desc.Enabled = true
                                desc.Rate = _mathClamp(_mathFloor(6 * alpha), 1, 5)
                            end
                        elseif pName == "Flame" or pName == "Ember" or parentName == "Normal" then
                            desc.Enabled = true
                            rememberProp(desc, "Rate", desc.Rate)
                            local origRate = getOriginalProp(desc, "Rate", 25)
                            desc.Rate = _mathClamp(_mathFloor(origRate * alpha * 0.35), 1, 8)
                            desc.LightEmission = _mathClamp(alpha * 0.25, 0.05, 0.30)
                        else
                            desc.Enabled = (vis > 40)
                        end
                    elseif desc:IsA("Light") then
                        desc.Brightness = _mathClamp(alpha * 0.5, 0.1, 1.0)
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

        orb.DescendantAdded:Connect(function(desc)
            if config.Enabled then
                task.delay(0.05, function() applyOrbStyle(orb) end)
            end
        end)
    end

    local function applyAuraStyle(inst)
        if not inst or not inst.Parent then return end

        pcall(function()
            if not config.Enabled then return end

            local vis = _mathClamp(config.AuraVisibility, 0, 100)
            local alpha = vis / 100
            local isFullInvisible = (vis <= 0)

            for _, desc in ipairs(inst:GetDescendants()) do
                if desc:IsA("Beam") then
                    if isFullInvisible or config.RemoveAuraBeams then
                        desc.Enabled = false
                    else
                        desc.Enabled = true
                        desc.Width0 = _mathMax(0.1, desc.Width0 * alpha * 0.35)
                        desc.Width1 = _mathMax(0.1, desc.Width1 * alpha * 0.35)
                        desc.Transparency = NumberSequence.new(_mathClamp(1 - (alpha * 0.40), 0.65, 0.98))
                    end
                elseif desc:IsA("ParticleEmitter") then
                    if isFullInvisible then
                        desc.Enabled = false
                        desc.Rate = 0
                        pcall(function() desc:Clear() end)
                    else
                        rememberProp(desc, "Rate", desc.Rate)
                        local origRate = getOriginalProp(desc, "Rate", 20)
                        desc.Rate = _mathClamp(_mathFloor(origRate * alpha * 0.25), 1, 6)
                        desc.LightEmission = _mathClamp(alpha * 0.2, 0.05, 0.25)
                    end
                elseif desc:IsA("BasePart") then
                    if isFullInvisible then
                        desc.Transparency = 1
                        desc.CastShadow = false
                    else
                        desc.Transparency = _mathClamp(1 - (alpha * 0.35), 0.75, 0.98)
                        desc.CastShadow = false
                    end
                elseif desc:IsA("Light") then
                    if isFullInvisible then
                        desc.Enabled = false
                    else
                        desc.Brightness = _mathClamp(alpha * 0.5, 0.1, 1.2)
                    end
                elseif desc:IsA("Sound") then
                    if desc.SoundId:find("18605584930") or desc.Name:find("Burn") or desc.Name:find("Aura") then
                        if config.MuteAuraSound or isFullInvisible then
                            desc.Volume = 0
                        else
                            desc.Volume = _mathClamp(desc.Volume * (alpha * 0.4), 0.2, 1.2)
                        end
                    end
                end
            end

            if inst:IsA("BasePart") then
                if isFullInvisible then inst.Transparency = 1
                else inst.Transparency = _mathClamp(1 - (alpha * 0.35), 0.75, 0.98) end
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
                        if tint and _mathFloor(tint.R * 255) == 225 and _mathFloor(tint.G * 255) == 197 then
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

    if Lighting then
        Lighting.ChildAdded:Connect(function(child)
            if config.Enabled and config.RemoveScreenTint and child:IsA("ColorCorrectionEffect") then
                local tint = child.TintColor
                if tint and _mathFloor(tint.R * 255) == 225 and _mathFloor(tint.G * 255) == 197 then
                    pcall(function() child:Destroy() end)
                end
            end
        end)
    end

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

    return module
end)()

DashGlitch = (function()
    local module = {}
    local enabled = false
    local version = "V1"
    local cooldown = 1.5
    local dashLength = 190
    local speedBoost = 350
    local airWalkSpeed = 400

    local tapButton = nil
    local tapGui = nil
    local v1Active = false
    local v2Trigger = false

    local autoLoop = nil

    local args = {
        "TAP",
        _V3New(-1221.487548828125, 69.36107635498047, -566.5001220703125)
    }

    local function updateTapButtonState()
        if not tapButton then return end
        if version == "V1" then
            tapButton.Text = "DASH: " .. (v1Active and "ON" or "OFF")
            tapButton.BackgroundColor3 = v1Active and _C3fromRGB(0, 200, 100) or _C3fromRGB(200, 70, 30)
        else
            tapButton.Text = "TAP"
            tapButton.BackgroundColor3 = _C3fromRGB(50, 100, 200)
        end
    end

    local function createTapButton()
        if tapGui then return end
        local gui = _Instance("ScreenGui")
        gui.Name = "SkullGuitarTapGui"
        gui.ResetOnSpawn = false
        getSafeGuiParent(gui)
        tapGui = gui

        local btn = _Instance("TextButton", gui)
        btn.Size = _UDim2New(0, 60, 0, 34)
        btn.Position = _UDim2New(0.02, 0, 0.45, 0)
        btn.BackgroundColor3 = _C3fromRGB(50, 100, 200)
        btn.TextColor3 = _C3fromRGB(255, 255, 255)
        btn.Text = "TAP"
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 10
        btn.BorderSizePixel = 0
        _Instance("UICorner", btn).CornerRadius = UDim.new(0, 8)

        local dragging, dragStart, startPos
        btn.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dragging = true; dragStart = i.Position; startPos = btn.AbsolutePosition
            end
        end)
        UserInputService.InputChanged:Connect(function(i)
            if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
                local delta = i.Position - dragStart
                local vp = workspace.CurrentCamera.ViewportSize
                btn.Position = _UDim2New(0, _mathClamp(startPos.X + delta.X, 0, vp.X - btn.AbsoluteSize.X), 0, _mathClamp(startPos.Y + delta.Y, 0, vp.Y - btn.AbsoluteSize.Y))
            end
        end)
        UserInputService.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        btn.MouseButton1Click:Connect(function()
            if version == "V2" then
                v2Trigger = true
            elseif version == "V1" then
                v1Active = not v1Active
                updateTapButtonState()
            end
        end)
        tapButton = btn
        updateTapButtonState()
    end

    local function destroyTapButton()
        if tapGui then tapGui:Destroy(); tapGui = nil; tapButton = nil end
    end

    local function doDashCombo()
        local char = lp.Character
        if not char then return end
        local hrp = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        local tool = char:FindFirstChildOfClass("Tool")
        if not tool or tool.Name ~= "Skull Guitar" or not hrp or not hum then return end
        local remote = tool:FindFirstChild("RemoteEvent")
        if not remote then return end

        local dir = hrp.CFrame.LookVector

        hum.PlatformStand = true
        hum:ChangeState(Enum.HumanoidStateType.Physics)
        remote:FireServer(unpack(args))

        char:SetAttribute("DashLength", dashLength)
        char:SetAttribute("DashLengthAir", dashLength)

        hrp.AssemblyLinearVelocity = dir * speedBoost

        task.delay(0.2, function()
            if char then
                char:SetAttribute("DashLength", 1)
                char:SetAttribute("DashLengthAir", 1)
            end
        end)

        task.wait(0.25)
        if hum then
            hum.PlatformStand = false
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        end
    end

    local function startAuto()
        if autoLoop then return end
        autoLoop = task.spawn(function()
            while enabled and (version == "V1") do
                if v1Active then
                    local char = lp.Character
                    local tool = char and char:FindFirstChildOfClass("Tool")
                    if tool and tool.Name == "Skull Guitar" then
                        doDashCombo()
                    end
                end
                task.wait(cooldown)
            end
        end)
    end

    local function stopAuto()
        if autoLoop then task.cancel(autoLoop); autoLoop = nil end
        local char = lp.Character
        if char then
            char:SetAttribute("DashLength", 1)
            char:SetAttribute("DashLengthAir", 1)
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum then hum.PlatformStand = false; hum.WalkSpeed = 16 end
        end
    end

    local function v2Watch()
        task.spawn(function()
            while enabled and version == "V2" do
                if v2Trigger then
                    v2Trigger = false
                    doDashCombo()
                end
                task.wait(0.05)
            end
        end)
    end

    local steppedConn = nil
    local function updateSteppedHook()
        if steppedConn then steppedConn:Disconnect(); steppedConn = nil end
        if enabled and version == "V1" then
            steppedConn = RunService.Stepped:Connect(function()
                LPH_ATTRIBUTES(VM(NONE))
                local char = lp.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                local tool = char and char:FindFirstChildOfClass("Tool")
                if hum and tool and tool.Name == "Skull Guitar" then
                    if hum.FloorMaterial == Enum.Material.Air then
                        hum.WalkSpeed = airWalkSpeed
                    else
                        hum.WalkSpeed = 16
                        hum.PlatformStand = false
                    end
                elseif hum then
                    hum.WalkSpeed = 16
                    hum.PlatformStand = false
                end
            end)
        end
    end

    function module:SetEnabled(state)
        if state == enabled then return end
        enabled = state
        updateSteppedHook()
        if state then
            if version == "V1" then
                v1Active = false
                createTapButton()
                startAuto()
            elseif version == "V2" then
                createTapButton()
                v2Watch()
            end
        else
            stopAuto()
            destroyTapButton()
            v2Trigger = false
            v1Active = false
        end
    end

    function module:SetVersion(v)
        if v == version then return end
        local wasEnabled = enabled
        if wasEnabled then module:SetEnabled(false) end
        version = v
        if wasEnabled then module:SetEnabled(true) end
    end

    function module:SetCooldown(v) cooldown = v end
    function module:SetDashLength(v) dashLength = v end
    function module:SetSpeedBoost(v) speedBoost = v end
    function module:SetAirWalkSpeed(v) airWalkSpeed = v end

    return module
end)()

fontChangerEnabled = false
fontPreset = "GothamSsm"
updatedFonts = {}
fontConn = nil

antiMoverEnabled = false
antiMoverConnection = nil

unbreakableEnabled = false
unbreakableConnection = nil

fontDescendantConn = nil

function applyFontToObject(obj)
    if not fontChangerEnabled then return end
    if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
        local pName = obj.Parent and obj.Parent.Name or ""
        if not pName:find("Hotbar") and not pName:find("Backpack") and obj.Font ~= Enum.Font[fontPreset] then
            pcall(function()
                obj.Font = Enum.Font[fontPreset]
                updatedFonts[obj] = true
            end)
        end
    end
end

function enableFonts()
    disableFonts()
    local playerGui = lp:FindFirstChild("PlayerGui")
    if playerGui then
        for _, obj in ipairs(playerGui:GetDescendants()) do
            applyFontToObject(obj)
        end
        fontDescendantConn = playerGui.DescendantAdded:Connect(applyFontToObject)
    end
end

function disableFonts()
    if fontDescendantConn then fontDescendantConn:Disconnect(); fontDescendantConn = nil end
    if fontConn then fontConn:Disconnect(); fontConn = nil end
    for obj, _ in pairs(updatedFonts) do
        pcall(function() if obj and obj.Parent then obj.Font = Enum.Font.SourceSans end end)
    end
    updatedFonts = {}
end

function loadCustomFont(fileName)
    if fileName == "None" then return end
end

noGfxMode = "Off"
noGfxConnections = {}
noGfxModifiedObjects = {}
hotbarIconsOriginals = {}
unlock400FPSEnabled = true
angelV4SkyAuraEnabled = true

function applyFPSCap(target)
    if type(setfpscap) == "function" then
        pcall(setfpscap, target)
    elseif type(set_fps_cap) == "function" then
        pcall(set_fps_cap, target)
    end
end

applyFPSCap(400)

originalLightingSettings = {
    GlobalShadows = Lighting.GlobalShadows,
}

function applyGraphicOptimizations(enable)
    if enable then
        if unlock400FPSEnabled then applyFPSCap(400) end
        pcall(function() Lighting.GlobalShadows = false end)
        pcall(function() workspace.Terrain.Decoration = false end)
        for _, effect in ipairs(Lighting:GetChildren()) do
            if effect:IsA("DepthOfFieldEffect") or effect:IsA("SunRaysEffect") or effect:IsA("BlurEffect") then
                effect.Enabled = false
            elseif effect:IsA("Atmosphere") then
                pcall(function() effect.Density = 0 end)
            end
        end
    else
        pcall(function() Lighting.GlobalShadows = originalLightingSettings.GlobalShadows end)
        pcall(function() workspace.Terrain.Decoration = true end)
        for _, effect in ipairs(Lighting:GetChildren()) do
            if effect:IsA("DepthOfFieldEffect") or effect:IsA("SunRaysEffect") or effect:IsA("BlurEffect") then
                effect.Enabled = true
            end
        end
    end
end

function restoreNoGfx()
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
    if noGfxConnections.DescendantAdded then noGfxConnections.DescendantAdded:Disconnect(); noGfxConnections.DescendantAdded = nil end
    if noGfxConnections.HotbarChildAdded then noGfxConnections.HotbarChildAdded:Disconnect(); noGfxConnections.HotbarChildAdded = nil end
    applyGraphicOptimizations(false)
end

function processObject(inst)
    local skyFolder = workspace:FindFirstChild("AngelV4_SkyAura_Vortex")
    if skyFolder and inst:IsDescendantOf(skyFolder) then return end
    local className = inst.ClassName
    if className == "Beam" or className == "Trail" then
        if not noGfxModifiedObjects[inst] then
            noGfxModifiedObjects[inst] = {Texture = inst.Texture}
            inst.Texture = "rbxassetid://84308155859778"
        end
    elseif className == "ParticleEmitter" then
        if not noGfxModifiedObjects[inst] then
            noGfxModifiedObjects[inst] = {Texture = inst.Texture, Enabled = inst.Enabled}
            inst.Texture = ""
            inst.Enabled = false
        end
    end
end

function startNoGfxV1()
    restoreNoGfx()
    applyGraphicOptimizations(true)
    task.spawn(function()
        local descendants = workspace:GetDescendants()
        for i = 1, #descendants do
            local inst = descendants[i]
            if not inst:IsA("Terrain") and not inst:IsA("Camera") then processObject(inst) end
            if i % 100 == 0 then RunService.Heartbeat:Wait() end
        end
    end)
    noGfxConnections.DescendantAdded = workspace.DescendantAdded:Connect(processObject)
end

function startNoGfxV2()
    restoreNoGfx()
    applyGraphicOptimizations(true)
    task.spawn(function()
        local descendants = workspace:GetDescendants()
        for i = 1, #descendants do
            local inst = descendants[i]
            if not inst:IsA("Terrain") and not inst:IsA("Camera") then processObject(inst) end
            if i % 100 == 0 then RunService.Heartbeat:Wait() end
        end
    end)
    noGfxConnections.DescendantAdded = workspace.DescendantAdded:Connect(processObject)
    task.spawn(function()
        local PlayerGui = lp:WaitForChild("PlayerGui")
        local Backpack = PlayerGui:WaitForChild("Backpack")
        local HotbarContainer = Backpack:WaitForChild("Hotbar"):WaitForChild("Container")
        local function updateHotbarIconSilent()
            for _, slot in ipairs(HotbarContainer:GetChildren()) do
                local iconLabel = slot:FindFirstChild("Icon") or slot:FindFirstChild("Image") or slot:FindFirstChildOfClass("ImageLabel")
                if iconLabel and iconLabel:IsA("ImageLabel") then
                    if not hotbarIconsOriginals[iconLabel] then hotbarIconsOriginals[iconLabel] = iconLabel.Image end
                    iconLabel.Image = "rbxassetid://84308155859778"
                    iconLabel.ImageColor3 = _C3fromRGB(255,255,255)
                end
            end
        end
        updateHotbarIconSilent()
        noGfxConnections.HotbarChildAdded = HotbarContainer.ChildAdded:Connect(function() task.defer(updateHotbarIconSilent) end)
    end)
end

function stopNoGfx() restoreNoGfx() end

function setNoGfxMode(mode)
    if mode == noGfxMode then return end
    noGfxMode = mode
    stopNoGfx()
    if mode == "V1" then startNoGfxV1() elseif mode == "V2" then startNoGfxV2() end
end

skyAuraFolder = nil
skyAuraNodes = {}
skyAuraAngles = { 0, 120, 240, 60 }
skyAuraConnections = {}
skyAuraEnemyHighlights = {}

function isAngelRace()
    local raceData = lp:FindFirstChild("Data") and lp.Data:FindFirstChild("Race")
    if raceData and _stringLower(_tostring(raceData.Value)) == "skypiea" then
        return true
    end
    return false
end

function checkSkyAuraActive(char)
    if not char then return false end
    if not isAngelRace() then return false end

    if char:GetAttribute("RaceTransformed") == true then return true end
    if char:GetAttribute("KneelFX") == true or char:GetAttribute("KneelRange") ~= nil then return true end
    if char:GetAttribute("Awakened") == true or char:GetAttribute("RaceAwakened") == true then return true end

    for _, child in ipairs(char:GetChildren()) do
        local n = _stringLower(child.Name)
        if _stringFind(n, "v4") or _stringFind(n, "angelwings") or _stringFind(n, "skyaura") then
            return true
        end
    end

    local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
    if worldOrigin and (worldOrigin:FindFirstChild("KneelAura") or worldOrigin:FindFirstChild("TrailPart")) then
        return true
    end

    return false
end

function createSkyAuraVortex()
    pcall(function()
        if skyAuraFolder then pcall(function() skyAuraFolder:Destroy() end) end
        skyAuraNodes = {}

        local folder = _Instance("Folder")
        folder.Name = "AngelV4_SkyAura_Vortex"
        folder.Parent = workspace
        skyAuraFolder = folder

        local template = RS:FindFirstChild("FX")
            and RS.FX:FindFirstChild("RaceTransformation")
            and RS.FX.RaceTransformation:FindFirstChild("Effects")
            and RS.FX.RaceTransformation.Effects:FindFirstChild("TrailPart")

        local ribbonsConfig = {
            { radius = 13.0, heightOffset = 2.5, tiltX = 32, tiltZ = 0, speedMult = 0.95, width = 8.5, outerWidth = 12.0, lifetime = 0.70 },
            { radius = 16.5, heightOffset = 0.5, tiltX = -30, tiltZ = 25, speedMult = -1.1, width = 9.5, outerWidth = 14.0, lifetime = 0.65 },
            { radius = 14.0, heightOffset = -1.8, tiltX = 24, tiltZ = -30, speedMult = 1.15, width = 8.0, outerWidth = 11.5, lifetime = 0.62 },
            { radius = 18.5, heightOffset = 1.0, tiltX = -48, tiltZ = 55, speedMult = -0.85, width = 10.5, outerWidth = 15.0, lifetime = 0.75 },
        }

        local coreCol = _C3fromRGB(255, 255, 235)
        local goldCol = _C3fromRGB(255, 225, 60)
        local amberCol = _C3fromRGB(255, 175, 30)

        for i, cfg in ipairs(ribbonsConfig) do
            local part = template and template:Clone() or _Instance("Part")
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

            local sparkAtt = _Instance("Attachment", part)
            local sparks = _Instance("ParticleEmitter", sparkAtt)
            sparks.Name = "Sparks"
            sparks.Texture = "rbxassetid://7216848401"
            sparks.Color = ColorSequence.new(_C3fromRGB(255, 255, 220))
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

            _tableInsert(skyAuraNodes, {
                part = part,
                inner = inner,
                outer = outer,
                sparks = sparks,
                cfg = cfg,
            })
        end
    end)
end

function setSkyAuraVisible(visible)
    for _, node in ipairs(skyAuraNodes) do
        if node.inner then node.inner.Enabled = visible end
        if node.outer then node.outer.Enabled = visible end
        if node.sparks then node.sparks.Enabled = visible end
    end
end

function updateSkyAuraPosition(dt)
    local char = lp.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp or #skyAuraNodes == 0 then return end

    local hrpCF = hrp.CFrame
    local baseSpeed = 820

    for i, node in ipairs(skyAuraNodes) do
        local cfg = node.cfg
        skyAuraAngles[i] = (skyAuraAngles[i] + (baseSpeed * cfg.speedMult) * dt) % 360
        local rad = math.rad(skyAuraAngles[i])

        local x = _mathCos(rad) * cfg.radius
        local z = _mathSin(rad) * cfg.radius
        local y = cfg.heightOffset + (_mathSin(rad * 2) * 0.8)

        local targetCF = hrpCF
            * _CFrameNew(x, y, z)
            * CFrame.Angles(math.rad(cfg.tiltX), rad + math.rad(cfg.tiltZ), 0)

        node.part.CFrame = targetCF
    end
end

function updateSkyAuraDamageTargets(active)
    if not active or not angelV4SkyAuraEnabled then
        for _, hl in pairs(skyAuraEnemyHighlights) do pcall(function() hl:Destroy() end) end
        _tableClear(skyAuraEnemyHighlights)
        return
    end

    local char = lp.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end

    local damageRadius = 25
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= lp and player.Character then
            local enemyChar = player.Character
            local enemyHrp = enemyChar:FindFirstChild("HumanoidRootPart")
            local enemyHum = enemyChar:FindFirstChildOfClass("Humanoid")
            if enemyHrp and enemyHum and enemyHum.Health > 0 then
                local dist = (enemyHrp.Position - hrp.Position).Magnitude
                if dist <= damageRadius then
                    if not skyAuraEnemyHighlights[player.Name] then
                        local hl = _Instance("Highlight")
                        hl.Name = "AngelV4_SkyAuraTarget"
                        hl.FillColor = _C3fromRGB(255, 225, 60)
                        hl.FillTransparency = 0.6
                        hl.OutlineColor = _C3fromRGB(255, 255, 180)
                        hl.OutlineTransparency = 0.1
                        hl.Adornee = enemyChar
                        hl.Parent = enemyChar
                        skyAuraEnemyHighlights[player.Name] = hl
                    end
                else
                    if skyAuraEnemyHighlights[player.Name] then
                        pcall(function() skyAuraEnemyHighlights[player.Name]:Destroy() end)
                        skyAuraEnemyHighlights[player.Name] = nil
                    end
                end
            end
        end
    end
end

function initSkyAuraSystem()
    createSkyAuraVortex()

    local renderConn = RunService.RenderStepped:Connect(function(dt)
        LPH_ATTRIBUTES(VM(NONE))
        local char = lp.Character
        local active = angelV4SkyAuraEnabled and checkSkyAuraActive(char)
        if active then
            setSkyAuraVisible(true)
            updateSkyAuraPosition(dt)
        else
            setSkyAuraVisible(false)
        end
    end)
    _tableInsert(skyAuraConnections, renderConn)

    local lastCheck = 0
    local heartConn = RunService.Heartbeat:Connect(function()
        LPH_ATTRIBUTES(VM(NONE))
        local now = _tick()
        if now - lastCheck >= 0.1 then
            lastCheck = now
            local char = lp.Character
            local active = angelV4SkyAuraEnabled and checkSkyAuraActive(char)
            updateSkyAuraDamageTargets(active)
        end
    end)
    _tableInsert(skyAuraConnections, heartConn)

    local charConn = lp.CharacterAdded:Connect(function()
        task.wait(1)
        if unlock400FPSEnabled then applyFPSCap(400) end
        createSkyAuraVortex()
    end)
    _tableInsert(skyAuraConnections, charConn)
end

function stopAngelV4SkyAura()
    for _, conn in ipairs(skyAuraConnections) do pcall(function() conn:Disconnect() end) end
    _tableClear(skyAuraConnections)
    if skyAuraFolder then pcall(function() skyAuraFolder:Destroy() end); skyAuraFolder = nil end
    for _, hl in pairs(skyAuraEnemyHighlights) do pcall(function() hl:Destroy() end) end
    _tableClear(skyAuraEnemyHighlights)
end

task.spawn(function()
    pcall(initSkyAuraSystem)
end)

deleteShipActive = false
deleteShipRunning = false

function deleteShipStructure()
    if not deleteShipActive then return end
    task.spawn(function()
        local shipNames = {"CursedShip", "Cursed Ship", "Ship"}
        local exteriorNames = {"Wall", "Floor", "Ceiling", "Base", "Hull", "Window", "DoorFrame"}
        local searchContainers = { workspace, workspace:FindFirstChild("Map"), workspace:FindFirstChild("Locations") }
        for _, container in ipairs(searchContainers) do
            if container then
                for _, obj in ipairs(container:GetChildren()) do
                    for _, sName in ipairs(shipNames) do
                        if obj.Name:find(sName) and (obj:IsA("Model") or obj:IsA("Folder")) then
                            for _, child in ipairs(obj:GetDescendants()) do
                                if child:IsA("BasePart") and (not child.Parent or not child.Parent:FindFirstChild("Humanoid")) then
                                    local isExterior = false
                                    for _, ext in ipairs(exteriorNames) do
                                        if child.Name:find(ext) then
                                            isExterior = true
                                            break
                                        end
                                    end
                                    if not isExterior then
                                        pcall(function() child:Destroy() end)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end)
end

function startDeleteShipLoop()
    if deleteShipRunning then return end
    deleteShipRunning = true
    task.spawn(function()
        while deleteShipActive do
            deleteShipStructure()
            task.wait(3)
        end
        deleteShipRunning = false
    end)
end

WalkOnWaterEnabled = false
waterPart = nil
wowLoop = nil

function getWaterPart()
    if not waterPart or not waterPart.Parent then
        waterPart = _Instance("Part")
        waterPart.Size = _V3New(200, 1, 200)
        waterPart.Transparency = 1
        waterPart.Anchored = true
        waterPart.CanCollide = false
        waterPart.Name = "SacredWaterPlatform"
        waterPart.Parent = workspace
    end
    return waterPart
end

function startWalkOnWater()
    if wowLoop then return end
    local wp = getWaterPart()
    wowLoop = task.spawn(function()
        while WalkOnWaterEnabled do
            task.wait(0.15)
            local hrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
            if hrp and hrp.Position.Y >= 9.5 then
                wp.Position = _V3New(hrp.Position.X, 9.2, hrp.Position.Z)
                wp.CanCollide = true
            else
                wp.CanCollide = false
            end
        end
        if waterPart and waterPart.Parent then waterPart.CanCollide = false end
        wowLoop = nil
    end)
end

function stopWalkOnWater()
    if wowLoop then
        pcall(function() task.cancel(wowLoop) end)
        wowLoop = nil
    end
    if waterPart and waterPart.Parent then
        waterPart.CanCollide = false
    end
end

antiLavaActive = false
antiLavaCharAddedConn = nil
antiLavaDescAddedConn = nil

function applyAntiLavaToPart(part)
    if not antiLavaActive then return end
    if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart"
        and part.Name ~= "Torso" and part.Name ~= "UpperTorso"
        and part.Name ~= "LowerTorso" and part.Name ~= "Head" then
        part.CanTouch = false
    end
end

function applyAntiLavaToChar(char)
    if not char then return end
    if antiLavaDescAddedConn then antiLavaDescAddedConn:Disconnect(); antiLavaDescAddedConn = nil end
    for _, part in ipairs(char:GetDescendants()) do
        applyAntiLavaToPart(part)
    end
    antiLavaDescAddedConn = char.DescendantAdded:Connect(applyAntiLavaToPart)
end

function startAntiLava()
    stopAntiLava()
    antiLavaActive = true
    if lp.Character then applyAntiLavaToChar(lp.Character) end
    antiLavaCharAddedConn = lp.CharacterAdded:Connect(function(char)
        task.wait(0.2)
        if antiLavaActive then applyAntiLavaToChar(char) end
    end)
end

function stopAntiLava()
    antiLavaActive = false
    if antiLavaCharAddedConn then antiLavaCharAddedConn:Disconnect(); antiLavaCharAddedConn = nil end
    if antiLavaDescAddedConn then antiLavaDescAddedConn:Disconnect(); antiLavaDescAddedConn = nil end
end

ESPModule = (function()
    local module = {}
    local ESPEnabled = false
    local ShowBox = true
    local BoxType = "Corner"
    local ShowSkeleton = true
    local ShowHealth = true
    local ShowName = true
    local ShowBounty = true
    local ShowTool = true
    local ShowDistance = true
    local ShowAllPlayers = true

    local BoxColor = _C3fromRGB(165, 95, 255)
    local SkeletonColor = _C3fromRGB(245, 245, 250)
    local TextColor = _C3fromRGB(245, 245, 250)

    local colorPalette = {
        Purple = _C3fromRGB(165, 95, 255),
        Red = _C3fromRGB(255, 65, 65),
        Green = _C3fromRGB(65, 255, 120),
        Blue = _C3fromRGB(65, 150, 255),
        Yellow = _C3fromRGB(255, 220, 60),
        White = _C3fromRGB(245, 245, 250),
        Cyan = _C3fromRGB(60, 230, 255)
    }

    local function getColor(name)
        if typeof(name) == "Color3" then return name end
        return colorPalette[name] or colorPalette.Purple
    end

    local PlayerDrawings = {}

    local function createDrawing(dType, props)
        if typeof(Drawing) ~= "table" or not Drawing.new then return nil end
        local success, obj = pcall(function()
            local d = Drawing.new(dType)
            if dType == "Text" then
                pcall(function() d.Text = "" end)
            end
            return d
        end)
        if not success or not obj then return nil end
        for k, v in pairs(props or {}) do
            pcall(function() obj[k] = v end)
        end
        return obj
    end

    local function initPlayerDrawings(player)
        if PlayerDrawings[player] then return end
        local pool = {
            BoxCorners = {},
            BoxOutlineCorners = {},
            BoxSquare = createDrawing("Square", { Visible = false, Filled = false, Thickness = 1.5 }),
            BoxSquareOutline = createDrawing("Square", { Visible = false, Filled = false, Thickness = 3.5, Color = Color3.new(0, 0, 0) }),

            HealthBg = createDrawing("Square", { Visible = false, Filled = true, Color = _C3fromRGB(20, 20, 25) }),
            HealthFg = createDrawing("Square", { Visible = false, Filled = true, Color = _C3fromRGB(50, 255, 100) }),
            HealthText = createDrawing("Text", { Visible = false, Center = true, Size = 10, Font = 2, Outline = true, Color = _C3fromRGB(255, 255, 255) }),

            Name = createDrawing("Text", { Visible = false, Center = true, Size = 13, Font = 2, Outline = true }),
            Bounty = createDrawing("Text", { Visible = false, Center = true, Size = 11, Font = 2, Outline = true, Color = _C3fromRGB(255, 215, 0) }),
            Tool = createDrawing("Text", { Visible = false, Center = true, Size = 11, Font = 2, Outline = true, Color = _C3fromRGB(255, 175, 75) }),
            Distance = createDrawing("Text", { Visible = false, Center = true, Size = 11, Font = 2, Outline = true, Color = _C3fromRGB(180, 225, 255) }),

            SkeletonLines = {},
            Billboard = nil,
            BbName = nil,
            BbBounty = nil,
            BbTool = nil,
            BbDist = nil
        }

        for i = 1, 8 do
            local l1 = createDrawing("Line", { Visible = false, Thickness = 3.5, Color = Color3.new(0, 0, 0) })
            if l1 then _tableInsert(pool.BoxOutlineCorners, l1) end
            local l2 = createDrawing("Line", { Visible = false, Thickness = 1.5 })
            if l2 then _tableInsert(pool.BoxCorners, l2) end
        end

        for i = 1, 14 do
            local sl = createDrawing("Line", { Visible = false, Thickness = 1.5 })
            if sl then _tableInsert(pool.SkeletonLines, sl) end
        end

        pcall(function()
            local bbg = _Instance("BillboardGui")
            bbg.Name = "NamelessESP_Billboard"
            bbg.Size = _UDim2New(0, 160, 0, 60)
            bbg.StudsOffset = _V3New(0, 3.2, 0)
            bbg.AlwaysOnTop = true
            bbg.Enabled = false
            bbg.ResetOnSpawn = false

            local bbList = _Instance("UIListLayout", bbg)
            bbList.SortOrder = Enum.SortOrder.LayoutOrder
            bbList.HorizontalAlignment = Enum.HorizontalAlignment.Center
            bbList.VerticalAlignment = Enum.VerticalAlignment.Center
            bbList.Padding = UDim.new(0, 1)

            local bbName = _Instance("TextLabel", bbg)
            bbName.Name = "NameLabel"
            bbName.Size = _UDim2New(1, 0, 0, 13)
            bbName.BackgroundTransparency = 1
            bbName.Font = Enum.Font.GothamBold
            bbName.TextSize = 11
            bbName.TextColor3 = _C3fromRGB(245, 245, 250)
            bbName.TextStrokeTransparency = 0.3
            bbName.TextStrokeColor3 = Color3.new(0, 0, 0)

            local bbBounty = _Instance("TextLabel", bbg)
            bbBounty.Name = "BountyLabel"
            bbBounty.Size = _UDim2New(1, 0, 0, 11)
            bbBounty.BackgroundTransparency = 1
            bbBounty.Font = Enum.Font.GothamBold
            bbBounty.TextSize = 10
            bbBounty.TextColor3 = _C3fromRGB(255, 215, 0)
            bbBounty.TextStrokeTransparency = 0.3
            bbBounty.TextStrokeColor3 = Color3.new(0, 0, 0)

            local bbTool = _Instance("TextLabel", bbg)
            bbTool.Name = "ToolLabel"
            bbTool.Size = _UDim2New(1, 0, 0, 11)
            bbTool.BackgroundTransparency = 1
            bbTool.Font = Enum.Font.GothamBold
            bbTool.TextSize = 10
            bbTool.TextColor3 = _C3fromRGB(255, 175, 75)
            bbTool.TextStrokeTransparency = 0.3
            bbTool.TextStrokeColor3 = Color3.new(0, 0, 0)

            local bbDist = _Instance("TextLabel", bbg)
            bbDist.Name = "DistLabel"
            bbDist.Size = _UDim2New(1, 0, 0, 11)
            bbDist.BackgroundTransparency = 1
            bbDist.Font = Enum.Font.GothamBold
            bbDist.TextSize = 10
            bbDist.TextColor3 = _C3fromRGB(180, 225, 255)
            bbDist.TextStrokeTransparency = 0.3
            bbDist.TextStrokeColor3 = Color3.new(0, 0, 0)

            pool.Billboard = bbg
            pool.BbName = bbName
            pool.BbBounty = bbBounty
            pool.BbTool = bbTool
            pool.BbDist = bbDist
        end)

        PlayerDrawings[player] = pool
    end

    local _skelPartCache = {}

    local function removePlayerDrawings(player)
        if player and player.Character then
            _skelPartCache[player.Character] = nil
        end
        local pool = PlayerDrawings[player]
        if not pool then return end
        pcall(function()
            local function safeRemove(d)
                if d then pcall(function() (d.Remove or d.Destroy)(d) end) end
            end
            safeRemove(pool.BoxSquare)
            safeRemove(pool.BoxSquareOutline)
            safeRemove(pool.HealthBg)
            safeRemove(pool.HealthFg)
            safeRemove(pool.HealthText)
            safeRemove(pool.Name)
            safeRemove(pool.Bounty)
            safeRemove(pool.Tool)
            safeRemove(pool.Distance)
            for _, l in ipairs(pool.BoxCorners or {}) do safeRemove(l) end
            for _, l in ipairs(pool.BoxOutlineCorners or {}) do safeRemove(l) end
            for _, l in ipairs(pool.SkeletonLines or {}) do safeRemove(l) end
            if pool.Billboard then pcall(function() pool.Billboard:Destroy() end) end
        end)
        PlayerDrawings[player] = nil
    end

    local function hidePlayerDrawings(pool)
        if not pool then return end
        if pool.BoxSquare then pool.BoxSquare.Visible = false end
        if pool.BoxSquareOutline then pool.BoxSquareOutline.Visible = false end
        if pool.HealthBg then pool.HealthBg.Visible = false end
        if pool.HealthFg then pool.HealthFg.Visible = false end
        if pool.HealthText then pool.HealthText.Visible = false end
        if pool.Name then pool.Name.Visible = false end
        if pool.Bounty then pool.Bounty.Visible = false end
        if pool.Tool then pool.Tool.Visible = false end
        if pool.Distance then pool.Distance.Visible = false end
        for _, l in ipairs(pool.BoxCorners or {}) do if l then l.Visible = false end end
        for _, l in ipairs(pool.BoxOutlineCorners or {}) do if l then l.Visible = false end end
        for _, l in ipairs(pool.SkeletonLines or {}) do if l then l.Visible = false end end
        if pool.Billboard then pool.Billboard.Enabled = false end
    end

    local function isEnemy(plr)
        if plr == lp then return false end
        if ShowAllPlayers then return true end
        local myTeam = lp.Team; local targetTeam = plr.Team
        if myTeam and targetTeam then
            if myTeam.Name == "Pirates" and targetTeam.Name == "Marines" then return true
            elseif myTeam.Name == "Marines" and targetTeam.Name == "Pirates" then return true end
            if myTeam.Name == "Pirates" and targetTeam.Name == "Pirates" then return true end
            if myTeam.Name == "Marines" and targetTeam.Name == "Marines" then return false end
        end
        return true
    end

    local function getEquippedTool(char)
        local tool = char:FindFirstChildOfClass("Tool")
        return tool and ("[" .. tool.Name .. "]") or nil
    end

    local function getPlayerBounty(player)
        local leaderstats = player:FindFirstChild("leaderstats")
        if leaderstats then
            local b = leaderstats:FindFirstChild("Bounty/Honor") or leaderstats:FindFirstChild("Bounty") or leaderstats:FindFirstChild("Honor")
            if b and tonumber(b.Value) then
                local val = tonumber(b.Value)
                if val >= 1000000 then
                    return _stringFormat("Bounty: %.1fM", val / 1000000)
                elseif val >= 1000 then
                    return _stringFormat("Bounty: %.0fK", val / 1000)
                end
                return "Bounty: " .. tostring(val)
            end
        end
        return nil
    end

    local function drawCornerBox(pool, x, y, w, h, color)
        LPH_ATTRIBUTES(VM(NONE))
        local lineLen = _mathClamp(w * 0.25, 4, 18)
        local xW = x + w; local yH = y + h
        local xL = x + lineLen; local xWL = xW - lineLen
        local yL = y + lineLen; local yHL = yH - lineLen
        local c = pool.BoxCorners
        local o = pool.BoxOutlineCorners
        local f,t
        f,t = _V2New(x,y), _V2New(xL,y)
        if o[1] then o[1].From=f;o[1].To=t;o[1].Visible=true end
        if c[1] then c[1].From=f;c[1].To=t;c[1].Color=color;c[1].Visible=true end
        f,t = _V2New(x,y), _V2New(x,yL)
        if o[2] then o[2].From=f;o[2].To=t;o[2].Visible=true end
        if c[2] then c[2].From=f;c[2].To=t;c[2].Color=color;c[2].Visible=true end
        f,t = _V2New(xW,y), _V2New(xWL,y)
        if o[3] then o[3].From=f;o[3].To=t;o[3].Visible=true end
        if c[3] then c[3].From=f;c[3].To=t;c[3].Color=color;c[3].Visible=true end
        f,t = _V2New(xW,y), _V2New(xW,yL)
        if o[4] then o[4].From=f;o[4].To=t;o[4].Visible=true end
        if c[4] then c[4].From=f;c[4].To=t;c[4].Color=color;c[4].Visible=true end
        f,t = _V2New(x,yH), _V2New(xL,yH)
        if o[5] then o[5].From=f;o[5].To=t;o[5].Visible=true end
        if c[5] then c[5].From=f;c[5].To=t;c[5].Color=color;c[5].Visible=true end
        f,t = _V2New(x,yH), _V2New(x,yHL)
        if o[6] then o[6].From=f;o[6].To=t;o[6].Visible=true end
        if c[6] then c[6].From=f;c[6].To=t;c[6].Color=color;c[6].Visible=true end
        f,t = _V2New(xW,yH), _V2New(xWL,yH)
        if o[7] then o[7].From=f;o[7].To=t;o[7].Visible=true end
        if c[7] then c[7].From=f;c[7].To=t;c[7].Color=color;c[7].Visible=true end
        f,t = _V2New(xW,yH), _V2New(xW,yHL)
        if o[8] then o[8].From=f;o[8].To=t;o[8].Visible=true end
        if c[8] then c[8].From=f;c[8].To=t;c[8].Color=color;c[8].Visible=true end
    end

    local function getSkelParts(char)
        local cached = _skelPartCache[char]
        if cached then return cached end
        local p = {}
        for _, name in ipairs({"Head","UpperTorso","LowerTorso","LeftUpperArm","LeftLowerArm","LeftHand","RightUpperArm","RightLowerArm","RightHand","LeftUpperLeg","LeftLowerLeg","LeftFoot","RightUpperLeg","RightLowerLeg","RightFoot","Torso","Left Arm","Right Arm","Left Leg","Right Leg"}) do
            p[name] = char:FindFirstChild(name)
        end
        _skelPartCache[char] = p
        return p
    end

    local function drawSkeleton(pool, char, skelColor, currentCam)
        LPH_ATTRIBUTES(VM(NONE))
        local lines = pool.SkeletonLines
        if not lines then return end
        if not currentCam then currentCam = workspace.CurrentCamera or camera end
        if not currentCam then return end
        local p = getSkelParts(char)
        local lineIdx = 1

        local _posCache = {}
        local function getScreenPoint(part)
            if not part then return nil end
            local cached = _posCache[part]
            if cached ~= nil then return cached end
            local pos, on = currentCam:WorldToViewportPoint(part.Position)
            if on and pos.Z > 0 then
                _posCache[part] = pos
                return pos
            end
            _posCache[part] = false
            return nil
        end

        local function connectPartsCached(p1, p2)
            if not p1 or not p2 then return end
            local pos1 = getScreenPoint(p1)
            if not pos1 then return end
            local pos2 = getScreenPoint(p2)
            if not pos2 then return end
            local l = lines[lineIdx]
            if l then
                l.From = _V2New(pos1.X, pos1.Y)
                l.To   = _V2New(pos2.X, pos2.Y)
                l.Color = skelColor
                if not l.Visible then l.Visible = true end
                lineIdx = lineIdx + 1
            end
        end

        if p.UpperTorso then
            connectPartsCached(p.Head,         p.UpperTorso)
            connectPartsCached(p.UpperTorso,   p.LowerTorso)
            connectPartsCached(p.UpperTorso,   p.LeftUpperArm)
            connectPartsCached(p.LeftUpperArm, p.LeftLowerArm)
            connectPartsCached(p.LeftLowerArm, p.LeftHand)
            connectPartsCached(p.UpperTorso,   p.RightUpperArm)
            connectPartsCached(p.RightUpperArm,p.RightLowerArm)
            connectPartsCached(p.RightLowerArm,p.RightHand)
            connectPartsCached(p.LowerTorso,   p.LeftUpperLeg)
            connectPartsCached(p.LeftUpperLeg, p.LeftLowerLeg)
            connectPartsCached(p.LeftLowerLeg, p.LeftFoot)
            connectPartsCached(p.LowerTorso,   p.RightUpperLeg)
            connectPartsCached(p.RightUpperLeg,p.RightLowerLeg)
            connectPartsCached(p.RightLowerLeg,p.RightFoot)
        else
            connectPartsCached(p.Head,      p.Torso)
            connectPartsCached(p.Torso,     p["Left Arm"])
            connectPartsCached(p.Torso,     p["Right Arm"])
            connectPartsCached(p.Torso,     p["Left Leg"])
            connectPartsCached(p.Torso,     p["Right Leg"])
        end

        for i = lineIdx, #lines do
            if lines[i].Visible then lines[i].Visible = false end
        end
    end

    local _lastESPTime = 0
    local function updateESP()
        LPH_ATTRIBUTES(VM(NONE))
        local nowTime = _osClock()
        if (nowTime - _lastESPTime) < 0.035 then return end
        _lastESPTime = nowTime

        if not ESPEnabled or _isScriptHidden then
            for _, pool in pairs(PlayerDrawings) do hidePlayerDrawings(pool) end
            return
        end

        local currentCam = workspace.CurrentCamera or camera
        if not currentCam then return end

        local myHrp = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
        local boxColor = getColor(BoxColor)
        local skelColor = getColor(SkeletonColor)
        local txtColor = getColor(TextColor)

        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= lp then
                local pool = PlayerDrawings[plr]
                if not pool then
                    initPlayerDrawings(plr)
                    pool = PlayerDrawings[plr]
                end

                local char = plr.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")

                if not char or not hrp or not hum or hum.Health <= 0 or not isEnemy(plr) then
                    hidePlayerDrawings(pool)
                else
                    local screenPos, onScreen = currentCam:WorldToViewportPoint(hrp.Position)
                    if not onScreen or screenPos.Z <= 0 then
                        hidePlayerDrawings(pool)
                    else
                        local dist = myHrp and (hrp.Position - myHrp.Position).Magnitude or (currentCam.CFrame.Position - hrp.Position).Magnitude

            local boxH = _mathClamp(1430 / screenPos.Z, 12, 1000)
            local boxW = _mathClamp(720 / screenPos.Z, 8, 700)
            local boxX = screenPos.X - boxW / 2
            local boxY = screenPos.Y - boxH / 2

            if ShowBox then
                if BoxType == "Corner" then
                    if pool.BoxSquare then pool.BoxSquare.Visible = false end
                    if pool.BoxSquareOutline then pool.BoxSquareOutline.Visible = false end
                    drawCornerBox(pool, boxX, boxY, boxW, boxH, boxColor)
                else
                    for _, l in ipairs(pool.BoxCorners or {}) do if l then l.Visible = false end end
                    for _, l in ipairs(pool.BoxOutlineCorners or {}) do if l then l.Visible = false end end

                    if pool.BoxSquareOutline then
                        pool.BoxSquareOutline.Position = _V2New(boxX, boxY)
                        pool.BoxSquareOutline.Size = _V2New(boxW, boxH)
                        pool.BoxSquareOutline.Visible = true
                    end

                    if pool.BoxSquare then
                        pool.BoxSquare.Position = _V2New(boxX, boxY)
                        pool.BoxSquare.Size = _V2New(boxW, boxH)
                        pool.BoxSquare.Color = boxColor
                        pool.BoxSquare.Visible = true
                    end
                end
            else
                if pool.BoxSquare then pool.BoxSquare.Visible = false end
                if pool.BoxSquareOutline then pool.BoxSquareOutline.Visible = false end
                for _, l in ipairs(pool.BoxCorners or {}) do if l then l.Visible = false end end
                for _, l in ipairs(pool.BoxOutlineCorners or {}) do if l then l.Visible = false end end
            end

            if ShowSkeleton and dist <= 350 then
                drawSkeleton(pool, char, skelColor, currentCam)
            else
                for _, l in ipairs(pool.SkeletonLines or {}) do if l and l.Visible then l.Visible = false end end
            end

            if ShowHealth then
                local hpRatio = _mathClamp(hum.Health / _mathMax(hum.MaxHealth, 1), 0, 1)
                local barW = 3
                local barH = boxH
                local barX = boxX - barW - 4
                local barY = boxY

                if pool.HealthBg then
                    pool.HealthBg.Position = _V2New(barX - 1, barY - 1)
                    pool.HealthBg.Size = _V2New(barW + 2, barH + 2)
                    pool.HealthBg.Visible = true
                end

                local filledH = barH * hpRatio
                local filledY = barY + (barH - filledH)
                if pool.HealthFg then
                    pool.HealthFg.Position = _V2New(barX, filledY)
                    pool.HealthFg.Size = _V2New(barW, filledH)
                    pool.HealthFg.Color = _C3fromHSV(hpRatio * 0.33, 0.9, 1)
                    pool.HealthFg.Visible = true
                end

                if pool.HealthText then
                    local hpInt = _mathFloor(hum.Health)
                    if pool.LastHp ~= hpInt then
                        pool.LastHp = hpInt
                        pool.HealthText.Text = _tostring(hpInt)
                    end
                    pool.HealthText.Position = _V2New(barX - 14, filledY - 5)
                    pool.HealthText.Visible = true
                end
            else
                if pool.HealthBg then pool.HealthBg.Visible = false end
                if pool.HealthFg then pool.HealthFg.Visible = false end
                if pool.HealthText then pool.HealthText.Visible = false end
            end

            local topY = boxY - 16
            local nowTime = _osClock()
            if not pool.LastDataCheck or (nowTime - pool.LastDataCheck) > 2 then
                pool.LastDataCheck = nowTime
                local nameStr = plr.Name
                if plr.DisplayName and plr.DisplayName ~= plr.Name then
                    nameStr = plr.DisplayName .. " (@" .. plr.Name .. ")"
                end
                local data = plr:FindFirstChild("Data")
                local lvlObj = data and data:FindFirstChild("Level")
                if lvlObj and lvlObj.Value then
                    nameStr = nameStr .. " [Lv. " .. _tostring(lvlObj.Value) .. "]"
                end
                pool.CachedNameText = nameStr
                pool.CachedBountyStr = getPlayerBounty(plr)
                pool.CachedToolStr = getEquippedTool(char)
            end

            local nameText = pool.CachedNameText or plr.Name
            local usingDrawingText = false
            if ShowName then
                if pool.Name then
                    pool.Name.Text = nameText
                    pool.Name.Color = txtColor
                    pool.Name.Position = _V2New(screenPos.X, topY)
                    pool.Name.Visible = true
                    usingDrawingText = true
                end
                topY = topY - 14
            else
                if pool.Name then pool.Name.Visible = false end
            end

            local bountyStr = ShowBounty and pool.CachedBountyStr or nil
            if bountyStr then
                if pool.Bounty then
                    pool.Bounty.Text = bountyStr
                    pool.Bounty.Position = _V2New(screenPos.X, topY)
                    pool.Bounty.Visible = true
                    usingDrawingText = true
                end
                topY = topY - 14
            else
                if pool.Bounty then pool.Bounty.Visible = false end
            end

            local botY = boxY + boxH + 3
            local toolStr = ShowTool and pool.CachedToolStr or nil
            if toolStr then
                if pool.Tool then
                    pool.Tool.Text = toolStr
                    pool.Tool.Position = _V2New(screenPos.X, botY)
                    pool.Tool.Visible = true
                    usingDrawingText = true
                end
                botY = botY + 13
            else
                if pool.Tool then pool.Tool.Visible = false end
            end

            if ShowDistance then
                if pool.Distance then
                    local distM = _mathFloor(dist / 3)
                    if pool.LastDistM ~= distM then
                        pool.LastDistM = distM
                        pool.Distance.Text = _stringFormat("[ %dm ]", distM)
                    end
                    pool.Distance.Position = _V2New(screenPos.X, botY)
                    pool.Distance.Visible = true
                    usingDrawingText = true
                end
            else
                if pool.Distance then pool.Distance.Visible = false end
            end

            if pool.Billboard then
                local head = char:FindFirstChild("Head") or hrp
                if head and not usingDrawingText then
                    pool.Billboard.Adornee = head
                    if pool.Billboard.Parent ~= head then
                        pool.Billboard.Parent = head
                    end
                    pool.Billboard.Enabled = true
                    if pool.BbName then
                        pool.BbName.Visible = ShowName
                        if pool.BbLastName ~= nameText then
                            pool.BbLastName = nameText
                            pool.BbName.Text = nameText
                        end
                        pool.BbName.TextColor3 = txtColor
                    end
                    if pool.BbBounty then
                        local hasBounty = (bountyStr ~= nil)
                        pool.BbBounty.Visible = hasBounty
                        if hasBounty and pool.BbLastBounty ~= bountyStr then
                            pool.BbLastBounty = bountyStr
                            pool.BbBounty.Text = bountyStr
                        end
                    end
                    if pool.BbTool then
                        local hasTool = (toolStr ~= nil)
                        pool.BbTool.Visible = hasTool
                        if hasTool and pool.BbLastTool ~= toolStr then
                            pool.BbLastTool = toolStr
                            pool.BbTool.Text = toolStr
                        end
                    end
                    if pool.BbDist then
                        pool.BbDist.Visible = ShowDistance
                        local distM = _mathFloor(dist / 3)
                        if pool.BbLastDistM ~= distM then
                            pool.BbLastDistM = distM
                            pool.BbDist.Text = _stringFormat("[ %dm ]", distM)
                        end
                    end
                else
                    pool.Billboard.Enabled = false
                end
            end
                    end
                end
            end
        end
    end

    Players.PlayerRemoving:Connect(removePlayerDrawings)

    local espConnection
    function module:SetESPEnabled(state)
        ESPEnabled = state
        if state then
            if espConnection then espConnection:Disconnect() end
            espConnection = RunService.RenderStepped:Connect(updateESP)
        else
            if espConnection then espConnection:Disconnect(); espConnection = nil end
            for _, pool in pairs(PlayerDrawings) do hidePlayerDrawings(pool) end
        end
    end

    function module:GetESPEnabled()
        return ESPEnabled
    end

    function module:SetShowBox(v) ShowBox = v end
    function module:SetBoxType(v) BoxType = v end
    function module:SetShowSkeleton(v) ShowSkeleton = v end
    function module:SetShowHealth(v) ShowHealth = v end
    function module:SetShowName(v) ShowName = v end
    function module:SetShowBounty(v) ShowBounty = v end
    function module:SetShowTool(v) ShowTool = v end
    function module:SetShowDistance(v) ShowDistance = v end
    function module:SetShowAllPlayers(v) ShowAllPlayers = v end
    function module:SetBoxColor(c) BoxColor = c end
    function module:SetSkeletonColor(c) SkeletonColor = c end
    function module:SetTextColor(c) TextColor = c end
    function module:HideDrawings()
        for _, pool in pairs(PlayerDrawings) do hidePlayerDrawings(pool) end
    end

    return module
end)()

M1Extender = (function()
    local M = {}; local active = false; local maxRange = 100
    local Net, RegisterHit, RegisterAttack = nil, nil, nil
    local function resolveNet()
        if not Net then
            pcall(function()
                local modules = RS:FindFirstChild("Modules") or RS:WaitForChild("Modules", 2)
                if modules then
                    Net = modules:FindFirstChild("Net") or modules:WaitForChild("Net", 2)
                    if Net then
                        RegisterHit = Net:FindFirstChild("RE/RegisterHit") or Net["RE/RegisterHit"]
                        RegisterAttack = Net:FindFirstChild("RE/RegisterAttack") or Net["RE/RegisterAttack"]
                    end
                end
            end)
        end
        return (Net and RegisterHit and RegisterAttack) ~= nil
    end
    local function getTarget()
        local myChar = lp.Character; local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
        if not myRoot then return nil end
        local target, shortestDist = nil, maxRange
        for _, folder in pairs({workspace:FindFirstChild("Enemies"), workspace:FindFirstChild("Characters")}) do
            if folder then for _, v in pairs(folder:GetChildren()) do
                local eRoot = v:FindFirstChild("HumanoidRootPart"); local eHum = v:FindFirstChildOfClass("Humanoid")
                if v ~= myChar and eRoot and eHum and eHum.Health > 0 then
                    local dist = (eRoot.Position - myRoot.Position).Magnitude
                    if dist < shortestDist then shortestDist = dist; target = v end
                end
            end end
        end
        return target
    end
    UserInputService.InputBegan:Connect(function(input, processed)
        if processed or not active then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            if not resolveNet() then return end
            local target = getTarget()
            local tool = lp.Character and lp.Character:FindFirstChildOfClass("Tool")
            if target and tool then
                local head = target:FindFirstChild("Head") or target:FindFirstChild("HumanoidRootPart")
                if head then
                    local sessionId = tostring(lp.UserId):sub(2,4) .. tostring(coroutine.running()):sub(11,15)
                    pcall(function()
                        RegisterAttack:FireServer()
                        local hitData = {}
                        for _, part in pairs(target:GetChildren()) do if part:IsA("BasePart") then _tableInsert(hitData, {target, part}) end end
                        RegisterHit:FireServer(head, hitData, {}, sessionId)
                    end)
                end
            end
        end
    end)
    function M:Toggle(v) active = v end
    function M:SetRange(v) maxRange = v end
    return M
end)()

SilentAimModule = (function()
    local module = {}
    local Players = cloneref(game:GetService("Players"))
    local player = Players.LocalPlayer
    local UserInputService = cloneref(game:GetService("UserInputService"))
    local RunService = cloneref(game:GetService("RunService"))
    local CoreGui = cloneref(game:GetService("CoreGui"))
    local camera = workspace.CurrentCamera
    local RS = cloneref(game:GetService("ReplicatedStorage"))
    local MouseModule = RS:FindFirstChild("Mouse")
    local Mouse = nil
    if MouseModule and typeof(MouseModule) == "Instance" then
        local ok, res = pcall(require, MouseModule)
        if ok and type(res) == "table" then Mouse = res end
    end

    local SilentAimPlayersEnabled = false
    local SilentAimNPCsEnabled = false
    local PredictionEnabled = false
    local PredictionMode = "Direct Aim"
    local PredictionAmount = 0
    local PredictionMaxOffset = 0
    local PredictionDampenY = false
    local PredictionStunCheck = false
    local ZSkillorM1 = true
    local ShowFOVCircle = true; local FOVRadius = 100; local FOVMode = "V1"; local AimMode = "360"; local TargetPriority = "Nearest"; local FOVColor = _C3fromRGB(255,0,0)
    local SoruAutoAimEnabled = false; local SoruAutoAimRange = 300; local SoruTargetingMode = "360"; local SoruFOVType = "V1"; local SoruFOVRadius = 100; local SoruTargetPriority = "Nearest"; local SoruShowFOVCircle = false; local SoruCurrentTarget = nil
    local TracerEnabled = false; local TracerColor = "Red"; local tracerModel, tracerAttachment0, tracerAttachment1, tracerBeam = nil, nil, nil, nil
    local renderConnection, heartbeatConnection = nil, nil
    local currentTool, currentToolCategory = nil, "Melee"
    local PlayersPosition, NPCPosition = nil, nil
    local _cachedAimPlayer, _cachedAimNPC = nil, nil
    local Selectedplayer = nil
    local characterConnections = {}
    local Skills = {"X"}; local Booms = {}; local maxRange = 1000
    local BlacklistedKeys = {
        Melee = { Z=false, X=false, C=false },
        Sword = { Z=false, X=false },
        Fruit = { Z=false, X=false, C=false, V=false, F=false, TAP=false },
        Gun   = { Z=false, X=false }
    }
    local HitBlacklistedKeys = {
        Melee = {},
        Sword = {},
        Fruit = {},
        Gun   = {}
    }
    local currentSkillKey = nil
    local heldSkillKeys = {}
    local SKILL_KEYS = {"Z","X","C","V","F","TAP"}
    local SKILL_KEYS_MAP = { Z = true, X = true, C = true, V = true, F = true, TAP = true }
    local _lastSkillRemoteTrigger = {}
    local lastSkillTime = 0

    local OverrideGodhumanSanguineEnabled = true

    local function isOverrideTool(tool)
        if not tool then return false end
        local name = _stringLower(tool.Name)
        if name == "godhuman" or _stringFind(name, "sanguine") then
            return true
        end
        if currentToolCategory == "Sword" then
            return true
        end
        if _stringFind(name, "yama") then
            return true
        end
        return false
    end

    local activeGrabEndTime = 0
    local function notifyGrabSkillUsed(tool, skillKey)
        if not tool or not skillKey then return end
        local name = _stringLower(tool.Name)
        local k = string.upper(_tostring(skillKey))
        if (_stringFind(name, "anchor") and k == "X")
            or (_stringFind(name, "sanguine") and k == "C")
            or (_stringFind(name, "spikey") and k == "X")
            or (_stringFind(name, "dough") and (k == "V" or k == "C"))
            or (_stringFind(name, "godhuman") and k == "C") then
            activeGrabEndTime = _osClock() + 1.8
        end
    end

    local ScreenGui = _Instance("ScreenGui"); ScreenGui.Name="FOV_System_Linoria"; ScreenGui.ResetOnSpawn=false; ScreenGui.IgnoreGuiInset=true
    getSafeGuiParent(ScreenGui)
    local FOVFrame = _Instance("Frame"); FOVFrame.Name="FOVCircle"; FOVFrame.AnchorPoint=_V2New(0.5,0.5); FOVFrame.BackgroundTransparency=1; FOVFrame.Visible=false; FOVFrame.Parent=ScreenGui
    local UIStroke = _Instance("UIStroke"); UIStroke.Color=_C3fromRGB(255,0,0); UIStroke.Thickness=2; UIStroke.Parent=FOVFrame
    local FOVCorner = _Instance("UICorner"); FOVCorner.CornerRadius=UDim.new(1,0); FOVCorner.Parent=FOVFrame
    local SoruFOVFrame = _Instance("Frame"); SoruFOVFrame.Name="SoruFOVCircle"; SoruFOVFrame.AnchorPoint=_V2New(0.5,0.5); SoruFOVFrame.BackgroundTransparency=1; SoruFOVFrame.Visible=false; SoruFOVFrame.Parent=ScreenGui
    local SoruUIStroke = _Instance("UIStroke"); SoruUIStroke.Color=_C3fromRGB(0,255,0); SoruUIStroke.Thickness=2; SoruUIStroke.Parent=SoruFOVFrame
    local SoruFOVCorner = _Instance("UICorner"); SoruFOVCorner.CornerRadius=UDim.new(1,0); SoruFOVCorner.Parent=SoruFOVFrame
    module.ScreenGui = ScreenGui

    local PingService = cloneref(game:GetService("Stats")).Network.ServerStatsItem

    local function getToolCategory(tool)
        if not tool then return "Melee" end
        local name = _stringLower(tool.Name)
        local gunNames = {"guitar","rifle","cannon","gun","slingshot","kabucha","serpent bow","bow"}
        for _,g in ipairs(gunNames) do if _stringFind(name,g) then return "Gun" end end
        local meleeNames = {"claw","godhuman","superhuman","talon","step","karate","breath","kung fu","combat","fist","sanguine"}
        for _,m in ipairs(meleeNames) do if _stringFind(name,m) then return "Melee" end end
        if _stringFind(name,"fruit") or _stringFind(name,"-") then return "Fruit" end
        return "Sword"
    end

    local function isKeyCurrentlyBlacklisted(key)
        if not key then return false end
        local cat = currentToolCategory
        if HitBlacklistedKeys[cat] and HitBlacklistedKeys[cat][key] == true then
            return true
        end
        if BlacklistedKeys[cat] and BlacklistedKeys[cat][key] ~= nil then return BlacklistedKeys[cat][key] end
        return false
    end
    local function getHRP(model) if model and model:FindFirstChild("HumanoidRootPart") then return model.HumanoidRootPart end return nil end
    local function clearConnections() for _,c in ipairs(characterConnections) do pcall(function() c:Disconnect() end) end characterConnections = {} end

    local function calculateLeadPosition(hrp)
        if not hrp then return nil end
        if not PredictionEnabled then return hrp.Position end
        local pos = hrp.Position
        local vel = hrp.AssemblyLinearVelocity
        if not vel then return pos end
        if PredictionMode == "Current" then
            local factor = 0.115
            if vel.Magnitude < 1 then return pos end
            local lead = vel * factor
            if vel.Y <= -8 then
                lead = vel * _mathClamp(factor * 1.6, 0.06, 0.30)
            end
            if lead.Magnitude > 12 then
                lead = lead.Unit * 12
            end
            local projected = pos + lead
            if projected.Y < pos.Y - 3 then
                projected = _V3New(projected.X, pos.Y - 3, projected.Z)
            end
            return projected
        end
        if vel.Magnitude > 1.5 then
            local lead = _V3New(vel.X * 0.12, _mathClamp(vel.Y * 0.05, -3, 3), vel.Z * 0.12)
            if lead.Magnitude > 12 then
                lead = lead.Unit * 12
            end
            return pos + lead
        end
        return pos
    end

    local function predicted(hrp)
        if not hrp then return nil end
        return calculateLeadPosition(hrp) or hrp.Position
    end

    local allyCache = {}
    local lastAllyCheck = 0
    local function isAllyWithMe(targetplayer)
        local now = _osClock()
        if now - lastAllyCheck > 2 then
            lastAllyCheck = now
            _tableClear(allyCache)
            local myGui = player:FindFirstChild("PlayerGui")
            local scrolling = myGui and myGui:FindFirstChild("Main") and myGui.Main:FindFirstChild("Allies") and myGui.Main.Allies:FindFirstChild("Container") and myGui.Main.Allies.Container:FindFirstChild("Allies") and myGui.Main.Allies.Container.Allies:FindFirstChild("ScrollingFrame")
            if scrolling then
                for _, frame in ipairs(scrolling:GetChildren()) do
                    if frame:IsA("ImageButton") or frame:IsA("GuiObject") then
                        allyCache[frame.Name] = true
                    end
                end
            end
        end
        return allyCache[targetplayer.Name] == true
    end
    local _enemyCache = {}
    local _enemyCacheTime = {}

    local function isTargetProtected(targetPlayer)
        if not targetPlayer then return false end
        local char = targetPlayer.Character; if not char then return false end
        if char:GetAttribute("SafeZone")==true or char:GetAttribute("PvpDisabled")==true or char:GetAttribute("CombatProtected")==true or char:GetAttribute("PVP")==false then return true end
        if targetPlayer:GetAttribute("SafeZone")==true or targetPlayer:GetAttribute("PvpDisabled")==true or targetPlayer:GetAttribute("CombatProtected")==true then return true end
        if char:FindFirstChild("SafeZone") or char:FindFirstChild("CombatPD") or char:FindFirstChild("PvpDisabled") then return true end
        if char:FindFirstChildWhichIsA("ForceField") then return true end
        return false
    end

    local function isEnemy(targetplayer)
        if not targetplayer or targetplayer == player then return false end
        local now = _osClock()
        if _enemyCacheTime[targetplayer] and (now - _enemyCacheTime[targetplayer]) < 0.6 then
            return _enemyCache[targetplayer]
        end
        _enemyCacheTime[targetplayer] = now

        if isTargetProtected(targetplayer) then
            _enemyCache[targetplayer] = false
            return false
        end
        local myTeam = player.Team; local targetTeam = targetplayer.Team
        if myTeam and targetTeam then
            if myTeam.Name=="Pirates" and targetTeam.Name=="Marines" then
                _enemyCache[targetplayer] = true
                return true
            elseif myTeam.Name=="Marines" and targetTeam.Name=="Pirates" then
                _enemyCache[targetplayer] = true
                return true
            end
            if myTeam.Name=="Pirates" and targetTeam.Name=="Pirates" then
                local res = not isAllyWithMe(targetplayer)
                _enemyCache[targetplayer] = res
                return res
            end
            if myTeam.Name=="Marines" and targetTeam.Name=="Marines" then
                _enemyCache[targetplayer] = false
                return false
            end
        end
        _enemyCache[targetplayer] = true
        return true
    end
    local currentTrackedPlayer = nil
    local currentTrackedNPC = nil

    local function isPlayerTrackValid(pl, lpHRP)
        if not pl or not pl.Parent or pl == player then return false end
        if not isEnemy(pl) or isTargetProtected(pl) then return false end
        local char = pl.Character
        if not char or not char.Parent then return false end
        local hum = char:FindFirstChildWhichIsA("Humanoid")
        local hrp = getHRP(char)
        if not hum or hum.Health <= 0 or not hrp then return false end
        local dist = (hrp.Position - lpHRP.Position).Magnitude
        if dist > maxRange then return false end
        return true, hrp
    end

    local function isNPCTrackValid(npc, lpHRP)
        if not npc or not npc.Parent then return false end
        local hum = npc:FindFirstChildWhichIsA("Humanoid")
        local hrp = getHRP(npc)
        if not hum or hum.Health <= 0 or not hrp then return false end
        local dist = (hrp.Position - lpHRP.Position).Magnitude
        if dist > maxRange then return false end
        return true, hrp
    end

    local _cachedVpSize = nil
    local _cachedVpCenter = nil
    local function getCachedViewportCenter()
        local currentCam = workspace.CurrentCamera or camera
        if not currentCam then return _V2zero end
        local vs = currentCam.ViewportSize
        if vs ~= _cachedVpSize then
            _cachedVpSize = vs
            _cachedVpCenter = vs / 2
        end
        return _cachedVpCenter
    end

    local function getFOVCenter(mode)
        if mode == "V2" then
            return UserInputService:GetMouseLocation()
        elseif mode == "Tracker" then
            local lpChar = player.Character
            local lpHRP = lpChar and getHRP(lpChar)
            if lpHRP then
                if currentTrackedPlayer then
                    local valid, tHRP = isPlayerTrackValid(currentTrackedPlayer, lpHRP)
                    if valid and tHRP then
                        local currentCam = workspace.CurrentCamera or camera
                        local screenPos, onScreen = currentCam:WorldToViewportPoint(tHRP.Position)
                        if onScreen and screenPos.Z > 0 then
                            return _V2New(screenPos.X, screenPos.Y)
                        end
                    else
                        currentTrackedPlayer = nil
                    end
                end
                if SilentAimNPCsEnabled and currentTrackedNPC then
                    local valid, tHRP = isNPCTrackValid(currentTrackedNPC, lpHRP)
                    if valid and tHRP then
                        local currentCam = workspace.CurrentCamera or camera
                        local screenPos, onScreen = currentCam:WorldToViewportPoint(tHRP.Position)
                        if onScreen and screenPos.Z > 0 then
                            return _V2New(screenPos.X, screenPos.Y)
                        end
                    else
                        currentTrackedNPC = nil
                    end
                end
            end
            return getCachedViewportCenter()
        end
        return getCachedViewportCenter()
    end

    local function getSoruFOVCenter(mode)
        if mode == "V2" then
            return UserInputService:GetMouseLocation()
        elseif mode == "Tracker" then
            if SoruCurrentTarget and SoruCurrentTarget.Parent then
                local hum = SoruCurrentTarget.Parent:FindFirstChildWhichIsA("Humanoid")
                if hum and hum.Health > 0 then
                    local currentCam = workspace.CurrentCamera or camera
                    local screenPos, onScreen = currentCam:WorldToViewportPoint(SoruCurrentTarget.Position)
                    if onScreen and screenPos.Z > 0 then
                        return _V2New(screenPos.X, screenPos.Y)
                    end
                end
            end
            return getCachedViewportCenter()
        end
        return getCachedViewportCenter()
    end

    local function isTargetValid(hrp, lpHRP, aimMode, fovRadius, fovType)
        LPH_ATTRIBUTES(VM(NONE))
        if not hrp or not lpHRP then return false, 0 end
        if aimMode == "180" then
            local dir = (hrp.Position - lpHRP.Position).Unit
            if lpHRP.CFrame.LookVector:Dot(dir) < 0 then return false, 0 end
            return true, 0
        elseif aimMode == "FOV" then
            local currentCam = workspace.CurrentCamera or camera
            if not currentCam then return false, 0 end
            local screenPos, onScreen = currentCam:WorldToViewportPoint(hrp.Position)
            if not onScreen or screenPos.Z <= 0 then return false, 0 end

            local center
            if fovType == "Tracker" then
                if currentTrackedPlayer and currentTrackedPlayer.Character and getHRP(currentTrackedPlayer.Character) == hrp then
                    return true, 0
                end
                if currentTrackedNPC and getHRP(currentTrackedNPC) == hrp then
                    return true, 0
                end
                center = getCachedViewportCenter()
            else
                center = getFOVCenter(fovType)
            end

            local dx = screenPos.X - center.X
            local dy = screenPos.Y - center.Y
            local sDistSq = dx * dx + dy * dy
            if sDistSq > (fovRadius * fovRadius) then return false, 0 end
            return true, _mathSqrt(sDistSq)
        end
        return true, 0
    end

    local function getClosestplayer(lpHRP)
        LPH_ATTRIBUTES(VM(NONE))
        if not lpHRP then return nil end
        local maxRangeSq = maxRange * maxRange
        local myPos = lpHRP.Position

        if TargetPriority == "Lock Player" then
            if Selectedplayer and Selectedplayer.Character and Selectedplayer.Character.Parent then
                if isTargetProtected(Selectedplayer) then return nil end
                local hrp = getHRP(Selectedplayer.Character)
                if hrp then
                    local p1 = hrp.Position
                    local dx = p1.X - myPos.X; local dy = p1.Y - myPos.Y; local dz = p1.Z - myPos.Z
                    if (dx*dx + dy*dy + dz*dz) <= maxRangeSq then
                        local hum = Selectedplayer.Character:FindFirstChildWhichIsA("Humanoid")
                        if hum and hum.Health > 0 then
                            local ok = isTargetValid(hrp, lpHRP, AimMode, FOVRadius, FOVMode)
                            if ok then
                                if FOVMode == "Tracker" then currentTrackedPlayer = Selectedplayer end
                                return Selectedplayer
                            end
                        end
                    end
                end
            end
            return nil
        end

        if FOVMode == "Tracker" and currentTrackedPlayer then
            local valid, tHRP = isPlayerTrackValid(currentTrackedPlayer, lpHRP)
            if valid and tHRP then
                local ok = isTargetValid(tHRP, lpHRP, AimMode, FOVRadius, FOVMode)
                if ok then
                    return currentTrackedPlayer
                end
            end
            currentTrackedPlayer = nil
        end

        local chosen = nil
        local bestScore = _mathHuge
        local isAngleMode = (AimMode == "360" or AimMode == "180")

        for _, pl in ipairs(Players:GetPlayers()) do
            if pl ~= player and pl.Character and pl.Character.Parent then
                local hrp = getHRP(pl.Character)
                if hrp then
                    local tPos = hrp.Position
                    local dx = tPos.X - myPos.X
                    local dy = tPos.Y - myPos.Y
                    local dz = tPos.Z - myPos.Z
                    local distSq = dx*dx + dy*dy + dz*dz
                    if distSq <= maxRangeSq and isEnemy(pl) then
                        local hum = pl.Character:FindFirstChildWhichIsA("Humanoid")
                        if hum and hum.Health > 0 then
                            local ok, sDist = isTargetValid(hrp, lpHRP, AimMode, FOVRadius, FOVMode)
                            if ok then
                                local score
                                if isAngleMode then
                                    if TargetPriority == "Nearest" then
                                        score = distSq
                                    elseif TargetPriority == "Low HP" then
                                        score = hum.Health
                                    elseif TargetPriority == "Looking At Me" then
                                        local dir = (myPos - tPos).Unit
                                        score = -hrp.CFrame.LookVector:Dot(dir)
                                    else
                                        score = distSq
                                    end
                                else
                                    score = sDist
                                end

                                if score < bestScore then
                                    bestScore = score
                                    chosen = pl
                                end
                            end
                        end
                    end
                end
            end
        end

        if not chosen and FOVMode == "Tracker" then
            currentTrackedPlayer = nil
        elseif chosen and FOVMode == "Tracker" then
            currentTrackedPlayer = chosen
        end

        return chosen
    end

    local function getClosestNPC(lpHRP)
        LPH_ATTRIBUTES(VM(NONE))
        if not lpHRP then return nil end
        local enemiesFolder = workspace:FindFirstChild("Enemies"); if not enemiesFolder then return nil end

        if FOVMode == "Tracker" and currentTrackedNPC then
            local valid, tHRP = isNPCTrackValid(currentTrackedNPC, lpHRP)
            if valid and tHRP then
                local ok = isTargetValid(tHRP, lpHRP, AimMode, FOVRadius, FOVMode)
                if ok then
                    return currentTrackedNPC
                end
            end
            currentTrackedNPC = nil
        end

        local closest, closestDistSq = nil, _mathHuge
        local myPos = lpHRP.Position
        local maxRangeSq = maxRange * maxRange

        for _, npc in ipairs(enemiesFolder:GetChildren()) do
            if npc:IsA("Model") then
                local hrp = getHRP(npc)
                if hrp then
                    local tPos = hrp.Position
                    local dx = tPos.X - myPos.X
                    local dy = tPos.Y - myPos.Y
                    local dz = tPos.Z - myPos.Z
                    local distSq = dx*dx + dy*dy + dz*dz
                    if distSq <= maxRangeSq and distSq < closestDistSq then
                        local hum = npc:FindFirstChildWhichIsA("Humanoid")
                        if hum and hum.Health > 0 then
                            local ok = isTargetValid(hrp, lpHRP, AimMode, FOVRadius, FOVMode)
                            if ok then
                                closestDistSq = distSq
                                closest = npc
                            end
                        end
                    end
                end
            end
        end
        if FOVMode == "Tracker" then
            currentTrackedNPC = closest
        end
        return closest
    end

    local SoruPredictedPosition = nil
    local function getSoruTarget(lpHRP)
        LPH_ATTRIBUTES(VM(NONE))
        if not lpHRP then return nil end
        local soruRangeSq = SoruAutoAimRange * SoruAutoAimRange
        local myPos = lpHRP.Position

        if SoruFOVType == "Tracker" and SoruCurrentTarget and SoruCurrentTarget.Parent then
            local hum = SoruCurrentTarget.Parent:FindFirstChildWhichIsA("Humanoid")
            if hum and hum.Health > 0 then
                local p1 = SoruCurrentTarget.Position
                local dx = p1.X - myPos.X; local dy = p1.Y - myPos.Y; local dz = p1.Z - myPos.Z
                if (dx*dx + dy*dy + dz*dz) <= soruRangeSq then
                    return SoruCurrentTarget
                end
            end
            SoruCurrentTarget = nil
        end

        local bestHRP = nil
        local bestScore = _mathHuge
        local isAngleMode = (SoruTargetingMode == "360" or SoruTargetingMode == "180")

        for _, pl in ipairs(Players:GetPlayers()) do
            if pl ~= player and pl.Character and pl.Character.Parent then
                local hrp = getHRP(pl.Character)
                if hrp then
                    local tPos = hrp.Position
                    local dx = tPos.X - myPos.X
                    local dy = tPos.Y - myPos.Y
                    local dz = tPos.Z - myPos.Z
                    local distSq = dx*dx + dy*dy + dz*dz
                    if distSq <= soruRangeSq and isEnemy(pl) then
                        local hum = pl.Character:FindFirstChildWhichIsA("Humanoid")
                        if hum and hum.Health > 0 then
                            local ok, sDist = isTargetValid(hrp, lpHRP, SoruTargetingMode, SoruFOVRadius, SoruFOVType)
                            if ok then
                                local score
                                if isAngleMode then
                                    if SoruTargetPriority == "Nearest" then
                                        score = distSq
                                    elseif SoruTargetPriority == "Low HP" then
                                        score = hum.Health
                                    elseif SoruTargetPriority == "Looking At Me" then
                                        local dir = (myPos - tPos).Unit
                                        score = -hrp.CFrame.LookVector:Dot(dir)
                                    else
                                        score = distSq
                                    end
                                else
                                    score = sDist
                                end

                                if score < bestScore then
                                    bestScore = score
                                    bestHRP = hrp
                                end
                            end
                        end
                    end
                end
            end
        end
        return bestHRP
    end

    local function getLiveSoruPosition()
        return SoruPredictedPosition
    end

    local function faceTarget(targetPos)
        if not targetPos then return end
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            local myPos = hrp.Position
            local dx = targetPos.X - myPos.X
            local dz = targetPos.Z - myPos.Z
            if (dx * dx + dz * dz) > 0.01 then
                hrp.CFrame = _CFrameLookAt(myPos, _V3New(targetPos.X, myPos.Y, targetPos.Z))
            end
        end
    end

    local function isMonitoredSkill(tool, key)
        if not tool or not key then return false, nil, nil end
        local name = _stringLower(tool.Name)
        local k = string.upper(tostring(key))

        if _stringFind(name, "dough") and k == "V" then
            return true, "Fruit", "V"
        end
        if (_stringFind(name, "cursed dual katana") or _stringFind(name, "cdk")) and k == "Z" then
            return true, "Sword", "Z"
        end
        if _stringFind(name, "anchor") and k == "Z" then
            return true, "Sword", "Z"
        end

        return false, nil, nil
    end

    local activeSkillHitDebounce = {}
    local function monitorSkillHit(cat, key)
        local debounceKey = cat .. "_" .. key
        local now = _osClock()
        if activeSkillHitDebounce[debounceKey] and (now - activeSkillHitDebounce[debounceKey]) < 0.6 then
            return
        end
        activeSkillHitDebounce[debounceKey] = now

        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChild("Humanoid")
        if not hrp or not hum then return end

        local targetPlayer = _cachedAimPlayer or getClosestplayer(hrp)
        local targetChar = targetPlayer and targetPlayer.Character
        local targetHum = targetChar and targetChar:FindFirstChildWhichIsA("Humanoid")
        local targetHRP = targetChar and getHRP(targetChar)

        if not targetHum and SilentAimNPCsEnabled then
            local npc = _cachedAimNPC or getClosestNPC(hrp)
            targetHum = npc and npc:FindFirstChildWhichIsA("Humanoid")
            targetHRP = npc and getHRP(npc)
        end

        local startHP = targetHum and targetHum.Health or nil
        local hitDetected = false
        local checkStart = _osClock()
        local maxWaitTime = 1.0

        local dmgLabel = player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("Main") and player.PlayerGui.Main:FindFirstChild("DmgCounter") and player.PlayerGui.Main.DmgCounter:FindFirstChild("Text")
        local startDmg = dmgLabel and tonumber(dmgLabel.Text) or 0

        local function onHitConfirmed()
            if hitDetected then return end
            hitDetected = true

            if not HitBlacklistedKeys[cat] then HitBlacklistedKeys[cat] = {} end
            HitBlacklistedKeys[cat][key] = true

            local function resetKey()
                if HitBlacklistedKeys[cat] then
                    HitBlacklistedKeys[cat][key] = false
                end
            end

            local liveChar = player.Character
            local liveHum = liveChar and liveChar:FindFirstChild("Humanoid")
            local playingTrack = nil

            if liveHum then
                for _, t in ipairs(liveHum:GetPlayingAnimationTracks()) do
                    if t.IsPlaying and t.Priority == Enum.AnimationPriority.Action then
                        playingTrack = t
                        break
                    end
                end
                if not playingTrack then
                    for _, t in ipairs(liveHum:GetPlayingAnimationTracks()) do
                        if t.IsPlaying then
                            playingTrack = t
                            break
                        end
                    end
                end
            end

            if playingTrack then
                local conn
                conn = playingTrack.Stopped:Connect(function()
                    if conn then conn:Disconnect(); conn = nil end
                    resetKey()
                end)
                task.delay(2.5, function()
                    if conn then conn:Disconnect(); conn = nil end
                    resetKey()
                end)
            else
                task.delay(1.5, resetKey)
            end
        end

        task.spawn(function()
            while (_osClock() - checkStart) < maxWaitTime and not hitDetected do
                if targetHum and targetHum.Parent and startHP then
                    local currentHP = targetHum.Health
                    if (startHP - currentHP) >= 150 then
                        onHitConfirmed()
                        break
                    end
                end

                if dmgLabel and dmgLabel.Parent then
                    local currentDmg = tonumber(dmgLabel.Text) or 0
                    if (currentDmg - startDmg) >= 250 then
                        onHitConfirmed()
                        break
                    end
                end

                local curChar = player.Character
                local curHRP = curChar and curChar:FindFirstChild("HumanoidRootPart")
                if targetHRP and targetHRP.Parent and curHRP and curHRP.Parent then
                    local p1 = targetHRP.Position; local p2 = curHRP.Position
                    local dx = p1.X - p2.X; local dy = p1.Y - p2.Y; local dz = p1.Z - p2.Z
                    if (dx * dx + dy * dy + dz * dz) < 64 then
                        onHitConfirmed()
                        break
                    end
                end

                task.wait(0.04)
            end
        end)
    end

    local function handleAttackRotation(key)
        if not currentTool then return end
        local toolName = _stringLower(currentTool.Name)
        local isPortal = _stringFind(toolName, "portal")

        if isPortal then
            local lpChar = player.Character
            local lpHRP = lpChar and lpChar:FindFirstChild("HumanoidRootPart")
            if not lpHRP then return end

            local targetplayer = currentTrackedPlayer or (SilentAimPlayersEnabled and _cachedAimPlayer)
            if not targetplayer or not targetplayer.Character or not targetplayer.Character.Parent then
                targetplayer = getClosestplayer(lpHRP)
            end
            local targetHRP = targetplayer and targetplayer.Character and getHRP(targetplayer.Character)
            local targetPos = targetHRP and targetHRP.Position
            if not targetPos and SilentAimNPCsEnabled then
                local npc = currentTrackedNPC or _cachedAimNPC or getClosestNPC(lpHRP)
                targetHRP = npc and getHRP(npc)
                targetPos = targetHRP and targetHRP.Position
            end

            if targetPos and targetHRP then
                faceTarget(targetPos)
                local trackedHRP = targetHRP
                task.spawn(function()
                    local endTime = _osClock() + 0.35
                    while _osClock() < endTime do
                        if not trackedHRP or not trackedHRP.Parent then break end
                        faceTarget(trackedHRP.Position)
                        task.wait(0.04)
                    end
                end)
            end
        end
    end

    local function createTracer()
        if tracerModel then return end
        tracerModel = _Instance("Model", workspace); tracerModel.Name="SilentAimTracer"
        tracerAttachment0 = _Instance("Attachment", tracerModel); tracerAttachment1 = _Instance("Attachment", tracerModel)
        tracerBeam = _Instance("Beam", tracerModel)
        tracerBeam.Attachment0 = tracerAttachment0; tracerBeam.Attachment1 = tracerAttachment1
        tracerBeam.Width0=0.1; tracerBeam.Width1=0.1; tracerBeam.FaceCamera=true
        updateTracerColor()
    end
    local function destroyTracer() if tracerModel then tracerModel:Destroy(); tracerModel=nil; tracerAttachment0=nil; tracerAttachment1=nil; tracerBeam=nil end end
    local function updateTracerColor()
        if not tracerBeam then return end
        local colorMap = { Red=_C3fromRGB(255,0,0), Green=_C3fromRGB(0,255,0), Blue=_C3fromRGB(0,0,255), Yellow=_C3fromRGB(255,255,0), White=_C3fromRGB(255,255,255) }
        local col = colorMap[TracerColor] or _C3fromRGB(255,0,0)
        tracerBeam.Color = ColorSequence.new(col)
    end
    function module:SetTracerEnabled(state) TracerEnabled=state; if state then createTracer() else destroyTracer() end end
    function module:SetTracerColor(color) TracerColor=color; updateTracerColor() end

    local isCurrentToolExcluded = false

    local function isToolExcluded(tool)
        if not tool then return false end
        local name = _stringLower(tool.Name)
        if _stringFind(name, "dragon heart") or _stringFind(name, "dragonheart") or _stringFind(name, "portal") or _stringFind(name, "soru") or _stringFind(name, "flash") then
            return true
        end
        return false
    end

    local function getLiveTargetPosition()
        if isSilentAimPaused or isCurrentToolExcluded then return nil end
        if currentSkillKey and isKeyCurrentlyBlacklisted(currentSkillKey) then return nil end
        if SilentAimPlayersEnabled and _cachedAimPlayer and _cachedAimPlayer.Character then
            local tHRP = getHRP(_cachedAimPlayer.Character)
            if tHRP then
                return (PredictionEnabled and calculateLeadPosition(tHRP)) or tHRP.Position
            end
        end
        if SilentAimNPCsEnabled and _cachedAimNPC and _cachedAimNPC.Parent then
            local npcHRP = getHRP(_cachedAimNPC)
            if npcHRP then
                return (PredictionEnabled and calculateLeadPosition(npcHRP)) or npcHRP.Position
            end
        end
        return PlayersPosition or NPCPosition
    end

    local function shouldOverrideMouseHit()
        if isSilentAimPaused or isCurrentToolExcluded then return false, nil, nil end
        if currentSkillKey and isKeyCurrentlyBlacklisted(currentSkillKey) then return false, nil, nil end
        if (SilentAimPlayersEnabled or SilentAimNPCsEnabled) then
            if SilentAimPlayersEnabled and _cachedAimPlayer and _cachedAimPlayer.Character then
                local tHRP = getHRP(_cachedAimPlayer.Character)
                if tHRP then
                    local livePos = (PredictionEnabled and calculateLeadPosition(tHRP)) or tHRP.Position
                    return true, livePos, tHRP
                end
            end
            if SilentAimNPCsEnabled and _cachedAimNPC and _cachedAimNPC.Parent then
                local npcHRP = getHRP(_cachedAimNPC)
                if npcHRP then
                    local livePos = (PredictionEnabled and calculateLeadPosition(npcHRP)) or npcHRP.Position
                    return true, livePos, npcHRP
                end
            end
            local fallbackPos = PlayersPosition or NPCPosition
            if fallbackPos then return true, fallbackPos, nil end
        end
        return false, nil, nil
    end

    local function installMouseOverride()
        local MouseModuleInstance = RS:FindFirstChild("Mouse")
        if not MouseModuleInstance then return end
        local MouseModule = nil
        pcall(function() MouseModule = require(MouseModuleInstance) end)
        if not MouseModule or typeof(MouseModule) ~= "table" then return end
        local realStore = { Hit = rawget(MouseModule, "Hit"), Target = rawget(MouseModule, "Target") }
        local mmt = getrawmetatable(MouseModule)
        if mmt then setreadonly(mmt, false) else mmt = {}; setmetatable(MouseModule, mmt) end
        rawset(MouseModule, "Hit", nil); rawset(MouseModule, "Target", nil)
        mmt.__index = newcclosure(function(self, key)
            LPH_ATTRIBUTES(VM(NONE))
            if key == "Hit" or key == "Target" then
                local shouldOverride, targetPos, targetPart = shouldOverrideMouseHit()
                if shouldOverride and targetPos then
                    if key == "Hit" then
                        return _CFrameNew(targetPos)
                    end
                    if key == "Target" then
                        return targetPart or realStore.Target
                    end
                end
                return realStore[key]
            end
            return rawget(self, key)
        end)
        mmt.__newindex = newcclosure(function(self, key, value)
            LPH_ATTRIBUTES(VM(NONE))
            if key == "Hit" or key == "Target" then realStore[key] = value else rawset(self, key, value) end
        end)
        setreadonly(mmt, true)
    end
    installMouseOverride()

    local function triggerSkillAction(key)
        local now = _osClock()
        local last = _lastSkillRemoteTrigger[key] or 0
        if (now - last) < 0.35 then
            currentSkillKey = key
            return
        end
        _lastSkillRemoteTrigger[key] = now
        cancelActiveBoost()
        currentSkillKey = key
        task.spawn(function() handleAttackRotation(key) end)
        local isMonitored, cat, k = isMonitoredSkill(currentTool, key)
        if isMonitored then
            task.spawn(function() monitorSkillHit(cat, k) end)
        end
    end

    UserInputService.InputBegan:Connect(function(input, gp)
        if gp then return end
        local keyMap = { [Enum.KeyCode.Z]="Z", [Enum.KeyCode.X]="X", [Enum.KeyCode.C]="C", [Enum.KeyCode.V]="V", [Enum.KeyCode.F]="F" }
        local key = keyMap[input.KeyCode]
        if key then
            triggerSkillAction(key)
        end
    end)

    local function hookMobileButton(btn)
        if btn:GetAttribute("Hooked") then return end; btn:SetAttribute("Hooked", true)
        local key = btn.Name
        if SKILL_KEYS_MAP[key] then
            btn.Activated:Connect(function()
                triggerSkillAction(key)
            end)
        end
    end
    task.spawn(function()
        local pg = player:WaitForChild("PlayerGui", 15)
        if not pg then return end
        local main = pg:WaitForChild("Main", 10)
        if main then
            local skills = main:WaitForChild("Skills",10)
            if skills then
                for _,wf in ipairs(skills:GetChildren()) do if wf:IsA("GuiObject") then for _,b in ipairs(wf:GetChildren()) do if b:IsA("ImageButton") or b:IsA("TextButton") then hookMobileButton(b) end end end end
                skills.ChildAdded:Connect(function(wf) if wf:IsA("GuiObject") then for _,b in ipairs(wf:GetChildren()) do if b:IsA("ImageButton") or b:IsA("TextButton") then hookMobileButton(b) end end end end)
            end
        end
    end)

    local function getSkillKeyFromArgs(args)
        for i = 1, #args do
            local arg = args[i]
            if type(arg) == "string" and SKILL_KEYS_MAP[arg] then return arg end
        end
        return nil
    end

    local function startRenderLoop()
        if renderConnection then return end
        local _lastTargetScan = 0
        local _cachedSoruTarget = nil
        local _lastFovX, _lastFovY, _lastFovR = -1, -1, -1
        local _lastSoruFovX, _lastSoruFovY, _lastSoruFovR = -1, -1, -1

        local function _renderCallback()
            LPH_ATTRIBUTES(VM(NONE))
            if ShowFOVCircle and (AimMode == "FOV" or FOVMode == "Tracker") then
                local center = getFOVCenter(FOVMode)
                if center.X ~= _lastFovX or center.Y ~= _lastFovY or FOVRadius ~= _lastFovR then
                    _lastFovX, _lastFovY, _lastFovR = center.X, center.Y, FOVRadius
                    FOVFrame.Position = _UDim2New(0, center.X, 0, center.Y)
                    FOVFrame.Size = _UDim2New(0, FOVRadius*2, 0, FOVRadius*2)
                end
                FOVFrame.Visible = true
            else
                FOVFrame.Visible = false
            end

            if SoruShowFOVCircle and (SoruTargetingMode == "FOV" or SoruFOVType == "Tracker") then
                local center = getSoruFOVCenter(SoruFOVType)
                if center.X ~= _lastSoruFovX or center.Y ~= _lastSoruFovY or SoruFOVRadius ~= _lastSoruFovR then
                    _lastSoruFovX, _lastSoruFovY, _lastSoruFovR = center.X, center.Y, SoruFOVRadius
                    SoruFOVFrame.Position = _UDim2New(0, center.X, 0, center.Y)
                    SoruFOVFrame.Size = _UDim2New(0, SoruFOVRadius*2, 0, SoruFOVRadius*2)
                end
                SoruFOVFrame.Visible = true
            else
                SoruFOVFrame.Visible = false
            end

            local lpChar = player.Character; if not lpChar then return end
            local lpHRP = lpChar:FindFirstChild("HumanoidRootPart"); if not lpHRP then return end

            local now = _osClock()
            local doScan = (now - _lastTargetScan) >= 0.045

            if SoruAutoAimEnabled then
                if doScan or not _cachedSoruTarget or not _cachedSoruTarget.Parent then
                    _cachedSoruTarget = getSoruTarget(lpHRP)
                end
                if _cachedSoruTarget and _cachedSoruTarget.Parent then
                    SoruCurrentTarget = _cachedSoruTarget
                    SoruPredictedPosition = calculateLeadPosition(_cachedSoruTarget) or _cachedSoruTarget.Position
                else
                    _cachedSoruTarget = nil
                    SoruCurrentTarget = nil
                    SoruPredictedPosition = nil
                end
            else
                _cachedSoruTarget = nil
                SoruCurrentTarget = nil
                SoruPredictedPosition = nil
            end

            if not SilentAimPlayersEnabled and not SilentAimNPCsEnabled then
                if TracerEnabled and tracerBeam then tracerBeam.Enabled=false end
                PlayersPosition = nil; NPCPosition = nil
                currentTrackedPlayer = nil; currentTrackedNPC = nil
                _cachedAimPlayer = nil; _cachedAimNPC = nil
                return
            end

            if SilentAimPlayersEnabled then
                if doScan or not _cachedAimPlayer or not _cachedAimPlayer.Character or not _cachedAimPlayer.Character.Parent then
                    _cachedAimPlayer = getClosestplayer(lpHRP)
                end
                if _cachedAimPlayer and _cachedAimPlayer.Character then
                    local tHRP = getHRP(_cachedAimPlayer.Character)
                    if tHRP then
                        PlayersPosition = calculateLeadPosition(tHRP) or tHRP.Position
                    else
                        PlayersPosition = nil
                        _cachedAimPlayer = nil
                    end
                else
                    PlayersPosition = nil
                    _cachedAimPlayer = nil
                end
            else
                PlayersPosition = nil
                _cachedAimPlayer = nil
            end

            if SilentAimNPCsEnabled then
                if doScan or not _cachedAimNPC or not _cachedAimNPC.Parent then
                    _cachedAimNPC = getClosestNPC(lpHRP)
                end
                if _cachedAimNPC and _cachedAimNPC.Parent then
                    local npcHRP = getHRP(_cachedAimNPC)
                    if npcHRP then
                        NPCPosition = calculateLeadPosition(npcHRP) or npcHRP.Position
                    else
                        NPCPosition = nil
                        _cachedAimNPC = nil
                    end
                else
                    NPCPosition = nil
                    _cachedAimNPC = nil
                end
            else
                NPCPosition = nil
                _cachedAimNPC = nil
            end

            if doScan then
                _lastTargetScan = now
            end

            if TracerEnabled and tracerBeam and tracerAttachment0 and tracerAttachment1 then
                local targetPos = PlayersPosition or NPCPosition
                if lpHRP and targetPos then
                    tracerAttachment0.WorldPosition=lpHRP.Position
                    tracerAttachment1.WorldPosition=targetPos
                    tracerBeam.Enabled=true
                else
                    tracerBeam.Enabled=false
                end
            end
        end
        renderConnection = RunService.RenderStepped:Connect(_renderCallback)
    end

    local function stopRenderLoop()
        if renderConnection then renderConnection:Disconnect(); renderConnection = nil end
        FOVFrame.Visible=false; SoruFOVFrame.Visible=false; destroyTracer()
        PlayersPosition = nil; NPCPosition = nil
        _cachedAimPlayer = nil; _cachedAimNPC = nil
        SoruCurrentTarget = nil; SoruPredictedPosition = nil
        currentTrackedPlayer = nil; currentTrackedNPC = nil
    end

    local Mouse = player:GetMouse()
    spawn(function()
        local mt = getrawmetatable(game); if not mt then return end
        local oldNamecall = mt.__namecall; local oldIndex = mt.__index
        setreadonly(mt, false)

        local _cachedMouseHitCFrame = nil
        local _cachedMouseHitPos = nil
        local _cachedMouseHitTime = 0

        local _cachedSoruHitCFrame = nil
        local _cachedSoruHitPos = nil

        mt.__namecall = newcclosure(function(self, ...)
            LPH_ATTRIBUTES(VM(NONE))
            local Method = getnamecallmethod()
            if Method ~= "FireServer" and Method ~= "InvokeServer" then
                return oldNamecall(self, ...)
            end

            local arg1 = _select(1, ...)
            if arg1 == "TAP" then return oldNamecall(self, ...) end

            local args = {...}
            local isBlink = (args[1] == "Blink" or args[2] == "Blink" or (SoruAutoAimEnabled and typeof(self) == "Instance" and self.Name:find("Blink")))
            if isBlink then
                if SoruAutoAimEnabled then
                    local livePos = getLiveSoruPosition() or SoruPredictedPosition
                    if livePos then
                        for i, arg in ipairs(args) do
                            if typeof(arg) == "Vector3" then
                                args[i] = livePos
                            end
                        end
                        return oldNamecall(self, _unpack(args))
                    end
                end
                return oldNamecall(self, ...)
            end

            local skillKey = getSkillKeyFromArgs(args)
            if skillKey then
                triggerSkillAction(skillKey)
            end

            local skip = isSilentAimPaused
            if skillKey and isKeyCurrentlyBlacklisted(skillKey) then
                skip = true
            elseif not skillKey and currentSkillKey and isKeyCurrentlyBlacklisted(currentSkillKey) then
                skip = true
            end

            if not skip and (SilentAimPlayersEnabled or SilentAimNPCsEnabled) then
                local targetPos = getLiveTargetPosition() or PlayersPosition or NPCPosition
                if targetPos then
                    if Method == "FireServer" then
                        if typeof(args[1]) == "Vector3" then
                            args[1] = targetPos
                            return oldNamecall(self, _unpack(args))
                        elseif typeof(args[2]) == "Vector3" then
                            args[2] = targetPos
                            return oldNamecall(self, _unpack(args))
                        end
                    elseif Method == "InvokeServer" and currentTool and currentTool.Name == "Buddy Sword" then
                        if type(args[1]) == "string" and _tableFind(Skills, args[1]) then
                            args[2] = targetPos
                            return oldNamecall(self, _unpack(args))
                        end
                    end
                end
            end

            return oldNamecall(self, ...)
        end)

        mt.__index = newcclosure(function(t, k)
            LPH_ATTRIBUTES(VM(NONE))
            if k ~= "Hit" and k ~= "Target" then
                return oldIndex(t, k)
            end

            if t == Mouse then
                if SoruAutoAimEnabled and SoruPredictedPosition then
                    if k == "Hit" then
                        if _cachedSoruHitPos ~= SoruPredictedPosition then
                            _cachedSoruHitPos = SoruPredictedPosition
                            _cachedSoruHitCFrame = _CFrameNew(SoruPredictedPosition)
                        end
                        return _cachedSoruHitCFrame
                    end
                    if k == "Target" then return nil end
                end

                local shouldOverride, targetPos, targetPart = shouldOverrideMouseHit()
                if shouldOverride and targetPos then
                    if k == "Hit" then
                        return _CFrameNew(targetPos)
                    end
                    if k == "Target" then
                        return targetPart or oldIndex(t, k)
                    end
                end
            end
            return oldIndex(t, k)
        end)

        setreadonly(mt, true)
    end)

    local function onCharacterAdded(char)
        clearConnections()
        local function onToolEquipped(tool)
            currentTool = tool
            currentToolCategory = getToolCategory(tool)
            currentSkillKey = nil
            isCurrentToolExcluded = isToolExcluded(tool)
        end

        local function onToolUnequipped()
            currentTool = nil
            currentSkillKey = nil
            isCurrentToolExcluded = false
        end

        local hum = char:WaitForChild("Humanoid", 10)
        if hum then
            _tableInsert(characterConnections, hum.AnimationPlayed:Connect(function(track)
                local anim = track.Animation
                local id = anim and tostring(anim.AnimationId):match("%d+")
                local animName = _stringLower(anim and anim.Name or "")
                if bunnyHopEnabled and (_stringFind(animName, "dash") or _stringFind(animName, "flashstep") or id == "17555632156" or id == "1846164274" or id == "1846163351") then
                    task.spawn(function()
                        task.wait(0.05)
                        if hum and hum.FloorMaterial ~= Enum.Material.Air then
                            hum:ChangeState(Enum.HumanoidStateType.Jumping)
                        end
                    end)
                end
            end))
        end
        for _,child in ipairs(char:GetChildren()) do
            if child:IsA("Tool") then
                onToolEquipped(child)
                _tableInsert(characterConnections, child.AncestryChanged:Connect(function(_,p) if not p then onToolUnequipped() end end))
            end
        end
        _tableInsert(characterConnections, char.ChildAdded:Connect(function(child)
            if child:IsA("Tool") then
                onToolEquipped(child)
                _tableInsert(characterConnections, child.AncestryChanged:Connect(function(_,p) if not p then onToolUnequipped() end end))
            end
        end))
        _tableInsert(characterConnections, char.ChildRemoved:Connect(function(child)
            if child == currentTool then
                onToolUnequipped()
            end
        end))
    end
    player.CharacterAdded:Connect(onCharacterAdded)
    if player.Character then onCharacterAdded(player.Character) end

    local UserWantsplayerAim, UserWantsNPCAim = false, false
    function module:Pause() isSilentAimPaused = true end
    function module:Restore() isSilentAimPaused = false end
    function module:IsPaused() return isSilentAimPaused end
    function module:SetZSkillorM1(state) ZSkillorM1=state end
    function module:SetPrediction(state) PredictionEnabled = state == true end
    function module:SetPredictionMode(mode) PredictionMode = mode or "Current" end
    function module:SetPredictionAmount(amt) PredictionAmount = type(amt) == "number" and amt or 0 end
    function module:SetPredictionMaxOffset(offset) PredictionMaxOffset = type(offset) == "number" and offset or 0 end
    function module:SetPredictionDampenY(state) PredictionDampenY = state == true end
    function module:SetPredictionStunCheck(state) PredictionStunCheck = state == true end
    function module:SetDistanceLimit(num) if type(num)=="number" then maxRange=num end end
    function module:SetSelectedPlayer(playerName) if not playerName or playerName=="" then Selectedplayer=nil return end; Selectedplayer=Players:FindFirstChild(playerName) end
    local function checkLoopState()
        if SilentAimPlayersEnabled or SilentAimNPCsEnabled or SoruAutoAimEnabled then
            startRenderLoop()
        else
            stopRenderLoop()
        end
    end

    function module:SetPlayerSilentAim(state)
        UserWantsplayerAim = state
        SilentAimPlayersEnabled = state
        if state then isSilentAimPaused = false end
        if not state then
            PlayersPosition = nil
            if not SilentAimNPCsEnabled and TracerEnabled and tracerBeam then tracerBeam.Enabled = false end
        end
        checkLoopState()
    end
    function module:SetNPCSilentAim(state)
        UserWantsNPCAim = state
        SilentAimNPCsEnabled = state
        if state then isSilentAimPaused = false end
        if not state then
            NPCPosition = nil
            if not SilentAimPlayersEnabled and TracerEnabled and tracerBeam then tracerBeam.Enabled = false end
        end
        checkLoopState()
    end
    function module:SetBlacklistKey(cat,key,state) if BlacklistedKeys[cat] and BlacklistedKeys[cat][key]~=nil then BlacklistedKeys[cat][key]=state end end
    function module:IsKeyBlacklisted(cat,key)
        if HitBlacklistedKeys[cat] and HitBlacklistedKeys[cat][key] == true then return true end
        return BlacklistedKeys[cat] and BlacklistedKeys[cat][key] or false
    end
    function module:SetAimMode(mode) AimMode=mode end
    function module:SetTargetPriority(prio) TargetPriority=prio end
    function module:SetShowFOVCircle(state) ShowFOVCircle=state; if not state then FOVFrame.Visible=false end end
    function module:SetFOVRadius(num) FOVRadius=num end
    function module:SetFOVMode(mode) FOVMode=mode end
    function module:SetFOVColor(color) FOVColor=color; if UIStroke then UIStroke.Color=color end end
    function module:SetSoruAutoAim(state)
        SoruAutoAimEnabled = state
        if not state then
            SoruCurrentTarget = nil
            SoruPredictedPosition = nil
            if SoruFOVFrame then SoruFOVFrame.Visible = false end
        end
        checkLoopState()
    end
    function module:SetSoruRange(r) SoruAutoAimRange=r end
    function module:SetSoruAimMode(mode) SoruTargetingMode=mode end
    function module:SetSoruFOVType(mode) SoruFOVType=mode end
    function module:SetSoruFOVRadius(r) SoruFOVRadius=r end
    function module:SetSoruPriority(p) SoruTargetPriority=p end
    function module:SetSoruShowFOVCircle(state) SoruShowFOVCircle=state; if not state and SoruFOVFrame then SoruFOVFrame.Visible=false end end
    function module:GetTargetPos() return PlayersPosition or NPCPosition end

    return module
end)()

DesyncSanguine = (function()
    local module = {}
    local enabled = false
    local isExecuting = false
    local lastTrigger = 0

    local config = {
        Cooldown = 0.8,
        SanguineAnimId = "rbxassetid://13804825021",
        LeapDistance = 32,
        LeapVelocity = 1000,
        ResidualSpeed = 25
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

        local currentCam = workspace.CurrentCamera or camera
        local camLook = currentCam and currentCam.CFrame.LookVector or root.CFrame.LookVector
        local verticalOffset = _mathClamp(camLook.Y * 0.15, -0.1, 0.2)
        local dir = (camLook + _V3New(0, verticalOffset, 0)).Unit

        local startPos = root.Position
        local endPos = startPos + dir * config.LeapDistance

        local WorldOrigin = workspace:FindFirstChild("_WorldOrigin")
        local ignoreList = {}
        local chars = workspace:FindFirstChild("Characters")
        local enemies = workspace:FindFirstChild("Enemies")
        if chars then _tableInsert(ignoreList, chars) end
        if enemies then _tableInsert(ignoreList, enemies) end
        if WorldOrigin then _tableInsert(ignoreList, WorldOrigin) end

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

        root.CFrame = _CFrameLookAt(endPos + exitLook * 0.5, endPos + exitLook * 2)

        if utilMod and utilMod.BodyMover then
            pcall(function()
                utilMod.BodyMover.new(char):Create("BodyVelocity", {
                    Duration = 0.15,
                    Priority = 2,
                    Velocity = dir * config.LeapVelocity
                })
            end)
        else
            local bv = _Instance("BodyVelocity")
            bv.MaxForce = _V3New(1e6, 1e6, 1e6)
            bv.Velocity = dir * config.LeapVelocity
            bv.Parent = root
            cloneref(game:GetService("Debris")):AddItem(bv, 0.15)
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
                    if not isExecuting and (tick() - lastTrigger > config.Cooldown) then
                        isExecuting = true
                        lastTrigger = tick()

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
        enabled = state
        if not state then
            isExecuting = false
        end
    end

    function module:SetCooldown(val) config.Cooldown = val end
    function module:SetLeapDistance(val) config.LeapDistance = val end
    function module:SetLeapVelocity(val) config.LeapVelocity = val end
    function module:SetResidualSpeed(val) config.ResidualSpeed = val end

    function module:Execute()
        if not isExecuting and (tick() - lastTrigger > config.Cooldown) then
            isExecuting = true
            lastTrigger = tick()
            executeNativePortalM1()
            task.delay(config.Cooldown, function()
                isExecuting = false
            end)
        end
    end

    return module
end)()

MacroTab = Tabs.Macro
MacroLeft = MacroTab:CreateSection("Automation", "rbxassetid://10734950309", "Left")
MacroLeft:AddToggle({ Name="Enable AHK Soru", Flag="AHKSoru", Default=false, Callback=function(v) if v then LoadAHKsoru() else UnloadAHKsoru() end end })
MacroLeft:AddToggle({ Name="Enable AHK Combo", Flag="AHKCombo", Default=false, Callback=function(v) if v then LoadAHKComboScript() else UnloadAHKComboScript() end end })

DesyncSangGroup = MacroTab:CreateSection("Desync Sanguine", "rbxassetid://10709790948", "Left")
DesyncSangGroup:AddToggle({ Name="Enable Desync Sanguine", Flag="DesyncSangToggle", Default=false, Callback=function(v) DesyncSanguine:SetEnabled(v) end })

SoruGroup = MacroTab:CreateSection("Soru Auto Aim", "rbxassetid://10734975692", "Right")
SoruGroup:AddToggle({ Name="Enable Soru Auto Aim", Flag="SoruToggle", Default=false, Callback=function(v) SilentAimModule:SetSoruAutoAim(v) end })
SoruGroup:AddDropdown({ Name="Aim Mode", Flag="SoruAimMode", Options={"360","180","FOV"}, Default="360", Callback=function(v) SilentAimModule:SetSoruAimMode(v) end })
SoruGroup:AddDropdown({ Name="FOV Type", Flag="SoruFOVType", Options={"V1","V2","Tracker"}, Default="V1", Callback=function(v) SilentAimModule:SetSoruFOVType(v) end })
SoruGroup:AddDropdown({ Name="Target Priority", Flag="SoruPriority", Options={"Nearest","Low HP","Looking At Me"}, Default="Nearest", Callback=function(v) SilentAimModule:SetSoruPriority(v) end })
SoruGroup:AddSlider({ Name="FOV Radius", Flag="SoruFOVRadius", Default=100, Min=10, Max=800, Suffix="px", Callback=function(v) SilentAimModule:SetSoruFOVRadius(v) end })
SoruGroup:AddSlider({ Name="Max Range", Flag="SoruRange", Default=300, Min=50, Max=500, Suffix=" studs", Callback=function(v) SilentAimModule:SetSoruRange(v) end })
SoruGroup:AddToggle({ Name="Show FOV Circle", Flag="SoruShowFOV", Default=false, Callback=function(v) SilentAimModule:SetSoruShowFOVCircle(v) end })

GlitchTab = Tabs.Glitch

SanguineGroup = GlitchTab:CreateSection("Sanguine Z Extender", "rbxassetid://10709790948", "Left")
SanguineGroup:AddToggle({ Name="Enable Sanguine Extender", Flag="SanguineToggle", Default=false, Callback=function(v) Extenders.Sanguine.Enabled=v; multiEnabled=v; if not v then cancelExtension=true; isExtending=false end end })
SanguineGroup:AddSlider({ Name="Distance", Flag="SanguineDistance", Default=120, Min=20, Max=1000, Suffix=" studs", Callback=function(v) Extenders.Sanguine.Distance=v; multiDistance=v end })

DTalonGroup = GlitchTab:CreateSection("DTalon Z Extender", "rbxassetid://10709790948", "Left")
DTalonGroup:AddToggle({ Name="Enable DTalon Extender", Flag="DTalonToggle", Default=false, Callback=function(v) Extenders.DTalon.Enabled=v; dtalonEnabled=v; if not v then cancelExtension=true; isExtending=false end end })
DTalonGroup:AddSlider({ Name="Distance", Flag="DTalonDistance", Default=120, Min=20, Max=1000, Suffix=" studs", Callback=function(v) Extenders.DTalon.Distance=v; dtalonDistance=v end })

DiamondGroup = GlitchTab:CreateSection("Diamond Extender", "rbxassetid://10709790948", "Right")
DiamondGroup:AddToggle({ Name="Enable Diamond Extender", Flag="DiamondToggle", Default=false, Callback=function(v) Extenders.Diamond.Enabled=v; diamondEnabled=v; if not v then cancelActiveBoost() end end })
DiamondGroup:AddSlider({ Name="Distance", Flag="DiamondDistance", Default=120, Min=20, Max=1000, Suffix=" studs", Callback=function(v) Extenders.Diamond.Distance=v; diamondDistance=v end })

EClawGroup = GlitchTab:CreateSection("EClaw X Extender", "rbxassetid://10709790948", "Right")
EClawGroup:AddToggle({ Name="Enable EClaw Extender", Flag="EClawToggle", Default=false, Callback=function(v) Extenders.EClaw.Enabled=v; eclawEnabled=v; if not v then cancelExtension=true; isExtending=false end end })
EClawGroup:AddSlider({ Name="Distance", Flag="EClawDistance", Default=120, Min=20, Max=1000, Suffix=" studs", Callback=function(v) Extenders.EClaw.Distance=v; eclawDistance=v end })

MoveTab = Tabs.Movement
MoveGroup = MoveTab:CreateSection("Player Movement", "rbxassetid://10734950309", "Left")
MoveGroup:AddToggle({ Name="Bunny Hop", Flag="BunnyHopToggle", Default=false, Callback=function(v) bunnyHopEnabled=v end })

SuperJumpGroup = MoveTab:CreateSection("Super Jump", "rbxassetid://10734950309", "Left")
SuperJumpGroup:AddToggle({ Name="Enable Super Jump", Flag="SuperJumpToggle", Default=false, Callback=function(v) superJumpEnabled=v; updateSuperJumpState(); if not v then resetSuperJumpToNormal(); if superJumpButton then destroySuperJumpButton() end end end })
SuperJumpGroup:AddDropdown({ Name="Super Jump Mode", Flag="SuperJumpMode", Options={"V1","V2","V3"}, Default="V1", Callback=function(v) superJumpMode=v; updateSuperJumpState() end })
SuperJumpGroup:AddSlider({ Name="Jump Power", Flag="SuperJumpPower", Default=150, Min=50, Max=500, Callback=function(v) superJumpPower=v; if superJumpEnabled and superJumpMode=="V1" then applySuperJumpV1() end end })

dashLengthAttrConn = nil
dashLengthCharAddedConn = nil

function applyDashLengthToChar(char)
    if not char then return end
    if dashLengthAttrConn then dashLengthAttrConn:Disconnect(); dashLengthAttrConn = nil end
    char:SetAttribute("DashLength", dashLengthValue)
    char:SetAttribute("DashLengthAir", dashLengthValue)
    dashLengthAttrConn = char:GetAttributeChangedSignal("DashLength"):Connect(function()
        if dashLengthEnabled and char:GetAttribute("DashLength") ~= dashLengthValue then
            char:SetAttribute("DashLength", dashLengthValue)
            char:SetAttribute("DashLengthAir", dashLengthValue)
        end
    end)
end

DashLengthGroup = MoveTab:CreateSection("Dash Length", "rbxassetid://10734950309", "Right")
DashLengthGroup:AddToggle({ Name="Enable Dash Length", Flag="DashToggle", Default=false, Callback=function(v)
    dashLengthEnabled = v
    if v then
        if dashLengthConnection then pcall(function() task.cancel(dashLengthConnection) end); dashLengthConnection = nil end
        applyDashLengthToChar(lp.Character)
        if not dashLengthCharAddedConn then
            dashLengthCharAddedConn = lp.CharacterAdded:Connect(function(char)
                task.wait(0.2)
                if dashLengthEnabled then applyDashLengthToChar(char) end
            end)
        end
    else
        if dashLengthConnection then pcall(function() task.cancel(dashLengthConnection) end); dashLengthConnection = nil end
        if dashLengthAttrConn then dashLengthAttrConn:Disconnect(); dashLengthAttrConn = nil end
        if dashLengthCharAddedConn then dashLengthCharAddedConn:Disconnect(); dashLengthCharAddedConn = nil end
        if lp.Character then lp.Character:SetAttribute("DashLength", 1); lp.Character:SetAttribute("DashLengthAir", 1) end
    end
end })
DashLengthGroup:AddSlider({ Name="Dash Distance", Flag="DashLengthValue", Default=1, Min=1, Max=300, Callback=function(v)
    dashLengthValue = v
    if dashLengthEnabled and lp.Character then
        lp.Character:SetAttribute("DashLength", dashLengthValue)
        lp.Character:SetAttribute("DashLengthAir", dashLengthValue)
    end
end })

SpeedGroup = MoveTab:CreateSection("Speed Hack", "rbxassetid://10734950309", "Left")
SpeedGroup:AddToggle({ Name="Enable Speed Hack", Flag="SpeedHackToggle", Default=false, Callback=function(v)
    v = (v and true) or false
    speedSettings.speedActive = v
    if v then
        StartSpeedHack()
        CreateSpeedMiniToggle()
        if speedMini then speedMini.Update(true) end
    else
        StopSpeedHack()
        DestroySpeedMiniToggle()
    end
end })
SpeedGroup:AddDropdown({ Name="Speed Mode", Flag="SpeedMode", Options={"WalkSpeed","CFrame","Velocity","TP-Flash","AnimSpeed"}, Default="WalkSpeed", Callback=function(v) speedSettings.mode=v end })
SpeedGroup:AddSlider({ Name="Speed Value", Flag="SpeedHackValue", Default=50, Min=16, Max=500, Callback=function(v) speedSettings.speedValue=v end })

FlyGroup = MoveTab:CreateSection("Fly", "rbxassetid://10734950309", "Right")
FlyGroup:AddToggle({ Name="Toggle Fly", Flag="FlyToggle", Default=false, Keybind="R", Callback=function(v)
    v = (v and true) or false
    flySettings.flyActive = v
    if v then
        StartFly()
        CreateFlyMiniToggle()
        if flyMini then flyMini.Update(true) end
    else
        StopFly()
        DestroyFlyMiniToggle()
    end
end })
FlyGroup:AddDropdown({ Name="Fly Mode", Flag="FlyMode", Options={"CFrame","Velocity","Swim","TP-Fast","Float","Tween"}, Default="CFrame", Callback=function(v) flySettings.mode=v; if flySettings.flyActive then StopFly(); StartFly() end end })
FlyGroup:AddSlider({ Name="Speed", Flag="FlySpeed", Default=50, Min=10, Max=500, Callback=function(v) flySettings.speed=v end })
FlyGroup:AddToggle({ Name="NoClip", Flag="NoClipToggle", Default=false, Callback=function(v) flySettings.noclipActive=v; if v then StartNoClip() else StopNoClip() end end })

DashGlitchGroup = MoveTab:CreateSection("Skull Guitar Dash", "rbxassetid://10734950309", "Right")
DashGlitchGroup:AddToggle({ Name="Enable Dash Glitch", Flag="DashGlitchToggle", Default=false, Callback=function(v) DashGlitch:SetEnabled(v) end })
DashGlitchGroup:AddDropdown({ Name="Version", Flag="DashGlitchVersion", Options={"V1 (Auto)","V2 (Manual Tap)"}, Default="V1 (Auto)", Callback=function(v)
    local ver = v:match("^(%w+)")
    DashGlitch:SetVersion(ver)
end })
DashGlitchGroup:AddSlider({ Name="Cooldown", Flag="DashGlitchCooldown", Default=1.5, Min=0.2, Max=5.0, Decimals=1, Suffix="s", Callback=function(v) DashGlitch:SetCooldown(v) end })
DashGlitchGroup:AddSlider({ Name="Dash Length", Flag="DashGlitchDashLength", Default=190, Min=10, Max=500, Callback=function(v) DashGlitch:SetDashLength(v) end })
DashGlitchGroup:AddSlider({ Name="Propulsion", Flag="DashGlitchSpeedBoost", Default=350, Min=50, Max=1000, Callback=function(v) DashGlitch:SetSpeedBoost(v) end })
DashGlitchGroup:AddSlider({ Name="Air Speed", Flag="DashGlitchAirSpeed", Default=400, Min=50, Max=1000, Callback=function(v) DashGlitch:SetAirWalkSpeed(v) end })

lp.CharacterAdded:Connect(function(char) if dashLengthEnabled then task.wait(0.1); char:SetAttribute("DashLength", dashLengthValue); char:SetAttribute("DashLengthAir", dashLengthValue) end end)

VisualsTab = Tabs.Visuals
ESPGroup = VisualsTab:CreateSection("ESP Features", "rbxassetid://10723346959", "Left")
ESPColorGroup = VisualsTab:CreateSection("ESP Colors", "rbxassetid://10723346959", "Left")

ESPGroup:AddToggle({ Name="Enable ESP", Flag="ESPToggle", Default=false, Callback=function(v)
    v = (v and true) or false
    if ESPModule and ESPModule.SetESPEnabled then
        ESPModule:SetESPEnabled(v)
    end
    if v then
        CreateESPMiniToggle()
        if espMini then espMini.Update(true) end
    else
        DestroyESPMiniToggle()
    end
end })
ESPGroup:AddToggle({ Name="Show 2D Box", Flag="ShowBox", Default=true, Callback=function(v) ESPModule:SetShowBox(v) end })
ESPGroup:AddDropdown({ Name="Box Style", Flag="BoxStyle", Options={"Corner","Full"}, Default="Corner", Callback=function(v) ESPModule:SetBoxType(v) end })
ESPGroup:AddToggle({ Name="Show Skeleton", Flag="ShowSkeleton", Default=true, Callback=function(v) ESPModule:SetShowSkeleton(v) end })
ESPGroup:AddToggle({ Name="Show Health Bar", Flag="ShowHealth", Default=true, Callback=function(v) ESPModule:SetShowHealth(v) end })
ESPGroup:AddToggle({ Name="Show Username", Flag="ShowName", Default=true, Callback=function(v) ESPModule:SetShowName(v) end })
ESPGroup:AddToggle({ Name="Show Bounty / Honor", Flag="ShowBounty", Default=true, Callback=function(v) ESPModule:SetShowBounty(v) end })
ESPGroup:AddToggle({ Name="Show Equipped Tool", Flag="ShowTool", Default=true, Callback=function(v) ESPModule:SetShowTool(v) end })
ESPGroup:AddToggle({ Name="Show Distance", Flag="ShowDistance", Default=true, Callback=function(v) ESPModule:SetShowDistance(v) end })
ESPGroup:AddToggle({ Name="Show All Players", Flag="ShowAllPlayers", Default=true, Callback=function(v) ESPModule:SetShowAllPlayers(v) end })

ESPColorGroup:AddColorPicker({ Name="Box Color", Flag="ESPBoxColor", Default=_C3fromRGB(165, 95, 255), Callback=function(v) ESPModule:SetBoxColor(v) end })
ESPColorGroup:AddColorPicker({ Name="Skeleton Color", Flag="ESPSkeletonColor", Default=_C3fromRGB(245, 245, 250), Callback=function(v) ESPModule:SetSkeletonColor(v) end })
ESPColorGroup:AddColorPicker({ Name="Text Color", Flag="ESPTextColor", Default=_C3fromRGB(245, 245, 250), Callback=function(v) ESPModule:SetTextColor(v) end })

HeadlessGroup = VisualsTab:CreateSection("Fake Headless", "rbxassetid://10723346959", "Right")
HeadlessGroup:AddDropdown({ Name="Version", Flag="HeadlessVersion", Options={"V1","V2"}, Default="V1", Callback=function(v) fakeHeadlessVersion=v; if fakeHeadlessEnabled then removeFakeHeadless(); applyFakeHeadless() end end })
HeadlessGroup:AddToggle({ Name="Enable Fake Headless", Flag="HeadlessToggle", Default=false, Callback=function(v) fakeHeadlessEnabled=v; if v then applyFakeHeadless() else removeFakeHeadless() end end })

KorbloxGroup = VisualsTab:CreateSection("Fake Korblox", "rbxassetid://10723346959", "Right")
KorbloxGroup:AddDropdown({ Name="Version", Flag="KorbloxVersion", Options={"V1","V2"}, Default="V1", Callback=function(v) fakeKorbloxVersion=v; if fakeKorbloxEnabled then removeFakeKorblox(); applyFakeKorblox() end end })
KorbloxGroup:AddToggle({ Name="Enable Fake Korblox", Flag="KorbloxToggle", Default=false, Callback=function(v) fakeKorbloxEnabled=v; if v then applyFakeKorblox() else removeFakeKorblox() end end })

StretchedGroup = VisualsTab:CreateSection("Stretched Screen", "rbxassetid://10723346959", "Right")

StretchedGroup:AddToggle({
    Name = "Enable Stretched Screen",
    Flag = "StretchedToggle",
    Default = false,
    Keybind = "F4",
    Callback = function(v)
        v = (v and true) or false
        if StretchedModule and StretchedModule.SetEnabled then
            StretchedModule:SetEnabled(v)
        end
        if v then
            CreateStretchedMiniToggle()
            if stretchedMini then stretchedMini.Update(true) end
        else
            DestroyStretchedMiniToggle()
        end
    end
})

StretchedGroup:AddSlider({
    Name = "Stretch Ratio",
    Flag = "StretchedRatio",
    Default = 0.75,
    Min = 0.40,
    Max = 1.20,
    Decimals = 2,
    Suffix = "x",
    Callback = function(v)
        StretchedModule:SetResolution(v)
    end
})

StretchedGroup:AddToggle({
    Name = "Custom FOV",
    Flag = "StretchedApplyFOV",
    Default = true,
    Callback = function(v)
        StretchedModule:SetApplyFOV(v)
    end
})

StretchedGroup:AddSlider({
    Name = "Field Of View (FOV)",
    Flag = "StretchedFOV",
    Default = 80,
    Min = 60,
    Max = 120,
    Decimals = 0,
    Suffix = "°",
    Callback = function(v)
        StretchedModule:SetFOV(v)
    end
})

MiscTab = Tabs.Misc
FontChangerGroup = MiscTab:CreateSection("Font Changer", "rbxassetid://10734943777", "Left")
fontList = {}
for _,v in Enum.Font:GetEnumItems() do _tableInsert(fontList, tostring(v):split(".")[3]) end
function getCustomFonts()
    local list = {"None"}
    if listfiles and isfolder and isfolder("NamelessConfigs/Fonts") then
        for _,v in ipairs(listfiles("NamelessConfigs/Fonts")) do
            local filename = v:match("([^/\\]+)$")
            if filename:lower():find("%.ttf") or filename:lower():find("%.otf") then _tableInsert(list, filename) end
        end
    end
    return list
end
FontChangerGroup:AddDropdown({ Name="Font Style", Flag="FontStyle", Options=fontList, Default="GothamSsm", Callback=function(v) fontPreset=v; if fontChangerEnabled then disableFonts(); enableFonts() end end })
FontChangerGroup:AddDropdown({ Name="Custom Font (.ttf)", Flag="CustomFontFile", Options=getCustomFonts(), Default="None", Callback=function(val) loadCustomFont(val); if fontChangerEnabled then disableFonts(); enableFonts() end end })
FontChangerGroup:AddToggle({ Name="Enable Font Changer", Flag="FontChangerToggle", Default=false, Callback=function(v) fontChangerEnabled=v; if v then enableFonts() else disableFonts() end end })

AntiMoverGroup = MiscTab:CreateSection("Anti Mover", "rbxassetid://10734943777", "Right")
AntiMoverGroup:AddToggle({ Name="Enable Anti Mover", Flag="AntiMoverToggle", Default=false, Callback=function(v)
    antiMoverEnabled=v
    if v then
        local function add(char) if not char:FindFirstChild("AntiMover") then _Instance("Folder", char).Name="AntiMover" end end
        if lp.Character then add(lp.Character) end
        antiMoverConnection = lp.CharacterAdded:Connect(add)
    else
        if antiMoverConnection then antiMoverConnection:Disconnect(); antiMoverConnection=nil end
        if lp.Character and lp.Character:FindFirstChild("AntiMover") then lp.Character.AntiMover:Destroy() end
    end
end })

UnbreakableGroup = MiscTab:CreateSection("Unbreakable", "rbxassetid://10734943777", "Right")
unbreakableCharConn = nil
unbreakableAttrConn = nil

function applyUnbreakableToChar(char)
    if not char then return end
    if unbreakableAttrConn then unbreakableAttrConn:Disconnect(); unbreakableAttrConn = nil end
    char:SetAttribute("UnbreakableAll", true)
    unbreakableAttrConn = char:GetAttributeChangedSignal("UnbreakableAll"):Connect(function()
        if unbreakableEnabled and char:GetAttribute("UnbreakableAll") ~= true then
            char:SetAttribute("UnbreakableAll", true)
        end
    end)
end

UnbreakableGroup:AddToggle({ Name="Enable Unbreakable", Flag="UnbreakableToggle", Default=false, Callback=function(v)
    unbreakableEnabled = v
    if v then
        if unbreakableConnection then pcall(function() task.cancel(unbreakableConnection) end); unbreakableConnection = nil end
        applyUnbreakableToChar(lp.Character)
        if not unbreakableCharConn then
            unbreakableCharConn = lp.CharacterAdded:Connect(function(char)
                task.wait(0.2)
                if unbreakableEnabled then applyUnbreakableToChar(char) end
            end)
        end
    else
        if unbreakableConnection then pcall(function() task.cancel(unbreakableConnection) end); unbreakableConnection = nil end
        if unbreakableCharConn then unbreakableCharConn:Disconnect(); unbreakableCharConn = nil end
        if unbreakableAttrConn then unbreakableAttrConn:Disconnect(); unbreakableAttrConn = nil end
        if lp.Character then lp.Character:SetAttribute("UnbreakableAll", false) end
    end
end })

NoGFXGroup = MiscTab:CreateSection("No GFX & Angel V4", "rbxassetid://10734943777", "Right")
NoGFXGroup:AddDropdown({ Name="No GFX Mode", Flag="NoGFXMode", Options={"Off","V1","V2"}, Default="Off", Callback=function(v) setNoGfxMode(v) end })
NoGFXGroup:AddToggle({ Name="Unlock 400 FPS", Flag="Unlock400FPSToggle", Default=true, Callback=function(v)
    unlock400FPSEnabled = (v and true) or false
    if unlock400FPSEnabled then applyFPSCap(400) else applyFPSCap(60) end
end })
NoGFXGroup:AddToggle({ Name="Angel V4 Sky Aura", Flag="AngelV4SkyAuraToggle", Default=true, Callback=function(v)
    angelV4SkyAuraEnabled = (v and true) or false
end })

ControlRoomGroup = MiscTab:CreateSection("Control Room Patch", "rbxassetid://10734943777", "Right")

ControlRoomGroup:AddToggle({
    Name = "Enable Control Room",
    Flag = "InvisibleControlRoomToggle",
    Default = false,
    Callback = function(v)
        v = (v and true) or false
        if InvisibleControlRoomModule and InvisibleControlRoomModule.SetEnabled then
            InvisibleControlRoomModule:SetEnabled(v)
        end
    end
})

ControlRoomGroup:AddDropdown({
    Name = "Version",
    Flag = "ControlRoomVersion",
    Options = {"V1 (Invisible)", "V2 (ForceField)"},
    Default = "V1 (Invisible)",
    Callback = function(v)
        if InvisibleControlRoomModule and InvisibleControlRoomModule.SetVersion then
            InvisibleControlRoomModule:SetVersion(v)
        end
    end
})

DracoCleanerGroup = MiscTab:CreateSection("Draco Cleaner", "rbxassetid://10734943777", "Right")

DracoCleanerGroup:AddToggle({
    Name = "Enable Draco Cleaner",
    Flag = "DracoCleanerToggle",
    Default = false,
    Callback = function(v)
        v = (v and true) or false
        if DracoCleanerModule and DracoCleanerModule.SetEnabled then
            DracoCleanerModule:SetEnabled(v)
        end
    end
})

DeleteShipGroup = MiscTab:CreateSection("Delete Ship", "rbxassetid://10734943777", "Left")
DeleteShipGroup:AddToggle({ Name="Enable Delete Ship", Flag="DeleteShipToggle", Default=false, Callback=function(v)
    deleteShipActive = v
    if v then startDeleteShipLoop() end
end })

WalkOnWaterGroup = MiscTab:CreateSection("Walk on Water", "rbxassetid://10734943777", "Left")
WalkOnWaterGroup:AddToggle({ Name="Enable Walk on Water", Flag="WalkOnWaterToggle", Default=false, Callback=function(v) WalkOnWaterEnabled = v; if v then startWalkOnWater() else stopWalkOnWater() end end })

AntiLavaGroup = MiscTab:CreateSection("Anti Lava", "rbxassetid://10734943777", "Left")
AntiLavaGroup:AddToggle({ Name="Enable Anti Lava", Flag="AntiLavaToggle", Default=false, Callback=function(v)
    antiLavaActive = v
    if v then startAntiLava() else stopAntiLava() end
end })

SA = Tabs.SilentAim
MainGroup = SA:CreateSection("Main", "rbxassetid://10734975692", "Left")
MainGroup:AddToggle({ Name="Player Silent Aim", Flag="EnablePlayerAim", Default=false, Callback=function(v) SilentAimModule:SetPlayerSilentAim(v) end })
MainGroup:AddToggle({ Name="NPC Silent Aim", Flag="EnableNPCAim", Default=false, Callback=function(v) SilentAimModule:SetNPCSilentAim(v) end })

TargetGroup = SA:CreateSection("Target Settings", "rbxassetid://10734975692", "Left")
TargetGroup:AddDropdown({ Name="Aim Angle Mode", Flag="AimModeSelection", Options={"360","180","FOV"}, Default="360", Callback=function(v) SilentAimModule:SetAimMode(v) end })
TargetGroup:AddDropdown({ Name="Target Priority", Flag="PrioritySelection", Options={"Nearest","Low HP","Looking At Me","Lock Player"}, Default="Nearest", Callback=function(v) SilentAimModule:SetTargetPriority(v) end })

FOVGroup = SA:CreateSection("FOV Settings", "rbxassetid://10734975692", "Left")
FOVGroup:AddToggle({ Name="Show FOV Circle", Flag="ShowFOVCircle", Default=true, Callback=function(v) SilentAimModule:SetShowFOVCircle(v) end })
FOVGroup:AddDropdown({ Name="FOV Mode", Flag="FOVModeSelection", Options={"V1","V2","Tracker"}, Default="V1", Callback=function(v) SilentAimModule:SetFOVMode(v) end })
FOVGroup:AddSlider({ Name="FOV Radius Size", Flag="FOVRadiusSize", Default=100, Min=10, Max=800, Callback=function(v) SilentAimModule:SetFOVRadius(v) end })
FOVGroup:AddColorPicker({ Name="FOV Circle Color", Flag="FOVColor", Default=_C3fromRGB(255,0,0), Callback=function(v) SilentAimModule:SetFOVColor(v) end })

M1ExtGroup = SA:CreateSection("M1 Extender", "rbxassetid://10734975692", "Right")
M1ExtGroup:AddToggle({ Name="Enable M1 Extender", Flag="M1ExtenderToggle", Default=false, Callback=function(v) M1Extender:Toggle(v) end })
M1ExtGroup:AddSlider({ Name="Extender Range", Flag="M1ExtenderRange", Default=50, Min=10, Max=100, Callback=function(v) M1Extender:SetRange(v) end })

OptionsGroup = SA:CreateSection("Options", "rbxassetid://10734975692", "Right")
OptionsGroup:AddToggle({ Name="Enable Prediction", Flag="PredictionEnabled", Default=false, Callback=function(v) SilentAimModule:SetPrediction(v) end })
OptionsGroup:AddDropdown({ Name="Prediction Mode", Flag="PredictionMode", Options={"Current","Direct Aim"}, Default="Current", Callback=function(v) SilentAimModule:SetPredictionMode(v) end })

function getPlayersNames()
    local list = {"None"}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            _tableInsert(list, p.Name)
        end
    end
    return list
end

PlayerDropdown = OptionsGroup:AddDropdown({ Name="Target Player List", Flag="LockPlayerSelect", Options=getPlayersNames(), Default="None", Callback=function(v) SilentAimModule:SetSelectedPlayer(v) end })

function refreshPlayerList()
    local list = getPlayersNames()
    if PlayerDropdown and PlayerDropdown.Refresh then
        PlayerDropdown:Refresh(list)
    end
end

Players.PlayerAdded:Connect(function()
    task.wait(0.5)
    refreshPlayerList()
end)

Players.PlayerRemoving:Connect(function()
    task.wait(0.2)
    refreshPlayerList()
end)

OptionsGroup:AddButton({ Name="Refresh Player List", Callback=refreshPlayerList })
OptionsGroup:AddSlider({ Name="Max Range", Flag="MaxRange", Default=1000, Min=100, Max=3000, Suffix="m", Callback=function(v) SilentAimModule:SetDistanceLimit(v) end })
OptionsGroup:AddToggle({ Name="Enable Tracer", Flag="EnableTracer", Default=false, Callback=function(v) SilentAimModule:SetTracerEnabled(v) end })
OptionsGroup:AddDropdown({ Name="Tracer Color", Flag="TracerColor", Options={"Red","Green","Blue","Yellow","White"}, Default="Red", Callback=function(v) SilentAimModule:SetTracerColor(v) end })

BLTab = Tabs.SABlacklist
BlacklistLeft = BLTab:CreateSection("Blacklist Melee & Fruit", "rbxassetid://10723415903", "Left")
BlacklistRight = BLTab:CreateSection("Blacklist Swords & Guns", "rbxassetid://10723415903", "Right")

BlacklistLeft:AddSubHeader("Melees", "rbxassetid://10723415903")
for _,key in ipairs({"Z","X","C"}) do
    BlacklistLeft:AddToggle({ Name="Melee: Blacklist "..key, Flag="B_Melee_"..key, Default=false, Callback=function(v) SilentAimModule:SetBlacklistKey("Melee", key, v) end })
end

BlacklistLeft:AddSubHeader("Fruits", "rbxassetid://10723415903")
for _,key in ipairs({"Z","X","C","V","F","TAP"}) do
    BlacklistLeft:AddToggle({ Name="Fruit: Blacklist "..key, Flag="B_Fruit_"..key, Default=false, Callback=function(v) SilentAimModule:SetBlacklistKey("Fruit", key, v) end })
end

BlacklistRight:AddSubHeader("Swords", "rbxassetid://10723415903")
for _,key in ipairs({"Z","X"}) do
    BlacklistRight:AddToggle({ Name="Sword: Blacklist "..key, Flag="B_Sword_"..key, Default=false, Callback=function(v) SilentAimModule:SetBlacklistKey("Sword", key, v) end })
end

BlacklistRight:AddSubHeader("Guns", "rbxassetid://10723415903")
for _,key in ipairs({"Z","X"}) do
    BlacklistRight:AddToggle({ Name="Gun: Blacklist "..key, Flag="B_Gun_"..key, Default=false, Callback=function(v) SilentAimModule:SetBlacklistKey("Gun", key, v) end })
end

function closeTheScript()
    _G.NamelessLoaded = false
    _G.NamelessAuthToken = nil
    _G.NamelessHWID = nil
    _G.NamelessScriptBasiqueRunning = nil
    _G.NamelessAHKRunning = nil
    _G.NamelessComboRunning = nil
    local _genv = (getgenv and getgenv()) or _G
    _genv.NamelessLoaded = false
    _genv.NamelessWareRunning = false
    _genv.NamelessHWID = nil
    _genv.NamelessAHKRunning = nil
    _genv.NamelessComboRunning = nil
    if _genv._G and type(_genv._G) == "table" then
        _genv._G.NamelessLoaded = false
        _genv._G.NamelessWareRunning = false
        _genv._G.NamelessHWID = nil
        _genv._G.NamelessAHKRunning = nil
        _genv._G.NamelessComboRunning = nil
    end
    if shared and type(shared) == "table" then
        shared.NamelessLoaded = false
        shared.NamelessWareRunning = false
        shared.NamelessHWID = nil
    end

    pcall(function() StopFly() end)
    pcall(function() StopNoClip() end)
    pcall(function() StopSpeedHack() end)
    pcall(function() stopWalkOnWater() end)
    pcall(function() stopAntiLava() end)
    pcall(function() disableFonts() end)
    pcall(function() stopNoGfx() end)
    pcall(function() stopAngelV4SkyAura() end)
    pcall(function() if DashGlitch then DashGlitch:SetEnabled(false) end end)
    pcall(function() if InvisibleControlRoomModule then InvisibleControlRoomModule:SetEnabled(false) end end)
    pcall(function() if DracoCleanerModule then DracoCleanerModule:SetEnabled(false) end end)
    pcall(function() if ESPModule then ESPModule:SetESPEnabled(false) end end)
    pcall(function() if SilentAimModule then SilentAimModule:SetPlayerSilentAim(false); SilentAimModule:SetNPCSilentAim(false) end end)
    pcall(function() if StretchedModule then StretchedModule:SetEnabled(false) end end)
    pcall(function() DestroyFlyMiniToggle() end)
    pcall(function() DestroySpeedMiniToggle() end)
    pcall(function() DestroyESPMiniToggle() end)
    pcall(function() DestroyStretchedMiniToggle() end)

    pcall(function() if Library and Library.Unload then Library:Unload() end end)

    pcall(function()
        local containers = {lp:FindFirstChild("PlayerGui"), cloneref(game:GetService("CoreGui"))}
        if get_hidden_gui then _tableInsert(containers, get_hidden_gui()) end
        for _, parent in ipairs(containers) do
            if parent then
                for _, g in pairs(parent:GetChildren()) do
                    if g:IsA("ScreenGui") and (g.Name:find("Nameless") or g.Name:find("nameless") or g.Name:find("AHK") or g.Name:find("NM_Notify") or g.Name:find("Obsidian") or g.Name:find("Linoria")) then
                        g:Destroy()
                    end
                end
            end
        end
    end)
end

SettingsTab = Tabs.Settings
if SettingsTab then
    if SaveManager then
        pcall(function()
            SaveManager:SetLibrary(Obsidian)
            SaveManager:SetFolder("desync/configs")
            SaveManager:BuildConfigSection(SettingsTab.tab)
        end)
    end
    if ThemeManager then
        pcall(function()
            ThemeManager:SetLibrary(Obsidian)
            ThemeManager:SetFolder("desync")
            ThemeManager:ApplyToTab(SettingsTab.tab)
        end)
    end
end

Obsidian:Notify("desync.cc loaded", 5)
