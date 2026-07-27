-- ESP.lua - High Quality ESP Module
-- Version: 2.2
-- Author: Kj's Hub
-- Full API with proper encapsulation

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
-- SETTINGS (Private)
-- ============================================================
local Settings = {
    -- General
    MaxDistance = 1000,
    TeamCheck = true,
    VisibilityCheck = false,
    FOVOptimization = true,
    
    -- Box
    Box = {
        Enabled = true,
        Color = Color3.fromRGB(255, 255, 255),
        Thickness = 2,
        CornerSize = 4,
        UseCornerBox = false,
    },
    
    -- Name
    Name = {
        Enabled = true,
        Color = Color3.fromRGB(255, 255, 255),
        Size = 12,
        ShowHealth = true,
    },
    
    -- Health
    Health = {
        Enabled = true,
        Width = 4,
        Color = Color3.fromRGB(0, 255, 0),
        LowColor = Color3.fromRGB(255, 0, 0),
    },
    
    -- Distance
    Distance = {
        Enabled = true,
        Color = Color3.fromRGB(255, 255, 255),
        Size = 10,
    },
    
    -- Tracer
    Tracer = {
        Enabled = false,
        Color = Color3.fromRGB(255, 255, 255),
        Thickness = 1,
        Type = "Bottom", -- "Bottom" or "Center"
    },
    
    -- Highlight
    Highlight = {
        Enabled = false,
        Color = Color3.fromRGB(255, 255, 255),
        Transparency = 0.5,
        FillColor = Color3.fromRGB(255, 0, 0),
        FillTransparency = 0.3,
    },
}

-- Presets
local Presets = {
    Performance = {
        Box = { Enabled = true },
        Name = { Enabled = true },
        Health = { Enabled = false },
        Distance = { Enabled = false },
        Tracer = { Enabled = false },
        Highlight = { Enabled = false },
        FOVOptimization = true,
        MaxDistance = 800,
    },
    Full = {
        Box = { Enabled = true },
        Name = { Enabled = true },
        Health = { Enabled = true },
        Distance = { Enabled = true },
        Tracer = { Enabled = true },
        Highlight = { Enabled = true },
        FOVOptimization = true,
        MaxDistance = 1500,
    },
    Minimal = {
        Box = { Enabled = true },
        Name = { Enabled = false },
        Health = { Enabled = false },
        Distance = { Enabled = false },
        Tracer = { Enabled = false },
        Highlight = { Enabled = false },
        FOVOptimization = true,
        MaxDistance = 500,
    },
}

-- ============================================================
-- CACHE SYSTEM
-- ============================================================
local Cache = {
    Players = {},
    Drawings = {},
    Connections = {},
    DrawingPool = {},
}

local ESPState = {
    Enabled = false,
    Initialized = false,
    FrameCount = 0,
    UpdateRate = 2,
    Destroyed = false,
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
        Position = Vector3.new(),
        Distance = math.huge,
        IsValid = false,
        IsOnScreen = false,
        LastUpdate = 0,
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
    data.IsValid = false
    
    data.Connections.CharacterRemoving = character.AncestryChanged:Connect(function()
        if not character.Parent then
            data.IsValid = false
            data.Character = nil
            data.Humanoid = nil
            data.RootPart = nil
            data.Head = nil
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
-- BOUNDING BOX CALCULATOR
-- ============================================================
local BoundingBox = {}

function BoundingBox:Calculate(character, head, rootPart)
    if not character or not head or not rootPart then return nil end
    
    if not IsOnScreen(rootPart.Position) then
        return nil
    end
    
    local headPos, headOnScreen = Camera:WorldToScreenPoint(head.Position)
    if not headOnScreen then return nil end
    
    local footPos
    local rootPos, rootOnScreen = Camera:WorldToScreenPoint(rootPart.Position)
    
    if rootOnScreen then
        footPos = rootPos
    else
        local footWorldPos = rootPart.Position - Vector3.new(0, 3, 0)
        footPos, rootOnScreen = Camera:WorldToScreenPoint(footWorldPos)
        if not rootOnScreen then
            footPos = Vector2.new(headPos.X, headPos.Y + 60)
        end
    end
    
    local height = headPos.Y - footPos.Y
    if height <= 0 then
        height = 60
    end
    
    local width = height * 0.4
    
    return {
        X = headPos.X - width / 2,
        Y = footPos.Y,
        Width = width,
        Height = height,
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

function Renderer:RenderBox(playerId, box, distance)
    if not Settings.Box.Enabled then
        local drawing = self:GetDrawing(playerId, "Box")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Box")
    if not drawing then
        drawing = DrawingManager:Create("Square")
        drawing.Filled = false
        drawing.Thickness = Settings.Box.Thickness
        self:SetDrawing(playerId, "Box", drawing)
    end
    
    drawing.Size = Vector2.new(box.Width, box.Height)
    drawing.Position = Vector2.new(box.X, box.Y)
    drawing.Thickness = Settings.Box.Thickness
    drawing.Visible = true
    
    local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
    drawing.Color = Settings.Box.Color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    
    return drawing
end

function Renderer:RenderName(playerId, player, box, distance, health)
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
        drawing.Size = Settings.Name.Size
        self:SetDrawing(playerId, "Name", drawing)
    end
    
    local name = player.DisplayName or player.Name
    if Settings.Name.ShowHealth then
        name = string.format("%s | %d HP", name, math.floor(health))
    end
    
    drawing.Text = name
    drawing.Position = Vector2.new(box.X + box.Width/2, box.Y - Settings.Name.Size - 4)
    drawing.Size = Settings.Name.Size
    drawing.Visible = true
    
    if health < 30 then
        drawing.Color = Color3.fromRGB(255, 0, 0)
    elseif health < 50 then
        drawing.Color = Color3.fromRGB(255, 255, 0)
    else
        drawing.Color = Settings.Name.Color
    end
    
    return drawing
end

function Renderer:RenderHealth(playerId, box, healthPercent)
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
    local barX = box.X - width - 4
    local barY = box.Y
    local barHeight = box.Height * healthPercent
    
    drawing.Size = Vector2.new(width, math.max(barHeight, 0))
    drawing.Position = Vector2.new(barX, barY + (box.Height - barHeight))
    drawing.Visible = true
    
    if healthPercent > 0.6 then
        drawing.Color = Settings.Health.Color
    elseif healthPercent > 0.3 then
        drawing.Color = Settings.Health.Color:Lerp(Settings.Health.LowColor, 0.5)
    else
        drawing.Color = Settings.Health.LowColor
    end
    
    return drawing
end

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
        drawing.Size = Settings.Distance.Size
        self:SetDrawing(playerId, "Distance", drawing)
    end
    
    local text
    if distance >= 1000 then
        text = string.format("%.1fkm", distance / 1000)
    elseif distance >= 100 then
        text = string.format("%.0fm", distance)
    else
        text = string.format("%.1fm", distance)
    end
    
    drawing.Text = text
    drawing.Position = Vector2.new(box.X + box.Width/2, box.Y + box.Height + Settings.Distance.Size + 4)
    drawing.Size = Settings.Distance.Size
    drawing.Visible = true
    
    local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
    drawing.Color = Settings.Distance.Color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    
    return drawing
end

function Renderer:RenderTracer(playerId, box)
    if not Settings.Tracer.Enabled then
        local drawing = self:GetDrawing(playerId, "Tracer")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Tracer")
    if not drawing then
        drawing = DrawingManager:Create("Line")
        drawing.Thickness = Settings.Tracer.Thickness
        self:SetDrawing(playerId, "Tracer", drawing)
    end
    
    local screenSize = Camera.ViewportSize
    local fromPos = Settings.Tracer.Type == "Center" 
        and Vector2.new(screenSize.X / 2, screenSize.Y / 2)
        or Vector2.new(screenSize.X / 2, screenSize.Y)
    
    drawing.From = fromPos
    drawing.To = Vector2.new(box.X + box.Width/2, box.Y + box.Height)
    drawing.Thickness = Settings.Tracer.Thickness
    drawing.Color = Settings.Tracer.Color
    drawing.Visible = true
    
    return drawing
end

function Renderer:RenderHighlight(playerId, character, distance)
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
        drawing.Parent = CoreGui
        drawing.FillColor = Settings.Highlight.FillColor
        drawing.FillTransparency = Settings.Highlight.FillTransparency
        drawing.OutlineColor = Settings.Highlight.Color
        drawing.OutlineTransparency = Settings.Highlight.Transparency
        self:SetDrawing(playerId, "Highlight", drawing)
    end
    
    drawing.Adornee = character
    drawing.Enabled = true
    
    local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
    drawing.OutlineColor = Settings.Highlight.Color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    
    return drawing
end

-- ============================================================
-- MAIN ESP ENGINE
-- ============================================================
local ESPEngine = {}

function ESPEngine:Init()
    if ESPState.Initialized then return end
    ESPState.Initialized = true
    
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
    
    ESPState.FrameCount = ESPState.FrameCount + 1
    if ESPState.FrameCount < ESPState.UpdateRate then
        return
    end
    ESPState.FrameCount = 0
    
    self:Update()
    
    local players = PlayerCache:GetValidPlayers()
    
    for _, data in ipairs(players) do
        local player = data.Player
        local character = data.Character
        local humanoid = data.Humanoid
        local distance = data.Distance
        local isOnScreen = data.IsOnScreen
        
        if Settings.FOVOptimization and not isOnScreen then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        if Settings.TeamCheck and player.Team == LocalPlayer.Team then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        if not VisibilityCheck:IsVisible(character, data.RootPart) then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        local box = BoundingBox:Calculate(character, data.Head, data.RootPart)
        if not box then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        local health = humanoid.Health
        local maxHealth = humanoid.MaxHealth
        local healthPercent = Clamp(health / maxHealth, 0, 1)
        local playerId = player.UserId
        
        Renderer:RenderBox(playerId, box, distance)
        Renderer:RenderName(playerId, player, box, distance, health)
        Renderer:RenderHealth(playerId, box, healthPercent)
        Renderer:RenderDistance(playerId, box, distance)
        Renderer:RenderTracer(playerId, box)
        Renderer:RenderHighlight(playerId, character, distance)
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

-- ===== Core Functions =====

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

-- ===== Settings API =====

function ESP:GetSettings()
    return Settings
end

function ESP:ResetSettings()
    Settings = {
        MaxDistance = 1000,
        TeamCheck = true,
        VisibilityCheck = false,
        FOVOptimization = true,
        Box = {
            Enabled = true,
            Color = Color3.fromRGB(255, 255, 255),
            Thickness = 2,
            CornerSize = 4,
            UseCornerBox = false,
        },
        Name = {
            Enabled = true,
            Color = Color3.fromRGB(255, 255, 255),
            Size = 12,
            ShowHealth = true,
        },
        Health = {
            Enabled = true,
            Width = 4,
            Color = Color3.fromRGB(0, 255, 0),
            LowColor = Color3.fromRGB(255, 0, 0),
        },
        Distance = {
            Enabled = true,
            Color = Color3.fromRGB(255, 255, 255),
            Size = 10,
        },
        Tracer = {
            Enabled = false,
            Color = Color3.fromRGB(255, 255, 255),
            Thickness = 1,
            Type = "Bottom",
        },
        Highlight = {
            Enabled = false,
            Color = Color3.fromRGB(255, 255, 255),
            Transparency = 0.5,
            FillColor = Color3.fromRGB(255, 0, 0),
            FillTransparency = 0.3,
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

function ESP:SetTracerType(type) -- "Bottom" or "Center"
    if type == "Bottom" or type == "Center" then
        Settings.Tracer.Type = type
    end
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

function ESP:SetUpdateRate(rate)
    ESPState.UpdateRate = math.max(1, math.floor(rate))
end

-- ===== Preset API =====

function ESP:ApplyPreset(name)
    local preset = Presets[name]
    if not preset then return false end
    
    if preset.Box then Settings.Box.Enabled = preset.Box.Enabled end
    if preset.Name then Settings.Name.Enabled = preset.Name.Enabled end
    if preset.Health then Settings.Health.Enabled = preset.Health.Enabled end
    if preset.Distance then Settings.Distance.Enabled = preset.Distance.Enabled end
    if preset.Tracer then Settings.Tracer.Enabled = preset.Tracer.Enabled end
    if preset.Highlight then Settings.Highlight.Enabled = preset.Highlight.Enabled end
    if preset.FOVOptimization ~= nil then Settings.FOVOptimization = preset.FOVOptimization end
    if preset.MaxDistance then Settings.MaxDistance = preset.MaxDistance end
    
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
