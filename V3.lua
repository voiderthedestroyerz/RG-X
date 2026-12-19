-- oh noes,vibecoded
--anyways,this is both vibecoded and non-vibecoded.
--[[
=========================================================================================================================
FPS-X V3 (Realistic Storm & Graphics Edition)
Original V2 by VOIDERTHEDESTROYER | Upgraded with Dynamic Occluded Rain, Splashes, Storm Lighting & Wet Surfaces.
Use at your own risk. Strictly for educational purposes only.
=========================================================================================================================

STRUCTURE
  0. Guard / Cleanup of previous instance
  1. Services & camera tracking
  2. Configuration
  3. Lighting & atmosphere engine (with full state backup)
  4. Weather engine: rain, splashes, storm audio, lightning
  5. Performance engine: time-sliced frustum culling + wet surfaces
  6. Cleanup & state restoration
=========================================================================================================================
]]

-- ======================================================================================================================
-- 0. GUARD: PREVENT DOUBLE-LOAD & CLEAN UP PREVIOUS INSTANCE
-- ======================================================================================================================
if getgenv then
    if getgenv().__FPS_X_V2_CLEANUP then
        pcall(getgenv().__FPS_X_V2_CLEANUP)
    end
    if getgenv().__FPS_X_V2_LOADED then
        return
    end
    getgenv().__FPS_X_V2_LOADED = true
end

-- ======================================================================================================================
-- 1. SERVICES & CAMERA TRACKING
-- ======================================================================================================================
local function getSvc(name)
    local svc = game:GetService(name)
    return cloneref and cloneref(svc) or svc
end

local Players      = getSvc("Players")
local Lighting     = getSvc("Lighting")
local RunService   = getSvc("RunService")
local Workspace    = getSvc("Workspace")
local SoundService = getSvc("SoundService")
local Debris       = getSvc("Debris")

local Camera = Workspace.CurrentCamera
local camConn = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    if Workspace.CurrentCamera then
        Camera = Workspace.CurrentCamera
    end
end)

-- ======================================================================================================================
-- 2. CONFIGURATION
-- ======================================================================================================================
local CONFIG = {
    -- Weather & storm realism
    EnableRain        = true,
    RainIntensity     = 1.0,   -- 0.5 = light drizzle, 1.0 = heavy rain, 1.5 = torrential storm
    WindDirection     = Vector3.new(14, -78, 8),
    EnableSplashes    = true,
    EnableWetSurfaces = true,
    EnableStormAudio  = true,
    EnableLightning   = true,

    -- Graphics
    ClockTime          = 15.2, -- Overcast afternoon
    Brightness         = 1.35,
    ShadowSoftness     = 0.65,
    EnableDepthOfField = false,
    EnableTerrainGrass = true,

    -- Performance culling
    BatchSize            = 250,
    LightDistanceFront   = 145,
    LightDistanceBehind  = 45,
    ShadowDistanceFront  = 95,
    ShadowDistanceBehind = 30,
    ParticleDistance     = 110,
}

-- ======================================================================================================================
-- 3. LIGHTING & ATMOSPHERE ENGINE (WITH FULL STATE BACKUP)
-- ======================================================================================================================
local backupLightingProps = {
    GlobalShadows            = Lighting.GlobalShadows,
    Brightness               = Lighting.Brightness,
    Ambient                  = Lighting.Ambient,
    OutdoorAmbient           = Lighting.OutdoorAmbient,
    ColorShift_Top           = Lighting.ColorShift_Top,
    ColorShift_Bottom        = Lighting.ColorShift_Bottom,
    EnvironmentDiffuseScale  = Lighting.EnvironmentDiffuseScale,
    EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
    ShadowSoftness           = Lighting.ShadowSoftness,
    ClockTime                = Lighting.ClockTime,
}

local createdInstances      = {}
local hiddenExistingEffects = {}
local isApplyingLighting    = false
local baseBrightness        = CONFIG.Brightness
local baseOutdoorAmbient    = Color3.fromRGB(92, 102, 118)

pcall(function()
    if sethiddenproperty then
        sethiddenproperty(Lighting, "Technology", Enum.Technology.Future)
    else
        Lighting.Technology = Enum.Technology.Future
    end
end)

local function applyLighting()
    if isApplyingLighting then return end
    isApplyingLighting = true

    Lighting.GlobalShadows            = true
    Lighting.Brightness               = baseBrightness
    Lighting.Ambient                  = Color3.fromRGB(48, 54, 64)
    Lighting.OutdoorAmbient           = baseOutdoorAmbient
    Lighting.ColorShift_Top           = Color3.fromRGB(165, 180, 200)
    Lighting.ColorShift_Bottom        = Color3.fromRGB(85, 98, 115)
    Lighting.EnvironmentDiffuseScale  = 0.75
    Lighting.EnvironmentSpecularScale = 1.0 -- Boosts wet specular reflections
    Lighting.ShadowSoftness           = CONFIG.ShadowSoftness
    Lighting.ClockTime                = CONFIG.ClockTime

    isApplyingLighting = false
end

applyLighting()

-- Disable existing post effects and remove existing Sky/Atmosphere
for _, child in ipairs(Lighting:GetChildren()) do
    if child:IsA("PostEffect") then
        if child.Enabled then
            hiddenExistingEffects[child] = true
            child.Enabled = false
        end
    elseif child:IsA("Sky") or child:IsA("Atmosphere") then
        hiddenExistingEffects[child] = child.Parent
        child.Parent = nil
    end
end

local function makeEffect(className, props)
    local inst = Instance.new(className)
    for k, v in pairs(props) do
        inst[k] = v
    end
    inst.Parent = Lighting
    table.insert(createdInstances, inst)
    return inst
end

makeEffect("Atmosphere", {
    Density = 0.44,
    Offset  = 0.10,
    Color   = Color3.fromRGB(145, 158, 175),
    Decay   = Color3.fromRGB(72, 82, 96),
    Glare   = 0.05,
    Haze    = 2.35,
})

makeEffect("Sky", {
    CelestialBodiesShown = false,
    StarCount            = 0,
})

makeEffect("BloomEffect", {
    Intensity = 0.35,
    Size      = 26,
    Threshold = 1.65,
})

makeEffect("ColorCorrectionEffect", {
    Brightness = -0.02,
    Contrast   = 0.14,
    Saturation = -0.16,
    TintColor  = Color3.fromRGB(228, 238, 250),
})

if CONFIG.EnableDepthOfField then
    makeEffect("DepthOfFieldEffect", {
        FarIntensity  = 0.16,
        FocusDistance = 45,
        InFocusRadius = 50,
        NearIntensity = 0,
    })
end

-- Storm water tuning
local Terrain = Workspace:FindFirstChildOfClass("Terrain")
local backupWater = {}
if Terrain then
    backupWater = {
        WaterWaveSize     = Terrain.WaterWaveSize,
        WaterWaveSpeed    = Terrain.WaterWaveSpeed,
        WaterReflectance  = Terrain.WaterReflectance,
        WaterTransparency = Terrain.WaterTransparency,
        WaterColor        = Terrain.WaterColor,
    }
    Terrain.WaterWaveSize     = 0.42
    Terrain.WaterWaveSpeed    = 18
    Terrain.WaterReflectance  = 0.92
    Terrain.WaterTransparency = 0.25
    Terrain.WaterColor        = Color3.fromRGB(28, 46, 58)
end

local lightingConn = Lighting.Changed:Connect(function(prop)
    if not isApplyingLighting and backupLightingProps[prop] ~= nil then
        applyLighting()
    end
end)

-- ======================================================================================================================
-- 4. WEATHER ENGINE: RAIN, SPLASHES, STORM AUDIO & LIGHTNING
-- ======================================================================================================================
local rainPart, splashPart, rainSound
local rainThreads = {}
local isIndoors   = false

local rayParams = RaycastParams.new()
rayParams.FilterType  = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = false

local function updateRaycastFilter()
    local ignoreList = {}
    if rainPart   then table.insert(ignoreList, rainPart)   end
    if splashPart then table.insert(ignoreList, splashPart) end
    local localPlayer = Players.LocalPlayer
    if localPlayer and localPlayer.Character then
        table.insert(ignoreList, localPlayer.Character)
    end
    rayParams.FilterDescendantsInstances = ignoreList
end

if CONFIG.EnableRain then
    -- 4.1 Sky rain volume (follows camera)
    rainPart = Instance.new("Part")
    rainPart.Name         = "__FPSX_RainVolume"
    rainPart.Size         = Vector3.new(95, 2, 95)
    rainPart.Anchored     = true
    rainPart.CanCollide   = false
    rainPart.CanQuery     = false
    rainPart.CanTouch     = false
    rainPart.Transparency = 1
    rainPart.CastShadow   = false
    rainPart.Parent       = Workspace
    table.insert(createdInstances, rainPart)

    -- Primary sharp rain streaks
    local mainRain = Instance.new("ParticleEmitter")
    mainRain.Texture           = "rbxassetid://241876428"
    mainRain.Rate              = math.floor(420 * CONFIG.RainIntensity)
    mainRain.Lifetime          = NumberRange.new(0.65, 0.95)
    mainRain.Speed             = NumberRange.new(75, 95)
    mainRain.Acceleration      = Vector3.new(CONFIG.WindDirection.X * 1.5, -45, CONFIG.WindDirection.Z * 1.5)
    mainRain.EmissionDirection = Enum.NormalId.Bottom
    mainRain.Orientation       = Enum.ParticleOrientation.VelocityParallel
    mainRain.Size = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.14),
        NumberSequenceKeypoint.new(1, 0.11),
    })
    mainRain.Squash = NumberSequence.new(1.65)
    mainRain.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0,    0.85),
        NumberSequenceKeypoint.new(0.2,  0.42),
        NumberSequenceKeypoint.new(0.85, 0.48),
        NumberSequenceKeypoint.new(1,    1),
    })
    mainRain.Color         = ColorSequence.new(Color3.fromRGB(205, 220, 238))
    mainRain.LightInfluence = 0.65
    mainRain.Parent        = rainPart

    -- Secondary fine mist / wind-blown rain sheet
    local mistRain = Instance.new("ParticleEmitter")
    mistRain.Texture           = "rbxassetid://241876428"
    mistRain.Rate              = math.floor(140 * CONFIG.RainIntensity)
    mistRain.Lifetime          = NumberRange.new(0.9, 1.3)
    mistRain.Speed             = NumberRange.new(45, 65)
    mistRain.Acceleration      = Vector3.new(CONFIG.WindDirection.X * 2.2, -20, CONFIG.WindDirection.Z * 2.2)
    mistRain.EmissionDirection = Enum.NormalId.Bottom
    mistRain.Orientation       = Enum.ParticleOrientation.VelocityParallel
    mistRain.Size              = NumberSequence.new(0.65)
    mistRain.Squash            = NumberSequence.new(1.2)
    mistRain.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0,   1),
        NumberSequenceKeypoint.new(0.5, 0.88),
        NumberSequenceKeypoint.new(1,   1),
    })
    mistRain.Color         = ColorSequence.new(Color3.fromRGB(185, 200, 220))
    mistRain.LightInfluence = 0.8
    mistRain.Parent        = rainPart

    -- 4.2 Ground splash emitter
    if CONFIG.EnableSplashes then
        splashPart = Instance.new("Part")
        splashPart.Name         = "__FPSX_SplashEmitter"
        splashPart.Size         = Vector3.new(0.5, 0.5, 0.5)
        splashPart.Anchored     = true
        splashPart.CanCollide   = false
        splashPart.CanQuery     = false
        splashPart.CanTouch     = false
        splashPart.Transparency = 1
        splashPart.CastShadow   = false
        splashPart.Parent       = Workspace
        table.insert(createdInstances, splashPart)

        local splashAtt = Instance.new("Attachment")
        splashAtt.Parent = splashPart

        local splashFX = Instance.new("ParticleEmitter")
        splashFX.Texture           = "rbxassetid://241876428"
        splashFX.Rate              = 0 -- Manually emitted via raycasts
        splashFX.Lifetime          = NumberRange.new(0.14, 0.24)
        splashFX.Speed             = NumberRange.new(3, 7)
        splashFX.SpreadAngle       = Vector2.new(65, 65)
        splashFX.EmissionDirection = Enum.NormalId.Top
        splashFX.Orientation       = Enum.ParticleOrientation.VelocityParallel
        splashFX.Acceleration      = Vector3.new(0, -35, 0)
        splashFX.Size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.08),
            NumberSequenceKeypoint.new(1, 0.02),
        })
        splashFX.Squash = NumberSequence.new(0.6)
        splashFX.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.35),
            NumberSequenceKeypoint.new(1, 1),
        })
        splashFX.Color         = ColorSequence.new(Color3.fromRGB(215, 230, 245))
        splashFX.LightInfluence = 0.7
        splashFX.Parent        = splashAtt

        table.insert(rainThreads, task.spawn(function()
            local rng = Random.new()
            while rainPart and rainPart.Parent do
                local cam = Camera or Workspace.CurrentCamera
                if cam then
                    local camPos    = cam.CFrame.Position
                    local lookFlat  = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
                    if lookFlat.Magnitude > 0.01 then
                        lookFlat = lookFlat.Unit
                    end

                    local splashCount = math.floor(6 * CONFIG.RainIntensity)
                    for _ = 1, splashCount do
                        local offsetX = rng:NextNumber(-36, 36) + lookFlat.X * 14
                        local offsetZ = rng:NextNumber(-36, 36) + lookFlat.Z * 14
                        local skyOrigin = Vector3.new(camPos.X + offsetX, camPos.Y + 45, camPos.Z + offsetZ)
                        local hit = Workspace:Raycast(skyOrigin, Vector3.new(0, -90, 0), rayParams)
                        if hit and hit.Normal.Y > 0.35 then
                            splashAtt.WorldPosition = hit.Position + Vector3.new(0, 0.08, 0)
                            splashFX:Emit(2)
                        end
                    end
                end
                task.wait(0.05)
            end
        end))
    end

    -- 4.3 Storm audio (with indoor muffling)
    if CONFIG.EnableStormAudio then
        rainSound = Instance.new("Sound")
        rainSound.Name     = "__FPSX_RainAudio"
        rainSound.SoundId  = "rbxassetid://9112854440"
        rainSound.Looped   = true
        rainSound.Volume   = 0.32 * math.clamp(CONFIG.RainIntensity, 0.3, 1.5)
        rainSound.Parent   = SoundService
        rainSound:Play()
        table.insert(createdInstances, rainSound)

        local eq = Instance.new("EqualizerSoundEffect")
        eq.HighGain = 0
        eq.MidGain  = 0
        eq.LowGain  = 0
        eq.Parent   = rainSound

        -- Distant thunder & lightning loop
        table.insert(rainThreads, task.spawn(function()
            local rng = Random.new()
            local thunderIds = {
                "rbxassetid://9114221580",
                "rbxassetid://9114221735",
                "rbxassetid://9114221890",
            }

            while rainSound and rainSound.Parent do
                task.wait(rng:NextNumber(14, 32))
                if not rainSound or not rainSound.Parent then break end

                -- Distant lightning flash
                if CONFIG.EnableLightning and not isIndoors then
                    isApplyingLighting = true
                    Lighting.Brightness     = baseBrightness + 1.8
                    Lighting.OutdoorAmbient = Color3.fromRGB(165, 180, 210)
                    task.wait(0.06)
                    Lighting.Brightness     = baseBrightness
                    Lighting.OutdoorAmbient = baseOutdoorAmbient
                    task.wait(0.08)
                    Lighting.Brightness     = baseBrightness + 0.9
                    task.wait(0.05)
                    Lighting.Brightness     = baseBrightness
                    isApplyingLighting = false
                end

                -- Delayed thunder rumble
                task.wait(rng:NextNumber(0.8, 2.5))
                if not rainSound or not rainSound.Parent then break end

                local rumble = Instance.new("Sound")
                rumble.SoundId      = thunderIds[rng:NextInteger(1, #thunderIds)]
                rumble.Volume       = isIndoors and 0.14 or 0.35
                rumble.PlaybackSpeed = rng:NextNumber(0.88, 1.05)
                rumble.Parent       = SoundService
                rumble:Play()
                Debris:AddItem(rumble, 10)
            end
        end))
    end
end

-- ======================================================================================================================
-- 5. PERFORMANCE ENGINE: TIME-SLICED FRUSTUM CULLING + WET SURFACES
-- ======================================================================================================================
pcall(function()
    local rendering = settings().Rendering
    if rendering and Enum.MeshPartDetailLevel then
        rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.DistanceBased
    end
end)

pcall(function()
    if Terrain then
        Terrain.Decoration = CONFIG.EnableTerrainGrass
    end
end)

local trackedLights, lightMap, origLight = {}, {}, {}
local trackedParts,  partMap             = {}, {}
local trackedFX,     fxMap,   origFX     = {}, {}, {}
local wetPartsBackup                     = {}

local wetMaterials = {
    [Enum.Material.Concrete]      = true,
    [Enum.Material.Slate]         = true,
    [Enum.Material.Asphalt]       = true,
    [Enum.Material.Brick]         = true,
    [Enum.Material.Cobblestone]   = true,
    [Enum.Material.Metal]         = true,
    [Enum.Material.SmoothPlastic] = true,
    [Enum.Material.Pavement]      = true,
}

local function addItem(list, map, obj)
    local idx = #list + 1
    list[idx] = obj
    map[obj]  = idx
end

local function removeItem(list, map, obj)
    local idx = map[obj]
    if idx then
        local lastIdx = #list
        local lastObj = list[lastIdx]
        list[idx]     = lastObj
        map[lastObj]  = idx
        list[lastIdx] = nil
        map[obj]      = nil
    end
end

local function registerInstance(obj)
    if obj == rainPart or obj == splashPart then return end

    if obj:IsA("PointLight") or obj:IsA("SpotLight") or obj:IsA("SurfaceLight") then
        if not lightMap[obj] and obj.Enabled then
            addItem(trackedLights, lightMap, obj)
            origLight[obj] = true
        end

    elseif obj:IsA("BasePart") then
        if obj.CastShadow and not obj.Locked and obj.Size.Magnitude < 35 and not partMap[obj] then
            addItem(trackedParts, partMap, obj)
        end
        -- Subtle wet sheen on outdoor ground/road surfaces
        if CONFIG.EnableWetSurfaces
            and obj.Transparency < 0.2
            and wetMaterials[obj.Material]
            and not wetPartsBackup[obj]
            and obj.Reflectance < 0.15
        then
            wetPartsBackup[obj] = obj.Reflectance
            obj.Reflectance = 0.18
        end

    elseif (obj:IsA("ParticleEmitter") or obj:IsA("Trail")) and obj.Enabled then
        if not obj:IsDescendantOf(rainPart)
            and not obj:IsDescendantOf(splashPart)
            and not fxMap[obj]
        then
            addItem(trackedFX, fxMap, obj)
            origFX[obj] = true
        end
    end
end

-- Initial scan (yielded to avoid freezing)
task.spawn(function()
    updateRaycastFilter()
    local descendants = Workspace:GetDescendants()
    for i = 1, #descendants do
        registerInstance(descendants[i])
        if i % 3500 == 0 then
            task.wait()
        end
    end
end)

local addedConn = Workspace.DescendantAdded:Connect(registerInstance)

local removingConn = Workspace.DescendantRemoving:Connect(function(obj)
    if lightMap[obj] then
        removeItem(trackedLights, lightMap, obj)
        origLight[obj] = nil
    elseif partMap[obj] then
        removeItem(trackedParts, partMap, obj)
    elseif fxMap[obj] then
        removeItem(trackedFX, fxMap, obj)
        origFX[obj] = nil
    end
    wetPartsBackup[obj] = nil
end)

-- Culling distances (squared for cheap comparison)
local L_FRONT_SQ = CONFIG.LightDistanceFront   ^ 2
local L_BACK_SQ  = CONFIG.LightDistanceBehind  ^ 2
local S_FRONT_SQ = CONFIG.ShadowDistanceFront  ^ 2
local S_BACK_SQ  = CONFIG.ShadowDistanceBehind ^ 2
local P_DIST_SQ  = CONFIG.ParticleDistance     ^ 2

local lightCursor  = 1
local partCursor   = 1
local fxCursor     = 1
local frameCounter = 0

local hbConn = RunService.Heartbeat:Connect(function()
    local cam = Camera or Workspace.CurrentCamera
    if not cam then return end

    local camCF      = cam.CFrame
    local cx, cy, cz = camCF.X, camCF.Y, camCF.Z
    local look       = camCF.LookVector
    local lx, ly, lz = look.X, look.Y, look.Z
    frameCounter += 1

    -- ---------------------------------------------------------------------------------------------
    -- 5.1 Rain volume positioning + indoor roof occlusion check
    -- ---------------------------------------------------------------------------------------------
    if rainPart then
        local targetX = cx + lx * 18 - CONFIG.WindDirection.X * 0.35
        local targetZ = cz + lz * 18 - CONFIG.WindDirection.Z * 0.35
        local targetY = cy + 34

        if frameCounter % 4 == 0 then
            updateRaycastFilter()
            local roofHit = Workspace:Raycast(Vector3.new(cx, cy, cz), Vector3.new(0, 65, 0), rayParams)
            isIndoors = roofHit ~= nil
            if roofHit and roofHit.Position.Y + 6 > targetY then
                targetY = roofHit.Position.Y + 8
            end

            -- Muffle rain sound when indoors
            if rainSound then
                local eq = rainSound:FindFirstChildOfClass("EqualizerSoundEffect")
                local targetVol = (isIndoors and 0.09 or 0.32) * math.clamp(CONFIG.RainIntensity, 0.3, 1.5)
                rainSound.Volume += (targetVol - rainSound.Volume) * 0.15
                if eq then
                    local targetHigh = isIndoors and -22 or 0
                    eq.HighGain += (targetHigh - eq.HighGain) * 0.15
                end
            end
        end

        rainPart.CFrame = CFrame.new(targetX, targetY, targetZ)
    end

    local budget = CONFIG.BatchSize

    -- ---------------------------------------------------------------------------------------------
    -- 5.2 Time-sliced light culling
    -- ---------------------------------------------------------------------------------------------
    local lCount = #trackedLights
    if lCount > 0 then
        local steps = math.min(budget, lCount)
        for _ = 1, steps do
            if lightCursor > #trackedLights then lightCursor = 1 end
            local light  = trackedLights[lightCursor]
            local parent = light and light.Parent
            if parent and parent:IsA("BasePart") then
                local pos = parent.Position
                local dx, dy, dz = pos.X - cx, pos.Y - cy, pos.Z - cz
                local distSq = dx * dx + dy * dy + dz * dz
                local dot    = dx * lx + dy * ly + dz * lz
                local maxDistSq = dot >= 0 and L_FRONT_SQ or L_BACK_SQ
                local shouldEnable = distSq <= maxDistSq
                if light.Enabled ~= shouldEnable then
                    light.Enabled = shouldEnable
                end
                lightCursor += 1
            else
                removeItem(trackedLights, lightMap, light)
                origLight[light] = nil
            end
        end
    end

    -- ---------------------------------------------------------------------------------------------
    -- 5.3 Time-sliced shadow culling
    -- ---------------------------------------------------------------------------------------------
    local pCount = #trackedParts
    if pCount > 0 then
        local steps = math.min(budget, pCount)
        for _ = 1, steps do
            if partCursor > #trackedParts then partCursor = 1 end
            local part = trackedParts[partCursor]
            if part and part.Parent then
                local pos = part.Position
                local dx, dy, dz = pos.X - cx, pos.Y - cy, pos.Z - cz
                local distSq = dx * dx + dy * dy + dz * dz
                local dot    = dx * lx + dy * ly + dz * lz
                local maxDistSq = dot >= 0 and S_FRONT_SQ or S_BACK_SQ
                local shouldCast = distSq <= maxDistSq
                if part.CastShadow ~= shouldCast then
                    part.CastShadow = shouldCast
                end
                partCursor += 1
            else
                removeItem(trackedParts, partMap, part)
            end
        end
    end

    -- ---------------------------------------------------------------------------------------------
    -- 5.4 Time-sliced particle & trail culling
    -- ---------------------------------------------------------------------------------------------
    local fCount = #trackedFX
    if fCount > 0 then
        local steps = math.min(math.floor(budget * 0.5), fCount)
        for _ = 1, steps do
            if fxCursor > #trackedFX then fxCursor = 1 end
            local fx     = trackedFX[fxCursor]
            local parent = fx and fx.Parent
            if parent and parent:IsA("BasePart") then
                local pos = parent.Position
                local dx, dy, dz = pos.X - cx, pos.Y - cy, pos.Z - cz
                local shouldEnable = (dx * dx + dy * dy + dz * dz) <= P_DIST_SQ
                if fx.Enabled ~= shouldEnable then
                    fx.Enabled = shouldEnable
                end
                fxCursor += 1
            else
                removeItem(trackedFX, fxMap, fx)
                origFX[fx] = nil
            end
        end
    end
end)

-- ======================================================================================================================
-- 6. CLEANUP & FULL STATE RESTORATION
--    Call: getgenv().__FPS_X_V2_CLEANUP()
-- ======================================================================================================================
if getgenv then
    getgenv().__FPS_X_V2_CLEANUP = function()
        if camConn      then camConn:Disconnect()      end
        if lightingConn then lightingConn:Disconnect() end
        if addedConn    then addedConn:Disconnect()    end
        if removingConn then removingConn:Disconnect() end
        if hbConn       then hbConn:Disconnect()       end

        for _, thread in ipairs(rainThreads) do
            pcall(task.cancel, thread)
        end

        for _, inst in ipairs(createdInstances) do
            if inst then inst:Destroy() end
        end

        -- Restore hidden post effects / sky / atmosphere
        for obj, val in pairs(hiddenExistingEffects) do
            if obj then
                if obj:IsA("PostEffect") then
                    obj.Enabled = true
                else
                    obj.Parent = val
                end
            end
        end

        -- Restore lighting
        isApplyingLighting = true
        for prop, val in pairs(backupLightingProps) do
            pcall(function() Lighting[prop] = val end)
        end
        isApplyingLighting = false

        -- Restore terrain water
        if Terrain then
            for prop, val in pairs(backupWater) do
                pcall(function() Terrain[prop] = val end)
            end
        end

        -- Restore wet surface reflectance
        for part, origRef in pairs(wetPartsBackup) do
            if part and part.Parent then
                pcall(function() part.Reflectance = origRef end)
            end
        end

        -- Restore culled properties
        for i = 1, #trackedLights do
            local light = trackedLights[i]
            if light and light.Parent and origLight[light] then
                light.Enabled = true
            end
        end
        for i = 1, #trackedParts do
            local part = trackedParts[i]
            if part and part.Parent then
                part.CastShadow = true
            end
        end
        for i = 1, #trackedFX do
            local fx = trackedFX[i]
            if fx and fx.Parent and origFX[fx] then
                fx.Enabled = true
            end
        end

        table.clear(trackedLights)
        table.clear(trackedParts)
        table.clear(trackedFX)
        table.clear(lightMap)
        table.clear(partMap)
        table.clear(fxMap)
        table.clear(origLight)
        table.clear(origFX)
        table.clear(wetPartsBackup)

        getgenv().__FPS_X_V2_LOADED = nil
    end
end
