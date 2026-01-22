# Gamepad Ballistics - System Design

This document describes how the mod calculates hits, damage, and special mechanics using vanilla weapon stats.

## Overview

The mod bypasses PZ's Build 42 "chance-to-damage" system with a gamepad-friendly hit calculation that:
- Uses soft auto-aim with 3-tier cone targeting
- Calculates hit chance based on accuracy modifier (movement/turning/recoil)
- Reads weapon stats dynamically for compatibility with weapon mods
- Checks line-of-sight using built-in `square:isCanSee(playerNum)` API
- Applies light level penalties (targets in dark areas are harder to hit)

---

## Configuration Options

### Sandbox Options

Server/world-configurable multipliers:
- **Range Multiplier**: Scales weapon effective range
- **Damage Multiplier**: Scales all damage dealt
- **Hit Chance Multiplier**: Scales final hit chance
- **Crit Chance Multiplier**: Scales critical hit chance

### Mod Options

Client-side settings accessible via mod options menu:
- **Targeting Cone**: Adjust cone width for auto-aim
- **Distance vs Angle Weight**: Balance between preferring closer vs better-aimed targets
- **Aim Snap**: Soft aim assist (see Aim Snap section below)
- **Show Spread Targets**: Visual debug showing multi-target selection
- **Debug Modes**: Various debug overlays for testing

---

## Weapon Stats Used

| Stat | Method | Usage |
|------|--------|-------|
| MinDamage | `getMinDamage()` | Base damage floor |
| MaxDamage | `getMaxDamage()` | Base damage ceiling |
| MaxRange | `getMaxRange()` | Target selection range, crit falloff |
| MinRange | `getMinRange()` | Below this = shove instead of shoot |
| HitChance | `getHitChance()` | Base accuracy (0-100) |
| AimingPerkHitChanceModifier | `getAimingPerkHitChanceModifier()` | Hit chance bonus per aiming level |
| CriticalChance | `getCriticalChance()` | Base crit chance (0-100) |
| AimingPerkCritModifier | `getAimingPerkCritModifier()` | Crit chance bonus per aiming level |
| CritDmgMultiplier | `getCritDmgMultiplier()` | Damage multiplier on crit (2x-12x) |
| RecoilDelay | `getRecoilDelay()` | Accuracy penalty on fire, reduced by skill |
| MaxHitCount | `getMaxHitCount()` | Max targets per shot (shotguns = 9) |
| ProjectileCount | `getProjectileCount()` | Pellets fired (shotguns = 9) |
| PiercingBullets | `getPiercingBullets()` | Can penetrate through targets (rifles) |
| KnockdownMod | `getKnockdownMod()` | Stagger/knockdown strength |
| PushBackMod | `getPushBackMod()` | Push back on hit |

---

## Hit Chance Calculation

### Formula

```
BaseHitChance = weapon.HitChance + (weapon.AimingPerkHitChanceModifier * aimingLevel)
DistancePenalty = distance / weapon.MaxRange * DISTANCE_PENALTY_MAX
EffectiveHitChance = BaseHitChance - DistancePenalty

-- Apply modifiers
ConditionMod = getConditionModifier(weapon)  -- Degraded weapons less accurate
StatusMod = getStatusModifier(player)        -- Injuries, fatigue, panic
LightMod = getLightPenalty(targetSquare)     -- 0.5 to 1.0 based on light level

FinalHitChance = EffectiveHitChance * ConditionMod * StatusMod * LightMod
-- Also affected by: movement/turning penalties and steady aim bonus from Accuracy module
```

### Light Level Penalty

Targets in dark areas are harder to hit:
- Light level >= 30%: No penalty (LightMod = 1.0)
- Light level < 30%: Penalty scales linearly down to 50% at 0% light (LightMod = 0.5)

```
if lightLevel >= 0.3:
    LightMod = 1.0
else:
    LightMod = 0.5 + (lightLevel / 0.3) * 0.5  -- Scales from 0.5 to 1.0
```

### Accuracy Modifier Factors

| Factor | Effect |
|--------|--------|
| Movement | Gradual penalty while moving (0.8/sec), floor based on skill |
| Turning | Speed-based penalty (turnSpeed * 0.5 * deltaTime) |
| Recoil | Instant penalty on fire: `(RecoilDelay - aimingLevel*2) / 30 * 0.4` |
| Recovery | Gradual recovery when still: 1.0 / (6.0 - aimingLevel*0.5) per sec |

### Skill Level Effects

| Level | Min Chance | Time to Full Accuracy | Panic Affects Guns |
|-------|------------|----------------------|-------------------|
| 0 | 5% | 6.0 seconds | Yes |
| 5 | 20% | 3.5 seconds | Yes |
| 6+ | 23%+ | 3.0 seconds | **No** |
| 10 | 35% | 1.0 second | No |

---

## Critical Hit System

### Formula

```
BaseCritChance = weapon.CriticalChance + (weapon.AimingPerkCritModifier * aimingLevel)
DistanceFactor = 1.0 - (distance / weapon.MaxRange)  -- 0% crit beyond max range
AccuracyBonus = accuracyModifier * 10  -- Up to +10% at full accuracy
FinalCritChance = (BaseCritChance + AccuracyBonus) * DistanceFactor
```

### Crit Damage

```
CritDamage = BaseDamage * weapon.CritDmgMultiplier
```

Typical multipliers:
- Pistols/Revolvers: 4x
- Rifles: 4x
- Shotguns: 8x-12x

---

## Damage Calculation

### Formula

```
BaseDamage = Random(weapon.MinDamage, weapon.MaxDamage)
DistancePenalty = 1.0 - (distance / weapon.MaxRange) * 0.3  -- Up to 30% reduction at max range
SkillBonus = 1.0 + (aimingLevel * 0.03)  -- +3% per level = +30% at level 10

FinalDamage = BaseDamage * DistancePenalty * SkillBonus
If Critical: FinalDamage = FinalDamage * weapon.CritDmgMultiplier
```

---

## Multi-Target System (Shotguns)

Shotguns fire multiple pellets (`ProjectileCount`) and can hit multiple targets (`MaxHitCount`).

### Logic

```
1. Find all valid targets in cone (up to MaxHitCount)
2. Sort by distance (nearest first)
3. For each target (up to MaxHitCount):
   a. Roll hit chance (same formula, slight spread penalty per target)
   b. If hit, roll damage (divided by ProjectileCount, multiplied by pellets that hit)
   c. Roll crit separately for each target
4. Pellets are "consumed" - remaining pellets can hit further targets
```

### Pellet Distribution

```
PelletsPerTarget = ProjectileCount / TargetsInCone  -- Distributed evenly
DamagePerTarget = BaseDamage * (PelletsHit / ProjectileCount)
```

### Spread Penalty

Each additional target beyond the first gets a cumulative accuracy penalty:
```
TargetHitChance = BaseHitChance - (targetIndex * 5)  -- -5% per additional target
```

---

## Piercing System (Rifles)

Rifles with `PiercingBullets = true` can hit multiple targets in a line.

### Logic

```
1. Find primary target (nearest in narrow cone)
2. If hit and PiercingBullets == true:
   a. Find targets behind primary (within 2 tiles, same direction)
   b. For each target behind (up to MaxHitCount - 1):
      - Reduce damage by 40% per target pierced
      - Reduce hit chance by 20% per target pierced
      - Roll hit and damage
3. Piercing stops if:
   - A target is missed
   - MaxHitCount reached
   - No more targets in line
```

### Piercing Damage Falloff

```
Target 1: 100% damage
Target 2: 60% damage (if pierced)
Target 3: 36% damage (if pierced)
```

---

## Recoil System

### On Fire

```
RecoilPenalty = (weapon.RecoilDelay - aimingLevel * 2) / RECOIL_NORMALIZE * RECOIL_BASE
RecoilPenalty = max(RecoilPenalty, 0.05)  -- Minimum 5% penalty even at max skill
accuracyModifier -= RecoilPenalty
```

Where:
- `RECOIL_NORMALIZE = 30` (shotgun-level recoil)
- `RECOIL_BASE = 0.4` (40% modifier reduction at full recoil)
- Skill reduces effective recoil by 2 per level

### Example Recoil Values

| Weapon | RecoilDelay | Level 0 Penalty | Level 10 Penalty |
|--------|-------------|-----------------|------------------|
| Pistol | 12 | 16% | 5% (min) |
| Revolver | 15 | 20% | 5% (min) |
| Shotgun | 30 | 40% | 13% |
| Hunting Rifle | 17 | 23% | 5% (min) |

---

## Panic Immunity (Level 6+)

At aiming level 6 and above, panic no longer affects hit chance.

```
if aimingLevel >= 6:
    panicPenalty = 0
else:
    panicPenalty = player.getPanicLevel() * 0.02  -- 2% per panic level
```

---

## Target Selection (3-Tier Cone)

Priority system for soft auto-aim:

1. **Narrow Cone** (default 8°): Highest priority, nearest target
2. **Medium Cone** (default 18°): Second priority, nearest target
3. **Wide Cone** (default 28°): Fallback, nearest target

All targets must be:
- Within `weapon.MaxRange`
- On same Z-level as player
- Alive (`health > 0`)
- Visible (passes `square:isCanSee(playerNum)` LOS check)

### Line of Sight

LOS checking uses the built-in `square:isCanSee(playerNum)` API (enabled by default). This prevents targeting zombies through walls and obstacles.

---

## Distance Effects Summary

| Distance | Hit Chance | Crit Chance | Damage |
|----------|------------|-------------|--------|
| 0% of MaxRange | 100% | 100% | 100% |
| 50% of MaxRange | 100% | 50% | 85% |
| 100% of MaxRange | 100% | 0% | 70% |
| Beyond MaxRange | No target | No target | N/A |

---

## Aim Snap

Aim snap provides soft aim assist to help gamepad users track targets.

### Current Implementation

Uses `player:faceLocationF(x, y)` to orient the player toward the selected target. However, this gets overridden by stick/mouse input each frame.

### Behavior

- **Effect is "soft"**: The snap is only visibly apparent during aim release transitions
- **Not a hard lock**: Player retains full control, snap just nudges aim direction
- **Frame-by-frame override**: Continuous input overrides the snap each frame

### Full Control (Not Implemented)

Full aim snap control would require manual input handling. The necessary APIs exist in PZ (`JoypadState`, `isAimKeyDown()`, etc.) but are not currently implemented. This would allow:
- Reading raw stick input and modifying it
- Applying smoothing/acceleration toward target
- Maintaining snap through continuous input

---

## Implementation Checklist

- [x] Base hit chance from weapon stats
- [x] Per-level hit chance modifier (AimingPerkHitChanceModifier)
- [x] Accuracy modifier (movement/turning)
- [x] Recoil penalty on fire
- [x] Critical hit system
- [x] Use weapon's CritDmgMultiplier
- [x] Use weapon's AimingPerkCritModifier
- [x] Crit chance falloff at range (0% at MaxRange)
- [x] Skill-based recoil reduction (-2 per level)
- [x] Panic immunity at level 6+
- [x] Multi-target (shotguns) with pellet distribution
- [x] Piercing (rifles) with damage falloff
- [x] Multi-target highlighting (visual debug)
- [x] Line-of-sight checking (`square:isCanSee(playerNum)`)
- [x] Light level penalty (up to 50% in darkness)
- [x] Sandbox options (range, damage, hit chance, crit chance multipliers)
- [x] Mod options (targeting cone, distance vs angle weight, debug modes)
- [x] Aim snap (soft effect using `faceLocationF`)
- [ ] Full aim snap control *(APIs exist but not implemented)*
- [ ] Skill-based damage bonus *(not needed - higher skill = higher crit = more damage)*
- [ ] Min range shove conversion *(to be verified - may be handled by game)*
