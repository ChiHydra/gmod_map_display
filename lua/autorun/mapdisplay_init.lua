--[[
    Map Display Addon
    High-performance 2D minimap using pre-rendered top-down images
--]]

MapDisplay = MapDisplay or {}

-- Version
MapDisplay.Version = "1.2.1"

-- Configuration
MapDisplay.Config = {
    -- Map display settings
    MapSize = 300,                    -- Size of the map display in pixels
    UpdateInterval = 0.05,            -- How often to update player positions (seconds)
    
    -- Visual settings
    BackgroundColor = Color(30, 30, 30, 200),
    BorderColor = Color(60, 60, 70, 255),
    PlayerColor = Color(0, 255, 100, 255),      -- Local player (bright green)
    OtherPlayerColor = Color(255, 100, 0, 255), -- Other players (orange)
    
    -- Position settings
    Position = "top_right",           -- "top_left", "top_right", "bottom_left", "bottom_right"
    MarginX = 25,
    MarginY = 25,
    
    -- Feature toggles
    ShowPlayers = true,
    ShowPlayerNames = false,
    ShowCompass = true,
    RotateWithPlayer = true,          -- Rotate map based on player view
    
    -- Input
    ToggleKey = KEY_M,
    HoldToShow = false,
    
    -- Experimental features (disabled by default for performance)
    EnableWallDetection = false,      -- Real-time wall scanning (LAGGY!)
    EnableEntityTracking = false,     -- Track doors/props in real-time
}

-- Experimental features configuration (only used if enabled)
MapDisplay.Experimental = {
    WallScanRadius = 1024,
    WallScanStep = 64,
    WallUpdateInterval = 2.0,         -- Seconds between wall scans (don't go lower!)
}

-- Print initialization
if SERVER then
    print("[MapDisplay] Server initialized v" .. MapDisplay.Version)
else
    print("[MapDisplay] Client initialized v" .. MapDisplay.Version)
    if MapDisplay.Config.EnableWallDetection then
        print("[MapDisplay] WARNING: Experimental wall detection is ENABLED - expect performance issues!")
    end
end