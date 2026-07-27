-- ESP.lua - High Quality ESP Module
-- Version: 2.0
-- Author: Kj's Hub

local ESP = {}

-- ============================================================
-- DEPENDENCIES
-- ============================================================
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- ============================================================
-- SETTINGS
-- ============================================================
local Settings = {
    -- General
    MaxDistance = 1000,
    TeamCheck = true,
    
    -- Box
    Box = {
        Enabled = true,
        Color = Color3.fromRGB(255, 255, 255),
        Thickness = 2,
        CornerSize = 4,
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

-- ============================================================
-- CACHE SYSTEM
-- ============================================================
local Cache = {
    Players = {},      -- [UserId] = { Player, Character, Humanoid, RootPart }
    Drawings = {},     -- [UserId] = { Box, Name, Health, Distance, Tracer, Highlight }
    Connections = {},  -- { RenderStepped, PlayerAdded, PlayerRemoving }
}

local ESPState = {
    Enabled = false,
    FrameCount = 0,
    UpdateRate = 1,    -- Update every N frames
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

-- ============================================================
-- DRAWING MANAGER
-- ============================================================
local DrawingManager = {}

function DrawingManager:Create(type)
    return Drawing.new(type)
end

function DrawingManager:Remove(drawing)
    if drawing and drawing.Remove then
        pcall(function() drawing:Remove() end)
    end
end

function DrawingManager:ClearPlayer(playerId)
    local drawings = Cache.Drawings[playerId]
    if not drawings then return end
    
    for _, drawing in pairs(drawings) do
        self:Remove(drawing)
    end
    Cache.Drawings[playerId] = nil
end

function DrawingManager:ClearAll()
    for playerId, _ in pairs(Cache.Drawings) do
        self:ClearPlayer(playerId)
    end
    Cache.Drawings = {}
end

-- ============================================================
-- PLAYER CACHE
-- ============================================================
local PlayerCache = {}

function PlayerCache:Add(player)
    if Cache.Players[player.UserId] then return end
    
    Cache.Players[player.UserId] = {
        Player = player,
        Character = nil,
        Humanoid = nil,
        RootPart = nil,
        Position = Vector3.new(),
        Distance = math.huge,
        IsValid = false,
        LastUpdate = 0,
    }
    
    -- Connect CharacterAdded
    player.CharacterAdded:Connect(function(character)
        self:UpdateCharacter(player, character)
    end)
    
    -- Update if character exists
    if player.Character then
        self:UpdateCharacter(player, player.Character)
    end
end

function PlayerCache:Remove(player)
    local data = Cache.Players[player.UserId]
    if not data then return end
    
    -- Clear drawings
    DrawingManager:ClearPlayer(player.UserId)
    
    -- Remove from cache
    Cache.Players[player.UserId] = nil
end

function PlayerCache:UpdateCharacter(player, character)
    local data = Cache.Players[player.UserId]
    if not data then return end
    
    data.Character = character
    data.Humanoid = character:FindFirstChild("Humanoid")
    data.RootPart = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
    data.IsValid = false
end

function PlayerCache:Update(player)
    local data = Cache.Players[player.UserId]
    if not data then return end
    
    -- Validate player
    if not player or player == LocalPlayer then
        data.IsValid = false
        return
    end
    
    if not data.Character or not data.RootPart then
        data.IsValid = false
        return
    end
    
    local humanoid = data.Humanoid
    if not humanoid or humanoid.Health <= 0 then
        data.IsValid = false
        return
    end
    
    -- Update position & distance
    data.Position = data.RootPart.Position
    
    local localChar = LocalPlayer.Character
    if localChar and localChar.PrimaryPart then
        data.Distance = GetDistance(data.Position, localChar.PrimaryPart.Position)
    else
        data.Distance = math.huge
    end
    
    data.IsValid = true
end

function PlayerCache:GetValidPlayers()
    local valid = {}
    
    for userId, data in pairs(Cache.Players) do
        if data.IsValid then
            table.insert(valid, data)
        end
    end
    
    return valid
end

function PlayerCache:GetData(player)
    return Cache.Players[player.UserId]
end

-- ============================================================
-- BOUNDING BOX CALCULATOR
-- ============================================================
local BoundingBox = {}

function BoundingBox:Calculate(character)
    if not character then return nil end
    
    local head = character:FindFirstChild("Head")
    if not head then return nil end
    
    -- Get all visible parts
    local parts = {}
    for _, part in ipairs(character:GetChildren()) do
        if part:IsA("BasePart") and part.Transparency < 1 then
            table.insert(parts, part)
        end
    end
    
    if #parts == 0 then return nil end
    
    -- Calculate bounds in screen space
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    
    for _, part in ipairs(parts) do
        local pos, onScreen = Camera:WorldToScreenPoint(part.Position)
        if onScreen then
            -- Get part extents
            local size = part.Size
            local center = pos
            
            -- Check 8 corners of the part
            local offsets = {
                Vector3.new(-1, -1, -1),
                Vector3.new( 1, -1, -1),
                Vector3.new(-1,  1, -1),
                Vector3.new( 1,  1, -1),
                Vector3.new(-1, -1,  1),
                Vector3.new( 1, -1,  1),
                Vector3.new(-1,  1,  1),
                Vector3.new( 1,  1,  1),
            }
            
            for _, offset in ipairs(offsets) do
                local worldPos = part.Position + (offset * size / 2)
                local screenPos, onScreen2 = Camera:WorldToScreenPoint(worldPos)
                
                if onScreen2 then
                    minX = math.min(minX, screenPos.X)
                    minY = math.min(minY, screenPos.Y)
                    maxX = math.max(maxX, screenPos.X)
                    maxY = math.max(maxY, screenPos.Y)
                end
            end
        end
    end
    
    if minX == math.huge then return nil end
    
    -- Add padding
    local padding = 2
    return {
        X = minX - padding,
        Y = minY - padding,
        Width = maxX - minX + padding * 2,
        Height = maxY - minY + padding * 2,
    }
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
        if drawing then
            drawing.Visible = false
        end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Box")
    if not drawing then
        drawing = DrawingManager:Create("Square")
        drawing.Filled = false
        drawing.Thickness = Settings.Box.Thickness
        self:SetDrawing(playerId, "Box", drawing)
    end
    
    -- Update box
    drawing.Size = Vector2.new(box.Width, box.Height)
    drawing.Position = Vector2.new(box.X, box.Y)
    drawing.Thickness = Settings.Box.Thickness
    drawing.Visible = true
    
    -- Color based on distance
    local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
    local color = Settings.Box.Color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    drawing.Color = color
    
    return drawing
end

function Renderer:RenderName(playerId, player, box, distance, health)
    if not Settings.Name.Enabled then
        local drawing = self:GetDrawing(playerId, "Name")
        if drawing then
            drawing.Visible = false
        end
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
    
    -- Build name text
    local name = player.DisplayName or player.Name
    if Settings.Name.ShowHealth then
        name = string.format("%s | %d HP", name, math.floor(health))
    end
    
    drawing.Text = name
    drawing.Position = Vector2.new(box.X + box.Width/2, box.Y - Settings.Name.Size - 4)
    drawing.Size = Settings.Name.Size
    drawing.Visible = true
    
    -- Color based on health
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
        if drawing then
            drawing.Visible = false
        end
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
    
    -- Color based on health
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
        if drawing then
            drawing.Visible = false
        end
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
    drawing.Position = Vector2.new(box.X + box.Width/2, box.Y + box.Height + Settings.Distance.Size + 4)
    drawing.Size = Settings.Distance.Size
    drawing.Visible = true
    
    -- Color based on distance
    local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
    drawing.Color = Settings.Distance.Color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    
    return drawing
end

function Renderer:RenderTracer(playerId, box)
    if not Settings.Tracer.Enabled then
        local drawing = self:GetDrawing(playerId, "Tracer")
        if drawing then
            drawing.Visible = false
        end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Tracer")
    if not drawing then
        drawing = DrawingManager:Create("Line")
        drawing.Thickness = Settings.Tracer.Thickness
        self:SetDrawing(playerId, "Tracer", drawing)
    end
    
    local screenSize = Camera.ViewportSize
    local bottomPos = Vector2.new(screenSize.X / 2, screenSize.Y)
    
    drawing.From = bottomPos
    drawing.To = Vector2.new(box.X + box.Width/2, box.Y + box.Height)
    drawing.Thickness = Settings.Tracer.Thickness
    drawing.Color = Settings.Tracer.Color
    drawing.Visible = true
    
    return drawing
end

function Renderer:RenderHighlight(playerId, character, distance)
    if not Settings.Highlight.Enabled then
        local drawing = self:GetDrawing(playerId, "Highlight")
        if drawing then
            if drawing.Enabled ~= nil then
                drawing.Enabled = false
            end
        end
        return
    end
    
    local drawing = self:GetDrawing(playerId, "Highlight")
    if not drawing then
        drawing = Instance.new("Highlight")
        drawing.FillColor = Settings.Highlight.FillColor
        drawing.FillTransparency = Settings.Highlight.FillTransparency
        drawing.OutlineColor = Settings.Highlight.Color
        drawing.OutlineTransparency = Settings.Highlight.Transparency
        self:SetDrawing(playerId, "Highlight", drawing)
    end
    
    drawing.Adornee = character
    drawing.Enabled = true
    
    -- Color based on distance
    local factor = Clamp(distance / Settings.MaxDistance, 0, 1)
    drawing.OutlineColor = Settings.Highlight.Color:Lerp(Color3.fromRGB(255, 0, 0), factor * 0.5)
    
    return drawing
end

-- ============================================================
-- MAIN ESP ENGINE
-- ============================================================
local ESPEngine = {}

function ESPEngine:Init()
    -- Connect events
    Cache.Connections.PlayerAdded = Players.PlayerAdded:Connect(function(player)
        if player ~= LocalPlayer then
            PlayerCache:Add(player)
        end
    end)
    
    Cache.Connections.PlayerRemoving = Players.PlayerRemoving:Connect(function(player)
        PlayerCache:Remove(player)
    end)
    
    -- Add existing players
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            PlayerCache:Add(player)
        end
    end
end

function ESPEngine:Update()
    -- Update player cache
    for userId, data in pairs(Cache.Players) do
        PlayerCache:Update(data.Player)
    end
end

function ESPEngine:Render()
    if not ESPState.Enabled then return end
    if not Camera then return end
    
    -- Rate limiting
    ESPState.FrameCount = ESPState.FrameCount + 1
    if ESPState.FrameCount < ESPState.UpdateRate then
        return
    end
    ESPState.FrameCount = 0
    
    -- Update player data
    self:Update()
    
    -- Get valid players
    local players = PlayerCache:GetValidPlayers()
    
    for _, data in ipairs(players) do
        local player = data.Player
        local character = data.Character
        local humanoid = data.Humanoid
        local distance = data.Distance
        
        -- Distance check
        if distance > Settings.MaxDistance then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        -- Team check
        if Settings.TeamCheck and player.Team == LocalPlayer.Team then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        -- Calculate bounding box
        local box = BoundingBox:Calculate(character)
        if not box then
            DrawingManager:ClearPlayer(player.UserId)
            continue
        end
        
        local health = humanoid.Health
        local maxHealth = humanoid.MaxHealth
        local healthPercent = Clamp(health / maxHealth, 0, 1)
        local playerId = player.UserId
        
        -- Render features
        Renderer:RenderBox(playerId, box, distance)
        Renderer:RenderName(playerId, player, box, distance, health)
        Renderer:RenderHealth(playerId, box, healthPercent)
        Renderer:RenderDistance(playerId, box, distance)
        Renderer:RenderTracer(playerId, box)
        Renderer:RenderHighlight(playerId, character, distance)
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Start ESP
function ESP:Start()
    if ESPState.Enabled then return end
    
    ESPState.Enabled = true
    
    -- Clear old cache
    DrawingManager:ClearAll()
    
    -- Initialize
    ESPEngine:Init()
    
    -- Start render loop
    Cache.Connections.RenderStepped = RunService.RenderStepped:Connect(function()
        ESPEngine:Render()
    end)
    
    print("[ESP] Started")
end

--- Stop ESP
function ESP:Stop()
    if not ESPState.Enabled then return end
    
    ESPState.Enabled = false
    
    -- Disconnect render loop
    if Cache.Connections.RenderStepped then
        Cache.Connections.RenderStepped:Disconnect()
        Cache.Connections.RenderStepped = nil
    end
    
    -- Disconnect player events
    if Cache.Connections.PlayerAdded then
        Cache.Connections.PlayerAdded:Disconnect()
        Cache.Connections.PlayerAdded = nil
    end
    if Cache.Connections.PlayerRemoving then
        Cache.Connections.PlayerRemoving:Disconnect()
        Cache.Connections.PlayerRemoving = nil
    end
    
    -- Clear all drawings
    DrawingManager:ClearAll()
    
    -- Clear cache
    Cache.Players = {}
    
    print("[ESP] Stopped")
end

--- Toggle ESP
function ESP:Toggle()
    if ESPState.Enabled then
        ESP:Stop()
    else
        ESP:Start()
    end
end

--- Check if ESP is enabled
function ESP:IsEnabled()
    return ESPState.Enabled
end

--- Get settings table
function ESP:GetSettings()
    return Settings
end

--- Reset all settings to default
function ESP:ResetSettings()
    Settings = {
        MaxDistance = 1000,
        TeamCheck = true,
        Box = {
            Enabled = true,
            Color = Color3.fromRGB(255, 255, 255),
            Thickness = 2,
            CornerSize = 4,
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

return ESP
