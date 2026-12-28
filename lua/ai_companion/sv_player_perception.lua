AICompanion = AICompanion or {}
AICompanion.PlayerPerception = AICompanion.PlayerPerception or {}

local function TrimText(text)
    return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

local function ModelShort(model)
    model = string.lower(model or "")
    local base = string.match(model, "([^/]+%.mdl)$") or model
    base = string.gsub(base, "%.mdl$", "")
    base = string.gsub(base, "^[%w_]+_", "")
    return base
end

function AICompanion.PlayerPerception.CardinalDirection(fromPos, toPos)
    local diff = toPos - fromPos
    local yaw = math.deg(math.atan2(diff.y, diff.x))

    if yaw >= -22.5 and yaw < 22.5 then return "east" end
    if yaw >= 22.5 and yaw < 67.5 then return "north-east" end
    if yaw >= 67.5 and yaw < 112.5 then return "north" end
    if yaw >= 112.5 and yaw < 157.5 then return "north-west" end
    if yaw >= 157.5 or yaw < -157.5 then return "west" end
    if yaw >= -157.5 and yaw < -112.5 then return "south-west" end
    if yaw >= -112.5 and yaw < -67.5 then return "south" end
    return "south-east"
end

function AICompanion.PlayerPerception.CanSee(companion, ent)
    if not IsValid(companion) or not IsValid(ent) then return false end

    local trace = util.TraceLine({
        start = companion:EyePos(),
        endpos = ent:WorldSpaceCenter(),
        filter = { companion, ent },
        mask = MASK_VISIBLE_AND_NPCS
    })

    return trace.Entity == ent or trace.Fraction > 0.98
end

function AICompanion.PlayerPerception.IsWorldWeapon(ent)
    if not IsValid(ent) then return false end

    local class = string.lower(ent:GetClass())

    if ent:IsWeapon() then
        return true
    end

    if string.StartWith(class, "weapon_") then
        return true
    end

    if string.StartWith(class, "m9k_") then
        return true
    end

    if string.StartWith(class, "cw_") or string.StartWith(class, "fas2_") then
        return true
    end

    return false
end

function AICompanion.PlayerPerception.FindPickupTarget(bot, message)
    if not IsValid(bot) then return nil, nil end

    local lower = string.lower(TrimText(message or ""))
    local hint = string.match(lower, "возьми%s+(.+)$")
        or string.match(lower, "подбери%s+(.+)$")
        or string.match(lower, "pick up%s+(.+)$")
        or string.match(lower, "pickup%s+(.+)$")

    if hint then
        hint = TrimText(hint)
        hint = string.gsub(hint, "^вот%s+", "")
        hint = string.gsub(hint, "^этот%s+", "")
        hint = string.gsub(hint, "^the%s+", "")
        hint = TrimText(hint)
    end

    local bestEntry = nil

    for _, entry in ipairs(AICompanion.PlayerPerception.ScanVisible(bot)) do
        if IsValid(entry.ent) and AICompanion.PlayerPerception.IsWorldWeapon(entry.ent) then
            local classLower = string.lower(entry.class)

            if hint and hint ~= "" then
                if classLower == hint
                or string.find(classLower, hint, 1, true)
                or string.find(hint, classLower, 1, true) then
                    return entry.id, entry.class
                end

                if string.find(hint, "миниган", 1, true) or string.find(hint, "minigun", 1, true) then
                    if string.find(classLower, "minigun", 1, true) then
                        return entry.id, entry.class
                    end
                end

                if string.find(hint, "дробов", 1, true) or string.find(hint, "shotgun", 1, true) then
                    if string.find(classLower, "shotgun", 1, true) then
                        return entry.id, entry.class
                    end
                end

                if string.find(hint, "пистол", 1, true) or string.find(hint, "pistol", 1, true) then
                    if string.find(classLower, "pistol", 1, true) then
                        return entry.id, entry.class
                    end
                end
            end

            if not bestEntry or entry.distance < bestEntry.distance then
                bestEntry = entry
            end
        end
    end

    if hint and hint ~= "" and bestEntry then
        return bestEntry.id, bestEntry.class
    end

    return nil, nil
end

local CUSTOM_NPC_HINTS = {
    "npc", "scp", "monster", "horror", "creature", "beast", "enemy",
    "mutant", "zombie", "ghost", "demon", "stalker", "animatronic",
    "vj_", "drg_", "sent_", "nextbot", "boss", "fiend", "undead"
}

local function ClassNameLooksLikeNPC(classLower)
    for _, hint in ipairs(CUSTOM_NPC_HINTS) do
        if string.find(classLower, hint, 1, true) then
            return true
        end
    end

    return false
end

function AICompanion.PlayerPerception.IsLikelyCustomNPC(ent)
    if not IsValid(ent) or ent:IsPlayer() then
        return false
    end

    if ent:IsNPC() then
        return true
    end

    if ent.IsNextBot and ent:IsNextBot() then
        return true
    end

    if ent.IsVJBaseSNPC then
        return true
    end

    local classLower = string.lower(ent:GetClass())
    if ClassNameLooksLikeNPC(classLower) then
        return true
    end

    if ent:Health() and ent:Health() > 0 and ent.GetModel and ent:GetModel() and ent:GetModel() ~= "" then
        if not string.StartWith(classLower, "prop_")
        and not string.StartWith(classLower, "func_")
        and not string.StartWith(classLower, "weapon_")
        and not string.StartWith(classLower, "item_")
        and not AICompanion.PlayerPerception.IsWorldWeapon(ent) then
            if ent.GetNPCClass or ent.GetActiveWeapon or ent.loco then
                return true
            end
        end
    end

    return false
end

function AICompanion.PlayerPerception.Classify(ent)
    if not IsValid(ent) then return nil end

    if ent:IsPlayer() then
        return "player"
    end

    local class = ent:GetClass()
    local classLower = string.lower(class)

    if AICompanion.PlayerPerception.IsLikelyCustomNPC(ent) then
        return class
    end

    if AICompanion.PlayerPerception.IsWorldWeapon(ent) then
        return class
    end

    if class == "prop_physics" or class == "prop_physics_multiplayer" then
        return "prop_physics"
    end

    return nil
end

local HOSTILE_NPC = {
    npc_zombie = true,
    npc_poisonzombie = true,
    npc_fastzombie = true,
    npc_zombie_torso = true,
    npc_headcrab = true,
    npc_headcrab_fast = true,
    npc_headcrab_black = true,
    npc_combine_s = true,
    npc_metropolice = true,
    npc_manhack = true,
    npc_hunter = true,
    npc_antlion = true,
    npc_antlionguard = true,
    npc_stalker = true,
    npc_rollermine = true
}

local FRIENDLY_CLASS = {
    npc_citizen = true,
    npc_vortigaunt = true,
    npc_alyx = true,
    npc_barney = true,
    npc_monk = true,
    npc_dog = true
}

function AICompanion.PlayerPerception.IsHostile(companion, ent)
    if not IsValid(ent) or ent == companion then
        return false
    end

    if ent:IsPlayer() then
        if ent == companion.AICompanion_Owner then
            return false
        end

        if companion.AICompanion_LastAttacker == ent
        and CurTime() - (companion.AICompanion_LastHitTime or 0) < 15 then
            return true
        end

        if companion.AICompanion_PanicSprint
        and companion:GetPos():Distance(ent:GetPos()) < 320 then
            return true
        end

        return false
    end

    local class = string.lower(ent:GetClass())

    if FRIENDLY_CLASS[class] then
        return false
    end

    if HOSTILE_NPC[class] then
        return true
    end

    if ClassNameLooksLikeNPC(class) then
        return true
    end

    if AICompanion.PlayerPerception.IsLikelyCustomNPC(ent) then
        if FRIENDLY_CLASS[class] then
            return false
        end

        if ent.Disposition and companion.Disposition then
            local disp = ent:Disposition(companion)
            if disp == D_HT or disp == D_FR then
                return true
            end
            if disp == D_LI or disp == D_NU then
                return false
            end
        end

        if IsValid(companion.AICompanion_Owner) and ent.Disposition then
            local ownerDisp = ent:Disposition(companion.AICompanion_Owner)
            if ownerDisp == D_HT or ownerDisp == D_FR then
                return true
            end
        end

        return true
    end

    return false
end

function AICompanion.PlayerPerception.GetThreatName(ent)
    if not IsValid(ent) then return "монстра" end

    if ent:IsPlayer() then
        return ent:Nick() or "бота"
    end

    local class = string.lower(ent:GetClass())
    local label = AICompanion.PlayerPerception.GetLabel(ent)

    if string.find(class, "scp", 1, true) then
        return "SCP"
    end

    if string.find(class, "zombie", 1, true) then
        return "зомби"
    end

    if string.find(label, " ", 1, true) then
        return label
    end

    return "монстра"
end

function AICompanion.PlayerPerception.GetPanicSenseRadius()
    local cv = GetConVar("ai_companion_panic_sense")
    if cv then
        return cv:GetFloat()
    end

    return 550
end

function AICompanion.PlayerPerception.FindNearestThreat(companion, includeHidden)
    local best = nil
    local bestDist = math.huge
    local origin = companion:GetPos()

    if IsValid(companion.AICompanion_LastAttacker)
    and CurTime() - (companion.AICompanion_LastHitTime or 0) < 12
    and AICompanion.PlayerPerception.IsHostile(companion, companion.AICompanion_LastAttacker) then
        return companion.AICompanion_LastAttacker
    end

    for _, entry in ipairs(AICompanion.PlayerPerception.ScanVisible(companion)) do
        if entry.hostile and IsValid(entry.ent) then
            if entry.distance < bestDist then
                best = entry.ent
                bestDist = entry.distance
            end
        end
    end

    if IsValid(best) or not includeHidden then
        return best
    end

    for _, ent in ipairs(ents.FindInSphere(origin, AICompanion.PlayerPerception.GetPanicSenseRadius())) do
        if ent ~= companion and IsValid(ent) and AICompanion.PlayerPerception.IsHostile(companion, ent) then
            local dist = origin:Distance(ent:GetPos())
            if dist < bestDist then
                best = ent
                bestDist = dist
            end
        end
    end

    return best
end

function AICompanion.PlayerPerception.FindHostile(companion, classHint)
    classHint = string.lower(classHint or "")

    for _, entry in ipairs(AICompanion.PlayerPerception.ScanVisible(companion)) do
        if IsValid(entry.ent) and AICompanion.PlayerPerception.IsHostile(companion, entry.ent) then
            if classHint == "" then
                return entry.ent, entry.id
            end

            if string.find(string.lower(entry.class), classHint, 1, true)
            or string.find(string.lower(entry.label), classHint, 1, true) then
                return entry.ent, entry.id
            end
        end
    end

    return nil, nil
end

function AICompanion.PlayerPerception.GetLabel(ent)
    local kind = AICompanion.PlayerPerception.Classify(ent)
    if not kind then return "unknown" end

    if ent:IsPlayer() then
        return "player " .. ent:Nick()
    end

    if string.StartWith(kind, "weapon_") then
        return kind
    end

    if kind == "prop_physics" then
        return "prop " .. ModelShort(ent:GetModel())
    end

    return kind
end

function AICompanion.PlayerPerception.ScanVisible(companion)
    if not IsValid(companion) then return {} end

    local origin = companion:GetPos()
    local radius = AICompanion.Perception.GetRadius()
    local results = {}

    for _, ent in ipairs(ents.FindInSphere(origin, radius)) do
        if ent ~= companion and IsValid(ent) then
            local kind = AICompanion.PlayerPerception.Classify(ent)

            if kind and AICompanion.PlayerPerception.CanSee(companion, ent) then
                local hostile = AICompanion.PlayerPerception.IsHostile(companion, ent)

                table.insert(results, {
                    id = ent:EntIndex(),
                    label = AICompanion.PlayerPerception.GetLabel(ent),
                    kind = kind,
                    class = ent:GetClass(),
                    distance = math.floor(origin:Distance(ent:GetPos())),
                    hostile = hostile,
                    ent = ent
                })
            end
        end
    end

    table.sort(results, function(a, b)
        return a.distance < b.distance
    end)

    local maxEntries = GetConVar("ai_companion_perception_max"):GetInt()
    while #results > maxEntries do
        table.remove(results)
    end

    return results
end

function AICompanion.PlayerPerception.AddHeard(companion, text)
    companion.AICompanion_Heard = companion.AICompanion_Heard or {}

    table.insert(companion.AICompanion_Heard, {
        time = CurTime(),
        text = text
    })
end

function AICompanion.PlayerPerception.GetHeard(companion)
    local now = CurTime()
    local lines = {}
    companion.AICompanion_Heard = companion.AICompanion_Heard or {}

    for i = #companion.AICompanion_Heard, 1, -1 do
        local item = companion.AICompanion_Heard[i]
        if now - item.time > 5 then
            table.remove(companion.AICompanion_Heard, i)
        else
            table.insert(lines, 1, item.text)
        end
    end

    return lines
end

function AICompanion.PlayerPerception.FormatForPrompt(companion)
    local visible = AICompanion.PlayerPerception.ScanVisible(companion)
    local visibleLines = {}

    for _, entry in ipairs(visible) do
        local tag = entry.hostile and " [hostile]" or ""
        table.insert(
            visibleLines,
            entry.label .. tag .. " — " .. entry.distance .. " units (entity_" .. entry.id .. ")"
        )
    end

    local heard = AICompanion.PlayerPerception.GetHeard(companion)
    local heardLines = heard

    local out = "VISIBLE:\n"
    if #visibleLines == 0 then
        out = out .. "(nothing)\n"
    else
        out = out .. table.concat(visibleLines, "\n") .. "\n"
    end

    out = out .. "\nHEARD:\n"
    if #heardLines == 0 then
        out = out .. "(silence)\n"
    else
        out = out .. table.concat(heardLines, "\n") .. "\n"
    end

    return out
end

function AICompanion.PlayerPerception.GetEntity(id, companion)
    local ent = Entity(tonumber(id) or -1)
    if not IsValid(ent) or ent == companion then
        return nil
    end

    if not AICompanion.PlayerPerception.Classify(ent) then
        return nil
    end

    local radius = AICompanion.Perception.GetRadius() + 200
    if companion:GetPos():Distance(ent:GetPos()) > radius then
        return nil
    end

    return ent
end

hook.Add("EntityFireBullets", "AICompanion_HeardGunshots", function(ent, data)
    if not IsValid(ent) then return end

    for _, companion in pairs(AICompanion.NPC.Companions) do
        if IsValid(companion)
        and companion.AICompanion_Mode == "player"
        and companion:GetPos():Distance(data.Src) < 1500 then
            local dir = AICompanion.PlayerPerception.CardinalDirection(companion:GetPos(), data.Src)
            AICompanion.PlayerPerception.AddHeard(companion, "gunshot from " .. dir)
        end
    end
end)
