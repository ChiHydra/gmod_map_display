--[[
    Map Display - Experimental Features
    Wall detection and real-time entity tracking (PERFORMANCE HEAVY!)
    Only load this if EnableWallDetection is true
--]]

if not MapDisplay or not MapDisplay.Config.EnableWallDetection then return end

print("[MapDisplay] Loading experimental wall detection...")

local Experimental = MapDisplay.Experimental
local WallCache = {}
local LastWallUpdate = 0

-- Simplified wall scanning (still expensive!)
local function ScanWalls(centerPos)
    local walls = {}
    local radius = Experimental.WallScanRadius or 512 -- Reduced default
    local step = Experimental.WallScanStep or 128      -- Larger steps = less detail
    local lookup = {}
    
    for x = -radius, radius, step do
        for y = -radius, radius, step do
            -- Only scan horizontal, skip vertical layers for speed
            local startPos = centerPos + Vector(x, y, 32)
            local endPos = startPos + Vector(0, 0, -64)
            
            local tr = util.TraceLine({
                start = startPos,
                endpos = endPos,
                mask = MASK_SOLID_BRUSHONLY
            })
            
            if tr.Hit and tr.HitWorld then
                local key = math.Round(tr.HitPos.x / step) .. "," .. math.Round(tr.HitPos.y / step)
                if not lookup[key] then
                    lookup[key] = true
                    table.insert(walls, tr.HitPos)
                end
            end
        end
    end
    
    return walls
end

-- Update walls periodically (NOT every frame!)
local function UpdateWalls()
    local now = CurTime()
    if now - LastWallUpdate < Experimental.WallUpdateInterval then return end
    LastWallUpdate = now
    
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    
    WallCache = ScanWalls(ply:GetPos())
    print("[MapDisplay] Scanned " .. #WallCache .. " wall points")
end

-- Draw cached walls
function Experimental.DrawWalls(mapX, mapY, mapSize, centerPos, scale)
    UpdateWalls() -- Check if update needed
    
    surface.SetDrawColor(50, 50, 60, 150)
    
    for _, wallPos in ipairs(WallCache) do
        local relative = wallPos - centerPos
        local mapPx = mapX + mapSize / 2 + relative.x * scale
        local mapPy = mapY + mapSize / 2 - relative.y * scale
        
        -- Simple bounds check
        if mapPx >= mapX and mapPx <= mapX + mapSize and 
           mapPy >= mapY and mapPy <= mapY + mapSize then
            surface.DrawRect(mapPx - 2, mapPy - 2, 4, 4)
        end
    end
end

-- Cleanup
hook.Add("ShutDown", "MapDisplay_ExperimentalCleanup", function()
    WallCache = {}
end)

print("[MapDisplay] Experimental features loaded (Use at your own risk!)")