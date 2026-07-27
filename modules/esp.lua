-- ESP.lua - Premium ESP Module
-- Version: 3.0
-- Author: Kj's Hub
-- Professional grade ESP with accurate bounding boxes

local ESP = {}

-- ============================================================
-- DEPENDENCIES
-- ============================================================
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local CoreGui = game:GetService("CoreGui")

-- ============================================================
-- SETTINGS
-- ============================================================
local Settings = {
    -- General
    MaxDistance = 1000,
    TeamCheck = true,
    VisibilityCheck = false,
    FOVOptimization = true,
    AdaptiveFPS = true,
    TargetFPS = 60,
    
    -- Box
    Box = {
        Enabled = true,
        Color = Color3.fromRGB(255, 255, 255),
        Thickness = 2,
        CornerSize = 4,
        Type = "Full", -- "Full", "Corner", "Both"
        DynamicThickness = true,
        Rainbow = false,
        RainbowSpeed = 1,
    },
    
    -- Name
    Name = {
        Enabled = true,
        Color = Color3.fromRGB(255, 255, 255),
        Size = 12,
        ShowHealth = true,
        DynamicSize = false,
        Rainbow = false,
        RainbowSpeed = 1,
    },
    
    -- Health
    Health = {
        Enabled = true,
        Width = 4,
        Color = Color3.fromRGB(0, 255, 0),
        LowColor = Color3.fromRGB(255, 0, 0),
        UseGradient = true,
        Position = "Left", -- "Left", "Right", "Above", "Below"
    },
    
    -- Distance
    Distance = {
        Enabled = true,
        Color = Color3.fromRGB(255, 255, 255),
        Size = 10,
        DynamicSize = false,
    },
    
    -- Tracer
    Tracer = {
        Enabled = false,
        Color = Color3.fromRGB(255, 255, 255),
        Thickness = 1,
        Type = "Bottom", -- "Bottom", "Center", "Head", "Dynamic"
        Rainbow = false,
        RainbowSpeed = 1,
    },
    
    -- Highlight
    Highlight = {
        Enabled = false,
        Color = Color3.fromRGB(255, 255, 255),
        Transparency = 0.5,
        FillColor = Color3.fromRGB(255, 0, 0),
        FillTransparency = 0.3,
        Parent = nil, -- Will be set dynamically
    },
    
    -- Skeleton
    Skeleton = {
        Enabled = false,
        Color = Color3.fromRGB(255, 255, 255),
        Thickness = 1,
        Rainbow = false,
        RainbowSpeed = 1,
    },
    
    -- Head Dot
    HeadDot = {
        Enabled = false,
        Color = Color3.fromRGB(255, 0, 0),
        Size = 4,
        Rainbow = false,
        RainbowSpeed = 1,
    },
}

-- ============================================================
-- PRESETS
-- ============================================================
local Presets = {
    Performance = {
        Box = { Enabled = true, Type = "Full", DynamicThickness = false },
        Name = { Enabled = true, DynamicSize = false },
        Health = { Enabled = false },
        Distance = { Enabled = false },
        Tracer = { Enabled = false },
        Highlight = { Enabled = false },
        Skeleton = { Enabled = false },
        HeadDot = { Enabled = false },
        FOVOptimization = true,
        MaxDistance = 800,
        TargetFPS = 30,
    },
    Full = {
        Box = { Enabled = true, Type = "Both", DynamicThickness = true },
        Name = { Enabled = true, DynamicSize = true },
        Health = { Enabled = true, UseGradient = true },
        Distance = { Enabled = true, DynamicSize = true },
        Tracer = { Enabled = true, Type = "Dynamic" },
        Highlight = { Enabled = true },
        Skeleton = { Enabled = true },
        HeadDot = { Enabled = true },
        FOVOptimization = true,
        MaxDistance = 1500,
        TargetFPS = 60,
    },
    Minimal = {
        Box = { Enabled = true, Type = "Corner", DynamicThickness = false },
        Name = { Enabled = false },
        Health = { Enabled = false },
        Distance = { Enabled = false },
        Tracer = { Enabled = false },
        Highlight = { Enabled = false },
        Skeleton = { Enabled = false },
        HeadDot = { Enabled = false },
        FOVOptimization = true,
        MaxDistance = 500,
        TargetFPS = 60,
    },
    Premium = {
        Box = { Enabled = true, Type = "Both", DynamicThickness = true, Rainbow = true },
        Name = { Enabled = true, DynamicSize = true, Rainbow = true },
        Health = { Enabled = true, UseGradient = true },
        Distance = { Enabled = true, DynamicSize = true },
        Tracer = { Enabled = true, Type = "Dynamic", Rainbow = true },
        Highlight = { Enabled = true },
        Skeleton = { Enabled = true, Rainbow = true },
        HeadDot = { Enabled = true, Rainbow = true },
        FOVOptimization = true,
        MaxDistance = 2000,
        TargetFPS = 60,
    },
}

-- ============================================================
-- CACHE
-- ============================================================
local Cache = {
    Players = {},
    Drawings = {},
    Connections = {},
    DrawingPool = {},
    SkeletonCache = {},
    FrameData = {},
}

local ESPState = {
    Enabled = false,
    Initialized = false,
    FrameCount = 0,
    UpdateRate = 2,
    Destroyed = false,
    RainbowOffset = 0,
    DeltaTime = 0,
}

-- ============================================================
-- UTILITY FUNCTIONS
-- ============================================================
local function Clamp(v, min, max)
    return math.max(min, math.min(max, v))
end

local function Lerp(a, b, t)
    return a + (b - a) * t
end

local function GetDistance(pos1, pos2)
    return (pos1 - pos2).Magnitude
end

local function IsOnScreen(position)
    if not Camera then return false end
    local screenPos, onScreen = Camera:WorldToScreenPoint(position)
    return onScreen
end

local function GetRainbowColor(offset, speed)
    local hue = (offset * speed) % 1
    return Color3.fromHSV(hue, 1, 1)
end

local function TableContains(tbl, value)
    for _, v in ipairs(tbl) do
        if v == value then return true end
    end
    return false
end

-- ============================================================
-- DRAWING POOL
-- ============================================================
local DrawingPool = {}

function DrawingPool:Get(type)
    local pool = DrawingPool[type]
    if not pool then
        DrawingPool[type] = {}
        pool = DrawingPool[type]
    end
    
    for i, drawing in ipairs(pool) do
        if not drawing.Visible then
            drawing.Visible = true
            return drawing
        end
    end
    
    local drawing = Drawing.new(type)
    drawing.Visible = true
    table.insert(pool, drawing)
    return drawing
end

function DrawingPool:Return(drawing)
    if drawing then
        drawing.Visible = false
    end
end

function DrawingPool:Clear()
    for _, pool in pairs(DrawingPool) do
        for _, drawing in ipairs(pool) do
            if drawing and drawing.Remove then
                pcall(function() drawing:Remove() end)
            end
        end
    end
    DrawingPool = {}
end

-- ============================================================
-- DRAWING MANAGER
-- ============================================================
local DrawingManager = {}

function DrawingManager:Create(type)
    return DrawingPool:Get(type)
end

function DrawingManager:Return(drawing)
    DrawingPool:Return(drawing)
end

function DrawingManager:ClearPlayer(playerId)
    local drawings = Cache.Drawings[playerId]
    if not drawings then return end
    
    for _, drawing in pairs(drawings) do
        if drawing then
            drawing.Visible = false
        end
    end
    Cache.Drawings[playerId] = nil
end

function DrawingManager:ClearAll()
    for playerId, _ in pairs(Cache.Drawings) do
        self:ClearPlayer(playerId)
    end
    Cache.Drawings = {}
    DrawingPool:Clear()
end

-- ============================================================
-- PLAYER CACHE
-- ============================================================
local PlayerCache = {}

function PlayerCache:Add(player)
    if Cache.Players[player.UserId] then return end
    
    local data = {
        Player = player,
        Character = nil,
        Humanoid = nil,
        RootPart = nil,
        Head = nil,
        Torso = nil,
        Position = Vector3.new(),
        Distance = math.huge,
        IsValid = false,
        IsOnScreen = false,
        CharacterSize = Vector3.new(2, 6, 1),
        Connections = {
            CharacterAdded = nil,
            CharacterRemoving = nil,
        },
    }
    
    Cache.Players[player.UserId] = data
    
    data.Connections.CharacterAdded = player.CharacterAdded:Connect(function(character)
        self:UpdateCharacter(player, character)
    end)
    
    if player.Character then
        self:UpdateCharacter(player, player.Character)
    end
end

function PlayerCache:Remove(player)
    local data = Cache.Players[player.UserId]
    if not data then return end
    
    if data.Connections.CharacterAdded then
        data.Connections.CharacterAdded:Disconnect()
    end
    if data.Connections.CharacterRemoving then
        data.Connections.CharacterRemoving:Disconnect()
    end
    
    DrawingManager:ClearPlayer(player.UserId)
    Cache.Players[player.UserId] = nil
    Cache.SkeletonCache[player.UserId] = nil
end

function PlayerCache:UpdateCharacter(player, character)
    local data = Cache.Players[player.UserId]
    if not data then return end
    
    if data.Connections.CharacterRemoving then
        data.Connections.CharacterRemoving:Disconnect()
        data.Connections.CharacterRemoving = nil
    end
    
    data.Character = character
    data.Humanoid = character:FindFirstChild("Humanoid")
    data.RootPart = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
    data.Head = character:FindFirstChild("Head")
    data.Torso = character:FindFirstChild("Torso") or character:FindFirstChild("UpperTorso")
    data.IsValid = false
    
    -- Calculate character size
    if character then
        local extents = character:GetExtentsSize()
        if extents.Magnitude > 0 then
            data.CharacterSize = extents
        else
            data.CharacterSize = Vector3.new(2, 6, 1)
        end
    end
    
    data.Connections.CharacterRemoving = character.AncestryChanged:Connect(function()
        if not character.Parent then
            data.IsValid = false
            data.Character = nil
            data.Humanoid = nil
            data.RootPart = nil
            data.Head = nil
            data.Torso = nil
        end
    end)
end

function PlayerCache:Update(player)
    local data = Cache.Players[player.UserId]
    if not data then return end
    
    if not player or player == LocalPlayer then
        data.IsValid = false
        return
    end
    
    if not data.Character or not data.RootPart or not data.Head then
        data.IsValid = false
        return
    end
    
    local humanoid = data.Humanoid
    if not humanoid or humanoid.Health <= 0 then
        data.IsValid = false
        return
    end
    
    data.Position = data.RootPart.Position
    
    local localChar = LocalPlayer.Character
    if localChar and localChar.PrimaryPart then
        data.Distance = GetDistance(data.Position, localChar.PrimaryPart.Position)
    else
        data.Distance = math.huge
    end
    
    if Settings.FOVOptimization then
        data.IsOnScreen = IsOnScreen(data.RootPart.Position)
    else
        data.IsOnScreen = true
    end
    
    data.IsValid = true
end

function PlayerCache:GetValidPlayers()
    local valid = {}
    
    for userId, data in pairs(Cache.Players) do
        if data.IsValid and data.Distance <= Settings.MaxDistance then
            table.insert(valid, data)
        end
    end
    
    return valid
end

function PlayerCache:Clear()
    for userId, data in pairs(Cache.Players) do
        self:Remove(data.Player)
    end
    Cache.Players = {}
end

-- ============================================================
-- BOUNDING BOX (ACCURATE)
-- ============================================================
local BoundingBox = {}

function BoundingBox:Calculate(character, head, rootPart, charSize)
    if not character or not head or not rootPart then return nil end
    
    if not IsOnScreen(rootPart.Position) then
        return nil
    end
    
    -- Get head position
    local headPos, headOnScreen = Camera:WorldToScreenPoint(head.Position)
    if not headOnScreen then return nil end
    
    -- Get foot position from root part
    local footPos
    local rootPos, rootOnScreen = Camera:WorldToScreenPoint(rootPart.Position)
    
    if rootOnScreen then
        footPos = rootPos
    else
        -- Estimate foot position using character size
        local footWorldPos = rootPart.Position - Vector3.new(0, charSize.Y / 2, 0)
        footPos, rootOnScreen = Camera:WorldToScreenPoint(footWorldPos)
        if not rootOnScreen then
            footPos = Vector2.new(headPos.X, headPos.Y + charSize.Y * 0.8)
        end
    end
    
    -- Calculate height and width
    local height = headPos.Y - footPos.Y
    if height <= 0 then
        height = 60
    end
    
    -- Use character size for width
    local width = height * 0.4
    if charSize.X > 0 then
        width = height * (charSize.X / charSize.Y) * 0.6
        width = Clamp(width, 20, 120)
    end
    
    local x = headPos.X - width / 2
    local y = footPos.Y
    
    return {
        X = x,
        Y = y,
        Width = width,
        Height = height,
        CenterX = headPos.X,
        CenterY = y + height / 2,
    }
end

-- ============================================================
-- VISIBILITY CHECK
-- ============================================================
local VisibilityCheck = {}

function VisibilityCheck:IsVisible(character, rootPart)
    if not Settings.VisibilityCheck then return true end
    if not rootPart then return true end
    
    local localChar = LocalPlayer.Character
    if not localChar or not localChar.PrimaryPart then return true end
    
    local cameraPos = Camera.CFrame.Position
    local direction = (rootPart.Position - cameraPos).Unit
    local distance = GetDistance(cameraPos, rootPart.Position)
    
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Blacklist
    raycastParams.FilterDescendantsInstances = {LocalPlayer.Character, character}
    raycastParams.IgnoreWater = true
    
    local result = workspace:Raycast(cameraPos, direction * distance, raycastParams)
    
    return not result
end

-- ============================================================
-- SKELETON ESP
-- ============================================================
local SkeletonRenderer = {}

function SkeletonRenderer:GetJoints(character)
    local joints = {}
    
    -- Get all Motor6D joints
    for _, child in ipairs(character:GetChildren()) do
        if child:IsA("Motor6D") then
            local part0 = child.Part0
            local part1 = child.Part1
            if part0 and part1 and part0:IsA("BasePart") and part1:IsA("BasePart") then
                table.insert(joints, {
                    Part0 = part0,
                    Part1 = part1,
                    C0 = child.C0,
                    C1 = child.C1,
                })
            end
        end
    end
    
    return joints
end

function SkeletonRenderer:Render(playerId, character)
    if not Settings.Skeleton.Enabled then return end
    
    local drawing = DrawingManager:GetDrawing(playerId, "Skeleton")
    if not drawing then
        drawing = DrawingManager:Create("Line")
        drawing.Thickness = Settings.Skeleton.Thickness
        DrawingManager:SetDrawing(playerId, "Skeleton", drawing)
    end
    
    -- For simplicity, render a stick figure using key joints
    local head = character:FindFirstChild("Head")
    local torso = character:FindFirstChild("Torso") or character:FindFirstChild("UpperTorso")
    local root = character:FindFirstChild("HumanoidRootPart")
    
    if not head or not torso or not root then return end
    
    -- Get screen positions
    local headPos, hOn = Camera:WorldToScreenPoint(head.Position)
    local torsoPos, tOn = Camera:WorldToScreenPoint(torso.Position)
    local rootPos, rOn = Camera:WorldToScreenPoint(root.Position)
    
    if not hOn or not tOn or not rOn then return end
    
    -- Draw spine
    drawing.From = Vector2.new(headPos.X, headPos.Y)
    drawing.To = Vector2.new(torsoPos.X, torsoPos.Y)
    drawing.Color = Settings.Skeleton.Color
    drawing.Thickness = Settings.Skeleton.Thickness
    drawing.Visible = true
    
    -- Return the drawing for color updates
    return drawing
end

-- ============================================================
-- HEAD DOT
-- ============================================================
local HeadDotRenderer = {}

function HeadDotRenderer:Render(playerId, head)
    if not Settings.HeadDot.Enabled then return end
    
    local drawing = DrawingManager:GetDrawing(playerId, "HeadDot")
    if not drawing then
        drawing = DrawingManager:Create("Square")
        drawing.Filled = true
        drawing.Thickness = 0
        DrawingManager:SetDrawing(playerId, "HeadDot", drawing)
    end
    
    local headPos, onScreen = Camera:WorldToScreenPoint(head.Position)
    if not onScreen then return end
    
    local size = Settings.HeadDot.Size
    drawing.Size = Vector2.new(size, size)
    drawing.Position = Vector2.new(headPos.X - size/2, headPos.Y - size/2)
    drawing.Color = Settings.HeadDot.Color
    drawing.Visible = true
    
    return drawing
end

-- ============================================================
-- ESP RENDERER
-- ============================================================
local Renderer = {}

function Renderer:GetDrawing(playerId, type)
    if not Cache.Drawings[playerId] then
        Cache.Drawings[playerId] = {}
    end
    return Cache.Drawings[playerId][type]
end

function Renderer:SetDrawing(playerId, type, drawing)
    if not Cache.Drawings[playerId] then
        Cache.Drawings[playerId] = {}
    end
    Cache.Drawings[playerId][type] = drawing
end

-- ===== BOX RENDERER =====
function Renderer:RenderBox(playerId, box, distance, rainbowOffset)
    if not Settings.Box.Enabled then
        local drawing = self:GetDrawing(playerId, "Box")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Box")
    if not drawing then
        drawing = DrawingManager:Create("Square")
        drawing.Filled = false
        self:SetDrawing(playerId, "Box", drawing)
    end
    
    -- Calculate dynamic thickness
    local thickness = Settings.Box.Thickness
    if Settings.Box.DynamicThickness then
        thickness = Clamp(thickness * (1 - distance / Settings.MaxDistance * 0.5), 1, 4)
    end
    
    -- Update box
    drawing.Size = Vector2.new(box.Width, box.Height)
    drawing.Position = Vector2.new(box.X, box.Y)
    drawing.Thickness = math.floor(thickness)
    drawing.Visible = true
    
    -- Color
    local color
    if Settings.Box.Rainbow then
        color = GetRainbowColor(rainbowOffset + playerId * 0.01, Settings.Box.RainbowSpeed)
    else
        color = Settings.Box.Color
        local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
        color = color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    end
    drawing.Color = color
    
    return drawing
end

-- ===== NAME RENDERER =====
function Renderer:RenderName(playerId, player, box, distance, health, rainbowOffset)
    if not Settings.Name.Enabled then
        local drawing = self:GetDrawing(playerId, "Name")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Name")
    if not drawing then
        drawing = DrawingManager:Create("Text")
        drawing.Center = true
        drawing.Outline = true
        drawing.OutlineColor = Color3.fromRGB(0, 0, 0)
        self:SetDrawing(playerId, "Name", drawing)
    end
    
    -- Dynamic size
    local size = Settings.Name.Size
    if Settings.Name.DynamicSize then
        size = Clamp(size * (1 - distance / Settings.MaxDistance * 0.5), 8, 18)
    end
    
    -- Build name text
    local name = player.DisplayName or player.Name
    if Settings.Name.ShowHealth then
        name = string.format("%s | %d HP", name, math.floor(health))
    end
    
    drawing.Text = name
    drawing.Position = Vector2.new(box.X + box.Width/2, box.Y - size - 4)
    drawing.Size = math.floor(size)
    drawing.Visible = true
    
    -- Color
    local color
    if Settings.Name.Rainbow then
        color = GetRainbowColor(rainbowOffset + playerId * 0.02, Settings.Name.RainbowSpeed)
    elseif health < 30 then
        color = Color3.fromRGB(255, 0, 0)
    elseif health < 50 then
        color = Color3.fromRGB(255, 255, 0)
    else
        color = Settings.Name.Color
    end
    drawing.Color = color
    
    return drawing
end

-- ===== HEALTH RENDERER =====
function Renderer:RenderHealth(playerId, box, healthPercent, distance)
    if not Settings.Health.Enabled then
        local drawing = self:GetDrawing(playerId, "Health")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Health")
    if not drawing then
        drawing = DrawingManager:Create("Square")
        drawing.Filled = true
        drawing.Thickness = 0
        self:SetDrawing(playerId, "Health", drawing)
    end
    
    local width = Settings.Health.Width
    local barX, barY
    
    if Settings.Health.Position == "Left" then
        barX = box.X - width - 4
        barY = box.Y
    elseif Settings.Health.Position == "Right" then
        barX = box.X + box.Width + 4
        barY = box.Y
    else
        barX = box.X
        barY = box.Y
        width = box.Width * healthPercent
    end
    
    local barHeight = box.Height * healthPercent
    if Settings.Health.Position ~= "Left" and Settings.Health.Position ~= "Right" then
        barHeight = 4
        barY = box.Y - barHeight - 4
    end
    
    drawing.Size = Vector2.new(width, math.max(barHeight, 2))
    drawing.Position = Vector2.new(barX, barY + (box.Height - barHeight))
    drawing.Visible = true
    
    -- Color with gradient
    local color
    if Settings.Health.UseGradient then
        color = Color3.fromRGB(
            255 - 255 * healthPercent,
            255 * healthPercent,
            0
        )
    elseif healthPercent > 0.6 then
        color = Settings.Health.Color
    elseif healthPercent > 0.3 then
        color = Settings.Health.Color:Lerp(Settings.Health.LowColor, 0.5)
    else
        color = Settings.Health.LowColor
    end
    drawing.Color = color
    
    return drawing
end

-- ===== DISTANCE RENDERER =====
function Renderer:RenderDistance(playerId, box, distance)
    if not Settings.Distance.Enabled then
        local drawing = self:GetDrawing(playerId, "Distance")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Distance")
    if not drawing then
        drawing = DrawingManager:Create("Text")
        drawing.Center = true
        drawing.Outline = true
        drawing.OutlineColor = Color3.fromRGB(0, 0, 0)
        self:SetDrawing(playerId, "Distance", drawing)
    end
    
    -- Dynamic size
    local size = Settings.Distance.Size
    if Settings.Distance.DynamicSize then
        size = Clamp(size * (1 - distance / Settings.MaxDistance * 0.5), 8, 16)
    end
    
    -- Format distance
    local text
    if distance >= 1000 then
        text = string.format("%.1fkm", distance / 1000)
    elseif distance >= 100 then
        text = string.format("%.0fm", distance)
    else
        text = string.format("%.1fm", distance)
    end
    
    drawing.Text = text
    drawing.Position = Vector2.new(box.X + box.Width/2, box.Y + box.Height + size + 4)
    drawing.Size = math.floor(size)
    drawing.Visible = true
    
    local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
    drawing.Color = Settings.Distance.Color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    
    return drawing
end

-- ===== TRACER RENDERER =====
function Renderer:RenderTracer(playerId, box, distance, rainbowOffset)
    if not Settings.Tracer.Enabled then
        local drawing = self:GetDrawing(playerId, "Tracer")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Tracer")
    if not drawing then
        drawing = DrawingManager:Create("Line")
        self:SetDrawing(playerId, "Tracer", drawing)
    end
    
    local screenSize = Camera.ViewportSize
    local centerPos = Vector2.new(screenSize.X / 2, screenSize.Y / 2)
    local bottomPos = Vector2.new(screenSize.X / 2, screenSize.Y)
    
    local fromPos
    local tracerType = Settings.Tracer.Type
    
    if tracerType == "Center" then
        fromPos = centerPos
    elseif tracerType == "Head" then
        fromPos = Vector2.new(box.X + box.Width/2, box.Y)
    elseif tracerType == "Dynamic" then
        -- Dynamic: closer to center when close, bottom when far
        local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
        fromPos = centerPos:Lerp(bottomPos, factor)
    else -- "Bottom"
        fromPos = bottomPos
    end
    
    drawing.From = fromPos
    drawing.To = Vector2.new(box.X + box.Width/2, box.Y + box.Height)
    drawing.Thickness = Settings.Tracer.Thickness
    drawing.Visible = true
    
    -- Color
    local color
    if Settings.Tracer.Rainbow then
        color = GetRainbowColor(rainbowOffset + playerId * 0.015, Settings.Tracer.RainbowSpeed)
    else
        color = Settings.Tracer.Color
    end
    drawing.Color = color
    
    return drawing
end

-- ===== HIGHLIGHT RENDERER =====
function Renderer:RenderHighlight(playerId, character, distance, rainbowOffset)
    if not Settings.Highlight.Enabled then
        local drawing = self:GetDrawing(playerId, "Highlight")
        if drawing and drawing.Enabled ~= nil then
            drawing.Enabled = false
        end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Highlight")
    if not drawing then
        drawing = Instance.new("Highlight")
        -- Determine parent
        local parent = Settings.Highlight.Parent or CoreGui
        if not parent or not parent.IsA then
            parent = CoreGui
        end
        drawing.Parent = parent
        drawing.FillTransparency = Settings.Highlight.FillTransparency
        self:SetDrawing(playerId, "Highlight", drawing)
    end
    
    drawing.Adornee = character
    drawing.Enabled = true
    
    -- Color
    local color
    if Settings.Highlight.Rainbow then
        color = GetRainbowColor(rainbowOffset + playerId * 0.01, Settings.Highlight.RainbowSpeed)
    else
        color = Settings.Highlight.Color
        local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
        color = color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    end
    
    drawing.OutlineColor = color
    drawing.FillColor = color:Lerp(Color3.fromRGB(0, 0, 0), 0.5)
    drawing.OutlineTransparency = Settings.Highlight.Transparency
    
    return drawing
end

-- ============================================================
-- MAIN ESP ENGINE
-- ============================================================
local ESPEngine = {}

function ESPEngine:Init()
    if ESPState.Initialized then return end
    ESPState.Initialized = true
    
    -- Set default highlight parent
    Settings.Highlight.Parent = CoreGui
    
    Cache.Connections.PlayerAdded = Players.PlayerAdded:Connect(function(player)
        if player ~= LocalPlayer then
            PlayerCache:Add(player)
        end
    end)
    
    Cache.Connections.PlayerRemoving = Players.PlayerRemoving:Connect(function(player)
        PlayerCache:Remove(player)
    end)
    
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            PlayerCache:Add(player)
        end
    end
end

function ESPEngine:Update()
    for userId, data in pairs(Cache.Players) do
        PlayerCache:Update(data.Player)
    end
end

function ESPEngine:Render()
    if not ESPState.Enabled or ESPState.Destroyed then return end
    if not Camera then return end
    
    -- Adaptive FPS
    if Settings.AdaptiveFPS then
        local targetRate = 60 / Settings.TargetFPS
        targetRate = Clamp(targetRate, 1, 4)
        if ESPState.UpdateRate ~= math.floor(targetRate) then
            ESPState.UpdateRate = math.floor(targetRate)
        end
    end
    
    -- Frame limiting
    ESPState.FrameCount = ESPState.FrameCount + 1
    if ESPState.FrameCount < ESPState.UpdateRate then
        return
    end
    ESPState.FrameCount = 0
    
    -- Update rainbow offset
    ESPState.RainbowOffset = (ESPState.RainbowOffset + 0.005) % 1
    
    self:Update()
    
    local players = PlayerCache:GetValidPlayers()
    
    for _, data in ipairs(players) do
        local player = data.Player
        local character = data.Character
        local humanoid = data.Humanoid
        local distance = data.Distance
        local isOnScreen = data.IsOnScreen
        
        -- Skip if not on screen
        if Settings.FOVOptimization and not isOnScreen then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        -- Team check
        if Settings.TeamCheck and player.Team == LocalPlayer.Team then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        -- Visibility check
        if not VisibilityCheck:IsVisible(character, data.RootPart) then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        -- Calculate bounding box
        local box = BoundingBox:Calculate(character, data.Head, data.RootPart, data.CharacterSize)
        if not box then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        local health = humanoid.Health
        local maxHealth = humanoid.MaxHealth
        local healthPercent = Clamp(health / maxHealth, 0, 1)
        local playerId = player.UserId
        local rainbowOffset = ESPState.RainbowOffset
        
        -- Render all features
        Renderer:RenderBox(playerId, box, distance, rainbowOffset)
        Renderer:RenderName(playerId, player, box, distance, health, rainbowOffset)
        Renderer:RenderHealth(playerId, box, healthPercent, distance)
        Renderer:RenderDistance(playerId, box, distance)
        Renderer:RenderTracer(playerId, box, distance, rainbowOffset)
        Renderer:RenderHighlight(playerId, character, distance, rainbowOffset)
        
        -- Skeleton
        if Settings.Skeleton.Enabled then
            SkeletonRenderer:Render(playerId, character)
        end
        
        -- Head Dot
        if Settings.HeadDot.Enabled then
            HeadDotRenderer:Render(playerId, data.Head)
        end
    end
end

function ESPEngine:ClearAllHighlights()
    for userId, data in pairs(Cache.Drawings) do
        if data.Highlight and data.Highlight.Enabled ~= nil then
            data.Highlight.Enabled = false
        end
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

-- ===== Core =====

function ESP:Start()
    if ESPState.Enabled or ESPState.Destroyed then return end
    
    ESPState.Enabled = true
    ESPEngine:Init()
    DrawingManager:ClearAll()
    
    Cache.Connections.RenderStepped = RunService.RenderStepped:Connect(function()
        ESPEngine:Render()
    end)
    
    print("[ESP] Started")
end

function ESP:Stop()
    if not ESPState.Enabled then return end
    
    ESPState.Enabled = false
    
    if Cache.Connections.RenderStepped then
        Cache.Connections.RenderStepped:Disconnect()
        Cache.Connections.RenderStepped = nil
    end
    
    DrawingManager:ClearAll()
    ESPEngine:ClearAllHighlights()
    
    print("[ESP] Stopped")
end

function ESP:Toggle()
    if ESPState.Enabled then
        ESP:Stop()
    else
        ESP:Start()
    end
end

function ESP:Destroy()
    if ESPState.Destroyed then return end
    
    ESP:Stop()
    ESPState.Destroyed = true
    
    if Cache.Connections.PlayerAdded then
        Cache.Connections.PlayerAdded:Disconnect()
        Cache.Connections.PlayerAdded = nil
    end
    if Cache.Connections.PlayerRemoving then
        Cache.Connections.PlayerRemoving:Disconnect()
        Cache.Connections.PlayerRemoving = nil
    end
    
    PlayerCache:Clear()
    DrawingManager:ClearAll()
    ESPEngine:ClearAllHighlights()
    
    Settings = {}
    ESPState.Initialized = false
    
    print("[ESP] Destroyed")
end

function ESP:IsEnabled()
    return ESPState.Enabled
end

function ESP:IsDestroyed()
    return ESPState.Destroyed
end

-- ===== Settings =====

function ESP:GetSettings()
    return Settings
end

function ESP:ResetSettings()
    Settings = {
        MaxDistance = 1000,
        TeamCheck = true,
        VisibilityCheck = false,
        FOVOptimization = true,
        AdaptiveFPS = true,
        TargetFPS = 60,
        Box = {
            Enabled = true,
            Color = Color3.fromRGB(255, 255, 255),
            Thickness = 2,
            CornerSize = 4,
            Type = "Full",
            DynamicThickness = true,
            Rainbow = false,
            RainbowSpeed = 1,
        },
        Name = {
            Enabled = true,
            Color = Color3.fromRGB(255, 255, 255),
            Size = 12,
            ShowHealth = true,
            DynamicSize = false,
            Rainbow = false,
            RainbowSpeed = 1,
        },
        Health = {
            Enabled = true,
            Width = 4,
            Color = Color3.fromRGB(0, 255, 0),
            LowColor = Color3.fromRGB(255, 0, 0),
            UseGradient = true,
            Position = "Left",
        },
        Distance = {
            Enabled = true,
            Color = Color3.fromRGB(255, 255, 255),
            Size = 10,
            DynamicSize = false,
        },
        Tracer = {
            Enabled = false,
            Color = Color3.fromRGB(255, 255, 255),
            Thickness = 1,
            Type = "Bottom",
            Rainbow = false,
            RainbowSpeed = 1,
        },
        Highlight = {
            Enabled = false,
            Color = Color3.fromRGB(255, 255, 255),
            Transparency = 0.5,
            FillColor = Color3.fromRGB(255, 0, 0),
            FillTransparency = 0.3,
            Parent = CoreGui,
            Rainbow = false,
            RainbowSpeed = 1,
        },
        Skeleton = {
            Enabled = false,
            Color = Color3.fromRGB(255, 255, 255),
            Thickness = 1,
            Rainbow = false,
            RainbowSpeed = 1,
        },
        HeadDot = {
            Enabled = false,
            Color = Color3.fromRGB(255, 0, 0),
            Size = 4,
            Rainbow = false,
            RainbowSpeed = 1,
        },
    }
end

-- ===== Box API =====

function ESP:SetBoxEnabled(enabled)
    Settings.Box.Enabled = enabled
end

function ESP:SetBoxColor(color)
    Settings.Box.Color = color
end

function ESP:SetBoxThickness(thickness)
    Settings.Box.Thickness = math.max(1, thickness)
end

function ESP:SetBoxType(type) -- "Full", "Corner", "Both"
    if TableContains({"Full", "Corner", "Both"}, type) then
        Settings.Box.Type = type
    end
end

function ESP:SetBoxRainbow(enabled)
    Settings.Box.Rainbow = enabled
end

-- ===== Name API =====

function ESP:SetNameEnabled(enabled)
    Settings.Name.Enabled = enabled
end

function ESP:SetNameColor(color)
    Settings.Name.Color = color
end

function ESP:SetNameSize(size)
    Settings.Name.Size = math.max(8, size)
end

function ESP:SetNameShowHealth(enabled)
    Settings.Name.ShowHealth = enabled
end

function ESP:SetNameRainbow(enabled)
    Settings.Name.Rainbow = enabled
end

-- ===== Health API =====

function ESP:SetHealthEnabled(enabled)
    Settings.Health.Enabled = enabled
end

function ESP:SetHealthColor(color)
    Settings.Health.Color = color
end

function ESP:SetHealthLowColor(color)
    Settings.Health.LowColor = color
end

function ESP:SetHealthWidth(width)
    Settings.Health.Width = math.max(2, width)
end

function ESP:SetHealthPosition(pos) -- "Left", "Right", "Above", "Below"
    if TableContains({"Left", "Right", "Above", "Below"}, pos) then
        Settings.Health.Position = pos
    end
end

-- ===== Distance API =====

function ESP:SetDistanceEnabled(enabled)
    Settings.Distance.Enabled = enabled
end

function ESP:SetDistanceColor(color)
    Settings.Distance.Color = color
end

function ESP:SetDistanceSize(size)
    Settings.Distance.Size = math.max(8, size)
end

-- ===== Tracer API =====

function ESP:SetTracerEnabled(enabled)
    Settings.Tracer.Enabled = enabled
end

function ESP:SetTracerColor(color)
    Settings.Tracer.Color = color
end

function ESP:SetTracerThickness(thickness)
    Settings.Tracer.Thickness = math.max(1, thickness)
end

function ESP:SetTracerType(type) -- "Bottom", "Center", "Head", "Dynamic"
    if TableContains({"Bottom", "Center", "Head", "Dynamic"}, type) then
        Settings.Tracer.Type = type
    end
end

function ESP:SetTracerRainbow(enabled)
    Settings.Tracer.Rainbow = enabled
end

-- ===== Highlight API =====

function ESP:SetHighlightEnabled(enabled)
    Settings.Highlight.Enabled = enabled
    if not enabled then
        ESPEngine:ClearAllHighlights()
    end
end

function ESP:SetHighlightColor(color)
    Settings.Highlight.Color = color
end

function ESP:SetHighlightFillColor(color)
    Settings.Highlight.FillColor = color
end

function ESP:SetHighlightTransparency(transparency)
    Settings.Highlight.Transparency = Clamp(transparency, 0, 1)
end

function ESP:SetHighlightFillTransparency(transparency)
    Settings.Highlight.FillTransparency = Clamp(transparency, 0, 1)
end

function ESP:SetHighlightParent(parent)
    Settings.Highlight.Parent = parent
end

function ESP:SetHighlightRainbow(enabled)
    Settings.Highlight.Rainbow = enabled
end

-- ===== Skeleton API =====

function ESP:SetSkeletonEnabled(enabled)
    Settings.Skeleton.Enabled = enabled
end

function ESP:SetSkeletonColor(color)
    Settings.Skeleton.Color = color
end

function ESP:SetSkeletonThickness(thickness)
    Settings.Skeleton.Thickness = math.max(1, thickness)
end

function ESP:SetSkeletonRainbow(enabled)
    Settings.Skeleton.Rainbow = enabled
end

-- ===== Head Dot API =====

function ESP:SetHeadDotEnabled(enabled)
    Settings.HeadDot.Enabled = enabled
end

function ESP:SetHeadDotColor(color)
    Settings.HeadDot.Color = color
end

function ESP:SetHeadDotSize(size)
    Settings.HeadDot.Size = math.max(2, size)
end

function ESP:SetHeadDotRainbow(enabled)
    Settings.HeadDot.Rainbow = enabled
end

-- ===== General API =====

function ESP:SetMaxDistance(distance)
    Settings.MaxDistance = Clamp(distance, 100, 5000)
end

function ESP:SetTeamCheck(enabled)
    Settings.TeamCheck = enabled
end

function ESP:SetVisibilityCheck(enabled)
    Settings.VisibilityCheck = enabled
end

function ESP:SetFOVOptimization(enabled)
    Settings.FOVOptimization = enabled
end

function ESP:SetAdaptiveFPS(enabled)
    Settings.AdaptiveFPS = enabled
end

function ESP:SetTargetFPS(fps)
    Settings.TargetFPS = Clamp(fps, 30, 120)
end

-- ===== Preset API =====

function ESP:ApplyPreset(name)
    local preset = Presets[name]
    if not preset then return false end
    
    if preset.Box then
        Settings.Box.Enabled = preset.Box.Enabled ~= nil and preset.Box.Enabled or Settings.Box.Enabled
        if preset.Box.Type then Settings.Box.Type = preset.Box.Type end
        if preset.Box.DynamicThickness ~= nil then Settings.Box.DynamicThickness = preset.Box.DynamicThickness end
        if preset.Box.Rainbow ~= nil then Settings.Box.Rainbow = preset.Box.Rainbow end
    end
    if preset.Name then
        Settings.Name.Enabled = preset.Name.Enabled ~= nil and preset.Name.Enabled or Settings.Name.Enabled
        if preset.Name.DynamicSize ~= nil then Settings.Name.DynamicSize = preset.Name.DynamicSize end
        if preset.Name.Rainbow ~= nil then Settings.Name.Rainbow = preset.Name.Rainbow end
    end
    if preset.Health then
        Settings.Health.Enabled = preset.Health.Enabled ~= nil and preset.Health.Enabled or Settings.Health.Enabled
        if preset.Health.UseGradient ~= nil then Settings.Health.UseGradient = preset.Health.UseGradient end
    end
    if preset.Distance then
        Settings.Distance.Enabled = preset.Distance.Enabled ~= nil and preset.Distance.Enabled or Settings.Distance.Enabled
        if preset.Distance.DynamicSize ~= nil then Settings.Distance.DynamicSize = preset.Distance.DynamicSize end
    end
    if preset.Tracer then
        Settings.Tracer.Enabled = preset.Tracer.Enabled ~= nil and preset.Tracer.Enabled or Settings.Tracer.Enabled
        if preset.Tracer.Type then Settings.Tracer.Type = preset.Tracer.Type end
        if preset.Tracer.Rainbow ~= nil then Settings.Tracer.Rainbow = preset.Tracer.Rainbow end
    end
    if preset.Highlight then
        Settings.Highlight.Enabled = preset.Highlight.Enabled ~= nil and preset.Highlight.Enabled or Settings.Highlight.Enabled
        if preset.Highlight.Rainbow ~= nil then Settings.Highlight.Rainbow = preset.Highlight.Rainbow end
    end
    if preset.Skeleton then
        Settings.Skeleton.Enabled = preset.Skeleton.Enabled ~= nil and preset.Skeleton.Enabled or Settings.Skeleton.Enabled
        if preset.Skeleton.Rainbow ~= nil then Settings.Skeleton.Rainbow = preset.Skeleton.Rainbow end
    end
    if preset.HeadDot then
        Settings.HeadDot.Enabled = preset.HeadDot.Enabled ~= nil and preset.HeadDot.Enabled or Settings.HeadDot.Enabled
        if preset.HeadDot.Rainbow ~= nil then Settings.HeadDot.Rainbow = preset.HeadDot.Rainbow end
    end
    if preset.FOVOptimization ~= nil then Settings.FOVOptimization = preset.FOVOptimization end
    if preset.MaxDistance then Settings.MaxDistance = preset.MaxDistance end
    if preset.TargetFPS then Settings.TargetFPS = preset.TargetFPS end
    
    return true
end

function ESP:GetPresets()
    local names = {}
    for name, _ in pairs(Presets) do
        table.insert(names, name)
    end
    return names
end

return ESP
