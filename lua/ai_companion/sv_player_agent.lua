AICompanion = AICompanion or {}
AICompanion.PlayerAgent = AICompanion.PlayerAgent or {}

local function TrimText(text)
    return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

function AICompanion.PlayerAgent.BuildPrompt(ply, bot)
    local body = AICompanion.PlayerBody.FormatState(bot)
    local senses = AICompanion.PlayerPerception.FormatForPrompt(bot)
    local ownerName = IsValid(ply) and ply:Nick() or "player"

    return [[
Ты управляешь телом игрока в Garry's Mod.
Владелец-игрок: ]] .. ownerName .. [[.

]] .. body .. [[

]] .. senses .. [[

Доступные команды (одна на строку):
- SAY <текст>
- MOVE_TO entity_N
- LOOK_AT entity_N
- FOLLOW player
- USE
- SELECT_WEAPON weapon_shotgun
- ATTACK entity_N
- FLEE
- FLEE entity_N
- PANIC_FLEE
- PRIMARY_ATTACK
- RELOAD
- JUMP / CROUCH / STAND
- STOP

Бой:
- [hostile] во VISIBLE — враги (зомби, combine и т.д.)
- ATTACK entity_N — целиться и стрелять во врага, пока он жив
- Перед ATTACK выбери оружие: SELECT_WEAPON
- FLEE — убегать от ближайшего врага
- FLEE entity_N — убегать от конкретной угрозы
- PANIC_FLEE — режим паники: постоянно убегать от SCP/монстров и держаться рядом с игроком

Правила:
- "стреляй в зомби" -> SELECT_WEAPON + ATTACK entity_N
- "убей врага" -> ATTACK entity_N с [hostile]
- "убегаем" / "беги" / "ааа" -> PANIC_FLEE
- LOOK_AT сам по себе не стреляет и не подбирает предметы
- Подбор: MOVE_TO + USE + SELECT_WEAPON
- Отвечай только командами

Пример бой:
SAY Открываю огонь!
SELECT_WEAPON weapon_pistol
ATTACK entity_45

Пример паника:
SAY Ааа, бежим!
PANIC_FLEE
]]
end

function AICompanion.PlayerAgent.ParseActions(text)
    local actions = {}

    for line in string.gmatch(text or "", "[^\r\n]+") do
        line = TrimText(line)

        if line ~= "" then
            local sayText = string.match(line, "^[Ss][Aa][Yy]%s+(.+)$")
            local upper = string.upper(line)

            if sayText then
                table.insert(actions, { type = "SAY", text = TrimText(sayText) })
            else
                local moveEntity = string.match(upper, "^MOVE_TO ENTITY_(%d+)$")
                local moveX, moveY, moveZ = string.match(upper, "^MOVE_TO%s+([-%d%.]+)%s+([-%d%.]+)%s+([-%d%.]+)$")
                local lookEntity = string.match(upper, "^LOOK_AT ENTITY_(%d+)$")
                local lookX, lookY, lookZ = string.match(upper, "^LOOK_AT%s+([-%d%.]+)%s+([-%d%.]+)%s+([-%d%.]+)$")
                local followArg = string.match(upper, "^FOLLOW%s+(.+)$")
                local weaponClass = string.match(upper, "^SELECT_WEAPON%s+(%S+)$")
                local attackEntity = string.match(upper, "^ATTACK ENTITY_(%d+)$")
                local fleeEntity = string.match(upper, "^FLEE ENTITY_(%d+)$")
                    or string.match(upper, "^FLEE_FROM ENTITY_(%d+)$")
                    or string.match(upper, "^RUN_FROM ENTITY_(%d+)$")

                if moveEntity then
                    table.insert(actions, { type = "MOVE_TO", entity = tonumber(moveEntity) })
                elseif moveX then
                    table.insert(actions, {
                        type = "MOVE_TO",
                        x = tonumber(moveX),
                        y = tonumber(moveY),
                        z = tonumber(moveZ)
                    })
                elseif lookEntity then
                    table.insert(actions, { type = "LOOK_AT", entity = tonumber(lookEntity) })
                elseif lookX then
                    table.insert(actions, {
                        type = "LOOK_AT",
                        x = tonumber(lookX),
                        y = tonumber(lookY),
                        z = tonumber(lookZ)
                    })
                elseif followArg then
                    table.insert(actions, { type = "FOLLOW", target = string.lower(followArg) })
                elseif weaponClass then
                    table.insert(actions, { type = "SELECT_WEAPON", weapon = string.lower(weaponClass) })
                elseif attackEntity then
                    table.insert(actions, { type = "ATTACK", entity = tonumber(attackEntity) })
                elseif fleeEntity then
                    table.insert(actions, { type = "PANIC_FLEE", entity = tonumber(fleeEntity) })
                elseif upper == "PANIC_FLEE" or upper == "PANIC" then
                    table.insert(actions, { type = "PANIC_FLEE" })
                elseif upper == "FLEE" or upper == "RETREAT" or upper == "RUN_AWAY" then
                    table.insert(actions, { type = "PANIC_FLEE" })
                elseif upper == "USE" then
                    table.insert(actions, { type = "USE" })
                elseif upper == "PRIMARY_ATTACK" then
                    table.insert(actions, { type = "PRIMARY_ATTACK" })
                elseif upper == "RELOAD" then
                    table.insert(actions, { type = "RELOAD" })
                elseif upper == "JUMP" then
                    table.insert(actions, { type = "JUMP" })
                elseif upper == "CROUCH" then
                    table.insert(actions, { type = "CROUCH" })
                elseif upper == "STAND" then
                    table.insert(actions, { type = "STAND" })
                elseif upper == "STOP" then
                    table.insert(actions, { type = "STOP" })
                end
            end
        end
    end

    return actions
end

function AICompanion.PlayerAgent.BuildVisibleSay(bot)
    local parts = {}

    for _, entry in ipairs(AICompanion.PlayerPerception.ScanVisible(bot)) do
        local tag = entry.hostile and " [враг]" or ""
        table.insert(parts, entry.label .. tag .. " — " .. entry.distance .. " units")
    end

    if #parts == 0 then
        return "Ничего не вижу."
    end

    return "Вижу: " .. table.concat(parts, "; ")
end

function AICompanion.PlayerAgent.TryInstantCommand(bot, message)
    if not IsValid(bot) then return nil end

    local lower = string.lower(TrimText(message or ""))
    local actions = {}

    if string.find(lower, "иди ко мне", 1, true)
    or string.find(lower, "come to me", 1, true) then
        table.insert(actions, { type = "CALM" })
        table.insert(actions, { type = "SAY", text = "Иду к тебе." })
        table.insert(actions, { type = "FOLLOW", target = "player" })
        return actions
    end

    if string.find(lower, "успокойся", 1, true)
    or string.find(lower, "успоко", 1, true)
    or string.find(lower, "calm down", 1, true)
    or string.find(lower, "all clear", 1, true) then
        table.insert(actions, { type = "CALM" })
        table.insert(actions, { type = "SAY", text = "Ладно, успокаиваюсь..." })
        return actions
    end

    if string.find(lower, "иди за", 1, true)
    or string.find(lower, "за мной", 1, true)
    or string.find(lower, "следуй", 1, true)
    or string.find(lower, "follow me", 1, true)
    or string.find(lower, "come with me", 1, true) then
        local useNoclip = string.find(lower, "ноуклип", 1, true)
            or string.find(lower, "noclip", 1, true)

        table.insert(actions, { type = "CALM" })

        if useNoclip then
            table.insert(actions, { type = "NOCLIP", enabled = true, say = true })
        else
            table.insert(actions, { type = "SAY", text = "Иду за тобой." })
        end

        table.insert(actions, { type = "FOLLOW", target = "player" })
        return actions
    end

    if string.find(lower, "убег", 1, true)
    or string.find(lower, "бежим", 1, true)
    or string.find(lower, "беги", 1, true)
    or string.find(lower, "от монстр", 1, true)
    or string.find(lower, "от scp", 1, true)
    or string.find(lower, "panic", 1, true)
    or string.find(lower, "страш", 1, true)
    or string.find(lower, "ааа", 1, true)
    or string.find(lower, "aaa", 1, true)
    or string.find(lower, "retreat", 1, true)
    or string.find(lower, "flee", 1, true)
    or string.find(lower, "run away", 1, true) then
        table.insert(actions, {
            type = "SAY",
            text = AICompanion.PlayerBody.GetRandomPanicLine(
                AICompanion.PlayerPerception.FindNearestThreat(bot, true)
            )
        })
        table.insert(actions, { type = "PANIC_FLEE" })
        return actions
    end

    if string.find(lower, "что ты видишь", 1, true)
    or string.find(lower, "что видишь", 1, true)
    or string.find(lower, "what do you see", 1, true) then
        table.insert(actions, { type = "SAY", text = AICompanion.PlayerAgent.BuildVisibleSay(bot) })
        return actions
    end

    if lower == "стоп" or lower == "stop" or lower == "остановись" then
        table.insert(actions, { type = "SAY", text = "Остановился. Успокоился." })
        table.insert(actions, { type = "STOP" })
        return actions
    end

    if string.find(lower, "ноуклип", 1, true) or string.find(lower, "noclip", 1, true) then
        local enable = nil

        if string.find(lower, "выкл", 1, true)
        or string.find(lower, " off", 1, true)
        or string.find(lower, "off", 1, true) and not string.find(lower, "on", 1, true) then
            enable = false
        elseif string.find(lower, "вкл", 1, true) or string.find(lower, " on", 1, true) then
            enable = true
        end

        table.insert(actions, { type = "NOCLIP", enabled = enable, say = true })

        if enable ~= false and not IsValid(bot.AICompanion_FollowEnt) then
            table.insert(actions, { type = "FOLLOW", target = "player" })
        end

        return actions
    end

    actions = AICompanion.PlayerAgent.AugmentPickup(bot, message, actions)
    if #actions > 0 then
        return actions
    end

    actions = AICompanion.PlayerAgent.AugmentCombat(bot, message, actions)
    if #actions > 0 then
        local targetName = "врага"
        if string.find(lower, "зомби", 1, true) or string.find(lower, "zombie", 1, true) then
            targetName = "зомби"
        end

        table.insert(actions, 1, { type = "SAY", text = "Атакую " .. targetName .. "!" })
        return actions
    end

    return nil
end

function AICompanion.PlayerAgent.AugmentPickup(bot, message, actions)
    local lower = string.lower(message or "")
    local wantsPickup = string.find(lower, "возьми", 1, true)
        or string.find(lower, "подбери", 1, true)
        or string.find(lower, "pick up", 1, true)
        or string.find(lower, "pickup", 1, true)

    if not wantsPickup then
        return actions
    end

    local lookEntity = nil
    local moveEntity = nil
    local hasUse = false
    local hasSelect = false

    for _, action in ipairs(actions) do
        if action.type == "LOOK_AT" and action.entity then
            lookEntity = action.entity
        elseif action.type == "MOVE_TO" and action.entity then
            moveEntity = action.entity
        elseif action.type == "USE" then
            hasUse = true
        elseif action.type == "SELECT_WEAPON" then
            hasSelect = true
        end
    end

    local targetEntity = moveEntity or lookEntity
    local weaponClass = nil

    if not targetEntity and IsValid(bot) then
        targetEntity, weaponClass = AICompanion.PlayerPerception.FindPickupTarget(bot, message)
    end

    if not targetEntity then
        return actions
    end

    if not weaponClass and IsValid(bot) then
        for _, entry in ipairs(AICompanion.PlayerPerception.ScanVisible(bot)) do
            if entry.id == targetEntity then
                weaponClass = entry.class
                break
            end
        end
    end

    local augmented = {}
    for _, action in ipairs(actions) do
        if action.type ~= "LOOK_AT" then
            table.insert(augmented, action)
        end
    end

    if not moveEntity then
        table.insert(augmented, { type = "MOVE_TO", entity = targetEntity })
    end

    if not hasUse then
        table.insert(augmented, { type = "USE" })
    end

    if not hasSelect and weaponClass then
        table.insert(augmented, { type = "SELECT_WEAPON", weapon = string.lower(weaponClass) })
    end

    if #augmented == 0 or not moveEntity then
        table.insert(augmented, 1, { type = "SAY", text = "Беру " .. (weaponClass or "предмет") .. "." })
    end

    return augmented
end

function AICompanion.PlayerAgent.AugmentCombat(bot, message, actions)
    local lower = string.lower(message or "")
    local wantsFight = string.find(lower, "стреля", 1, true)
        or string.find(lower, "убей", 1, true)
        or string.find(lower, "атак", 1, true)
        or string.find(lower, " застрел", 1, true)
        or string.find(lower, "уничтож", 1, true)
        or string.find(lower, "shoot", 1, true)
        or string.find(lower, "kill", 1, true)
        or string.find(lower, "attack", 1, true)

    if not wantsFight then
        return actions
    end

    local hasAttack = false
    for _, action in ipairs(actions) do
        if action.type == "ATTACK" then
            hasAttack = true
            break
        end
    end

    if hasAttack then
        return actions
    end

    local classHint = ""
    if string.find(lower, "зомби", 1, true) or string.find(lower, "zombie", 1, true) then
        classHint = "zombie"
    elseif string.find(lower, "враг", 1, true) or string.find(lower, "enemy", 1, true) then
        classHint = ""
    end

    local _, targetId = AICompanion.PlayerPerception.FindHostile(bot, classHint)
    if not targetId then
        return actions
    end

    local augmented = {}
    for _, action in ipairs(actions) do
        table.insert(augmented, action)
    end

    local hasWeaponSelect = false
    for _, action in ipairs(augmented) do
        if action.type == "SELECT_WEAPON" then
            hasWeaponSelect = true
            break
        end
    end

    if not hasWeaponSelect then
        local bestWeapon = AICompanion.PlayerBody.GetBestWeaponClass(bot)

        if bestWeapon then
            table.insert(augmented, { type = "SELECT_WEAPON", weapon = string.lower(bestWeapon) })
        end
    end

    table.insert(augmented, { type = "LOOK_AT", entity = targetId })
    table.insert(augmented, { type = "ATTACK", entity = targetId })
    return augmented
end

function AICompanion.PlayerAgent.AugmentFlee(bot, message, actions)
    local lower = string.lower(message or "")
    local wantsFlee = string.find(lower, "убег", 1, true)
        or string.find(lower, "бежим", 1, true)
        or string.find(lower, "беги", 1, true)
        or string.find(lower, "отступ", 1, true)
        or string.find(lower, "panic", 1, true)
        or string.find(lower, "retreat", 1, true)
        or string.find(lower, "flee", 1, true)
        or string.find(lower, "run away", 1, true)
        or string.find(lower, "ааа", 1, true)

    if not wantsFlee then
        return actions
    end

    for _, action in ipairs(actions) do
        if action.type == "FLEE" or action.type == "PANIC_FLEE" or action.type == "ATTACK" then
            return actions
        end
    end

    local augmented = {}
    for _, action in ipairs(actions) do
        table.insert(augmented, action)
    end

    table.insert(augmented, { type = "PANIC_FLEE" })
    return augmented
end

function AICompanion.PlayerAgent.AugmentPlan(bot, message, actions)
    actions = AICompanion.PlayerAgent.AugmentPickup(bot, message, actions)

    local lower = string.lower(message or "")
    local wantsFlee = string.find(lower, "убег", 1, true)
        or string.find(lower, "бежим", 1, true)
        or string.find(lower, "беги", 1, true)
        or string.find(lower, "panic", 1, true)
        or string.find(lower, "retreat", 1, true)
        or string.find(lower, "flee", 1, true)
        or string.find(lower, "ааа", 1, true)

    if wantsFlee then
        actions = AICompanion.PlayerAgent.AugmentFlee(bot, message, actions)
    else
        actions = AICompanion.PlayerAgent.AugmentCombat(bot, message, actions)
    end

    return actions
end

function AICompanion.PlayerAgent.FormatPlan(actions, rawResponse)
    if #actions == 0 then
        return "AI не выбрал команды.\nОтвет:\n" .. rawResponse
    end

    local lines = {}
    for _, action in ipairs(actions) do
        table.insert(lines, AICompanion.PlayerBody.Describe(action))
    end

    return "План (player-body):\n- " .. table.concat(lines, "\n- ")
end

function AICompanion.PlayerAgent.RunActions(ply, bot, actions, sendResponse, sourceTag)
    AICompanion.PlayerBody.Enqueue(bot, ply, actions)

    local result = AICompanion.PlayerAgent.FormatPlan(actions, sourceTag or "local")

    if sendResponse then
        sendResponse(result)
    end
end

function AICompanion.PlayerAgent.HandleMessage(ply, message, sendResponse, options)
    options = options or {}

    local bot = AICompanion.NPC.GetCompanion(ply)
    if not IsValid(bot) or bot.AICompanion_Mode ~= "player" then
        if sendResponse then
            sendResponse("Сначала создайте player-компаньона: /spawncompanion player")
        end
        return
    end

    local instantActions = AICompanion.PlayerAgent.TryInstantCommand(bot, message)
    if instantActions and #instantActions > 0 then
        print("[AI Companion] Instant:", message)
        AICompanion.PlayerAgent.RunActions(ply, bot, instantActions, sendResponse, "instant")
        return
    end

    if ply.AICompanion_Busy then
        if options.source == "chat" then
            ply:ChatPrint("[Companion] Подожди, думаю...")
        elseif sendResponse then
            sendResponse("Компаньон ещё думает...")
        end
        return
    end

    ply.AICompanion_Busy = true

    AICompanion.Bridge.SendAgent(ply, message, AICompanion.PlayerAgent.BuildPrompt(ply, bot), function(rawResponse)
        ply.AICompanion_Busy = false

        print("[AI Companion] PlayerAgent:", rawResponse)

        local parsedActions = AICompanion.PlayerAgent.ParseActions(rawResponse)
        parsedActions = AICompanion.PlayerAgent.AugmentPlan(bot, message, parsedActions)

        if #parsedActions == 0 and TrimText(rawResponse) ~= "" then
            table.insert(parsedActions, { type = "SAY", text = TrimText(rawResponse) })
        end

        AICompanion.PlayerAgent.RunActions(ply, bot, parsedActions, sendResponse, rawResponse)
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
