-- Kovak HUB v19 - ui
-- Interface WindUI com tema próprio, painel de key nativo do WindUI, HUD com FPS/ping/status
-- e abas: Início, Combate, Trashcan, Techs, Troll, Movimento, Visual, Executor,
-- Calibração, Conta, Discord. TODA seção usa K.canUseUI (exibição); as permissões reais
-- (troll, executor) são impostas nos módulos com K.canUse.
-- A API do WindUI usada aqui foi conferida contra o main.lua da release atual (nomes de
-- opções e métodos), mas não foi executada no Roblox.

local K = shared.Kovak
local mods = K.mods
local CFG = K.CFG
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("RunService")

if K.UI and K.UI.destroy then pcall(K.UI.destroy) end

local WINDUI_URL = "https://github.com/Footagesus/WindUI/releases/latest/download/main.lua"
local okLoad, WindUI = pcall(function()
    return loadstring(game:HttpGet(WINDUI_URL))()
end)
if not okLoad or type(WindUI) ~= "table" then
    K.notify("Kovak HUB", "Falha ao carregar o WindUI: " .. tostring(WindUI), 8)
    K.log("WindUI não carregou: " .. tostring(WindUI))
    return
end
K.WindUI = WindUI

local function hex(h) return Color3.fromHex(h) end
local VIOLET, CYAN, GREEN = hex("#8b5cf6"), hex("#22d3ee"), hex("#22d3a6")

WindUI:AddTheme({
    Name = "Kovak",
    Accent = hex("#2a1b4d"),
    Dialog = hex("#171126"),
    Outline = hex("#c4b5fd"),
    Text = hex("#f5f2ff"),
    Placeholder = hex("#8f86ad"),
    Background = hex("#0e0a1a"),
    Button = hex("#7c3aed"),
    Icon = hex("#c4b5fd"),
    Toggle = GREEN,
    Slider = VIOLET,
    Checkbox = VIOLET,
    Primary = VIOLET,
    SliderIcon = hex("#a78bfa"),
    PanelBackground = hex("#ffffff"),
    PanelBackgroundTransparency = 0.95,
    LabelBackground = hex("#000000"),
    LabelBackgroundTransparency = 0.75,
    ElementBackground = hex("#1b1530"),
    ElementBackgroundTransparency = 0,
})

-- ===================== Janela (com painel de key do WindUI) =====================
-- CreateWindow bloqueia até a key ser validada. A key vale pela tabela K.CLASS_KEYS;
-- se já existe classe salva (KovakHUB_Key.txt), o painel nem aparece.

local keySystem
if not K.KEY_CLASS then
    keySystem = {
        Title = "Kovak HUB • Key",
        Note = "Cole sua key para entrar. Sem key? Toque em Get key para copiar o convite do Discord.",
        URL = K.DISCORD_INVITE,
        SaveKey = false,
        KeyValidator = function(key)
            return K.setKey(tostring(key or "")) ~= nil
        end,
    }
end

local cam = workspace.CurrentCamera
local vp = cam and cam.ViewportSize or Vector2.new(800, 450)
local width = math.clamp(vp.X - 60, 380, 640)
local height = math.clamp(vp.Y - 70, 260, 470)
local sidebar = (UIS.TouchEnabled and not UIS.KeyboardEnabled) and 150 or 190

local Window = WindUI:CreateWindow({
    Title = "Kovak HUB",
    Icon = "crown",
    Author = "The Strongest Battlegrounds • " .. K.VERSION,
    Folder = "KovakHUB",
    Size = UDim2.fromOffset(width, height),
    Theme = "Kovak",
    Transparent = true,
    SideBarWidth = sidebar,
    ScrollBarEnabled = true,
    User = {Enabled = true, Anonymous = false},
    OpenButton = {
        Title = "Kovak",
        Icon = "crown",
        CornerRadius = UDim.new(1, 0),
        StrokeThickness = 2,
        Draggable = true,
        OnlyMobile = false,
        Enabled = true,
        Color = ColorSequence.new(VIOLET, CYAN),
    },
    KeySystem = keySystem,
})
if not Window then
    K.log("WindUI não criou a janela (já existe uma aberta?).")
    return
end
if not K.KEY_CLASS then
    K.log("Key não validada: UI cancelada.")
    return
end

pcall(function() Window:SetToggleKey(Enum.KeyCode.RightShift) end)
pcall(function() Window:Tag({Title = K.VERSION, Color = VIOLET}) end)

-- Agora que a classe é conhecida: liga o broadcast do Sukuna (EXECUTOR) e anuncia o tier
if mods.sukuna and mods.sukuna.init then mods.sukuna.init() end
K.broadcastTier()

-- ===================== Utilidades =====================

local statusHandlers = {}
local slotHandlers = {}
local animHandlers = {}
local hudConn
local hudGui
local uiToggles = {}

local function copyDiscord()
    if K.copyText(K.DISCORD_INVITE) then
        K.notify("Kovak", "Discord copiado.", 3)
    else
        K.notify("Kovak", "Sem setclipboard no executor. Link: " .. K.DISCORD_INVITE, 8)
    end
end

local function callModule(mod, fnName, ...)
    local f = mod and mod[fnName]
    if f then
        local ok, err = pcall(f, ...)
        if not ok then K.log(fnName .. ": " .. tostring(err)) end
    else
        K.log("função ausente: " .. tostring(fnName))
    end
end

local function addToggle(section, title, cfgKey, mod, name, desc, icon)
    local t = section:Toggle({
        Title = title, Desc = desc, Icon = icon, Value = false,
        Callback = function(v)
            CFG[cfgKey] = v
            if v then callModule(mod, "start" .. name) else callModule(mod, "stop" .. name) end
        end,
    })
    uiToggles[cfgKey] = t
    return t
end

-- Toggle com função própria fn(v)
local function plainToggle(section, title, cfgKey, fn, desc, icon, default)
    local t = section:Toggle({
        Title = title, Desc = desc, Icon = icon, Value = default or false,
        Callback = function(v)
            if cfgKey then CFG[cfgKey] = v end
            local ok, err = pcall(fn, v)
            if not ok then K.log(title .. ": " .. tostring(err)) end
        end,
    })
    if cfgKey then uiToggles[cfgKey] = t end
    return t
end

local function addSlider(section, title, cfgKey, min, max, step, apply)
    section:Slider({
        Title = title, Step = step,
        Value = {Min = min, Max = max, Default = CFG[cfgKey]},
        Callback = function(v)
            CFG[cfgKey] = v
            if apply then apply() end
        end,
    })
end

local function addPctSlider(section, title, cfgKey, minPct, maxPct)
    section:Slider({
        Title = title, Step = 1,
        Value = {Min = minPct, Max = maxPct, Default = math.floor(CFG[cfgKey] * 100 + 0.5)},
        Callback = function(v) CFG[cfgKey] = v / 100 end,
    })
end

local function setDesc(obj, text)
    pcall(function() obj:SetDesc(text) end)
end

local function lockedSection(tab, title, tierLabel)
    local sec = tab:Section({Title = "🔒 " .. title .. " bloqueado", Opened = true})
    sec:Paragraph({Title = "Disponível em " .. tierLabel, Desc = "Entre no Discord: " .. K.DISCORD_INVITE})
    sec:Button({Title = "Copiar Discord", Icon = "copy", Callback = copyDiscord})
    return sec
end

local function playerNames()
    local out = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= K.LP then table.insert(out, p.Name) end
    end
    if #out == 0 then out = {"(ninguém)"} end
    return out
end

local function confirm(title, content, onYes)
    local ok = pcall(function()
        Window:Dialog({
            Title = title, Content = content,
            Buttons = {
                {Title = "Confirmar", Variant = "Primary", Callback = onYes},
                {Title = "Cancelar", Variant = "Tertiary"},
            },
        })
    end)
    if not ok then onYes() end
end

local function stopEverything()
    for _, name in ipairs({"combat", "movement", "techs", "troll", "executor", "sukuna"}) do
        local m = mods[name]
        if m and m.stopAll then pcall(m.stopAll) end
    end
    for _, t in pairs(uiToggles) do
        pcall(function() t:Set(false) end)
    end
    K.setStatus("")
    K.notify("Kovak", "Tudo parado.", 3)
end

-- ===================== HUD (classe, FPS, ping, status) =====================

hudGui = Instance.new("ScreenGui")
hudGui.Name = "KovakHUD"
hudGui.ResetOnSpawn = false
hudGui.Parent = K.getGuiParent()

local hudClassLabel, hudStatsLabel, hudStatusLabel
do
    local class = K.getUIClass()
    local color = K.ClassColors[class] or Color3.new(1, 1, 1)
    local frame = K.createFrame(hudGui, {
        Size = UDim2.fromOffset(280, 66),
        Position = UDim2.new(1, -290, 0, 10),
        BackgroundColor3 = Color3.fromRGB(16, 12, 28),
        BackgroundTransparency = 0.15,
    })
    Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Thickness = 1.5
    stroke.Parent = frame
    local text = "Kovak • " .. tostring(class)
    if K.SIMULATED_CLASS then text = text .. " (preview)" end
    local avatar = Instance.new("ImageLabel")
    avatar.Size = UDim2.fromOffset(50, 50)
    avatar.Position = UDim2.fromOffset(8, 8)
    avatar.BackgroundColor3 = Color3.fromRGB(30, 22, 52)
    avatar.BorderSizePixel = 0
    avatar.Parent = frame
    Instance.new("UICorner", avatar).CornerRadius = UDim.new(1, 0)
    local avStroke = Instance.new("UIStroke")
    avStroke.Color = color
    avStroke.Thickness = 2
    avStroke.Parent = avatar
    task.spawn(function()
        local okT, img = pcall(function()
            return Players:GetUserThumbnailAsync(K.LP.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        end)
        if okT and img then avatar.Image = img end
    end)
    hudClassLabel = K.createLabel(frame, {
        Size = UDim2.new(1, -70, 0, 20), Position = UDim2.fromOffset(66, 4), Text = K.LP.DisplayName .. " • " .. tostring(class) .. (K.SIMULATED_CLASS and " (preview)" or ""),
        Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = color,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    })
    hudStatsLabel = K.createLabel(frame, {
        Size = UDim2.new(1, -70, 0, 14), Position = UDim2.fromOffset(66, 25), Text = "",
        TextSize = 11, TextColor3 = Color3.fromRGB(170, 160, 200),
        TextXAlignment = Enum.TextXAlignment.Left,
    })
    hudStatusLabel = K.createLabel(frame, {
        Size = UDim2.new(1, -70, 0, 16), Position = UDim2.fromOffset(66, 42), Text = "pronto",
        TextSize = 12, TextColor3 = Color3.fromRGB(34, 211, 166),
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    })
end

local hudAcc = 0
hudConn = RS.Heartbeat:Connect(function(dt)
    hudAcc = hudAcc + dt
    if hudAcc < 0.5 then return end
    hudAcc = 0
    hudStatsLabel.Text = string.format("%d FPS • %d ms", math.floor(K.getFPS()), math.floor(K.getPing()))
end)

local function onStatus(text)
    hudStatusLabel.Text = (text ~= "" and text) or "pronto"
end
K.on("STATUS", onStatus)
table.insert(statusHandlers, onStatus)

-- ===================== Início =====================

local Home = Window:Tab({Title = "Início", Icon = "house"})
do
    local hs = Home:Section({Title = "Painel", Opened = true})
    hs:Paragraph({
        Title = "Classe: " .. tostring(K.getUIClass()),
        Desc = "Bem-vindo, " .. K.LP.DisplayName .. ". Comece pela aba Calibração: grave M1, Block e Dash uma vez, e as funções passam a funcionar também no celular.",
    })
    local statusPara = hs:Paragraph({Title = "Status ao vivo", Desc = "Tudo parado."})
    local function homeStatus(text)
        setDesc(statusPara, (text ~= "" and text) or "Tudo parado.")
    end
    K.on("STATUS", homeStatus)
    table.insert(statusHandlers, homeStatus)

    local act = Home:Section({Title = "Ações rápidas", Opened = true})
    act:Button({Title = "Parar tudo", Icon = "circle-stop", Callback = stopEverything})
    act:Button({Title = "Salvar configurações", Icon = "save", Callback = function()
        K.notify("Kovak", K.saveConfig() and "Config salva." or "Falha ao salvar (writefile).", 3)
    end})
    act:Button({Title = "Copiar Discord", Icon = "copy", Callback = copyDiscord})
    act:Button({Title = "O que falta calibrar? (console)", Icon = "info", Callback = function() K.reportUnset() end})
end

-- ===================== Combate =====================

local Combat = Window:Tab({Title = "Combate", Icon = "swords"})
do
    local cb = mods.combat

    local def = Combat:Section({Title = "Defesa", Opened = true})
    addToggle(def, "Auto Block", "AutoBlock", cb, "AutoBlock", "Segura o block quando um inimigo de frente ataca", "shield")
    addToggle(def, "Auto Parry", "AutoParry", cb, "AutoParry", "Toque curto de block no golpe")
    addToggle(def, "Auto Counter", "AutoCounter", cb, "AutoCounter", "Usa o counter gravado")
    addToggle(def, "Auto Evade", "AutoEvade", cb, "AutoEvade", "Dash para trás ao ser atacado")
    addToggle(def, "Auto Escape", "AutoEscape", cb, "AutoEscape", "Foge para uma plataforma com vida baixa", "heart-pulse")
    addSlider(def, "Alcance de reação", "ParryRange", 6, 40, 1)
    addSlider(def, "Tempo segurando o block (s)", "BlockHold", 0.1, 1.5, 0.05)
    addPctSlider(def, "Fugir abaixo de (% de vida)", "EscapePct", 5, 60)
    plainToggle(def, "Heurística de ataque", "AttackHeuristic", function() end,
        "Detecta ataques sem calibrar (animação de ação não repetitiva). Pode dar falso positivo.", "radar", CFG.AttackHeuristic)

    local atk = Combat:Section({Title = "Ataque", Opened = false})
    addToggle(atk, "Kill Aura", "KillAura", cb, "KillAura", "Ataca o inimigo mais próximo", "flame")
    addSlider(atk, "Alcance da aura", "AuraRange", 4, 40, 1)
    addToggle(atk, "Auto Combo", "AutoCombo", cb, "AutoCombo", nil, "hand-fist")
    addToggle(atk, "Aimbot de câmera", "Aimbot", cb, "Aimbot", "Trava a câmera no inimigo dentro do FOV", "crosshair")
    plainToggle(atk, "Exigir botão direito (PC)", "AimRequireHold", function() end, "Desligue no celular", nil, CFG.AimRequireHold)
    addSlider(atk, "FOV do aimbot", "AimFOV", 10, 180, 1)
    addSlider(atk, "Suavização", "AimSmooth", 1, 20, 1)

    if K.canUseUI("VIP") then
        local v = Combat:Section({Title = "VIP+", Opened = false})
        addToggle(v, "M1 Punish", "M1Punish", cb, "M1Punish", "M1 logo após o ataque inimigo acabar", "zap")
        addToggle(v, "Auto Ult", "AutoUlt", cb, "AutoUlt", "Tenta a ultimate com inimigo perto (grave a Ultimate)", "sparkles")
    else
        lockedSection(Combat, "M1 Punish e Auto Ult", "VIP+")
    end

    if K.canUseUI("PREMIUM") then
        local p = Combat:Section({Title = "PREMIUM+", Opened = false})
        addToggle(p, "Hitbox", "Hitbox", cb, "Hitbox", "Expande a hitbox dos inimigos", "scan-eye")
        addSlider(p, "Tamanho da hitbox", "HitboxSize", 4, 40, 1)
        addToggle(p, "Underground", "Underground", cb, "Underground", "Desativa o void enquanto ativo")
        addToggle(p, "Under Enemy", "UnderEnemy", cb, "UnderEnemy")
    else
        lockedSection(Combat, "Hitbox, Underground e Under Enemy", "PREMIUM+")
    end

    if K.canUseUI("ADMIN") then
        local a = Combat:Section({Title = "ADMIN+", Opened = false})
        addToggle(a, "Auto Kill", "AutoKill", cb, "AutoKill", "Alvo de menos vida, fica atrás e ataca; troca ao matar", "skull")
        addSlider(a, "Alcance de busca", "KillRange", 50, 1000, 10)
        addSlider(a, "Distância atrás do alvo", "KillBehind", 2, 10, 1)
        plainToggle(a, "Priorizar menor vida", "KillLowestHp", function() end, nil, nil, CFG.KillLowestHp)
    else
        lockedSection(Combat, "Auto Kill", "ADMIN+")
    end
end

-- ===================== Trashcan =====================

local TrashTab = Window:Tab({Title = "Trashcan", Icon = "trash-2"})
if K.canUseUI("PREMIUM") then
    local cb = mods.combat
    local ts = TrashTab:Section({Title = "Auto Trashcan (PREMIUM+)", Opened = true})
    ts:Paragraph({
        Title = "Como funciona",
        Desc = "Acha um alvo com pouca vida, pega uma lixeira (socando), teleporta para trás dele, joga e repete até ele morrer. Depois escolhe outro alvo. Antes de usar: grave M1 e registre a lixeira abaixo.",
    })
    addToggle(ts, "Ativar Auto Trashcan", "AutoTrash", cb, "AutoTrash", nil, "trash-2")
    local trashStatus = ts:Paragraph({Title = "Status", Desc = "Parado."})
    local function trashStatusHandler(text)
        setDesc(trashStatus, (text ~= "" and text) or "Parado.")
    end
    K.on("STATUS", trashStatusHandler)
    table.insert(statusHandlers, trashStatusHandler)

    local tune = TrashTab:Section({Title = "Ajustes", Opened = true})
    addPctSlider(tune, "Atacar quem tem menos de (% de vida)", "TrashHpPct", 5, 100)
    plainToggle(tune, "Qualquer alvo (ignorar limite de vida)", "TrashAny", function() end, nil, nil, CFG.TrashAny)
    addSlider(tune, "Distância atrás do alvo (studs)", "TrashBehind", 2, 12, 1)
    addSlider(tune, "Intervalo entre socos (s)", "TrashPunchGap", 0.1, 0.8, 0.05)
    addSlider(tune, "Espera após jogar (s)", "TrashThrowGap", 0.3, 2, 0.05)
    plainToggle(tune, "Assumir que peguei após socar", "TrashAssumeHold", function() end,
        "Ligue se o hub não conseguir confirmar que você está segurando a lixeira", nil, CFG.TrashAssumeHold)

    local reg = TrashTab:Section({Title = "Lixeiras do mapa", Opened = true})
    local countPara = reg:Paragraph({
        Title = "Registro",
        Desc = K.TRASH.name and ("Registrada: " .. K.TRASH.name) or "Nenhuma registrada: usando busca genérica por nome (trash/garbage/dumpster).",
    })
    reg:Button({Title = "Contar lixeiras no mapa", Icon = "locate-fixed", Callback = function()
        task.spawn(function()
            local n = cb.trashCount()
            setDesc(countPara, n .. " lixeira(s) encontrada(s) com o nome atual.")
            K.notify("Trashcan", n .. " lixeira(s) encontrada(s).", 4)
        end)
    end})
    local picked
    local candDrop = reg:Dropdown({
        Title = "Objetos perto de você", Values = {"(escaneie perto de uma lixeira)"},
        Callback = function(v) picked = v end,
    })
    reg:Button({Title = "Escanear perto de mim", Icon = "scan-eye", Callback = function()
        local list = cb.trashCandidates()
        local names = {}
        for _, c in ipairs(list) do
            table.insert(names, c.name)
        end
        if #names == 0 then names = {"(nada perto)"} end
        pcall(function() candDrop:Refresh(names) end)
        K.notify("Trashcan", #list .. " objeto(s) perto. Escolha a lixeira na lista.", 5)
    end})
    reg:Button({Title = "Registrar o selecionado como lixeira", Icon = "check", Callback = function()
        if not picked or picked:sub(1, 1) == "(" then
            K.notify("Trashcan", "Escaneie e escolha um objeto primeiro.", 4)
            return
        end
        task.spawn(function()
            local n = cb.useTrashName(picked)
            setDesc(countPara, "Registrada: " .. picked .. " (" .. n .. " no mapa)")
            K.notify("Trashcan", picked .. " registrada: " .. n .. " no mapa.", 5)
        end)
    end})
    reg:Button({Title = "Limpar registro", Icon = "undo", Callback = function()
        cb.clearTrashName()
        setDesc(countPara, "Nenhuma registrada: usando busca genérica por nome.")
    end})
else
    lockedSection(TrashTab, "Auto Trashcan", "PREMIUM+")
end

-- ===================== Techs =====================

local TechTab = Window:Tab({Title = "Techs", Icon = "zap"})
if K.canUseUI("PREMIUM") then
    local tc = mods.techs
    local sel = tc.PRESETS[1]
    local ts = TechTab:Section({Title = "Techs gravadas (PREMIUM+)", Opened = true})
    ts:Paragraph({
        Title = "Como usar",
        Desc = "Escolha a tech, toque em Gravar, e faça a tech inteira no jogo dentro de 8 segundos. Depois toque em Executar. Cada tech fica salva na sua config.",
    })
    local techStatus = ts:Paragraph({Title = "Tech selecionada", Desc = sel .. ": " .. tc.status(sel)})
    local function refreshTech()
        setDesc(techStatus, sel .. ": " .. tc.status(sel))
    end
    ts:Dropdown({
        Title = "Tech", Values = tc.PRESETS, Value = sel,
        Callback = function(v)
            sel = v
            refreshTech()
        end,
    })
    ts:Button({Title = "Executar", Icon = "play", Callback = function() tc.play(sel) end})
    ts:Button({Title = "Gravar", Icon = "video", Callback = function() tc.record(sel) end})
    ts:Button({Title = "Cancelar execução", Icon = "circle-stop", Callback = function() tc.cancel() end})
    ts:Button({Title = "Apagar gravação", Icon = "trash-2", Callback = function()
        tc.clear(sel)
        refreshTech()
    end})
    local techHandler = function() refreshTech() end
    K.on("SLOT_CHANGED", techHandler)
    table.insert(slotHandlers, techHandler)

    local guide = TechTab:Section({Title = "Guia das techs (wiki da comunidade)", Opened = false})
    guide:Paragraph({Title = "Twisted", Desc = "Acerte os 4 M1, ande um pouco para trás e dê dash para frente antes do alvo cair no chão. Grave exatamente isso."})
    guide:Paragraph({Title = "Supa (Martial Artist)", Desc = "Uppercut do dragão a ~45 graus andando para o inimigo. Depois: Earth Splitting Strike a 3/4 da altura do pulo, com a câmera virada para o dragão."})
    guide:Paragraph({Title = "Oreo, K1MG, King, Kiba", Desc = "Não achei passos confiáveis e escritos dessas techs. Faça você mesmo uma vez com a gravação (8s): o hub repete idêntico depois."})
    local cfgSec = TechTab:Section({Title = "Ajustes", Opened = false})
    local supa = TechTab:Section({Title = "Supa Tech automática", Opened = true})
    plainToggle(supa, "Supa Tech (dash colado após uppercut)", nil, function(v)
        if v then tc.startSupaTech() else tc.stopSupaTech() end
    end, "Ao fazer seu uppercut, dá dash sozinho e fica colado no inimigo. Precisa: uppercut aprendido + Dash gravado na Calibração.", "tornado")
    supa:Slider({Title = "Duração (s)", Step = 0.05, Value = {Min = 0.2, Max = 2, Default = CFG.SupaTime}, Callback = function(v) CFG.SupaTime = v end})
    supa:Slider({Title = "Intervalo entre dashes (s)", Step = 0.01, Value = {Min = 0.05, Max = 0.6, Default = CFG.SupaGap}, Callback = function(v) CFG.SupaGap = v end})
    supa:Slider({Title = "Distância para colar (studs)", Step = 0.5, Value = {Min = 2, Max = 8, Default = CFG.SupaStick}, Callback = function(v) CFG.SupaStick = v end})
    cfgSec:Slider({Title = "Multiplicador de delay", Step = 0.05,
        Value = {Min = 0.1, Max = 3, Default = CFG.TechDelayMul},
        Callback = function(v) CFG.TechDelayMul = v end})
    plainToggle(cfgSec, "Auto-tech no uppercut (Oreo)", nil, function(v)
        if v then tc.startAutoUppercutTech("Oreo") else tc.stopAutoUppercutTech() end
    end, "Requer aprender o uppercut na aba Calibração e gravar a tech Oreo", "repeat")
    cfgSec:Slider({Title = "Atraso da auto-tech (s)", Step = 0.01,
        Value = {Min = 0, Max = 1, Default = CFG.OreoStart},
        Callback = function(v) CFG.OreoStart = v end})
else
    lockedSection(TechTab, "Techs", "PREMIUM+")
end

-- ===================== Troll =====================

local TrollTab = Window:Tab({Title = "Troll", Icon = "skull"})
if K.canUseUI("PREMIUM") then
    local tr = mods.troll
    local selected
    local TS = TrollTab:Section({Title = "Alvo (PREMIUM+)", Opened = true})
    local function trollNames()
        local out = {}
        for _, p in ipairs(tr.getTrollablePlayers()) do table.insert(out, p.Name) end
        if #out == 0 then out = {"(nenhum alvo permitido)"} end
        return out
    end
    local dropdown = TS:Dropdown({
        Title = "Jogador", Values = trollNames(),
        Callback = function(v) selected = Players:FindFirstChild(v) end,
    })
    TS:Button({Title = "Atualizar lista", Icon = "refresh-cw", Callback = function()
        pcall(function() dropdown:Refresh(trollNames()) end)
    end})
    TS:Paragraph({
        Title = "Quem aparece aqui",
        Desc = "Só jogadores de classe estritamente menor que a sua (detectada por mensagem; sem detecção = FREE).",
    })

    local act = TrollTab:Section({Title = "Ações", Opened = true})
    local function need(fn)
        return function()
            if not selected then K.notify("Troll", "Selecione um alvo.", 3) return end
            fn(selected)
        end
    end
    act:Button({Title = "Fling", Icon = "tornado", Callback = need(tr.flingPlayer)})
    act:Button({Title = "Lançar para cima", Icon = "rocket", Callback = need(tr.flingUp)})
    plainToggle(act, "Loop fling", nil, function(v)
        if not selected then K.notify("Troll", "Selecione um alvo.", 3) return end
        tr.loopFling(selected, v)
    end, "Repete o fling até o alvo morrer ou sair", "repeat")
    act:Button({Title = "Fling em todos os permitidos", Icon = "wind", Callback = function() tr.flingAll() end})
    plainToggle(act, "Orbitar o alvo", nil, function(v)
        if not selected then K.notify("Troll", "Selecione um alvo.", 3) return end
        tr.orbitPlayer(selected, v)
    end, nil, "rotate-cw")
    plainToggle(act, "Sentar na cabeça", nil, function(v)
        if not selected then K.notify("Troll", "Selecione um alvo.", 3) return end
        tr.sitOnHead(selected, v)
    end, nil, "arrow-up")
    act:Button({Title = "Observar o alvo", Icon = "eye", Callback = need(function(p)
        if not mods.movement.spectate(p) then K.notify("Troll", "Alvo sem personagem.", 3) end
    end)})
    act:Button({Title = "Parar de observar", Icon = "undo", Callback = function() mods.movement.stopSpectate() end})
    act:Button({Title = "Teleportar até o alvo", Icon = "map-pin", Callback = need(mods.movement.tpToPlayer)})
    act:Button({Title = "Parar tudo (troll)", Icon = "circle-stop", Callback = function() tr.stopAll() end})
else
    lockedSection(TrollTab, "Troll", "PREMIUM+")
end

pcall(function() Window:Divider() end)

-- ===================== Movimento =====================

local MoveTab = Window:Tab({Title = "Movimento", Icon = "wind"})
do
    local mv = mods.movement
    local sec = MoveTab:Section({Title = "Movimento", Opened = true})
    plainToggle(sec, "Speed", "SpeedOn", function() mv.applySpeed() end, nil, "zap")
    addSlider(sec, "Velocidade", "Speed", 16, 200, 1, function() if CFG.SpeedOn then mv.applySpeed() end end)
    plainToggle(sec, "Jump Power", "JumpOn", function() mv.applyJumpPower() end)
    addSlider(sec, "Força do pulo", "JumpPower", 50, 300, 1, function() if CFG.JumpOn then mv.applyJumpPower() end end)
    plainToggle(sec, "Fly", "Fly", function(v) if v then mv.startFly() else mv.stopFly() end end, nil, "wind")
    addSlider(sec, "Velocidade do fly", "FlySpeed", 10, 300, 1)
    plainToggle(sec, "Noclip", "Noclip", function(v) mv.toggleNoclip(v) end)
    plainToggle(sec, "Pulo infinito", "InfJump", function(v) mv.toggleInfJump(v) end)
    plainToggle(sec, "No Slow (experimental)", "NoSlow", function(v) mv.toggleNoSlow(v) end,
        "Impede o jogo de reduzir sua velocidade de andar")

    local prot = MoveTab:Section({Title = "Proteção", Opened = false})
    plainToggle(prot, "Anti-AFK", "AntiAFK", function(v) mv.toggleAntiAFK(v) end, nil, "shield")
    plainToggle(prot, "Anti Fling (limites não calibrados)", "AntiFling", function(v) mv.toggleAntiFling(v) end)
    plainToggle(prot, "AFK safe zone", "AFKSafeZone", function(v) mv.toggleAFKSafeZone(v) end,
        "Leva você a uma plataforma no alto e volta ao desligar")

    local tp = MoveTab:Section({Title = "Teleporte", Opened = false})
    tp:Button({Title = "TP para onde a câmera mira", Icon = "map-pin", Callback = function()
        if not mv.tpToAim() then K.notify("TP", "Nada na mira.", 3) end
    end})
    plainToggle(tp, "Click TP (Ctrl + clique, só PC)", "ClickTP", function(v) mv.toggleClickTP(v) end)
    local wpName = "ponto1"
    tp:Input({Title = "Nome do waypoint", Value = wpName, Callback = function(v) wpName = v end})
    tp:Button({Title = "Salvar waypoint aqui", Icon = "check", Callback = function()
        if K.saveWaypoint(wpName) then K.notify("Waypoint", "Salvo: " .. wpName, 3) end
    end})
    tp:Button({Title = "Ir ao waypoint", Callback = function()
        if not K.teleportWaypoint(wpName) then K.notify("Waypoint", "Não existe: " .. wpName, 3) end
    end})
    tp:Button({Title = "Apagar waypoint", Icon = "trash-2", Callback = function() K.deleteWaypoint(wpName) end})

    local srv = MoveTab:Section({Title = "Servidor", Opened = false})
    srv:Button({Title = "Rejoin (mesmo servidor)", Icon = "refresh-cw", Callback = function() mv.rejoin() end})
    srv:Button({Title = "Server hop: mais cheio", Icon = "users", Callback = function() mv.serverHop("cheio") end})
    srv:Button({Title = "Server hop: mais vazio", Icon = "server", Callback = function() mv.serverHop("vazio") end})
end

-- ===================== Visual =====================

local VisTab = Window:Tab({Title = "Visual", Icon = "eye"})
do
    local mv, cb = mods.movement, mods.combat
    local es = VisTab:Section({Title = "ESP", Opened = true})
    addToggle(es, "ESP (nome, vida, distância)", "ESP", cb, "ESP", "Fica vermelho forte quando o inimigo ataca", "eye")
    addSlider(es, "Alcance do ESP", "ESPRange", 50, 2000, 10)

    local cs = VisTab:Section({Title = "Câmera e luz", Opened = true})
    plainToggle(cs, "Campo de visão (FOV)", "FOVOn", function(v) mv.toggleFOV(v) end)
    addSlider(cs, "Valor do FOV", "FOV", 30, 120, 1)
    plainToggle(cs, "Fullbright", "Fullbright", function(v) mv.toggleFullbright(v) end)
    plainToggle(cs, "FPS boost", "FPSBoost", function(v) mv.toggleFPSBoost(v) end, "Reduz qualidade e partículas")
    plainToggle(cs, "Antilag", "Antilag", function(v) mv.toggleAntilag(v) end)

    local th = VisTab:Section({Title = "Aparência do hub", Opened = true})
    th:Dropdown({
        Title = "Tema", Values = {"Kovak", "Dark", "Rose", "Indigo", "Sky", "Violet", "Amber", "Plant"},
        Value = "Kovak",
        Callback = function(v) pcall(function() WindUI:SetTheme(v) end) end,
    })
    plainToggle(th, "Janela transparente", nil, function(v)
        pcall(function() Window:ToggleTransparency(v) end)
    end, nil, "palette", true)
end

-- ===================== Executor =====================

local ExecTab = Window:Tab({Title = "Executor", Icon = "crown"})
if K.canUseUI("EXECUTOR") then
    local ex = mods.executor
    local es = ExecTab:Section({Title = "Executor", Opened = true})
    plainToggle(es, "Animações próprias", nil, function(v)
        if v then ex.startExecutorAnims() else ex.stopExecutorAnims() end
    end, nil, "wind")
    es:Input({Title = "Walk ID", Value = CFG.WalkId, Callback = function(v) ex.setWalkId(v) end})
    es:Input({Title = "Fly ID", Value = CFG.FlyId, Callback = function(v) ex.setFlyId(v) end})
    es:Input({Title = "Idle ID", Value = CFG.IdleId, Callback = function(v) ex.setIdleId(v) end})
    plainToggle(es, "Aura", nil, function(v) ex.createAura(v) end, nil, "sparkles")
    plainToggle(es, "Trail", nil, function(v) ex.createTrail(v) end)
    plainToggle(es, "Invisibilidade real", nil, function(v) ex.startRealInvis(v) end, nil, "eye-off")
    es:Button({Title = "ESP permanente", Icon = "eye", Callback = function() ex.enablePermanentInstinct() end})
    plainToggle(es, "Cortes Sukuna nos M1", "SukunaM1", function(v)
        if v then mods.sukuna.startBroadcast() else mods.sukuna.stopBroadcast() end
    end, "Quem tem o hub vê os cortes no seu personagem", "flame", CFG.SukunaM1)
    plainToggle(es, "Ver VFX de outros", "SukunaVFX", function() end, nil, nil, CFG.SukunaVFX)
else
    lockedSection(ExecTab, "Executor", "EXECUTOR")
end

pcall(function() Window:Divider() end)

-- ===================== Calibração =====================

local CalTab = Window:Tab({Title = "Calibração", Icon = "sliders-horizontal"})
do
    local intro = CalTab:Section({Title = "Ensine o hub a jogar no seu celular", Opened = true})
    intro:Paragraph({
        Title = "Como funciona",
        Desc = "Toque em Gravar e faça a ação no jogo dentro do tempo. O hub guarda exatamente o que o jogo envia ao servidor e reproduz depois. Isso faz Block, Counter, Dash, M1 e Techs funcionarem no celular, sem teclado.",
    })
    if not K.CAN_RECORD then
        intro:Paragraph({
            Title = "⚠ Executor sem suporte",
            Desc = "Seu executor não expõe hookmetamethod/getnamecallmethod, então não consigo gravar. As funções só usarão teclado (PC).",
        })
    end

    local rs = CalTab:Section({Title = "Comandos", Opened = true})
    local slotButtons = {}
    local function slotDesc(def)
        local s = K.Slots[def.id]
        local state = K.hasSlot(def.id) and ("✅ gravado (" .. #s.calls .. ")") or "❌ não gravado"
        return state .. " • " .. def.hint
    end
    for _, def in ipairs(K.SLOT_DEFS) do
        slotButtons[def.id] = rs:Button({
            Title = "Gravar: " .. def.label, Desc = slotDesc(def), Icon = "video",
            Callback = function() K.recordSlot(def.id) end,
        })
    end
    local function onSlotChanged(id)
        for _, def in ipairs(K.SLOT_DEFS) do
            if def.id == id and slotButtons[id] then setDesc(slotButtons[id], slotDesc(def)) end
        end
    end
    K.on("SLOT_CHANGED", onSlotChanged)
    table.insert(slotHandlers, onSlotChanged)

    local an = CalTab:Section({Title = "Animações de ataque", Opened = false})
    local animPara = an:Paragraph({
        Title = "Aprendidas",
        Desc = K.countSet(K.ATTACK_ANIMS) .. " de ataque • " .. K.countSet(K.UPPERCUT_ANIMS) .. " de uppercut",
    })
    local function onAnims()
        setDesc(animPara, K.countSet(K.ATTACK_ANIMS) .. " de ataque • " .. K.countSet(K.UPPERCUT_ANIMS) .. " de uppercut")
    end
    K.on("ANIMS_CHANGED", onAnims)
    table.insert(animHandlers, onAnims)
    an:Paragraph({
        Title = "Para que serve",
        Desc = "O hub passa a reconhecer esses ataques nos inimigos (mesmo personagem = mesmas animações). Faça SÓ os ataques durante a janela, sem andar ou dar dash.",
    })
    an:Button({Title = "Aprender meus ataques (8s)", Icon = "brain", Callback = function() K.learnAnimations("attack", 8) end})
    an:Button({Title = "Aprender meu uppercut (5s)", Icon = "arrow-up", Callback = function() K.learnAnimations("uppercut", 5) end})
    an:Button({Title = "Esquecer ataques aprendidos", Icon = "trash-2", Callback = function() K.clearLearned("attack") end})
    an:Button({Title = "Esquecer uppercut aprendido", Icon = "trash-2", Callback = function() K.clearLearned("uppercut") end})

    local dg = CalTab:Section({Title = "Diagnóstico", Opened = false})
    dg:Button({Title = "Relatório no console", Icon = "list-checks", Callback = function() K.reportUnset() end})
    dg:Button({Title = "Salvar calibração", Icon = "save", Callback = function()
        K.notify("Kovak", K.saveConfig() and "Salvo." or "Falha ao salvar (writefile).", 3)
    end})
    dg:Button({Title = "Apagar TODA a calibração", Icon = "trash-2", Callback = function()
        confirm("Apagar calibração", "Remove comandos gravados, techs, animações e a lixeira registrada.", function()
            for id in pairs(K.Slots) do K.Slots[id] = nil end
            for id in pairs(K.ATTACK_ANIMS) do K.ATTACK_ANIMS[id] = nil end
            for id in pairs(K.UPPERCUT_ANIMS) do K.UPPERCUT_ANIMS[id] = nil end
            K.TRASH.name = nil
            K.saveConfig()
            K.fire("SLOT_CHANGED", "*")
            K.fire("ANIMS_CHANGED", "attack")
            K.notify("Kovak", "Calibração apagada.", 4)
            for _, def in ipairs(K.SLOT_DEFS) do onSlotChanged(def.id) end
        end)
    end})
end

-- ===================== Conta =====================

local reloadUI
local AccTab = Window:Tab({Title = "Conta", Icon = "key-round"})
do
    local as = AccTab:Section({Title = "Sua classe", Opened = true})
    as:Paragraph({
        Title = tostring(K.KEY_CLASS),
        Desc = "Para subir de classe, cole uma nova key abaixo. Quem não tem key pode pedir no Discord.",
    })
    local pending = ""
    as:Input({Title = "Nova key", Placeholder = "cole aqui", Callback = function(v) pending = tostring(v or "") end})
    as:Button({Title = "Resgatar key", Icon = "check", Callback = function()
        local class = K.setKey(pending)
        if class then
            K.notify("Kovak", "Classe atual: " .. class .. ". Recarregando a interface...", 4)
            K.broadcastTier()
            if mods.sukuna and mods.sukuna.init then mods.sukuna.init() end
            task.delay(0.5, function() if reloadUI then reloadUI() end end)
        else
            K.notify("Kovak", "Key inválida.", 4)
        end
    end})
    as:Button({Title = "Sair da conta (apagar key salva)", Icon = "log-out", Callback = function()
        confirm("Sair da conta", "A key salva será apagada. Na próxima execução o painel de key aparece de novo.", function()
            pcall(writefile, K.KEY_FILE, "")
            K.notify("Kovak", "Key apagada. Execute o hub de novo.", 5)
        end)
    end})
end

-- ===================== Discord =====================

local DiscordTab = Window:Tab({Title = "Discord", Icon = "message-circle"})
do
    local ds = DiscordTab:Section({Title = "Comunidade", Opened = true})
    ds:Paragraph({Title = "Entre no Discord", Desc = K.DISCORD_INVITE})
    ds:Button({Title = "Copiar convite", Icon = "copy", Callback = copyDiscord})
end

-- ===================== Preview (FREE) =====================

if K.getUIClass() == "FREE" then
    mods.preview.createPreviewTab(Window, WindUI)
end

-- ===================== Class Preview (só EXECUTOR real) =====================

local function destroyUI()
    for _, h in ipairs(statusHandlers) do K.off("STATUS", h) end
    for _, h in ipairs(slotHandlers) do K.off("SLOT_CHANGED", h) end
    for _, h in ipairs(animHandlers) do K.off("ANIMS_CHANGED", h) end
    statusHandlers, slotHandlers, animHandlers = {}, {}, {}
    if hudConn then hudConn:Disconnect() hudConn = nil end
    pcall(function() Window:Destroy() end)
    pcall(function() hudGui:Destroy() end)
    K.WindUI = nil
    K.UI = nil
end

reloadUI = function()
    local src
    local ok = pcall(function() src = game:HttpGet(K.BASE_URL .. "ui.lua") end)
    if not ok or type(src) ~= "string" or #src == 0 then
        K.notify("Kovak", "Falha ao baixar ui.lua para recarregar.", 5)
        return
    end
    destroyUI()
    task.defer(function()
        local fn, err = loadstring(src, "=ui")
        if fn then
            local okRun, runErr = pcall(fn)
            if not okRun then K.log("reload ui: " .. tostring(runErr)) end
        else
            K.log("reload ui: " .. tostring(err))
        end
    end)
end
K.reloadUI = reloadUI
K.UI = {destroy = destroyUI}

mods.preview.onRedeem = function()
    pcall(function() Window:SelectTab(1) end)
    K.notify("Kovak", "Abra a aba Conta e cole sua key.", 5)
end

if K.KEY_CLASS == "EXECUTOR" then
    local PrevTab = Window:Tab({Title = "Class Preview", Icon = "palette"})
    local ps = PrevTab:Section({Title = "Simular classe (só visual)", Opened = true})
    ps:Paragraph({Title = "Aviso", Desc = "Muda apenas o que a UI mostra. Permissões reais continuam as da sua key."})
    local choice = K.getUIClass()
    ps:Dropdown({
        Title = "Classe", Values = {"FREE", "PREMIUM", "VIP", "ADMIN", "EXECUTOR"}, Value = choice,
        Callback = function(v) choice = v end,
    })
    ps:Button({Title = "Aplicar", Icon = "check", Callback = function()
        if choice == "EXECUTOR" then
            pcall(writefile, K.SIMULATE_FILE, "")
            K.SIMULATED_CLASS = nil
        else
            pcall(writefile, K.SIMULATE_FILE, choice)
            K.SIMULATED_CLASS = choice
        end
        reloadUI()
    end})
    ps:Button({Title = "Resetar", Icon = "undo", Callback = function()
        pcall(writefile, K.SIMULATE_FILE, "")
        K.SIMULATED_CLASS = nil
        reloadUI()
    end})
end

-- ===================== Boas-vindas (só na primeira vez) =====================

local welcomed = false
pcall(function() welcomed = isfile("KovakHUB_Welcome.txt") end)
if not welcomed then
    pcall(function() writefile("KovakHUB_Welcome.txt", "1") end)
    pcall(function()
        WindUI:Popup({
            Title = "Kovak HUB " .. K.VERSION,
            Icon = "crown",
            Content = "Classe: " .. tostring(K.getUIClass()) .. "\nPrimeiro passo: aba Calibração.\nDiscord: " .. K.DISCORD_INVITE,
            Buttons = {
                {Title = "Copiar Discord", Icon = "copy", Variant = "Primary", Callback = copyDiscord},
                {Title = "Entendi", Variant = "Tertiary"},
            },
        })
    end)
end

K.notify("Kovak HUB", "Carregado como " .. tostring(K.getUIClass()), 4)
