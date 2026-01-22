--[[
    Gamepad Ballistics - Mod Options (In-Game Menu)
    Uses PZAPI.ModOptions for mid-game configuration
]]

GamepadBallistics = GamepadBallistics or {}
GamepadBallistics.Options = nil

-- Default values
local DEFAULTS = {
    -- Targeting cone (half-angle in degrees)
    TargetingCone = 30,
    -- Target priority weight (0 = angle only, 1 = distance only, 0.6 = default)
    TargetWeightBalance = 0.6,
    -- Aim snap (snap character facing to target)
    AimSnap = false,
    -- Display options
    ShowSpreadTargets = false,
    -- Debug
    DebugMode = false,
    VisualDebug = false,
}

-- Initialize ModOptions
function GamepadBallistics.initModOptions()
    if not PZAPI or not PZAPI.ModOptions then
        return nil
    end

    local options = PZAPI.ModOptions:create("GamepadBallistics", "Gamepad Ballistics")

    options:addTitle("Gamepad Ballistics")
    options:addDescription("Simplified ballistic system for gamepad users")

    -- =========================================
    -- Targeting Cone
    -- =========================================
    options:addSeparator()
    options:addDescription("Targeting Cone (weighted by distance + angle)")

    options:addSlider(
        "TargetingCone",
        "Targeting Cone Angle",
        10, 60, 5,
        DEFAULTS.TargetingCone,
        "Half-angle in degrees. Targets are prioritized by distance (60%) and angle from center (40%)."
    )

    -- =========================================
    -- Target Priority
    -- =========================================
    options:addSeparator()
    options:addDescription("Target Priority")

    options:addSlider(
        "TargetWeightBalance",
        "Distance vs Angle",
        0, 100, 5,
        DEFAULTS.TargetWeightBalance * 100,
        "0 = prioritize centered targets, 100 = prioritize closest targets. Default 60."
    )

    -- =========================================
    -- Aim Snap
    -- =========================================
    options:addSeparator()
    options:addDescription("Aim Snap")

    options:addTickBox(
        "AimSnap",
        "Enable Aim Snap",
        DEFAULTS.AimSnap,
        "Snap character facing to zombie targets while aiming. Does not snap to objects."
    )

    -- =========================================
    -- Display
    -- =========================================
    options:addSeparator()
    options:addDescription("Display Options")

    options:addTickBox(
        "ShowSpreadTargets",
        "Show Spread Targets",
        DEFAULTS.ShowSpreadTargets,
        "Show secondary targets for shotguns (spread) and rifles (pierce). Off by default to reduce UI clutter."
    )

    -- =========================================
    -- Debug
    -- =========================================
    options:addSeparator()
    options:addDescription("Debug Options")

    options:addTickBox(
        "DebugMode",
        "Debug Mode (Console)",
        DEFAULTS.DebugMode,
        "Print hit/miss info to console on each shot."
    )

    options:addTickBox(
        "VisualDebug",
        "Visual Debug",
        DEFAULTS.VisualDebug,
        "Show targeting cones, floating text with hit chance/accuracy/health, and target highlighting."
    )

    return options
end

-- Helper to get option value (reads fresh from ModOptions)
function GamepadBallistics.getOption(id)
    -- Try ModOptions first
    if GamepadBallistics.Options then
        local opt = GamepadBallistics.Options:getOption(id)
        if opt then
            return opt:getValue()
        end
    end

    -- Fallback to Config
    if GamepadBallistics.Config and GamepadBallistics.Config[id] ~= nil then
        return GamepadBallistics.Config[id]
    end

    -- Fallback to defaults
    return DEFAULTS[id]
end

-- Sync options to Config (for code that reads Config directly)
function GamepadBallistics.syncOptionsToConfig()
    if not GamepadBallistics.Config then
        GamepadBallistics.Config = {}
    end

    for id, default in pairs(DEFAULTS) do
        GamepadBallistics.Config[id] = GamepadBallistics.getOption(id)
    end
end

-- Initialize on game boot
Events.OnGameBoot.Add(function()
    GamepadBallistics.Options = GamepadBallistics.initModOptions()
end)

-- Sync config when game starts
Events.OnGameStart.Add(function()
    GamepadBallistics.syncOptionsToConfig()
end)

return GamepadBallistics
