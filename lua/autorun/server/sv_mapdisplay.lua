--[[
    Map Display - Server Side
    Handles server-side functionality for the map display addon
--]]

if not MapDisplay then return end

-- Local variables
local IsValid = IsValid
local pairs = pairs
local ipairs = ipairs
local table = table
local net = net
local util = util

-- Network strings
util.AddNetworkString("MapDisplay_SyncData")
util.AddNetworkString("MapDisplay_RequestMapData")
util.AddNetworkString("MapDisplay_UpdateConfig")

-- Server-side configuration (can be different per server)
MapDisplay.ServerConfig = {
    MaxViewDistance = 5000,       -- Maximum distance players can see on the map
    UpdateRate = 0.1,             -- How often to sync data to clients
    AdminOnly = true,            -- Only allow admins to use the map
    ShowAllPlayers = true,        -- Show all players or only team members
    ShowNPCs = false,             -- Show NPCs on the map
    ShowVehicles = true,          -- Show vehicles on the map
}

-- Cached map data
local CachedMapData = {
    entities = {},
    spawnPoints = {},
    lastUpdate = 0
}

--[[
    Utility Functions
--]]

-- Check if a player can use the map display
local function CanUseMapDisplay(ply)
    if not IsValid(ply) then return false end
    
    if MapDisplay.ServerConfig.AdminOnly then
        return ply:IsAdmin() or ply:IsSuperAdmin()
    end
    
    return true
end

-- Get all relevant entities for the map
local function GetMapEntities()
    local entities = {}
    
    -- Get NPCs if enabled
    if MapDisplay.ServerConfig.ShowNPCs then
        for _, ent in ipairs(ents.GetAll()) do
            if IsValid(ent) and ent:IsNPC() then
                table.insert(entities, {
                    type = "npc",
                    pos = ent:GetPos(),
                    class = ent:GetClass(),
                    health = ent:Health()
                })
            end
        end
    end
    
    -- Get vehicles if enabled
    if MapDisplay.ServerConfig.ShowVehicles then
        for _, ent in ipairs(ents.FindByClass("prop_vehicle_*")) do
            if IsValid(ent) then
                table.insert(entities, {
                    type = "vehicle",
                    pos = ent:GetPos(),
                    class = ent:GetClass()
                })
            end
        end
    end
    
    return entities
end

-- Get spawn points for the current map
local function GetSpawnPoints()
    local spawnPoints = {}
    local spawnClasses = {
        "info_player_start",
        "info_player_deathmatch",
        "info_player_combine",
        "info_player_rebel",
        "info_player_counterterrorist",
        "info_player_terrorist",
        "info_player_axis",
        "info_player_allies"
    }
    
    for _, class in ipairs(spawnClasses) do
        for _, ent in ipairs(ents.FindByClass(class)) do
            if IsValid(ent) then
                table.insert(spawnPoints, {
                    pos = ent:GetPos(),
                    angle = ent:GetAngles(),
                    class = class
                })
            end
        end
    end
    
    return spawnPoints
end

--[[
    Network Communication
--]]

-- Send map data to a client
local function SendMapData(ply)
    if not IsValid(ply) then return end
    
    local mapData = {
        entities = GetMapEntities(),
        spawnPoints = GetSpawnPoints(),
        config = MapDisplay.ServerConfig
    }
    
    net.Start("MapDisplay_SyncData")
    net.WriteTable(mapData)
    net.Send(ply)
end

-- Broadcast map data to all eligible players
local function BroadcastMapData()
    for _, ply in ipairs(player.GetAll()) do
        if CanUseMapDisplay(ply) then
            SendMapData(ply)
        end
    end
end

--[[
    Net Message Handlers
--]]

-- Handle client request for map data
net.Receive("MapDisplay_RequestMapData", function(len, ply)
    if not CanUseMapDisplay(ply) then return end
    
    SendMapData(ply)
end)

--[[
    Console Commands (Admin Only)
--]]

-- Toggle admin-only mode
concommand.Add("mapdisplay_adminonly", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:ChatPrint("[MapDisplay] You must be an admin to use this command!")
        return
    end
    
    MapDisplay.ServerConfig.AdminOnly = not MapDisplay.ServerConfig.AdminOnly
    
    local status = MapDisplay.ServerConfig.AdminOnly and "enabled" or "disabled"
    print("[MapDisplay] Admin-only mode " .. status)
    
    for _, p in ipairs(player.GetAll()) do
        p:ChatPrint("[MapDisplay] Admin-only mode " .. status)
    end
end)

-- Toggle showing all players
concommand.Add("mapdisplay_showall", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:ChatPrint("[MapDisplay] You must be an admin to use this command!")
        return
    end
    
    MapDisplay.ServerConfig.ShowAllPlayers = not MapDisplay.ServerConfig.ShowAllPlayers
    
    local status = MapDisplay.ServerConfig.ShowAllPlayers and "enabled" or "disabled"
    print("[MapDisplay] Show all players " .. status)
end)

-- Toggle showing NPCs
concommand.Add("mapdisplay_shownpcs", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:ChatPrint("[MapDisplay] You must be an admin to use this command!")
        return
    end
    
    MapDisplay.ServerConfig.ShowNPCs = not MapDisplay.ServerConfig.ShowNPCs
    
    local status = MapDisplay.ServerConfig.ShowNPCs and "enabled" or "disabled"
    print("[MapDisplay] Show NPCs " .. status)
end)

-- Toggle showing vehicles
concommand.Add("mapdisplay_showvehicles", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:ChatPrint("[MapDisplay] You must be an admin to use this command!")
        return
    end
    
    MapDisplay.ServerConfig.ShowVehicles = not MapDisplay.ServerConfig.ShowVehicles
    
    local status = MapDisplay.ServerConfig.ShowVehicles and "enabled" or "disabled"
    print("[MapDisplay] Show vehicles " .. status)
end)

-- Set max view distance
concommand.Add("mapdisplay_maxdistance", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:ChatPrint("[MapDisplay] You must be an admin to use this command!")
        return
    end
    
    if #args < 1 then
        print("Usage: mapdisplay_maxdistance <number>")
        return
    end
    
    local distance = tonumber(args[1])
    if distance and distance >= 1000 and distance <= 20000 then
        MapDisplay.ServerConfig.MaxViewDistance = distance
        print("[MapDisplay] Max view distance set to: " .. distance)
    else
        print("[MapDisplay] Invalid distance. Use a number between 1000 and 20000")
    end
end)

--[[
    Initialization
--]]

-- Initialize server-side
local function Initialize()
    print("[MapDisplay] Server initializing...")
    
    -- Cache spawn points (they don't change)
    CachedMapData.spawnPoints = GetSpawnPoints()
    
    -- Set up periodic sync
    timer.Create("MapDisplay_SyncTimer", MapDisplay.ServerConfig.UpdateRate, 0, function()
        BroadcastMapData()
    end)
    
    print("[MapDisplay] Server initialized successfully!")
    print("[MapDisplay] Admin commands: mapdisplay_adminonly, mapdisplay_showall, mapdisplay_shownpcs, mapdisplay_showvehicles, mapdisplay_maxdistance")
end

-- Initialize when the server is ready
hook.Add("InitPostEntity", "MapDisplay_ServerInit", Initialize)

-- Also send data to new players when they join
hook.Add("PlayerInitialSpawn", "MapDisplay_PlayerJoin", function(ply)
    timer.Simple(2, function()
        if IsValid(ply) and CanUseMapDisplay(ply) then
            SendMapData(ply)
        end
    end)
end)

print("[MapDisplay] Server file loaded")
