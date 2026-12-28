AICompanion = AICompanion or {}
AICompanion.NPC = AICompanion.NPC or {}

AICompanion.NPC.Companions = AICompanion.NPC.Companions or {}

local FOLLOW_DISTANCE = 120
local STOP_DISTANCE = 70

local function TrimText(text)
    return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

function AICompanion.NPC.GetCompanion(ply)
    local companion = AICompanion.NPC.Companions[ply]
    if IsValid(companion) then
        return companion
    end

    AICompanion.NPC.Companions[ply] = nil
    return nil
end

function AICompanion.NPC.GetDistance(companion, ply)
    if not IsValid(companion) or not IsValid(ply) then
        return 0
    end

    return math.floor(companion:GetPos():Distance(ply:GetPos()))
end

function AICompanion.NPC.Spawn(ply)
    if not IsValid(ply) then return nil end

    local old = AICompanion.NPC.GetCompanion(ply)
    if IsValid(old) then
        old:Remove()
    end

    local spawnPos = ply:GetPos() + ply:GetForward() * 90
    local trace = util.TraceLine({
        start = spawnPos + Vector(0, 0, 64),
        endpos = spawnPos - Vector(0, 0, 256),
        filter = ply,
        mask = MASK_SOLID
    })

    if trace.Hit then
        spawnPos = trace.HitPos + Vector(0, 0, 2)
    end

    local npc = ents.Create("npc_citizen")
    if not IsValid(npc) then
        ply:ChatPrint("[AI Companion] Не удалось создать NPC.")
        return nil
    end

    npc:SetModel("models/Humans/Group01/male_07.mdl")
    npc:SetPos(spawnPos)
    npc:SetAngles(Angle(0, ply:EyeAngles().y + 180, 0))
    npc:Spawn()
    npc:Activate()
    npc:SetHealth(100)
    npc:SetMaxHealth(100)
    npc:SetKeyValue("citizentype", "4")
    npc:CapabilitiesRemove(CAP_USE)
    npc:CapabilitiesRemove(CAP_OPEN_DOORS)

    npc.AICompanion_Owner = ply
    npc.AICompanion_Mode = "npc"
    npc.AICompanion_Follow = nil
    npc:SetNWString("AICompanion_Name", "AI Companion")

    AICompanion.Actions.InitCompanion(npc)
    npc:Give("weapon_pistol")

    AICompanion.NPC.Companions[ply] = npc

    ply:ChatPrint("[AI Companion] Компаньон создан. Пишите в чат или используйте /aimenu.")
    return npc
end

function AICompanion.NPC.Despawn(ply)
    local companion = AICompanion.NPC.GetCompanion(ply)
    if not IsValid(companion) then
        ply:ChatPrint("[AI Companion] Компаньона нет.")
        return
    end

    if companion:IsPlayer() then
        companion:Kick("")
    else
        companion:Remove()
    end

    AICompanion.NPC.Companions[ply] = nil
    ply:ChatPrint("[AI Companion] Компаньон удалён.")
end

function AICompanion.NPC.StartFollow(companion, ply)
    if not IsValid(companion) or not IsValid(ply) then return end

    companion.AICompanion_Follow = ply
    companion:SetSchedule(SCHED_IDLE_STAND)
end

function AICompanion.NPC.StopFollow(companion)
    if not IsValid(companion) then return end

    companion.AICompanion_Follow = nil
    companion:SetSchedule(SCHED_IDLE_STAND)
end

local function GetCompanionDisplayName(companion)
    if IsValid(companion) and companion.AICompanion_DisplayName and companion.AICompanion_DisplayName ~= "" then
        return companion.AICompanion_DisplayName
    end

    if IsValid(companion) and companion:IsPlayer() then
        return companion:Nick()
    end

    local cv = GetConVar("ai_companion_bot_name")
    if cv then
        local name = TrimText(cv:GetString())
        if name ~= "" then return name end
    end

    return "Companion"
end

function AICompanion.NPC.Say(companion, text, ply)
    if not IsValid(companion) then return end

    text = TrimText(text)
    if text == "" then return end

    local owner = ply or companion.AICompanion_Owner
    local message = GetCompanionDisplayName(companion) .. ": " .. text

    if IsValid(owner) then
        owner:ChatPrint(message)
    else
        PrintMessage(HUD_PRINTTALK, message)
    end
end

hook.Add("Think", "AICompanion_FollowLogic", function()
    for _, companion in pairs(AICompanion.NPC.Companions) do
        if IsValid(companion)
        and not companion:IsPlayer()
        and companion.AICompanion_Mode == "npc"
        and not companion.AICompanion_Goal
        and not companion.AICompanion_GoalEntity
        and not companion.AICompanion_CurrentAction then
            local ply = companion.AICompanion_Follow

            if IsValid(ply) then
                local dist = companion:GetPos():Distance(ply:GetPos())

                if dist > FOLLOW_DISTANCE then
                    companion:SetLastPosition(ply:GetPos())

                    if not companion:IsCurrentSchedule(SCHED_FORCED_GO_RUN)
                    and not companion:IsCurrentSchedule(SCHED_FORCED_GO) then
                        companion:SetSchedule(SCHED_FORCED_GO_RUN)
                    end
                elseif dist < STOP_DISTANCE then
                    if companion:IsCurrentSchedule(SCHED_FORCED_GO_RUN)
                    or companion:IsCurrentSchedule(SCHED_FORCED_GO) then
                        companion:SetSchedule(SCHED_IDLE_STAND)
                    end
                end
            end
        end
    end
end)

hook.Add("EntityRemoved", "AICompanion_CleanupNPC", function(ent)
    for ply, companion in pairs(AICompanion.NPC.Companions) do
        if companion == ent then
            AICompanion.NPC.Companions[ply] = nil
        end
    end
end)

hook.Add("PlayerDisconnected", "AICompanion_CleanupOwner", function(ply)
    if ply.AICompanion_Owner then
        AICompanion.NPC.Companions[ply.AICompanion_Owner] = nil
        return
    end

    local companion = AICompanion.NPC.GetCompanion(ply)
    if IsValid(companion) then
        if companion:IsPlayer() then
            companion:Kick("")
        else
            companion:Remove()
        end
    end

    AICompanion.NPC.Companions[ply] = nil
end)
