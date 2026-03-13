--[[
    Map Display - Client Side (Optimized)
    Uses pre-rendered top-down map images for maximum performance
--]]

if not MapDisplay then return end

-- Localize globals for performance
local LocalPlayer, CurTime, ScrW, ScrH = LocalPlayer, CurTime, ScrW, ScrH
local surface, draw, math, table, pairs, ipairs, IsValid = surface, draw, math, table, pairs, ipairs, IsValid
local render, cam, Material, file = render, cam, Material, file

-- State
local MapEnabled = true
local LastUpdate = 0
local PlayerPositions = {}
local MapMaterial = nil
local MapData = {
    loaded = false,
    name = "",
    bounds = {min = Vector(-4096, -4096, 0), max = Vector(4096, 4096, 0)},
    size = {w = 0, h = 0},
    scale = 1,
    offset = {x = 0, y = 0}
}

-- Cache
local Config = MapDisplay.Config

--[[
    Map Image System
--]]

-- Try to load map image from materials/mapdisplay/maps/
local function LoadMapImage()
    local mapName = game.GetMap()
    local materialPath = "mapdisplay/maps/" .. mapName .. ".png"
    
    -- Check if file exists
    if not file.Exists("materials/" .. materialPath, "GAME") then
        print("[MapDisplay] No map image found for: " .. mapName)
        print("[MapDisplay] Expected: materials/" .. materialPath)
        MapMaterial = nil
        MapData.loaded = false
        return false
    end
    
    -- Load material
    MapMaterial = Material(materialPath, "smooth noclamp")
    
    -- Get texture dimensions
    local tex = MapMaterial:GetTexture("$basetexture")
    if tex then
        MapData.size.h = tex:Height()
    else
        MapData.size.w = 1024
        MapData.size.h = 1024
    end
    
    MapData.loaded = true
    MapData.name = mapName
    
    print("[MapDisplay] Loaded map image: " .. materialPath)
    print("[MapDisplay] Resolution: " .. MapData.size.w .. "x" .. MapData.size.h)
    
    return true
end

-- World bounds detection (for coordinate mapping)
local function DetectMapBounds()
    local minVec, maxVec = Vector(99999, 99999, 0), Vector(-99999, -99999, 0)
    
    local spawnClasses = {
        "info_player_start", "info_player_deathmatch",
        "info_player_combine", "info_player_rebel",
        "info_player_counterterrorist", "info_player_terrorist"
    }
    
    local found = false
    for _, class in ipairs(spawnClasses) do
        for _, ent in ipairs(ents.FindByClass(class)) do
            if IsValid(ent) then
                local pos = ent:GetPos()
                minVec.x = math.min(minVec.x, pos.x)
                minVec.y = math.min(minVec.y, pos.y)
                maxVec.x = math.max(maxVec.x, pos.x)
                maxVec.y = math.max(maxVec.y, pos.y)
                found = true
            end
        end
    end
    
    if found then
        -- Add padding
        local padding = 512
        MapData.bounds.min = Vector(minVec.x - padding, minVec.y - padding, 0)
        MapData.bounds.max = Vector(maxVec.x + padding, maxVec.y + padding, 0)
    else
        -- Fallback to default
        MapData.bounds.min = Vector(-4096, -4096, 0)
        MapData.bounds.max = Vector(4096, 4096, 0)
    end
    
    -- Calculate scale factors
    local worldW = MapData.bounds.max.x - MapData.bounds.min.x
    local worldH = MapData.bounds.max.y - MapData.bounds.min.y
    
    MapData.scale = math.max(worldW, worldH) -- Uniform scale
    MapData.offset.x = MapData.bounds.min.x
    MapData.offset.y = MapData.bounds.min.y
    
    print("[MapDisplay] World bounds: " .. tostring(MapData.bounds.min) .. " to " .. tostring(MapData.bounds.max))
end

--[[
    Coordinate Conversion
--]]

-- Convert world position to map UV coordinates (0-1)
local function WorldToUV(worldPos)
    local relativeX = (worldPos.x - MapData.offset.x) / MapData.scale
    local relativeY = (worldPos.y - MapData.offset.y) / MapData.scale
    
    -- Clamp to 0-1
    return 
        math.Clamp(relativeX, 0, 1),
        math.Clamp(relativeY, 0, 1)
end

-- Convert world position to screen map coordinates
local function WorldToMap(worldPos, mapX, mapY, mapSize)
    local u, v = WorldToUV(worldPos)
    
    -- V is inverted for screen coordinates
    return 
        mapX + u * mapSize,
        mapY + (1 - v) * mapSize
end

--[[
    Rendering Functions
--]]

local function GetMapPosition()
    local screenW, screenH = ScrW(), ScrH()
    local size = Config.MapSize
    local mx, my = Config.MarginX, Config.MarginY
    
    if Config.Position == "top_left" then
        return mx, my
    elseif Config.Position == "top_right" then
        return screenW - size - mx, my
    elseif Config.Position == "bottom_left" then
        return mx, screenH - size - my
    else -- bottom_right
        return screenW - size - mx, screenH - size - my
    end
end

local function DrawMapBackground(x, y, size)
    -- Background
    surface.SetDrawColor(Config.BackgroundColor)
    surface.DrawRect(x, y, size, size)
    
    -- Border
    surface.SetDrawColor(Config.BorderColor)
    surface.DrawOutlinedRect(x, y, size, size, 2)
end

local function DrawMapImage(x, y, size, rotation, playerPos)
    if not MapData.loaded or not MapMaterial then
        -- ... placeholder code ...
        return
    end
    
    local viewRange = 2000
    local halfView = viewRange / MapData.scale / 2
    
    -- Calculate desired view region
    local playerU, playerV = WorldToUV(playerPos)
    
    -- Calculate raw UV bounds
    local u1_raw = playerU - halfView
    local v1_raw = playerV - halfView
    local u2_raw = playerU + halfView
    local v2_raw = playerV + halfView
    
    -- Check if we're at the edge
    local atEdge = (u1_raw < 0 or u2_raw > 1 or v1_raw < 0 or v2_raw > 1)
    
    if atEdge then
        -- At edge: Use a fixed-size window that doesn't stretch
        -- Instead of clamping UVs, we shrink the draw area
        
        local visibleU1 = math.max(0, u1_raw)
        local visibleV1 = math.max(0, v1_raw)
        local visibleU2 = math.min(1, u2_raw)
        local visibleV2 = math.min(1, v2_raw)
        
        local uvWidth = visibleU2 - visibleU1
        local uvHeight = visibleV2 - visibleV1
        
        -- Calculate screen coverage ratio
        local coverageX = uvWidth / (u2_raw - u1_raw)
        local coverageY = uvHeight / (v2_raw - v1_raw)
        
        -- Calculate draw dimensions (may be smaller than full size)
        local drawW = size * coverageX
        local drawH = size * coverageY
        
        -- Center the visible portion
        local drawX = x + (size - drawW) / 2
        local drawY = y + (size - drawH) / 2
        
        surface.SetMaterial(MapMaterial)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.DrawTexturedRectUV(drawX, drawY, drawW, drawH, visibleU1, 1-visibleV2, visibleU2, 1-visibleV1)
        
        -- Draw background for the "out of bounds" areas
        surface.SetDrawColor(20, 20, 20, 255)
        if drawX > x then
            surface.DrawRect(x, y, drawX - x, size) -- Left
        end
        if drawX + drawW < x + size then
            surface.DrawRect(drawX + drawW, y, x + size - (drawX + drawW), size) -- Right
        end
        if drawY > y then
            surface.DrawRect(drawX, y, drawW, drawY - y) -- Top
        end
        if drawY + drawH < y + size then
            surface.DrawRect(drawX, drawY + drawH, drawW, y + size - (drawY + drawH)) -- Bottom
        end
    else
        -- Not at edge: Standard full-size draw with scrolling UVs
        surface.SetMaterial(MapMaterial)
        surface.SetDrawColor(255, 255, 255, 255)
        surface.DrawTexturedRectUV(x, y, size, size, u1_raw, 1-v2_raw, u2_raw, 1-v1_raw)
    end
end

local function DrawPlayers(x, y, size, playerPos, rotation)
    local viewRange = 2000
    local scale = size / viewRange
    
    for _, plyData in ipairs(PlayerPositions) do
        -- Calculate relative position to local player
        local relative = plyData.pos - playerPos
        local dist = relative:Length2D()
        
        -- Skip if too far
        if dist <= viewRange * 0.7 then
            -- Transform to map coordinates
            local mapX, mapY
            
            if Config.RotateWithPlayer and rotation then
                -- Rotate around center
                local angle = math.rad(rotation)
                local cosA, sinA = math.cos(-angle), math.sin(-angle)
                
                local rotX = relative.x * cosA - relative.y * sinA
                local rotY = relative.x * sinA + relative.y * cosA
                
                mapX = x + size / 2 + rotX * scale
                mapY = y + size / 2 - rotY * scale -- Y inverted
            else
                mapX, mapY = WorldToMap(plyData.pos, x, y, size)
            end
            
            -- Check bounds
            if mapX >= x and mapX <= x + size and mapY >= y and mapY <= y + size then
        
                -- Draw dot
                local color = plyData.isLocal and Config.PlayerColor or Config.OtherPlayerColor
                local dotSize = plyData.isLocal and 8 or 6
                
                surface.SetDrawColor(color)
                surface.DrawRect(mapX - dotSize / 2, mapY - dotSize / 2, dotSize, dotSize)
                
                -- Direction indicator for local player
                if plyData.isLocal then
                    local yaw = plyData.angle.yaw
                    if Config.RotateWithPlayer then
                        yaw = 0 -- Always point up when map rotates
                    else
                        yaw = yaw - (rotation or 0)
                    end
                    
                    local rad = math.rad(yaw)
                    local lineLen = 10
                    local endX = mapX + math.sin(rad) * lineLen
                    local endY = mapY - math.cos(rad) * lineLen
                    
                    surface.SetDrawColor(color)
                    surface.DrawLine(mapX, mapY, endX, endY)
                end
                
                -- Name
                if Config.ShowPlayerNames and not plyData.isLocal then
                    surface.SetFont("DefaultSmall")
                    surface.SetTextColor(255, 255, 255, 255)
                    local tw, _ = surface.GetTextSize(plyData.name)
                    surface.SetTextPos(mapX - tw / 2, mapY + 6)
                    surface.DrawText(plyData.name)
                end
            end
        end
    end
end

local function DrawCompass(x, y, size, rotation)
    if not Config.ShowCompass then return end
    
    local centerX, centerY = x + size / 2, y + size / 2
    local radius = size / 2 - 20
    
    local directions = {{0, "N"}, {90, "E"}, {180, "S"}, {270, "W"}}
    surface.SetFont("DefaultSmall")
    
    for _, dir in ipairs(directions) do
        local angle = math.rad(dir[1] - (rotation or 0))
        local dx = centerX + math.sin(angle) * radius
        local dy = centerY - math.cos(angle) * radius
        
        local tw, th = surface.GetTextSize(dir[2])
        surface.SetTextColor(255, 255, 255, 255)
        surface.SetTextPos(dx - tw / 2, dy - th / 2)
        surface.DrawText(dir[2])
    end
end

--[[
    Main HUD Hook
--]]

local function HUDPaint()
    if not MapEnabled then return end
    if gui.IsGameUIVisible() or gui.IsConsoleVisible() then return end
    
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    
    local pos = ply:GetPos()
    local ang = ply:EyeAngles()
    local mapX, mapY = GetMapPosition()
    local mapSize = Config.MapSize
    
    -- Scissor rect for clipping (FAST!)
    render.SetScissorRect(mapX, mapY, mapX + mapSize, mapY + mapSize, true)
    
    -- Draw layers
    DrawMapBackground(mapX, mapY, mapSize)
    DrawMapImage(mapX, mapY, mapSize, ang.yaw, pos)
    
    -- Experimental: Draw walls if enabled
    if Config.EnableWallDetection and MapDisplay.Experimental.DrawWalls then
        MapDisplay.Experimental.DrawWalls(mapX, mapY, mapSize, pos, mapSize / 2000)
    end
    
    DrawPlayers(mapX, mapY, mapSize, pos, ang.yaw)
    DrawCompass(mapX, mapY, mapSize, Config.RotateWithPlayer and ang.yaw or 0)
    
    -- Disable scissor
    render.SetScissorRect(0, 0, 0, 0, false)
    
    -- Overlay info
    surface.SetFont("DefaultSmall")
    surface.SetTextColor(200, 200, 200, 255)
    surface.SetTextPos(mapX, mapY - 15)
    surface.DrawText("Map - Press 'M' to toggle")
end

--[[
    Player Position Updates
--]]

local function UpdatePlayerPositions()
    PlayerPositions = {}
    local localPly = LocalPlayer()
    
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Alive() then
            table.insert(PlayerPositions, {
                player = ply,
                pos = ply:GetPos(),
                angle = ply:EyeAngles(),
                isLocal = ply == localPly,
                name = ply:Nick()
            })
        end
    end
end

local function Think()
    local now = CurTime()
    if now - LastUpdate >= Config.UpdateInterval then
        LastUpdate = now
        if MapEnabled then
            UpdatePlayerPositions()
        end
    end
end

--[[
    Commands & Binds
--]]

concommand.Add("mapdisplay_toggle", function()
    MapEnabled = not MapEnabled
    print("[MapDisplay] " .. (MapEnabled and "Enabled" or "Disabled"))
end)

concommand.Add("mapdisplay_pos", function(_, _, args)
    local pos = args[1]
    local valid = {top_left = true, top_right = true, bottom_left = true, bottom_right = true}
    if valid[pos] then
        Config.Position = pos
        print("[MapDisplay] Position: " .. pos)
    else
        print("Usage: mapdisplay_pos <top_left|top_right|bottom_left|bottom_right>")
    end
end)

concommand.Add("mapdisplay_size", function(_, _, args)
    local size = tonumber(args[1])
    if size and size >= 100 and size <= 600 then
        Config.MapSize = size
        print("[MapDisplay] Size: " .. size)
    else
        print("Usage: mapdisplay_size <100-600>")
    end
end)

concommand.Add("mapdisplay_rotate", function()
    Config.RotateWithPlayer = not Config.RotateWithPlayer
    print("[MapDisplay] Rotation: " .. (Config.RotateWithPlayer and "ON" or "OFF"))
end)

concommand.Add("mapdisplay_names", function()
    Config.ShowPlayerNames = not Config.ShowPlayerNames
    print("[MapDisplay] Names: " .. (Config.ShowPlayerNames and "ON" or "OFF"))
end)

-- Experimental toggle
concommand.Add("mapdisplay_experimental_walls", function()
    Config.EnableWallDetection = not Config.EnableWallDetection
    print("[MapDisplay] Wall detection: " .. (Config.EnableWallDetection and "ENABLED (LAG WARNING!)" or "OFF"))
    
    if Config.EnableWallDetection then
        -- Load experimental module
        include("mapdisplay/cl_experimental.lua")
    end
end)

--[[
    Initialization
--]]

local function Initialize()
    print("[MapDisplay] Initializing optimized minimap...")
    
    LoadMapImage()
    DetectMapBounds()
    
    hook.Add("HUDPaint", "MapDisplay_HUD", HUDPaint)
    hook.Add("Think", "MapDisplay_Think", Think)
    
    print("[MapDisplay] Ready! Place map images in materials/mapdisplay/maps/<mapname>.png")
    print("[MapDisplay] Current map: " .. game.GetMap())
end

hook.Add("InitPostEntity", "MapDisplay_Init", Initialize)

if LocalPlayer() and IsValid(LocalPlayer()) then
    Initialize()
end