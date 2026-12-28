AICompanion = AICompanion or {}
AICompanion.Bridge = AICompanion.Bridge or {}

local BRIDGE_DIR = "ai_companion"
local BRIDGE_POLL = 0.5
local BRIDGE_TIMEOUT = 120

function AICompanion.Bridge.Cleanup(reqId)
    file.Delete(BRIDGE_DIR .. "/pending_" .. reqId .. ".json")
    file.Delete(BRIDGE_DIR .. "/response_" .. reqId .. ".json")
    file.Delete(BRIDGE_DIR .. "/error_" .. reqId .. ".txt")
end

function AICompanion.Bridge.ParseResponse(body)
    local data = util.JSONToTable(body)
    if not data then
        return nil, "Не удалось прочитать ответ LM Studio."
    end

    if not data.choices
    or not data.choices[1]
    or not data.choices[1].message then
        return nil, "LM Studio вернул неожиданный ответ."
    end

    return data.choices[1].message.content or "...", nil
end

function AICompanion.Bridge.Request(ply, requestBody, onSuccess, onError)
    if not IsValid(ply) then return end

    local reqId = tostring(math.floor(CurTime() * 1000))
        .. "_" .. ply:EntIndex()
        .. "_" .. math.random(1000, 9999)

    file.CreateDir(BRIDGE_DIR)
    file.Write(BRIDGE_DIR .. "/pending_" .. reqId .. ".json", util.TableToJSON(requestBody))

    local started = CurTime()
    local timerName = "AICompanion_Wait_" .. reqId

    timer.Create(timerName, BRIDGE_POLL, 0, function()
        if not IsValid(ply) then
            timer.Remove(timerName)
            AICompanion.Bridge.Cleanup(reqId)
            return
        end

        local errorText = file.Read(BRIDGE_DIR .. "/error_" .. reqId .. ".txt", "DATA")
        if errorText then
            timer.Remove(timerName)
            AICompanion.Bridge.Cleanup(reqId)
            onError("Ошибка LM Studio: " .. errorText)
            return
        end

        local responseBody = file.Read(BRIDGE_DIR .. "/response_" .. reqId .. ".json", "DATA")
        if responseBody then
            timer.Remove(timerName)

            local answer, parseError = AICompanion.Bridge.ParseResponse(responseBody)
            AICompanion.Bridge.Cleanup(reqId)

            if parseError then
                onError(parseError)
                return
            end

            onSuccess(answer)
            return
        end

        if CurTime() - started >= BRIDGE_TIMEOUT then
            timer.Remove(timerName)
            AICompanion.Bridge.Cleanup(reqId)
            onError("Таймаут. Запустите start_bridge.bat и проверьте LM Studio на порту 1234.")
        end
    end)
end

function AICompanion.Bridge.SendChat(ply, message, systemPrompt, onSuccess, onError)
    local aiModel = GetConVar("ai_companion_model"):GetString()

    AICompanion.Bridge.Request(ply, {
        model = aiModel,
        messages = {
            {
                role = "system",
                content = systemPrompt
            },
            {
                role = "user",
                content = message
            }
        },
        temperature = 0.7,
        max_tokens = 300,
        stream = false
    }, onSuccess, onError)
end

function AICompanion.Bridge.SendAgent(ply, message, systemPrompt, onSuccess, onError)
    local aiModel = GetConVar("ai_companion_model"):GetString()

    AICompanion.Bridge.Request(ply, {
        model = aiModel,
        messages = {
            {
                role = "system",
                content = systemPrompt
            },
            {
                role = "user",
                content = message
            }
        },
        temperature = 0.2,
        max_tokens = 400,
        stream = false
    }, onSuccess, onError)
end
