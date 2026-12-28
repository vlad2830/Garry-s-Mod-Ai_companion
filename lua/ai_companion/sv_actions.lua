AICompanion = AICompanion or {}
AICompanion.Actions = AICompanion.Actions or {}

local ARRIVE_DISTANCE = 80
local PICKUP_DISTANCE = 90

local function TrimText(text)
    return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

function AICompanion.Actions.InitCompanion(companion)
    companion.AICompanion_Queue = {}
    companion.AICompanion_CurrentAction = nil
    companion.AICompanion_Goal = nil
    companion.AICompanion_GoalEntity = nil
    companion.AICompanion_Held = nil
    companion.AICompanion_ActionLog = {}
end

function AICompanion.Actions.ClearQueue(companion)
    companion.AICompanion_Queue = {}
    companion.AICompanion_CurrentAction = nil
    companion.AICompanion_Goal = nil
    companion.AICompanion_GoalEntity = nil
end

function AICompanion.Actions.Log(companion, text)
    table.insert(companion.AICompanion_ActionLog, text)
    print("[AI Companion] " .. text)
end

function AICompanion.Actions.Describe(action)
    if action.type == "SAY" then
        return "SAY: " .. action.text
    elseif action.type == "GOTO" then
        return string.format("GOTO %.0f %.0f %.0f", action.x, action.y, action.z)
    elseif action.type == "GOTO_ENTITY" then
        return "GOTO_ENTITY " .. action.id
    elseif action.type == "ATTACK" then
        return "ATTACK " .. action.id
    elseif action.type == "LOOK_AT" then
        if action.id then
            return "LOOK_AT " .. action.id
        end
        return string.format("LOOK_AT %.0f %.0f %.0f", action.x, action.y, action.z)
    elseif action.type == "PICKUP" then
        return "PICKUP " .. action.id
    elseif action.type == "DROP" then
        return "DROP"
    elseif action.type == "FOLLOW_PLAYER" then
        return "FOLLOW_PLAYER"
    elseif action.type == "STOP" then
        return "STOP"
    end

    return action.type or "UNKNOWN"
end

function AICompanion.Actions.Enqueue(companion, ply, actions)
    for _, action in ipairs(actions) do
        action.owner = ply
        table.insert(companion.AICompanion_Queue, action)
    end
end

function AICompanion.Actions.StopAll(companion)
    AICompanion.Actions.ClearQueue(companion)
    companion.AICompanion_Follow = nil
    companion:SetEnemy(nil)
    companion:SetTarget(nil)
    companion:SetSchedule(SCHED_IDLE_STAND)
end

function AICompanion.Actions.LookAtPosition(companion, pos)
    if not IsValid(companion) or not pos then return end

    companion:SetEyeTarget(pos)
    local ang = (pos - companion:GetShootPos()):Angle()
    companion:SetAngles(Angle(0, ang.y, 0))
end

function AICompanion.Actions.MoveTowards(companion, pos)
    companion.AICompanion_Goal = pos
    companion.AICompanion_GoalEntity = nil
    companion.AICompanion_Follow = nil
    companion:SetLastPosition(pos)

    if not companion:IsCurrentSchedule(SCHED_FORCED_GO_RUN)
    and not companion:IsCurrentSchedule(SCHED_FORCED_GO) then
        companion:SetSchedule(SCHED_FORCED_GO_RUN)
    end
end

function AICompanion.Actions.IsNear(companion, pos, dist)
    return companion:GetPos():Distance(pos) <= (dist or ARRIVE_DISTANCE)
end

function AICompanion.Actions.DoPickup(companion, ent)
    if not IsValid(ent) then return false, "объект не найден" end

    local class = ent:GetClass()

    if ent:IsWeapon() or string.StartWith(class, "weapon_") then
        companion:Give(class)
        ent:Remove()
        companion.AICompanion_Held = { type = "weapon", class = class }
        return true
    end

    if class == "prop_physics" or class == "prop_physics_multiplayer" then
        ent:SetParent(companion)
        ent:SetLocalPos(Vector(0, 0, 55))
        ent:SetLocalAngles(Angle(0, 0, 0))
        ent:SetSolid(SOLID_NONE)
        ent:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
        companion.AICompanion_Held = { type = "prop", ent = ent }
        return true
    end

    return false, "нельзя поднять " .. class
end

function AICompanion.Actions.DoDrop(companion)
    local held = companion.AICompanion_Held
    if not held then
        return false, "ничего не держит"
    end

    if held.type == "prop" and IsValid(held.ent) then
        held.ent:SetParent(nil)
        held.ent:SetPos(companion:GetPos() + companion:GetForward() * 45 + Vector(0, 0, 10))
        held.ent:SetAngles(Angle(0, companion:GetAngles().y, 0))
        held.ent:SetSolid(SOLID_VPHYSICS)
        held.ent:SetCollisionGroup(COLLISION_GROUP_NONE)
        local phys = held.ent:GetPhysicsObject()
        if IsValid(phys) then
            phys:Wake()
        end
    elseif held.type == "weapon" and held.class then
        companion:StripWeapon(held.class)
    end

    companion.AICompanion_Held = nil
    return true
end

function AICompanion.Actions.StartInstant(companion, action)
    local ply = action.owner

    if action.type == "SAY" then
        AICompanion.NPC.Say(companion, action.text, ply)
        AICompanion.Actions.Log(companion, "SAY: " .. action.text)
        return true
    end

    if action.type == "STOP" then
        AICompanion.Actions.StopAll(companion)
        AICompanion.Actions.Log(companion, "STOP")
        return true
    end

    if action.type == "FOLLOW_PLAYER" then
        AICompanion.Actions.ClearQueue(companion)
        AICompanion.NPC.StartFollow(companion, ply)
        AICompanion.Actions.Log(companion, "FOLLOW_PLAYER")
        return true
    end

    if action.type == "LOOK_AT" then
        local pos

        if action.id then
            local ent = AICompanion.Perception.GetEntity(action.id, companion)
            if IsValid(ent) then
                pos = ent:WorldSpaceCenter()
            end
        else
            pos = Vector(action.x, action.y, action.z)
        end

        if pos then
            AICompanion.Actions.LookAtPosition(companion, pos)
            AICompanion.Actions.Log(companion, AICompanion.Actions.Describe(action))
        else
            AICompanion.Actions.Log(companion, "LOOK_AT failed")
        end

        return true
    end

    if action.type == "DROP" then
        local ok, err = AICompanion.Actions.DoDrop(companion)
        AICompanion.Actions.Log(companion, ok and "DROP" or ("DROP failed: " .. tostring(err)))
        return true
    end

    if action.type == "ATTACK" then
        local target = AICompanion.Perception.GetEntity(action.id, companion)
        if not IsValid(target) then
            AICompanion.Actions.Log(companion, "ATTACK failed: id " .. tostring(action.id))
            return true
        end

        companion.AICompanion_Follow = nil
        companion.AICompanion_Goal = nil
        companion.AICompanion_GoalEntity = nil
        companion:SetEnemy(target)
        companion:SetTarget(target)
        companion:UpdateEnemyMemory(target, target:GetPos())
        companion:SetSchedule(SCHED_CHASE_ENEMY)
        AICompanion.Actions.Log(companion, "ATTACK " .. action.id)
        return true
    end

    return false
end

function AICompanion.Actions.StartAsync(companion, action)
    if action.type == "GOTO" then
        AICompanion.Actions.MoveTowards(companion, Vector(action.x, action.y, action.z))
        AICompanion.Actions.Log(companion, AICompanion.Actions.Describe(action))
        return true
    end

    if action.type == "GOTO_ENTITY" then
        local ent = AICompanion.Perception.GetEntity(action.id, companion)
        if not IsValid(ent) then
            AICompanion.Actions.Log(companion, "GOTO_ENTITY failed: id " .. tostring(action.id))
            return false
        end

        action.targetEnt = ent
        companion.AICompanion_GoalEntity = ent
        AICompanion.Actions.MoveTowards(companion, ent:GetPos())
        AICompanion.Actions.Log(companion, "GOTO_ENTITY " .. action.id)
        return true
    end

    if action.type == "PICKUP" then
        action.pickupEnt = AICompanion.Perception.GetEntity(action.id, companion)
        if not IsValid(action.pickupEnt) then
            AICompanion.Actions.Log(companion, "PICKUP failed: id " .. tostring(action.id))
            return false
        end

        AICompanion.Actions.MoveTowards(companion, action.pickupEnt:GetPos())
        AICompanion.Actions.Log(companion, "PICKUP " .. action.id)
        return true
    end

    return false
end

function AICompanion.Actions.UpdateAsync(companion, action)
    if action.type == "GOTO" then
        if AICompanion.Actions.IsNear(companion, Vector(action.x, action.y, action.z)) then
            companion.AICompanion_Goal = nil
            companion:SetSchedule(SCHED_IDLE_STAND)
            return true
        end

        AICompanion.Actions.MoveTowards(companion, Vector(action.x, action.y, action.z))
        return false
    end

    if action.type == "GOTO_ENTITY" then
        local ent = action.targetEnt
        if not IsValid(ent) then
            companion.AICompanion_GoalEntity = nil
            return true
        end

        if AICompanion.Actions.IsNear(companion, ent:GetPos()) then
            companion.AICompanion_GoalEntity = nil
            companion.AICompanion_Goal = nil
            companion:SetSchedule(SCHED_IDLE_STAND)
            return true
        end

        AICompanion.Actions.MoveTowards(companion, ent:GetPos())
        return false
    end

    if action.type == "PICKUP" then
        local ent = action.pickupEnt
        if not IsValid(ent) then
            return true
        end

        if not AICompanion.Actions.IsNear(companion, ent:GetPos(), PICKUP_DISTANCE) then
            AICompanion.Actions.MoveTowards(companion, ent:GetPos())
            return false
        end

        local ok, err = AICompanion.Actions.DoPickup(companion, ent)
        companion.AICompanion_Goal = nil
        companion:SetSchedule(SCHED_IDLE_STAND)

        if ok then
            AICompanion.Actions.Log(companion, "PICKUP done " .. action.id)
        else
            AICompanion.Actions.Log(companion, "PICKUP failed: " .. tostring(err))
        end

        return true
    end

    return true
end

function AICompanion.Actions.ProcessCompanion(companion)
    if not IsValid(companion) then return end

    if companion.AICompanion_CurrentAction then
        local done = AICompanion.Actions.UpdateAsync(companion, companion.AICompanion_CurrentAction)
        if not done then return end

        companion.AICompanion_CurrentAction = nil
    end

    while #companion.AICompanion_Queue > 0 do
        local action = table.remove(companion.AICompanion_Queue, 1)

        if AICompanion.Actions.StartInstant(companion, action) then
            if action.type == "STOP" then
                return
            end
        else
            companion.AICompanion_CurrentAction = action
            AICompanion.Actions.StartAsync(companion, action)
            return
        end
    end
end

hook.Add("Think", "AICompanion_ActionQueue", function()
    for _, companion in pairs(AICompanion.NPC.Companions) do
        if IsValid(companion) then
            AICompanion.Actions.ProcessCompanion(companion)
        end
    end
end)
