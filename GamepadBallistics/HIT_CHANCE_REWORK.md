# Hit Chance Rework - Implementation Notes

## Overview

Reworked the hit chance system to use a **hybrid additive/multiplicative** approach instead of interpolation-based. The base calculation (Base + Skill - Distance) is additive for predictability, then multiplicative modifiers (Condition, Status, Light) scale the result based on situational factors.

## New Formula

The hit chance system uses a two-stage calculation:

### Stage 1: Additive Base
```
Additive Hit Chance = Base + SkillBonus - DistancePenalty
```

### Stage 2: Multiplicative Modifiers
```
Final Hit Chance = Additive Hit Chance × ConditionMod × StatusMod × LightMod
Capped at 2% - 98%
```

### Additive Components

| Component | Value | Notes |
|-----------|-------|-------|
| Base | weapon.HitChance | e.g., Pistol=50, Shotgun=65 |
| SkillBonus | AimingPerkHitChanceModifier × level | typically +4 per level |
| DistancePenalty | 0% at point blank, -25% at mid, -50% at max range | Linear falloff |

### Multiplicative Modifiers

| Modifier | Range | Notes |
|----------|-------|-------|
| ConditionMod | 0.5 - 1.0 | Based on weapon condition (damaged weapons less accurate) |
| StatusMod | 0.5 - 1.0 | Based on player status (panic, fatigue, injury) |
| LightMod | 0.5 - 1.0 | Based on target's light level (see below) |

### Light Penalty System

Targets in darkness are harder to hit:
- **Light level >= 30%**: No penalty (LightMod = 1.0)
- **Light level < 30%**: Up to 50% reduction (LightMod = 0.5 at 0% light)
- Scales linearly between 0% and 30% light level

### Hard Caps
- **Minimum**: 2% (always some chance to hit)
- **Maximum**: 98% (always some chance to miss)

---

## Legacy Systems (May Be Deprecated)

> **Note:** The following sections describe movement penalties, steady aim, and recovery systems that may have been superseded by the current multiplicative modifier system (Condition, Status, Light). Verify against the current Lua implementation before relying on this information.

---

## Recovery System (Recoil-Based)

Recovery time for movement and turning penalties is based on weapon's RecoilDelay:

```
Recovery Time = RecoilDelay / 20 seconds
```

| Weapon | RecoilDelay | Recovery Time |
|--------|-------------|---------------|
| Pistol | 12 | 0.6 sec |
| Hunting Rifle | 23 | 1.15 sec |
| Shotgun | 30 | 1.5 sec |

*Heavier weapons take longer to stabilize after moving.*

---

## Steady Aim Bonus

- Only starts building **after** movement and turning penalties are fully recovered
- Builds at +6%/second (reaches +30% at 5 seconds)
- Resets to 0 when moving or turning
- Recoil from firing also disrupts steady aim

### Timeline Example (Pistol, Level 0, Point Blank)

```
Time 0.0s: Running, shooting     → 50 - 30 = 20%
Time 0.0s: Stop moving
Time 0.6s: Move penalty gone     → 50 - 0 = 50%
Time 1.0s: Steady aim building   → 50 + 2.4 = 52%
Time 3.0s: Half steady aim       → 50 + 14.4 = 64%
Time 5.6s: Full steady aim       → 50 + 30 = 80%
```

---

## Hit Chance Tables

### Pistol (HitChance: 50, +4/level, MaxRange: 15)

```
| Lvl | Base | Still | Still | Still | Moving| Moving| Moving| Steady|
|     |      | PtBlk | Mid   | Max   | PtBlk | Mid   | Max   | Aim   |
|-----|------|-------|-------|-------|-------|-------|-------|-------|
|  0  |  50  |  50%  |  25%  |   2%* |  20%  |   2%* |   2%* |  80%  |
|  5  |  70  |  70%  |  45%  |  20%  |  40%  |  15%  |   2%* |  98%* |
| 10  |  90  |  90%  |  65%  |  40%  |  60%  |  35%  |  10%  |  98%* |

* = capped
Steady Aim column = Point Blank + Full Steady Aim Bonus (+30%)
```

### Shotgun (HitChance: 65, +4/level, MaxRange: 12)

```
| Lvl | Base | Still | Still | Still | Moving| Moving| Moving| Steady|
|     |      | PtBlk | Mid   | Max   | PtBlk | Mid   | Max   | Aim   |
|-----|------|-------|-------|-------|-------|-------|-------|-------|
|  0  |  65  |  65%  |  40%  |  15%  |  35%  |  10%  |   2%* |  95%  |
|  5  |  85  |  85%  |  60%  |  35%  |  55%  |  30%  |   5%  |  98%* |
| 10  | 105→ |  98%* |  73%  |  48%  |  68%  |  43%  |  18%  |  98%* |
```

### Hunting Rifle (HitChance: 50, +4/level, MaxRange: 40)

```
| Lvl | Base | Still | Still | Still | Moving| Moving| Moving| Steady|
|     |      | PtBlk | Mid   | Max   | PtBlk | Mid   | Max   | Aim   |
|-----|------|-------|-------|-------|-------|-------|-------|-------|
|  0  |  50  |  50%  |  25%  |   2%* |  20%  |   2%* |   2%* |  80%  |
|  5  |  70  |  70%  |  45%  |  20%  |  40%  |  15%  |   2%* |  98%* |
| 10  |  90  |  90%  |  65%  |  40%  |  60%  |  35%  |  10%  |  98%* |

Note: Same percentages as pistol, but "mid range" = 20 tiles vs pistol's 7.5 tiles
```

---

## Implementation Status

### Current System (Additive + Multiplicative)
- [x] Additive base formula: Base + Skill - Distance
- [x] Multiplicative modifiers: Condition, Status, Light penalty
- [x] Light penalty system (up to 50% reduction for targets below 30% light level)
- [x] Hard caps at 2% and 98%
- [x] `GetHitChanceBreakdown()` for debug panel (returns all components)

### TODO - Needs Testing
- [ ] Verify the new system feels right in-game
- [ ] Fine-tune light penalty thresholds if needed
- [ ] Verify condition/status modifiers scale appropriately

---

## Files Modified

1. **GamepadBallistics_Accuracy.lua** - Complete rewrite with new system
2. **GamepadBallistics_WeaponStats.lua** - New helper for safe weapon stat access
3. **GamepadBallistics_HitCalc.lua** - Additive distance penalty, integrates with Accuracy module
4. **GamepadBallistics_Core.lua** - Updated to use WS helpers

---

## Key Design Decisions

1. **Hybrid additive/multiplicative system**: The base calculation (Base + Skill - Distance) is additive for predictability, while situational factors (Condition, Status, Light) multiply the result for realistic scaling.

2. **Distance has priority**: -50% at max range is significant, making range matter.

3. **Light matters**: Targets in darkness (below 30% light) are harder to hit, with up to 50% reduction. This rewards careful positioning and light management.

4. **Equipment condition affects accuracy**: Damaged weapons are less reliable, creating meaningful maintenance gameplay.

5. **Player status affects aim**: Panic, fatigue, and injuries reduce accuracy through the Status modifier.
