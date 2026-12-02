--[[
    desync.cc — Obsidian example application.

    Loads the fork straight from the repo, brands the window with the mark
    and a white-to-onyx gradient title, then builds a small working app:
    three tabs, groupboxes, toggles, sliders, dropdowns and a keybind.

    The title sits in the library's own 48px top bar (TitleHolder), so
    dragging, snapping and auto-width keep working — no overlay to fight.
]]

local Obsidian = loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/xvbxvvv/Obsidian/main/Library.lua"
))()

local Window = Obsidian:CreateWindow({
    Title = "desync.cc",
    Footer = "desync.cc  ·  v1.0.0",

    Size = UDim2.fromOffset(720, 600),
    Center = true,
    Resizable = true,
    CornerRadius = 12,

    Icon = Obsidian.Logo,
    IconSize = UDim2.fromOffset(36, 36),

    ToggleKeybind = Enum.KeyCode.RightControl,
})

--// Brand \\--
-- The icon label created by the window already pulls Obsidian.Logo; this
-- block only re-types the title and fades it white -> onyx.
do
    local TopBar = Window.MainFrame:FindFirstChild("TopBar")
    local TitleHolder = TopBar and TopBar:FindFirstChild("TitleHolder")
    local Title = TitleHolder and TitleHolder:FindFirstChild("WindowTitle")

    if Title then
        Title.Text = "desync.cc"
        Title.TextSize = 28
        Title.FontFace = Font.fromEnum(Enum.Font.GothamBlack)

        Obsidian:MakeGradientText(Title, {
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

--// Combat \\--
local Combat = Window:AddTab("Combat", "crosshair")

local Aim = Combat:AddLeftGroupbox("Aim")

Aim:AddToggle("aim_enabled", {
    Text = "Enable",
    Default = false,
    Callback = function(on)
        print("[desync] aim", on)
    end,
})

Aim:AddSlider("aim_fov", {
    Text = "FOV",
    Default = 120,
    Min = 20,
    Max = 360,
    Rounding = 0,
    Suffix = "°",
    Callback = function(v)
        print("[desync] fov", v)
    end,
})

Aim:AddDropdown("aim_part", {
    Text = "Target",
    Values = { "Head", "Torso", "Nearest" },
    Default = "Head",
    Multi = false,
})

Aim:AddKeyPicker("aim_key", {
    Text = "Aim Key",
    Default = "E",
    Mode = "Toggle",
    SyncToggleState = true,
})

local Visuals = Combat:AddRightGroupbox("Weapon")

Visuals:AddToggle("wall_check", {
    Text = "Wall Check",
    Default = true,
})

Visuals:AddSlider("smooth", {
    Text = "Smoothing",
    Default = 0.35,
    Min = 0,
    Max = 1,
    Rounding = 2,
})

--// Visuals \\--
local ESP = Window:AddTab("Visuals", "eye")

local Players = ESP:AddLeftGroupbox("Players")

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

Players:AddColorPicker("esp_color", {
    Text = "Color",
    Default = Color3.fromHex("#7d55ff"),
})

local World = ESP:AddRightGroupbox("World")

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

--// Misc \\--
local Misc = Window:AddTab("Misc", "settings")

local General = Misc:AddLeftGroupbox("General")

General:AddToggle("streamproof", {
    Text = "Streamproof",
    Default = false,
})

General:AddButton("Unload", function()
    Obsidian:Unload()
end)

local About = Misc:AddRightGroupbox("About")

About:AddLabel("desync.cc")
About:AddLabel("Built on Obsidian")
About:AddDivider()

--// Footer \\--
Window:SetFooter("desync.cc  ·  loaded")

print("[desync] ready")
