-- ESP.lua - Passive ESP Module
-- Version: 2.0
-- No Start/Stop, all features controlled by settings

local ESP = {}

-- ============================================================
-- DEPENDENCIES
-- ============================================================
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- ============================================================
-- SETTINGS (All disabled by default)
-- ============================================================
local Settings = {
    -- Features
    Box = false,
    Name = false,
    Health = false,
    Distance = false,
    Tracer = false,
    Highlight = false,
    
    -- Options
    TeamCheck = false,
    MaxDistance = 1000,
}

-- ============================================================
-- STATE
-- ============================================================
local RenderConnection = nil
local Drawings = {} -- [UserId] = { Box, Name, Health, Distance, Tracer, Highlight }

-- ============================================================
-- UTILITY FUNCTIONS
-- ============================================================
local function GetDistance(pos1, pos2)
    return (pos1 - pos2).Magnitude
end

local function IsOnScreen(position)
    if not Camera then return false end
    local screenPos, onScreen = Camera:WorldToScreenPoint(position)
    return onScreen
end

-- ============================================================
-- BOUNDING BOX
-- ============================================================
local function GetBoundingBox(character)
    if not character then return nil end
    
    local head = character:FindFirstChild("Head")
    local root = character:FindFirstChild("HumanoidRootPart") or head
    
    if not head or not root then return nil end
    
    local headPos, headOnScreen = Camera:WorldToScreenPoint(head.Position)
    if not headOnScreen then return nil end
    
    local footPos
    local rootPos, rootOnScreen = Camera:WorldToScreenPoint(root.Position)
    
    if rootOnScreen then
        footPos = rootPos
    else
        local footWorldPos = root.Position - Vector3.new(0, 3, 0)
        footPos, _ = Camera:WorldToScreenPoint(footWorldPos)
        if not footPos then
            footPos = Vector2.new(headPos.X, headPos.Y + 60)
        end
    end
    
    local height = headPos.Y - footPos.Y
    if height <= 0 then
        height = 60
    end
    
    local width = height * 0.4
    width = math.max(width, 20)
    width = math.min(width, 120)
    
    return {
        X = headPos.X - width / 2,
        Y = footPos.Y,
        Width = width,
        Height = height,
        CenterX = headPos.X,
        CenterY = footPos.Y + height / 2,
    }
end

-- ============================================================
-- DRAWING MANAGER
-- ============================================================
local function GetDrawing(playerId, type)
    if not Drawings[playerId] then
        Drawings[playerId] = {}
    end
    return Drawings[playerId][type]
end

local function SetDrawing(playerId, type, drawing)
    if not Drawings[playerId] then
        Drawings[playerId] = {}
    end
    Drawings[playerId][type] = drawing
end

local function ClearPlayerDrawings(playerId)
    local drawings = Drawings[playerId]
    if not drawings then return end
    
    for _, drawing in pairs(drawings) do
        if drawing and drawing.Remove then
            pcall(function() drawing:Remove() end)
        end
    end
    Drawings[playerId] = nil
end

-- ============================================================
-- RENDER FUNCTIONS
-- ============================================================
local function RenderBox(playerId, box)
    if not Settings.Box then
        local drawing = GetDrawing(playerId, "Box")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = GetDrawing(playerId, "Box")
    if not drawing then
        drawing = Drawing.new("Square")
        drawing.Filled = false
        drawing.Thickness = 2
        drawing.Color = Color3.fromRGB(255, 255, 255)
        SetDrawing(playerId, "Box", drawing)
    end
    
    drawing.Size = Vector2.new(box.Width, box.Height)
    drawing.Position = Vector2.new(box.X, box.Y)
    drawing.Visible = true
end

local function RenderName(playerId, player, box)
    if not Settings.Name then
        local drawing = GetDrawing(playerId, "Name")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = GetDrawing(playerId, "Name")
    if not drawing then
        drawing = Drawing.new("Text")
        drawing.Center = true
        drawing.Outline = true
        drawing.OutlineColor = Color3.fromRGB(0, 0, 0)
        drawing.Color = Color3.fromRGB(255, 255, 255)
        drawing.Size = 12
        SetDrawing(playerId, "Name", drawing)
    end
    
    local name = player.DisplayName or player.Name
    drawing.Text = name
    drawing.Position = Vector2.new(box.X + box.Width/2, box.Y - 16)
    drawing.Visible = true
end

local function RenderHealth(playerId, box, healthPercent)
    if not Settings.Health then
        local drawing = GetDrawing(playerId, "Health")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = GetDrawing(playerId, "Health")
    if not drawing then
        drawing = Drawing.new("Square")
        drawing.Filled = true
        drawing.Thickness = 0
        SetDrawing(playerId, "Health", drawing)
    end
    
    local width = 4
    local barX = box.X - width - 4
    local barY = box.Y
    local barHeight = box.Height * healthPercent
    
    drawing.Size = Vector2.new(width, math.max(barHeight, 0))
    drawing.Position = Vector2.new(barX, barY + (box.Height - barHeight))
    drawing.Visible = true
    
    -- Color based on health
    if healthPercent > 0.6 then
        drawing.Color = Color3.fromRGB(0, 255, 0)
    elseif healthPercent > 0.3 then
        drawing.Color = Color3.fromRGB(255, 255, 0)
    else
        drawing.Color = Color3.fromRGB(255, 0, 0)
    end
end

local function RenderDistance(playerId, box, distance)
    if not Settings.Distance then
        local drawing = GetDrawing(playerId, "Distance")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = GetDrawing(playerId, "Distance")
    if not drawing then
        drawing = Drawing.new("Text")
        drawing.Center = true
        drawing.Outline = true
        drawing.OutlineColor = Color3.fromRGB(0, 0, 0)
        drawing.Color = Color3.fromRGB(255, 255, 255)
        drawing.Size = 10
        SetDrawing(playerId, "Distance", drawing)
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
    drawing.Position = Vector2.new(box.X + box.Width/2, box.Y + box.Height + 14)
    drawing.Visible = true
end

local function RenderTracer(playerId, box)
    if not Settings.Tracer then
        local drawing = GetDrawing(playerId, "Tracer")
        if drawing then drawing.Visible = false end
        return
    end
    
    local drawing = GetDrawing(playerId, "Tracer")
    if not drawing then
        drawing = Drawing.new("Line")
        drawing.Thickness = 1
        drawing.Color = Color3.fromRGB(255, 255, 255)
        SetDrawing(playerId, "Tracer", drawing)
    end
    
    local screenSize = Camera.ViewportSize
    local bottomPos = Vector2.new(screenSize.X / 2, screenSize.Y)
    
    drawing.From = bottomPos
    drawing.To = Vector2.new(box.X + box.Width/2, box.Y + box.Height)
    drawing.Visible = true
end

local function RenderHighlight(playerId, character)
    if not Settings.Highlight then
        local drawing = GetDrawing(playerId, "Highlight")
        if drawing and drawing.Enabled ~= nil then
            drawing.Enabled = false
        end
        return
    end
    
    local drawing = GetDrawing(playerId, "Highlight")
    if not drawing then
        drawing = Instance.new("Highlight")
        drawing.Parent = game:GetService("CoreGui")
        drawing.FillColor = Color3.fromRGB(255, 0, 0)
        drawing.FillTransparency = 0.3
        drawing.OutlineColor = Color3.fromRGB(255, 255, 255)
        drawing.OutlineTransparency = 0.5
        SetDrawing(playerId, "Highlight", drawing)
    end
    
    drawing.Adornee = character
    drawing.Enabled = true
end

-- ============================================================
-- MAIN RENDER LOOP
-- ============================================================
local function RenderLoop()
    if not Camera then return end
    
    local localChar = LocalPlayer.Character
    if not localChar or not localChar.PrimaryPart then return end
    
    local localPos = localChar.PrimaryPart.Position
    
    -- Check all players
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then
            ClearPlayerDrawings(player.UserId)
            continue
        end
        
        local character = player.Character
        if not character then
            ClearPlayerDrawings(player.UserId)
            continue
        end
        
        local humanoid = character:FindFirstChild("Humanoid")
        if not humanoid or humanoid.Health <= 0 then
            ClearPlayerDrawings(player.UserId)
            continue
        end
        
        local root = character:FindFirstChild("HumanoidRootPart")
        if not root then
            ClearPlayerDrawings(player.UserId)
            continue
        end
        
        -- Distance check
        local distance = GetDistance(root.Position, localPos)
        if distance > Settings.MaxDistance then
            ClearPlayerDrawings(player.UserId)
            continue
        end
        
        -- Team check
        if Settings.TeamCheck and player.Team == LocalPlayer.Team then
            ClearPlayerDrawings(player.UserId)
            continue
        end
        
        -- Check if on screen
        if not IsOnScreen(root.Position) then
            ClearPlayerDrawings(player.UserId)
            continue
        end
        
        -- Get bounding box
        local box = GetBoundingBox(character)
        if not box then
            ClearPlayerDrawings(player.UserId)
            continue
        end
        
        local playerId = player.UserId
        local healthPercent = humanoid.Health / humanoid.MaxHealth
        
        -- Render all features
        RenderBox(playerId, box)
        RenderName(playerId, player, box)
        RenderHealth(playerId, box, healthPercent)
        RenderDistance(playerId, box, distance)
        RenderTracer(playerId, box)
        RenderHighlight(playerId, character)
    end
end

-- ============================================================
-- INITIALIZATION
-- ============================================================
-- Start render loop automatically
RenderConnection = RunService.RenderStepped:Connect(RenderLoop)

-- ============================================================
-- PUBLIC API
-- ============================================================

-- Feature toggles
function ESP:SetBoxEnabled(enabled)
    Settings.Box = enabled
end

function ESP:SetNameEnabled(enabled)
    Settings.Name = enabled
end

function ESP:SetHealthEnabled(enabled)
    Settings.Health = enabled
end

function ESP:SetDistanceEnabled(enabled)
    Settings.Distance = enabled
end

function ESP:SetTracerEnabled(enabled)
    Settings.Tracer = enabled
end

function ESP:SetHighlightEnabled(enabled)
    Settings.Highlight = enabled
    if not enabled then
        -- Clear all highlights
        for playerId, drawings in pairs(Drawings) do
            if drawings.Highlight and drawings.Highlight.Enabled ~= nil then
                drawings.Highlight.Enabled = false
            end
        end
    end
end

-- Options
function ESP:SetTeamCheck(enabled)
    Settings.TeamCheck = enabled
end

function ESP:SetMaxDistance(distance)
    Settings.MaxDistance = math.max(0, distance)
end

-- Get settings (for debugging/UI)
function ESP:GetSettings()
    return Settings
end

return ESP
