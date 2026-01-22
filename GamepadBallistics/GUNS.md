# Ranged Weapon Stats (Build 42)

Extracted from game scripts for reference.

## Stat Legend (from PZwiki)

| Stat | Description |
|------|-------------|
| MinDamage | Minimum damage, before modifiers |
| MaxDamage | Maximum damage, before modifiers |
| MinRange | Range below which attack is converted to shoving |
| MaxRange | Range after which **critical chance goes to 0%** |
| HitChance | Base chance of hitting target, before modifiers |
| AimingPerkHitChanceModifier | Amount added to hit chance **per aiming level** |
| CriticalChance | Base chance of critical hit, before modifiers |
| AimingPerkCritModifier | Amount added to crit chance **per aiming level** |
| CritDmgMultiplier | Damage multiplier on critical hits |
| MaxHitcount | Maximum targets that can be hit per shot |
| Projectilecount | Number of projectiles fired (shotgun pellets) |
| ProjectileSpread | Spread angle for multiple projectiles |
| PiercingBullets | Whether bullets can penetrate through targets |
| RecoilDelay | Recovery time after firing (higher = more recoil) |
| Aimingtime | Time to reach full accuracy when aiming |
| KnockdownMod | Modifier affecting target stagger after hit |
| PushBackMod | Push back strength on hit |

---

## AssaultRifle

| Stat | Value |
|------|-------|
| MinDamage | 1.0 |
| MaxDamage | 1.6 |
| MaxRange | 30.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 20.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 2 |
| Projectilecount | 1 |
| PiercingBullets | true |
| RecoilDelay | 15 |
| Aimingtime | 40 |
| MaxAmmo | 30 |
| AmmoType | base:bullets_556 |
| KnockdownMod | 4.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |
| FireMode | Auto |

## AssaultRifle2

| Stat | Value |
|------|-------|
| MinDamage | 1.2 |
| MaxDamage | 2.0 |
| MaxRange | 40.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 30.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| PiercingBullets | true |
| RecoilDelay | 20 |
| Aimingtime | 50 |
| MaxAmmo | 20 |
| AmmoType | base:bullets_308 |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |
| FireMode | Single |

## DoubleBarrelShotgun

| Stat | Value |
|------|-------|
| MinDamage | 1.5 |
| MaxDamage | 2.2 |
| MaxRange | 15.0 |
| MinRange | 0.67 |
| HitChance | 65 |
| CriticalChance | 70.0 |
| CritDmgMultiplier | 12.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 9 |
| Projectilecount | 9 |
| ProjectileSpread | 0.6 |
| PiercingBullets | false |
| RecoilDelay | 30 |
| Aimingtime | 40 |
| MaxAmmo | 2 |
| AmmoType | base:shotgun_shells |
| KnockdownMod | 8.0 |
| PushBackMod | 0.8 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |
| FireMode | Single |

## DoubleBarrelShotgunSawnoff

| Stat | Value |
|------|-------|
| MinDamage | 1.2 |
| MaxDamage | 1.8 |
| MaxRange | 8.0 |
| MinRange | 0.67 |
| HitChance | 70 |
| CriticalChance | 50.0 |
| CritDmgMultiplier | 8.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 9 |
| Projectilecount | 9 |
| ProjectileSpread | 2.0 |
| PiercingBullets | false |
| RecoilDelay | 34 |
| Aimingtime | 30 |
| MaxAmmo | 2 |
| AmmoType | base:shotgun_shells |
| KnockdownMod | 8.0 |
| PushBackMod | 0.8 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |
| FireMode | Single |

## HuntingRifle

| Stat | Value |
|------|-------|
| MinDamage | 1.2 |
| MaxDamage | 2.0 |
| MaxRange | 40.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 30.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| PiercingBullets | true |
| RecoilDelay | 23 |
| Aimingtime | 60 |
| MaxAmmo | 3 |
| AmmoType | base:bullets_308 |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |
| FireMode | Single |

## Pistol

| Stat | Value |
|------|-------|
| MinDamage | 0.6 |
| MaxDamage | 1.0 |
| MaxRange | 15.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 20.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| RecoilDelay | 12 |
| Aimingtime | 25 |
| MaxAmmo | 15 |
| AmmoType | base:bullets_9mm |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |

## Pistol2

| Stat | Value |
|------|-------|
| MinDamage | 0.9 |
| MaxDamage | 1.2 |
| MaxRange | 12.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 20.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| RecoilDelay | 15 |
| Aimingtime | 25 |
| MaxAmmo | 7 |
| AmmoType | base:bullets_45 |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |

## Pistol3

| Stat | Value |
|------|-------|
| MinDamage | 1.0 |
| MaxDamage | 1.6 |
| MaxRange | 17.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 20.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| RecoilDelay | 17 |
| Aimingtime | 25 |
| MaxAmmo | 8 |
| AmmoType | base:bullets_44 |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |

## Revolver

| Stat | Value |
|------|-------|
| MinDamage | 0.9 |
| MaxDamage | 1.2 |
| MaxRange | 12.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 20.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| RecoilDelay | 15 |
| Aimingtime | 25 |
| MaxAmmo | 6 |
| AmmoType | base:bullets_45 |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |

## Revolver_CapGun

| Stat | Value |
|------|-------|
| MinDamage | 0.0 |
| MaxDamage | 0.0 |
| MaxRange | 0.6 |
| MinRange | 0.61 |
| HitChance | 0 |
| CriticalChance | 0.0 |
| CritDmgMultiplier | 0.0 |
| AimingPerkHitChanceModifier | 0 |
| AimingPerkCritModifier | 0 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| RecoilDelay | 11 |
| Aimingtime | 25 |
| MaxAmmo | 8 |
| AmmoType | base:cap_gun_cap |
| KnockdownMod | 0.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |

## Revolver_Long

| Stat | Value |
|------|-------|
| MinDamage | 1.0 |
| MaxDamage | 1.6 |
| MaxRange | 18.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 20.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| RecoilDelay | 17 |
| Aimingtime | 25 |
| MaxAmmo | 6 |
| AmmoType | base:bullets_44 |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |

## Revolver_Short

| Stat | Value |
|------|-------|
| MinDamage | 0.5 |
| MaxDamage | 0.8 |
| MaxRange | 8.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 20.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| RecoilDelay | 11 |
| Aimingtime | 25 |
| MaxAmmo | 5 |
| AmmoType | base:bullets_38 |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |

## Rifle_CapGun

| Stat | Value |
|------|-------|
| MinDamage | 0.0 |
| MaxDamage | 0.0 |
| MaxRange | 0.6 |
| MinRange | 0.61 |
| HitChance | 0 |
| CriticalChance | 0.0 |
| CritDmgMultiplier | 0.0 |
| AimingPerkHitChanceModifier | 0 |
| AimingPerkCritModifier | 0 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| PiercingBullets | false |
| RecoilDelay | 17 |
| Aimingtime | 50 |
| MaxAmmo | 8 |
| AmmoType | base:cap_gun_cap |
| KnockdownMod | 0.0 |
| PushBackMod | 0.0 |
| KnockBackOnNoDeath | false |
| SubCategory | Firearm |

## Shotgun

| Stat | Value |
|------|-------|
| MinDamage | 1.5 |
| MaxDamage | 2.2 |
| MaxRange | 12.0 |
| MinRange | 0.61 |
| HitChance | 65 |
| CriticalChance | 70.0 |
| CritDmgMultiplier | 12.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 10 |
| MaxHitcount | 9 |
| Projectilecount | 9 |
| ProjectileSpread | 1.0 |
| PiercingBullets | false |
| RecoilDelay | 30 |
| Aimingtime | 40 |
| MaxAmmo | 6 |
| AmmoType | base:shotgun_shells |
| KnockdownMod | 8.0 |
| PushBackMod | 0.8 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |
| FireMode | Single |

## ShotgunSawnoff

| Stat | Value |
|------|-------|
| MinDamage | 1.3 |
| MaxDamage | 2.0 |
| MaxRange | 10.0 |
| MinRange | 0.61 |
| HitChance | 70 |
| CriticalChance | 50.0 |
| CritDmgMultiplier | 10.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 9 |
| Projectilecount | 9 |
| ProjectileSpread | 1.5 |
| PiercingBullets | false |
| RecoilDelay | 30 |
| Aimingtime | 35 |
| MaxAmmo | 6 |
| AmmoType | base:shotgun_shells |
| KnockdownMod | 8.0 |
| PushBackMod | 0.9 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |
| FireMode | Single |

## VarmintRifle

| Stat | Value |
|------|-------|
| MinDamage | 1.0 |
| MaxDamage | 1.6 |
| MaxRange | 30.0 |
| MinRange | 0.61 |
| HitChance | 50 |
| CriticalChance | 20.0 |
| CritDmgMultiplier | 4.0 |
| AimingPerkHitChanceModifier | 4 |
| AimingPerkCritModifier | 6 |
| MaxHitcount | 1 |
| Projectilecount | 1 |
| PiercingBullets | true |
| RecoilDelay | 17 |
| Aimingtime | 50 |
| MaxAmmo | 3 |
| AmmoType | base:bullets_223 |
| KnockdownMod | 2.0 |
| PushBackMod | 0.3 |
| KnockBackOnNoDeath | true |
| SubCategory | Firearm |
| FireMode | Single |

---

# Weapon Attachments (Build 42)

## Attachment Stat Modifiers

| Stat | Description |
|------|-------------|
| WeightModifier | Added to weapon weight |
| AimingTimeModifier | Changes aim time (negative = faster) |
| HitChanceModifier | Direct bonus/penalty to hit chance % |
| RecoilDelayModifier | Reduces recoil delay (negative = faster) |
| MaxRangeModifier | Modifies weapon's max range |
| ProjectileSpreadModifier | Shotgun pellet spread (negative = tighter) |
| MinSightRange | Minimum distance to use attachment |
| MaxSightRange | Maximum effective sight range |
| LowLightBonus | Bonus for aiming in low light |

---

## Scopes

| Attachment | Weight | Aiming Mod | Min Range | Max Range | Compatible Weapons |
|------------|--------|------------|-----------|-----------|-------------------|
| x2Scope | +0.3 | +5ms | 4 | 12 | HuntingRifle, VarmintRifle, AssaultRifle, Revolver_Long, Shotgun, ShotgunSawnoff |
| x4Scope | +0.4 | +10ms | 8 | 16 | HuntingRifle, VarmintRifle, AssaultRifle, AssaultRifle2 |
| x8Scope | +0.8 | +20ms | 15 | 22 | HuntingRifle, VarmintRifle |
| RedDot | +0.4 | -10ms | 2 | 10 | AssaultRifle, AssaultRifle2 |
| TritiumSights | +0.1 | -3ms | 2 | 6 | Pistol, Pistol2, Pistol3 (LowLightBonus: +5) |

**Notes:**
- Higher magnification scopes have longer minimum range (can't use if too close)
- Red dot and tritium sights improve aiming speed (negative modifier)
- Tritium sights provide low-light advantage

---

## Tactical Attachments

| Attachment | Weight | Hit Chance | Aiming Mod | Compatible Weapons |
|------------|--------|------------|------------|-------------------|
| Laser | +0.6 | +5 | -10ms | Pistol, Pistol2, Pistol3, AssaultRifle, AssaultRifle2 |
| GunLight | +0.2 | - | +5ms | Pistol, Pistol2, Pistol3 |

**Notes:**
- Laser provides both hit chance bonus AND faster aiming
- GunLight adds weight and slows aiming but provides illumination

---

## Shotgun Chokes

| Attachment | Weight | Spread Mod | Range Mod | Effect |
|------------|--------|------------|-----------|--------|
| ChokeTubeFull | +0.1 | -0.4 | +2 | Tightest spread, best range |
| ChokeTubeImproved | +0.1 | -0.2 | +1 | Moderate tightness |

**Spread Calculation:**
- Base Shotgun: ProjectileSpread = 1.0
- With Full Choke: ~0.6 effective spread
- With Improved Choke: ~0.8 effective spread

**Compatible Weapons:** Shotgun, ShotgunSawnoff, DoubleBarrelShotgun

---

## General Accessories

| Attachment | Weight | Effect | Compatible Weapons |
|------------|--------|--------|-------------------|
| AmmoStraps | +0.5 | Reload Time -5ms | HuntingRifle, VarmintRifle, Shotgun, ShotgunSawnoff, DoubleBarrelShotgun |
| RecoilPad | +0.1 | Recoil Delay -2ms | AssaultRifle, AssaultRifle2, HuntingRifle, VarmintRifle, Shotgun, ShotgunSawnoff, DoubleBarrelShotgun |

---

## Lua API: Reading Attachment Stats

```lua
-- Get attached weapon part by type
local scope = weapon:getWeaponPart("Scope")
local canon = weapon:getWeaponPart("Canon")  -- Laser, GunLight
local sling = weapon:getWeaponPart("Sling")  -- AmmoStraps
local recoilPad = weapon:getWeaponPart("RecoilPad")

-- Weapon stats (already include attachment modifiers)
local hitChance = weapon:getHitChance()      -- Includes HitChanceModifier
local maxRange = weapon:getMaxRange()        -- Includes MaxRangeModifier
local aimTime = weapon:getAimingTime()       -- Includes AimingTimeModifier
local recoilDelay = weapon:getRecoilDelay()  -- Includes RecoilDelayModifier

-- Sight ranges (scope-specific)
local minSightRange = weapon:getMinSightRange()
local maxSightRange = weapon:getMaxSightRange()

-- Shotgun spread (need to read from script for base + modifier)
local scriptItem = ScriptManager.instance:getItem(weapon:getFullType())
local baseSpread = scriptItem:getProjectileSpread()  -- Base spread value
```

**Note:** Most weapon stat getters automatically include attachment modifiers. The values returned by `weapon:getHitChance()`, `weapon:getMaxRange()`, etc. already have attachment bonuses applied.

