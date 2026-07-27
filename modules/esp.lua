-- ESP.lua - Passive ESP Module
-- Version: 2.4 (Optimized)
-- No Start/Stop, all features controlled by settings

local ESP = {}

-- ============================================================
-- DEPENDENCIES
-- ============================================================
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local CoreGui = game:GetService("CoreGui")

-- ============================================================
-- SETTINGS (All disabled by default)
-- ============================================================
local Settings = {
    Name = false,
    Distance = false,
    Tracer = false,
    Highlight = false,
}

-- ============================================================
-- STATE
-- ============================================================
local RenderConnection = nil
local Drawings = {} -- [UserId] = { Name, Distance, Tracer, Highlight }

-- ============================================================
-- UTILITY FUNCTIONS
-- ============================================================
local function GetDistance(pos1, pos2)
    return (pos1 - pos2).Magnitude
end

-- ============================================================
-- POSITION CALCULATOR (Optimized - only what's needed)
-- ============================================================
local function GetScreenPositions(character)
    if not character then return nil, nil end

    local Camera = workspace.CurrentCamera
    if not Camera then return nil, nil end

    local head = character:FindFirstChild("Head")
    local root = character:FindFirstChild("HumanoidRootPart") or head

    if not head or not root then return nil, nil end

    local headPos, headOnScreen = Camera:WorldToScreenPoint(head.Position)
    if not headOnScreen then return nil, nil end

    local rootPos, rootOnScreen = Camera:WorldToScreenPoint(root.Position)
    if not rootOnScreen then
        -- Estimate root position from head
        rootPos = Vector2.new(headPos.X, headPos.Y + 30)
    end

    return headPos, rootPos
end

-- ============================================================
-- DRAWING MANAGER (No Remove on every frame)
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

local function HidePlayerDrawings(playerId)
    local drawings = Drawings[playerId]
    if not drawings then return end

    for _, drawing in pairs(drawings) do
        if drawing and drawing.Visible ~= nil then
            drawing.Visible = false
        elseif drawing and drawing.Enabled ~= nil then
            drawing.Enabled = false
        end
    end
end

local function ClearPlayerDrawings(playerId)
    local drawings = Drawings[playerId]
    if not drawings then return end

    for _, drawing in pairs(drawings) do
        if drawing and drawing.Remove then
            pcall(function() drawing:Remove() end)
        elseif drawing and drawing.Enabled ~= nil then
            pcall(function() drawing.Enabled = false end)
        end
    end
    Drawings[playerId] = nil
end

local function ClearAllDrawings()
    for playerId, _ in pairs(Drawings) do
        ClearPlayerDrawings(playerId)
    end
    Drawings = {}
end

-- ============================================================
-- RENDER FUNCTIONS (Only called when enabled)
-- ============================================================
local function RenderName(playerId, player, headPos)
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
    drawing.Position = Vector2.new(headPos.X, headPos.Y - 16)
    drawing.Visible = true
end

local function RenderDistance(playerId, rootPos, distance)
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
    drawing.Position = Vector2.new(rootPos.X, rootPos.Y + 20)
    drawing.Visible = true
end

local function RenderTracer(playerId, rootPos)
    local drawing = GetDrawing(playerId, "Tracer")
    if not drawing then
        drawing = Drawing.new("Line")
        drawing.Thickness = 1
        drawing.Color = Color3.fromRGB(255, 255, 255)
        SetDrawing(playerId, "Tracer", drawing)
    end

    local Camera = workspace.CurrentCamera
    if not Camera then return end

    local screenSize = Camera.ViewportSize
    local bottomPos = Vector2.new(screenSize.X / 2, screenSize.Y)

    drawing.From = bottomPos
    drawing.To = Vector2.new(rootPos.X, rootPos.Y)
    drawing.Visible = true
end

local function RenderHighlight(playerId, character)
    local drawing = GetDrawing(playerId, "Highlight")
    if not drawing then
        drawing = Instance.new("Highlight")
        drawing.Parent = CoreGui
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
    local Camera = workspace.CurrentCamera
    if not Camera then return end

    local localChar = LocalPlayer.Character
    if not localChar or not localChar.PrimaryPart then
        -- Hide all drawings if local player doesn't have character
        for playerId, _ in pairs(Drawings) do
            HidePlayerDrawings(playerId)
        end
        return
    end

    local localPos = localChar.PrimaryPart.Position

    -- Check all players
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then
            HidePlayerDrawings(player.UserId)
            continue
        end

        local character = player.Character
        if not character then
            HidePlayerDrawings(player.UserId)
            continue
        end

        local humanoid = character:FindFirstChild("Humanoid")
        if not humanoid or humanoid.Health <= 0 then
            HidePlayerDrawings(player.UserId)
            continue
        end

        local root = character:FindFirstChild("HumanoidRootPart")
        if not root then
            HidePlayerDrawings(player.UserId)
            continue
        end

        -- Check if on screen
        local rootScreenPos, onScreen = Camera:WorldToScreenPoint(root.Position)
        if not onScreen then
            HidePlayerDrawings(player.UserId)
            continue
        end

        -- Get screen positions
        local headPos, rootPos = GetScreenPositions(character)
        if not headPos or not rootPos then
            HidePlayerDrawings(player.UserId)
            continue
        end

        local playerId = player.UserId
        local hasAnyFeature = false

        -- Only render enabled features
        if Settings.Name then
            RenderName(playerId, player, headPos)
            hasAnyFeature = true
        end

        if Settings.Distance then
            local distance = GetDistance(root.Position, localPos)
            RenderDistance(playerId, rootPos, distance)
            hasAnyFeature = true
        end

        if Settings.Tracer then
            RenderTracer(playerId, rootPos)
            hasAnyFeature = true
        end

        if Settings.Highlight then
            RenderHighlight(playerId, character)
            hasAnyFeature = true
        end

        -- Hide all drawings for this player if no features are enabled
        if not hasAnyFeature then
            HidePlayerDrawings(playerId)
        end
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
function ESP:SetNameEnabled(enabled)
    Settings.Name = enabled
    if not enabled then
        -- Hide name drawings
        for playerId, drawings in pairs(Drawings) do
            if drawings.Name and drawings.Name.Visible ~= nil then
                drawings.Name.Visible = false
            end
        end
    end
end

function ESP:SetDistanceEnabled(enabled)
    Settings.Distance = enabled
    if not enabled then
        for playerId, drawings in pairs(Drawings) do
            if drawings.Distance and drawings.Distance.Visible ~= nil then
                drawings.Distance.Visible = false
            end
        end
    end
end

function ESP:SetTracerEnabled(enabled)
    Settings.Tracer = enabled
    if not enabled then
        for playerId, drawings in pairs(Drawings) do
            if drawings.Tracer and drawings.Tracer.Visible ~= nil then
                drawings.Tracer.Visible = false
            end
        end
    end
end

function ESP:SetHighlightEnabled(enabled)
    Settings.Highlight = enabled
    if not enabled then
        for playerId, drawings in pairs(Drawings) do
            if drawings.Highlight and drawings.Highlight.Enabled ~= nil then
                drawings.Highlight.Enabled = false
            end
        end
    end
end

-- Get settings (for debugging/UI)
function ESP:GetSettings()
    return Settings
end

-- Cleanup function (for when script is re-executed)
function ESP:Destroy()
    if RenderConnection then
        RenderConnection:Disconnect()
        RenderConnection = nil
    end
    ClearAllDrawings()
    print("[ESP] Destroyed")
end

return ESP
