--[[
    Gamepad Ballistics - Hit Calculation Module
    Calculates hit chance based on weapon stats, distance, and player skill
]]

GamepadBallistics = GamepadBallistics or {}

-- Shorthand for weapon stats helper (loaded by Core before this file)
local WS = GamepadBallistics.WeaponStats

-- Get weapon hit chance including attachment bonuses and sandbox multipliers
local function GetWeaponHitChance(weapon)
    -- Use sandbox-modified hit chance if available
    if GamepadBallistics.GetBaseHitChance then
        return GamepadBallistics.GetBaseHitChance(weapon)
    end
    return WS.getHitChance(weapon)
end

-- Get aiming skill bonus (uses weapon's AimingPerkHitChanceModifier) with sandbox multipliers
local function GetSkillBonus(player, weapon)
    -- Use sandbox-modified skill bonus if available
    if GamepadBallistics.GetSkillHitBonus then
        return GamepadBallistics.GetSkillHitBonus(player, weapon)
    end
    local aimingSkill = player:getPerkLevel(Perks.Aiming)
    local perLevelBonus = WS.getAimingPerkHitChanceModifier(weapon)
    return aimingSkill * perLevelBonus
end

-- Get distance penalty (additive, percentage points)
-- Returns 0 at point blank, up to 50 at max range
local function GetDistancePenalty(distance, maxRange)
    if maxRange <= 0 then
        return 0
    end

    -- Linear falloff: 0% penalty at point blank, -50% at max range
    local distanceRatio = math.min(distance / maxRange, 1.0)
    local penalty = distanceRatio * 50  -- 0 to 50 percentage points

    return penalty
end

-- Get attachment modifier (scopes, laser sights, etc.)
-- Note: weapon:getHitChance() already includes attachment bonuses,
-- so this function returns 0 by default. Can be expanded if needed.
local function GetAttachmentModifier(weapon)
    -- Attachment bonuses are already factored into getHitChance()
    -- Return 0 to avoid double-counting
    return 0
end

-- Get condition modifier (weapon condition affects accuracy)
local function GetConditionModifier(weapon)
    local success, result = pcall(function()
        local condition = weapon:getCondition()
        local maxCondition = weapon:getConditionMax()

        if not condition or not maxCondition or maxCondition <= 0 then
            return 1.0
        end

        local conditionPercent = condition / maxCondition
        -- Mild penalty for poor condition: 100% at full condition, 80% at 0 condition
        return 0.8 + (conditionPercent * 0.2)
    end)

    if success then
        return result
    end
    return 1.0  -- Default: no penalty
end

-- Get player status modifiers (panic, pain, fatigue)
-- Each value fetched separately with fallback to avoid any single failure breaking the function
local function GetPlayerStatusModifier(player)
    local modifier = 1.0

    -- Get aiming level (for panic immunity check)
    local aimingLevel = 0
    pcall(function() aimingLevel = player:getPerkLevel(Perks.Aiming) or 0 end)

    -- Note: Panic and fatigue moodle checks removed due to Java exceptions in Build 42
    -- These caused errors even when wrapped in pcall. The penalties were minor anyway:
    -- - Panic: up to -20% at max panic (immune at aiming 6+)
    -- - Fatigue: up to -10% at max fatigue
    local panic = 0
    local fatigue = 0

    -- Get health from body damage
    local health = 100
    pcall(function()
        local bodyDamage = player:getBodyDamage()
        if bodyDamage then health = bodyDamage:getHealth() or 100 end
    end)

    -- Panic penalty (immune at aiming level 6+)
    if aimingLevel < 6 and panic and panic > 0 then
        modifier = modifier - (panic / 100) * 0.2
    end

    -- Health/pain penalty
    if health then
        local healthPercent = health / 100
        modifier = modifier - (1 - healthPercent) * 0.15
    end

    -- Fatigue penalty
    if fatigue and fatigue > 0 then
        modifier = modifier - fatigue * 0.1
    end

    -- Clamp modifier (inline for speed)
    if modifier < 0.5 then modifier = 0.5 end
    if modifier > 1.0 then modifier = 1.0 end

    return modifier
end

-- Internal hit chance calculation (shared logic)
-- New additive system: Base + SkillBonus - DistancePenalty - MovePenalty - TurnPenalty + SteadyAim
local function CalculateHitChanceInternal(player, weapon, distance, applyAccuracyState)
    -- Safety check for nil parameters
    if not player or not weapon then
        return 50  -- Return default hit chance if called with invalid params
    end

    -- Base hit chance from weapon (includes sandbox BaseHitMult/BaseHitAdd)
    local baseChance = GetWeaponHitChance(weapon)

    -- Add skill bonus (weapon-specific per-level modifier, includes sandbox SkillHitMult/SkillHitAdd)
    local skillBonus = GetSkillBonus(player, weapon)

    -- Get distance penalty (additive) - use sandbox-modified max range
    local maxRange
    if GamepadBallistics.GetMaxRange then
        maxRange = GamepadBallistics.GetMaxRange(weapon)
    else
        maxRange = WS.getMaxRange(weapon)
    end
    local distancePenalty = GetDistancePenalty(distance, maxRange)

    -- Additive formula: Base + Skill - Distance
    local totalChance = baseChance + skillBonus - distancePenalty

    -- Apply condition modifier (still multiplicative - damaged weapons are less reliable)
    local conditionMod = GetConditionModifier(weapon)
    totalChance = totalChance * conditionMod

    -- Apply player status modifier (still multiplicative - panic/pain affect everything)
    local statusMod = GetPlayerStatusModifier(player)
    totalChance = totalChance * statusMod

    -- Apply movement/turning penalties and steady aim bonus via Accuracy module
    if applyAccuracyState ~= false and GamepadBallistics.Accuracy then
        local aimingLevel = player:getPerkLevel(Perks.Aiming)
        totalChance = GamepadBallistics.Accuracy.ApplyToHitChance(totalChance, aimingLevel)
    end

    -- Hard caps (from Accuracy module: 2% min, 98% max)
    local minChance = 2
    local maxChance = 98

    totalChance = math.max(totalChance, minChance)
    totalChance = math.min(totalChance, maxChance)

    return totalChance, baseChance, skillBonus, distancePenalty, conditionMod, statusMod
end

-- Main hit chance calculation function (no logging - use CalculateHitChanceDebug for logging)
function GamepadBallistics.CalculateHitChance(player, weapon, distance)
    local totalChance = CalculateHitChanceInternal(player, weapon, distance)
    return totalChance
end

-- Hit chance calculation with debug logging (only call on actual shots)
function GamepadBallistics.CalculateHitChanceDebug(player, weapon, distance)
    local totalChance, baseChance, skillBonus, distancePenalty, conditionMod, statusMod = CalculateHitChanceInternal(player, weapon, distance)

    -- Get accuracy state for debug output
    local accState = GamepadBallistics.Accuracy and GamepadBallistics.Accuracy.GetState() or {}
    local movePen = accState.movePenalty or 0
    local turnPen = accState.turnPenalty or 0
    local steadyBonus = accState.steadyAimBonus or 0

    print(string.format("[GB] Hit Calc: Base=%d Skill=+%d Dist=-%d Move=-%d Turn=-%d Steady=+%d Cond=%.2f Status=%.2f => Final=%.1f%%",
        baseChance or 50, skillBonus or 0, distancePenalty or 0,
        movePen, turnPen, steadyBonus,
        conditionMod or 1, statusMod or 1, totalChance))

    return totalChance
end

-- Silent hit chance calculation (no logging, for per-frame updates)
function GamepadBallistics.CalculateHitChanceSilent(player, weapon, distance)
    local totalChance = CalculateHitChanceInternal(player, weapon, distance)
    return totalChance
end

-- Get hit chance without accuracy state (for showing "potential" when still)
function GamepadBallistics.CalculateHitChanceRaw(player, weapon, distance)
    local totalChance = CalculateHitChanceInternal(player, weapon, distance, false)
    return totalChance
end

-- Get full breakdown of hit chance components (for debug panel)
function GamepadBallistics.GetHitChanceBreakdown(player, weapon, distance)
    if not player or not weapon then
        return { total = 50, base = 50, skill = 0, distance = 0, move = 0, turn = 0, steady = 0, condition = 1, status = 1 }
    end

    local totalChance, baseChance, skillBonus, distancePenalty, conditionMod, statusMod = CalculateHitChanceInternal(player, weapon, distance)

    -- Get accuracy state
    local accState = GamepadBallistics.Accuracy and GamepadBallistics.Accuracy.GetState() or {}

    return {
        total = totalChance,
        base = baseChance or 50,
        skill = skillBonus or 0,
        distance = distancePenalty or 0,
        move = accState.movePenalty or 0,
        turn = accState.turnPenalty or 0,
        steady = accState.steadyAimBonus or 0,
        condition = conditionMod or 1,
        status = statusMod or 1,
        isMoving = accState.isMoving or false,
        isTurning = accState.isTurning or false,
    }
end

-- Calculate critical hit chance (per BALLISTICS.md) with sandbox multipliers
function GamepadBallistics.CalculateCritChance(player, weapon, distance, accuracyModifier)
    -- Base crit chance from weapon with sandbox multipliers
    local baseCrit
    if GamepadBallistics.GetBaseCritChance then
        baseCrit = GamepadBallistics.GetBaseCritChance(weapon)
    else
        baseCrit = WS.getCriticalChance(weapon)
    end

    -- Skill bonus with sandbox multipliers
    local skillCrit
    if GamepadBallistics.GetSkillCritBonus then
        skillCrit = GamepadBallistics.GetSkillCritBonus(player, weapon)
    else
        local aimingSkill = player:getPerkLevel(Perks.Aiming)
        local perLevelCrit = WS.getAimingPerkCritModifier(weapon)
        skillCrit = aimingSkill * perLevelCrit
    end

    -- Accuracy bonus (up to +10% at full accuracy)
    local accMod = accuracyModifier or 0
    local accuracyBonus = accMod * 10

    -- Distance factor: crit chance goes to 0% at max range (per PZwiki)
    -- Use sandbox-modified max range
    local maxRange
    if GamepadBallistics.GetMaxRange then
        maxRange = GamepadBallistics.GetMaxRange(weapon)
    else
        maxRange = WS.getMaxRange(weapon)
    end
    local distanceFactor = 1.0
    if maxRange > 0 then
        distanceFactor = math.max(0, 1.0 - (distance / maxRange))
    end

    -- Formula: (BaseCrit + SkillBonus + AccuracyBonus) * DistanceFactor
    local totalCrit = (baseCrit + skillCrit + accuracyBonus) * distanceFactor
    totalCrit = math.max(totalCrit, 0)

    return totalCrit
end

-- Get weapon's critical damage multiplier
function GamepadBallistics.GetCritMultiplier(weapon)
    return WS.getCritDmgMultiplier(weapon)
end

-- Check if a shot is a critical hit
function GamepadBallistics.RollCritical(player, weapon, distance, accuracyModifier)
    local critChance = GamepadBallistics.CalculateCritChance(player, weapon, distance, accuracyModifier)
    local roll = ZombRandFloat(0, 100)

    return roll <= critChance, critChance
end

return GamepadBallistics
