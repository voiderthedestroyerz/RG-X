--[[
=========================================================================================================================
FPS-X V4 (Adaptive Game-Synced Weather & Realism Edition)
Original V2 by VOIDERTHEDESTROYER | V4 Engine: Auto-Detects Game Weather (Sunny, Cloudy, Rain, Storm, Fog, Night)
and dynamically blends realistic lighting, wet surfaces, occluded rain, splashes, and culling.
Use at your own risk. Strictly for educational purposes only.
=========================================================================================================================

CATALOG
=========================
ADAPTIVE WEATHER ENGINE
  1. Weather profile table (Sunny / Cloudy / Rain / Storm / Fog)
  2. Smart game-weather detector (Attributes, Value objects, particles, Clouds, Fog)
  3. Profile blender (lighting, atmosphere, bloom, color correction, water)
  4. Auto-sync polling loop

WEATHER PHYSICS
  5. Dynamic rain volume (two emitters, strength 0.0 -> 1.0)
  6. Ground splash emitter (raycast-placed impacts)
  7. Storm audio (rain loop, indoor muffling, thunder, lightning)

GRAPHICS
  8. Core lighting settings + technology lock
  9. Atmosphere / Bloom / ColorCorrection / SunRays / optional DoF
 10. Water settings
 11. Day/night override guard (Lighting.Changed)

FPS ENHANCER
 12. Global rendering & terrain optimization (executor-safe)
 13. Time-sliced frustum culling (lights, shadows, particles)
 14. Full state backup & cleanup: getgenv().__FPS_X_V2_CLEANUP()

Tested on AMD Ryzen 5 3600 + NVIDIA RTX 3050. May not work well on everything.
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

local Players           = getSvc("Players")
local Lighting          = getSvc("Lighting")
local RunService        = getSvc("RunService")
local Workspace         = getSvc("Workspace")
local SoundService      = getSvc("SoundService")
local ReplicatedStorage = getSvc("ReplicatedStorage")
local Debris            = getSvc("Debris")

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
    -- Adaptive weather sync
    AutoSyncWeather      = true,   -- Auto-detect the game's weather & time of day
    ForceWeatherMode     = nil,    -- "Sunny" | "Cloudy" | "Rain" | "Storm" | "Fog" to override auto-detect
    RespectGameClockTime = true,   -- Keep the game's natural day/night cycle

    -- Storm & rain physics (active when game weather is Rain/Storm)
    MaxRainIntensity  = 1.0,
    WindDirection     = Vector3.new(14, -78, 8),
    EnableSplashes    = true,
    EnableWetSurfaces = true,      -- Only wet when raining/stormy
    EnableStormAudio  = true,
    EnableLightning   = true,

    -- Visual enhancements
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
-- PART 1: STATE BACKUP & GRAPHICS INITIALIZATION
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
}

local createdInstances      = {}
local hiddenExistingEffects = {}
local gameAtmosphereRef     = nil
local gameAtmosphereBackup  = nil
local isApplyingLighting    = false

-- Force Future lighting via executor hidden property, fallback safely
pcall(function()
    if sethiddenproperty then
        sethiddenproperty(Lighting, "Technology", Enum.Technology.Future)
    else
        Lighting.Technology = Enum.Technology.Future
    end
end)

-- Preserve existing Sky & Clouds (so game skyboxes/clouds still show),
-- stash conflicting PostEffects, and read the game's Atmosphere before hiding it.
for _, child in ipairs(Lighting:GetChildren()) do
    if child:IsA("PostEffect") then
        if child.Enabled then
            hiddenExistingEffects[child] = true
            child.Enabled = false
        end
    elseif child:IsA("Atmosphere") then
        gameAtmosphereRef = child
        gameAtmosphereBackup = {
            Density = child.Density,
            Haze    = child.Haze,
            Color   = child.Color,
            Parent  = child.Parent,
        }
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

-- 8. Core post-processing stack
local fxAtmosphere = makeEffect("Atmosphere", {
    Density = 0.28,
    Offset  = 0.15,
    Color   = Color3.fromRGB(200, 212, 228),
    Decay   = Color3.fromRGB(95, 108, 128),
    Glare   = 0.20,
    Haze    = 1.25,
})

local fxBloom = makeEffect("BloomEffect", {
    Intensity = 0.28,
    Size      = 22,
    Threshold = 1.85,
})

local fxColor = makeEffect("ColorCorrectionEffect", {
    Brightness = 0.01,
    Contrast   = 0.10,
    Saturation = 0.10,
    TintColor  = Color3.fromRGB(255, 252, 248),
})

local fxSunRays = makeEffect("SunRaysEffect", {
    Intensity = 0.08,
    Spread    = 0.60,
})

if CONFIG.EnableDepthOfField then
    makeEffect("DepthOfFieldEffect", {
        FarIntensity  = 0.12,
        FocusDistance = 50,
        InFocusRadius = 60,
        NearIntensity = 0,
    })
end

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
end

-- ======================================================================================================================
-- PART 2: DYNAMIC RAIN, SPLASHES & AUDIO (SCALES WITH WEATHER INTENSITY 0.0 -> 1.0)
-- ======================================================================================================================
local rainPart, splashPart, mainRain, mistRain, splashAtt, splashFX, rainSound
local rainThreads         = {}
local isIndoors           = false
local currentRainStrength = 0 -- 0 = dry, 0.5 = light rain, 1.0 = heavy storm
local targetRainStrength  = 0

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

-- 5. Sky rain volume (follows camera)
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

-- 5a. Primary sharp rain streaks
mainRain = Instance.new("ParticleEmitter")
mainRain.Texture           = "rbxassetid://241876428"
mainRain.Rate              = 0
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

-- 5b. Secondary fine mist / wind-blown rain sheet
mistRain = Instance.new("ParticleEmitter")
mistRain.Texture           = "rbxassetid://241876428"
mistRain.Rate              = 0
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

-- 6. Ground splash emitter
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

    splashAtt = Instance.new("Attachment")
    splashAtt.Parent = splashPart

    splashFX = Instance.new("ParticleEmitter")
    splashFX.Texture           = "rbxassetid://241876428"
    splashFX.Rate              = 0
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

    -- Splash loop: raycast ahead of camera and place impacts on upward-facing surfaces
    table.insert(rainThreads, task.spawn(function()
        local rng = Random.new()
        while rainPart and rainPart.Parent do
            if currentRainStrength > 0.05 then
                local cam = Camera or Workspace.CurrentCamera
                if cam then
                    local camPos   = cam.CFrame.Position
                    local lookFlat = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
                    if lookFlat.Magnitude > 0.01 then
                        lookFlat = lookFlat.Unit
                    end

                    local splashCount = math.max(1, math.floor(6 * currentRainStrength))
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
            else
                task.wait(0.4)
            end
        end
    end))
end

-- 7. Storm audio (rain loop + indoor muffling + thunder + lightning)
if CONFIG.EnableStormAudio then
    rainSound = Instance.new("Sound")
    rainSound.Name    = "__FPSX_RainAudio"
    rainSound.SoundId = "rbxassetid://9112854440"
    rainSound.Looped  = true
    rainSound.Volume  = 0
    rainSound.Parent  = SoundService
    rainSound:Play()
    table.insert(createdInstances, rainSound)

    local eq = Instance.new("EqualizerSoundEffect")
    eq.HighGain = 0
    eq.MidGain  = 0
    eq.LowGain  = 0
    eq.Parent   = rainSound

    table.insert(rainThreads, task.spawn(function()
        local rng = Random.new()
        local thunderIds = {
            "rbxassetid://9114221580",
            "rbxassetid://9114221735",
            "rbxassetid://9114221890",
        }

        while rainSound and rainSound.Parent do
            task.wait(rng:NextNumber(14, 30))
            if not rainSound or not rainSound.Parent then break end

            -- Only trigger lightning/thunder during heavy storms (strength >= 0.75)
            if CONFIG.EnableLightning and currentRainStrength >= 0.75 and not isIndoors then
                local prevBright = Lighting.Brightness
                local prevAmb    = Lighting.OutdoorAmbient

                isApplyingLighting = true
                pcall(function()
                    Lighting.Brightness     = prevBright + 1.8
                    Lighting.OutdoorAmbient = Color3.fromRGB(165, 180, 210)
                    task.wait(0.06)
                    Lighting.Brightness     = prevBright
                    Lighting.OutdoorAmbient = prevAmb
                    task.wait(0.08)
                    Lighting.Brightness     = prevBright + 0.9
                    task.wait(0.05)
                    Lighting.Brightness     = prevBright
                end)
                isApplyingLighting = false

                task.wait(rng:NextNumber(0.8, 2.5))
                if not rainSound or not rainSound.Parent then break end

                local rumble = Instance.new("Sound")
                rumble.SoundId       = thunderIds[rng:NextInteger(1, #thunderIds)]
                rumble.Volume        = isIndoors and 0.14 or 0.35
                rumble.PlaybackSpeed = rng:NextNumber(0.88, 1.05)
                rumble.Parent        = SoundService
                rumble:Play()
                Debris:AddItem(rumble, 10)
            end
        end
    end))
end

-- ======================================================================================================================
-- PART 3: SMART GAME WEATHER DETECTOR & PROFILE BLENDER
-- ======================================================================================================================
local wetPartsBackup = {}
local isWetActive    = false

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

local function setWetSurfacesState(shouldBeWet)
    if not CONFIG.EnableWetSurfaces or isWetActive == shouldBeWet then return end
    isWetActive = shouldBeWet
    for part, origRef in pairs(wetPartsBackup) do
        if part and part.Parent then
            part.Reflectance = shouldBeWet and 0.18 or origRef
        end
    end
end

-- 1. Weather profiles
local WEATHER_PROFILES = {
    Sunny = {
        RainStrength   = 0.0,
        Brightness     = 2.35,
        ShadowSoftness = 0.22,
        Ambient        = Color3.fromRGB(58, 62, 72),
        OutdoorAmbient = Color3.fromRGB(115, 125, 140),
        ShiftTop       = Color3.fromRGB(255, 244, 228),
        ShiftBottom    = Color3.fromRGB(135, 155, 185),
        DiffuseScale   = 0.85,
        AtmoDensity    = 0.28,
        AtmoHaze       = 1.25,
        AtmoGlare      = 0.22,
        AtmoColor      = Color3.fromRGB(205, 215, 232),
        AtmoDecay      = Color3.fromRGB(95, 108, 128),
        BloomInt       = 0.28,
        BloomThresh    = 1.85,
        Saturation     = 0.12,
        Contrast       = 0.10,
        TintColor      = Color3.fromRGB(255, 251, 246),
        SunRaysInt     = 0.08,
        WaterWaveSize  = 0.15,
        WaterWaveSpeed = 10,
        WaterColor     = Color3.fromRGB(35, 65, 80),
    },
    Cloudy = {
        RainStrength   = 0.0,
        Brightness     = 1.65,
        ShadowSoftness = 0.55,
        Ambient        = Color3.fromRGB(54, 58, 68),
        OutdoorAmbient = Color3.fromRGB(102, 110, 124),
        ShiftTop       = Color3.fromRGB(195, 205, 220),
        ShiftBottom    = Color3.fromRGB(105, 118, 135),
        DiffuseScale   = 0.80,
        AtmoDensity    = 0.36,
        AtmoHaze       = 1.75,
        AtmoGlare      = 0.08,
        AtmoColor      = Color3.fromRGB(175, 185, 200),
        AtmoDecay      = Color3.fromRGB(85, 95, 110),
        BloomInt       = 0.25,
        BloomThresh    = 1.80,
        Saturation     = -0.04,
        Contrast       = 0.08,
        TintColor      = Color3.fromRGB(242, 246, 252),
        SunRaysInt     = 0.02,
        WaterWaveSize  = 0.22,
        WaterWaveSpeed = 12,
        WaterColor     = Color3.fromRGB(32, 56, 70),
    },
    Rain = {
        RainStrength   = 0.65,
        Brightness     = 1.45,
        ShadowSoftness = 0.62,
        Ambient        = Color3.fromRGB(50, 56, 66),
        OutdoorAmbient = Color3.fromRGB(95, 105, 120),
        ShiftTop       = Color3.fromRGB(175, 190, 210),
        ShiftBottom    = Color3.fromRGB(90, 102, 120),
        DiffuseScale   = 0.78,
        AtmoDensity    = 0.41,
        AtmoHaze       = 2.10,
        AtmoGlare      = 0.05,
        AtmoColor      = Color3.fromRGB(155, 168, 185),
        AtmoDecay      = Color3.fromRGB(78, 88, 102),
        BloomInt       = 0.32,
        BloomThresh    = 1.70,
        Saturation     = -0.10,
        Contrast       = 0.12,
        TintColor      = Color3.fromRGB(234, 242, 252),
        SunRaysInt     = 0.0,
        WaterWaveSize  = 0.32,
        WaterWaveSpeed = 15,
        WaterColor     = Color3.fromRGB(30, 50, 62),
    },
    Storm = {
        RainStrength   = 1.0,
        Brightness     = 1.25,
        ShadowSoftness = 0.70,
        Ambient        = Color3.fromRGB(45, 50, 60),
        OutdoorAmbient = Color3.fromRGB(85, 95, 112),
        ShiftTop       = Color3.fromRGB(155, 170, 192),
        ShiftBottom    = Color3.fromRGB(80, 92, 110),
        DiffuseScale   = 0.72,
        AtmoDensity    = 0.46,
        AtmoHaze       = 2.45,
        AtmoGlare      = 0.02,
        AtmoColor      = Color3.fromRGB(135, 148, 166),
        AtmoDecay      = Color3.fromRGB(68, 78, 92),
        BloomInt       = 0.38,
        BloomThresh    = 1.60,
        Saturation     = -0.18,
        Contrast       = 0.15,
        TintColor      = Color3.fromRGB(224, 235, 250),
        SunRaysInt     = 0.0,
        WaterWaveSize  = 0.45,
        WaterWaveSpeed = 19,
        WaterColor     = Color3.fromRGB(25, 42, 54),
    },
    Fog = {
        RainStrength   = 0.0,
        Brightness     = 1.50,
        ShadowSoftness = 0.65,
        Ambient        = Color3.fromRGB(58, 62, 70),
        OutdoorAmbient = Color3.fromRGB(108, 115, 126),
        ShiftTop       = Color3.fromRGB(185, 192, 202),
        ShiftBottom    = Color3.fromRGB(110, 118, 128),
        DiffuseScale   = 0.80,
        AtmoDensity    = 0.56,
        AtmoHaze       = 3.20,
        AtmoGlare      = 0.04,
        AtmoColor      = Color3.fromRGB(185, 192, 202),
        AtmoDecay      = Color3.fromRGB(115, 122, 132),
        BloomInt       = 0.36,
        BloomThresh    = 1.65,
        Saturation     = -0.12,
        Contrast       = 0.06,
        TintColor      = Color3.fromRGB(238, 242, 248),
        SunRaysInt     = 0.0,
        WaterWaveSize  = 0.12,
        WaterWaveSpeed = 8,
        WaterColor     = Color3.fromRGB(38, 55, 65),
    },
}

-- 2. Smart detector: Attributes -> Value objects -> particles -> Clouds/Fog -> sunny
local function detectGameWeather()
    if CONFIG.ForceWeatherMode and WEATHER_PROFILES[CONFIG.ForceWeatherMode] then
        return CONFIG.ForceWeatherMode
    end

    -- 2a. Attributes on Workspace / ReplicatedStorage / Lighting
    local containers = { Workspace, ReplicatedStorage, Lighting }
    for _, container in ipairs(containers) do
        for attrName, attrVal in pairs(container:GetAttributes()) do
            local key = string.lower(tostring(attrName))
            local val = string.lower(tostring(attrVal))
            if string.find(key, "weather") or string.find(key, "rain") or string.find(key, "storm") then
                if string.find(val, "storm") or string.find(val, "thunder") then return "Storm" end
                if string.find(val, "rain") or string.find(val, "drizzle") or val == "true" then return "Rain" end
                if string.find(val, "fog") or string.find(val, "mist") then return "Fog" end
                if string.find(val, "cloud") or string.find(val, "overcast") then return "Cloudy" end
                if string.find(val, "sun") or string.find(val, "clear") then return "Sunny" end
            end
        end

        -- 2b. Named Value objects
        for _, child in ipairs(container:GetChildren()) do
            local n = string.lower(child.Name)
            if string.find(n, "weather") or string.find(n, "rain") or string.find(n, "storm") then
                if child:IsA("StringValue") then
                    local val = string.lower(child.Value)
                    if string.find(val, "storm") or string.find(val, "thunder") then return "Storm" end
                    if string.find(val, "rain") or string.find(val, "drizzle") then return "Rain" end
                    if string.find(val, "fog") or string.find(val, "mist") then return "Fog" end
                    if string.find(val, "cloud") or string.find(val, "overcast") then return "Cloudy" end
                    if string.find(val, "sun") or string.find(val, "clear") then return "Sunny" end
                elseif child:IsA("BoolValue") and child.Value == true then
                    if string.find(n, "storm") then return "Storm" end
                    if string.find(n, "rain") then return "Rain" end
                end
            end
        end
    end

    -- 2c. Existing rain/storm objects in Workspace (excluding our own)
    for _, obj in ipairs(Workspace:GetChildren()) do
        if obj ~= rainPart and obj ~= splashPart then
            local n = string.lower(obj.Name)
            if string.find(n, "rain") or string.find(n, "storm") then
                return "Rain"
            end
        end
    end

    -- 2d. Infer from Terrain Clouds, game Atmosphere and Fog
    local clouds     = Terrain and Terrain:FindFirstChildOfClass("Clouds")
    local cloudCover = clouds and clouds.Enabled and clouds.Cover or 0
    local origHaze   = gameAtmosphereBackup and gameAtmosphereBackup.Haze or 0
    local origDensity = gameAtmosphereBackup and gameAtmosphereBackup.Density or 0
    local fogEnd     = Lighting.FogEnd

    if fogEnd < 450 or origHaze > 2.4 or origDensity > 0.48 then
        return "Fog"
    end
    if cloudCover >= 0.85 then
        return "Rain"
    elseif cloudCover >= 0.55 then
        return "Cloudy"
    end
    return "Sunny"
end

-- 3. Blend the active profile into lighting, atmosphere and water
local activeWeatherName = ""

local function applyWeatherProfile(weatherName)
    local profile = WEATHER_PROFILES[weatherName] or WEATHER_PROFILES.Sunny
    activeWeatherName    = weatherName
    targetRainStrength   = profile.RainStrength * CONFIG.MaxRainIntensity
    setWetSurfacesState(targetRainStrength > 0.1)

    -- Dim the profile a bit at night so the scene stays readable
    local clock          = Lighting.ClockTime
    local isNight        = (clock < 6.0 or clock > 18.5)
    local finalBrightness = isNight and math.min(profile.Brightness, 1.15) or profile.Brightness

    isApplyingLighting = true
    Lighting.GlobalShadows            = true
    Lighting.Brightness               = finalBrightness
    Lighting.Ambient                  = profile.Ambient
    Lighting.OutdoorAmbient           = profile.OutdoorAmbient
    Lighting.ColorShift_Top           = profile.ShiftTop
    Lighting.ColorShift_Bottom        = profile.ShiftBottom
    Lighting.EnvironmentDiffuseScale  = profile.DiffuseScale
    Lighting.EnvironmentSpecularScale = 1.0
    Lighting.ShadowSoftness           = profile.ShadowSoftness
    isApplyingLighting = false

    fxAtmosphere.Density = profile.AtmoDensity
    fxAtmosphere.Haze    = profile.AtmoHaze
    fxAtmosphere.Glare   = profile.AtmoGlare
    fxAtmosphere.Color   = profile.AtmoColor
    fxAtmosphere.Decay   = profile.AtmoDecay

    fxBloom.Intensity    = isNight and (profile.BloomInt + 0.12) or profile.BloomInt
    fxBloom.Threshold    = profile.BloomThresh

    fxColor.Saturation   = profile.Saturation
    fxColor.Contrast     = profile.Contrast
    fxColor.TintColor    = profile.TintColor

    fxSunRays.Intensity  = isNight and 0 or profile.SunRaysInt

    if Terrain then
        Terrain.WaterWaveSize     = profile.WaterWaveSize
        Terrain.WaterWaveSpeed    = profile.WaterWaveSpeed
        Terrain.WaterReflectance  = 0.88
        Terrain.WaterTransparency = 0.30
        Terrain.WaterColor        = profile.WaterColor
    end
end

-- Initial sync
applyWeatherProfile(detectGameWeather())

-- 4. Auto-sync polling loop (every 1.5s re-detects weather / day-night)
table.insert(rainThreads, task.spawn(function()
    while rainPart and rainPart.Parent do
        if CONFIG.AutoSyncWeather then
            local detected = detectGameWeather()
            applyWeatherProfile(detected)
        end
        task.wait(1.5)
    end
end))

-- ======================================================================================================================
-- PART 4: TIME-SLICED FRUSTUM CULLING & WET SURFACE TRACKING
-- ======================================================================================================================
-- 12. Global rendering & terrain optimization (executor-safe)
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
        if CONFIG.EnableWetSurfaces
            and obj.Transparency < 0.2
            and wetMaterials[obj.Material]
            and not wetPartsBackup[obj]
            and obj.Reflectance < 0.15
        then
            wetPartsBackup[obj] = obj.Reflectance
            if isWetActive then
                obj.Reflectance = 0.18
            end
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

-- 13. Time-sliced culling loop
local hbConn = RunService.Heartbeat:Connect(function(dt)
    local cam = Camera or Workspace.CurrentCamera
    if not cam then return end

    local camCF      = cam.CFrame
    local cx, cy, cz = camCF.X, camCF.Y, camCF.Z
    local look       = camCF.LookVector
    local lx, ly, lz = look.X, look.Y, look.Z
    frameCounter += 1

    -- 13a. Smoothly interpolate rain strength when weather transitions
    if math.abs(targetRainStrength - currentRainStrength) > 0.005 then
        currentRainStrength += (targetRainStrength - currentRainStrength) * math.min(1, dt * 1.5)
        mainRain.Rate = math.floor(420 * currentRainStrength)
        mistRain.Rate = math.floor(140 * currentRainStrength)
    end

    -- 13b. Rain volume positioning + roof occlusion + audio mix
    if rainPart then
        local targetX = cx + lx * 18 - CONFIG.WindDirection.X * 0.35
        local targetZ = cz + lz * 18 - CONFIG.WindDirection.Z * 0.35
        local targetY = cy + 34

        if frameCounter % 4 == 0 then
            if currentRainStrength > 0.05 then
                updateRaycastFilter()
                local roofHit = Workspace:Raycast(Vector3.new(cx, cy, cz), Vector3.new(0, 65, 0), rayParams)
                isIndoors = roofHit ~= nil
                if roofHit and roofHit.Position.Y + 6 > targetY then
                    targetY = roofHit.Position.Y + 8
                end
            else
                isIndoors = false
            end

            if rainSound then
                local eq = rainSound:FindFirstChildOfClass("EqualizerSoundEffect")
                local baseVol = (isIndoors and 0.09 or 0.32) * currentRainStrength
                rainSound.Volume += (baseVol - rainSound.Volume) * 0.15
                if eq then
                    local targetHigh = isIndoors and -22 or 0
                    eq.HighGain += (targetHigh - eq.HighGain) * 0.15
                end
            end
        end

        rainPart.CFrame = CFrame.new(targetX, targetY, targetZ)
    end

    local budget = CONFIG.BatchSize

    -- 13c. Time-sliced light culling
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

    -- 13d. Time-sliced shadow culling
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

    -- 13e. Time-sliced particle & trail culling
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
-- 14. CLEANUP & FULL STATE RESTORATION
--     Call: getgenv().__FPS_X_V2_CLEANUP()
-- ======================================================================================================================
if getgenv then
    getgenv().__FPS_X_V2_CLEANUP = function()
        if camConn      then camConn:Disconnect()      end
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
