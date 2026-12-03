--[[
    desync.cc — Obsidian example application.

    Boot follows the repo's Example.lua: repo root, Library + the two addons,
    Options/Toggles straight off the library.

    Branding: the mark sits in the window's own top bar (TitleHolder) and the
    title is a white -> onyx gradient. Tabs are icon-only; Combat and Visuals
    carry subtabs.
]]

local repo = "https://raw.githubusercontent.com/xvbxvvv/Obsidian/189de409147fb647406327322c9695a2cdfbb927/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()

local Options = Library.Options
local Toggles = Library.Toggles

Library.ForceCheckbox = false
Library.ShowToggleFrameInKeybinds = true

local Window = Library:CreateWindow({
    Title = "desync.cc",
    Footer = "desync.cc  ·  v1.0.0",

    Icon = Library.Logo,
    IconSize = UDim2.fromOffset(20, 20),

    Size = UDim2.fromOffset(720, 600),
    Center = true,
    AutoShow = true,
    Resizable = true,
    CornerRadius = 12,

    NotifySide = "Right",
    ShowCustomCursor = true,

    -- Icon-only sidebar: no text under the marks.
    TabIconOnly = true,
})

--// Brand \\--
do
    local TopBar = Window.MainFrame:FindFirstChild("TopBar")
    local TitleHolder = TopBar and TopBar:FindFirstChild("TitleHolder")
    local Title = TitleHolder and TitleHolder:FindFirstChild("WindowTitle")

    if Title then
        Title.Text = "desync.cc"
        Title.TextSize = 13
        Title.FontFace = Font.fromEnum(Enum.Font.Code)

        Library:MakeGradientText(Title, {
            ColorSequenceKeypoint.new(0.00, Color3.fromHex("#ffffff")),
            ColorSequenceKeypoint.new(0.18, Color3.fromHex("#f2f2f6")),
            ColorSequenceKeypoint.new(0.46, Color3.fromHex("#b9b9c4")),
            ColorSequenceKeypoint.new(0.76, Color3.fromHex("#4a4a58")),
            ColorSequenceKeypoint.new(1.00, Color3.fromHex("#17171f")),
        }, { Rotation = 90, Stroke = 0 })

        -- TextSize is measured by RefreshTitleSize, so the label never clips.
        Window:RefreshTitleSize()
    end
end

local Tabs = {
    Combat = Window:AddTab("Combat", "crosshair"),
    Visuals = Window:AddTab("Visuals", "eye"),
    Misc = Window:AddTab("Misc", "settings"),
    ["UI Settings"] = Window:AddTab("UI Settings", "sliders"),
}

--// Combat -> Aim / Weapon \\--
local Combat = Tabs.Combat:AddLeftTabbox("Combat")
local AimTab = Combat:AddTab("Aim")
local WeaponTab = Combat:AddTab("Weapon")

local Aim = AimTab:AddLeftGroupbox("Aim")

Aim:AddToggle("aim_enabled", {
    Text = "Enable",
    Default = false,
    Callback = function(Value)
        print("[desync] aim", Value)
    end,
})

Aim:AddSlider("aim_fov", {
    Text = "FOV",
    Default = 120,
    Min = 20,
    Max = 360,
    Rounding = 0,
    Suffix = "°",
})

Aim:AddKeyPicker("aim_key", {
    Text = "Aim Key",
    Default = "E",
    Mode = "Toggle",
    SyncToggleState = true,
})

local Target = AimTab:AddRightGroupbox("Target")

Target:AddDropdown("aim_part", {
    Text = "Hitbox",
    Values = { "Head", "Torso", "Nearest" },
    Default = "Head",
    Multi = false,
})

Target:AddToggle("wall_check", {
    Text = "Wall Check",
    Default = true,
})

local Weapon = WeaponTab:AddLeftGroupbox("Trigger")

Weapon:AddToggle("trigger_enabled", {
    Text = "Triggerbot",
    Default = false,
})

Weapon:AddSlider("trigger_delay", {
    Text = "Delay",
    Default = 0.05,
    Min = 0,
    Max = 0.5,
    Rounding = 3,
    Suffix = "s",
})

local Smoothing = WeaponTab:AddRightGroupbox("Handling")

Smoothing:AddSlider("smooth", {
    Text = "Smoothing",
    Default = 0.35,
    Min = 0,
    Max = 1,
    Rounding = 2,
})

--// Visuals -> Players / World / Items \\--
local Visuals = Tabs.Visuals:AddLeftTabbox("Visuals")
local PlayersTab = Visuals:AddTab("Players")
local WorldTab = Visuals:AddTab("World")
local ItemsTab = Visuals:AddTab("Items")

local Players = PlayersTab:AddLeftGroupbox("ESP")

Players:AddToggle("esp_box", {
    Text = "Box",
    Default = true,
})

Players:AddToggle("esp_name", {
    Text = "Name",
    Default = true,
})

Players:AddToggle("esp_health", {
    Text = "Health Bar",
    Default = false,
})

local Style = PlayersTab:AddRightGroupbox("Style")

Style:AddColorPicker("esp_color", {
    Text = "Color",
    Default = Color3.fromHex("#7d55ff"),
})

Style:AddSlider("esp_thickness", {
    Text = "Thickness",
    Default = 1,
    Min = 1,
    Max = 3,
    Rounding = 1,
})

local World = WorldTab:AddLeftGroupbox("World")

World:AddDropdown("esp_limit", {
    Text = "Max Distance",
    Values = { "50m", "100m", "250m", "500m", "Unlimited" },
    Default = "250m",
})

World:AddSlider("esp_transparency", {
    Text = "Transparency",
    Default = 0.15,
    Min = 0,
    Max = 1,
    Rounding = 2,
})

local Items = ItemsTab:AddLeftGroupbox("Items")

Items:AddToggle("item_esp", {
    Text = "Item ESP",
    Default = false,
})

Items:AddDropdown("item_filter", {
    Text = "Filter",
    Values = { "Weapons", "Ammo", "Heals", "All" },
    Default = "All",
    Multi = true,
})

--// Misc \\--
local General = Tabs.Misc:AddLeftGroupbox("General")

General:AddToggle("streamproof", {
    Text = "Streamproof",
    Default = false,
})

General:AddButton("Unload", function()
    Library:Unload()
end)

local About = Tabs.Misc:AddRightGroupbox("About")

About:AddLabel("desync.cc")
About:AddLabel("Built on Obsidian")
About:AddDivider()

--// UI Settings \\--
local MenuGroup = Tabs["UI Settings"]:AddLeftGroupbox("Menu")

MenuGroup:AddSlider("UICornerSlider", {
    Text = "Corner Radius",
    Default = Library.CornerRadius,
    Min = 0,
    Max = 20,
    Rounding = 0,
    Callback = function(Value)
        Window:SetCornerRadius(Value)
    end,
})

MenuGroup:AddDivider()
MenuGroup:AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "Menu keybind" })

MenuGroup:AddButton("Unload", function()
    Library:Unload()
end)

Library.ToggleKeybind = Options.MenuKeybind

--// Addons \\--
ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)

SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ "MenuKeybind" })

ThemeManager:SetFolder("desync")
SaveManager:SetFolder("desync/configs")

SaveManager:BuildConfigSection(Tabs["UI Settings"])
ThemeManager:ApplyToTab(Tabs["UI Settings"])

SaveManager:LoadAutoloadConfig()

--// Footer \\--
Window:SetFooter("desync.cc  ·  loaded")

print("[desync] ready")
