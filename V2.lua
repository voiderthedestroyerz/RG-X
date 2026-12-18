--[[
=======================================================================================================================
FPS-X V2 is a project made by VOIDERTHEDESTROYER made for
boosting performance and having realistic graphics on Roblox.
Use at your own risk. This script was made strictly for educational purposes only.
Exploits can get you banned. Please give credits if you modify this.
V2 Engine: Time-Sliced Frustum Culling, State Restoration, & Balanced PBR-Style Lighting.
=======================================================================================================================
]]

-- ====================================================================================================================
-- GUARD: PREVENT DOUBLE-LOAD & CLEAN UP PREVIOUS INSTANCE
-- ====================================================================================================================
if getgenv then
    if getgenv().__FPS_X_V2_CLEANUP then
        pcall(getgenv().__FPS_X_V2_CLEANUP)
    end
    if getgenv().__FPS_X_V2_LOADED then
        return
    end
    getgenv().__FPS_X_V2_LOADED = true
end

-- ====================================================================================================================
-- SERVICE HELPERS
-- ====================================================================================================================
local function getSvc(name)
    local svc = game:GetService(name)
    return cloneref and cloneref(svc) or svc
end

local Lighting   = getSvc("Lighting")
local RunService = getSvc("RunService")
local Workspace  = getSvc("Workspace")
local Players    = getSvc("Players") -- (unused, kept for future use)

-- ====================================================================================================================
-- CAMERA TRACKING
-- ====================================================================================================================
local Camera = Workspace.CurrentCamera
local camConn = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    if Workspace.CurrentCamera then
        Camera = Workspace.CurrentCamera
    end
end)

-- ====================================================================================================================
-- CONFIGURATION
-- ====================================================================================================================
local CONFIG = {
    -- Graphics
    ClockTime            = 16.6, -- Golden Hour
    Brightness           = 2.4,
    ShadowSoftness       = 0.22,
    EnableDepthOfField   = false, -- Disabled by default for clarity & FPS; set true for screenshots
    EnableTerrainGrass   = true,

    -- Performance Culling
    BatchSize            = 250, -- Objects processed per frame (prevents micro-stutters)
    LightDistanceFront   = 145,
    LightDistanceBehind  = 45,
    ShadowDistanceFront  = 95,
    ShadowDistanceBehind = 30,
    ParticleDistance     = 110,
}

-- ====================================================================================================================
-- PART 1: REALISTIC GRAPHICS ENGINE (WITH FULL STATE BACKUP)
-- ====================================================================================================================
local backupLightingProps = {
    GlobalShadows           = Lighting.GlobalShadows,
    Brightness              = Lighting.Brightness,
    Ambient                 = Lighting.Ambient,
    OutdoorAmbient          = Lighting.OutdoorAmbient,
    ColorShift_Top          = Lighting.ColorShift_Top,
    ColorShift_Bottom       = Lighting.ColorShift_Bottom,
    EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
    EnvironmentSpecularScale= Lighting.EnvironmentSpecularScale,
    ShadowSoftness          = Lighting.ShadowSoftness,
    ClockTime               = Lighting.ClockTime,
}

local createdInstances      = {}
local hiddenExistingEffects = {}
local isApplyingLighting    = false

-- Force Future lighting technology if possible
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
    Lighting.Brightness               = CONFIG.Brightness
    Lighting.Ambient                  = Color3.fromRGB(52, 56, 66)
    Lighting.OutdoorAmbient           = Color3.fromRGB(105, 115, 130)
    Lighting.ColorShift_Top           = Color3.fromRGB(255, 244, 228)
    Lighting.ColorShift_Bottom        = Color3.fromRGB(135, 155, 185)
    Lighting.EnvironmentDiffuseScale  = 0.85
    Lighting.EnvironmentSpecularScale = 1
    Lighting.ShadowSoftness           = CONFIG.ShadowSoftness
    Lighting.ClockTime                = CONFIG.ClockTime

    isApplyingLighting = false
end

applyLighting()

-- Disable existing game post-effects safely instead of destroying them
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

-- Effect factory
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
    Density = 0.30,
    Offset  = 0.15,
    Color   = Color3.fromRGB(202, 212, 228),
    Decay   = Color3.fromRGB(95, 108, 128),
    Glare   = 0.22,
    Haze    = 1.35,
})

makeEffect("Sky", {
    CelestialBodiesShown = true,
    StarCount            = 3000,
    SunAngularSize       = 13,
    MoonAngularSize      = 11,
})

makeEffect("BloomEffect", {
    Intensity = 0.30,
    Size      = 22,
    Threshold = 1.9,
})

makeEffect("ColorCorrectionEffect", {
    Brightness = 0.02,
    Contrast   = 0.10,
    Saturation = 0.12,
    TintColor  = Color3.fromRGB(255, 251, 246),
})

makeEffect("SunRaysEffect", {
    Intensity = 0.07,
    Spread    = 0.60,
})

if CONFIG.EnableDepthOfField then
    makeEffect("DepthOfFieldEffect", {
        FarIntensity   = 0.10,
        FocusDistance  = 50,
        InFocusRadius  = 65,
        NearIntensity  = 0,
    })
end

-- Terrain water tuning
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
    Terrain.WaterWaveSize     = 0.15
    Terrain.WaterWaveSpeed    = 10
    Terrain.WaterReflectance  = 0.85
    Terrain.WaterTransparency = 0.35
    Terrain.WaterColor        = Color3.fromRGB(35, 65, 80)
end

-- Re-apply lighting if a tracked property is externally changed
local lightingConn = Lighting.Changed:Connect(function(prop)
    if not isApplyingLighting and backupLightingProps[prop] ~= nil then
        applyLighting()
    end
end)

-- ====================================================================================================================
-- PART 2: TIME-SLICED FRUSTUM & DISTANCE CULLING ENGINE
-- ====================================================================================================================

-- Rendering settings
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

-- Tracking containers
local trackedLights, lightMap, origLight = {}, {}, {}
local trackedParts,  partMap              = {}, {}
local trackedFX,     fxMap,   origFX      = {}, {}, {}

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
        list[idx]       = lastObj
        map[lastObj]    = idx
        list[lastIdx]   = nil
        map[obj]        = nil
    end
end

local function registerInstance(obj)
    if obj:IsA("PointLight") or obj:IsA("SpotLight") or obj:IsA("SurfaceLight") then
        if not lightMap[obj] and obj.Enabled then
            addItem(trackedLights, lightMap, obj)
            origLight[obj] = true
        end
    elseif obj:IsA("BasePart") and obj.CastShadow and not obj.Locked then
        if obj.Size.Magnitude < 35 and not partMap[obj] then
            addItem(trackedParts, partMap, obj)
        end
    elseif (obj:IsA("ParticleEmitter") or obj:IsA("Trail")) and obj.Enabled then
        if not fxMap[obj] then
            addItem(trackedFX, fxMap, obj)
            origFX[obj] = true
        end
    end
end

-- Asynchronous initial world scan
task.spawn(function()
    local descendants = Workspace:GetDescendants()
    for i = 1, #descendants do
        registerInstance(descendants[i])
        if i % 3500 == 0 then
            task.wait()
        end
    end
end)

local addedConn    = Workspace.DescendantAdded:Connect(registerInstance)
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
end)

-- Precomputed squared distances
local L_FRONT_SQ = CONFIG.LightDistanceFront  ^ 2
local L_BACK_SQ  = CONFIG.LightDistanceBehind ^ 2
local S_FRONT_SQ = CONFIG.ShadowDistanceFront ^ 2
local S_BACK_SQ  = CONFIG.ShadowDistanceBehind ^ 2
local P_DIST_SQ  = CONFIG.ParticleDistance    ^ 2

local lightCursor = 1
local partCursor  = 1
local fxCursor    = 1

local hbConn = RunService.Heartbeat:Connect(function()
    local cam = Camera or Workspace.CurrentCamera
    if not cam then return end

    local camCF      = cam.CFrame
    local cx, cy, cz = camCF.X, camCF.Y, camCF.Z
    local look       = camCF.LookVector
    local lx, ly, lz = look.X, look.Y, look.Z

    local budget = CONFIG.BatchSize

    -- 1. Time-Sliced Light Culling (Frustum-Aware)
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

    -- 2. Time-Sliced Shadow Culling (Frustum-Aware)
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

    -- 3. Time-Sliced Particle & Trail Culling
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

-- ====================================================================================================================
-- CLEANUP & FULL STATE RESTORATION: getgenv().__FPS_X_V2_CLEANUP()
-- ====================================================================================================================
if getgenv then
    getgenv().__FPS_X_V2_CLEANUP = function()
        if camConn      then camConn:Disconnect()      end
        if lightingConn then lightingConn:Disconnect() end
        if addedConn    then addedConn:Disconnect()    end
        if removingConn then removingConn:Disconnect() end
        if hbConn       then hbConn:Disconnect()       end

        for _, inst in ipairs(createdInstances) do
            if inst then inst:Destroy() end
        end

        for obj, val in pairs(hiddenExistingEffects) do
            if obj then
                if obj:IsA("PostEffect") then
                    obj.Enabled = true
                else
                    obj.Parent = val
                end
            end
        end

        isApplyingLighting = true
        for prop, val in pairs(backupLightingProps) do
            pcall(function() Lighting[prop] = val end)
        end
        isApplyingLighting = false

        if Terrain then
            for prop, val in pairs(backupWater) do
                pcall(function() Terrain[prop] = val end)
            end
        end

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

        getgenv().__FPS_X_V2_LOADED = nil
    end
end
