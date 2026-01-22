--[[
    Gamepad Ballistics - Accuracy State Module (v3)

    Additive penalty/bonus system:
    - Movement Penalty: -30% while moving, recovers based on weapon recoil
    - Steady Aim Bonus: +0% to +30% over time (only when completely still AND not reloading)
    - Reloading: Resets steady aim bonus to 0 (player is focused on reloading, not aiming)

    Recovery time = RecoilDelay / 20 seconds
    - Pistol (12): 0.6 sec
    - Rifle (23): 1.15 sec
    - Shotgun (30): 1.5 sec

    Final Hit Chance = Base + SkillBonus - DistancePenalty - MovePenalty + SteadyAimBonus
    Capped at 2% - 98%
]]

GamepadBallistics = GamepadBallistics or {}
GamepadBallistics.Accuracy = GamepadBallistics.Accuracy or {}

-- State tracking
local state = {
    lastX = 0,
    lastY = 0,
    lastDir = 0,
    lastUpdateTime = 0,

    -- Penalty values (percentage points, 0 = no penalty)
    movePenalty = 0,      -- 0 to 30

    -- Steady aim bonus (percentage points)
    steadyAimBonus = 0,   -- 0 to 30

    -- Current state flags
    isMoving = false,
    isReloading = false,

    -- Cached weapon recoil for recovery calculation
    cachedRecoilDelay = 15,

    -- Cached aiming level (updated periodically, not every frame)
    cachedAimingLevel = 0,
    aimingLevelLastUpdate = 0,

    -- Cached steady aim rate (recalculated when aiming level changes)
    cachedSteadyAimRate = 6.0,  -- STEADY_AIM_MAX / STEADY_AIM_TIME

    -- Initialized flag
    initialized = false,
}

-- Constants
local MOVE_THRESHOLD = 0.01           -- Minimum distance to count as movement

local MOVE_PENALTY_MAX = 30           -- Maximum movement penalty (percentage points)
local MOVE_PENALTY_BUILDUP = 1.0      -- Seconds to reach full movement penalty
local STEADY_AIM_MAX = 30             -- Maximum steady aim bonus (percentage points)
local STEADY_AIM_TIME = 5.0           -- Seconds to reach full steady aim bonus

local RECOIL_RECOVERY_BASELINE = 20   -- RecoilDelay value that gives 1 second recovery
local AIMING_LEVEL_UPDATE_MS = 500    -- Update aiming level cache every 500ms

local HIT_CHANCE_MIN = 2              -- Absolute floor
local HIT_CHANCE_MAX = 98             -- Absolute ceiling

-- Get recovery time based on weapon recoil
local function GetRecoveryTime(recoilDelay)
    return recoilDelay / RECOIL_RECOVERY_BASELINE
end

-- Initialize state for a player
function GamepadBallistics.Accuracy.Initialize(player)
    if not player then return end

    state.lastX = player:getX()
    state.lastY = player:getY()
    state.lastDir = player:getForwardDirection():getDirection()
    state.lastUpdateTime = getTimestampMs()
    state.movePenalty = 0
    state.steadyAimBonus = 0
    state.isMoving = false
    state.isReloading = false
    state.cachedAimingLevel = 0
    state.aimingLevelLastUpdate = 0
    state.cachedSteadyAimRate = STEADY_AIM_MAX / STEADY_AIM_TIME
    state.initialized = true
end

-- Update cached weapon recoil (call when weapon changes or on first aim)
function GamepadBallistics.Accuracy.SetWeapon(weapon)
    local WS = GamepadBallistics.WeaponStats
    if WS and weapon then
        state.cachedRecoilDelay = WS.getRecoilDelay(weapon)
    else
        state.cachedRecoilDelay = 15  -- Default
    end
end

-- Update accuracy state (call every frame while aiming)
function GamepadBallistics.Accuracy.Update(player, weapon)
    if not player then return end

    -- Initialize if needed
    if not state.initialized then
        GamepadBallistics.Accuracy.Initialize(player)
        GamepadBallistics.Accuracy.SetWeapon(weapon)
        return
    end

    -- Update weapon recoil cache if weapon provided (for recovery time calculation)
    if weapon then
        GamepadBallistics.Accuracy.SetWeapon(weapon)
    end

    local currentTime = getTimestampMs()
    local deltaTime = (currentTime - state.lastUpdateTime) / 1000.0  -- Convert to seconds
    state.lastUpdateTime = currentTime

    -- Clamp delta time to avoid huge jumps
    deltaTime = math.min(deltaTime, 0.1)

    -- Get current position
    local currentX = player:getX()
    local currentY = player:getY()

    -- Calculate movement
    local dx = currentX - state.lastX
    local dy = currentY - state.lastY
    local moveDistance = math.sqrt(dx * dx + dy * dy)

    -- Detect movement
    state.isMoving = moveDistance > MOVE_THRESHOLD

    -- Detect reloading by checking action queue
    state.isReloading = false
    pcall(function()
        local actions = player:getCharacterActions()
        if actions and not actions:isEmpty() then
            local action = actions:get(0)
            if action and action.Type == "ISReloadWeaponAction" then
                state.isReloading = true
            end
        end
    end)

    -- Calculate recovery rate based on weapon recoil
    local recoveryTime = GetRecoveryTime(state.cachedRecoilDelay)
    local recoveryRate = recoveryTime > 0 and (1.0 / recoveryTime) or 1.0

    -- === MOVEMENT PENALTY ===
    if state.isMoving then
        -- Gradually build up movement penalty over MOVE_PENALTY_BUILDUP seconds
        local buildupRate = MOVE_PENALTY_MAX / MOVE_PENALTY_BUILDUP
        state.movePenalty = math.min(MOVE_PENALTY_MAX, state.movePenalty + buildupRate * deltaTime)
        -- Reset steady aim when moving
        state.steadyAimBonus = 0
    else
        -- Recover movement penalty based on weapon recoil
        local moveRecovery = MOVE_PENALTY_MAX * recoveryRate * deltaTime
        state.movePenalty = math.max(0, state.movePenalty - moveRecovery)
    end

    -- === RELOADING PENALTY ===
    -- Player is focused on reloading, not aiming - reset steady aim bonus
    if state.isReloading then
        state.steadyAimBonus = 0
    end

    -- === STEADY AIM BONUS ===
    -- Only builds when completely still (no movement penalty) AND not reloading
    if state.movePenalty == 0 and not state.isMoving and not state.isReloading then
        -- Update aiming level cache periodically (every 500ms, not every frame)
        if currentTime - state.aimingLevelLastUpdate > AIMING_LEVEL_UPDATE_MS then
            local newLevel = 0
            pcall(function()
                newLevel = player:getPerkLevel(Perks.Aiming)
            end)
            -- Only recalculate steady aim rate if aiming level changed
            if newLevel ~= state.cachedAimingLevel then
                state.cachedAimingLevel = newLevel
                -- Steady aim time: 5s at level 0, 2.5s at level 10
                local steadyAimTime = math.max(1.0, STEADY_AIM_TIME - (newLevel * 0.25))
                state.cachedSteadyAimRate = STEADY_AIM_MAX / steadyAimTime
            end
            state.aimingLevelLastUpdate = currentTime
        end

        -- Use cached steady aim rate
        state.steadyAimBonus = math.min(STEADY_AIM_MAX, state.steadyAimBonus + state.cachedSteadyAimRate * deltaTime)
    end

    -- Store current position for next frame
    state.lastX = currentX
    state.lastY = currentY
end

-- Get current penalties and bonus (for UI display and hit calculation)
function GamepadBallistics.Accuracy.GetState()
    local recoveryTime = GetRecoveryTime(state.cachedRecoilDelay)
    return {
        movePenalty = state.movePenalty,
        turnPenalty = 0,  -- Removed, kept for backwards compatibility
        steadyAimBonus = state.steadyAimBonus,
        isMoving = state.isMoving,
        isTurning = false,  -- Removed, kept for backwards compatibility
        isReloading = state.isReloading,
        -- Debug info
        cachedRecoilDelay = state.cachedRecoilDelay,
        recoveryTime = recoveryTime,
        -- Combined modifier for backwards compatibility (0 to 1 scale)
        modifier = 1.0 - state.movePenalty / MOVE_PENALTY_MAX,
    }
end

-- Get combined modifier for backwards compatibility
function GamepadBallistics.Accuracy.GetModifier()
    -- Returns 0.0 (worst) to 1.0 (best) for legacy code
    return math.max(0, 1.0 - state.movePenalty / MOVE_PENALTY_MAX)
end

-- Get the total accuracy adjustment (for new additive system)
function GamepadBallistics.Accuracy.GetTotalAdjustment()
    return -state.movePenalty + state.steadyAimBonus
end

-- Reset state (call when player stops aiming)
function GamepadBallistics.Accuracy.Reset()
    state.movePenalty = 0
    state.steadyAimBonus = 0
    state.isMoving = false
    state.isReloading = false
    state.initialized = false
end

-- Apply recoil penalty (call when shot is fired)
-- Recoil resets steady aim and adds to movement penalty briefly
function GamepadBallistics.Accuracy.ApplyRecoil(weapon, player)
    if not weapon then return end

    local WS = GamepadBallistics.WeaponStats
    local recoilDelay = WS and WS.getRecoilDelay(weapon) or 15

    -- Use cached aiming level for recoil reduction (-2 effective recoil per level)
    local aimingLevel = state.cachedAimingLevel

    -- Skill reduces effective recoil by 2 per level
    local effectiveRecoil = math.max(0, recoilDelay - (aimingLevel * 2))

    -- Recoil adds to movement penalty (proportional to weapon kick)
    -- Shotgun (30) = full 30% penalty, Pistol (12) = 12% penalty
    local recoilPenalty = effectiveRecoil * (MOVE_PENALTY_MAX / 30)
    state.movePenalty = math.min(MOVE_PENALTY_MAX, state.movePenalty + recoilPenalty)

    -- Recoil disrupts steady aim
    state.steadyAimBonus = math.max(0, state.steadyAimBonus - recoilPenalty)
end

-- Calculate final hit chance with new additive system
-- baseHitChance = weapon base + skill bonus - distance penalty (calculated elsewhere)
function GamepadBallistics.Accuracy.ApplyToHitChance(baseHitChance, aimingLevel)
    -- Apply movement penalty and steady aim bonus
    local finalChance = baseHitChance - state.movePenalty + state.steadyAimBonus

    -- Clamp to hard limits
    finalChance = math.max(HIT_CHANCE_MIN, finalChance)
    finalChance = math.min(HIT_CHANCE_MAX, finalChance)

    return finalChance
end

-- Legacy functions (for compatibility, may be removed later)
function GamepadBallistics.Accuracy.GetMaxHitChance(aimingLevel)
    return HIT_CHANCE_MAX
end

function GamepadBallistics.Accuracy.GetMinHitChance(aimingLevel)
    return HIT_CHANCE_MIN
end

return GamepadBallistics.Accuracy
