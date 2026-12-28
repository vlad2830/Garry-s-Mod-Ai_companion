local frame
local chatLog
local input

local function TrimText(text)
    return (string.gsub(text or "", "^%s*(.-)%s*$", "%1"))
end

local function IsAIMenuCommand(text)
    local cmd = string.lower(TrimText(text))
    return cmd == "/aimenu" or cmd == "!aimenu" or cmd == "aimenu"
end

local function OpenAIMenu()
    if IsValid(frame) then
        frame:Remove()
    end

    frame = vgui.Create("DFrame")
    if not IsValid(frame) then
        chat.AddText(Color(255, 80, 80), "[AI Companion] ", color_white, "Не удалось создать окно меню.")
        return
    end

    frame:SetSize(650, 500)
    frame:Center()
    frame:SetTitle("AI Companion")
    frame:MakePopup()
    frame:SetVisible(true)

    chatLog = vgui.Create("RichText", frame)
    chatLog:Dock(FILL)
    chatLog:DockMargin(10, 10, 10, 10)
    chatLog:AppendText("AI Companion готов.\n")
    chatLog:AppendText("1) /spawncompanion player — player-бот\n")
    chatLog:AppendText("2) /spawncompanion npc — старый NPC\n")
    chatLog:AppendText("3) Пишите в чат или здесь\n")
    chatLog:AppendText("4) /noclip или «ноуклип» — полёт к игроку\n")
    chatLog:AppendText("5) /panic или «убегаем» — режим паники от монстров\n")

    function chatLog:PerformLayout()
        self:SetFontInternal("DermaDefault")
    end

    local bottom = vgui.Create("DPanel", frame)
    bottom:Dock(BOTTOM)
    bottom:SetTall(45)

    input = vgui.Create("DTextEntry", bottom)
    input:Dock(FILL)
    input:DockMargin(5, 5, 5, 5)

    local send = vgui.Create("DButton", bottom)
    send:Dock(RIGHT)
    send:SetWide(100)
    send:SetText("Отправить")

    local function SendMessage()
        if not IsValid(input) or not IsValid(chatLog) then return end

        local text = TrimText(input:GetValue())
        if text == "" then return end

        chatLog:AppendText("\nВы: " .. text .. "\n")

        net.Start("AICompanion_SendMessage")
            net.WriteString(text)
        net.SendToServer()

        input:SetText("")
        input:RequestFocus()
    end

    send.DoClick = SendMessage
    input.OnEnter = SendMessage
end

net.Receive("AICompanion_OpenMenu", OpenAIMenu)

concommand.Add("aimenu", function()
    OpenAIMenu()
end)

hook.Add("OnPlayerChat", "AICompanion_ChatCommand", function(ply, text)
    if ply ~= LocalPlayer() then return end
    if not IsAIMenuCommand(text) then return end

    OpenAIMenu()
    return true
end)

hook.Add("InitPostEntity", "AICompanion_Help", function()
    chat.AddText(
        Color(100, 200, 255),
        "[AI Companion] ",
        color_white,
        "Команды: /spawncompanion player, /aimenu. Запустите start_bridge.bat."
    )
end)

net.Receive("AICompanion_Response", function()
    local text = net.ReadString()
    if not IsValid(chatLog) then return end

    chatLog:AppendText("\nAI: " .. text .. "\n")
end)

hook.Add("ShouldDrawPlayerInfo", "AICompanion_HideBotTag", function(ply)
    if ply:GetNWString("AICompanion_DisplayName", "") ~= "" then
        return false
    end
end)
