-- ESP.lua - Passive ESP Module
-- Version: 2.3.1
-- No Start/Stop, all features controlled by settings
-- Cleaned: removed dead code only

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
-- SETTINGS (All disabled by default)
-- ============================================================
local Settings = {
    -- Features (only what's available in UI)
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

local function IsOnScreen(position)
    if not Camera then return false end
    local _, onScreen = Camera:WorldToScreenPoint(position)
    return onScreen
end

-- ============================================================
-- SCREEN RECT (Simplified for Name & Distance)
-- ============================================================
local function GetPlayerPosition(character)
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
-- RENDER FUNCTIONS
-- ============================================================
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
    if not Camera then return end

    local localChar = LocalPlayer.Character
    if not localChar or not localChar.PrimaryPart then
        -- Clear all drawings if local player doesn't have character
        for playerId, _ in pairs(Drawings) do
            ClearPlayerDrawings(playerId)
        end
        return
    end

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

        -- Check if on screen
        if not IsOnScreen(root.Position) then
            ClearPlayerDrawings(player.UserId)
            continue
        end

        -- Get position for rendering
        local box = GetPlayerPosition(character)
        if not box then
            ClearPlayerDrawings(player.UserId)
            continue
        end

        local playerId = player.UserId
        local distance = GetDistance(root.Position, localPos)

        -- Render all features
        RenderName(playerId, player, box)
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
function ESP:SetNameEnabled(enabled)
    Settings.Name = enabled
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
