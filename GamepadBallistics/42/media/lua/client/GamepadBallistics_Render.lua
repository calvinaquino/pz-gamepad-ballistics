--[[
    Gamepad Ballistics - Render Module
    Renders floating text above targets, cone visualization, and target highlighting

    Shows:
    - Single targeting cone (weighted by distance + angle)
    - Hit chance (with accuracy modifier applied)
    - Accuracy stability (0-100%)
    - Health remaining
    - Last damage dealt
    - Highlight on priority target
]]

require "ISUI/ISPanel"

GamepadBallistics = GamepadBallistics or {}
GamepadBallistics.Render = GamepadBallistics.Render or {}

-- Renderer panel instance
local renderer = nil

-- Cone color (single cone)
local CONE_COLOR = { r = 0.3, g = 0.8, b = 1.0 }  -- Light blue

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================

-- Rotate a 2D vector by angle (radians)
local function rotateVector(x, y, angle)
    local cos = math.cos(angle)
    local sin = math.sin(angle)
    return x * cos - y * sin, x * sin + y * cos
end

-- ============================================================================
-- RENDERER PANEL
-- ============================================================================

GamepadBallisticsRenderer = ISPanel:derive("GamepadBallisticsRenderer")

function GamepadBallisticsRenderer:initialise()
    ISPanel.initialise(self)
end

function GamepadBallisticsRenderer:prerender()
    -- No background
end

function GamepadBallisticsRenderer:render()
    -- Check if visual debug is enabled
    if not GamepadBallistics.getOption then return end
    if not GamepadBallistics.getOption("VisualDebug") then return end

    local player = getPlayer()
    if not player then return end

    -- Check if player is aiming
    local isAiming = false
    pcall(function()
        isAiming = player:isAiming()
    end)
    if not isAiming then return end

    -- Get weapon for range
    local weapon = player:getPrimaryHandItem()
    if not weapon then return end

    local maxRange = 10  -- Default
    pcall(function()
        if GamepadBallistics.GetMaxRange then
            maxRange = GamepadBallistics.GetMaxRange(weapon)
        else
            maxRange = weapon:getMaxRange()
        end
    end)

    -- Render targeting cones
    self:renderCones(player, maxRange)

    -- Render line to current snap target (zombie only)
    local currentTarget = GamepadBallistics.CurrentTarget
    if currentTarget then
        self:renderSnapLine(player, currentTarget)
    end

    -- Render floating text for all zombie targets
    local targets = GamepadBallistics.CurrentTargets or {}
    local showSpread = GamepadBallistics.getOption("ShowSpreadTargets")
    for _, targetInfo in ipairs(targets) do
        if targetInfo.zombie then
            -- Skip spread/pierce targets if option is disabled
            local targetType = targetInfo.type
            if targetType == "spread" or targetType == "pierce" then
                if not showSpread then
                    -- Skip secondary targets
                else
                    self:renderTargetInfo(player, targetInfo.zombie, targetInfo.hitChance or 0, targetType)
                end
            else
                -- Always render primary targets
                self:renderTargetInfo(player, targetInfo.zombie, targetInfo.hitChance or 0, targetType)
            end
        end
    end

    -- Render objects in line of fire (shoot-through warning)
    local objectsInLine = GamepadBallistics.ObjectsInLine or {}
    for _, objInfo in ipairs(objectsInLine) do
        self:renderObjectInfo(objInfo, true)
    end

    -- Render current object target (when no zombie target)
    local objectTarget = GamepadBallistics.CurrentObjectTarget
    if objectTarget and not GamepadBallistics.CurrentTarget then
        self:renderObjectInfo(objectTarget, false)
    end
end

-- ============================================================================
-- CONE RENDERING
-- ============================================================================

function GamepadBallisticsRenderer:renderCones(player, maxRange)
    local playerX = player:getX()
    local playerY = player:getY()
    local playerZ = player:getZ()

    -- Get aim direction
    local aimX, aimY = 0, 1
    pcall(function()
        local fwd = player:getForwardDirection()
        aimX = fwd:getX()
        aimY = fwd:getY()
    end)

    -- Get single targeting cone angle from options
    local coneAngle = GamepadBallistics.getOption("TargetingCone") or 30

    -- Cone alpha
    local coneAlpha = 0.6

    -- Origin offset (start lines slightly away from player)
    local originOffset = 0.5

    -- Draw single targeting cone
    self:drawCone(playerX, playerY, playerZ, aimX, aimY, maxRange, originOffset, coneAngle, CONE_COLOR, coneAlpha)
end

function GamepadBallisticsRenderer:drawCone(playerX, playerY, playerZ, aimX, aimY, distance, originOffset, halfAngleDegrees, color, alpha)
    local spreadAngle = math.rad(halfAngleDegrees)

    -- Calculate rotated directions for left and right lines
    local leftAimX, leftAimY = rotateVector(aimX, aimY, -spreadAngle)
    local rightAimX, rightAimY = rotateVector(aimX, aimY, spreadAngle)

    -- Start points: offset along each line's direction
    local leftStartWorldX = playerX + leftAimX * originOffset
    local leftStartWorldY = playerY + leftAimY * originOffset
    local rightStartWorldX = playerX + rightAimX * originOffset
    local rightStartWorldY = playerY + rightAimY * originOffset

    -- End points: full distance along each line's direction
    local leftEndWorldX = playerX + leftAimX * distance
    local leftEndWorldY = playerY + leftAimY * distance
    local rightEndWorldX = playerX + rightAimX * distance
    local rightEndWorldY = playerY + rightAimY * distance

    -- Convert to screen coordinates (at ground level)
    local z = playerZ
    local leftStartX = isoToScreenX(0, leftStartWorldX, leftStartWorldY, z)
    local leftStartY = isoToScreenY(0, leftStartWorldX, leftStartWorldY, z)
    local rightStartX = isoToScreenX(0, rightStartWorldX, rightStartWorldY, z)
    local rightStartY = isoToScreenY(0, rightStartWorldX, rightStartWorldY, z)
    local leftEndX = isoToScreenX(0, leftEndWorldX, leftEndWorldY, z)
    local leftEndY = isoToScreenY(0, leftEndWorldX, leftEndWorldY, z)
    local rightEndX = isoToScreenX(0, rightEndWorldX, rightEndWorldY, z)
    local rightEndY = isoToScreenY(0, rightEndWorldX, rightEndWorldY, z)

    -- Draw lines
    self:drawLine2(leftStartX, leftStartY, leftEndX, leftEndY, alpha, color.r, color.g, color.b)
    self:drawLine2(rightStartX, rightStartY, rightEndX, rightEndY, alpha, color.r, color.g, color.b)
end

-- ============================================================================
-- SNAP LINE RENDERING (line from player to current target)
-- ============================================================================

-- Snap line color (bright green for locked target)
local SNAP_LINE_COLOR = { r = 0.2, g = 1.0, b = 0.3 }

function GamepadBallisticsRenderer:renderSnapLine(player, target)
    if not target then return end

    -- Get positions
    local playerX, playerY, playerZ = 0, 0, 0
    local targetX, targetY, targetZ = 0, 0, 0

    pcall(function()
        playerX = player:getX()
        playerY = player:getY()
        playerZ = player:getZ()
    end)

    pcall(function()
        targetX = target:getX()
        targetY = target:getY()
        targetZ = target:getZ()
    end)

    -- Convert to screen coordinates
    local startScreenX = isoToScreenX(0, playerX, playerY, playerZ + 0.5)
    local startScreenY = isoToScreenY(0, playerX, playerY, playerZ + 0.5)
    local endScreenX = isoToScreenX(0, targetX, targetY, targetZ + 0.5)
    local endScreenY = isoToScreenY(0, targetX, targetY, targetZ + 0.5)

    -- Draw the snap line
    self:drawLine2(startScreenX, startScreenY, endScreenX, endScreenY, 0.7, SNAP_LINE_COLOR.r, SNAP_LINE_COLOR.g, SNAP_LINE_COLOR.b)
end

-- ============================================================================
-- TARGET INFO RENDERING
-- ============================================================================

function GamepadBallisticsRenderer:renderTargetInfo(player, target, hitChance, targetType)
    -- Check if target is valid (with pcall protection)
    if not target then return end
    local health = 0
    local isValid = false
    pcall(function()
        health = target:getHealth()
        isValid = health and health > 0
    end)
    if not isValid then return end

    -- Get target position (with pcall protection)
    local targetX, targetY, targetZ = 0, 0, 0
    pcall(function()
        targetX = target:getX()
        targetY = target:getY()
        targetZ = target:getZ()
    end)

    -- Convert to screen coordinates (offset upward for text above head)
    local screenX = isoToScreenX(0, targetX, targetY, targetZ + 1.5)
    local screenY = isoToScreenY(0, targetX, targetY, targetZ + 1.5)

    -- Get health percentage
    local healthPercent = math.floor(health * 100)

    -- Get last damage dealt (or 0)
    local lastDamage = GamepadBallistics.LastDamageDealt[target] or 0

    -- Get accuracy modifier (only show for primary)
    local accMod = 0
    if GamepadBallistics.Accuracy and GamepadBallistics.Accuracy.GetModifier then
        accMod = GamepadBallistics.Accuracy.GetModifier()
    end
    local accPercent = math.floor(accMod * 100)

    -- Calculate color based on hit chance
    local r, g, b = self:getHitChanceColor(hitChance)

    -- For secondary targets, show compact info
    if targetType and targetType ~= "primary" then
        local font = UIFont.Small
        local textManager = getTextManager()
        local lineHeight = textManager:MeasureStringY(font, "A") + 2

        -- Type indicator and hit chance only
        local typeLabel = targetType == "spread" and "SPREAD" or "PIERCE"
        local line1 = string.format("%s %d%%", typeLabel, math.floor(hitChance))
        local line2 = string.format("HP: %d%%", healthPercent)

        local line1Width = textManager:MeasureStringX(font, line1)
        local line2Width = textManager:MeasureStringX(font, line2)
        local maxWidth = math.max(line1Width, line2Width)

        local bgPadding = 3
        local bgX = screenX - maxWidth / 2 - bgPadding
        local bgY = screenY - bgPadding
        local bgW = maxWidth + bgPadding * 2
        local bgH = lineHeight * 2 + bgPadding * 2

        -- Different background color for secondary targets
        local bgR, bgG, bgB = 0.1, 0.1, 0.1
        if targetType == "spread" then
            bgR, bgG, bgB = 0.2, 0.15, 0.0
        elseif targetType == "pierce" then
            bgR, bgG, bgB = 0.0, 0.1, 0.2
        end
        self:drawRect(bgX, bgY, bgW, bgH, 0.5, bgR, bgG, bgB)

        local x1 = screenX - line1Width / 2
        local x2 = screenX - line2Width / 2

        -- Type color
        local typeR, typeG, typeB = 1.0, 0.7, 0.2
        if targetType == "pierce" then
            typeR, typeG, typeB = 0.3, 0.7, 1.0
        end

        self:drawText(line1, x1, screenY, typeR, typeG, typeB, 0.9, font)
        self:drawText(line2, x2, screenY + lineHeight, 0.8, 0.8, 0.8, 0.8, font)
        return
    end

    -- Full info for primary target
    local line1 = string.format("Hit: %d%%", math.floor(hitChance))
    local line2 = string.format("Aim: %d%%", accPercent)
    local line3 = string.format("HP: %d%%", healthPercent)
    local line4 = string.format("Dmg: %.1f", lastDamage)

    -- Get text measurements
    local font = UIFont.Small
    local textManager = getTextManager()
    local line1Width = textManager:MeasureStringX(font, line1)
    local line2Width = textManager:MeasureStringX(font, line2)
    local line3Width = textManager:MeasureStringX(font, line3)
    local line4Width = textManager:MeasureStringX(font, line4)
    local lineHeight = textManager:MeasureStringY(font, "A") + 2

    -- Center text horizontally
    local x1 = screenX - line1Width / 2
    local x2 = screenX - line2Width / 2
    local x3 = screenX - line3Width / 2
    local x4 = screenX - line4Width / 2

    -- Draw background
    local bgPadding = 4
    local maxWidth = math.max(line1Width, line2Width, line3Width, line4Width)
    local bgX = screenX - maxWidth / 2 - bgPadding
    local bgY = screenY - bgPadding
    local bgW = maxWidth + bgPadding * 2
    local bgH = lineHeight * 4 + bgPadding * 2

    self:drawRect(bgX, bgY, bgW, bgH, 0.6, 0, 0, 0)

    -- Draw text
    local yOffset = 0
    self:drawText(line1, x1, screenY + yOffset, r, g, b, 1.0, font)
    yOffset = yOffset + lineHeight

    local accR, accG, accB = self:getHitChanceColor(accPercent)
    self:drawText(line2, x2, screenY + yOffset, accR, accG, accB, 0.9, font)
    yOffset = yOffset + lineHeight

    self:drawText(line3, x3, screenY + yOffset, 1.0, 1.0, 1.0, 0.9, font)
    yOffset = yOffset + lineHeight

    self:drawText(line4, x4, screenY + yOffset, 0.8, 0.8, 0.8, 0.8, font)
end

function GamepadBallisticsRenderer:getHitChanceColor(hitChance)
    local t = hitChance / 100
    if t < 0.5 then
        local factor = t * 2
        return 1.0, factor, 0.2
    else
        local factor = (t - 0.5) * 2
        return 1.0 - factor, 1.0, 0.2
    end
end

-- ============================================================================
-- OBJECT INFO RENDERING (windows, doors, vehicles, thumpables)
-- ============================================================================

-- Object type display names and colors
local OBJECT_TYPE_INFO = {
    window = { name = "WINDOW", r = 0.4, g = 0.7, b = 1.0 },
    door = { name = "DOOR", r = 0.8, g = 0.6, b = 0.3 },
    vehicle = { name = "VEHICLE", r = 0.6, g = 0.6, b = 0.6 },
    thumpable = { name = "STRUCTURE", r = 0.7, g = 0.5, b = 0.3 },
}

function GamepadBallisticsRenderer:renderObjectInfo(objectInfo, isInLine)
    if not objectInfo then return end

    local typeInfo = OBJECT_TYPE_INFO[objectInfo.type] or { name = "OBJECT", r = 0.5, g = 0.5, b = 0.5 }

    -- Get object position from square
    local objX, objY, objZ = 0, 0, 0
    pcall(function()
        if objectInfo.square then
            objX = objectInfo.square:getX() + 0.5
            objY = objectInfo.square:getY() + 0.5
            objZ = objectInfo.square:getZ()
        end
    end)

    -- Convert to screen coordinates
    local screenX = isoToScreenX(0, objX, objY, objZ + 1.2)
    local screenY = isoToScreenY(0, objX, objY, objZ + 1.2)

    -- Build info lines
    local line1 = typeInfo.name
    local line2 = ""

    if objectInfo.health and objectInfo.maxHealth then
        if objectInfo.maxHealth == 1 then
            -- Binary state (window)
            line2 = "Intact"
        else
            local healthPercent = math.floor((objectInfo.health / objectInfo.maxHealth) * 100)
            line2 = string.format("HP: %d%%", healthPercent)
        end
    end

    if isInLine then
        line1 = "[!] " .. line1
    end

    -- Get text measurements
    local font = UIFont.Small
    local textManager = getTextManager()
    local line1Width = textManager:MeasureStringX(font, line1)
    local line2Width = textManager:MeasureStringX(font, line2)
    local lineHeight = textManager:MeasureStringY(font, "A") + 2

    -- Center text horizontally
    local x1 = screenX - line1Width / 2
    local x2 = screenX - line2Width / 2

    -- Draw background
    local bgPadding = 3
    local maxWidth = math.max(line1Width, line2Width)
    local bgX = screenX - maxWidth / 2 - bgPadding
    local bgY = screenY - bgPadding
    local bgW = maxWidth + bgPadding * 2
    local numLines = line2 ~= "" and 2 or 1
    local bgH = lineHeight * numLines + bgPadding * 2

    -- Different background for in-line objects (will be shot through)
    local bgAlpha = 0.5
    local bgR, bgG, bgB = 0.1, 0.1, 0.1
    if isInLine then
        bgR, bgG, bgB = 0.3, 0.15, 0.0  -- Orange tint for shoot-through warning
        bgAlpha = 0.7
    end

    self:drawRect(bgX, bgY, bgW, bgH, bgAlpha, bgR, bgG, bgB)

    -- Draw text
    local yOffset = 0
    self:drawText(line1, x1, screenY + yOffset, typeInfo.r, typeInfo.g, typeInfo.b, 1.0, font)
    yOffset = yOffset + lineHeight

    if line2 ~= "" then
        -- Health color based on percentage
        local healthR, healthG, healthB = 0.8, 0.8, 0.8
        if objectInfo.health and objectInfo.maxHealth and objectInfo.maxHealth > 1 then
            local healthPercent = objectInfo.health / objectInfo.maxHealth
            if healthPercent < 0.3 then
                healthR, healthG, healthB = 1.0, 0.3, 0.3
            elseif healthPercent < 0.6 then
                healthR, healthG, healthB = 1.0, 0.7, 0.3
            end
        end
        self:drawText(line2, x2, screenY + yOffset, healthR, healthG, healthB, 0.9, font)
    end
end

function GamepadBallisticsRenderer:new()
    local o = ISPanel:new(0, 0, 1, 1)
    setmetatable(o, self)
    self.__index = self
    o.background = false
    o.moveWithMouse = false
    return o
end

-- ============================================================================
-- TARGET HIGHLIGHTING (Multi-target support)
-- ============================================================================

-- Track all highlighted targets
local highlightedTargets = {}

-- Colors for different target types
local TARGET_COLORS = {
    primary = nil,  -- Uses hit chance color
    spread = { r = 1.0, g = 0.7, b = 0.2 },   -- Orange for shotgun spread
    pierce = { r = 0.3, g = 0.7, b = 1.0 },   -- Blue for piercing
}

function GamepadBallistics.Render.ClearAllHighlights()
    for _, target in ipairs(highlightedTargets) do
        pcall(function()
            -- Check if zombie is still valid before clearing highlight
            if target and not target:isDead() then
                target:setOutlineHighlight(false)
            end
        end)
    end
    highlightedTargets = {}
end

function GamepadBallistics.Render.UpdateHighlight()
    -- Highlights always work (not tied to VisualDebug)
    local player = getPlayer()
    if not player then return end

    local isAiming = false
    pcall(function()
        isAiming = player:isAiming()
    end)

    if not isAiming then
        if #highlightedTargets > 0 then
            GamepadBallistics.Render.ClearAllHighlights()
        end
        return
    end

    -- Get all current targets
    local targets = GamepadBallistics.CurrentTargets or {}

    -- Clear previous highlights
    for _, target in ipairs(highlightedTargets) do
        pcall(function()
            if target and not target:isDead() then
                target:setOutlineHighlight(false)
            end
        end)
    end
    highlightedTargets = {}

    -- Check if spread targets should be shown
    local showSpread = GamepadBallistics.getOption("ShowSpreadTargets")

    for _, targetInfo in ipairs(targets) do
        local zombie = targetInfo.zombie
        local targetType = targetInfo.type
        local hitChance = targetInfo.hitChance or 0

        -- Skip spread/pierce targets if option is disabled
        if (targetType == "spread" or targetType == "pierce") and not showSpread then
            -- Skip secondary targets
        else
            -- Validate zombie is still valid and alive
            local isValid = false
            pcall(function()
                isValid = zombie and not zombie:isDead() and zombie:getHealth() > 0
            end)

            if isValid then
                local r, g, b, a

                if targetType == "primary" then
                    -- Primary target uses hit chance color
                    r, g, b = GamepadBallistics.Render.GetHitChanceColor(hitChance)
                    a = 0.9
                elseif targetType == "spread" then
                    -- Shotgun spread targets - orange with hit chance influence
                    local color = TARGET_COLORS.spread
                    local t = hitChance / 100
                    r = color.r
                    g = color.g * (0.5 + t * 0.5)
                    b = color.b
                    a = 0.6
                elseif targetType == "pierce" then
                    -- Piercing targets - blue with hit chance influence
                    local color = TARGET_COLORS.pierce
                    local t = hitChance / 100
                    r = color.r
                    g = color.g * (0.5 + t * 0.5)
                    b = color.b
                    a = 0.6
                else
                    r, g, b = 0.5, 0.5, 0.5
                    a = 0.5
                end

                pcall(function()
                    zombie:setOutlineHighlight(true)
                    zombie:setOutlineHighlightCol(r, g, b, a)
                end)

                table.insert(highlightedTargets, zombie)
            end
        end
    end
end

function GamepadBallistics.Render.GetHitChanceColor(hitChance)
    local t = hitChance / 100
    if t < 0.5 then
        local factor = t * 2
        return 1.0, factor, 0.2
    else
        local factor = (t - 0.5) * 2
        return 1.0 - factor, 1.0, 0.2
    end
end

-- ============================================================================
-- INITIALIZATION
-- ============================================================================

local function OnCreatePlayer(playerNum)
    if playerNum == 0 and not renderer then
        renderer = GamepadBallisticsRenderer:new()
        renderer:initialise()
        renderer:addToUIManager()
        renderer:setVisible(true)
    end
end

local function OnGameEnd()
    if renderer then
        renderer:removeFromUIManager()
        renderer = nil
    end
    GamepadBallistics.Render.ClearAllHighlights()
end

Events.OnCreatePlayer.Add(OnCreatePlayer)
Events.OnMainMenuEnter.Add(OnGameEnd)

-- ============================================================================
-- DEBUG SKILL ADJUSTER
-- ============================================================================

local skillPanel = nil

function GamepadBallistics.Render.onMinusSkill()
    local player = getPlayer()
    if player then
        local current = player:getPerkLevel(Perks.Aiming)
        if current > 0 then
            player:setPerkLevelDebug(Perks.Aiming, current - 1)
        end
    end
end

function GamepadBallistics.Render.onPlusSkill()
    local player = getPlayer()
    if player then
        local current = player:getPerkLevel(Perks.Aiming)
        print("[GB Debug] Current Aiming: " .. tostring(current) .. ", Perks.Aiming: " .. tostring(Perks.Aiming))
        if current < 10 then
            player:setPerkLevelDebug(Perks.Aiming, current + 1)
            print("[GB Debug] Set to: " .. tostring(current + 1))
        end
    end
end

local function createSkillPanel()
    if skillPanel then return end

    local sw = getCore():getScreenWidth()
    local panel = ISPanel:new(sw - 220, 10, 210, 280)
    panel:initialise()
    panel:addToUIManager()
    panel.background = true
    panel.backgroundColor = {r=0, g=0, b=0, a=0.7}
    panel.borderColor = {r=0.5, g=0.5, b=0.5, a=1}
    panel.moveWithMouse = true

    local y = 8
    local lineH = 16

    -- Skill label
    panel.skillLabel = ISLabel:new(10, y, lineH, "Aiming: 0", 1, 1, 1, 1, UIFont.Small, true)
    panel.skillLabel:initialise()
    panel:addChild(panel.skillLabel)

    -- Minus button
    panel.minusBtn = ISButton:new(120, y - 2, 35, 18, "-", panel, GamepadBallistics.Render.onMinusSkill)
    panel.minusBtn:initialise()
    panel:addChild(panel.minusBtn)

    -- Plus button
    panel.plusBtn = ISButton:new(165, y - 2, 35, 18, "+", panel, GamepadBallistics.Render.onPlusSkill)
    panel.plusBtn:initialise()
    panel:addChild(panel.plusBtn)

    y = y + lineH + 6

    -- Accuracy modifier label
    panel.accModLabel = ISLabel:new(10, y, lineH, "Acc Mod: 0%", 1, 1, 1, 1, UIFont.Small, true)
    panel.accModLabel:initialise()
    panel:addChild(panel.accModLabel)
    y = y + lineH

    -- Hit chance label
    panel.hitChanceLabel = ISLabel:new(10, y, lineH, "Hit Chance: 0%", 1, 1, 1, 1, UIFont.Small, true)
    panel.hitChanceLabel:initialise()
    panel:addChild(panel.hitChanceLabel)
    y = y + lineH

    -- Movement label
    panel.moveLabel = ISLabel:new(10, y, lineH, "Moving: No", 1, 1, 1, 1, UIFont.Small, true)
    panel.moveLabel:initialise()
    panel:addChild(panel.moveLabel)
    y = y + lineH

    -- Turning label
    panel.turnLabel = ISLabel:new(10, y, lineH, "Turning: No", 1, 1, 1, 1, UIFont.Small, true)
    panel.turnLabel:initialise()
    panel:addChild(panel.turnLabel)
    y = y + lineH

    -- Distance label
    panel.distLabel = ISLabel:new(10, y, lineH, "Distance: -", 1, 1, 1, 1, UIFont.Small, true)
    panel.distLabel:initialise()
    panel:addChild(panel.distLabel)
    y = y + lineH

    -- Light level label
    panel.lightLabel = ISLabel:new(10, y, lineH, "Light: -", 1, 1, 1, 1, UIFont.Small, true)
    panel.lightLabel:initialise()
    panel:addChild(panel.lightLabel)
    y = y + lineH + 6

    -- ========== WEAPON STATS SECTION ==========
    panel.weaponHeader = ISLabel:new(10, y, lineH, "-- WEAPON --", 0.7, 0.7, 1, 1, UIFont.Small, true)
    panel.weaponHeader:initialise()
    panel:addChild(panel.weaponHeader)
    y = y + lineH

    -- Weapon name
    panel.weaponName = ISLabel:new(10, y, lineH, "Name: -", 1, 1, 0.7, 1, UIFont.Small, true)
    panel.weaponName:initialise()
    panel:addChild(panel.weaponName)
    y = y + lineH

    -- Weapon type (shotgun/piercing/single)
    panel.weaponType = ISLabel:new(10, y, lineH, "Type: -", 1, 1, 1, 1, UIFont.Small, true)
    panel.weaponType:initialise()
    panel:addChild(panel.weaponType)
    y = y + lineH

    -- MaxHitCount
    panel.maxHitLabel = ISLabel:new(10, y, lineH, "MaxHitCount: -", 1, 0.8, 0.8, 1, UIFont.Small, true)
    panel.maxHitLabel:initialise()
    panel:addChild(panel.maxHitLabel)
    y = y + lineH

    -- ProjectileCount (for shotguns)
    panel.projCountLabel = ISLabel:new(10, y, lineH, "Projectiles: -", 1, 0.8, 0.8, 1, UIFont.Small, true)
    panel.projCountLabel:initialise()
    panel:addChild(panel.projCountLabel)
    y = y + lineH

    -- MaxRange
    panel.rangeLabel = ISLabel:new(10, y, lineH, "MaxRange: -", 0.8, 0.8, 0.8, 1, UIFont.Small, true)
    panel.rangeLabel:initialise()
    panel:addChild(panel.rangeLabel)
    y = y + lineH

    -- HitChance (base)
    panel.baseHitLabel = ISLabel:new(10, y, lineH, "BaseHitChance: -", 0.8, 0.8, 0.8, 1, UIFont.Small, true)
    panel.baseHitLabel:initialise()
    panel:addChild(panel.baseHitLabel)
    y = y + lineH

    -- Damage range
    panel.damageLabel = ISLabel:new(10, y, lineH, "Damage: -", 0.8, 0.8, 0.8, 1, UIFont.Small, true)
    panel.damageLabel:initialise()
    panel:addChild(panel.damageLabel)

    -- Update function
    panel.prerender = function(self)
        ISPanel.prerender(self)
        local player = getPlayer()
        if not player then return end

        -- Skill level
        local level = 0
        pcall(function()
            level = player:getPerkLevel(Perks.Aiming)
        end)
        self.skillLabel:setName("Aiming: " .. tostring(level))

        -- Accuracy state
        local accState = GamepadBallistics.Accuracy.GetState()
        local accMod = math.floor(accState.modifier * 100)
        self.accModLabel:setName("Acc Mod: " .. accMod .. "%")

        -- Hit chance
        local hitChance = math.floor(GamepadBallistics.CurrentHitChance or 0)
        self.hitChanceLabel:setName("Hit Chance: " .. hitChance .. "%")

        -- Movement
        local moveColor = accState.isMoving and {r=1, g=0.3, b=0.3} or {r=0.3, g=1, b=0.3}
        self.moveLabel:setName("Moving: " .. (accState.isMoving and "YES" or "No"))
        self.moveLabel:setColor(moveColor.r, moveColor.g, moveColor.b)

        -- Turning
        local turnColor = accState.isTurning and {r=1, g=0.6, b=0.3} or {r=0.3, g=1, b=0.3}
        self.turnLabel:setName("Turning: " .. (accState.isTurning and "YES" or "No"))
        self.turnLabel:setColor(turnColor.r, turnColor.g, turnColor.b)

        -- Distance
        local dist = GamepadBallistics.CurrentDistance or 0
        if dist > 0 then
            self.distLabel:setName(string.format("Distance: %.1f", dist))
        else
            self.distLabel:setName("Distance: -")
        end

        -- Light level
        local lightLevel = GamepadBallistics.CurrentLightLevel
        if lightLevel then
            local lightMult = 1.0
            if lightLevel < 0.3 then
                lightMult = GamepadBallistics.GetLightPenaltyMultiplier(GamepadBallistics.CurrentTarget)
            end
            -- Color: green if bright, yellow if dim, red if dark
            local lightColor
            if lightLevel >= 0.3 then
                lightColor = {r=0.3, g=1, b=0.3}  -- Green - no penalty
            elseif lightLevel >= 0.15 then
                lightColor = {r=1, g=1, b=0.3}    -- Yellow - some penalty
            else
                lightColor = {r=1, g=0.3, b=0.3}  -- Red - heavy penalty
            end
            if lightMult < 1.0 then
                self.lightLabel:setName(string.format("Light: %.0f%% (x%.2f)", lightLevel * 100, lightMult))
            else
                self.lightLabel:setName(string.format("Light: %.0f%%", lightLevel * 100))
            end
            self.lightLabel:setColor(lightColor.r, lightColor.g, lightColor.b)
        else
            self.lightLabel:setName("Light: -")
            self.lightLabel:setColor(1, 1, 1)
        end

        -- ========== WEAPON STATS ==========
        local weapon = player:getPrimaryHandItem()
        if weapon and weapon:isRanged() then
            -- Weapon name (truncate if too long)
            local name = weapon:getDisplayName() or weapon:getName() or "Unknown"
            if string.len(name) > 22 then
                name = string.sub(name, 1, 20) .. ".."
            end
            self.weaponName:setName("Name: " .. name)

            -- Weapon type from our detection
            local weaponType = GamepadBallistics.WeaponType or "single"
            local typeColor = {r=1, g=1, b=1}
            if weaponType == "shotgun" then
                typeColor = {r=1, g=0.7, b=0.3}
            elseif weaponType == "piercing" then
                typeColor = {r=0.3, g=0.7, b=1}
            end
            self.weaponType:setName("Type: " .. weaponType)
            self.weaponType:setColor(typeColor.r, typeColor.g, typeColor.b)

            -- MaxHitCount from script (uses cached value from Core)
            local maxHitCount = GamepadBallistics.GetScriptMaxHitCount and
                               GamepadBallistics.GetScriptMaxHitCount(weapon) or 1
            self.maxHitLabel:setName("MaxHitCount: " .. tostring(maxHitCount))
            -- Highlight if > 1
            if maxHitCount > 1 then
                self.maxHitLabel:setColor(1, 1, 0.3)
            else
                self.maxHitLabel:setColor(0.8, 0.8, 0.8)
            end

            -- ProjectileCount
            local projCount = 1
            pcall(function()
                projCount = weapon:getProjectileCount() or 1
            end)
            self.projCountLabel:setName("Projectiles: " .. tostring(projCount))
            if projCount > 1 then
                self.projCountLabel:setColor(1, 0.7, 0.3)
            else
                self.projCountLabel:setColor(0.6, 0.6, 0.6)
            end

            -- MaxRange (base + sandbox modified if different)
            local maxRange = 0
            local maxRangeMod = 0
            pcall(function()
                maxRange = weapon:getMaxRange() or 0
                if GamepadBallistics.GetMaxRange then
                    maxRangeMod = GamepadBallistics.GetMaxRange(weapon)
                else
                    maxRangeMod = maxRange
                end
            end)
            if math.abs(maxRangeMod - maxRange) > 0.01 then
                self.rangeLabel:setName(string.format("MaxRange: %.1f (%.1f)", maxRange, maxRangeMod))
            else
                self.rangeLabel:setName(string.format("MaxRange: %.1f", maxRange))
            end

            -- BaseHitChance (base + sandbox modified if different)
            local baseHit = 0
            local baseHitMod = 0
            pcall(function()
                baseHit = weapon:getHitChance() or 0
                if GamepadBallistics.GetBaseHitChance then
                    baseHitMod = GamepadBallistics.GetBaseHitChance(weapon)
                else
                    baseHitMod = baseHit
                end
            end)
            if math.abs(baseHitMod - baseHit) > 0.01 then
                self.baseHitLabel:setName(string.format("BaseHitChance: %d (%.0f)", math.floor(baseHit), baseHitMod))
            else
                self.baseHitLabel:setName("BaseHitChance: " .. tostring(math.floor(baseHit)))
            end

            -- Damage (base + sandbox modified if different)
            local minDmg, maxDmg = 0, 0
            pcall(function()
                minDmg = weapon:getMinDamage() or 0
                maxDmg = weapon:getMaxDamage() or 0
            end)
            -- Check if damage multiplier is active
            local dmgMult = 1.0
            local dmgAdd = 0.0
            if SandboxVars and SandboxVars.GamepadBallistics then
                dmgMult = SandboxVars.GamepadBallistics.DamageMult or 1.0
                dmgAdd = SandboxVars.GamepadBallistics.DamageAdd or 0.0
            end
            if math.abs(dmgMult - 1.0) > 0.01 or math.abs(dmgAdd) > 0.01 then
                local minMod = (minDmg * dmgMult) + dmgAdd
                local maxMod = (maxDmg * dmgMult) + dmgAdd
                self.damageLabel:setName(string.format("Damage: %.1f-%.1f (%.1f-%.1f)", minDmg, maxDmg, minMod, maxMod))
            else
                self.damageLabel:setName(string.format("Damage: %.1f - %.1f", minDmg, maxDmg))
            end
        else
            -- No weapon or not ranged
            self.weaponName:setName("Name: -")
            self.weaponType:setName("Type: -")
            self.weaponType:setColor(0.5, 0.5, 0.5)
            self.maxHitLabel:setName("MaxHitCount: -")
            self.maxHitLabel:setColor(0.5, 0.5, 0.5)
            self.projCountLabel:setName("Projectiles: -")
            self.projCountLabel:setColor(0.5, 0.5, 0.5)
            self.rangeLabel:setName("MaxRange: -")
            self.baseHitLabel:setName("BaseHitChance: -")
            self.damageLabel:setName("Damage: -")
        end
    end

    skillPanel = panel
end

local function destroySkillPanel()
    if skillPanel then
        skillPanel:removeFromUIManager()
        skillPanel = nil
    end
end

-- Show panel when VisualDebug is enabled
local function updateSkillPanel()
    local showPanel = GamepadBallistics.getOption and GamepadBallistics.getOption("VisualDebug")

    if showPanel and not skillPanel then
        createSkillPanel()
    elseif not showPanel and skillPanel then
        destroySkillPanel()
    end
end

-- Consolidated OnTick handler for all render updates
local function OnRenderTick()
    GamepadBallistics.Render.UpdateHighlight()
    updateSkillPanel()
end

Events.OnTick.Add(OnRenderTick)

return GamepadBallistics.Render
