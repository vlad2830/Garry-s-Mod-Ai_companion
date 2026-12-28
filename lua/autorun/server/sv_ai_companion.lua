CreateConVar("ai_companion_model", "qwen2.5-7b-instruct-1m", FCVAR_ARCHIVE, "LM Studio model name")
CreateConVar("ai_companion_chat_listen", "1", FCVAR_ARCHIVE, "Listen to player chat for companion commands")
CreateConVar("ai_companion_chat_radius", "1000", FCVAR_ARCHIVE, "Chat listen radius")
CreateConVar("ai_companion_chat_cooldown", "3", FCVAR_ARCHIVE, "Seconds between chat-triggered AI calls")
CreateConVar("ai_companion_perception_radius", "800", FCVAR_ARCHIVE, "Companion vision radius")
CreateConVar("ai_companion_perception_max", "20", FCVAR_ARCHIVE, "Max objects in vision list")
CreateConVar("ai_companion_noclip_speed", "900", FCVAR_ARCHIVE, "Companion noclip fly speed")
CreateConVar("ai_companion_noclip_dist", "90", FCVAR_ARCHIVE, "Stop distance in noclip follow mode")
CreateConVar("ai_companion_panic_sense", "550", FCVAR_ARCHIVE, "Sense nearby threats while panic fleeing (no line of sight)")
CreateConVar("ai_companion_panic_safe", "900", FCVAR_ARCHIVE, "Threat distance to calm down in panic mode")
CreateConVar("ai_companion_panic_noclip", "1", FCVAR_ARCHIVE, "Auto noclip when stuck during panic flee")
CreateConVar("ai_companion_bot_name", "Валера джонсон", FCVAR_ARCHIVE, "Companion bot display name")

include("ai_companion/sv_bridge.lua")
include("ai_companion/sv_perception.lua")
include("ai_companion/sv_actions.lua")
include("ai_companion/sv_npc.lua")
include("ai_companion/sv_player_perception.lua")
include("ai_companion/sv_playerbody.lua")
include("ai_companion/sv_player_agent.lua")
include("ai_companion/sv_agent.lua")

local function TrimText(text)
    return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

local function SendResponse(ply, text)
    if not IsValid(ply) then return end

    net.Start("AICompanion_Response")
        net.WriteString(text)
    net.Send(ply)
end

local function OpenMenuForPlayer(ply)
    if not IsValid(ply) then return end

    net.Start("AICompanion_OpenMenu")
    net.Send(ply)
end

local function SpawnCompanion(ply, mode)
    mode = string.lower(TrimText(mode or "player"))

    if mode == "npc" then
        AICompanion.NPC.Spawn(ply)
        return
    end

    AICompanion.PlayerBody.Spawn(ply)
end

local function HandleChatCommand(ply, text)
    local trimmed = TrimText(text)
    local lower = string.lower(trimmed)

    if lower == "/aimenu" or lower == "!aimenu" or lower == "aimenu" then
        OpenMenuForPlayer(ply)
        return true
    end

    if lower == "/despawncompanion" then
        AICompanion.NPC.Despawn(ply)
        return true
    end

    if lower == "/panic" or lower == "/companion_panic" then
        local bot = AICompanion.NPC.GetCompanion(ply)
        if IsValid(bot) and bot.AICompanion_Mode == "player" then
            AICompanion.PlayerBody.Enqueue(bot, ply, {
                { type = "SAY", text = "Ааа, бежим!" },
                { type = "PANIC_FLEE" }
            })
            ply:ChatPrint("[AI Companion] Режим паники включён.")
        else
            ply:ChatPrint("[AI Companion] Сначала создайте player-бота: /spawncompanion player")
        end
        return true
    end

    if lower == "/noclip" or lower == "/companion_noclip" then
        local bot = AICompanion.NPC.GetCompanion(ply)
        if IsValid(bot) and bot.AICompanion_Mode == "player" then
            AICompanion.PlayerBody.SetNoclip(bot, nil)
            local state = bot.AICompanion_Noclip and "включён" or "выключен"
            ply:ChatPrint("[AI Companion] Noclip " .. state .. ".")
        else
            ply:ChatPrint("[AI Companion] Сначала создайте player-бота: /spawncompanion player")
        end
        return true
    end

    local spawnMode = string.match(lower, "^/spawncompanion%s+(%S+)$")
        or string.match(lower, "^/spawn_aicompanion%s+(%S+)$")

    if lower == "/spawncompanion"
    or lower == "/spawn_aicompanion"
    or lower == "/spawnplayercompanion" then
        SpawnCompanion(ply, "player")
        return true
    end

    if spawnMode then
        SpawnCompanion(ply, spawnMode)
        return true
    end

    return false
end

local function HandleSimpleChat(ply, message)
    AICompanion.Bridge.SendChat(ply, message, [[
Ты AI-компаньон внутри игры Garry's Mod.

Общайся с игроком естественно.
Отвечай кратко.
Ты находишься внутри игрового мира.
]], function(answer)
        print("[AI Companion] AI:", answer)
        SendResponse(ply, answer)
    end, function(errorText)
        SendResponse(ply, errorText)
    end)
end

hook.Add("PlayerSay", "AICompanion_ChatCommand", function(ply, text)
    if HandleChatCommand(ply, text) then
        return ""
    end

    AICompanion.Agent.TryListenChat(ply, text)
end)

concommand.Add("spawn_aicompanion", function(ply, _, args)
    if not IsValid(ply) then return end
    SpawnCompanion(ply, args[1] or "player")
end)

concommand.Add("spawn_playercompanion", function(ply)
    if not IsValid(ply) then return end
    SpawnCompanion(ply, "player")
end)

concommand.Add("despawn_aicompanion", function(ply)
    if not IsValid(ply) then return end
    AICompanion.NPC.Despawn(ply)
end)

hook.Add("Initialize", "AICompanion_LogSettings", function()
    print("[AI Companion] Bridge mode enabled.")
    print("[AI Companion] Model: " .. GetConVar("ai_companion_model"):GetString())
    print("[AI Companion] Modes: /spawncompanion player | /spawncompanion npc")
    print("[AI Companion] Run start_bridge.bat before using AI.")
end)

net.Receive("AICompanion_SendMessage", function(len, ply)
    local message = TrimText(net.ReadString())
    if message == "" then return end

    print("[AI Companion] " .. ply:Nick() .. " (menu): " .. message)

    if IsValid(AICompanion.NPC.GetCompanion(ply)) then
        AICompanion.Agent.HandleMessage(ply, message, function(response)
            SendResponse(ply, response)
        end, { source = "menu" })
        return
    end

    HandleSimpleChat(ply, message)
end)
