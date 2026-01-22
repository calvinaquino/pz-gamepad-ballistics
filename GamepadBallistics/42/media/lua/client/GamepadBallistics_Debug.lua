--[[
    Gamepad Ballistics - Debug Module
    Minimal console logging for hits and misses only
]]

GamepadBallistics = GamepadBallistics or {}
GamepadBallistics.Debug = GamepadBallistics.Debug or {}

-- These functions are kept for backwards compatibility but do nothing
-- Actual rendering is now handled by GamepadBallistics_Render.lua

function GamepadBallistics.Debug.RecordShot(playerX, playerY, playerDir, targetX, targetY, isHit, damage, targetHealth)
    -- No-op: console logging is handled in Core.lua
end

function GamepadBallistics.Debug.RecordMiss(playerX, playerY, playerDir)
    -- No-op: console logging is handled in Core.lua
end

function GamepadBallistics.Debug.HighlightTarget(target, isHit)
    -- No-op: highlighting is handled by Render.lua
end

function GamepadBallistics.Debug.ClearHighlight(target)
    -- No-op: highlighting is handled by Render.lua
end

return GamepadBallistics.Debug
