AICompanion = AICompanion or {}
AICompanion.PlayerBody = AICompanion.PlayerBody or {}

local ARRIVE_DIST = 75
local FOLLOW_DIST = 140
local NOCLIP_FOLLOW_DIST = 90
local ATTACK_RANGE = 850
local ATTACK_MIN_DIST = 120
local FLEE_SAFE_DIST = 650
local FLEE_RUN_DIST = 450
local PANIC_FOLLOW_DIST = 65
local PANIC_THREAT_DIST = 1200
local TURN_SPEED = 18
local WALK_SPEED = 10000
local RUN_SPEED = 10000

local PANIC_LINES = {
    "Ааа, бежим!",
    "Нееет, сюда!",
    "Быстрее, быстрее!",
    "Оно за нами!",
    "Не оглядывайся!",
    "Куда угодно, только не туда!",
    "Я слышу его!",
    "Бежим нафиг отсюда!"
}

local PANIC_SPOTTED_LINES = {
    "Там %s! Бежим!",
    "Вижу %s! Назад!",
    "%s! Ааа, прочь!",
    "Это %s! Не стой!"
}

local function TrimText(text)
    return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

function AICompanion.PlayerBody.GetBotName()
    local cv = GetConVar("ai_companion_bot_name")
    if cv then
        local name = TrimText(cv:GetString())
        if name ~= "" then return name end
    end

    return "Валера джонсон"
end

function AICompanion.PlayerBody.ApplyDisplayName(bot, name)
    if not IsValid(bot) then return end

    name = TrimText(name or AICompanion.PlayerBody.GetBotName())
    if name == "" then return end

    bot.AICompanion_DisplayName = name
    bot:SetNWString("AICompanion_DisplayName", name)
end

function AICompanion.PlayerBody.GetDisplayName(bot)
    if not IsValid(bot) then return AICompanion.PlayerBody.GetBotName() end

    if bot.AICompanion_DisplayName and bot.AICompanion_DisplayName ~= "" then
        return bot.AICompanion_DisplayName
    end

    return bot:Nick()
end

function AICompanion.PlayerBody.InitBot(bot)
    bot.AICompanion_Queue = {}
    bot.AICompanion_CurrentAction = nil
    bot.AICompanion_FollowEnt = nil
    bot.AICompanion_MoveTarget = nil
    bot.AICompanion_LookTarget = nil
    bot.AICompanion_Heard = {}

    bot.AICompanion_Forward = 0
    bot.AICompanion_Side = 0
    bot.AICompanion_UpMove = 0
    bot.AICompanion_Noclip = false
    bot.AICompanion_ViewAngles = bot:EyeAngles()
    bot.AICompanion_WantsJump = false
    bot.AICompanion_WantsCrouch = false
    bot.AICompanion_WantsAttack = false
    bot.AICompanion_WantsUse = false
    bot.AICompanion_WantsReload = false
    bot.AICompanion_AttackUntil = 0
    bot.AICompanion_UseUntil = 0
    bot.AICompanion_ReloadUntil = 0
    bot.AICompanion_JumpUntil = 0
    bot.AICompanion_SustainAttack = false
    bot.AICompanion_StuckTime = 0
    bot.AICompanion_AvoidSide = 1
    bot.AICompanion_LastMovePos = bot:GetPos()
    bot.AICompanion_PanicSprint = false
    bot.AICompanion_PanicMoveDir = nil
    bot.AICompanion_NoclipAuto = false
    bot.AICompanion_PanicNoclipUntil = 0
    bot.AICompanion_LastAttacker = nil
    bot.AICompanion_LastHitTime = 0
    bot.AICompanion_LastBlockedDir = nil
    bot.AICompanion_PanicCorridorDir = nil
    bot.AICompanion_PanicDirLockUntil = 0
end

function AICompanion.PlayerBody.GetState(bot)
    local wep = bot:GetActiveWeapon()
    local vel = bot:GetVelocity()
    local pos = bot:GetPos()
    local inventory = {}

    for _, w in ipairs(bot:GetWeapons()) do
        table.insert(inventory, w:GetClass())
    end

    local ammoText = "none"
    if IsValid(wep) and wep.Clip1 then
        local clip = wep:Clip1()
        local reserve = bot:GetAmmoCount(wep:GetPrimaryAmmoType())
        ammoText = tostring(clip) .. "/" .. tostring(reserve)
    end

    return {
        health = bot:Health(),
        armor = bot:Armor(),
        current_weapon = IsValid(wep) and wep:GetClass() or "none",
        ammo = ammoText,
        position = math.floor(pos.x) .. " " .. math.floor(pos.y) .. " " .. math.floor(pos.z),
        velocity = math.floor(vel:Length()),
        on_ground = bot:IsOnGround(),
        is_crouching = bot:Crouching(),
        noclip = bot.AICompanion_Noclip == true,
        inventory = table.concat(inventory, ", ")
    }
end

function AICompanion.PlayerBody.FormatState(bot)
    local s = AICompanion.PlayerBody.GetState(bot)

    return [[BODY:
health=]] .. s.health .. [[
armor=]] .. s.armor .. [[
current_weapon=]] .. s.current_weapon .. [[
ammo=]] .. s.ammo .. [[
position=]] .. s.position .. [[
velocity=]] .. s.velocity .. [[
on_ground=]] .. tostring(s.on_ground) .. [[
is_crouching=]] .. tostring(s.is_crouching) .. [[
noclip=]] .. tostring(s.noclip) .. [[
inventory=]] .. (s.inventory ~= "" and s.inventory or "empty")
end

function AICompanion.PlayerBody.ClearIntent(bot)
    bot.AICompanion_Forward = 0
    bot.AICompanion_Side = 0
    bot.AICompanion_UpMove = 0
    bot.AICompanion_WantsJump = false
    bot.AICompanion_WantsAttack = false
    bot.AICompanion_WantsUse = false
    bot.AICompanion_WantsReload = false
end

function AICompanion.PlayerBody.EndPanicMode(bot)
    if not IsValid(bot) then return end

    bot.AICompanion_PanicSprint = false
    bot.AICompanion_PanicMoveDir = nil
    bot.AICompanion_LastAttacker = nil
    bot.AICompanion_LastHitTime = 0
    bot.AICompanion_LastBlockedDir = nil
    bot.AICompanion_PanicCorridorDir = nil
    bot.AICompanion_PanicDirLockUntil = 0
    bot.AICompanion_NoclipAuto = false
    bot.AICompanion_PanicNoclipUntil = 0

    if bot.AICompanion_CurrentAction and bot.AICompanion_CurrentAction.type == "PANIC_FLEE" then
        bot.AICompanion_CurrentAction = nil
    end

    AICompanion.PlayerBody.SetNoclip(bot, false, true)
    AICompanion.PlayerBody.ApplyPanicSpeed(bot)
    bot:SetLocalVelocity(Vector(0, 0, 0))
end

function AICompanion.PlayerBody.StopAll(bot)
    bot.AICompanion_Queue = {}
    bot.AICompanion_CurrentAction = nil
    bot.AICompanion_FollowEnt = nil
    bot.AICompanion_MoveTarget = nil
    bot.AICompanion_LookTarget = nil
    bot.AICompanion_SustainAttack = false
    AICompanion.PlayerBody.EndPanicMode(bot)
    AICompanion.PlayerBody.ClearIntent(bot)
end

function AICompanion.PlayerBody.UnstuckFromWall(bot)
    if not IsValid(bot) then return end

    local probe = util.TraceHull({
        start = bot:GetPos() + Vector(0, 0, 36),
        endpos = bot:GetPos() + Vector(0, 0, 36),
        mins = Vector(-16, -16, 0),
        maxs = Vector(16, 16, 72),
        filter = bot,
        mask = MASK_SOLID
    })

    if not probe.StartSolid then return end

    for i = 0, 7 do
        local dir = Angle(0, i * 45, 0):Forward() * 48
        local testPos = bot:GetPos() + dir
        local escape = util.TraceHull({
            start = testPos + Vector(0, 0, 36),
            endpos = testPos + Vector(0, 0, 36),
            mins = Vector(-16, -16, 0),
            maxs = Vector(16, 16, 72),
            filter = bot,
            mask = MASK_SOLID
        })

        if not escape.StartSolid then
            bot:SetPos(testPos)
            bot:SetLocalVelocity(Vector(0, 0, 0))
            return
        end
    end
end

function AICompanion.PlayerBody.SetNoclip(bot, enabled, auto)
    if not IsValid(bot) then return false end

    if enabled == nil then
        enabled = not bot.AICompanion_Noclip
    end

    if auto == nil then
        auto = false
    end

    if not enabled and bot.AICompanion_NoclipAuto and not auto then
        return bot.AICompanion_Noclip
    end

    bot.AICompanion_Noclip = enabled
    bot.AICompanion_NoclipAuto = enabled and auto or false

    if enabled then
        bot:SetMoveType(MOVETYPE_NOCLIP)
        bot:SetGravity(0)
        bot:SetVelocity(Vector(0, 0, 0))

        if not auto and not IsValid(bot.AICompanion_FollowEnt) and IsValid(bot.AICompanion_Owner) then
            bot.AICompanion_FollowEnt = bot.AICompanion_Owner
        end
    else
        bot:SetMoveType(MOVETYPE_WALK)
        bot:SetGravity(1)
        bot:SetVelocity(Vector(0, 0, 0))
        bot.AICompanion_FlyVel = nil
        bot.AICompanion_NoclipAuto = false
        bot.AICompanion_PanicNoclipUntil = 0
        bot.AICompanion_UpMove = 0
    end

    return enabled
end

function AICompanion.PlayerBody.EnablePanicNoclip(bot, duration)
    if not IsValid(bot) then return end

    local cv = GetConVar("ai_companion_panic_noclip")
    if cv and cv:GetInt() == 0 then
        return
    end

    bot.AICompanion_PanicNoclipUntil = CurTime() + (duration or 2.5)
    AICompanion.PlayerBody.SetNoclip(bot, true, true)
end

function AICompanion.PlayerBody.GetNoclipSpeed()
    local cv = GetConVar("ai_companion_noclip_speed")
    if cv then
        return cv:GetFloat()
    end

    return 650
end

function AICompanion.PlayerBody.GetNoclipFollowDist()
    local cv = GetConVar("ai_companion_noclip_dist")
    if cv then
        return cv:GetFloat()
    end

    return NOCLIP_FOLLOW_DIST
end

function AICompanion.PlayerBody.GetFollowHoverPos(ent)
    if not IsValid(ent) then return nil end

    if ent:IsPlayer() then
        return ent:GetPos() + Vector(0, 0, 40)
    end

    return ent:WorldSpaceCenter()
end

function AICompanion.PlayerBody.LookAtFlight(bot, targetPos)
    if not targetPos then return end

    local ang = (targetPos - bot:EyePos()):Angle()
    bot.AICompanion_ViewAngles = Angle(ang.p, ang.y, 0)
end

function AICompanion.PlayerBody.UpdateNoclipMovement(bot)
    if bot.AICompanion_NoclipAuto
    and bot.AICompanion_PanicNoclipUntil > 0
    and CurTime() > bot.AICompanion_PanicNoclipUntil then
        AICompanion.PlayerBody.SetNoclip(bot, false, true)
    end

    local targetPos = bot.AICompanion_MoveTarget
    local stopDist = ARRIVE_DIST
    local lookEnt = nil

    if bot.AICompanion_PanicMoveDir and bot.AICompanion_PanicSprint then
        targetPos = bot:GetPos() + bot.AICompanion_PanicMoveDir * 350
        stopDist = 0
    elseif IsValid(bot.AICompanion_FollowEnt) then
        lookEnt = bot.AICompanion_FollowEnt
        targetPos = AICompanion.PlayerBody.GetFollowHoverPos(lookEnt)
        stopDist = AICompanion.PlayerBody.GetNoclipFollowDist()
    end

    if bot:GetMoveType() ~= MOVETYPE_NOCLIP then
        bot:SetMoveType(MOVETYPE_NOCLIP)
        bot:SetGravity(0)
    end

    if not targetPos then
        bot.AICompanion_FlyVel = nil
        bot:SetLocalVelocity(Vector(0, 0, 0))
        bot.AICompanion_Forward = 0
        bot.AICompanion_Side = 0
        bot.AICompanion_UpMove = 0
        return
    end

    local toTarget = targetPos - bot:GetPos()
    local dist = toTarget:Length()

    if dist <= stopDist then
        if lookEnt then
            AICompanion.PlayerBody.LookAt(bot, lookEnt)
        end

        bot.AICompanion_FlyVel = nil
        bot:SetLocalVelocity(Vector(0, 0, 0))
        bot.AICompanion_Forward = 0
        bot.AICompanion_Side = 0
        bot.AICompanion_UpMove = 0
        return
    end

    local moveDir = toTarget:GetNormalized()
    AICompanion.PlayerBody.LookAtFlight(bot, targetPos)

    local speed = AICompanion.PlayerBody.GetNoclipSpeed()
    local step = moveDir * speed * engine.TickInterval()
    bot:SetPos(bot:GetPos() + step)
    bot:SetLocalVelocity(Vector(0, 0, 0))

    bot.AICompanion_FlyVel = moveDir * speed
    bot.AICompanion_Forward = 10000
    bot.AICompanion_Side = 0
    bot.AICompanion_UpMove = 0
end

function AICompanion.PlayerBody.WeaponScore(className)
    local class = string.lower(className or "")

    if class == "weapon_crowbar" then return 1 end
    if string.find(class, "minigun", 1, true) then return 100 end
    if string.find(class, "shotgun", 1, true) then return 85 end
    if string.find(class, "sniper", 1, true) then return 80 end
    if string.find(class, "rifle", 1, true) then return 75 end
    if class == "weapon_ar2" then return 70 end
    if string.find(class, "smg", 1, true) then return 65 end
    if string.StartWith(class, "m9k_") then return 60 end
    if string.find(class, "pistol", 1, true) then return 25 end
    if string.StartWith(class, "weapon_") then return 35 end

    return 10
end

function AICompanion.PlayerBody.GetBestWeaponClass(bot)
    local bestClass = nil
    local bestScore = 0

    for _, wep in ipairs(bot:GetWeapons()) do
        if IsValid(wep) then
            local class = wep:GetClass()
            local score = AICompanion.PlayerBody.WeaponScore(class)

            if score > bestScore then
                bestScore = score
                bestClass = class
            end
        end
    end

    return bestClass
end

function AICompanion.PlayerBody.SelectBestWeapon(bot)
    local class = AICompanion.PlayerBody.GetBestWeaponClass(bot)

    if class then
        bot:SelectWeapon(class)
    end

    return class
end

function AICompanion.PlayerBody.GetAimPoint(ent)
    if not IsValid(ent) then return nil end

    if ent:IsNPC() or ent:IsPlayer() then
        return ent:EyePos() or ent:WorldSpaceCenter()
    end

    return ent:WorldSpaceCenter()
end

function AICompanion.PlayerBody.IsTargetAlive(ent)
    if not IsValid(ent) then return false end

    if ent:IsNPC() or ent:IsPlayer() then
        return ent:Health() > 0
    end

    return true
end

function AICompanion.PlayerBody.GetPanicSafeDist()
    local cv = GetConVar("ai_companion_panic_safe")
    if cv then
        return cv:GetFloat()
    end

    return 900
end

function AICompanion.PlayerBody.TraceFreeDistance(bot, dir, maxDist)
    dir.z = 0
    if dir:LengthSqr() < 1 then return 0 end
    dir:Normalize()

    local trace = util.TraceHull({
        start = bot:GetPos() + Vector(0, 0, 10),
        endpos = bot:GetPos() + Vector(0, 0, 10) + dir * maxDist,
        mins = Vector(-16, -16, 0),
        maxs = Vector(16, 16, 70),
        filter = bot,
        mask = MASK_SOLID
    })

    return maxDist * trace.Fraction
end

function AICompanion.PlayerBody.GetAwayVector(bot, threat)
    local pos = bot:GetPos()
    local threatPos = IsValid(threat) and threat:GetPos() or pos
    local away = pos - threatPos
    away.z = 0

    if away:LengthSqr() < 1 then
        away = Vector(math.Rand(-1, 1), math.Rand(-1, 1), 0)
    end

    return away:GetNormalized()
end

function AICompanion.PlayerBody.ScoreFleeDirection(bot, dir, away, owner, blockedDir)
    dir.z = 0
    if dir:LengthSqr() < 1 then return -1, 0 end
    dir:Normalize()

    local freeDist = AICompanion.PlayerBody.TraceFreeDistance(bot, dir, 450)
    local score = freeDist * freeDist

    if away then
        score = score * (0.55 + 0.45 * math.max(0, dir:Dot(away)))
    end

    if IsValid(owner) then
        local toOwner = owner:GetPos() - bot:GetPos()
        toOwner.z = 0
        if toOwner:LengthSqr() > 1 then
            toOwner:Normalize()
            score = score * (0.75 + 0.25 * math.max(0, dir:Dot(toOwner)))
        end
    end

    if blockedDir then
        local block = Vector(blockedDir.x, blockedDir.y, 0)
        if block:LengthSqr() > 1 then
            block:Normalize()
            if dir:Dot(block) > 0.65 then
                score = score * 0.05
            end
        end
    end

    if bot.AICompanion_LastBlockedDir then
        local bad = Vector(
            bot.AICompanion_LastBlockedDir.x,
            bot.AICompanion_LastBlockedDir.y,
            0
        )
        if bad:LengthSqr() > 1 then
            bad:Normalize()
            if dir:Dot(bad) > 0.75 then
                score = score * 0.1
            end
        end
    end

    return score, freeDist
end

function AICompanion.PlayerBody.DetectCorridorAxis(bot)
    local bestAxis = nil
    local bestScore = 0

    for i = 0, 15 do
        local forward = Angle(0, i * 22.5, 0):Forward()
        forward.z = 0
        forward:Normalize()

        local right = Vector(-forward.y, forward.x, 0)
        local left = Vector(forward.y, -forward.x, 0)

        local fwdFree = AICompanion.PlayerBody.TraceFreeDistance(bot, forward, 400)
        local backFree = AICompanion.PlayerBody.TraceFreeDistance(bot, -forward, 400)
        local rightFree = AICompanion.PlayerBody.TraceFreeDistance(bot, right, 110)
        local leftFree = AICompanion.PlayerBody.TraceFreeDistance(bot, left, 110)

        if rightFree < 95 and leftFree < 95 and (fwdFree + backFree) > 120 then
            local sideTight = (95 - math.min(rightFree, leftFree)) / 95
            local score = (fwdFree + backFree) * (1 + sideTight)

            if score > bestScore then
                bestScore = score
                bestAxis = forward
            end
        end
    end

    if bestScore > 120 then
        return bestAxis, true
    end

    return nil, false
end

function AICompanion.PlayerBody.PickCorridorDirection(bot, axis, threat)
    local away = AICompanion.PlayerBody.GetAwayVector(bot, threat)
    local dirA = Vector(axis.x, axis.y, 0)
    local dirB = -dirA

    local freeA = AICompanion.PlayerBody.TraceFreeDistance(bot, dirA, 120)
    local freeB = AICompanion.PlayerBody.TraceFreeDistance(bot, dirB, 120)

    if freeA < 45 and freeB >= 45 then
        return dirB
    end

    if freeB < 45 and freeA >= 45 then
        return dirA
    end

    if dirA:Dot(away) >= dirB:Dot(away) then
        return dirA
    end

    return dirB
end

function AICompanion.PlayerBody.IsAtJunction(bot, moveDir)
    moveDir = Vector(moveDir.x, moveDir.y, 0)
    if moveDir:LengthSqr() < 1 then return true end
    moveDir:Normalize()

    local ahead = AICompanion.PlayerBody.TraceFreeDistance(bot, moveDir, 70)
    if ahead > 55 then
        return false
    end

    local right = Vector(-moveDir.y, moveDir.x, 0)
    local left = Vector(moveDir.y, -moveDir.x, 0)

    local rightFree = AICompanion.PlayerBody.TraceFreeDistance(bot, right, 140)
    local leftFree = AICompanion.PlayerBody.TraceFreeDistance(bot, left, 140)

    return rightFree > 110 or leftFree > 110
end

function AICompanion.PlayerBody.ShouldKeepPanicDir(bot, moveDir)
    if CurTime() >= (bot.AICompanion_PanicDirLockUntil or 0) then
        return false
    end

    moveDir = Vector(moveDir.x, moveDir.y, 0)
    if moveDir:LengthSqr() < 1 then return false end
    moveDir:Normalize()

    local ahead = AICompanion.PlayerBody.TraceFreeDistance(bot, moveDir, 120)
    return ahead > 45
end

function AICompanion.PlayerBody.ChoosePanicRunDir(bot, threat, owner)
    local axis, inCorridor = AICompanion.PlayerBody.DetectCorridorAxis(bot)

    if inCorridor and axis then
        return AICompanion.PlayerBody.PickCorridorDirection(bot, axis, threat)
    end

    return AICompanion.PlayerBody.GetBestFleeDir(bot, threat, owner, nil)
end

function AICompanion.PlayerBody.GetCorridorEscapeDir(bot, blockedDir, threat, owner)
    local block = Vector(blockedDir.x, blockedDir.y, 0)
    if block:LengthSqr() < 1 then
        return AICompanion.PlayerBody.GetCorridorDir(bot, nil, threat, owner, blockedDir)
    end

    block:Normalize()

    local right = Vector(-block.y, block.x, 0)
    local left = Vector(block.y, -block.x, 0)
    local rightFree = AICompanion.PlayerBody.TraceFreeDistance(bot, right, 280)
    local leftFree = AICompanion.PlayerBody.TraceFreeDistance(bot, left, 280)
    local backFree = AICompanion.PlayerBody.TraceFreeDistance(bot, -block, 280)
    local away = AICompanion.PlayerBody.GetAwayVector(bot, threat)

    if rightFree > 90 or leftFree > 90 then
        if rightFree > leftFree + 20 then
            return right
        end

        if leftFree > rightFree + 20 then
            return left
        end

        if right:Dot(away) >= left:Dot(away) then
            return right
        end

        return left
    end

    if backFree > 90 then
        return -block
    end

    return AICompanion.PlayerBody.GetCorridorDir(bot, away, threat, owner, nil)
end

function AICompanion.PlayerBody.GetCorridorDir(bot, preferDir, threat, owner, blockedDir)
    if blockedDir then
        return AICompanion.PlayerBody.GetCorridorEscapeDir(bot, blockedDir, threat, owner)
    end

    local axis, inCorridor = AICompanion.PlayerBody.DetectCorridorAxis(bot)

    if inCorridor and axis then
        local chosen = AICompanion.PlayerBody.PickCorridorDirection(bot, axis, threat)

        if bot.AICompanion_PanicCorridorDir and CurTime() < (bot.AICompanion_PanicDirLockUntil or 0) then
            local locked = Vector(
                bot.AICompanion_PanicCorridorDir.x,
                bot.AICompanion_PanicCorridorDir.y,
                0
            )
            locked:Normalize()

            if math.abs(locked:Dot(axis)) > 0.85 then
                local ahead = AICompanion.PlayerBody.TraceFreeDistance(bot, locked, 85)
                if ahead > 45 then
                    return locked
                end
            end
        end

        bot.AICompanion_PanicCorridorDir = chosen
        bot.AICompanion_PanicDirLockUntil = CurTime() + 3.0
        return chosen
    end

    bot.AICompanion_PanicCorridorDir = nil

    local away = AICompanion.PlayerBody.GetAwayVector(bot, threat)
    local bestDir = preferDir or away
    local bestScore = -1
    local longestDir = away
    local longestFree = -1

    for i = 0, 31 do
        local dir = Angle(0, i * 11.25, 0):Forward()
        local score, freeDist = AICompanion.PlayerBody.ScoreFleeDirection(
            bot,
            dir,
            away,
            owner,
            blockedDir
        )

        freeDist = freeDist or 0
        score = score or -1

        if freeDist > longestFree then
            longestFree = freeDist
            longestDir = dir
        end

        if score > bestScore then
            bestScore = score
            bestDir = dir
        end
    end

    local result = longestFree < 90 and longestDir or bestDir
    result = Vector(result.x, result.y, 0)

    if result:LengthSqr() < 1 then
        result = bot:GetForward()
        result.z = 0
        result:Normalize()
    end

    return result
end

function AICompanion.PlayerBody.GetBestFleeDir(bot, threat, owner, blockedDir)
    local away = AICompanion.PlayerBody.GetAwayVector(bot, threat)
    return AICompanion.PlayerBody.GetCorridorDir(bot, away, threat, owner, blockedDir)
end

function AICompanion.PlayerBody.GetBestFleePoint(bot, threat, owner)
    local fleeDir = AICompanion.PlayerBody.GetBestFleeDir(bot, threat, owner)
    local runDist = bot.AICompanion_PanicSprint and 650 or FLEE_RUN_DIST
    return bot:GetPos() + fleeDir * runDist
end

function AICompanion.PlayerBody.UpdatePanicMoveDir(bot, threat, owner, blockedDir)
    if IsValid(threat) and bot:GetPos():Distance(threat:GetPos()) < PANIC_THREAT_DIST then
        bot.AICompanion_PanicMoveDir = AICompanion.PlayerBody.GetBestFleeDir(
            bot,
            threat,
            owner,
            blockedDir
        )
        return
    end

    if not IsValid(owner) then
        bot.AICompanion_PanicMoveDir = nil
        return
    end

    local prefer = nil
    local toOwner = owner:GetPos() - bot:GetPos()
    toOwner.z = 0
    local ownerVel = owner:GetVelocity()
    ownerVel.z = 0

    if ownerVel:Length() > 80 then
        prefer = ownerVel:GetNormalized()
    elseif toOwner:Length() > 35 then
        prefer = toOwner:GetNormalized()
    else
        local forward = owner:GetForward()
        forward.z = 0
        if forward:LengthSqr() > 0.01 then
            prefer = forward:GetNormalized()
        end
    end

    bot.AICompanion_PanicMoveDir = AICompanion.PlayerBody.GetCorridorDir(
        bot,
        prefer,
        threat,
        owner,
        blockedDir
    )
end

function AICompanion.PlayerBody.UpdatePanicMovement(bot)
    local owner = bot.AICompanion_Owner
    local threat = AICompanion.PlayerPerception.FindNearestThreat(bot, true)
    local moveDir = bot.AICompanion_PanicMoveDir

    if not moveDir then
        moveDir = AICompanion.PlayerBody.ChoosePanicRunDir(bot, threat, owner)
        bot.AICompanion_PanicMoveDir = moveDir
        bot.AICompanion_PanicCorridorDir = moveDir
        bot.AICompanion_PanicDirLockUntil = CurTime() + 3.0
    end

    if not moveDir then
        bot.AICompanion_Forward = 0
        bot.AICompanion_Side = 0
        return
    end

    moveDir = Vector(moveDir.x, moveDir.y, 0)
    if moveDir:LengthSqr() < 1 then return end
    moveDir:Normalize()

    local aheadFree = AICompanion.PlayerBody.TraceFreeDistance(bot, moveDir, 100)

    if bot.AICompanion_LastMovePos
    and bot:GetPos():Distance(bot.AICompanion_LastMovePos) < 6 then
        bot.AICompanion_StuckTime = (bot.AICompanion_StuckTime or 0) + engine.TickInterval()
    else
        bot.AICompanion_StuckTime = 0
        bot.AICompanion_LastMovePos = bot:GetPos()
    end

    local keepDir = AICompanion.PlayerBody.ShouldKeepPanicDir(bot, moveDir)
    local atJunction = AICompanion.PlayerBody.IsAtJunction(bot, moveDir)
    local reallyStuck = (bot.AICompanion_StuckTime or 0) > 0.85

    if not keepDir and (atJunction or reallyStuck or aheadFree < 28) then
        bot.AICompanion_LastBlockedDir = moveDir
        moveDir = AICompanion.PlayerBody.GetCorridorEscapeDir(bot, moveDir, threat, owner)
        bot.AICompanion_PanicMoveDir = moveDir
        bot.AICompanion_PanicCorridorDir = moveDir
        bot.AICompanion_PanicDirLockUntil = CurTime() + 2.5
        bot.AICompanion_StuckTime = 0
        bot.AICompanion_JumpUntil = CurTime() + 0.15
    end

    AICompanion.PlayerBody.TurnToward(bot, moveDir:Angle().y, TURN_SPEED * 1.6)

    bot.AICompanion_Forward, bot.AICompanion_Side = AICompanion.PlayerBody.WorldDirToLocalMove(
        bot,
        moveDir,
        RUN_SPEED
    )
end

function AICompanion.PlayerBody.GetFleePoint(bot, threat)
    return AICompanion.PlayerBody.GetBestFleePoint(bot, threat, bot.AICompanion_Owner)
end

function AICompanion.PlayerBody.GetRandomPanicLine(threat)
    if IsValid(threat) then
        local name = AICompanion.PlayerPerception.GetThreatName(threat)
        local template = PANIC_SPOTTED_LINES[math.random(#PANIC_SPOTTED_LINES)]
        return string.format(template, name)
    end

    return PANIC_LINES[math.random(#PANIC_LINES)]
end

function AICompanion.PlayerBody.ResolveEntityArg(bot, arg)
    if not arg then return nil end

    arg = string.lower(TrimText(arg))

    if arg == "player" and IsValid(bot.AICompanion_Owner) then
        return bot.AICompanion_Owner
    end

    local id = string.match(arg, "^entity_(%d+)$") or string.match(arg, "^(%d+)$")
    if id then
        return AICompanion.PlayerPerception.GetEntity(tonumber(id), bot)
    end

    return nil
end

function AICompanion.PlayerBody.LookAt(bot, target)
    local pos
    local usePitch = true

    if IsValid(target) then
        pos = AICompanion.PlayerBody.GetAimPoint(target)
        bot.AICompanion_LookTarget = target
    else
        pos = target
        bot.AICompanion_LookTarget = pos
        usePitch = false
    end

    if not pos then return false end

    local ang = (pos - bot:EyePos()):Angle()

    if usePitch then
        ang.p = math.Clamp(ang.p, -20, 20)
        bot.AICompanion_ViewAngles = Angle(ang.p, ang.y, 0)
    else
        bot.AICompanion_ViewAngles = Angle(0, ang.y, 0)
    end

    return true
end

function AICompanion.PlayerBody.TryPickupUse(bot)
    local trace = util.TraceLine({
        start = bot:EyePos(),
        endpos = bot:EyePos() + bot:GetAimVector() * 120,
        filter = bot,
        mask = MASK_SOLID
    })

    local ent = trace.Entity
    if not IsValid(ent) then return false end

    local class = ent:GetClass()

    if AICompanion.PlayerPerception.IsWorldWeapon(ent) then
        if not bot:HasWeapon(class) then
            bot:Give(class)
        end

        ent:Remove()
        return true
    end

    return false
end

function AICompanion.PlayerBody.PickupEntity(bot, ent)
    if not IsValid(ent) then return false end

    local class = ent:GetClass()

    if not AICompanion.PlayerPerception.IsWorldWeapon(ent) then
        return false
    end

    if not bot:HasWeapon(class) then
        bot:Give(class)
    end

    ent:Remove()
    bot:SelectWeapon(class)
    return true
end

function AICompanion.PlayerBody.LookAtHorizontal(bot, target)
    local pos

    if IsValid(target) then
        pos = AICompanion.PlayerBody.GetAimPoint(target) or target:GetPos()
    else
        pos = target
    end

    if not pos then return end

    local ang = (Vector(pos.x, pos.y, bot:EyePos().z) - bot:EyePos()):Angle()
    bot.AICompanion_ViewAngles = Angle(0, ang.y, 0)
end

function AICompanion.PlayerBody.IsPathBlocked(bot, moveDir, distance)
    moveDir.z = 0
    if moveDir:LengthSqr() < 1 then return false end
    moveDir:Normalize()

    local trace = util.TraceHull({
        start = bot:GetPos() + Vector(0, 0, 10),
        endpos = bot:GetPos() + Vector(0, 0, 10) + moveDir * (distance or 50),
        mins = Vector(-16, -16, 0),
        maxs = Vector(16, 16, 70),
        filter = bot,
        mask = MASK_SOLID
    })

    return trace.Hit, trace
end

function AICompanion.PlayerBody.TurnToward(bot, targetYaw, maxTurn)
    local viewAng = bot.AICompanion_ViewAngles or bot:EyeAngles()
    local yawDiff = math.NormalizeAngle(targetYaw - viewAng.y)
    local turn = math.Clamp(yawDiff, -maxTurn, maxTurn)
    viewAng.y = viewAng.y + turn
    bot.AICompanion_ViewAngles = Angle(0, viewAng.y, 0)
    return yawDiff
end

function AICompanion.PlayerBody.ApplyPanicSpeed(bot)
    if not IsValid(bot) then return end

    if bot.AICompanion_PanicSprint then
        bot:SetRunSpeed(420)
        bot:SetWalkSpeed(280)
    else
        bot:SetRunSpeed(280)
        bot:SetWalkSpeed(180)
    end
end

function AICompanion.PlayerBody.WorldDirToLocalMove(bot, worldDir, speed)
    worldDir.z = 0
    if worldDir:LengthSqr() < 1 then return 0, 0 end
    worldDir:Normalize()

    local viewYaw = (bot.AICompanion_ViewAngles or bot:EyeAngles()).y
    local rel = math.rad(math.NormalizeAngle(worldDir:Angle().y - viewYaw))

    return math.cos(rel) * speed, -math.sin(rel) * speed
end

function AICompanion.PlayerBody.UpdateMovement(bot)
    if bot.AICompanion_Noclip then
        AICompanion.PlayerBody.UpdateNoclipMovement(bot)
        return
    end

    if bot.AICompanion_PanicSprint then
        AICompanion.PlayerBody.UpdatePanicMovement(bot)
        return
    end

    local targetPos = bot.AICompanion_MoveTarget
    local stopDist = ARRIVE_DIST
    local lookEnt = nil

    if IsValid(bot.AICompanion_FollowEnt) then
        lookEnt = bot.AICompanion_FollowEnt
        targetPos = bot.AICompanion_FollowEnt:GetPos()
        stopDist = FOLLOW_DIST
    end

    if not targetPos then
        bot.AICompanion_Forward = 0
        bot.AICompanion_Side = 0
        return
    end

    local toTarget = targetPos - bot:GetPos()
    toTarget.z = 0
    local dist = toTarget:Length()

    if dist <= stopDist then
        if lookEnt then
            AICompanion.PlayerBody.LookAtHorizontal(bot, lookEnt)
        end

        bot.AICompanion_Forward = 0
        bot.AICompanion_Side = 0
        bot.AICompanion_LastMovePos = bot:GetPos()
        bot.AICompanion_StuckTime = 0
        return
    end

    local moveDir = toTarget:GetNormalized()
    local blocked = AICompanion.PlayerBody.IsPathBlocked(bot, moveDir, 55)
    local strafeOnly = false

    if blocked then
        bot.AICompanion_StuckTime = (bot.AICompanion_StuckTime or 0) + engine.TickInterval()

        if bot.AICompanion_StuckTime > 0.35 then
            local avoidSide = bot.AICompanion_AvoidSide or 1
            local right = moveDir:Cross(Vector(0, 0, 1)) * avoidSide
            local detourDir = (moveDir + right * 1.1):GetNormalized()

            if not AICompanion.PlayerBody.IsPathBlocked(bot, detourDir, 45) then
                moveDir = detourDir
                blocked = false
            else
                local strafeDir = right:GetNormalized()
                if AICompanion.PlayerBody.IsPathBlocked(bot, strafeDir, 40) then
                    bot.AICompanion_AvoidSide = -avoidSide
                    strafeDir = -strafeDir
                end

                moveDir = strafeDir
                strafeOnly = true
                bot.AICompanion_JumpUntil = CurTime() + 0.2
            end
        end
    else
        bot.AICompanion_StuckTime = 0
    end

    if bot.AICompanion_LastMovePos
    and bot:GetPos():Distance(bot.AICompanion_LastMovePos) < 8
    and dist > stopDist + 20 then
        bot.AICompanion_StuckTime = (bot.AICompanion_StuckTime or 0) + engine.TickInterval()

        if bot.AICompanion_StuckTime > 1.0 then
            bot.AICompanion_AvoidSide = -(bot.AICompanion_AvoidSide or 1)
            bot.AICompanion_StuckTime = 0
            bot.AICompanion_JumpUntil = CurTime() + 0.2
        end
    else
        bot.AICompanion_LastMovePos = bot:GetPos()
    end

    local targetYaw = moveDir:Angle().y
    local turnSpeed = blocked and TURN_SPEED * 1.6 or TURN_SPEED
    local yawDiff = AICompanion.PlayerBody.TurnToward(bot, targetYaw, turnSpeed)

    local speed = WALK_SPEED
    if math.abs(yawDiff) > 35 then
        speed = WALK_SPEED * 0.35
    elseif math.abs(yawDiff) > 15 then
        speed = WALK_SPEED * 0.65
    end

    if strafeOnly then
        speed = WALK_SPEED
    end

    bot.AICompanion_Forward, bot.AICompanion_Side = AICompanion.PlayerBody.WorldDirToLocalMove(
        bot,
        moveDir,
        speed
    )
end

function AICompanion.PlayerBody.Describe(action)
    if action.type == "SAY" then
        return "SAY: " .. action.text
    elseif action.type == "MOVE_TO" then
        if action.entity then
            return "MOVE_TO entity_" .. action.entity
        end
        return string.format("MOVE_TO %.0f %.0f %.0f", action.x, action.y, action.z)
    elseif action.type == "LOOK_AT" then
        if action.entity then
            return "LOOK_AT entity_" .. action.entity
        end
        return string.format("LOOK_AT %.0f %.0f %.0f", action.x, action.y, action.z)
    elseif action.type == "FOLLOW" then
        return "FOLLOW " .. (action.target or "player")
    elseif action.type == "ATTACK" then
        return "ATTACK entity_" .. tostring(action.entity)
    elseif action.type == "FLEE" then
        if action.entity then
            return "FLEE entity_" .. tostring(action.entity)
        end
        return "FLEE"
    elseif action.type == "PANIC_FLEE" then
        return "PANIC_FLEE"
    end

    return action.type
end

function AICompanion.PlayerBody.Enqueue(bot, owner, actions)
    for _, action in ipairs(actions) do
        action.owner = owner
        table.insert(bot.AICompanion_Queue, action)
    end
end

function AICompanion.PlayerBody.StartInstant(bot, action)
    if action.type == "SAY" then
        AICompanion.NPC.Say(bot, action.text, action.owner)
        return true
    end

    if action.type == "STOP" then
        bot.AICompanion_CurrentAction = nil
        bot.AICompanion_FollowEnt = nil
        bot.AICompanion_MoveTarget = nil
        AICompanion.PlayerBody.EndPanicMode(bot)
        AICompanion.PlayerBody.ClearIntent(bot)
        return true
    end

    if action.type == "CALM" then
        AICompanion.PlayerBody.EndPanicMode(bot)
        return true
    end

    if action.type == "LOOK_AT" then
        if action.entity then
            local ent = AICompanion.PlayerPerception.GetEntity(action.entity, bot)
            if IsValid(ent) then
                AICompanion.PlayerBody.LookAt(bot, ent)
            end
        elseif action.x then
            AICompanion.PlayerBody.LookAt(bot, Vector(action.x, action.y, action.z))
        end

        return true
    end

    if action.type == "USE" then
        if not AICompanion.PlayerBody.TryPickupUse(bot) then
            bot.AICompanion_UseUntil = CurTime() + 0.5
            bot.AICompanion_WantsUse = true
        end

        return true
    end

    if action.type == "PRIMARY_ATTACK" then
        bot.AICompanion_AttackUntil = CurTime() + 0.6
        bot.AICompanion_WantsAttack = true
        return true
    end

    if action.type == "RELOAD" then
        bot.AICompanion_ReloadUntil = CurTime() + 0.8
        bot.AICompanion_WantsReload = true
        return true
    end

    if action.type == "JUMP" then
        bot.AICompanion_JumpUntil = CurTime() + 0.2
        return true
    end

    if action.type == "CROUCH" then
        bot.AICompanion_WantsCrouch = true
        return true
    end

    if action.type == "STAND" then
        bot.AICompanion_WantsCrouch = false
        return true
    end

    if action.type == "NOCLIP" then
        local enabled = AICompanion.PlayerBody.SetNoclip(bot, action.enabled)

        if enabled and not bot.AICompanion_CurrentAction then
            bot.AICompanion_CurrentAction = {
                type = "FOLLOW",
                target = "player",
                startedAt = CurTime()
            }
            AICompanion.PlayerBody.StartAsync(bot, bot.AICompanion_CurrentAction)
        end

        if action.say ~= false then
            if enabled then
                AICompanion.NPC.Say(bot, "Noclip включён, лечу к тебе.", action.owner)
            else
                AICompanion.NPC.Say(bot, "Noclip выключен.", action.owner)
            end
        end

        return true
    end

    if action.type == "SELECT_WEAPON" then
        local class = string.lower(action.weapon or "")

        if bot:HasWeapon(class) then
            bot:SelectWeapon(class)
        else
            bot:Give(class)
            bot:SelectWeapon(class)
        end

        return true
    end

    return false
end

function AICompanion.PlayerBody.StartAsync(bot, action)
    if action.type == "MOVE_TO" then
        bot.AICompanion_FollowEnt = nil

        if action.entity then
            local ent = AICompanion.PlayerPerception.GetEntity(action.entity, bot)
            if not IsValid(ent) then return false end
            action.targetEnt = ent
            bot.AICompanion_MoveTarget = ent:GetPos()
        else
            bot.AICompanion_MoveTarget = Vector(action.x, action.y, action.z)
        end

        return true
    end

    if action.type == "FOLLOW" then
        bot.AICompanion_MoveTarget = nil
        bot.AICompanion_FollowEnt = AICompanion.PlayerBody.ResolveEntityArg(bot, action.target or "player")
        return true
    end

    if action.type == "ATTACK" then
        bot.AICompanion_FollowEnt = nil
        local ent = AICompanion.PlayerPerception.GetEntity(action.entity, bot)

        if not IsValid(ent) then
            ent = select(1, AICompanion.PlayerPerception.FindHostile(bot))
        end

        if not IsValid(ent) then return false end

        action.targetEnt = ent
        action.entity = ent:EntIndex()
        bot.AICompanion_SustainAttack = true
        AICompanion.PlayerBody.SelectBestWeapon(bot)
        return true
    end

    if action.type == "FLEE" then
        bot.AICompanion_FollowEnt = nil
        bot.AICompanion_SustainAttack = false
        bot.AICompanion_PanicSprint = true

        local ent = nil
        if action.entity then
            ent = AICompanion.PlayerPerception.GetEntity(action.entity, bot)
        end

        if not IsValid(ent) then
            ent = AICompanion.PlayerPerception.FindNearestThreat(bot, true)
        end

        action.fleeFrom = ent
        bot.AICompanion_MoveTarget = AICompanion.PlayerBody.GetFleePoint(bot, ent)
        return true
    end

    if action.type == "PANIC_FLEE" then
        bot.AICompanion_FollowEnt = nil
        bot.AICompanion_SustainAttack = false
        bot.AICompanion_PanicSprint = true
        bot.AICompanion_WantsAttack = false
        AICompanion.PlayerBody.SetNoclip(bot, false, true)
        AICompanion.PlayerBody.ApplyPanicSpeed(bot)

        if bot:HasWeapon("weapon_pistol") then
            bot:SelectWeapon("weapon_pistol")
        end

        local ent = nil
        if action.entity then
            ent = AICompanion.PlayerPerception.GetEntity(action.entity, bot)
        end

        if not IsValid(ent) then
            ent = AICompanion.PlayerPerception.FindNearestThreat(bot, true)
        end

        action.fleeFrom = ent
        action.nextBark = CurTime() + math.Rand(2, 5)
        bot.AICompanion_PanicMoveDir = AICompanion.PlayerBody.ChoosePanicRunDir(
            bot,
            ent,
            bot.AICompanion_Owner
        )
        bot.AICompanion_PanicCorridorDir = bot.AICompanion_PanicMoveDir
        bot.AICompanion_PanicDirLockUntil = CurTime() + 3.0

        return true
    end

    return false
end

function AICompanion.PlayerBody.UpdateAsync(bot, action)
    if action.type == "MOVE_TO" then
        local targetPos = bot.AICompanion_MoveTarget

        if IsValid(action.targetEnt) then
            targetPos = action.targetEnt:GetPos()
            bot.AICompanion_MoveTarget = targetPos
        end

        if not targetPos then return true end

        if bot:GetPos():Distance(targetPos) <= ARRIVE_DIST then
            if IsValid(action.targetEnt) then
                local class = action.targetEnt:GetClass()

                if AICompanion.PlayerPerception.IsWorldWeapon(action.targetEnt) then
                    AICompanion.PlayerBody.PickupEntity(bot, action.targetEnt)
                end
            end

            bot.AICompanion_MoveTarget = nil
            AICompanion.PlayerBody.ClearIntent(bot)
            return true
        end

        if CurTime() - (action.startedAt or 0) > 20 then
            bot.AICompanion_MoveTarget = nil
            AICompanion.PlayerBody.ClearIntent(bot)
            return true
        end

        return false
    end

    if action.type == "FOLLOW" then
        if not IsValid(bot.AICompanion_FollowEnt) then
            return true
        end

        return false
    end

    if action.type == "ATTACK" then
        local target = action.targetEnt

        if not AICompanion.PlayerBody.IsTargetAlive(target) then
            bot.AICompanion_SustainAttack = false
            bot.AICompanion_MoveTarget = nil
            AICompanion.PlayerBody.ClearIntent(bot)
            return true
        end

        AICompanion.PlayerBody.SelectBestWeapon(bot)
        AICompanion.PlayerBody.LookAt(bot, target)

        local dist = bot:GetPos():Distance(target:GetPos())
        local aimPoint = AICompanion.PlayerBody.GetAimPoint(target)

        if dist > ATTACK_RANGE then
            bot.AICompanion_MoveTarget = aimPoint or target:GetPos()
            bot.AICompanion_SustainAttack = false
        elseif dist < ATTACK_MIN_DIST then
            bot.AICompanion_MoveTarget = AICompanion.PlayerBody.GetFleePoint(bot, target)
            bot.AICompanion_SustainAttack = true
            AICompanion.PlayerBody.LookAt(bot, target)
        else
            bot.AICompanion_MoveTarget = nil
            bot.AICompanion_Forward = 0
            bot.AICompanion_Side = 0
            bot.AICompanion_SustainAttack = true
        end

        if CurTime() - (action.startedAt or 0) > 25 then
            bot.AICompanion_SustainAttack = false
            AICompanion.PlayerBody.ClearIntent(bot)
            return true
        end

        return false
    end

    if action.type == "FLEE" then
        local threat = action.fleeFrom

        if IsValid(threat) and bot:GetPos():Distance(threat:GetPos()) < FLEE_SAFE_DIST then
            bot.AICompanion_MoveTarget = AICompanion.PlayerBody.GetFleePoint(bot, threat)
            bot.AICompanion_SustainAttack = false
            return false
        end

        bot.AICompanion_MoveTarget = nil
        bot.AICompanion_PanicSprint = false
        AICompanion.PlayerBody.ClearIntent(bot)
        return true
    end

    if action.type == "PANIC_FLEE" then
        local owner = bot.AICompanion_Owner
        local threat = AICompanion.PlayerPerception.FindNearestThreat(bot, true)
        local visibleThreat = AICompanion.PlayerPerception.FindNearestThreat(bot, false)
        local safeDist = AICompanion.PlayerBody.GetPanicSafeDist()
        local calmTime = 6
        local stillDanger = false

        bot.AICompanion_FollowEnt = nil
        bot.AICompanion_MoveTarget = nil

        if CurTime() - (bot.AICompanion_LastHitTime or 0) < calmTime then
            stillDanger = true
        end

        if IsValid(visibleThreat) then
            stillDanger = true
        end

        if IsValid(threat) and bot:GetPos():Distance(threat:GetPos()) < safeDist then
            stillDanger = true
        end

        if not stillDanger then
            action.calmSince = action.calmSince or CurTime()
            if CurTime() - action.calmSince > 2 then
                AICompanion.PlayerBody.EndPanicMode(bot)
                if IsValid(owner) then
                    AICompanion.NPC.Say(bot, "Фух... кажется, оторвались.", owner)
                end
                return true
            end
        else
            action.calmSince = nil

            if IsValid(threat) and threat ~= action.fleeFrom then
                action.fleeFrom = threat
                AICompanion.NPC.Say(bot, AICompanion.PlayerBody.GetRandomPanicLine(threat), owner)
                action.nextBark = CurTime() + math.Rand(3, 7)
            end
        end

        if CurTime() >= (action.nextBark or 0) and IsValid(threat) then
            action.nextBark = CurTime() + math.Rand(6, 12)
            AICompanion.NPC.Say(bot, AICompanion.PlayerBody.GetRandomPanicLine(threat), owner)
        end

        return false
    end

    return true
end

function AICompanion.PlayerBody.ProcessQueue(bot)
    if not IsValid(bot) or bot.AICompanion_Mode ~= "player" then return end

    if bot.AICompanion_CurrentAction then
        if not AICompanion.PlayerBody.UpdateAsync(bot, bot.AICompanion_CurrentAction) then
            AICompanion.PlayerBody.UpdateMovement(bot)
            return
        end

        bot.AICompanion_CurrentAction = nil
    end

    while bot.AICompanion_Queue and #bot.AICompanion_Queue > 0 do
        local action = table.remove(bot.AICompanion_Queue, 1)

        if AICompanion.PlayerBody.StartInstant(bot, action) then
            -- keep processing queue after instant actions like STOP
        else
            if AICompanion.PlayerBody.StartAsync(bot, action) then
                action.startedAt = CurTime()
                bot.AICompanion_CurrentAction = action
                AICompanion.PlayerBody.UpdateMovement(bot)
                return
            end
        end
    end

    if bot.AICompanion_PanicSprint then
        AICompanion.PlayerBody.UpdateMovement(bot)
    elseif IsValid(bot.AICompanion_FollowEnt) then
        AICompanion.PlayerBody.UpdateMovement(bot)
    else
        AICompanion.PlayerBody.ClearIntent(bot)
    end
end

function AICompanion.PlayerBody.UpdateControls(bot)
    if not IsValid(bot) then return end

    local now = CurTime()

    bot.AICompanion_WantsAttack = bot.AICompanion_SustainAttack
        or now < (bot.AICompanion_AttackUntil or 0)
    bot.AICompanion_WantsUse = now < (bot.AICompanion_UseUntil or 0)
    bot.AICompanion_WantsReload = now < (bot.AICompanion_ReloadUntil or 0)
    bot.AICompanion_WantsJump = now < (bot.AICompanion_JumpUntil or 0)
end

function AICompanion.PlayerBody.SetupBot(ply, bot)
    local spawnPos = ply:GetPos() + ply:GetForward() * 80 + Vector(0, 0, 5)

    bot:SetPos(spawnPos)
    bot:SetModel("models/player/group03/male_01.mdl")
    bot:SetHealth(100)
    bot:SetArmor(0)

    bot:StripWeapons()
    bot:Give("weapon_crowbar")
    bot:Give("weapon_pistol")
    bot:SelectWeapon("weapon_crowbar")

    bot.AICompanion_Owner = ply
    bot.AICompanion_Mode = "player"
    bot.AICompanion_Controlled = true

    AICompanion.PlayerBody.ApplyDisplayName(bot)
    AICompanion.PlayerBody.InitBot(bot)
    AICompanion.PlayerBody.ApplyPanicSpeed(bot)
    AICompanion.NPC.Companions[ply] = bot

    ply:ChatPrint("[AI Companion] " .. AICompanion.PlayerBody.GetDisplayName(bot) .. " создан. Пишите в чат — он слушает.")
end

function AICompanion.PlayerBody.Spawn(ply)
    if not IsValid(ply) then return end

    local botName = AICompanion.PlayerBody.GetBotName()

    local old = AICompanion.NPC.GetCompanion(ply)
    if IsValid(old) then
        if old:IsPlayer() then
            old:Kick("")
        else
            old:Remove()
        end
    end

    local function finishSpawn(bot)
        if not IsValid(ply) or not IsValid(bot) then return end
        AICompanion.PlayerBody.SetupBot(ply, bot)
    end

    local function spawnViaConsole()
        local knownBots = {}
        for _, p in ipairs(player.GetAll()) do
            if p:IsBot() then
                knownBots[p] = true
            end
        end

        game.ConsoleCommand("bot\n")

        timer.Simple(0.4, function()
            if not IsValid(ply) then return end

            local fallbackBot = nil

            for _, p in ipairs(player.GetAll()) do
                if p:IsBot() and not p.AICompanion_Owner and not knownBots[p] then
                    fallbackBot = p
                    break
                end
            end

            if not IsValid(fallbackBot) then
                for _, p in ipairs(player.GetAll()) do
                    if p:IsBot() and not p.AICompanion_Owner then
                        fallbackBot = p
                        break
                    end
                end
            end

            if not IsValid(fallbackBot) then
                ply:ChatPrint("[AI Companion] Не удалось создать player-бота. Попробуйте на локальном сервере.")
                return
            end

            finishSpawn(fallbackBot)
        end)
    end

    local function tryCreateBot(attempt)
        if not IsValid(ply) then return end

        local bot = player.CreateNextBot(botName)
        if IsValid(bot) then
            finishSpawn(bot)
            return
        end

        if attempt < 4 then
            timer.Simple(0.2, function()
                tryCreateBot(attempt + 1)
            end)
            return
        end

        spawnViaConsole()
    end

    timer.Simple(0.2, function()
        tryCreateBot(1)
    end)
end

hook.Add("StartCommand", "AICompanion_PlayerBodyControl", function(ply, cmd)
    if not ply.AICompanion_Controlled then return end

    cmd:ClearButtons()
    cmd:ClearMovement()

    if ply.AICompanion_ViewAngles then
        cmd:SetViewAngles(ply.AICompanion_ViewAngles)
    end

    if ply.AICompanion_Noclip then
        cmd:SetForwardMove(ply.AICompanion_Forward or 0)
        cmd:SetSideMove(0)
        cmd:SetUpMove(0)
        return
    end

    cmd:SetForwardMove(ply.AICompanion_Forward or 0)
    cmd:SetSideMove(ply.AICompanion_Side or 0)
    cmd:SetUpMove(ply.AICompanion_UpMove or 0)

    local buttons = 0

    if ply.AICompanion_WantsJump then
        buttons = bit.bor(buttons, IN_JUMP)
    end

    if ply.AICompanion_WantsCrouch then
        buttons = bit.bor(buttons, IN_DUCK)
    end

    if ply.AICompanion_WantsAttack then
        buttons = bit.bor(buttons, IN_ATTACK)
    end

    if ply.AICompanion_WantsUse then
        buttons = bit.bor(buttons, IN_USE)
    end

    if ply.AICompanion_WantsReload then
        buttons = bit.bor(buttons, IN_RELOAD)
    end

    if ply.AICompanion_PanicSprint then
        buttons = bit.bor(buttons, IN_SPEED)
    end

    cmd:SetButtons(buttons)
end)

hook.Add("SetupMove", "AICompanion_PanicSetupMove", function(ply, mv, cmd)
    if not ply.AICompanion_Controlled then return end

    if ply.AICompanion_PanicSprint and ply.AICompanion_PanicMoveDir and not ply.AICompanion_Noclip then
        local speed = 320
        mv:SetMaxSpeed(speed)
        mv:SetMaxClientSpeed(speed)
    end
end)

hook.Add("FinishMove", "AICompanion_MoveFinish", function(ply, mv)
    if not ply.AICompanion_Controlled then return end

    if ply.AICompanion_Noclip then
        local flyVel = ply.AICompanion_FlyVel
        if flyVel and flyVel:LengthSqr() > 1 then
            mv:SetVelocity(flyVel)
        else
            mv:SetVelocity(Vector(0, 0, 0))
        end
        return
    end

    if ply.AICompanion_PanicMoveDir and ply.AICompanion_PanicSprint then
        local dir = Vector(ply.AICompanion_PanicMoveDir.x, ply.AICompanion_PanicMoveDir.y, 0)
        if dir:LengthSqr() > 1
        and CurTime() < (ply.AICompanion_PanicDirLockUntil or 0) then
            dir:Normalize()
            local aheadFree = AICompanion.PlayerBody.TraceFreeDistance(ply, dir, 80)
            if aheadFree > 40 then
                mv:SetVelocity(dir * 240)
            end
        end
    end
end)

hook.Add("EntityTakeDamage", "AICompanion_TrackAttacker", function(target, dmginfo)
    if not IsValid(target) or not target:IsPlayer() or not target.AICompanion_Controlled then
        return
    end

    local attacker = dmginfo:GetAttacker()
    if not IsValid(attacker) or attacker == target then
        return
    end

    target.AICompanion_LastAttacker = attacker
    target.AICompanion_LastHitTime = CurTime()

    if target.AICompanion_PanicSprint then
        local moveDir = target.AICompanion_PanicMoveDir
        if moveDir then
            moveDir = Vector(moveDir.x, moveDir.y, 0)
            if moveDir:LengthSqr() > 1 then
                moveDir:Normalize()
                local toThreat = attacker:GetPos() - target:GetPos()
                toThreat.z = 0
                toThreat:Normalize()

                if moveDir:Dot(toThreat) > 0.25 then
                    return
                end
            end
        end

        target.AICompanion_PanicMoveDir = AICompanion.PlayerBody.ChoosePanicRunDir(
            target,
            attacker,
            target.AICompanion_Owner
        )
        target.AICompanion_PanicDirLockUntil = CurTime() + 2.5
        return
    end

    if IsValid(target.AICompanion_Owner) then
        AICompanion.PlayerBody.Enqueue(target, target.AICompanion_Owner, {
            { type = "SAY", text = "Ааа, меня ранят! Бежим!" },
            { type = "PANIC_FLEE" }
        })
    end
end)

hook.Add("Think", "AICompanion_PlayerBodyThink", function()
    for _, bot in pairs(AICompanion.NPC.Companions) do
        if IsValid(bot) and bot.AICompanion_Mode == "player" then
            AICompanion.PlayerBody.ProcessQueue(bot)
            AICompanion.PlayerBody.UpdateControls(bot)
        end
    end
end)
