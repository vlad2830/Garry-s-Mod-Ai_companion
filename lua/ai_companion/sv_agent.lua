AICompanion = AICompanion or {}
AICompanion.Agent = AICompanion.Agent or {}

local function TrimText(text)
    return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

function AICompanion.Agent.BuildPrompt(ply, companion)
    local pos = companion:GetPos()
    local playerDistance = AICompanion.NPC.GetDistance(companion, ply)
    local vision = AICompanion.Perception.FormatForPrompt(companion)
    local held = "ничего"

    if companion.AICompanion_Held then
        if companion.AICompanion_Held.type == "weapon" then
            held = "weapon:" .. companion.AICompanion_Held.class
        elseif companion.AICompanion_Held.type == "prop" then
            held = "prop"
        end
    end

    return [[
Ты управляешь персонажем в Garry's Mod.

Твоя позиция: x=]] .. math.floor(pos.x) .. [[ y=]] .. math.floor(pos.y) .. [[ z=]] .. math.floor(pos.z) .. [[
Игрок на расстоянии ]] .. playerDistance .. [[ units.
В руках: ]] .. held .. [[

]] .. vision .. [[

Доступные действия (одна команда на строку):
- SAY <текст>
- FOLLOW_PLAYER
- STOP
- GOTO <x> <y> <z>
- GOTO_ENTITY <id>
- ATTACK <id>
- LOOK_AT <id>
- LOOK_AT <x> <y> <z>
- PICKUP <id>
- DROP

Правила:
- Используй id из списка объектов.
- Если игрок спрашивает "что видишь" — ответь через SAY, опираясь на список объектов.
- Если просят идти за игроком — FOLLOW_PLAYER.
- Если просят взять предмет — GOTO_ENTITY или GOTO, потом PICKUP.
- Если просят атаковать — ATTACK с id цели.
- Для сложных задач выстраивай цепочку команд сверху вниз.
- Отвечай только командами, без пояснений.

Пример:
SAY Вижу зомби и SMG.
GOTO_ENTITY 102
PICKUP 102
ATTACK 45
]]
end

function AICompanion.Agent.ParseActions(text)
    local actions = {}

    for line in string.gmatch(text or "", "[^\r\n]+") do
        line = TrimText(line)

        if line ~= "" then
            local sayText = string.match(line, "^[Ss][Aa][Yy]%s+(.+)$")
            local upper = string.upper(line)
            local gotoX, gotoY, gotoZ = string.match(upper, "^GOTO%s+([-%d%.]+)%s+([-%d%.]+)%s+([-%d%.]+)$")
            local gotoEnt = string.match(upper, "^GOTO_ENTITY%s+(%d+)$")
            local attackId = string.match(upper, "^ATTACK%s+(%d+)$")
            local pickupId = string.match(upper, "^PICKUP%s+(%d+)$")
            local lookId = string.match(upper, "^LOOK_AT%s+(%d+)$")
            local lookX, lookY, lookZ = string.match(upper, "^LOOK_AT%s+([-%d%.]+)%s+([-%d%.]+)%s+([-%d%.]+)$")

            if sayText then
                table.insert(actions, { type = "SAY", text = TrimText(sayText) })
            elseif gotoX then
                table.insert(actions, {
                    type = "GOTO",
                    x = tonumber(gotoX),
                    y = tonumber(gotoY),
                    z = tonumber(gotoZ)
                })
            elseif gotoEnt then
                table.insert(actions, { type = "GOTO_ENTITY", id = tonumber(gotoEnt) })
            elseif attackId then
                table.insert(actions, { type = "ATTACK", id = tonumber(attackId) })
            elseif pickupId then
                table.insert(actions, { type = "PICKUP", id = tonumber(pickupId) })
            elseif lookId then
                table.insert(actions, { type = "LOOK_AT", id = tonumber(lookId) })
            elseif lookX then
                table.insert(actions, {
                    type = "LOOK_AT",
                    x = tonumber(lookX),
                    y = tonumber(lookY),
                    z = tonumber(lookZ)
                })
            elseif upper == "FOLLOW_PLAYER" then
                table.insert(actions, { type = "FOLLOW_PLAYER" })
            elseif upper == "STOP" then
                table.insert(actions, { type = "STOP" })
            elseif upper == "DROP" then
                table.insert(actions, { type = "DROP" })
            end
        end
    end

    return actions
end

function AICompanion.Agent.FormatPlan(actions, rawResponse)
    if #actions == 0 then
        return "AI не выбрал команды.\nОтвет:\n" .. rawResponse
    end

    local lines = {}
    for _, action in ipairs(actions) do
        table.insert(lines, AICompanion.Actions.Describe(action))
    end

    return "План:\n- " .. table.concat(lines, "\n- ")
end

function AICompanion.Agent.HandleMessage(ply, message, sendResponse, options)
    options = options or {}

    local companion = AICompanion.NPC.GetCompanion(ply)
    if not IsValid(companion) then
        if sendResponse then
            sendResponse("Сначала создайте компаньона: /spawncompanion player")
        end
        return
    end

    if companion.AICompanion_Mode == "player" then
        AICompanion.PlayerAgent.HandleMessage(ply, message, sendResponse, options)
        return
    end

    if ply.AICompanion_Busy then
        if sendResponse and options.source ~= "chat" then
            sendResponse("Компаньон ещё думает...")
        end
        return
    end

    ply.AICompanion_Busy = true
    companion.AICompanion_ActionLog = {}

    local systemPrompt = AICompanion.Agent.BuildPrompt(ply, companion)

    AICompanion.Bridge.SendAgent(ply, message, systemPrompt, function(rawResponse)
        ply.AICompanion_Busy = false

        print("[AI Companion] Agent:", rawResponse)

        local parsedActions = AICompanion.Agent.ParseActions(rawResponse)
        AICompanion.Actions.Enqueue(companion, ply, parsedActions)

        local result = AICompanion.Agent.FormatPlan(parsedActions, rawResponse)

        if sendResponse then
            if options.source == "chat" then
                if #parsedActions == 0 then
                    ply:ChatPrint("[Companion AI] " .. result)
                end
            else
                sendResponse(result)
            end
        end
    end, function(errorText)
        ply.AICompanion_Busy = false

        if sendResponse then
            if options.source == "chat" then
                ply:ChatPrint("[Companion AI] " .. errorText)
            else
                sendResponse(errorText)
            end
        end
    end)
end

function AICompanion.Agent.TryListenChat(ply, text)
    if GetConVar("ai_companion_chat_listen"):GetInt() == 0 then
        return false
    end

    local trimmed = TrimText(text)
    if trimmed == "" then
        return false
    end

    if string.sub(trimmed, 1, 1) == "/" or string.sub(trimmed, 1, 1) == "!" then
        return false
    end

    local companion = AICompanion.NPC.GetCompanion(ply)
    if not IsValid(companion) then
        return false
    end

    local radius = GetConVar("ai_companion_chat_radius"):GetFloat()
    if companion:GetPos():Distance(ply:GetPos()) > radius then
        return false
    end

    if companion.AICompanion_Mode == "player" then
        local instantActions = AICompanion.PlayerAgent.TryInstantCommand(companion, trimmed)
        if instantActions and #instantActions > 0 then
            AICompanion.PlayerBody.Enqueue(companion, ply, instantActions)
            return true
        end
    end

    ply.AICompanion_NextChat = ply.AICompanion_NextChat or 0
    local cooldown = GetConVar("ai_companion_chat_cooldown"):GetFloat()
    if CurTime() < ply.AICompanion_NextChat then
        return false
    end

    ply.AICompanion_NextChat = CurTime() + cooldown

    AICompanion.Agent.HandleMessage(ply, trimmed, nil, { source = "chat" })
    return true
end
