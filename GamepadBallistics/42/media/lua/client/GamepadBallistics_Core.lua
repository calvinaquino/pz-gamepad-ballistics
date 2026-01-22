--[[
    Gamepad Ballistics - Core Module
    A simplified, gamepad-friendly ballistic system for Project Zomboid Build 42

    Hooks into OnWeaponSwingHitPoint to intercept firearm shots and apply
    soft auto-aim with chance-based hit detection.
]]

GamepadBallistics = GamepadBallistics or {}

require "GamepadBallistics_WeaponStats"
require "GamepadBallistics_HitCalc"
require "GamepadBallistics_Debug"
require "GamepadBallistics_Options"
require "GamepadBallistics_Render"
require "GamepadBallistics_Accuracy"

-- Shorthand for weapon stats helper
local WS = GamepadBallistics.WeaponStats

-- ============================================================================
-- CONSTANTS (for easy balancing)
-- ============================================================================

-- Damage modifiers
local DAMAGE_RANGE_PENALTY = 0.3          -- Max damage reduction at max range (30%)
local PIERCE_DAMAGE_FALLOFF = 0.6         -- Damage multiplier per pierce (60% of previous)
local PIERCE_MIN_WEIGHT = 0.1             -- Minimum weight for distant targets in pellet selection

-- Hit chance modifiers
local PIERCE_HIT_PENALTY = 20             -- Hit chance reduction per pierced target
local PELLET_SPREAD_PENALTY = 15          -- Max penalty for edge pellets
local PELLET_DISTANCE_SPREAD = 20         -- Max penalty for pellet spread at distance

-- Piercing mechanics
local PIERCE_RANGE = 2.0                  -- Max distance behind primary target for pierce
local PIERCE_ALIGNMENT = 0.95             -- Dot product threshold for pierce line (~18 degrees)

-- Shotgun spread (angle = ProjectileSpread * multiplier)
local SHOTGUN_SPREAD_MULTIPLIER = 8       -- Convert ProjectileSpread to half-angle degrees
local SHOTGUN_SPREAD_MIN = 5              -- Minimum spread angle (tight choke)
local SHOTGUN_SPREAD_MAX = 20             -- Maximum spread angle (sawnoff)

-- Target priority weights (score = distance_score * DIST_WEIGHT + angle_score * ANGLE_WEIGHT)
-- Higher weight = more important for target selection
-- Now configurable via mod options: single balance value (0 = angle only, 1 = distance only)
local TARGET_WEIGHT_BALANCE_DEFAULT = 0.6

-- Helper to get target weights from mod options (divided by 100 since slider is 0-100)
-- Returns distanceWeight, angleWeight
local function GetTargetWeights()
    local balance = GamepadBallistics.getOption("TargetWeightBalance")
    if balance then
        balance = balance / 100
    else
        balance = TARGET_WEIGHT_BALANCE_DEFAULT
    end
    return balance, 1.0 - balance
end

-- Execution bonus (knocked down targets)
local EXECUTION_ALWAYS_CRIT = true        -- Always crit knocked down/floored targets

-- XP rewards
local XP_HIT = 1                          -- XP per hit
local XP_KILL = 3                         -- Bonus XP per kill

-- Safe XP award function (uses global addXp if available for sandbox multiplier support)
local function AwardXP(player, perk, amount)
    if addXp then
        -- Use vanilla global function (applies sandbox XP multipliers)
        addXp(player, perk, amount)
    else
        -- Fallback to direct API (may not apply multipliers)
        pcall(function()
            player:getXp():AddXP(perk, amount)
        end)
    end
end

-- Blood effects
local BLOOD_SINGLE_HIT = 50               -- Blood amount for single target hit
local BLOOD_PELLET_BASE = 20              -- Base blood for shotgun
local BLOOD_PELLET_PER_HIT = 10           -- Additional blood per pellet hit
local BLOOD_PIERCE = 30                   -- Blood for pierce-through hits

-- Object damage
local VEHICLE_DAMAGE_MULTIPLIER = 0.5     -- Vehicle damage = weapon damage * this
local THUMPABLE_DAMAGE_MULTIPLIER = 0.3   -- Doors/structures damage multiplier
local OBJECT_SCAN_STEP = 1.0              -- Step size for scanning aim direction (tiles) - was 0.5
local MIN_OBJECT_DISTANCE = 1.5           -- Minimum distance to hit objects (avoid self-damage)

-- Configuration (loaded from sandbox options after game starts)
GamepadBallistics.Config = {
    -- Targeting cone (half-angle in degrees)
    TargetingCone = 30,      -- Single targeting cone
    DebugMode = false,       -- Extra console logging
    VisualDebug = false,     -- Visual debug overlays
    AimSnap = false,         -- Snap gun aim to target (cosmetic)
}

-- Cache for weapon script values (fullType -> maxHitCount)
local weaponScriptCache = {}

local function GetScriptMaxHitCount(weapon)
    if not weapon then return 1 end

    local fullType = weapon:getFullType()
    if weaponScriptCache[fullType] then
        return weaponScriptCache[fullType]
    end

    local maxHitCount = 1
    pcall(function()
        local scriptItem = ScriptManager.instance:getItem(fullType)
        if scriptItem then
            maxHitCount = scriptItem:getMaxHitCount() or 1
        end
    end)

    weaponScriptCache[fullType] = maxHitCount
    return maxHitCount
end

-- Expose cached maxHitCount getter for debug panel
GamepadBallistics.GetScriptMaxHitCount = GetScriptMaxHitCount

-- Current targeting state (exposed for rendering/other mods)
GamepadBallistics.CurrentTarget = nil
GamepadBallistics.CurrentHitChance = 0
GamepadBallistics.CurrentDistance = 0
GamepadBallistics.CurrentCone = nil         -- Deprecated (was "narrow", "medium", "wide")
GamepadBallistics.LastDamageDealt = {}      -- Table of zombie -> last damage dealt
GamepadBallistics.LastShotResult = nil      -- "hit", "miss", or nil

-- Multi-target state (for shotguns and piercing weapons)
GamepadBallistics.CurrentTargets = {}       -- Array of {zombie, distance, isPrimary, type}
GamepadBallistics.WeaponType = nil          -- "shotgun", "piercing", or "single"

-- Object targeting state (windows, doors, vehicles, thumpables)
-- Objects are only targeted when directly in front and no zombie target exists
GamepadBallistics.CurrentObjectTarget = nil  -- {type, object, square, distance, health, maxHealth}
GamepadBallistics.ObjectsInLine = {}         -- Objects between player and zombie target (for shoot-through)

-- Load configuration from sandbox options
local function LoadConfig()
    if SandboxVars and SandboxVars.GamepadBallistics then
        local sb = SandboxVars.GamepadBallistics
        GamepadBallistics.Config.TargetingCone = sb.TargetingCone or 30
        GamepadBallistics.Config.DebugMode = sb.DebugMode == true
        GamepadBallistics.Config.VisualDebug = sb.VisualDebug == true
        GamepadBallistics.Config.AimSnap = sb.AimSnap == true
    end

    -- Pre-cache cone angle as radians (avoids math.rad() every frame)
    GamepadBallistics.Config.TargetingConeRad = math.rad(GamepadBallistics.Config.TargetingCone)
end

-- ============================================================================
-- SANDBOX MULTIPLIER HELPERS
-- ============================================================================

-- Get a sandbox option value with fallback
local function GetSandboxValue(key, default)
    if SandboxVars and SandboxVars.GamepadBallistics then
        local val = SandboxVars.GamepadBallistics[key]
        if val ~= nil then return val end
    end
    return default
end

-- Apply multiplier and addition: (value * mult) + add
local function ApplyMultAdd(value, multKey, addKey)
    local mult = GetSandboxValue(multKey, 1.0)
    local add = GetSandboxValue(addKey, 0.0)
    return (value * mult) + add
end

-- Sandbox multiplier accessors (exposed for other modules)
function GamepadBallistics.GetMaxRange(weapon)
    local baseRange = WS.getMaxRange(weapon)
    return ApplyMultAdd(baseRange, "MaxRangeMult", "MaxRangeAdd")
end

function GamepadBallistics.GetSpreadAngle(baseSpread)
    return ApplyMultAdd(baseSpread, "SpreadConeMult", "SpreadConeAdd")
end

function GamepadBallistics.GetBaseHitChance(weapon)
    local baseHit = WS.getHitChance(weapon)
    return ApplyMultAdd(baseHit, "BaseHitMult", "BaseHitAdd")
end

function GamepadBallistics.GetSkillHitBonus(player, weapon)
    local aimingSkill = player:getPerkLevel(Perks.Aiming)
    local perLevelBonus = WS.getAimingPerkHitChanceModifier(weapon)
    local baseBonus = aimingSkill * perLevelBonus
    return ApplyMultAdd(baseBonus, "SkillHitMult", "SkillHitAdd")
end

function GamepadBallistics.GetBaseCritChance(weapon)
    local baseCrit = WS.getCriticalChance(weapon)
    return ApplyMultAdd(baseCrit, "BaseCritMult", "BaseCritAdd")
end

function GamepadBallistics.GetSkillCritBonus(player, weapon)
    local aimingSkill = player:getPerkLevel(Perks.Aiming)
    local perLevelCrit = WS.getAimingPerkCritModifier(weapon)
    local baseBonus = aimingSkill * perLevelCrit
    return ApplyMultAdd(baseBonus, "SkillCritMult", "SkillCritAdd")
end

function GamepadBallistics.GetDamage(minDmg, maxDmg)
    local damage = minDmg + ZombRandFloat(0, 1) * (maxDmg - minDmg)
    return ApplyMultAdd(damage, "DamageMult", "DamageAdd")
end

function GamepadBallistics.ApplyCritDamage(damage, critMultiplier)
    -- Apply weapon's crit multiplier first, then sandbox crit damage multiplier
    local critDamage = damage * critMultiplier
    local sandboxCritMult = GetSandboxValue("CritDamageMult", 1.0)
    return critDamage * sandboxCritMult
end

-- Utility: Calculate distance between two points
function GamepadBallistics.GetDistance(x1, y1, x2, y2)
    local dx = x2 - x1
    local dy = y2 - y1
    return math.sqrt(dx * dx + dy * dy)
end

-- ============================================================================
-- LINE OF SIGHT CHECKING (using built-in game API)
-- ============================================================================

-- Set to false to disable LOS checking (allows targeting through walls)
local LOS_CHECKING_ENABLED = true

-- Check if a target position is visible to the player using the game's built-in visibility system
-- This uses square:isCanSee(playerNum) which handles walls, rendering visibility, etc.
-- Note: isCanSee takes a player NUMBER (int), not the player object
function GamepadBallistics.HasLineOfSight(player, targetX, targetY)
    if not LOS_CHECKING_ENABLED then return true end

    local canSee = false
    pcall(function()
        local cell = getCell()
        if not cell then return end

        local playerNum = player:getPlayerNum()
        local targetZ = math.floor(player:getZ())
        local targetSquare = cell:getGridSquare(math.floor(targetX), math.floor(targetY), targetZ)

        if targetSquare then
            -- Use the game's built-in visibility check (requires player number, not player object)
            canSee = targetSquare:isCanSee(playerNum)
        end
    end)

    return canSee
end

-- Check LOS to a zombie
function GamepadBallistics.HasLineOfSightToZombie(player, zombie)
    if not LOS_CHECKING_ENABLED then return true end
    if not zombie then return false end

    local canSee = false
    pcall(function()
        local playerNum = player:getPlayerNum()
        local zombieSquare = zombie:getSquare()
        if zombieSquare then
            canSee = zombieSquare:isCanSee(playerNum)
        end
    end)

    return canSee
end

-- ============================================================================
-- LIGHT LEVEL CHECKING
-- ============================================================================

-- Light penalty settings
local LIGHT_PENALTY_MAX = 0.5         -- Maximum hit chance reduction in complete darkness (50%)
local LIGHT_PENALTY_THRESHOLD = 0.3   -- Light level below which penalties start applying

-- Get light level at a position (0 = pitch black, 1 = fully lit)
function GamepadBallistics.GetLightLevel(x, y, z)
    local lightLevel = 1.0  -- Default to fully lit

    pcall(function()
        local cell = getCell()
        if cell then
            local square = cell:getGridSquare(math.floor(x), math.floor(y), math.floor(z))
            if square then
                -- getLightLevel returns 0-1 (0 = dark, 1 = bright)
                lightLevel = square:getLightLevel(0) or 1.0
            end
        end
    end)

    return lightLevel
end

-- Get light level at a zombie's position
function GamepadBallistics.GetTargetLightLevel(zombie)
    if not zombie then return 1.0 end

    local x, y, z = 0, 0, 0
    pcall(function()
        x = zombie:getX()
        y = zombie:getY()
        z = zombie:getZ()
    end)

    return GamepadBallistics.GetLightLevel(x, y, z)
end

-- Calculate hit chance penalty based on target's light level
-- Returns a multiplier (0.5 to 1.0) - lower = harder to hit
function GamepadBallistics.GetLightPenaltyMultiplier(zombie)
    local lightLevel = GamepadBallistics.GetTargetLightLevel(zombie)

    -- No penalty if light level is above threshold
    if lightLevel >= LIGHT_PENALTY_THRESHOLD then
        return 1.0
    end

    -- Scale penalty: 0 light = max penalty, threshold light = no penalty
    -- penalty goes from 0 (at threshold) to LIGHT_PENALTY_MAX (at 0 light)
    local darknessRatio = 1.0 - (lightLevel / LIGHT_PENALTY_THRESHOLD)
    local penalty = darknessRatio * LIGHT_PENALTY_MAX

    -- Return multiplier (1.0 - penalty), clamped to minimum of (1 - max penalty)
    return math.max(1.0 - LIGHT_PENALTY_MAX, 1.0 - penalty)
end

-- Utility: Calculate squared distance (avoids sqrt for comparisons)
local function GetDistanceSq(x1, y1, x2, y2)
    local dx = x2 - x1
    local dy = y2 - y1
    return dx * dx + dy * dy
end

-- Check if a zombie is knocked down, on the floor, or crawling
-- Returns true if the target is in a vulnerable ground state
function GamepadBallistics.IsTargetKnockedDown(zombie)
    if not zombie then return false end

    local isDown = false
    pcall(function()
        -- Check various "on ground" states using methods that exist in Build 42
        -- isOnFloor: zombie is on the floor (knocked down)
        -- isCrawling: zombie is a crawler or currently crawling
        -- getCurrentState: check if in ZombieOnGroundState
        if zombie:isOnFloor() then
            isDown = true
        elseif zombie:isCrawling() then
            isDown = true
        elseif zombie:getCurrentState() == ZombieOnGroundState.instance() then
            isDown = true
        end
    end)

    return isDown
end

-- Utility: Normalize angle to -PI to PI range
function GamepadBallistics.NormalizeAngle(angle)
    while angle > math.pi do
        angle = angle - 2 * math.pi
    end
    while angle < -math.pi do
        angle = angle + 2 * math.pi
    end
    return angle
end

-- Get angle difference between player direction and target
function GamepadBallistics.GetAngleToTarget(playerX, playerY, playerDir, target)
    local targetX = target:getX()
    local targetY = target:getY()
    local angleToTarget = math.atan2(targetY - playerY, targetX - playerX)
    return math.abs(GamepadBallistics.NormalizeAngle(playerDir - angleToTarget))
end

-- Check if a target is within a specific cone angle (in degrees)
function GamepadBallistics.IsInCone(playerX, playerY, playerDir, target, coneHalfAngleDegrees)
    local angleDiff = GamepadBallistics.GetAngleToTarget(playerX, playerY, playerDir, target)
    local coneHalfAngle = math.rad(coneHalfAngleDegrees)
    return angleDiff <= coneHalfAngle
end

-- Optimized inline angle check (takes pre-computed radian angle)
local function IsInConeRad(playerX, playerY, playerDir, targetX, targetY, coneHalfAngleRad)
    local angleToTarget = math.atan2(targetY - playerY, targetX - playerX)
    local angleDiff = playerDir - angleToTarget
    -- Normalize to -PI to PI
    if angleDiff > math.pi then
        angleDiff = angleDiff - 2 * math.pi
    elseif angleDiff < -math.pi then
        angleDiff = angleDiff + 2 * math.pi
    end
    return math.abs(angleDiff) <= coneHalfAngleRad
end

-- ============================================================================
-- TARGET CACHING
-- ============================================================================

local targetCache = {
    lastX = 0,
    lastY = 0,
    lastDir = 0,
    lastTime = 0,
    target = nil,
    distance = 0,
    cone = nil,
    losPenalty = 0,
    valid = false,
}

local CACHE_MOVE_THRESHOLD = 0.05    -- Invalidate if moved more than this
local CACHE_TURN_THRESHOLD = 0.05    -- Invalidate if turned more than this (radians)
local CACHE_TIME_MS = 50             -- Cache valid for this many ms

local function InvalidateTargetCache()
    targetCache.valid = false
end

-- Find the best target using weighted scoring system
-- Score = (distance_score * 0.6) + (angle_score * 0.4)
-- - Distance score: 1.0 at point blank, 0.0 at max range (closer = better)
-- - Angle score: 1.0 at center, 0.0 at cone edge (more centered = better)
-- This allows close targets to remain priority even if slightly off-center
function GamepadBallistics.FindBestTarget(player, weapon)
    local maxRange = GamepadBallistics.GetMaxRange(weapon)
    local maxRangeSq = maxRange * maxRange
    local playerX = player:getX()
    local playerY = player:getY()
    local playerZ = math.floor(player:getZ())
    local playerDir = player:getForwardDirection():getDirection()

    -- Check cache validity
    local currentTime = getTimestampMs()
    if targetCache.valid then
        local dx = playerX - targetCache.lastX
        local dy = playerY - targetCache.lastY
        local moveDist = dx * dx + dy * dy

        -- Normalize turn distance (handle ±π boundary)
        local turnDiff = playerDir - targetCache.lastDir
        if turnDiff > 3.14159265 then
            turnDiff = turnDiff - 6.28318530
        elseif turnDiff < -3.14159265 then
            turnDiff = turnDiff + 6.28318530
        end
        local turnDist = turnDiff < 0 and -turnDiff or turnDiff

        if moveDist < CACHE_MOVE_THRESHOLD * CACHE_MOVE_THRESHOLD
           and turnDist < CACHE_TURN_THRESHOLD
           and (currentTime - targetCache.lastTime) < CACHE_TIME_MS then
            -- Verify cached target is still valid
            if targetCache.target and targetCache.target:getHealth() > 0 then
                return targetCache.target, targetCache.distance, targetCache.cone, targetCache.losPenalty
            end
        end
    end

    -- Use targeting cone
    local coneRad = GamepadBallistics.Config.TargetingConeRad
    if not coneRad then
        local cone = GamepadBallistics.getOption("TargetingCone") or GamepadBallistics.Config.TargetingCone
        coneRad = math.rad(cone)
    end

    -- Track best target using weighted scoring
    local bestTarget = nil
    local bestScore = -1
    local bestDist = 0
    local bestAngle = 0
    local bestLosPenalty = 0

    -- Get all zombies in the current cell
    local cell = getCell()
    if not cell then return nil, 0, nil end

    local zombies = cell:getZombieList()
    if not zombies then return nil, 0, nil end

    local zombieCount = zombies:size()
    for i = 0, zombieCount - 1 do
        local zombie = zombies:get(i)

        -- Check if zombie is valid and alive
        if zombie and zombie:getHealth() > 0 then
            -- Check Z level (same floor) first - cheap check
            local zombieZ = math.floor(zombie:getZ())
            if zombieZ == playerZ then
                local zx = zombie:getX()
                local zy = zombie:getY()

                -- Use squared distance for range check (avoid sqrt)
                local distSq = GetDistanceSq(playerX, playerY, zx, zy)

                -- Check if in range
                if distSq <= maxRangeSq then
                    -- Calculate angle to target
                    local angleToTarget = math.atan2(zy - playerY, zx - playerX)
                    local angleDiff = playerDir - angleToTarget
                    -- Normalize to -PI to PI
                    if angleDiff > 3.14159265 then
                        angleDiff = angleDiff - 6.28318530
                    elseif angleDiff < -3.14159265 then
                        angleDiff = angleDiff + 6.28318530
                    end
                    local absAngle = angleDiff < 0 and -angleDiff or angleDiff

                    -- Check if within targeting cone
                    if absAngle <= coneRad then
                        -- Check line of sight (skip targets behind walls)
                        if GamepadBallistics.HasLineOfSight(player, zx, zy) then
                            -- Calculate weighted score
                            -- Distance score: 1.0 at point blank, 0.0 at max range
                            local dist = math.sqrt(distSq)
                            local distScore = 1.0 - (dist / maxRange)

                            -- Angle score: 1.0 at center, 0.0 at cone edge
                            local angleScore = 1.0 - (absAngle / coneRad)

                            -- Combined score (weighted sum)
                            local distWeight, angleWeight = GetTargetWeights()
                            local score = (distScore * distWeight) + (angleScore * angleWeight)

                            if score > bestScore then
                                bestScore = score
                                bestTarget = zombie
                                bestDist = dist
                                bestAngle = absAngle
                            end
                        end
                    end
                end
            end
        end
    end

    -- Update cache
    targetCache.lastX = playerX
    targetCache.lastY = playerY
    targetCache.lastDir = playerDir
    targetCache.lastTime = currentTime
    targetCache.target = bestTarget
    targetCache.distance = bestDist
    targetCache.cone = nil  -- No longer using cone tiers
    targetCache.valid = true

    return bestTarget, bestDist, nil
end

-- Find ALL targets in the wide cone, sorted by distance
-- Used for shotgun multi-target and rifle piercing
-- Find all targets in spread cone
-- If primaryTarget is provided, cone is centered on direction to that target (for shotgun spread)
-- Otherwise uses player's facing direction
function GamepadBallistics.FindAllTargetsInCone(player, weapon, primaryTarget)
    local maxRange = GamepadBallistics.GetMaxRange(weapon)
    local maxRangeSq = maxRange * maxRange
    local playerX = player:getX()
    local playerY = player:getY()
    local playerZ = math.floor(player:getZ())

    -- Use direction to primary target if provided, otherwise use player facing
    local coneDir
    if primaryTarget then
        local targetX = primaryTarget:getX()
        local targetY = primaryTarget:getY()
        coneDir = math.atan2(targetY - playerY, targetX - playerX)
    else
        coneDir = player:getForwardDirection():getDirection()
    end

    -- Get ProjectileSpread from weapon (base + choke modifier)
    local projectileSpread = 1.0  -- Default
    pcall(function()
        -- Try weapon method first (may include attachments)
        if weapon.getProjectileSpread then
            projectileSpread = weapon:getProjectileSpread() or 1.0
        else
            -- Fall back to script definition
            local fullType = weapon:getFullType()
            local scriptItem = ScriptManager.instance:getItem(fullType)
            if scriptItem then
                projectileSpread = scriptItem:getProjectileSpread() or 1.0
            end
        end
    end)

    -- Convert ProjectileSpread to angle (spread 0.6-2.0 -> angle 5-16 degrees)
    -- Example: Shotgun (1.0) = 8°, SawnOff (1.5) = 12°, DoubleBarrel (0.6) = 5°
    local spreadAngle = projectileSpread * SHOTGUN_SPREAD_MULTIPLIER
    spreadAngle = math.max(SHOTGUN_SPREAD_MIN, math.min(SHOTGUN_SPREAD_MAX, spreadAngle))
    -- Apply sandbox spread cone multiplier
    spreadAngle = GamepadBallistics.GetSpreadAngle(spreadAngle)
    local spreadRad = math.rad(spreadAngle)

    local targets = {}

    -- Get all zombies in the current cell
    local cell = getCell()
    if not cell then return targets end

    local zombies = cell:getZombieList()
    if not zombies then return targets end

    local zombieCount = zombies:size()
    for i = 0, zombieCount - 1 do
        local zombie = zombies:get(i)

        -- Check if zombie is valid and alive
        if zombie and zombie:getHealth() > 0 then
            -- Check Z level (same floor) first - cheap check
            local zombieZ = math.floor(zombie:getZ())
            if zombieZ == playerZ then
                local zx = zombie:getX()
                local zy = zombie:getY()

                -- Use squared distance for initial range check
                local distSq = GetDistanceSq(playerX, playerY, zx, zy)

                -- Check if in range and in cone
                if distSq <= maxRangeSq then
                    if IsInConeRad(playerX, playerY, coneDir, zx, zy, spreadRad) then
                        -- Check line of sight (skip targets behind walls)
                        if GamepadBallistics.HasLineOfSight(player, zx, zy) then
                            -- Only calculate actual distance when we need it
                            table.insert(targets, {
                                zombie = zombie,
                                distance = math.sqrt(distSq),
                                x = zx,
                                y = zy
                            })
                        end
                    end
                end
            end
        end
    end

    -- Sort by distance (nearest first)
    table.sort(targets, function(a, b) return a.distance < b.distance end)

    return targets
end

-- Find targets in a line behind the primary target (for piercing)
function GamepadBallistics.FindTargetsBehind(player, primaryTarget, weapon, maxTargets)
    local playerX = player:getX()
    local playerY = player:getY()
    local playerZ = math.floor(player:getZ())

    -- Direction from player to primary target
    local targetX = primaryTarget:getX()
    local targetY = primaryTarget:getY()
    local dirX = targetX - playerX
    local dirY = targetY - playerY
    local dirLen = math.sqrt(dirX * dirX + dirY * dirY)
    if dirLen == 0 then return {} end
    dirX = dirX / dirLen
    dirY = dirY / dirLen

    local maxRange = GamepadBallistics.GetMaxRange(weapon)
    local piercingRange = PIERCE_RANGE

    -- Pre-calculate primary target distance (was inside loop - N sqrt() calls wasted)
    local primaryDist = dirLen  -- Already calculated above as dirLen

    local targets = {}

    -- Get all zombies in the current cell
    local cell = getCell()
    if not cell then return targets end

    local zombies = cell:getZombieList()
    if not zombies then return targets end

    for i = 0, zombies:size() - 1 do
        local zombie = zombies:get(i)

        -- Skip primary target
        if zombie and zombie ~= primaryTarget and zombie:getHealth() > 0 then
            local zombieZ = math.floor(zombie:getZ())
            if zombieZ == playerZ then
                local zx = zombie:getX()
                local zy = zombie:getY()

                -- Check if zombie is behind the primary target in the firing line
                local distFromPlayer = GamepadBallistics.GetDistance(playerX, playerY, zx, zy)
                local distFromPrimary = GamepadBallistics.GetDistance(targetX, targetY, zx, zy)

                -- Must be further from player than primary target
                if distFromPlayer > primaryDist and distFromPrimary <= piercingRange then
                    -- Check if roughly on the same line (within narrow angle)
                    local toZombieX = zx - playerX
                    local toZombieY = zy - playerY
                    local toZombieLen = math.sqrt(toZombieX * toZombieX + toZombieY * toZombieY)
                    if toZombieLen > 0 then
                        toZombieX = toZombieX / toZombieLen
                        toZombieY = toZombieY / toZombieLen

                        -- Dot product to check alignment (1.0 = perfectly aligned)
                        local dot = dirX * toZombieX + dirY * toZombieY
                        if dot > PIERCE_ALIGNMENT then  -- Within ~18 degrees of firing line
                            -- Check line of sight (piercing doesn't go through walls)
                            if GamepadBallistics.HasLineOfSight(player, zx, zy) then
                                table.insert(targets, {
                                    zombie = zombie,
                                    distance = distFromPlayer
                                })
                            end
                        end
                    end
                end
            end
        end
    end

    -- Sort by distance and limit
    table.sort(targets, function(a, b) return a.distance < b.distance end)

    local result = {}
    for i = 1, math.min(#targets, maxTargets) do
        table.insert(result, targets[i])
    end

    return result
end

-- ============================================================================
-- OBJECT/VEHICLE DAMAGE (when no zombie targets)
-- ============================================================================

-- Find first damageable object in aim direction
-- Returns: {type="vehicle"|"window"|"door"|"thumpable", object=obj, square=sq, distance=d} or nil
function GamepadBallistics.FindObjectInAimDirection(player, weapon)
    local playerX = player:getX()
    local playerY = player:getY()
    local playerZ = math.floor(player:getZ())
    local playerDir = player:getForwardDirection():getDirection()

    local maxRange = GamepadBallistics.GetMaxRange(weapon)
    local cell = getCell()
    if not cell then return nil end

    -- Direction vector
    local dirX = math.cos(playerDir)
    local dirY = math.sin(playerDir)

    -- Scan along aim direction
    local distance = MIN_OBJECT_DISTANCE
    while distance <= maxRange do
        local checkX = playerX + dirX * distance
        local checkY = playerY + dirY * distance

        local square = cell:getOrCreateGridSquare(checkX, checkY, playerZ)
        if square then
            -- Check for vehicle
            local vehicle = square:getVehicleContainer()
            if vehicle then
                return {
                    type = "vehicle",
                    object = vehicle,
                    square = square,
                    distance = distance
                }
            end

            -- Check for destructible objects
            local objects = square:getObjects()
            if objects then
                for i = 0, objects:size() - 1 do
                    local obj = objects:get(i)
                    if obj then
                        -- Check for windows (IsoWindow)
                        if instanceof(obj, "IsoWindow") then
                            local isSmashed = false
                            local isOpen = false
                            pcall(function()
                                isSmashed = obj:isSmashed()
                                isOpen = obj:IsOpen()
                            end)

                            if not isSmashed and not isOpen then
                                return {
                                    type = "window",
                                    object = obj,
                                    square = square,
                                    distance = distance
                                }
                            end

                        -- Check for doors (IsoDoor)
                        elseif instanceof(obj, "IsoDoor") then
                            local isDestroyed = false
                            pcall(function()
                                isDestroyed = obj:isDestroyed()
                            end)

                            if not isDestroyed then
                                return {
                                    type = "door",
                                    object = obj,
                                    square = square,
                                    distance = distance
                                }
                            end

                        -- Check for player-built structures (IsoThumpable)
                        elseif instanceof(obj, "IsoThumpable") then
                            local health = 0
                            local isDoor = false
                            local isWindow = false
                            pcall(function()
                                health = obj:getHealth()
                                isDoor = obj:isDoor()
                                isWindow = obj:isWindow()
                            end)

                            -- Only damage if it has health (is destructible)
                            if health and health > 0 then
                                local objType = "thumpable"
                                if isDoor then
                                    objType = "door"
                                elseif isWindow then
                                    objType = "window"
                                end

                                return {
                                    type = objType,
                                    object = obj,
                                    square = square,
                                    distance = distance,
                                    isThumpable = true
                                }
                            end
                        end
                    end
                end
            end
        end

        distance = distance + OBJECT_SCAN_STEP
    end

    return nil
end

-- Find object in aim direction with health info (for overhead panel display)
-- Returns: {type, object, square, distance, health, maxHealth, isThumpable} or nil
function GamepadBallistics.FindObjectWithHealthInfo(player, weapon)
    local objectInfo = GamepadBallistics.FindObjectInAimDirection(player, weapon)
    if not objectInfo then return nil end

    local health, maxHealth = 0, 0

    if objectInfo.type == "vehicle" then
        -- Vehicles use engine health as a proxy
        pcall(function()
            local part = objectInfo.object:getPartById("Engine")
            if part then
                health = part:getCondition()
                maxHealth = 100
            else
                health = 100
                maxHealth = 100
            end
        end)
    elseif objectInfo.type == "window" then
        if objectInfo.isThumpable then
            -- IsoThumpable window
            pcall(function()
                health = objectInfo.object:getHealth() or 0
                maxHealth = objectInfo.object:getMaxHealth() or health
            end)
        else
            -- IsoWindow - binary state (intact or smashed)
            health = 1
            maxHealth = 1
        end
    elseif objectInfo.type == "door" then
        if objectInfo.isThumpable then
            -- IsoThumpable door
            pcall(function()
                health = objectInfo.object:getHealth() or 0
                maxHealth = objectInfo.object:getMaxHealth() or health
            end)
        else
            -- IsoDoor
            pcall(function()
                health = objectInfo.object:getHealth() or 100
                maxHealth = objectInfo.object:getMaxHealth() or 100
            end)
        end
    elseif objectInfo.type == "thumpable" then
        pcall(function()
            health = objectInfo.object:getHealth() or 0
            maxHealth = objectInfo.object:getMaxHealth() or health
        end)
    end

    objectInfo.health = health
    objectInfo.maxHealth = maxHealth
    return objectInfo
end

-- Find destructible objects between player and a target position (for shoot-through)
-- Returns array of {type, object, square, distance} sorted by distance
function GamepadBallistics.FindObjectsBetween(player, targetX, targetY, weapon)
    local playerX = player:getX()
    local playerY = player:getY()
    local playerZ = math.floor(player:getZ())

    local cell = getCell()
    if not cell then return {} end

    -- Direction to target
    local dx = targetX - playerX
    local dy = targetY - playerY
    local targetDist = math.sqrt(dx * dx + dy * dy)
    if targetDist < 0.1 then return {} end

    local dirX = dx / targetDist
    local dirY = dy / targetDist

    local objects = {}
    local checkedSquares = {}

    -- Scan along line to target
    local distance = MIN_OBJECT_DISTANCE
    while distance < targetDist do
        local checkX = playerX + dirX * distance
        local checkY = playerY + dirY * distance

        -- Round to grid square
        local sqX = math.floor(checkX)
        local sqY = math.floor(checkY)
        local sqKey = sqX .. "," .. sqY

        if not checkedSquares[sqKey] then
            checkedSquares[sqKey] = true

            local square = cell:getGridSquare(sqX, sqY, playerZ)
            if square then
                local sqObjects = square:getObjects()
                if sqObjects then
                    for i = 0, sqObjects:size() - 1 do
                        local obj = sqObjects:get(i)
                        if obj then
                            -- Check for windows (IsoWindow)
                            if instanceof(obj, "IsoWindow") then
                                local isSmashed = false
                                local isOpen = false
                                pcall(function()
                                    isSmashed = obj:isSmashed()
                                    isOpen = obj:IsOpen()
                                end)

                                if not isSmashed and not isOpen then
                                    table.insert(objects, {
                                        type = "window",
                                        object = obj,
                                        square = square,
                                        distance = distance
                                    })
                                end
                            -- Check for IsoThumpable windows
                            elseif instanceof(obj, "IsoThumpable") then
                                local isWindow = false
                                local health = 0
                                pcall(function()
                                    isWindow = obj:isWindow()
                                    health = obj:getHealth()
                                end)

                                if isWindow and health and health > 0 then
                                    table.insert(objects, {
                                        type = "window",
                                        object = obj,
                                        square = square,
                                        distance = distance,
                                        isThumpable = true
                                    })
                                end
                            end
                        end
                    end
                end
            end
        end

        distance = distance + 0.5  -- Finer step for accurate detection
    end

    -- Sort by distance
    table.sort(objects, function(a, b) return a.distance < b.distance end)

    return objects
end

-- Apply damage to a vehicle
function GamepadBallistics.DamageVehicle(player, vehicle, weapon, distance)
    local minDmg = weapon:getMinDamage()
    local maxDmg = weapon:getMaxDamage()
    local damage = minDmg + ZombRandFloat(0, 1) * (maxDmg - minDmg)

    -- Distance penalty
    local maxRange = GamepadBallistics.GetMaxRange(weapon)
    if maxRange > 0 then
        local rangeFactor = 1 - (distance / maxRange) * DAMAGE_RANGE_PENALTY
        damage = damage * rangeFactor
    end

    -- Reduce damage for vehicles
    damage = damage * VEHICLE_DAMAGE_MULTIPLIER

    -- Apply damage using HitByVehicle (vanilla method for bullet/collision damage to vehicles)
    pcall(function()
        vehicle:HitByVehicle(vehicle, damage)
    end)

    if GamepadBallistics.Config.DebugMode then
        print(string.format("[GB] Vehicle HIT - Dmg: %.2f, Dist: %.1f", damage, distance))
    end

    return damage
end

-- Smash a window (IsoWindow)
function GamepadBallistics.SmashWindow(player, window, square)
    pcall(function()
        window:setSmashed(true)
    end)

    -- Play smash sound
    pcall(function()
        getSoundManager():PlayWorldSoundWav("SmashWindow", square, 0.5, 2, 0.5, true)
    end)

    if GamepadBallistics.Config.DebugMode then
        print("[GB] Window SMASHED")
    end

    return true
end

-- Damage a door (IsoDoor) using WeaponHit
function GamepadBallistics.DamageDoor(player, door, weapon, square)
    pcall(function()
        door:WeaponHit(player, weapon)
    end)

    -- Play hit sound
    pcall(function()
        getSoundManager():PlayWorldSoundWav("ZombieThumpGeneric", square, 0.3, 2, 0.5, true)
    end)

    if GamepadBallistics.Config.DebugMode then
        local health = 0
        pcall(function() health = door:getHealth() end)
        print(string.format("[GB] Door HIT - Remaining HP: %.0f", health))
    end

    return true
end

-- Damage a thumpable object (IsoThumpable - player-built structures, barricades, etc.)
function GamepadBallistics.DamageThumpable(player, thumpable, weapon, distance, square)
    local minDmg = weapon:getMinDamage()
    local maxDmg = weapon:getMaxDamage()
    local damage = minDmg + ZombRandFloat(0, 1) * (maxDmg - minDmg)

    -- Distance penalty
    local maxRange = GamepadBallistics.GetMaxRange(weapon)
    if maxRange > 0 then
        local rangeFactor = 1 - (distance / maxRange) * DAMAGE_RANGE_PENALTY
        damage = damage * rangeFactor
    end

    -- Reduce damage for structures
    damage = damage * THUMPABLE_DAMAGE_MULTIPLIER

    -- Apply damage by reducing health
    local currentHealth = 0
    local newHealth = 0
    pcall(function()
        currentHealth = thumpable:getHealth()
        newHealth = math.max(0, currentHealth - damage)
        thumpable:setHealth(newHealth)

        -- Destroy if health reaches 0
        if newHealth <= 0 then
            thumpable:destroy()
        end
    end)

    -- Play hit sound
    pcall(function()
        getSoundManager():PlayWorldSoundWav("ZombieThumpGeneric", square, 0.3, 2, 0.5, true)
    end)

    if GamepadBallistics.Config.DebugMode then
        print(string.format("[GB] Thumpable HIT - Dmg: %.2f, HP: %.0f -> %.0f", damage, currentHealth, newHealth))
    end

    return damage
end

-- Process shot hitting an object (when no zombies in range)
function GamepadBallistics.ProcessObjectHit(player, weapon)
    local objectInfo = GamepadBallistics.FindObjectInAimDirection(player, weapon)

    if not objectInfo then
        if GamepadBallistics.Config.DebugMode then
            print("[GB] No objects in aim direction")
        end
        return false
    end

    if objectInfo.type == "vehicle" then
        GamepadBallistics.DamageVehicle(player, objectInfo.object, weapon, objectInfo.distance)
        return true

    elseif objectInfo.type == "window" then
        -- IsoThumpable windows need different handling than IsoWindow
        if objectInfo.isThumpable then
            GamepadBallistics.DamageThumpable(player, objectInfo.object, weapon, objectInfo.distance, objectInfo.square)
        else
            GamepadBallistics.SmashWindow(player, objectInfo.object, objectInfo.square)
        end
        return true

    elseif objectInfo.type == "door" then
        -- IsoThumpable doors vs IsoDoor
        if objectInfo.isThumpable then
            GamepadBallistics.DamageThumpable(player, objectInfo.object, weapon, objectInfo.distance, objectInfo.square)
        else
            GamepadBallistics.DamageDoor(player, objectInfo.object, weapon, objectInfo.square)
        end
        return true

    elseif objectInfo.type == "thumpable" then
        GamepadBallistics.DamageThumpable(player, objectInfo.object, weapon, objectInfo.distance, objectInfo.square)
        return true
    end

    return false
end

-- Apply damage to the target
function GamepadBallistics.ApplyHit(player, target, weapon, distance)
    -- Calculate damage using vanilla weapon stats with sandbox multipliers
    local minDmg = weapon:getMinDamage()
    local maxDmg = weapon:getMaxDamage()
    local damage = GamepadBallistics.GetDamage(minDmg, maxDmg)

    -- Distance penalty to damage (use sandbox-modified max range)
    local maxRange = GamepadBallistics.GetMaxRange(weapon)
    if maxRange > 0 then
        local rangeFactor = 1 - (distance / maxRange) * DAMAGE_RANGE_PENALTY
        damage = damage * rangeFactor
    end

    -- Critical hit check using weapon stats (per BALLISTICS.md)
    local isCrit = false
    local accMod = GamepadBallistics.Accuracy.GetModifier()
    local critRoll, critChance = GamepadBallistics.RollCritical(player, weapon, distance, accMod)

    -- Force crit on knocked down/floored targets (execution bonus)
    local isTargetDown = EXECUTION_ALWAYS_CRIT and GamepadBallistics.IsTargetKnockedDown(target)

    if critRoll or isTargetDown then
        -- Use weapon's crit multiplier with sandbox crit damage multiplier
        local critMultiplier = GamepadBallistics.GetCritMultiplier(weapon)
        damage = GamepadBallistics.ApplyCritDamage(damage, critMultiplier)
        isCrit = true
    end

    -- Apply damage using vanilla Hit method
    target:Hit(weapon, player, damage, false, damage, false)

    -- Add blood effect
    target:addBlood(BLOOD_SINGLE_HIT)

    -- Set attacker for aggro
    target:setAttackedBy(player)

    -- Trigger vanilla OnWeaponHitCharacter event for compatibility
    pcall(function()
        triggerEvent("OnWeaponHitCharacter", player, target, weapon, damage)
    end)

    -- Award XP (uses sandbox multiplier if available)
    AwardXP(player, Perks.Aiming, XP_HIT)

    -- Store last damage dealt for this zombie
    GamepadBallistics.LastDamageDealt[target] = damage

    -- Check for kill
    if target:getHealth() <= 0 then
        pcall(function()
            player:setZombieKills(player:getZombieKills() + 1)
        end)
        pcall(function()
            player:setLastHitCount(1)
        end)

        -- Kill XP bonus (uses sandbox multiplier if available)
        AwardXP(player, Perks.Aiming, XP_KILL)
    end

    if GamepadBallistics.Config.DebugMode then
        local critStr = isCrit and " CRIT!" or ""
        print(string.format("[GB] HIT%s - Dmg: %.2f, Dist: %.1f, HP: %.2f",
            critStr, damage, distance, target:getHealth()))
    end

    return damage, isCrit
end

-- Handle a miss
function GamepadBallistics.HandleMiss(player, weapon, target, hitChance)
    if GamepadBallistics.Config.DebugMode then
        print(string.format("[GB] MISS - Chance was: %.1f%%", hitChance))
    end
end

-- Apply aim snap (snaps character facing to zombie target)
-- Only works for zombies, not objects
-- Note: This fights with stick/mouse input - the game's input system may override this each frame.
-- The effect is a "soft" aim assist that tries to point at the target.
local function ApplyAimSnap(player, target)
    if not GamepadBallistics.getOption then return end
    if not GamepadBallistics.getOption("AimSnap") then return end
    if not target then return end

    pcall(function()
        local targetX = target:getX()
        local targetY = target:getY()
        -- Use the game's built-in face location method
        player:faceLocationF(targetX, targetY)
    end)
end

-- Process shotgun shot (pellet simulation - same target can be hit multiple times)
-- primaryTarget: the main target, spread cone is centered on direction to this target
function GamepadBallistics.ProcessShotgunShot(player, weapon, primaryTarget, aimingLevel, baseHitChance, maxHitCount)
    local projectileCount = 9
    pcall(function()
        projectileCount = weapon:getProjectileCount() or 9
    end)

    -- Find all targets in spread cone (centered on direction to primary target)
    local allTargets = GamepadBallistics.FindAllTargetsInCone(player, weapon, primaryTarget)

    -- Ensure primary target is included (it's always hittable even if at edge of spread)
    local primaryIncluded = false
    for _, t in ipairs(allTargets) do
        if t.zombie == primaryTarget then
            primaryIncluded = true
            break
        end
    end
    if not primaryIncluded and primaryTarget then
        local px, py = player:getX(), player:getY()
        local tx, ty = primaryTarget:getX(), primaryTarget:getY()
        local dist = math.sqrt((tx - px) * (tx - px) + (ty - py) * (ty - py))
        table.insert(allTargets, 1, { zombie = primaryTarget, distance = dist, x = tx, y = ty })
    end

    if #allTargets == 0 then
        -- No zombie targets - try to hit objects
        local hitObject = GamepadBallistics.ProcessObjectHit(player, weapon)

        if not hitObject and GamepadBallistics.Config.DebugMode then
            print("[GB] Shotgun: No targets or objects in cone")
        end

        GamepadBallistics.LastShotResult = hitObject and "object" or nil
        return
    end

    -- Limit targets to maxHitCount (closest zombies only)
    if #allTargets > maxHitCount then
        local limitedTargets = {}
        for i = 1, maxHitCount do
            limitedTargets[i] = allTargets[i]
        end
        allTargets = limitedTargets

        if GamepadBallistics.Config.DebugMode then
            print(string.format("[GB] Shotgun: Limited to %d closest targets", maxHitCount))
        end
    end

    -- Get weapon stats for damage calculation (with sandbox multipliers)
    local minDmg = weapon:getMinDamage()
    local maxDmg = weapon:getMaxDamage()
    local maxRange = GamepadBallistics.GetMaxRange(weapon)

    -- Track hits per zombie for damage accumulation
    local hitsByZombie = {}  -- zombie -> {hits, totalDamage, isCrit}

    local anyHit = false

    -- Simulate each pellet
    for pelletNum = 1, projectileCount do
        -- Pick a target for this pellet (weighted by distance - closer = more likely)
        local target, distance = GamepadBallistics.PickPelletTarget(allTargets, maxRange)

        if target then
            -- Calculate hit chance for this pellet
            -- Spread penalty: pellets further from center have lower accuracy
            local spreadFactor = math.abs(pelletNum - (projectileCount / 2)) / (projectileCount / 2)
            local spreadPenalty = spreadFactor * PELLET_SPREAD_PENALTY
            local pelletHitChance = math.max(2, baseHitChance - spreadPenalty)

            -- Distance also affects pellet accuracy (spread widens with distance)
            local distanceRatio = distance / maxRange
            local distanceSpreadPenalty = distanceRatio * PELLET_DISTANCE_SPREAD
            pelletHitChance = math.max(2, pelletHitChance - distanceSpreadPenalty)

            -- Apply light penalty based on target's lighting conditions
            local lightMult = GamepadBallistics.GetLightPenaltyMultiplier(target)
            pelletHitChance = pelletHitChance * lightMult

            -- Roll for hit
            local roll = ZombRandFloat(0, 100)

            if roll <= pelletHitChance then
                -- Calculate this pellet's damage (full weapon damage per pellet) with sandbox multipliers
                local pelletDamage = GamepadBallistics.GetDamage(minDmg, maxDmg)

                -- Distance penalty to damage
                if maxRange > 0 then
                    local rangeFactor = 1 - (distance / maxRange) * DAMAGE_RANGE_PENALTY
                    pelletDamage = pelletDamage * rangeFactor
                end

                -- Critical roll per pellet
                local isCrit = false
                local accMod = GamepadBallistics.Accuracy.GetModifier()
                local critRoll = GamepadBallistics.RollCritical(player, weapon, distance, accMod)

                -- Force crit on knocked down/floored targets (execution bonus)
                local isTargetDown = EXECUTION_ALWAYS_CRIT and GamepadBallistics.IsTargetKnockedDown(target)

                if critRoll or isTargetDown then
                    local critMultiplier = GamepadBallistics.GetCritMultiplier(weapon)
                    pelletDamage = GamepadBallistics.ApplyCritDamage(pelletDamage, critMultiplier)
                    isCrit = true
                end

                -- Track hits on this zombie
                if not hitsByZombie[target] then
                    hitsByZombie[target] = { hits = 0, crits = 0, totalDamage = 0, distance = distance }
                end
                hitsByZombie[target].hits = hitsByZombie[target].hits + 1
                if isCrit then
                    hitsByZombie[target].crits = hitsByZombie[target].crits + 1
                end
                hitsByZombie[target].totalDamage = hitsByZombie[target].totalDamage + pelletDamage
                anyHit = true
            end
        end
    end

    -- Apply accumulated damage to each zombie that was hit
    for zombie, hitData in pairs(hitsByZombie) do
        local totalDamage = hitData.totalDamage

        -- Apply damage
        zombie:Hit(weapon, player, totalDamage, false, totalDamage, false)
        zombie:addBlood(BLOOD_PELLET_BASE + hitData.hits * BLOOD_PELLET_PER_HIT)
        zombie:setAttackedBy(player)
        GamepadBallistics.LastDamageDealt[zombie] = totalDamage

        -- Trigger vanilla OnWeaponHitCharacter event for compatibility
        pcall(function()
            triggerEvent("OnWeaponHitCharacter", player, zombie, weapon, totalDamage)
        end)

        -- Award XP for hits (1 XP per pellet that hit, uses sandbox multiplier)
        AwardXP(player, Perks.Aiming, XP_HIT * hitData.hits)

        if GamepadBallistics.Config.DebugMode then
            local critStr = hitData.crits > 0 and string.format(" (%d CRITS)", hitData.crits) or ""
            print(string.format("[GB] Shotgun: %d pellets hit zombie, Dmg=%.2f, Dist=%.1f%s",
                hitData.hits, totalDamage, hitData.distance, critStr))
        end

        -- Check for kill
        if zombie:getHealth() <= 0 then
            pcall(function() player:setZombieKills(player:getZombieKills() + 1) end)
            pcall(function() player:setLastHitCount(1) end)
            AwardXP(player, Perks.Aiming, XP_KILL)
        end
    end

    -- Count total hits for debug
    if GamepadBallistics.Config.DebugMode then
        local totalHits = 0
        local zombiesHit = 0
        for _, hitData in pairs(hitsByZombie) do
            totalHits = totalHits + hitData.hits
            zombiesHit = zombiesHit + 1
        end
        print(string.format("[GB] Shotgun summary: %d/%d pellets hit, %d zombies affected",
            totalHits, projectileCount, zombiesHit))
    end

    GamepadBallistics.LastShotResult = anyHit and "hit" or "miss"
end

-- Pick a target for a pellet (weighted by distance - closer targets more likely)
function GamepadBallistics.PickPelletTarget(targets, maxRange)
    if #targets == 0 then return nil, 0 end
    if #targets == 1 then return targets[1].zombie, targets[1].distance end

    -- Calculate weights (inverse distance - closer = higher weight)
    local totalWeight = 0
    local weights = {}

    for i, targetInfo in ipairs(targets) do
        -- Weight: closer targets get much higher weight
        local distanceRatio = targetInfo.distance / maxRange
        local weight = (1 - distanceRatio) ^ 2  -- Squared for stronger bias toward close targets
        weight = math.max(weight, PIERCE_MIN_WEIGHT)  -- Minimum weight so far targets can still be hit
        weights[i] = weight
        totalWeight = totalWeight + weight
    end

    -- Random selection based on weights
    local roll = ZombRandFloat(0, totalWeight)
    local cumulative = 0

    for i, weight in ipairs(weights) do
        cumulative = cumulative + weight
        if roll <= cumulative then
            return targets[i].zombie, targets[i].distance
        end
    end

    -- Fallback to first target
    return targets[1].zombie, targets[1].distance
end

-- Process piercing rifle shot
function GamepadBallistics.ProcessPiercingShot(player, weapon, primaryTarget, primaryDistance, aimingLevel, baseHitChance, maxHitCount)
    maxHitCount = maxHitCount or 1

    -- baseHitChance already includes accuracy penalties from CalculateHitChance
    -- Apply light penalty based on primary target's lighting conditions
    local lightMult = GamepadBallistics.GetLightPenaltyMultiplier(primaryTarget)
    local finalHitChance = baseHitChance * lightMult

    -- Roll for primary target
    local roll = ZombRandFloat(0, 100)
    local hitPrimary = roll <= finalHitChance

    if not hitPrimary then
        GamepadBallistics.HandleMiss(player, weapon, primaryTarget, finalHitChance)
        GamepadBallistics.LastShotResult = "miss"
        return
    end

    -- Hit primary target
    local damage, isCrit = GamepadBallistics.ApplyHit(player, primaryTarget, weapon, primaryDistance)

    if GamepadBallistics.Config.DebugMode then
        print(string.format("[GB] Piercing HIT primary: Dmg=%.2f%s", damage, isCrit and " CRIT!" or ""))
    end

    -- Try to pierce through to additional targets
    if maxHitCount > 1 then
        local behindTargets = GamepadBallistics.FindTargetsBehind(player, primaryTarget, weapon, maxHitCount - 1)
        local currentDamageMult = PIERCE_DAMAGE_FALLOFF

        for i, targetInfo in ipairs(behindTargets) do
            local target = targetInfo.zombie
            local distance = targetInfo.distance

            -- Piercing penalty per target
            local piercePenalty = i * PIERCE_HIT_PENALTY
            local pierceHitChance = math.max(0, finalHitChance - piercePenalty)

            -- Apply light penalty for this target's lighting conditions
            local pierceLightMult = GamepadBallistics.GetLightPenaltyMultiplier(target)
            pierceHitChance = pierceHitChance * pierceLightMult

            local pierceRoll = ZombRandFloat(0, 100)
            if pierceRoll > pierceHitChance then
                -- Piercing stopped
                if GamepadBallistics.Config.DebugMode then
                    print(string.format("[GB] Piercing STOPPED at target #%d", i + 1))
                end
                break
            end

            -- Calculate reduced damage with sandbox multipliers
            local minDmg = weapon:getMinDamage()
            local maxDmg = weapon:getMaxDamage()
            local pierceDamage = GamepadBallistics.GetDamage(minDmg, maxDmg) * currentDamageMult

            -- Distance penalty (use sandbox-modified max range)
            local maxRange = GamepadBallistics.GetMaxRange(weapon)
            if maxRange > 0 then
                local rangeFactor = 1 - (distance / maxRange) * DAMAGE_RANGE_PENALTY
                pierceDamage = pierceDamage * rangeFactor
            end

            -- Apply damage (no crit on pierce-through)
            target:Hit(weapon, player, pierceDamage, false, pierceDamage, false)
            target:addBlood(BLOOD_PIERCE)
            target:setAttackedBy(player)
            GamepadBallistics.LastDamageDealt[target] = pierceDamage

            -- Trigger vanilla OnWeaponHitCharacter event for compatibility
            pcall(function()
                triggerEvent("OnWeaponHitCharacter", player, target, weapon, pierceDamage)
            end)

            -- Award XP for pierce hit (uses sandbox multiplier)
            AwardXP(player, Perks.Aiming, XP_HIT)

            if GamepadBallistics.Config.DebugMode then
                print(string.format("[GB] Piercing HIT #%d: Dmg=%.2f (%.0f%%), Dist=%.1f",
                    i + 1, pierceDamage, currentDamageMult * 100, distance))
            end

            -- Check for kill
            if target:getHealth() <= 0 then
                pcall(function() player:setZombieKills(player:getZombieKills() + 1) end)
                pcall(function() player:setLastHitCount(1) end)
                AwardXP(player, Perks.Aiming, XP_KILL)
            end

            -- Reduce damage for next target
            currentDamageMult = currentDamageMult * PIERCE_DAMAGE_FALLOFF
        end
    end

    GamepadBallistics.LastShotResult = "hit"
end

-- Break objects in line of fire (shoot-through)
-- Called when shooting at a zombie with objects between player and target
function GamepadBallistics.BreakObjectsInLine(player, target, weapon)
    local objectsInLine = GamepadBallistics.FindObjectsBetween(
        player, target:getX(), target:getY(), weapon
    )

    for _, objInfo in ipairs(objectsInLine) do
        if objInfo.type == "window" then
            if objInfo.isThumpable then
                -- Thumpable window - damage it
                GamepadBallistics.DamageThumpable(player, objInfo.object, weapon, objInfo.distance, objInfo.square)
            else
                -- IsoWindow - smash it
                GamepadBallistics.SmashWindow(player, objInfo.object, objInfo.square)
            end

            if GamepadBallistics.Config.DebugMode then
                print("[GB] Shoot-through: Window broken")
            end
        end
    end
end

-- Main shot processing function
function GamepadBallistics.ProcessShot(player, weapon, maxHitCount)
    maxHitCount = maxHitCount or 1

    -- Find best target using 3-tier cone system
    local target, distance, cone = GamepadBallistics.FindBestTarget(player, weapon)

    if not target then
        -- No zombie target - try to hit objects (vehicles, windows)
        local hitObject = GamepadBallistics.ProcessObjectHit(player, weapon)

        if not hitObject and GamepadBallistics.Config.DebugMode then
            print("[GB] No valid target or object in range")
        end

        GamepadBallistics.LastShotResult = hitObject and "object" or nil
        return
    end

    -- Break any objects in line of fire before hitting the zombie (shoot-through)
    GamepadBallistics.BreakObjectsInLine(player, target, weapon)

    -- Get aiming skill for accuracy calculation
    local aimingLevel = 0
    pcall(function()
        aimingLevel = player:getPerkLevel(Perks.Aiming)
    end)

    -- Calculate base hit chance from weapon/distance
    local baseHitChance = GamepadBallistics.CalculateHitChance(player, weapon, distance)

    -- Determine weapon type and process accordingly
    local weaponType = GamepadBallistics.GetWeaponType(weapon)

    if GamepadBallistics.Config.DebugMode then
        local accState = GamepadBallistics.Accuracy.GetState()
        local lightLevel = target and GamepadBallistics.GetTargetLightLevel(target) or 1.0
        local lightMult = target and GamepadBallistics.GetLightPenaltyMultiplier(target) or 1.0
        print(string.format("[GB] Shot: Type=%s Base=%.1f%% Light=%.2f(x%.2f) Move=-%.1f Turn=-%.1f Steady=+%.1f Recoil=%d Dist=%.1f",
            weaponType, baseHitChance, lightLevel, lightMult,
            accState.movePenalty or 0, accState.turnPenalty or 0, accState.steadyAimBonus or 0,
            accState.cachedRecoilDelay or 0,
            distance))
    end

    -- Apply recoil penalty for this shot (skill reduces recoil)
    GamepadBallistics.Accuracy.ApplyRecoil(weapon, player)

    if weaponType == "shotgun" then
        -- Multi-target shotgun (pass primary target so spread cone centers on it)
        GamepadBallistics.ProcessShotgunShot(player, weapon, target, aimingLevel, baseHitChance, maxHitCount)
    elseif weaponType == "piercing" then
        -- Piercing rifle
        GamepadBallistics.ProcessPiercingShot(player, weapon, target, distance, aimingLevel, baseHitChance, maxHitCount)
    else
        -- Single target (pistols, etc.)
        -- baseHitChance already includes accuracy penalties from CalculateHitChance
        -- Apply light penalty based on target's lighting conditions
        local lightMult = GamepadBallistics.GetLightPenaltyMultiplier(target)
        local finalHitChance = baseHitChance * lightMult

        local roll = ZombRandFloat(0, 100)

        if roll <= finalHitChance then
            local damage = GamepadBallistics.ApplyHit(player, target, weapon, distance)
            GamepadBallistics.LastShotResult = "hit"
        else
            GamepadBallistics.HandleMiss(player, weapon, target, finalHitChance)
            GamepadBallistics.LastShotResult = "miss"
        end
    end
end

-- Determine weapon type for multi-target handling
function GamepadBallistics.GetWeaponType(weapon)
    if not weapon then return "single" end

    -- Check for shotgun (multiple projectiles)
    if WS.isShotgun(weapon) then
        return "shotgun"
    end

    -- Check for piercing rifle
    if WS.isPiercing(weapon) then
        return "piercing"
    end

    return "single"
end

-- Update current target state (called every frame while aiming)
function GamepadBallistics.UpdateTargetState(player, weapon)
    if not player or not weapon then
        GamepadBallistics.CurrentTarget = nil
        GamepadBallistics.CurrentHitChance = 0
        GamepadBallistics.CurrentDistance = 0
        GamepadBallistics.CurrentCone = nil
        GamepadBallistics.CurrentTargets = {}
        GamepadBallistics.WeaponType = nil
        GamepadBallistics.CurrentObjectTarget = nil
        GamepadBallistics.ObjectsInLine = {}
        return
    end

    -- Update accuracy state (pass weapon for recoil-based recovery time)
    GamepadBallistics.Accuracy.Update(player, weapon)

    -- Determine weapon type
    local weaponType = GamepadBallistics.GetWeaponType(weapon)
    GamepadBallistics.WeaponType = weaponType

    -- Get aiming skill
    local aimingLevel = 0
    pcall(function()
        aimingLevel = player:getPerkLevel(Perks.Aiming)
    end)

    -- Clear object state
    GamepadBallistics.CurrentObjectTarget = nil
    GamepadBallistics.ObjectsInLine = {}

    -- Find primary target with 3-tier cone
    local target, distance, cone = GamepadBallistics.FindBestTarget(player, weapon)

    -- Clear targets list
    GamepadBallistics.CurrentTargets = {}

    if target then
        GamepadBallistics.CurrentTarget = target
        GamepadBallistics.CurrentDistance = distance
        GamepadBallistics.CurrentCone = cone

        -- Calculate hit chance (already includes accuracy penalties from HitCalc)
        local baseHitChance = GamepadBallistics.CalculateHitChanceSilent(player, weapon, distance)

        -- Apply light penalty based on target's lighting conditions
        local lightMult = GamepadBallistics.GetLightPenaltyMultiplier(target)
        GamepadBallistics.CurrentHitChance = baseHitChance * lightMult
        GamepadBallistics.CurrentLightLevel = GamepadBallistics.GetTargetLightLevel(target)

        -- Add primary target to list
        table.insert(GamepadBallistics.CurrentTargets, {
            zombie = target,
            distance = distance,
            isPrimary = true,
            type = "primary",
            hitChance = GamepadBallistics.CurrentHitChance
        })

        -- For shotguns: show targets in spread cone (centered on primary target direction)
        if weaponType == "shotgun" then
            local maxHitCount = GetScriptMaxHitCount(weapon)

            if maxHitCount > 1 then
                local allTargets = GamepadBallistics.FindAllTargetsInCone(player, weapon, target)
                local targetIndex = 1
                for _, t in ipairs(allTargets) do
                    if t.zombie ~= target and targetIndex < maxHitCount then
                        targetIndex = targetIndex + 1
                        -- Farther targets have lower chance of being hit by pellets
                        local maxRange = GamepadBallistics.GetMaxRange(weapon)
                        local distanceRatio = t.distance / maxRange
                        local distancePenalty = distanceRatio * 20
                        -- Use base hit chance and apply this target's light penalty
                        local targetLightMult = GamepadBallistics.GetLightPenaltyMultiplier(t.zombie)
                        local adjHitChance = math.max(2, (baseHitChance - distancePenalty) * targetLightMult)

                        table.insert(GamepadBallistics.CurrentTargets, {
                            zombie = t.zombie,
                            distance = t.distance,
                            isPrimary = false,
                            type = "spread",
                            hitChance = adjHitChance
                        })
                    end
                end
            end
        -- For piercing: find targets behind primary
        elseif weaponType == "piercing" then
            local maxHitCount = GetScriptMaxHitCount(weapon)

            if maxHitCount > 1 then
                local behindTargets = GamepadBallistics.FindTargetsBehind(player, target, weapon, maxHitCount - 1)
                for i, t in ipairs(behindTargets) do
                    -- Piercing penalty: -20% hit chance per target
                    local piercePenalty = i * 20
                    -- Apply this target's light penalty
                    local targetLightMult = GamepadBallistics.GetLightPenaltyMultiplier(t.zombie)
                    local adjHitChance = math.max(0, (GamepadBallistics.CurrentHitChance - piercePenalty) * targetLightMult)

                    table.insert(GamepadBallistics.CurrentTargets, {
                        zombie = t.zombie,
                        distance = t.distance,
                        isPrimary = false,
                        type = "pierce",
                        hitChance = adjHitChance
                    })
                end
            end
        end

        -- Check for objects in line of fire (for shoot-through)
        GamepadBallistics.ObjectsInLine = GamepadBallistics.FindObjectsBetween(
            player, target:getX(), target:getY(), weapon
        )

        -- Apply aim snap if enabled (zombies only)
        ApplyAimSnap(player, target)
    else
        GamepadBallistics.CurrentTarget = nil
        GamepadBallistics.CurrentHitChance = 0
        GamepadBallistics.CurrentDistance = 0
        GamepadBallistics.CurrentCone = nil
        GamepadBallistics.CurrentLightLevel = nil

        -- No zombie target - check for object target directly in front
        GamepadBallistics.CurrentObjectTarget = GamepadBallistics.FindObjectWithHealthInfo(player, weapon)
    end
end

-- Main event hook - called when weapon swing reaches hit point
function GamepadBallistics.OnWeaponSwing(character, handWeapon)
    -- Only process for the local player
    if not character or character ~= getPlayer() then
        return
    end

    -- Only process ranged weapons
    if not handWeapon:isRanged() then
        return
    end

    -- Only process firearms (not thrown weapons, bows, etc.)
    local subCat = handWeapon:getSubCategory()
    if subCat ~= "Firearm" and subCat ~= "BBGun" then
        return
    end

    -- Check for thrown weapons using SwingAnim
    local swingAnim = handWeapon:getSwingAnim()
    if swingAnim == "Throw" then
        return
    end

    -- Read original maxHitCount from script definition (cached for performance)
    local originalMaxHitCount = GetScriptMaxHitCount(handWeapon)

    -- Prevent vanilla hit processing by setting max hit count to 0
    handWeapon:setMaxHitCount(0)

    -- Process our custom hit logic (pass original maxHitCount)
    GamepadBallistics.ProcessShot(character, handWeapon, originalMaxHitCount)
end

-- Per-tick update for target tracking
local wasAiming = false
local function OnPlayerUpdate(player)
    if not player or player ~= getPlayer() then return end

    -- Check if player is aiming with a firearm
    local weapon = player:getPrimaryHandItem()
    if not weapon then
        if wasAiming then
            GamepadBallistics.Accuracy.Reset()
            wasAiming = false
        end
        GamepadBallistics.CurrentTarget = nil
        GamepadBallistics.CurrentTargets = {}
        GamepadBallistics.CurrentHitChance = 0
        GamepadBallistics.WeaponType = nil
        return
    end

    -- Check if it's a ranged weapon (must be HandWeapon first, then check isRanged)
    if not instanceof(weapon, "HandWeapon") or not weapon:isRanged() then
        if wasAiming then
            GamepadBallistics.Accuracy.Reset()
            wasAiming = false
        end
        GamepadBallistics.CurrentTarget = nil
        GamepadBallistics.CurrentTargets = {}
        GamepadBallistics.CurrentHitChance = 0
        GamepadBallistics.WeaponType = nil
        return
    end

    -- Check if player is aiming
    local isAiming = false
    pcall(function()
        isAiming = player:isAiming()
    end)

    if isAiming then
        wasAiming = true
        GamepadBallistics.UpdateTargetState(player, weapon)
    else
        if wasAiming then
            GamepadBallistics.Accuracy.Reset()
            wasAiming = false
        end
        GamepadBallistics.CurrentTarget = nil
        GamepadBallistics.CurrentTargets = {}
        GamepadBallistics.CurrentHitChance = 0
        GamepadBallistics.WeaponType = nil
    end
end

-- Initialize mod when game starts
local function OnGameStart()
    LoadConfig()
    print("[GamepadBallistics] Loaded")
end

-- Register events
Events.OnGameStart.Add(OnGameStart)
Events.OnWeaponSwingHitPoint.Add(GamepadBallistics.OnWeaponSwing)
Events.OnPlayerUpdate.Add(OnPlayerUpdate)

return GamepadBallistics
