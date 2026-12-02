--[[
    desync.cc — Obsidian example application.

    Loads the fork straight from the repo, brands the window with the mark
    and a white-to-onyx gradient title, then builds a small working app.

    Tabs are icon-only (TabIconOnly), and two of them carry subtabs:
        Combat  ->  Aim / Weapon
        Visuals ->  Players / World / Items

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
    IconSize = UDim2.fromOffset(40, 40),

    -- Icon-only sidebar: no text under the marks.
    TabIconOnly = true,

    ToggleKeybind = Enum.KeyCode.RightControl,
})

--// Brand \\--
do
    local TopBar = Window.MainFrame:FindFirstChild("TopBar")
    local TitleHolder = TopBar and TopBar:FindFirstChild("TitleHolder")
    local Title = TitleHolder and TitleHolder:FindFirstChild("WindowTitle")

    if Title then
        Title.Text = "desync.cc"
        Title.TextSize = 30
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
local Combat = Window:AddTab({
    Name = "Combat",
    Icon = "crosshair",
    SubTabs = true,
})

local AimTab = Combat:AddSubTab({ Name = "Aim", Icon = "target" })
local WeaponTab = Combat:AddSubTab({ Name = "Weapon", Icon = "swords" })

local Aim = AimTab:AddLeftGroupbox("Aim")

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

local Target = AimTab:AddRightGroupbox("Target")

Target:AddDropdown("aim_part", {
    Text = "Hitbox",
    Values = { "Head", "Torso", "Nearest" },
    Default = "Head",
    Multi = false,
})

Target:AddKeyPicker("aim_key", {
    Text = "Aim Key",
    Default = "E",
    Mode = "Toggle",
    SyncToggleState = true,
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

local Handling = WeaponTab:AddRightGroupbox("Handling")

Handling:AddToggle("wall_check", {
    Text = "Wall Check",
    Default = true,
})

Handling:AddSlider("smooth", {
    Text = "Smoothing",
    Default = 0.35,
    Min = 0,
    Max = 1,
    Rounding = 2,
})

--// Visuals \\--
local Visuals = Window:AddTab({
    Name = "Visuals",
    Icon = "eye",
    SubTabs = true,
})

local PlayersTab = Visuals:AddSubTab({ Name = "Players", Icon = "user" })
local WorldTab = Visuals:AddSubTab({ Name = "World", Icon = "globe" })
local ItemsTab = Visuals:AddSubTab({ Name = "Items", Icon = "box" })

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

local Color = PlayersTab:AddRightGroupbox("Style")

Color:AddColorPicker("esp_color", {
    Text = "Color",
    Default = Color3.fromHex("#7d55ff"),
})

Color:AddSlider("esp_thickness", {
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
local Misc = Window:AddTab({
    Name = "Misc",
    Icon = "settings",
})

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
