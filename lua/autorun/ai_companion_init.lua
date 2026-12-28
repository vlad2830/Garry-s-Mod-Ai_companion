AICompanion = AICompanion or {}

if SERVER then
    util.AddNetworkString("AICompanion_OpenMenu")
    util.AddNetworkString("AICompanion_SendMessage")
    util.AddNetworkString("AICompanion_Response")

    print("[AI Companion] Server loaded.")
end

if CLIENT then
    print("[AI Companion] Client loaded.")
end
