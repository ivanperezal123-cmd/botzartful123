-- ══════════════════════════════════════════════════════════════════════════════
-- BOT ARTFUL v3 — limpio, ordenado
-- ══════════════════════════════════════════════════════════════════════════════

-- ── SERVICIOS ─────────────────────────────────────────────────────────────────
local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local CoreGui    = game:GetService("CoreGui")
local TS         = game:GetService("TeleportService")

-- ── LOCAL PLAYER ──────────────────────────────────────────────────────────────
local bot = Players.LocalPlayer
if not bot then
    local tries = 0
    repeat task.wait(0.1); tries = tries + 1; bot = Players.LocalPlayer until bot or tries > 50
end
if not bot then warn("[BOT ARTFUL] No LocalPlayer"); return end

-- ── CONFIG ────────────────────────────────────────────────────────────────────
local SERVER         = "http://127.0.0.1:5757"
local OWNERS         = { "pancho5443", "fran_panp" }
-- Dos wall bots: índice 1 = fotosontosis (base), índice 2 = pedrato527 (offset), índice 3 = antitortas3000
local WALL_BOTS = { "fotosontosis", "pedrato527", "antitortas3000" }
local WALL_BOT_INDEX = 0  -- 0 = no es wall bot
for i, name in ipairs(WALL_BOTS) do
    if bot.Name:lower() == name:lower() then WALL_BOT_INDEX = i; break end
end
local IS_WALL_BOT    = WALL_BOT_INDEX > 0
local WALL_ONLY_USER = WALL_BOTS[1]  -- compatibilidad

local SWING_DIST  = 6
local FOLLOW_DIST = 4
local POLL_RATE   = 0.05
local SWING_CD    = 0.5
local BASE_POS    = Vector3.new(21, 289, -38)

-- ── ANIMACIONES ───────────────────────────────────────────────────────────────
local ANIM_SPAWN        = "rbxassetid://131794393567380"
local ANIM_IDLE         = "rbxassetid://125623626774381"
local ANIM_WALK         = "rbxassetid://79938398981880"
local ANIM_SWING        = "rbxassetid://78618685223511"
local ANIM_DEFAULT_IDLE = "rbxassetid://180435571"   -- Idle 1 R6 fotosontesis

-- ── ESTADO ────────────────────────────────────────────────────────────────────
local mode         = 0
local mainConn     = nil
local moveTracks   = {}
local moveConn     = nil
local lastSpawnId  = 0
local wallMode     = false
local wallRiseConn = nil
local wallFormation = "side"
local idleTrackRef = nil
local noclipConn   = nil
local floatPart    = nil
local floatConn    = nil

-- ── ESTADO DE POSICIÓN DE PARED (para retract+rise) ───────────────────────────
local wallIsUp          = false          -- true = terminó de subir, está en posición alta
local wallFinalX        = 0              -- XZ donde quedó la pared
local wallFinalZ        = 0
local wallFinalY        = 0              -- Y alta (targetY)
local wallStartY_mem    = 0              -- Y de origen (ownerY − 7)
local wallFacingDir_mem = Vector3.new(0, 0, 1)

-- ── OPTIMIZACIÓN ─────────────────────────────────────────────────────────────
task.spawn(function()
    pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
    pcall(function()
        local ugs = UserSettings():GetService("UserGameSettings")
        ugs.SavedQualityLevel    = Enum.SavedQualitySetting.QualityLevel1
        ugs.GraphicsQualityLevel = 1
    end)
    for _, obj in ipairs(workspace:GetDescendants()) do
        task.defer(function()
            pcall(function()
                if obj:IsA("ParticleEmitter") or obj:IsA("Trail")
                    or obj:IsA("Smoke") or obj:IsA("Fire") or obj:IsA("Sparkles") then
                    obj.Enabled = false
                end
                if obj:IsA("BasePart") then obj.CastShadow = false end
            end)
        end)
    end
    workspace.DescendantAdded:Connect(function(obj)
        task.defer(function()
            pcall(function()
                if obj:IsA("ParticleEmitter") or obj:IsA("Trail")
                    or obj:IsA("Smoke") or obj:IsA("Fire") or obj:IsA("Sparkles") then
                    obj.Enabled = false
                end
                if obj:IsA("BasePart") then obj.CastShadow = false end
            end)
        end)
    end)
    local SS = game:GetService("SoundService")
    pcall(function() SS.MasterVolume = 0; SS.AmbientReverb = Enum.ReverbType.NoReverb end)
    for _, s in ipairs(game:GetDescendants()) do
        if s:IsA("Sound") then pcall(function() s.Volume=0; s.RollOffMaxDistance=0; s:Stop() end) end
    end
    game.DescendantAdded:Connect(function(obj)
        if obj:IsA("Sound") then pcall(function() obj.Volume=0; obj.RollOffMaxDistance=0 end) end
    end)
    while true do
        task.wait(3)
        pcall(function() SS.MasterVolume = 0 end)
        pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
        for _, s in ipairs(game:GetDescendants()) do
            if s:IsA("Sound") and (s.Volume > 0 or s.Playing) then
                pcall(function() s.Volume=0; s:Stop() end)
            end
        end
    end
end)

-- ── HTTP ──────────────────────────────────────────────────────────────────────
local _httpFn = nil
do
    local attempts = {
        function() return request end,
        function() return http_request end,
        function() return syn and syn.request end,
        function() return fluxus and fluxus.request end,
        function() return http and http.request end,
        function() return getfenv()["request"] end,
        function() return getfenv()["http_request"] end,
    }
    for _, attempt in ipairs(attempts) do
        local ok, fn = pcall(attempt)
        if ok and type(fn) == "function" then _httpFn = fn; break end
    end
    if _httpFn then print("[BOT ARTFUL] HTTP ✅")
    else warn("[BOT ARTFUL] Sin HTTP — comandos desactivados") end
end

local function httpPost(path, body)
    if not _httpFn then return end
    task.spawn(function()
        pcall(_httpFn, { Url=SERVER..path, Method="POST",
            Headers={["Content-Type"]="application/json"}, Body=body })
    end)
end

local function httpGet(path)
    if not _httpFn then return nil end
    local ok, res = pcall(_httpFn, { Url=SERVER..path, Method="GET" })
    if ok and res and res.StatusCode == 200 then return res.Body end
    return nil
end

-- ── HELPERS ───────────────────────────────────────────────────────────────────
local function getChar()  return bot.Character end
local function getHRP()   local c=getChar(); return c and c:FindFirstChild("HumanoidRootPart") end
local function getHum()   local c=getChar(); return c and c:FindFirstChildOfClass("Humanoid") end

local function getAnimator()
    local hum = getHum(); if not hum then return nil end
    local a = hum:FindFirstChildOfClass("Animator")
    if not a then a = Instance.new("Animator"); a.Parent = hum end
    return a
end

local function loadAnim(id, priority)
    if not id or id == "" then return nil end
    local animator = getAnimator(); if not animator then return nil end
    local anim = Instance.new("Animation")
    anim.AnimationId = id
    local ok, tr = pcall(function() return animator:LoadAnimation(anim) end)
    if not ok then return nil end
    tr.Priority = priority or Enum.AnimationPriority.Action4
    return tr
end

local function isOwnerPlayer(p)
    local n = p.Name:lower()
    for _, o in ipairs(OWNERS) do
        if n == o:lower() then return true end
    end
    return false
end

local function getOwner()
    for _, p in ipairs(Players:GetPlayers()) do
        if isOwnerPlayer(p) then return p end
    end
    return nil
end

local function getIgnoredBots()
    return _G.__IGNORED_BOTS or {}
end

-- ── IDLE R6 DEFAULT (solo Fotosontosis) ───────────────────────────────────────
local function forceDefaultIdle()
    if not IS_WALL_BOT then return end
    pcall(function()
        local hum  = getHum(); if not hum then return end
        local char = getChar(); if not char then return end
        -- Desactivar script Animate del juego
        local animScript = char:FindFirstChild("Animate")
        if animScript then animScript.Enabled = false end
        -- Parar todo
        for _, t in ipairs(hum:GetPlayingAnimationTracks()) do
            pcall(function() t:Stop(0) end)
        end
        -- Cargar idle R6 default
        local animator = getAnimator(); if not animator then return end
        local anim = Instance.new("Animation")
        anim.AnimationId = ANIM_DEFAULT_IDLE
        local ok, tr = pcall(function() return animator:LoadAnimation(anim) end)
        if ok and tr then
            tr.Priority = Enum.AnimationPriority.Idle
            tr.Looped   = true
            tr:Play(0)
            idleTrackRef = tr
        end
    end)
end

-- Loop que mantiene el idle R6 activo siempre
task.spawn(function()
    while true do
        task.wait(1.5)
        if IS_WALL_BOT then
            if not idleTrackRef or not idleTrackRef.IsPlaying then
                forceDefaultIdle()
            end
        end
    end
end)

-- ── TARGETS ───────────────────────────────────────────────────────────────────
local function getNearestTarget()
    local hrp = getHRP(); if not hrp then return nil end
    local ignored = getIgnoredBots()
    local best, bestDist = nil, math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p == bot then continue end
        if isOwnerPlayer(p) then continue end
        if ignored[p.Name:lower()] then continue end
        local c = p.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        if not r then continue end
        local d = (hrp.Position - r.Position).Magnitude
        if d < bestDist then bestDist = d; best = p end
    end
    return best
end

local function getKillerTarget()
    local ignored = getIgnoredBots()
    local best, bestHealth = nil, -1
    for _, p in ipairs(Players:GetPlayers()) do
        if p == bot then continue end
        if isOwnerPlayer(p) then continue end
        if ignored[p.Name:lower()] then continue end
        local team = p.Team and p.Team.Name:lower() or ""
        if not (team:find("killer") or team:find("kill") or team:find("asesino")) then continue end
        local c = p.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        if not r or not hum then continue end
        local hp = hum.Health
        if hp < 400 or hp > 2500 then continue end
        if hp > bestHealth then bestHealth = hp; best = p end
    end
    return best
end

-- ── MOVIMIENTO ────────────────────────────────────────────────────────────────
local function stopMovement()
    if moveConn then moveConn:Disconnect(); moveConn = nil end
    for _, t in pairs(moveTracks) do pcall(function() t:Stop(0) end) end
    moveTracks = {}
end

local function startMovement()
    if IS_WALL_BOT then return end  -- Fotosontosis nunca usa este sistema
    stopMovement()
    local idleTrack = loadAnim(ANIM_IDLE, Enum.AnimationPriority.Idle)
    local walkTrack = loadAnim(ANIM_WALK, Enum.AnimationPriority.Movement)
    if not idleTrack then return end
    moveTracks = { idle = idleTrack, walk = walkTrack }
    pcall(function()
        local hum = getHum()
        if hum then for _, t in ipairs(hum:GetPlayingAnimationTracks()) do t:Stop(0) end end
    end)
    idleTrack:Play(0.15)
    local lastState = "idle"
    moveConn = RunService.Heartbeat:Connect(function()
        local hrp = getHRP(); if not hrp then return end
        local vel   = hrp.AssemblyLinearVelocity
        local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
        local newState = speed >= 0.5 and "walk" or "idle"
        if newState == lastState then return end
        lastState = newState
        if idleTrack.IsPlaying then idleTrack:Stop(0.15) end
        if walkTrack and walkTrack.IsPlaying then walkTrack:Stop(0.15) end
        if newState == "idle" then idleTrack:Play(0.15)
        else
            if walkTrack then walkTrack:Play(0.15) else idleTrack:Play(0.15) end
        end
    end)
end

-- ── SWING ─────────────────────────────────────────────────────────────────────
local swingBusy = false
local lastSwing = 0

local function doSwing()
    if IS_WALL_BOT then return end
    if swingBusy then return end
    if tick() - lastSwing < SWING_CD then return end
    lastSwing = tick()
    swingBusy = true
    local tr = loadAnim(ANIM_SWING, Enum.AnimationPriority.Action4)
    if tr then
        tr:Play(0.1)
        repeat task.wait(0.05) until not tr.IsPlaying or not getChar()
    end
    swingBusy = false
end

local function moveToTarget(targetHRP)
    if IS_WALL_BOT then return end
    local hum = getHum(); if not hum then return end
    if not targetHRP or not targetHRP.Parent then return end
    pcall(function() hum:MoveTo(targetHRP.Position) end)
end

-- ── TP FUNCIONES ──────────────────────────────────────────────────────────────
local function tpToBase()
    local hrp = getHRP(); if not hrp then return end
    pcall(function()
        hrp.CFrame = CFrame.new(BASE_POS)
        hrp.AssemblyLinearVelocity  = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end)
end

local function tpToOwner()
    local owner = getOwner(); if not owner then return end
    local oHRP = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
    local hrp  = getHRP()
    if not oHRP or not hrp then return end
    pcall(function()
        hrp.CFrame = oHRP.CFrame * CFrame.new(2, 0, 0)
        hrp.AssemblyLinearVelocity  = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end)
end

local function doSpawnTP()
    if IS_WALL_BOT then return end
    local owner = getOwner(); if not owner then return end
    local oHRP = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
    local hrp  = getHRP()
    if not oHRP or not hrp then return end
    local frontPos = oHRP.CFrame * CFrame.new(0, 0, -5)
    pcall(function()
        hrp.CFrame = frontPos
        hrp.AssemblyLinearVelocity  = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end)
    task.wait(0.2)
    local tr = loadAnim(ANIM_SPAWN, Enum.AnimationPriority.Action4)
    if tr then
        tr:Play(0.1)
        repeat task.wait(0.05) until not tr.IsPlaying or not getChar()
    end
end

-- ── ANTI-AFK ──────────────────────────────────────────────────────────────────
do
    local VirtualUser = game:GetService("VirtualUser")
    Players.LocalPlayer.Idled:Connect(function()
        VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
        task.wait(1)
        VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
    end)
end

-- ── ELIMINAR OBJETOS DEL MAPA (client-side) ───────────────────────────────────
local function isPlayerChar(obj)
    for _, p in ipairs(Players:GetPlayers()) do
        local c = p.Character
        if c and (obj == c or obj:IsDescendantOf(c)) then return true end
    end
    return false
end

local function tryDestroy(obj)
    if not obj or not obj.Parent then return end
    if obj:IsA("Terrain") or obj:IsA("Camera") then return end
    if isPlayerChar(obj) then return end
    local myChar = getChar()
    if myChar and (obj == myChar or obj:IsDescendantOf(myChar)) then return end
    pcall(function() obj:Destroy() end)
end

task.spawn(function()
    for _, obj in ipairs(workspace:GetChildren()) do tryDestroy(obj) end
end)
workspace.ChildAdded:Connect(function(obj)
    task.defer(function() tryDestroy(obj) end)
end)

-- ── PARED HUMANA (solo wall bots, activa al llamarla) ─────────────────────────
local wallStoredLook = Vector3.new(0, 0, 1)

local FLOAT_NAME   = "__IYFloat_" .. tostring(math.random(100000,999999))
local FLOAT_OFFSET = -3.1

-- Noclip: excluye la float part para que sostenga al personaje
local function startNoclip()
    if noclipConn then noclipConn:Disconnect() end
    noclipConn = RunService.Stepped:Connect(function()
        local char = getChar(); if not char then return end
        for _, child in pairs(char:GetDescendants()) do
            if child:IsA("BasePart") and child.Name ~= FLOAT_NAME then
                child.CanCollide = false
            end
        end
    end)
end

local function stopNoclip()
    if noclipConn then noclipConn:Disconnect(); noclipConn = nil end
end

-- Float idéntico a IY: CanCollide=true para sostener, excluido del noclip
local function startFloat()
    local char = getChar(); if not char then return end
    local hrp  = getHRP(); if not hrp  then return end
    if floatConn  then floatConn:Disconnect(); floatConn = nil end
    if floatPart and floatPart.Parent then floatPart:Destroy() end

    local fp = Instance.new("Part")
    fp.Name         = FLOAT_NAME
    fp.Size         = Vector3.new(2, 0.2, 1.5)
    fp.Transparency = 1
    fp.Anchored     = true
    fp.CanCollide   = true   -- sostiene al personaje
    fp.CFrame       = hrp.CFrame * CFrame.new(0, FLOAT_OFFSET, 0)
    fp.Parent       = char
    floatPart       = fp

    floatConn = RunService.Heartbeat:Connect(function()
        local h = getHRP()
        if not h or not fp or not fp.Parent then
            if floatConn then floatConn:Disconnect(); floatConn = nil end
            return
        end
        fp.CFrame = h.CFrame * CFrame.new(0, FLOAT_OFFSET, 0)
    end)
end

local function stopFloat()
    if floatConn then floatConn:Disconnect(); floatConn = nil end
    if floatPart and floatPart.Parent then floatPart:Destroy() end
    floatPart = nil
end

local function activateWall(storedLook, formation)
    if not IS_WALL_BOT then return end

    local owner = getOwner()
    if not owner then task.delay(2, function() activateWall(storedLook, formation) end); return end

    local oHRP = owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
    local hrp  = getHRP()
    local hum  = getHum()
    if not oHRP or not hrp or not hum then
        task.delay(1, function() activateWall(storedLook, formation) end); return
    end

    if wallRiseConn then wallRiseConn:Disconnect(); wallRiseConn = nil end

    forceDefaultIdle()
    pcall(function() hum.WalkSpeed = 0; hum.JumpPower = 0 end)
    stopFloat()   -- desactivar float durante la subida
    startNoclip()

    -- Direccion guardada al presionar Q (aplanada en Y)
    local sv = storedLook or wallStoredLook
    local flatStored = Vector3.new(sv.X, 0, sv.Z)
    if flatStored.Magnitude < 0.01 then flatStored = Vector3.new(0, 0, 1) end
    flatStored = flatStored.Unit

    -- Formacion activa
    local fmt = formation or wallFormation

    -- Posicion base: 5 studs al frente del owner
    local baseX = oHRP.Position.X + flatStored.X * 5
    local baseZ = oHRP.Position.Z + flatStored.Z * 5

    -- Offset por formación + índice del bot
    local offsetX, offsetZ, offsetY_target = 0, 0, 0
    if fmt == "side" then
        -- Al lado: perpendicular al look, centrado en bot2
        -- bot1 = -8, bot2 = 0, bot3 = +8  (más espacio para el del medio)
        local perpVec = Vector3.new(-flatStored.Z, 0, flatStored.X)
        local sideOff = (WALL_BOT_INDEX - 2) * 9.5
        offsetX = perpVec.X * sideOff
        offsetZ = perpVec.Z * sideOff
    elseif fmt == "stack" then
        -- Uno encima del otro: 7 studs por índice (deja ~2 studs de margen)
        -- bot1 = +0, bot2 = +7, bot3 = +14
        offsetY_target = (WALL_BOT_INDEX - 1) * 7
    end

    local wallX   = baseX + offsetX
    local wallZ   = baseZ + offsetZ
    local startY  = oHRP.Position.Y - 7
    local targetY = oHRP.Position.Y + offsetY_target

    -- La pared mira HACIA ATRAS (hacia el owner) = -flatStored
    local facingDir = Vector3.new(-flatStored.X, 0, -flatStored.Z)

    pcall(function() hrp.Anchored = false end)

    -- TP directo a la posición de inicio (7 studs abajo)
    pcall(function()
        hrp.CFrame = CFrame.new(
            Vector3.new(wallX, startY, wallZ),
            Vector3.new(wallX, startY, wallZ) + facingDir
        )
        hrp.AssemblyLinearVelocity  = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end)

    local bp = hrp:FindFirstChild("__WallBP")
    if bp then bp:Destroy() end
    bp          = Instance.new("BodyPosition")
    bp.Name     = "__WallBP"
    bp.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bp.D        = 1000
    bp.P        = 1e6
    bp.Position = Vector3.new(wallX, startY, wallZ)
    bp.Parent   = hrp

    local bg = hrp:FindFirstChild("__WallBG")
    if bg then bg:Destroy() end
    bg           = Instance.new("BodyGyro")
    bg.Name      = "__WallBG"
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.D         = 500
    bg.P         = 1e6
    bg.CFrame    = CFrame.new(Vector3.zero, facingDir)
    bg.Parent    = hrp

    local currentY = startY

    wallRiseConn = RunService.Heartbeat:Connect(function(dt)
        if not hrp or not hrp.Parent then return end

        -- Si el owner murió durante la subida → cancelar y volver a esperar señal
        local ownerStillAlive = (function()
            local o = getOwner()
            if not o then return false end
            local oChar = o.Character
            local oHum  = oChar and oChar:FindFirstChildOfClass("Humanoid")
            return oHum and oHum.Health > 0
        end)()

        if not ownerStillAlive then
            wallRiseConn:Disconnect(); wallRiseConn = nil
            pcall(function()
                if bp and bp.Parent then bp:Destroy() end
                if bg and bg.Parent then bg:Destroy() end
            end)
            httpPost("/artful/wall" .. WALL_BOT_INDEX, '{"active":false}')
            startFloat()
            forceDefaultIdle()
            return
        end

        if currentY < targetY then
            currentY = math.min(currentY + 2.2 * dt, targetY)
            pcall(function() bp.Position = Vector3.new(wallX, currentY, wallZ) end)
        else
            wallRiseConn:Disconnect(); wallRiseConn = nil
            pcall(function()
                if bp and bp.Parent then bp:Destroy() end
                if bg and bg.Parent then bg:Destroy() end
                hrp.CFrame = CFrame.new(
                    Vector3.new(wallX, targetY, wallZ),
                    Vector3.new(wallX, targetY, wallZ) + facingDir
                )
                hrp.AssemblyLinearVelocity  = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end)
            startFloat()
            httpPost("/artful/wall" .. WALL_BOT_INDEX, '{"active":false}')
            forceDefaultIdle()
            -- Guardar posición final para poder hacer retract+rise después
            wallFinalX        = wallX
            wallFinalZ        = wallZ
            wallFinalY        = targetY
            wallStartY_mem    = startY
            wallFacingDir_mem = facingDir
            wallIsUp          = true
            -- Notificar al servidor que este bot terminó de subir (para el portal)
            task.spawn(function()
                local finalHRP = getHRP()
                if finalHRP then
                    local pos = finalHRP.Position
                    local lv  = finalHRP.CFrame.LookVector
                    -- bot1 (fotosontosis) → fase 1 terminada
                    -- bot2 (pedrato527)   → fase 2 terminada + ready=true para que el owner pueda TPear
                    if WALL_BOT_INDEX == 1 then
                        httpPost("/artful/portal", string.format(
                            '{"fase":1,"lx":%.4f,"ly":%.4f,"lz":%.4f,"px":%.3f,"py":%.3f,"pz":%.3f}',
                            lv.X, lv.Y, lv.Z, pos.X, pos.Y, pos.Z))
                    elseif WALL_BOT_INDEX == 2 then
                        httpPost("/artful/portal", string.format(
                            '{"fase":2,"lx":%.4f,"ly":%.4f,"lz":%.4f,"px":%.3f,"py":%.3f,"pz":%.3f,"ready":true}',
                            lv.X, lv.Y, lv.Z, pos.X, pos.Y, pos.Z))
                    end
                end
            end)
        end
    end)
end

-- ── PARED EN POSICIÓN DEL MAPA (portal: pedrato sube donde el owner hizo click)
local function activateWallAtPos(wx, wy, wz, clickDirX, clickDirZ, formation)
    if not IS_WALL_BOT then return end

    local hrp = getHRP()
    local hum = getHum()
    if not hrp or not hum then return end

    if wallRiseConn then wallRiseConn:Disconnect(); wallRiseConn = nil end

    forceDefaultIdle()
    pcall(function() hum.WalkSpeed = 0; hum.JumpPower = 0 end)
    stopFloat()
    startNoclip()

    -- clickDir = dirección owner→destino; pedrato mira hacia el owner = -clickDir
    local clickDir = Vector3.new(clickDirX, 0, clickDirZ)
    if clickDir.Magnitude < 0.01 then clickDir = Vector3.new(0, 0, 1) end
    clickDir = clickDir.Unit
    local facingDir = clickDir  -- pedrato mira hacia afuera (owner queda atrás)

    local wallX   = wx
    local wallZ   = wz
    local owner   = getOwner()
    local oHRP    = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
    local ownerY  = oHRP and oHRP.Position.Y or wy
    local startY  = ownerY - 7
    local targetY = ownerY

    pcall(function() hrp.Anchored = false end)
    pcall(function()
        hrp.CFrame = CFrame.new(
            Vector3.new(wallX, startY, wallZ),
            Vector3.new(wallX, startY, wallZ) + facingDir
        )
        hrp.AssemblyLinearVelocity  = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end)

    local bp = hrp:FindFirstChild("__WallBP")
    if bp then bp:Destroy() end
    bp          = Instance.new("BodyPosition")
    bp.Name     = "__WallBP"
    bp.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bp.D        = 1000; bp.P = 1e6
    bp.Position = Vector3.new(wallX, startY, wallZ)
    bp.Parent   = hrp

    local bg = hrp:FindFirstChild("__WallBG")
    if bg then bg:Destroy() end
    bg           = Instance.new("BodyGyro")
    bg.Name      = "__WallBG"
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.D         = 500; bg.P = 1e6
    bg.CFrame    = CFrame.new(Vector3.zero, facingDir)
    bg.Parent    = hrp

    local currentY = startY

    wallRiseConn = RunService.Heartbeat:Connect(function(dt)
        if not hrp or not hrp.Parent then return end
        if currentY < targetY then
            currentY = math.min(currentY + 2.2 * dt, targetY)
            pcall(function() bp.Position = Vector3.new(wallX, currentY, wallZ) end)
        else
            wallRiseConn:Disconnect(); wallRiseConn = nil
            pcall(function()
                if bp and bp.Parent then bp:Destroy() end
                if bg and bg.Parent then bg:Destroy() end
                hrp.CFrame = CFrame.new(
                    Vector3.new(wallX, targetY, wallZ),
                    Vector3.new(wallX, targetY, wallZ) + facingDir
                )
                hrp.AssemblyLinearVelocity  = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end)
            startFloat()
            forceDefaultIdle()
            -- Guardar posición final
            wallFinalX        = wallX
            wallFinalZ        = wallZ
            wallFinalY        = targetY
            wallStartY_mem    = startY
            wallFacingDir_mem = facingDir
            wallIsUp          = true
            -- Notificar al servidor: pedrato terminó → ready para TP del owner
            task.spawn(function()
                local finalHRP = getHRP()
                if finalHRP then
                    local pos = finalHRP.Position
                    local lv  = finalHRP.CFrame.LookVector
                    httpPost("/artful/portal", string.format(
                        '{"fase":2,"lx":%.4f,"lz":%.4f,"px":%.3f,"py":%.3f,"pz":%.3f,"ready":true}',
                        lv.X, lv.Z, pos.X, pos.Y, pos.Z))
                end
            end)
        end
    end)
end

-- ── RETRACT + RISE ────────────────────────────────────────────────────────────
-- Cuando el bot ya está arriba y recibe una nueva señal de Q:
--   1. Baja 17 studs desde su Y actual a 10 studs/seg (mismo XZ)
--   2. Al llegar abajo, llama activateWall normal con el nuevo look vector
local function retractAndRise(lx, ly, lz)
    if not IS_WALL_BOT then return end

    local hrp = getHRP()
    local hum = getHum()
    if not hrp or not hum then return end

    if wallRiseConn then wallRiseConn:Disconnect(); wallRiseConn = nil end

    stopFloat()
    startNoclip()
    forceDefaultIdle()
    pcall(function() hum.WalkSpeed = 0; hum.JumpPower = 0 end)

    local bp = hrp:FindFirstChild("__WallBP")
    if bp then bp:Destroy() end
    bp          = Instance.new("BodyPosition")
    bp.Name     = "__WallBP"
    bp.MaxForce = Vector3.new(1e9, 1e9, 1e9)
    bp.D        = 1000; bp.P = 1e6
    bp.Position = Vector3.new(wallFinalX, wallFinalY, wallFinalZ)
    bp.Parent   = hrp

    local bg = hrp:FindFirstChild("__WallBG")
    if bg then bg:Destroy() end
    bg           = Instance.new("BodyGyro")
    bg.Name      = "__WallBG"
    bg.MaxTorque = Vector3.new(1e9, 1e9, 1e9)
    bg.D         = 500; bg.P = 1e6
    bg.CFrame    = CFrame.new(Vector3.zero, wallFacingDir_mem)
    bg.Parent    = hrp

    local curY    = wallFinalY
    local targetY = wallFinalY - 25  -- bajar 25 studs desde donde está

    wallRiseConn = RunService.Heartbeat:Connect(function(dt)
        if not hrp or not hrp.Parent then return end

        if curY > targetY then
            -- Bajando a 10 studs/seg
            curY = math.max(curY - 10 * dt, targetY)
            pcall(function() bp.Position = Vector3.new(wallFinalX, curY, wallFinalZ) end)
        else
            -- Llegó abajo → limpiar y hacer aparición normal
            wallRiseConn:Disconnect(); wallRiseConn = nil
            pcall(function()
                if bp and bp.Parent then bp:Destroy() end
                if bg and bg.Parent then bg:Destroy() end
            end)
            wallIsUp = false
            activateWall(Vector3.new(lx, ly, lz), wallFormation)
        end
    end)
end

-- ── LOOP PRINCIPAL ────────────────────────────────────────────────────────────
local function stopMain()
    if mainConn then mainConn:Disconnect(); mainConn = nil end
    local hum = getHum()
    if hum then hum.WalkSpeed = 16 end
end

local function startMain()
    if IS_WALL_BOT then return end
    stopMain()
    mainConn = RunService.Heartbeat:Connect(function(dt)
        if mode == 0 then return end
        local hrp = getHRP(); if not hrp then return end
        local hum = getHum(); if not hum then return end

        if mode == 1 then
            local owner = getOwner()
            local target = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
            if target then
                local dist = (hrp.Position - target.Position).Magnitude
                if dist > FOLLOW_DIST then
                    hum.WalkSpeed = 20
                    pcall(function() hum:MoveTo(target.Position) end)
                else
                    hum.WalkSpeed = 16
                    pcall(function() hum:MoveTo(hrp.Position) end)
                end
            end
        elseif mode == 2 then
            local p = getNearestTarget()
            local target = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
            if target then
                local dist = (hrp.Position - target.Position).Magnitude
                if dist <= SWING_DIST then
                    hum.WalkSpeed = 16
                    pcall(function() hum:MoveTo(hrp.Position) end)
                    task.spawn(doSwing)
                else
                    hum.WalkSpeed = 22
                    moveToTarget(target)
                end
            end
        elseif mode == 3 then
            local p = getKillerTarget()
            local target = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
            if target then
                local dist = (hrp.Position - target.Position).Magnitude
                if dist <= SWING_DIST then
                    hum.WalkSpeed = 16
                    pcall(function() hum:MoveTo(hrp.Position) end)
                    task.spawn(doSwing)
                else
                    hum.WalkSpeed = 22
                    moveToTarget(target)
                end
            end
        end
    end)
end

-- ── POLL SERVIDOR ─────────────────────────────────────────────────────────────
task.spawn(function()
    while true do
        task.wait(POLL_RATE)

        -- Spawn trigger — bots no-wall
        if not IS_WALL_BOT then
            local spawnBody = httpGet("/artful/spawn")
            if spawnBody then
                local id      = tonumber(spawnBody:match('"id"%s*:%s*(%d+)')) or 0
                local trigger = spawnBody:find('"trigger"%s*:%s*true') ~= nil
                if trigger and id > lastSpawnId then
                    lastSpawnId = id
                    task.spawn(doSpawnTP)
                end
            end
        else
            local spawnBody = httpGet("/artful/spawn")
            if spawnBody then
                local id = tonumber(spawnBody:match('"id"%s*:%s*(%d+)')) or 0
                if id > lastSpawnId then lastSpawnId = id end
            end
        end

        -- Modo — Fotosontosis ignora
        if not IS_WALL_BOT then
            local modeBody = httpGet("/artful/mode")
            if modeBody then
                local m = tonumber(modeBody:match('"mode"%s*:%s*(%d+)'))
                if m ~= nil and m ~= mode then
                    mode = m
                    if mode == 0 then stopMain()
                    else startMovement(); startMain() end
                end
            end
        end

        -- TP al owner
        local tpBody = httpGet("/artful/tp")
        if tpBody and tpBody:find('"tp"%s*:%s*true') then
            tpToOwner()
            httpPost("/artful/tp", '{"tp":false}')
        end

        -- TP a base
        local tpBaseBody = httpGet("/artful/tpbase")
        if tpBaseBody and tpBaseBody:find('"tp"%s*:%s*true') then
            tpToBase()
            httpPost("/artful/tpbase", '{"tp":false}')
        end

        -- Anims
        if not IS_WALL_BOT then
            local animBody = httpGet("/artful/anims")
            if animBody and animBody:find('"start"%s*:%s*true') then
                startMovement()
                httpPost("/artful/anims", '{"start":false}')
            end
        end

        -- Pared — cada bot escucha SU PROPIO endpoint para evitar carreras
        if IS_WALL_BOT then
            local myEndpoint = "/artful/wall" .. WALL_BOT_INDEX
            local wallBody = httpGet(myEndpoint)
            if wallBody and wallBody:find('"active"%s*:%s*true') then
                if not wallRiseConn then
                    local lx  = tonumber(wallBody:match('"lx"%s*:%s*([%-%.%d]+)')) or 0
                    local ly  = tonumber(wallBody:match('"ly"%s*:%s*([%-%.%d]+)')) or 0
                    local lz  = tonumber(wallBody:match('"lz"%s*:%s*([%-%.%d]+)')) or 1
                    local fmt = wallBody:match('"formation"%s*:%s*"([^"]+)"') or "side"
                    wallStoredLook = Vector3.new(lx, ly, lz)
                    wallFormation  = fmt
                    if wallIsUp then
                        -- Ya está arriba → baja a 2.2/s y vuelve a subir en nueva pos
                        wallIsUp = false  -- marcar antes de spawn para evitar doble disparo
                        task.spawn(function() retractAndRise(lx, ly, lz) end)
                    else
                        activateWall(wallStoredLook, wallFormation)
                    end
                end
            end

            -- PORTAL: fotosontosis (bot1) → sube como pared 1 stud adelante del owner
            if WALL_BOT_INDEX == 1 then
                local coverBody = httpGet("/artful/portal/cover")
                if coverBody and coverBody:find('"active"%s*:%s*true') then
                    if not wallRiseConn then
                        httpPost("/artful/portal/cover", '{"active":false}')
                        task.spawn(function()
                            local owner = getOwner()
                            local oHRP  = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
                            local hrp   = getHRP()
                            local hum   = getHum()
                            if not oHRP or not hrp or not hum then return end

                            local lx = tonumber(coverBody:match('"lx"%s*:%s*([%-%.%d]+)')) or 0
                            local lz = tonumber(coverBody:match('"lz"%s*:%s*([%-%.%d]+)')) or 1
                            local lookDir = Vector3.new(lx, 0, lz)
                            if lookDir.Magnitude < 0.01 then lookDir = oHRP.CFrame.LookVector end
                            lookDir = lookDir.Unit
                            local facingBack = lookDir  -- fotoson mira hacia afuera (owner queda atrás)

                            -- Posición: 1 stud adelante del owner
                            local wallX   = oHRP.Position.X + lookDir.X * 1
                            local wallZ   = oHRP.Position.Z + lookDir.Z * 1
                            local startY  = oHRP.Position.Y - 7
                            local targetY = oHRP.Position.Y

                            if wallRiseConn then wallRiseConn:Disconnect(); wallRiseConn = nil end
                            forceDefaultIdle()
                            pcall(function() hum.WalkSpeed = 0; hum.JumpPower = 0 end)
                            stopFloat()
                            startNoclip()
                            pcall(function() hrp.Anchored = false end)
                            pcall(function()
                                hrp.CFrame = CFrame.new(
                                    Vector3.new(wallX, startY, wallZ),
                                    Vector3.new(wallX, startY, wallZ) + facingBack
                                )
                                hrp.AssemblyLinearVelocity  = Vector3.zero
                                hrp.AssemblyAngularVelocity = Vector3.zero
                            end)

                            local bp = hrp:FindFirstChild("__WallBP")
                            if bp then bp:Destroy() end
                            bp = Instance.new("BodyPosition")
                            bp.Name = "__WallBP"; bp.MaxForce = Vector3.new(1e9,1e9,1e9)
                            bp.D = 1000; bp.P = 1e6
                            bp.Position = Vector3.new(wallX, startY, wallZ)
                            bp.Parent = hrp

                            local bg = hrp:FindFirstChild("__WallBG")
                            if bg then bg:Destroy() end
                            bg = Instance.new("BodyGyro")
                            bg.Name = "__WallBG"; bg.MaxTorque = Vector3.new(1e9,1e9,1e9)
                            bg.D = 500; bg.P = 1e6
                            bg.CFrame = CFrame.new(Vector3.zero, facingBack)
                            bg.Parent = hrp

                            local currentY = startY
                            wallRiseConn = RunService.Heartbeat:Connect(function(dt)
                                if not hrp or not hrp.Parent then return end
                                if currentY < targetY then
                                    currentY = math.min(currentY + 2.2 * dt, targetY)
                                    pcall(function() bp.Position = Vector3.new(wallX, currentY, wallZ) end)
                                else
                                    wallRiseConn:Disconnect(); wallRiseConn = nil
                                    pcall(function()
                                        if bp and bp.Parent then bp:Destroy() end
                                        if bg and bg.Parent then bg:Destroy() end
                                        hrp.CFrame = CFrame.new(
                                            Vector3.new(wallX, targetY, wallZ),
                                            Vector3.new(wallX, targetY, wallZ) + facingBack
                                        )
                                        hrp.AssemblyLinearVelocity  = Vector3.zero
                                        hrp.AssemblyAngularVelocity = Vector3.zero
                                    end)
                                    startFloat()
                                    forceDefaultIdle()
                                    print("[PORTAL] fotosontosis cubre al owner ✅")
                                end
                            end)
                        end)
                    end
                end
            end

            -- PORTAL: pedrato527 (bot2) → sube en la coordenada del mapa clicada
            if WALL_BOT_INDEX == 2 then
                local w2pBody = httpGet("/artful/wall2portal")
                if w2pBody and w2pBody:find('"active"%s*:%s*true') then
                    if not wallRiseConn then
                        httpPost("/artful/wall2portal", '{"active":false}')
                        local lx = tonumber(w2pBody:match('"lx"%s*:%s*([%-%.%d]+)')) or 0
                        local lz = tonumber(w2pBody:match('"lz"%s*:%s*([%-%.%d]+)')) or 1
                        local wx = tonumber(w2pBody:match('"wx"%s*:%s*([%-%.%d]+)')) or 0
                        local wy = tonumber(w2pBody:match('"wy"%s*:%s*([%-%.%d]+)')) or 0
                        local wz = tonumber(w2pBody:match('"wz"%s*:%s*([%-%.%d]+)')) or 0
                        local fmt = w2pBody:match('"formation"%s*:%s*"([^"]+)"') or "side"
                        -- Subida en la posición del mapa, mirando hacia el owner (-clickDir)
                        task.spawn(function()
                            activateWallAtPos(wx, wy, wz, lx, lz, fmt)
                        end)
                    end
                end
            end
        end

        -- Salir
        local leaveBody = httpGet("/artful/leave")
        if leaveBody and leaveBody:find('"leave"%s*:%s*true') then
            httpPost("/artful/leave", '{"leave":false}')
            task.wait(0.2)
            pcall(function() Players.LocalPlayer:Kick("bot leave") end)
        end

        -- Rejoin
        local rejoinBody = httpGet("/artful/rejoin")
        if rejoinBody and rejoinBody:find('"rejoin"%s*:%s*true') then
            httpPost("/artful/rejoin", '{"rejoin":false}')
            task.wait(0.1)
            local ok = pcall(function()
                TS:TeleportToPlaceInstance(game.PlaceId, game.JobId, Players.LocalPlayer)
            end)
            if not ok then
                pcall(function() TS:Teleport(game.PlaceId, Players.LocalPlayer) end)
            end
        end
    end
end)

-- ── RESPAWN / STARTUP ─────────────────────────────────────────────────────────
bot.CharacterAdded:Connect(function(char)
    local hrp = char:WaitForChild("HumanoidRootPart", 5)
    if hrp then hrp.Anchored = true end

    -- Desconectar wallRiseConn correctamente (no solo nil)
    if wallRiseConn then wallRiseConn:Disconnect(); wallRiseConn = nil end
    wallIsUp = false   -- pared se resetea al morir

    -- Limpiar servidor para que no re-active la pared al respawnear
    if IS_WALL_BOT then
        httpPost("/artful/wall" .. WALL_BOT_INDEX, '{"active":false}')
    end

    task.wait(0.5)
    idleTrackRef = nil
    stopFloat()
    stopNoclip()
    startNoclip()
    if hrp then hrp.Anchored = false end
    startFloat()
    if IS_WALL_BOT then
        forceDefaultIdle()
        wallMode = true
        -- Sin actividad: bajar a Y=-9 a 8 studs/seg
        task.spawn(function()
            local h = getHRP()
            if not h then return end
            local targetX = h.Position.X
            local targetZ = h.Position.Z
            local idleY   = -9
            local curY2   = h.Position.Y

            local bp2 = h:FindFirstChild("__WallBP")
            if bp2 then bp2:Destroy() end
            bp2 = Instance.new("BodyPosition")
            bp2.Name = "__WallBP"; bp2.MaxForce = Vector3.new(1e9,1e9,1e9)
            bp2.D = 1000; bp2.P = 1e6
            bp2.Position = Vector3.new(targetX, curY2, targetZ)
            bp2.Parent = h

            local idleConn
            idleConn = RunService.Heartbeat:Connect(function(dt)
                if not h or not h.Parent then idleConn:Disconnect(); return end
                if curY2 > idleY then
                    curY2 = math.max(curY2 - 8 * dt, idleY)
                    pcall(function() bp2.Position = Vector3.new(targetX, curY2, targetZ) end)
                else
                    idleConn:Disconnect()
                    pcall(function()
                        if bp2 and bp2.Parent then bp2:Destroy() end
                        h.CFrame = CFrame.new(targetX, idleY, targetZ)
                        h.AssemblyLinearVelocity  = Vector3.zero
                        h.AssemblyAngularVelocity = Vector3.zero
                    end)
                end
            end)
        end)
    else
        stopMovement()
        if mode > 0 then startMovement() end
    end
end)

task.spawn(function()
    task.wait(1.5)
    startNoclip()
    startFloat()   -- float desde el arranque
    if IS_WALL_BOT then
        forceDefaultIdle()
        wallMode = true
    else
        startMovement()
    end
end)

print("[BOT ARTFUL v3] Cargado ✅ | wall_bot=" .. tostring(IS_WALL_BOT) .. " | index=" .. WALL_BOT_INDEX)