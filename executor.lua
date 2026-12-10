-- Kovak HUB v19 - executor
-- Animações próprias, aura, trail, invis real. Gating real: K.canUse("EXECUTOR").
-- Animator: o do próprio Humanoid (criado se faltar) para que a animação replique.

local K = shared.Kovak
local S = {}
K.mods.executor = S

local RS = K.Services.RunService
local CFG = K.CFG
local LP = K.LP
local COLOR = K.ClassColors.EXECUTOR

local animTracks = {}
local animConn
local auraOn, trailOn, invisOn = false, false, false

local function requireExecutor()
    if K.canUse("EXECUTOR") then return true end
    K.notify("Executor", "Recurso exclusivo da classe EXECUTOR.", 4)
    return false
end

local function getAnimator()
    local hum = K.getHum()
    if not hum then return nil end
    local animator = hum:FindFirstChildOfClass("Animator")
    if not animator then
        animator = Instance.new("Animator")
        animator.Parent = hum
    end
    return animator
end

function S.playAnim(id, priority)
    local animator = getAnimator()
    if not animator then return nil end
    local anim = Instance.new("Animation")
    anim.AnimationId = tostring(id)
    local ok, track = pcall(function() return animator:LoadAnimation(anim) end)
    if not ok or not track then return nil end
    track.Priority = priority or Enum.AnimationPriority.Action
    track.Looped = true
    track:Play()
    return track
end

local function stopTrack(name)
    local t = animTracks[name]
    if t then
        pcall(function() t:Stop() end)
        animTracks[name] = nil
    end
end

local function ensureTrack(name, id)
    local t = animTracks[name]
    if not t or not t.IsPlaying then
        stopTrack(name)
        animTracks[name] = S.playAnim(id, Enum.AnimationPriority.Action)
    end
end

function S.startExecutorAnims()
    if not requireExecutor() then return end
    S.stopExecutorAnims()
    animConn = RS.Heartbeat:Connect(function()
        local hum = K.getHum()
        if not hum or hum.Health <= 0 then return end
        local moving = hum.MoveDirection.Magnitude > 0.5
        if CFG.Fly and moving then
            stopTrack("walk")
            stopTrack("idle")
            ensureTrack("fly", CFG.FlyId)
        elseif moving then
            stopTrack("fly")
            stopTrack("idle")
            ensureTrack("walk", CFG.WalkId)
        else
            stopTrack("fly")
            stopTrack("walk")
            ensureTrack("idle", CFG.IdleId)
        end
    end)
end

function S.stopExecutorAnims()
    if animConn then animConn:Disconnect() animConn = nil end
    for name in pairs(animTracks) do stopTrack(name) end
end

function S.setWalkId(id) CFG.WalkId = tostring(id) stopTrack("walk") end
function S.setFlyId(id) CFG.FlyId = tostring(id) stopTrack("fly") end
function S.setIdleId(id) CFG.IdleId = tostring(id) stopTrack("idle") end

-- ===================== Aura / trail =====================

function S.createAura(on)
    if not requireExecutor() then return end
    auraOn = on ~= false
    local char = LP.Character
    if not char then return end
    if auraOn then
        K.createHighlight(char, COLOR, COLOR)
    else
        K.removeHighlight(char)
    end
end

local trailObjects = {}

local function clearTrail()
    for _, o in ipairs(trailObjects) do o:Destroy() end
    trailObjects = {}
end

function S.createTrail(on)
    if not requireExecutor() then return end
    trailOn = on ~= false
    clearTrail()
    if not trailOn then return end
    local root = K.getRoot()
    if not root then return end
    local a0 = Instance.new("Attachment")
    a0.Position = Vector3.new(0, 1.2, 0)
    a0.Parent = root
    local a1 = Instance.new("Attachment")
    a1.Position = Vector3.new(0, -1.2, 0)
    a1.Parent = root
    local trail = Instance.new("Trail")
    trail.Attachment0 = a0
    trail.Attachment1 = a1
    trail.Color = ColorSequence.new(COLOR, Color3.new(0, 0, 0))
    trail.Transparency = NumberSequence.new(0.1, 1)
    trail.LightEmission = 1
    trail.Lifetime = 0.5
    trail.Parent = root
    trailObjects = {a0, a1, trail}
end

-- ===================== Invis real =====================
-- Esconde para todos os clientes só o que replica da sua posse (Transparency etc.).

local invisSaved = {}

function S.startRealInvis(on)
    if not requireExecutor() then return end
    local char = LP.Character
    if not char then return end
    invisOn = on and true or false
    if invisOn then
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") then
                if not invisSaved[d] then
                    invisSaved[d] = {
                        Transparency = d.Transparency, CanCollide = d.CanCollide,
                        CanQuery = d.CanQuery, CanTouch = d.CanTouch,
                    }
                end
                d.Transparency = 1
                d.CanCollide = false
                d.CanQuery = false
                d.CanTouch = false
            elseif d:IsA("Decal") then
                if not invisSaved[d] then invisSaved[d] = {Transparency = d.Transparency} end
                d.Transparency = 1
            end
        end
        local hum = K.getHum()
        if hum then
            invisSaved.__display = hum.DisplayDistanceType
            hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        end
        local h = K.createHighlight(char, Color3.new(0, 0, 0), Color3.new(0, 0, 0))
        if h then
            h.FillTransparency = 1
            h.OutlineTransparency = 1
        end
    else
        for d, s in pairs(invisSaved) do
            if d == "__display" then
                local hum = K.getHum()
                if hum then hum.DisplayDistanceType = s end
            elseif d.Parent then
                for k, v in pairs(s) do d[k] = v end
            end
            invisSaved[d] = nil
        end
        K.removeHighlight(char)
        if auraOn then K.createHighlight(char, COLOR, COLOR) end
    end
end

function S.enablePermanentInstinct()
    if not requireExecutor() then return end
    CFG.ESP = true
    local combat = K.mods.combat
    if combat then combat.startESP() end
end

-- ===================== Respawn =====================

local respawnConn

function S.initRespawn()
    if respawnConn then respawnConn:Disconnect() end
    respawnConn = LP.CharacterAdded:Connect(function()
        K.waitForCharacter(10)
        task.wait(0.5)
        invisSaved = {}
        if auraOn then S.createAura(true) end
        if trailOn then S.createTrail(true) end
        if invisOn then S.startRealInvis(true) end
    end)
    table.insert(K._conns, respawnConn)
end

function S.stopAll()
    S.stopExecutorAnims()
    if invisOn then S.startRealInvis(false) end
    auraOn = false
    local char = LP.Character
    if char then K.removeHighlight(char) end
    clearTrail()
    trailOn = false
end

S.initRespawn()

return S
