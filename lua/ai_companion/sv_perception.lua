AICompanion = AICompanion or {}
AICompanion.Perception = AICompanion.Perception or {}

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

function AICompanion.Perception.GetRadius()
    return GetConVar("ai_companion_perception_radius"):GetInt()
end

function AICompanion.Perception.Classify(ent)
    if not IsValid(ent) then return nil end

    if ent:IsPlayer() then
        return "player"
    end

    local class = ent:GetClass()

    if ent:IsNPC() then
        return class
    end

    if ent:IsWeapon() or string.StartWith(class, "weapon_") then
        return class
    end

    if class == "prop_physics" or class == "prop_physics_multiplayer" then
        return "prop_physics"
    end

    return nil
end

function AICompanion.Perception.Scan(companion)
    if not IsValid(companion) then return {} end

    local origin = companion:GetPos()
    local radius = AICompanion.Perception.GetRadius()
    local results = {}

    for _, ent in ipairs(ents.FindInSphere(origin, radius)) do
        if ent ~= companion and IsValid(ent) then
            local kind = AICompanion.Perception.Classify(ent)

            if kind then
                local entry = {
                    id = ent:EntIndex(),
                    kind = kind,
                    class = ent:GetClass(),
                    distance = math.floor(origin:Distance(ent:GetPos())),
                    ent = ent
                }

                if kind == "prop_physics" then
                    entry.model = ModelShort(ent:GetModel())
                end

                if ent:IsPlayer() then
                    entry.name = ent:Nick()
                end

                table.insert(results, entry)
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

function AICompanion.Perception.FormatEntry(entry)
    local line = "[id=" .. entry.id .. "] " .. entry.kind .. ": distance=" .. entry.distance

    if entry.model then
        line = line .. ", model=" .. entry.model
    end

    if entry.name then
        line = line .. ", name=" .. entry.name
    end

    return line
end

function AICompanion.Perception.FormatForPrompt(companion)
    local scan = AICompanion.Perception.Scan(companion)
    local lines = {}

    for _, entry in ipairs(scan) do
        table.insert(lines, AICompanion.Perception.FormatEntry(entry))
    end

    if #lines == 0 then
        return "Ближайшие объекты:\n(ничего в радиусе)"
    end

    return "Ближайшие объекты:\n" .. table.concat(lines, "\n")
end

function AICompanion.Perception.GetEntity(id, companion)
    local ent = Entity(tonumber(id) or -1)
    if not IsValid(ent) or ent == companion then
        return nil
    end

    if not AICompanion.Perception.Classify(ent) then
        return nil
    end

    local radius = AICompanion.Perception.GetRadius() + 200
    if companion:GetPos():Distance(ent:GetPos()) > radius then
        return nil
    end

    return ent
end
