-- Kovak HUB v19 - movement
-- Movimento, utilidades e servidor. Tudo que muda estado global guarda o original e restaura.

local K = shared.Kovak
local S = {}
K.mods.movement = S

local RS = K.Services.RunService
local UIS = K.Services.UserInputService
local WS = K.Services.Workspace
local Lighting = K.Services.Lighting
local Players = K.Services.Players
local CFG = K.CFG
local LP = K.LP

local conns = {}

local function disconnect(name)
    if conns[name] then
        conns[name]:Disconnect()
        conns[name] = nil
    end
end

local function hum()
    return K.getHum()
end

-- ===================== Valores simples =====================

function S.applySpeed()
    local h = hum()
    if h then h.WalkSpeed = CFG.SpeedOn and CFG.Speed or 16 end
end

function S.applyJumpPower()
    local h = hum()
    if not h then return end
    h.UseJumpPower = true
    h.JumpPower = CFG.JumpOn and CFG.JumpPower or 50
end

function S.toggleInfJump(on)
    CFG.InfJump = on
    disconnect("infjump")
    if on then
        conns.infjump = UIS.JumpRequest:Connect(function()
            local h = hum()
            if h and CFG.InfJump then h:ChangeState(Enum.HumanoidStateType.Jumping) end
        end)
    end
end

-- Impede que o jogo te deixe lento (WalkSpeed abaixo do mínimo). Experimental: se o jogo
-- usar lentidão por outro mecanismo, não terá efeito.
function S.toggleNoSlow(on)
    CFG.NoSlow = on
    disconnect("noslow")
    if on then
        conns.noslow = RS.Heartbeat:Connect(function()
            local h = hum()
            if h and CFG.NoSlow and not CFG.SpeedOn and h.WalkSpeed < CFG.NoSlowSpeed then
                h.WalkSpeed = CFG.NoSlowSpeed
            end
        end)
    end
end

-- ===================== Fly =====================

local flyBV, flyBG

local function clearFlyObjects()
    if flyBV then flyBV:Destroy() flyBV = nil end
    if flyBG then flyBG:Destroy() flyBG = nil end
    local h = hum()
    if h then h.PlatformStand = false end
end

function S.stopFly()
    CFG.Fly = false
    disconnect("fly")
    clearFlyObjects()
end

function S.startFly()
    disconnect("fly")
    clearFlyObjects()
    CFG.Fly = true
    conns.fly = RS.RenderStepped:Connect(function()
        if not CFG.Fly then return end
        local root, hm, cam = K.getRoot(), hum(), WS.CurrentCamera
        if not root or not hm or not cam then return end
        if not flyBV or flyBV.Parent ~= root then
            clearFlyObjects()
            flyBV = Instance.new("BodyVelocity")
            flyBV.MaxForce = Vector3.new(1e8, 1e8, 1e8)
            flyBV.Velocity = Vector3.zero
            flyBV.Parent = root
            flyBG = Instance.new("BodyGyro")
            flyBG.MaxTorque = Vector3.new(1e8, 1e8, 1e8)
            flyBG.P = 20000
            flyBG.Parent = root
        end
        hm.PlatformStand = true
        local cl = cam.CFrame:VectorToObjectSpace(hm.MoveDirection)
        local fw = -cl.Z
        local st = cl.X
        local tv = Vector3.zero
        if math.abs(fw) > 0.05 or math.abs(st) > 0.05 then
            tv = K.normalizeSafe(cam.CFrame.LookVector * fw + cam.CFrame.RightVector * st)
                * CFG.FlySpeed * math.min(hm.MoveDirection.Magnitude, 1)
        end
        flyBV.Velocity = flyBV.Velocity:Lerp(tv, 0.25)
        flyBG.CFrame = cam.CFrame
    end)
end

-- ===================== Noclip =====================

local noclipSaved = {}

function S.toggleNoclip(on)
    CFG.Noclip = on
    disconnect("noclip")
    if on then
        conns.noclip = RS.Stepped:Connect(function()
            local char = LP.Character
            if not char or not CFG.Noclip then return end
            for _, p in ipairs(char:GetDescendants()) do
                if p:IsA("BasePart") and p.CanCollide then
                    noclipSaved[p] = true
                    p.CanCollide = false
                end
            end
        end)
    else
        for p in pairs(noclipSaved) do
            if p.Parent then p.CanCollide = true end
            noclipSaved[p] = nil
        end
    end
end

-- ===================== Visual =====================

local lightSaved

function S.toggleFullbright(on)
    CFG.Fullbright = on
    disconnect("fullbright")
    if on then
        if not lightSaved then
            lightSaved = {
                Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime,
                FogEnd = Lighting.FogEnd, GlobalShadows = Lighting.GlobalShadows,
                Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
            }
        end
        conns.fullbright = RS.RenderStepped:Connect(function()
            if not CFG.Fullbright then return end
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.FogEnd = 1e6
            Lighting.GlobalShadows = false
            Lighting.Ambient = Color3.new(1, 1, 1)
            Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
        end)
    elseif lightSaved then
        for k, v in pairs(lightSaved) do Lighting[k] = v end
        lightSaved = nil
    end
end

local fpsSaved

function S.toggleFPSBoost(on)
    CFG.FPSBoost = on
    if on and not fpsSaved then
        fpsSaved = {
            Quality = nil, GlobalShadows = Lighting.GlobalShadows, FogEnd = Lighting.FogEnd,
            Particles = {},
        }
        pcall(function()
            fpsSaved.Quality = settings().Rendering.QualityLevel
            settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
        end)
        Lighting.GlobalShadows = false
        Lighting.FogEnd = 1e6
        for _, d in ipairs(WS:GetDescendants()) do
            if d:IsA("ParticleEmitter") or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles") then
                if d.Enabled then
                    fpsSaved.Particles[d] = true
                    d.Enabled = false
                end
            end
        end
    elseif not on and fpsSaved then
        pcall(function()
            if fpsSaved.Quality then settings().Rendering.QualityLevel = fpsSaved.Quality end
        end)
        Lighting.GlobalShadows = fpsSaved.GlobalShadows
        Lighting.FogEnd = fpsSaved.FogEnd
        for d in pairs(fpsSaved.Particles) do
            if d.Parent then d.Enabled = true end
        end
        fpsSaved = nil
    end
end

local lagSaved

function S.toggleAntilag(on)
    CFG.Antilag = on
    if on and not lagSaved then
        lagSaved = {}
        for _, d in ipairs(WS:GetDescendants()) do
            if d:IsA("Decal") or d:IsA("Texture") then
                if d.Transparency < 1 then
                    lagSaved[d] = d.Transparency
                    d.Transparency = 1
                end
            elseif d:IsA("BasePart") and d.Reflectance > 0 then
                lagSaved[d] = {Reflectance = d.Reflectance}
                d.Reflectance = 0
            end
        end
    elseif not on and lagSaved then
        for d, v in pairs(lagSaved) do
            if d.Parent then
                if type(v) == "number" then d.Transparency = v else d.Reflectance = v.Reflectance end
            end
        end
        lagSaved = nil
    end
end

local fovOriginal

function S.toggleFOV(on)
    CFG.FOVOn = on
    disconnect("fov")
    local cam = WS.CurrentCamera
    if on then
        if cam and not fovOriginal then fovOriginal = cam.FieldOfView end
        conns.fov = RS.RenderStepped:Connect(function()
            local c = WS.CurrentCamera
            if c and CFG.FOVOn then c.FieldOfView = CFG.FOV end
        end)
    else
        if cam and fovOriginal then cam.FieldOfView = fovOriginal end
        fovOriginal = nil
    end
end

-- ===================== Teleportes =====================

function S.tpToPlayer(plr)
    local root = plr and K.getRoot(plr.Character)
    if not root then return false end
    return K.safeTeleport(root.CFrame * CFrame.new(0, 0, 4))
end

-- Teleporta para onde o centro da câmera está mirando (funciona no celular)
function S.tpToAim()
    local res = K.raycastFromCamera(1000)
    if not res then return false end
    return K.safeTeleport(res.Position + Vector3.new(0, 3, 0))
end

-- Ctrl + clique teleporta ao ponto clicado (só PC; no celular use tpToAim)
function S.toggleClickTP(on)
    CFG.ClickTP = on
    disconnect("clicktp")
    if on then
        conns.clicktp = UIS.InputBegan:Connect(function(input, processed)
            if processed or not CFG.ClickTP then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1
                and UIS:IsKeyDown(Enum.KeyCode.LeftControl) then
                local hit = LP:GetMouse().Hit
                if hit then K.safeTeleport(hit.Position + Vector3.new(0, 3, 0)) end
            end
        end)
    end
end

function S.saveWaypoint(name) return K.saveWaypoint(name) end
function S.teleportWaypoint(name) return K.teleportWaypoint(name) end
function S.listWaypoints() return K.listWaypoints() end
function S.deleteWaypoint(name) return K.deleteWaypoint(name) end

-- Plataforma própria no alto do mapa (não depende de coordenadas do jogo)
local afkPlatform, afkReturn

function S.toggleAFKSafeZone(on)
    CFG.AFKSafeZone = on
    if on then
        local root = K.getRoot()
        if not root or afkPlatform then return end
        afkReturn = root.CFrame
        afkPlatform = Instance.new("Part")
        afkPlatform.Name = "KovakAFKPlatform"
        afkPlatform.Size = Vector3.new(60, 2, 60)
        afkPlatform.Anchored = true
        afkPlatform.Transparency = 0.6
        afkPlatform.Position = Vector3.new(root.Position.X, root.Position.Y + 3000, root.Position.Z)
        afkPlatform.Parent = WS
        K.safeTeleport(afkPlatform.CFrame * CFrame.new(0, 4, 0))
    else
        if afkReturn then K.safeTeleport(afkReturn) end
        if afkPlatform then afkPlatform:Destroy() end
        afkPlatform, afkReturn = nil, nil
    end
end

-- ===================== Proteção / utilidades =====================

-- Anti-AFK: simula clique quando o Roblox dispara Idled
function S.toggleAntiAFK(on)
    CFG.AntiAFK = on
    disconnect("antiafk")
    if on then
        conns.antiafk = LP.Idled:Connect(function()
            pcall(function()
                local vu = K.Services.VirtualUser
                vu:CaptureController()
                vu:ClickButton2(Vector2.new(0, 0))
            end)
        end)
    end
end

-- Zera giro/velocidade absurdos no seu personagem. Limites UNCALIBRATED: se travar
-- dash ou habilidade do jogo, aumente os números.
function S.toggleAntiFling(on)
    CFG.AntiFling = on
    disconnect("antifling")
    if on then
        conns.antifling = RS.Heartbeat:Connect(function()
            local root = K.getRoot()
            if not root or CFG.Fly then return end
            if root.AssemblyAngularVelocity.Magnitude > 60
                or root.AssemblyLinearVelocity.Magnitude > 300 then
                root.AssemblyAngularVelocity = Vector3.zero
                root.AssemblyLinearVelocity = Vector3.zero
            end
        end)
    end
end

function S.spectate(plr)
    local cam = WS.CurrentCamera
    local hm = plr and plr.Character and K.getHum(plr.Character)
    if not cam or not hm then return false end
    cam.CameraSubject = hm
    return true
end

function S.stopSpectate()
    local cam = WS.CurrentCamera
    local mine = hum()
    if cam and mine then cam.CameraSubject = mine end
end

-- ===================== Servidor =====================

function S.rejoin()
    local TS = K.Services.TeleportService
    local ok, err = pcall(function()
        if #Players:GetPlayers() <= 1 then
            TS:Teleport(game.PlaceId, LP)
        else
            TS:TeleportToPlaceInstance(game.PlaceId, game.JobId, LP)
        end
    end)
    if not ok then K.notify("Kovak", "Rejoin falhou: " .. tostring(err), 5) end
    return ok
end

-- mode "cheio": servidor mais populoso com vaga; "vazio": o menos populoso.
-- Usa a API pública de servidores do Roblox; não testado no seu executor.
function S.serverHop(mode)
    task.spawn(function()
        local order = (mode == "vazio") and "Asc" or "Desc"
        local ok, res = pcall(function()
            local url = "https://games.roblox.com/v1/games/" .. game.PlaceId
                .. "/servers/Public?sortOrder=" .. order .. "&limit=100"
            return K.Services.HttpService:JSONDecode(game:HttpGet(url))
        end)
        if not ok or type(res) ~= "table" or type(res.data) ~= "table" then
            K.notify("Server hop", "Falha ao listar servidores.", 5)
            return
        end
        local best
        for _, srv in ipairs(res.data) do
            if srv.id ~= game.JobId and type(srv.playing) == "number" and type(srv.maxPlayers) == "number"
                and srv.playing < srv.maxPlayers - 1 then
                best = srv
                break
            end
        end
        if not best then
            K.notify("Server hop", "Nenhum servidor disponível.", 5)
            return
        end
        K.notify("Server hop", "Indo para um servidor com " .. best.playing .. " jogadores...", 4)
        local okT, err = pcall(function()
            K.Services.TeleportService:TeleportToPlaceInstance(game.PlaceId, best.id, LP)
        end)
        if not okT then K.notify("Server hop", "Falhou: " .. tostring(err), 5) end
    end)
end

-- ===================== Parar tudo / respawn =====================

function S.stopAll()
    CFG.SpeedOn = false
    S.applySpeed()
    CFG.JumpOn = false
    S.applyJumpPower()
    S.toggleInfJump(false)
    S.stopFly()
    S.toggleNoclip(false)
    S.toggleFullbright(false)
    S.toggleFPSBoost(false)
    S.toggleAntilag(false)
    S.toggleFOV(false)
    S.toggleNoSlow(false)
    S.toggleAntiFling(false)
    S.toggleAntiAFK(false)
    S.toggleClickTP(false)
    S.stopSpectate()
    if CFG.AFKSafeZone then S.toggleAFKSafeZone(false) end
end

table.insert(K._conns, LP.CharacterAdded:Connect(function()
    K.waitForCharacter(10)
    task.wait(0.5)
    if CFG.SpeedOn then S.applySpeed() end
    if CFG.JumpOn then S.applyJumpPower() end
    if CFG.InfJump then S.toggleInfJump(true) end
    if CFG.Fly then S.startFly() end
    if CFG.Noclip then S.toggleNoclip(true) end
end))

return S
