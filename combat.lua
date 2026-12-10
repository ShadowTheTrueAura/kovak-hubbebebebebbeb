-- Kovak HUB v19 - combat
-- Cada feature: S.startX / S.stopX. Comandos saem por K.m1/K.block/K.dash/... (remotes
-- gravados na aba Calibração). Detecção de ataque inimigo: IDs aprendidos, palavras no
-- nome da animação ou heurística (animação não repetitiva de prioridade Action).
-- Todos os tempos e distâncias padrão são UNCALIBRATED.

local K = shared.Kovak
local S = {}
K.mods.combat = S

local RS = K.Services.RunService
local UIS = K.Services.UserInputService
local WS = K.Services.Workspace
local Players = K.Services.Players
local CFG = K.CFG
local LP = K.LP

local ATTACK_WORDS = {"punch", "m1", "attack", "ultimate", "counter", "slash", "kick"}
local ACTION_PRIORITIES = {
    [Enum.AnimationPriority.Action] = true,
    [Enum.AnimationPriority.Action2] = true,
    [Enum.AnimationPriority.Action3] = true,
    [Enum.AnimationPriority.Action4] = true,
}

function S.isAttackTrack(track)
    if not track then return false end
    local id = K.animIdOf(track)
    if id and (K.ATTACK_ANIMS[id] or K.UPPERCUT_ANIMS[id]) then return true end
    local names = {}
    pcall(function() table.insert(names, tostring(track.Name):lower()) end)
    pcall(function() table.insert(names, tostring(track.Animation.Name):lower()) end)
    for _, nm in ipairs(names) do
        for _, w in ipairs(ATTACK_WORDS) do
            if nm:find(w, 1, true) then return true end
        end
    end
    if CFG.AttackHeuristic then
        local okP, prio = pcall(function() return track.Priority end)
        local okL, looped = pcall(function() return track.Looped end)
        if okP and okL and not looped and ACTION_PRIORITIES[prio] then return true end
    end
    return false
end

-- ===================== Observador de ataques inimigos =====================

local attackCbs = {}
local attackCbCount = 0
local watchEntries = {}
local playerAddedConn
local lastAttack = {}

local function onEnemyTrack(plr, track)
    if not S.isAttackTrack(track) then return end
    lastAttack[plr] = tick()
    local myRoot = K.getRoot()
    local root = K.getRoot(plr.Character)
    if not myRoot or not root then return end
    local toMe = myRoot.Position - root.Position
    local dist = toMe.Magnitude
    local facing = dist > 0.01 and (toMe.Unit:Dot(root.CFrame.LookVector) > 0.2)
    for _, cb in pairs(attackCbs) do
        pcall(cb, plr, track, dist, facing)
    end
end

local function hookPlayer(plr)
    if plr == LP or watchEntries[plr] then return end
    local entry = {}
    watchEntries[plr] = entry
    local function hookChar(char)
        if entry.track then entry.track:Disconnect() entry.track = nil end
        task.spawn(function()
            local hum = char:WaitForChild("Humanoid", 5)
            if not hum then return end
            local animator = hum:FindFirstChildOfClass("Animator") or hum:WaitForChild("Animator", 5)
            if not animator then return end
            entry.track = animator.AnimationPlayed:Connect(function(t) onEnemyTrack(plr, t) end)
        end)
    end
    entry.char = plr.CharacterAdded:Connect(hookChar)
    if plr.Character then hookChar(plr.Character) end
end

local function registerAttackCb(name, fn)
    if attackCbs[name] == nil then attackCbCount = attackCbCount + 1 end
    attackCbs[name] = fn
    if attackCbCount == 1 then
        for _, plr in ipairs(Players:GetPlayers()) do hookPlayer(plr) end
        playerAddedConn = Players.PlayerAdded:Connect(hookPlayer)
    end
end

local function unregisterAttackCb(name)
    if attackCbs[name] == nil then return end
    attackCbs[name] = nil
    attackCbCount = attackCbCount - 1
    if attackCbCount <= 0 then
        attackCbCount = 0
        if playerAddedConn then playerAddedConn:Disconnect() playerAddedConn = nil end
        for plr, entry in pairs(watchEntries) do
            if entry.char then entry.char:Disconnect() end
            if entry.track then entry.track:Disconnect() end
            watchEntries[plr] = nil
        end
    end
end

-- ===================== Utilidades =====================

local function myRootHum()
    local char = LP.Character
    if not K.isAlive(char) then return nil end
    return K.getRoot(char), K.getHum(char)
end

local function faceHorizontal(root, targetPos)
    local flat = Vector3.new(targetPos.X - root.Position.X, 0, targetPos.Z - root.Position.Z)
    if flat.Magnitude < 0.05 then return end
    root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
end

local function hpFrac(hum)
    return hum.Health / math.max(hum.MaxHealth, 1)
end

local function hasForceField(char)
    return char:FindFirstChildOfClass("ForceField") ~= nil
end

local noclipSaved = {}
local function setCharNoclip(char, on)
    if not char then return end
    if on then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") and p.CanCollide then
                noclipSaved[p] = true
                p.CanCollide = false
            end
        end
    else
        for p in pairs(noclipSaved) do
            if p.Parent then p.CanCollide = true end
            noclipSaved[p] = nil
        end
    end
end

-- ===================== Fábrica de features =====================
-- spec: flag (chave do CFG), step(dt), interval, onStart, onStop, attack(plr, track, dist, facing)

local features = {}

local function defineFeature(name, spec)
    local conn
    local active = false
    local acc = 0
    local stop

    local function start()
        if active then stop() end
        active = true
        acc = 0
        if spec.onStart then
            local ok, err = pcall(spec.onStart)
            if not ok then K.log("erro ao iniciar " .. name .. ": " .. tostring(err)) end
        end
        if spec.attack then
            registerAttackCb(name, function(plr, track, dist, facing)
                if CFG[spec.flag] then spec.attack(plr, track, dist, facing) end
            end)
        end
        if spec.step then
            conn = RS.Heartbeat:Connect(function(dt)
                if not CFG[spec.flag] then return end
                acc = acc + dt
                if acc < (spec.interval or 0) then return end
                local d = acc
                acc = 0
                local ok, err = pcall(spec.step, d)
                if not ok then K.debugPrint(name, err) end
            end)
        end
    end

    stop = function()
        if conn then conn:Disconnect() conn = nil end
        if spec.attack then unregisterAttackCb(name) end
        if active and spec.onStop then pcall(spec.onStop) end
        active = false
    end

    S["start" .. name] = start
    S["stop" .. name] = stop
    features[name] = {stop = stop, flag = spec.flag}
end

-- ===================== Ataque básico =====================

defineFeature("KillAura", {
    flag = "KillAura", interval = 0.1,
    step = function()
        local root = myRootHum()
        if not root then return end
        local e = K.closestEnemy(CFG.AuraRange)
        if not e then return end
        faceHorizontal(root, e.root.Position)
        K.m1()
    end,
})

-- Aimbot de câmera. FOV = cone total em graus. Só atua com botão direito segurado se
-- AimRequireHold (no celular desligue essa opção).
defineFeature("Aimbot", {
    flag = "Aimbot",
    step = function()
        local cam = WS.CurrentCamera
        if not cam then return end
        if CFG.AimRequireHold and not UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then return end
        local camPos = cam.CFrame.Position
        local best, bestAngle
        for _, e in ipairs(K.getEnemiesInRange(CFG.AimRange)) do
            local aim = K.predictPosition(e.root, K.getPing() / 1000)
            local ang = K.angleBetween(cam.CFrame.LookVector, aim - camPos)
            if ang <= CFG.AimFOV / 2 and (not bestAngle or ang < bestAngle) then
                best, bestAngle = aim, ang
            end
        end
        if not best then return end
        local goal = K.lookAt(camPos, best)
        cam.CFrame = cam.CFrame:Lerp(goal, K.clamp(1 / math.max(CFG.AimSmooth, 1), 0.02, 1))
    end,
})

local comboCount = 0
local comboNext = 0

defineFeature("AutoCombo", {
    flag = "AutoCombo",
    onStart = function() comboCount = 0 comboNext = 0 end,
    step = function()
        local root = myRootHum()
        if not root then return end
        local e = K.closestEnemy(CFG.ComboRange)
        if not e then comboCount = 0 return end
        if tick() < comboNext then return end
        faceHorizontal(root, e.root.Position)
        K.m1()
        comboCount = comboCount + 1
        if comboCount >= 4 then
            comboCount = 0
            comboNext = tick() + CFG.ComboPause
        else
            comboNext = tick() + CFG.ComboGap
        end
    end,
})

-- Após o ataque inimigo terminar, castiga com M1
defineFeature("M1Punish", {
    flag = "M1Punish",
    attack = function(plr, track, dist)
        if dist > CFG.AuraRange + 6 then return end
        task.spawn(function()
            local t0 = tick()
            while track.IsPlaying and tick() - t0 < 3 do task.wait(0.03) end
            if not CFG.M1Punish then return end
            local root = K.getRoot(plr.Character)
            local mine = K.getRoot()
            if root and mine then faceHorizontal(mine, root.Position) end
            for _ = 1, CFG.PunishHits do
                if not CFG.M1Punish then break end
                K.m1()
                task.wait(0.12)
            end
        end)
    end,
})

-- ===================== Defesa =====================

local blockReleaseAt = 0
local blocking = false
local blockConn

defineFeature("AutoBlock", {
    flag = "AutoBlock",
    onStart = function()
        blockConn = RS.Heartbeat:Connect(function()
            if blocking and tick() >= blockReleaseAt then
                blocking = false
                K.block(false)
            end
        end)
    end,
    attack = function(plr, track, dist, facing)
        if dist > CFG.ParryRange or not facing then return end
        blockReleaseAt = tick() + CFG.BlockHold
        if not blocking then
            blocking = true
            K.block(true)
        end
    end,
    onStop = function()
        if blockConn then blockConn:Disconnect() blockConn = nil end
        if blocking then
            blocking = false
            K.block(false)
        end
    end,
})

-- Parry: toque curto de block no momento do golpe
defineFeature("AutoParry", {
    flag = "AutoParry",
    attack = function(plr, track, dist, facing)
        if dist > CFG.ParryRange or not facing or not K.checkCooldown("parry") then return end
        K.addCooldown("parry", 0.5)
        task.delay(CFG.ParryDelay, function()
            if not CFG.AutoParry then return end
            K.block(true)
            task.wait(0.08)
            K.block(false)
        end)
    end,
})

defineFeature("AutoCounter", {
    flag = "AutoCounter",
    attack = function(plr, track, dist, facing)
        if dist > CFG.ParryRange or not facing or not K.checkCooldown("counter") then return end
        K.addCooldown("counter", 1)
        K.counter()
    end,
})

defineFeature("AutoEvade", {
    flag = "AutoEvade",
    attack = function(plr, track, dist, facing)
        if dist > CFG.ParryRange or not facing or not K.checkCooldown("evade") then return end
        K.addCooldown("evade", 0.8)
        K.dash("back")
    end,
})

-- Foge para uma plataforma no alto quando a vida cai e volta quando recupera (ou após 20s)
local escaping = false
local escapePlatform, escapeReturn, escapeStart
K.escaping = false

local function endEscape()
    if escapePlatform then escapePlatform:Destroy() escapePlatform = nil end
    escaping = false
    K.escaping = false
    escapeReturn = nil
end

defineFeature("AutoEscape", {
    flag = "AutoEscape", interval = 0.15,
    step = function()
        local root, hum = myRootHum()
        if not escaping then
            if not root then return end
            local frac = hpFrac(hum)
            if frac < CFG.EscapePct then
                escaping = true
                K.escaping = true
                escapeStart = tick()
                escapeReturn = root.CFrame
                escapePlatform = Instance.new("Part")
                escapePlatform.Name = "KovakEscape"
                escapePlatform.Size = Vector3.new(60, 2, 60)
                escapePlatform.Anchored = true
                escapePlatform.Transparency = 0.6
                escapePlatform.Position = Vector3.new(root.Position.X, root.Position.Y + 2500, root.Position.Z)
                escapePlatform.Parent = WS
                K.safeTeleport(escapePlatform.CFrame * CFrame.new(0, 4, 0))
                K.notify("Auto Escape", "Vida baixa: fugindo para a plataforma.", 3)
            end
            return
        end
        if not root then
            endEscape()
            return
        end
        if hpFrac(hum) >= CFG.EscapeBackPct or tick() - escapeStart > 20 then
            local back = escapeReturn
            endEscape()
            if back then K.safeTeleport(back) end
        end
    end,
    onStop = function()
        if escaping and escapeReturn then K.safeTeleport(escapeReturn) end
        endEscape()
    end,
})

-- ===================== Posicionamento / ofensiva avançada =====================

-- Hitbox: salva {Size, Transparency, CanCollide} e restaura
local hbSaved = {}

local function restoreHitbox(part)
    local s = hbSaved[part]
    if not s then return end
    if part.Parent then
        part.Size = s.Size
        part.Transparency = s.Transparency
        part.CanCollide = s.CanCollide
    end
    hbSaved[part] = nil
end

defineFeature("Hitbox", {
    flag = "Hitbox", interval = 0.1,
    step = function()
        local current = {}
        local size = Vector3.new(CFG.HitboxSize, CFG.HitboxSize, CFG.HitboxSize)
        for _, e in ipairs(K.getEnemiesInRange(CFG.HitboxRange)) do
            local part = e.root
            current[part] = true
            if not hbSaved[part] then
                hbSaved[part] = {Size = part.Size, Transparency = part.Transparency, CanCollide = part.CanCollide}
            end
            part.Size = size
            part.Transparency = CFG.HitboxTransparency
            part.CanCollide = false
        end
        for part in pairs(hbSaved) do
            if not current[part] then restoreHitbox(part) end
        end
    end,
    onStop = function()
        for part in pairs(hbSaved) do restoreHitbox(part) end
    end,
})

local ueBP, ueBG

local function clearUnderEnemy()
    if ueBP then ueBP:Destroy() ueBP = nil end
    if ueBG then ueBG:Destroy() ueBG = nil end
    setCharNoclip(LP.Character, false)
end

defineFeature("UnderEnemy", {
    flag = "UnderEnemy",
    step = function()
        local root = myRootHum()
        if not root then return end
        local e = K.closestEnemy(CFG.UnderEnemyRange)
        if not e then
            clearUnderEnemy()
            return
        end
        if not ueBP or ueBP.Parent ~= root then
            clearUnderEnemy()
            ueBP = Instance.new("BodyPosition")
            ueBP.MaxForce = Vector3.new(1e8, 1e8, 1e8)
            ueBP.P = 30000
            ueBP.D = 1500
            ueBP.Parent = root
            ueBG = Instance.new("BodyGyro")
            ueBG.MaxTorque = Vector3.new(1e8, 1e8, 1e8)
            ueBG.P = 30000
            ueBG.Parent = root
        end
        setCharNoclip(LP.Character, true)
        ueBP.Position = e.root.Position - Vector3.new(0, CFG.UnderEnemyDepth, 0)
        ueBG.CFrame = K.lookAt(root.Position, e.root.Position)
    end,
    onStop = clearUnderEnemy,
})

-- Underground: desce com BodyPosition; void desligado enquanto ativo
local ugBP, ugReturn, ugVoidOff = nil, nil, false

defineFeature("Underground", {
    flag = "Underground",
    onStart = function()
        local root = myRootHum()
        if not root then return end
        ugReturn = root.CFrame
        K.disableVoid()
        ugVoidOff = true
        ugBP = Instance.new("BodyPosition")
        ugBP.MaxForce = Vector3.new(1e8, 1e8, 1e8)
        ugBP.P = 20000
        ugBP.D = 1500
        ugBP.Position = root.Position - Vector3.new(0, CFG.UndergroundDepth, 0)
        ugBP.Parent = root
    end,
    step = function()
        local root = myRootHum()
        if not root or not ugBP or ugBP.Parent ~= root or not ugReturn then return end
        local baseY = ugReturn.Position.Y - CFG.UndergroundDepth
        ugBP.Position = Vector3.new(root.Position.X, baseY, root.Position.Z)
        setCharNoclip(LP.Character, true)
    end,
    onStop = function()
        if ugBP then ugBP:Destroy() ugBP = nil end
        setCharNoclip(LP.Character, false)
        local root = K.getRoot()
        if root and ugReturn then
            K.safeTeleport(CFrame.new(root.Position.X, ugReturn.Position.Y + 3, root.Position.Z))
        end
        if ugVoidOff then
            ugVoidOff = false
            K.enableVoid()
        end
        ugReturn = nil
    end,
})

-- Auto Kill: escolhe o alvo (menor vida, ou o mais perto), fica atrás dele e ataca; ao morrer, troca de alvo
local killTarget
local killNext = 0

defineFeature("AutoKill", {
    flag = "AutoKill", interval = 0.1,
    onStart = function() killTarget = nil killNext = 0 end,
    step = function()
        if K.escaping then return end
        local root = myRootHum()
        if not root then return end
        if killTarget and (not killTarget.Parent or not K.isAlive(killTarget.Character)) then killTarget = nil end
        if not killTarget then
            local best
            for _, e in ipairs(K.getEnemiesInRange(CFG.KillRange)) do
                if not hasForceField(e.char) then
                    if CFG.KillLowestHp then
                        if not best or e.hum.Health < best.hum.Health then best = e end
                    elseif not best then
                        best = e
                    end
                end
            end
            killTarget = best and best.player or nil
            if not killTarget then K.setStatus("Auto Kill: sem alvo") return end
        end
        local tRoot = K.getRoot(killTarget.Character)
        local tHum = K.getHum(killTarget.Character)
        if not tRoot or not tHum then killTarget = nil return end
        local dist = (tRoot.Position - root.Position).Magnitude
        if dist > CFG.KillBehind + 2.5 then
            K.safeTeleport(CFrame.lookAt((tRoot.CFrame * CFrame.new(0, 0, CFG.KillBehind)).Position, tRoot.Position))
        else
            faceHorizontal(root, tRoot.Position)
        end
        K.setStatus(string.format("Auto Kill: %s (%d%%)", killTarget.Name, math.floor(hpFrac(tHum) * 100)))
        if tick() >= killNext then
            K.m1()
            killNext = tick() + CFG.ComboGap
        end
    end,
    onStop = function()
        killTarget = nil
        K.setStatus("")
    end,
})

-- Ultimate: tenta usar quando há inimigo perto; o servidor ignora se não estiver pronta
defineFeature("AutoUlt", {
    flag = "AutoUlt", interval = 0.5,
    step = function()
        if not K.checkCooldown("ult") then return end
        if not K.closestEnemy(CFG.AutoUltRange) then return end
        K.addCooldown("ult", 3)
        K.ult()
    end,
})

-- ===================== ESP (nome, vida, distância) =====================
-- Billboard + Highlight por inimigo, só no seu cliente. Vida em gradiente; vermelho forte
-- enquanto o inimigo está atacando.

local espObjs = {}

local function destroyEsp(char)
    local o = espObjs[char]
    if not o then return end
    if o.gui then o.gui:Destroy() end
    if o.hl then o.hl:Destroy() end
    espObjs[char] = nil
end

defineFeature("ESP", {
    flag = "ESP", interval = 0.1,
    attack = function() end, -- mantém o observador de ataques ativo (para o destaque)
    step = function()
        local seen = {}
        for _, e in ipairs(K.getEnemiesInRange(CFG.ESPRange)) do
            local char = e.char
            seen[char] = true
            local o = espObjs[char]
            if not o or not o.gui.Parent then
                destroyEsp(char)
                local gui = Instance.new("BillboardGui")
                gui.Name = "KovakESP"
                gui.Size = UDim2.fromOffset(190, 36)
                gui.StudsOffset = Vector3.new(0, 3.6, 0)
                gui.AlwaysOnTop = true
                gui.Adornee = e.root
                gui.Parent = K.getGuiParent()
                local label = K.createLabel(gui, {
                    Size = UDim2.fromScale(1, 1), TextSize = 13,
                    Font = Enum.Font.GothamBold, TextStrokeTransparency = 0.4,
                })
                local hl = Instance.new("Highlight")
                hl.Name = "KovakESPHighlight"
                hl.FillTransparency = 0.8
                hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                hl.Adornee = char
                hl.Parent = char
                o = {gui = gui, label = label, hl = hl}
                espObjs[char] = o
            end
            local frac = K.clamp(hpFrac(e.hum), 0, 1)
            local attacking = tick() - (lastAttack[e.player] or 0) < 0.6
            local color = attacking and Color3.fromRGB(255, 40, 40)
                or Color3.fromRGB(255, 70, 70):Lerp(Color3.fromRGB(80, 255, 120), frac)
            o.label.Text = string.format("%s  %d%%  %dm", e.player.Name, math.floor(frac * 100), math.floor(e.dist))
            o.label.TextColor3 = color
            o.hl.FillColor = color
            o.hl.OutlineColor = color
        end
        for char in pairs(espObjs) do
            if not seen[char] then destroyEsp(char) end
        end
    end,
    onStop = function()
        for char in pairs(espObjs) do destroyEsp(char) end
    end,
})

-- ===================== Auto Trashcan =====================
-- Loop: acha um alvo com vida abaixo de TrashHpPct, pega uma lixeira (socando-a, como o jogo
-- descreve), teleporta para TrashBehind studs atrás do alvo, joga (M1) e repete até o alvo
-- morrer; depois procura outro alvo.
--
-- NÃO VERIFICADO no jogo: o nome das lixeiras (padrão genérico até você registrar uma),
-- como detectar que você está segurando uma, e a mira do arremesso. Calibre pela aba Trashcan.

local TRASH_WORDS = {"trash", "garbage", "dumpster"}

local function inAnyCharacter(inst)
    local cur = inst
    while cur and cur ~= WS do
        if cur:IsA("Model") and Players:GetPlayerFromCharacter(cur) then return true end
        cur = cur.Parent
    end
    return false
end

local function matchesTrash(inst)
    local n = inst.Name
    if K.TRASH.name then return n == K.TRASH.name end
    local l = n:lower()
    for _, w in ipairs(TRASH_WORDS) do
        if l:find(w, 1, true) then return true end
    end
    return false
end

local trashCache = {t = -100, list = {}}

local function refreshTrash(force)
    if not force and tick() - trashCache.t < 6 then return trashCache.list end
    local list, counted = {}, {}
    local n = 0
    for _, d in ipairs(WS:GetDescendants()) do
        n = n + 1
        if n % 3000 == 0 then task.wait() end
        if (d:IsA("Model") or d:IsA("BasePart")) and matchesTrash(d) and not inAnyCharacter(d) then
            local skip = false
            local a = d.Parent
            while a and a ~= WS do
                if counted[a] then skip = true break end
                a = a.Parent
            end
            if not skip then
                counted[d] = true
                table.insert(list, d)
            end
        end
    end
    trashCache = {t = tick(), list = list}
    return list
end

local function canPosition(can)
    if can:IsA("Model") then
        local ok, cf = pcall(function() return can:GetPivot() end)
        if ok then return cf.Position end
    elseif can:IsA("BasePart") then
        return can.Position
    end
    return nil
end

function S.findTrashcans(force)
    return refreshTrash(force)
end

function S.trashCount()
    return #refreshTrash(true)
end

-- Objetos perto de você (nome, distância) para você escolher qual é a lixeira
function S.trashCandidates()
    local root = K.getRoot()
    if not root then return {} end
    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {LP.Character}
    local parts = WS:GetPartBoundsInRadius(root.Position, 16, params)
    local best = {}
    for _, p in ipairs(parts) do
        if p.Size.Magnitude <= 25 and p ~= WS.Terrain and not inAnyCharacter(p) then
            local obj = p
            local m = p:FindFirstAncestorOfClass("Model")
            if m and not Players:GetPlayerFromCharacter(m) and m:GetExtentsSize().Magnitude <= 25 then obj = m end
            local d = (p.Position - root.Position).Magnitude
            local cur = best[obj.Name]
            if not cur or d < cur.dist then best[obj.Name] = {name = obj.Name, dist = d, class = obj.ClassName} end
        end
    end
    local list = {}
    for _, v in pairs(best) do table.insert(list, v) end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

function S.useTrashName(name)
    if type(name) ~= "string" or name == "" then return 0 end
    K.TRASH.name = name
    K.saveConfig()
    return S.trashCount()
end

function S.clearTrashName()
    K.TRASH.name = nil
    K.saveConfig()
    trashCache = {t = -100, list = {}}
end

local function holdingTrash()
    local char = LP.Character
    if not char then return false end
    for _, d in ipairs(char:GetDescendants()) do
        if (d:IsA("Model") or d:IsA("BasePart") or d:IsA("Tool")) and matchesTrash(d) then return true end
    end
    return false
end

local trashRun = 0
local trashTarget
local trashHeld = false
local trashKills = 0
local trashBlacklist = {}
local trashWarned = false

function S.getTrashKills() return trashKills end

local function pickTrashTarget()
    local best, bestFrac
    for _, e in ipairs(K.getEnemiesInRange(nil)) do
        local f = hpFrac(e.hum)
        if not hasForceField(e.char) and (CFG.TrashAny or f < CFG.TrashHpPct) then
            if not bestFrac or f < bestFrac then best, bestFrac = e.player, f end
        end
    end
    return best
end

local function nearestFreeCan(fromPos)
    local best, bestDist
    for _, can in ipairs(refreshTrash(false)) do
        if can.Parent and (trashBlacklist[can] or 0) < tick() then
            local pos = canPosition(can)
            if pos then
                local d = (pos - fromPos).Magnitude
                if not bestDist or d < bestDist then best, bestDist = can, d end
            end
        end
    end
    return best
end

local function trashCycle(token)
    local root = K.getRoot()
    if not K.isAlive(LP.Character) or not root then
        K.setStatus("Trashcan: aguardando respawn")
        task.wait(0.5)
        return
    end
    if K.escaping then task.wait(0.3) return end

    -- 1) alvo
    if trashTarget then
        local ch = trashTarget.Character
        local hm = ch and K.getHum(ch)
        if not trashTarget.Parent then
            trashTarget = nil
        elseif hm and hm.Health <= 0 then
            trashKills = trashKills + 1
            K.notify("Auto Trashcan", "Alvo eliminado (" .. trashKills .. "). Procurando outro...", 3)
            trashTarget = nil
            task.wait(0.8)
            return
        elseif not hm or not K.getRoot(ch) then
            trashTarget = nil
        end
    end
    if not trashTarget then
        trashTarget = pickTrashTarget()
        if not trashTarget then
            K.setStatus(string.format("Trashcan: ninguém abaixo de %d%% de vida", math.floor(CFG.TrashHpPct * 100)))
            task.wait(0.4)
            return
        end
    end
    local tChar = trashTarget.Character
    local tRoot, tHum = K.getRoot(tChar), K.getHum(tChar)
    if not tRoot or not tHum then trashTarget = nil return end

    -- 2) pegar uma lixeira
    if not (trashHeld or holdingTrash()) then
        local can = nearestFreeCan(root.Position)
        if not can then
            K.setStatus("Trashcan: nenhuma lixeira encontrada (registre uma na aba Trashcan)")
            if not trashWarned then
                trashWarned = true
                K.notify("Auto Trashcan", "Nenhuma lixeira encontrada. Fique perto de uma e registre na aba Trashcan.", 7)
            end
            task.wait(1)
            return
        end
        local cpos = canPosition(can)
        local stand = cpos + Vector3.new(2.5, 1.5, 0)
        K.setStatus(string.format("Trashcan: pegando lixeira (alvo %s %d%%)", trashTarget.Name, math.floor(hpFrac(tHum) * 100)))
        K.safeTeleport(CFrame.lookAt(stand, Vector3.new(cpos.X, stand.Y, cpos.Z)))
        task.wait(0.12)
        local got = false
        for i = 1, 4 do
            if token ~= trashRun or not CFG.AutoTrash then return end
            K.m1()
            task.wait(CFG.TrashPunchGap)
            local gone = (not can.Parent) or (canPosition(can) and (canPosition(can) - cpos).Magnitude > 6)
            if holdingTrash() or gone or (CFG.TrashAssumeHold and i >= 2) then
                got = true
                break
            end
        end
        if got then
            trashHeld = true
            trashBlacklist[can] = tick() + 30
        else
            trashBlacklist[can] = tick() + 15
            K.setStatus("Trashcan: não consegui confirmar que peguei; tentando outra")
        end
        return
    end

    -- 3) teleportar atrás do alvo e jogar
    local behind = (tRoot.CFrame * CFrame.new(0, 0, CFG.TrashBehind)).Position
    K.setStatus(string.format("Trashcan: jogando em %s (%d%%) | kills %d", trashTarget.Name, math.floor(hpFrac(tHum) * 100), trashKills))
    K.safeTeleport(CFrame.lookAt(behind, tRoot.Position))
    task.wait(0.05)
    local cam = WS.CurrentCamera
    if cam then cam.CFrame = CFrame.lookAt(cam.CFrame.Position, tRoot.Position) end
    task.wait(0.05)
    if token ~= trashRun or not CFG.AutoTrash then return end
    K.m1()
    trashHeld = false
    task.wait(CFG.TrashThrowGap)
end

defineFeature("AutoTrash", {
    flag = "AutoTrash",
    onStart = function()
        trashRun = trashRun + 1
        local token = trashRun
        trashTarget, trashHeld, trashWarned = nil, false, false
        task.spawn(function()
            while CFG.AutoTrash and token == trashRun do
                local ok, err = pcall(trashCycle, token)
                if not ok then
                    K.debugPrint("trash", err)
                    task.wait(0.5)
                end
                task.wait(0.03)
            end
        end)
    end,
    onStop = function()
        trashRun = trashRun + 1
        trashTarget, trashHeld = nil, false
        K.setStatus("")
    end,
})

-- ===================== Parar tudo =====================

function S.stopAll()
    for _, f in pairs(features) do
        CFG[f.flag] = false
        pcall(f.stop)
    end
    K.holdM1(false)
    K.suppressM1Until = 0
    K.setStatus("")
end

return S
