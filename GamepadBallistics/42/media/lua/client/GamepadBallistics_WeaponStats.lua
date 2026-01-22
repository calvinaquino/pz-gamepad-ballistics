--[[
    Gamepad Ballistics - Weapon Stats Helper

    Safe wrapper functions for weapon stat access.
    Many weapon methods don't exist on all weapons (e.g., pistols don't have
    getPiercingBullets), so we need to check method existence before calling.

    Performance optimized:
    - No closure creation (uses pcall with method reference directly)
    - Method existence cached per weapon class
    - Fast path for common cases
]]

GamepadBallistics = GamepadBallistics or {}
GamepadBallistics.WeaponStats = {}

-- Cache for method existence by weapon type (avoids repeated checks)
local methodCache = {}

-- Generic safe getter: checks if method exists, calls it, returns default on failure
-- Optimized: no closure creation, direct pcall on method
local function safeGet(weapon, methodName, default)
    if not weapon then return default end

    local method = weapon[methodName]
    if not method then return default end

    -- Direct pcall without closure (faster)
    local success, result = pcall(method, weapon)

    if success and result ~= nil then
        return result
    end
    return default
end

-- ============================================================================
-- DAMAGE STATS
-- ============================================================================

function GamepadBallistics.WeaponStats.getMinDamage(weapon)
    return safeGet(weapon, "getMinDamage", 0.5)
end

function GamepadBallistics.WeaponStats.getMaxDamage(weapon)
    return safeGet(weapon, "getMaxDamage", 1.0)
end

function GamepadBallistics.WeaponStats.getCritDmgMultiplier(weapon)
    return safeGet(weapon, "getCritDmgMultiplier", 2.0)
end

-- ============================================================================
-- RANGE STATS
-- ============================================================================

function GamepadBallistics.WeaponStats.getMaxRange(weapon)
    return safeGet(weapon, "getMaxRange", 10)
end

function GamepadBallistics.WeaponStats.getMinRange(weapon)
    return safeGet(weapon, "getMinRange", 0.6)
end

-- ============================================================================
-- HIT CHANCE STATS
-- ============================================================================

function GamepadBallistics.WeaponStats.getHitChance(weapon)
    local chance = safeGet(weapon, "getHitChance", 50)
    -- Some weapons may have 0 hit chance, use reasonable default
    if chance <= 0 then chance = 50 end
    return chance
end

function GamepadBallistics.WeaponStats.getAimingPerkHitChanceModifier(weapon)
    return safeGet(weapon, "getAimingPerkHitChanceModifier", 4)
end

-- ============================================================================
-- CRITICAL HIT STATS
-- ============================================================================

function GamepadBallistics.WeaponStats.getCriticalChance(weapon)
    return safeGet(weapon, "getCriticalChance", 0)
end

function GamepadBallistics.WeaponStats.getAimingPerkCritModifier(weapon)
    return safeGet(weapon, "getAimingPerkCritModifier", 6)
end

-- ============================================================================
-- MULTI-TARGET STATS
-- ============================================================================

function GamepadBallistics.WeaponStats.getMaxHitCount(weapon)
    return safeGet(weapon, "getMaxHitCount", 1)
end

function GamepadBallistics.WeaponStats.getProjectileCount(weapon)
    return safeGet(weapon, "getProjectileCount", 1)
end

function GamepadBallistics.WeaponStats.getPiercingBullets(weapon)
    return safeGet(weapon, "getPiercingBullets", false) == true
end

-- ============================================================================
-- RECOIL / HANDLING STATS
-- ============================================================================

function GamepadBallistics.WeaponStats.getRecoilDelay(weapon)
    return safeGet(weapon, "getRecoilDelay", 15)
end

function GamepadBallistics.WeaponStats.getAimingTime(weapon)
    return safeGet(weapon, "getAimingTime", 30)
end

-- ============================================================================
-- CONDITION STATS
-- ============================================================================

function GamepadBallistics.WeaponStats.getCondition(weapon)
    return safeGet(weapon, "getCondition", 100)
end

function GamepadBallistics.WeaponStats.getConditionMax(weapon)
    return safeGet(weapon, "getConditionMax", 100)
end

function GamepadBallistics.WeaponStats.getConditionPercent(weapon)
    local cond = GamepadBallistics.WeaponStats.getCondition(weapon)
    local maxCond = GamepadBallistics.WeaponStats.getConditionMax(weapon)
    if maxCond <= 0 then return 1.0 end
    return cond / maxCond
end

-- ============================================================================
-- KNOCKBACK STATS
-- ============================================================================

function GamepadBallistics.WeaponStats.getKnockdownMod(weapon)
    return safeGet(weapon, "getKnockdownMod", 2.0)
end

function GamepadBallistics.WeaponStats.getPushBackMod(weapon)
    return safeGet(weapon, "getPushBackMod", 0.3)
end

-- ============================================================================
-- TYPE CHECKS
-- ============================================================================

function GamepadBallistics.WeaponStats.isRanged(weapon)
    return safeGet(weapon, "isRanged", false) == true
end

function GamepadBallistics.WeaponStats.getSubCategory(weapon)
    return safeGet(weapon, "getSubCategory", "")
end

function GamepadBallistics.WeaponStats.isFirearm(weapon)
    local subCat = GamepadBallistics.WeaponStats.getSubCategory(weapon)
    return subCat == "Firearm" or subCat == "BBGun"
end

function GamepadBallistics.WeaponStats.isShotgun(weapon)
    return GamepadBallistics.WeaponStats.getProjectileCount(weapon) > 1
end

function GamepadBallistics.WeaponStats.isPiercing(weapon)
    return GamepadBallistics.WeaponStats.getPiercingBullets(weapon)
end

-- ============================================================================
-- UTILITY
-- ============================================================================

-- Get all relevant stats as a table (useful for debugging)
function GamepadBallistics.WeaponStats.getAll(weapon)
    return {
        minDamage = GamepadBallistics.WeaponStats.getMinDamage(weapon),
        maxDamage = GamepadBallistics.WeaponStats.getMaxDamage(weapon),
        maxRange = GamepadBallistics.WeaponStats.getMaxRange(weapon),
        minRange = GamepadBallistics.WeaponStats.getMinRange(weapon),
        hitChance = GamepadBallistics.WeaponStats.getHitChance(weapon),
        aimingPerkHitMod = GamepadBallistics.WeaponStats.getAimingPerkHitChanceModifier(weapon),
        critChance = GamepadBallistics.WeaponStats.getCriticalChance(weapon),
        aimingPerkCritMod = GamepadBallistics.WeaponStats.getAimingPerkCritModifier(weapon),
        critMultiplier = GamepadBallistics.WeaponStats.getCritDmgMultiplier(weapon),
        maxHitCount = GamepadBallistics.WeaponStats.getMaxHitCount(weapon),
        projectileCount = GamepadBallistics.WeaponStats.getProjectileCount(weapon),
        piercing = GamepadBallistics.WeaponStats.getPiercingBullets(weapon),
        recoilDelay = GamepadBallistics.WeaponStats.getRecoilDelay(weapon),
        knockdownMod = GamepadBallistics.WeaponStats.getKnockdownMod(weapon),
        pushBackMod = GamepadBallistics.WeaponStats.getPushBackMod(weapon),
        isShotgun = GamepadBallistics.WeaponStats.isShotgun(weapon),
        isPiercing = GamepadBallistics.WeaponStats.isPiercing(weapon),
    }
end

return GamepadBallistics.WeaponStats
