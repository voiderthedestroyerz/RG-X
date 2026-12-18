--[[
=======================================================================================================================
Note:I used AI to clean my code so it's easy to read.
FPS-X is a project made by VOIDERTHEDESTROYER made for  boosting performance and having realistic graphics on Roblox.
Use this own your own responsability and at your own risk.
This script was made strictly for educational porpuses only.
Exploits can get you banned.
Please give me credits if your gonna modify this.
This was tested on a AMD Ryzen 5 3600 and a NVIDIA RTX 3050 and specially made for this GPU and CPU,
this may not work well on everything!
Catalog:
=========================
REalistic Graphics:
1. Core ligthining Settings
2. Realistic atmosphere
3. Realistic skybox
4. Post-Processing effects
5. Realistic water settings
6. Prevent the game's day/night scripts from resetting your lighting.
=========================
FPS Enhancer:
1. Optimize Global Rendering & Terrain (executor-safe)
2. Distance-Based Light & Shadow Culling Loop
=======================================================================================================================
]] --



--Realistic graphics

local function rg()
    local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Terrain = workspace:FindFirstChildOfClass("Terrain")

-- 1. Core Lighting Settings
-- Attempt to force Future lighting via executor hidden property, fallback safely if unsupported
pcall(function()
	if sethiddenproperty then
		sethiddenproperty(Lighting, "Technology", Enum.Technology.Future)
	else
		Lighting.Technology = Enum.Technology.Future
	end
end)

local function applyLighting()
	Lighting.GlobalShadows = true
	Lighting.Brightness = 2.5
	Lighting.Ambient = Color3.fromRGB(45, 48, 55)
	Lighting.OutdoorAmbient = Color3.fromRGB(95, 105, 120)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 245, 230)
	Lighting.ColorShift_Bottom = Color3.fromRGB(140, 160, 190)
	Lighting.EnvironmentDiffuseScale = 0.8
	Lighting.EnvironmentSpecularScale = 1
	Lighting.ShadowSoftness = 0.25
	Lighting.ClockTime = 16.5 -- Late afternoon "Golden Hour" look
end

applyLighting()

-- Clear existing post-processing or sky effects to prevent duplicates
for _, child in ipairs(Lighting:GetChildren()) do
	if child:IsA("PostEffect") or child:IsA("Sky") or child:IsA("Atmosphere") then
		child:Destroy()
	end
end

-- 2. Realistic Atmosphere
local Atmosphere = Instance.new("Atmosphere")
Atmosphere.Density = 0.32
Atmosphere.Offset = 0.15
Atmosphere.Color = Color3.fromRGB(199, 210, 225)
Atmosphere.Decay = Color3.fromRGB(92, 105, 125)
Atmosphere.Glare = 0.25
Atmosphere.Haze = 1.5
Atmosphere.Parent = Lighting

-- 3. Realistic Skybox
local Sky = Instance.new("Sky")
Sky.CelestialBodiesShown = true
Sky.StarCount = 3000
Sky.SunAngularSize = 14
Sky.MoonAngularSize = 11
Sky.Parent = Lighting

-- 4. Post-Processing Effects
local Bloom = Instance.new("BloomEffect")
Bloom.Intensity = 0.35
Bloom.Size = 24
Bloom.Threshold = 1.8
Bloom.Parent = Lighting

local ColorCorrection = Instance.new("ColorCorrectionEffect")
ColorCorrection.Brightness = 0.02
ColorCorrection.Contrast = 0.12
ColorCorrection.Saturation = 0.15
ColorCorrection.TintColor = Color3.fromRGB(255, 250, 245)
ColorCorrection.Parent = Lighting

local SunRays = Instance.new("SunRaysEffect")
SunRays.Intensity = 0.08
SunRays.Spread = 0.65
SunRays.Parent = Lighting

local DepthOfField = Instance.new("DepthOfFieldEffect")
DepthOfField.FarIntensity = 0.12
DepthOfField.FocusDistance = 45
DepthOfField.InFocusRadius = 60
DepthOfField.NearIntensity = 0
DepthOfField.Parent = Lighting

-- 5. Realistic Water Settings
if Terrain then
	Terrain.WaterWaveSize = 0.15
	Terrain.WaterWaveSpeed = 10
	Terrain.WaterReflectance = 0.85
	Terrain.WaterTransparency = 0.35
	Terrain.WaterColor = Color3.fromRGB(35, 65, 80)
end

-- 6. Prevent the game's day/night scripts from resetting your lighting
Lighting.Changed:Connect(function(prop)
	if prop == "ClockTime" or prop == "Brightness" or prop == "Ambient" or prop == "OutdoorAmbient" then
		applyLighting()
	end
end)
end

local function fpsenhancer()
    if getgenv then
	if getgenv().__FPS_LIGHT_OPT_LOADED then return end
	getgenv().__FPS_LIGHT_OPT_LOADED = true
end

local function getSvc(name)
	local svc = game:GetService(name)
	return cloneref and cloneref(svc) or svc
end

local Players = getSvc("Players")
local RunService = getSvc("RunService")
local Workspace = getSvc("Workspace")

local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()
local Camera = Workspace.CurrentCamera
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	if Workspace.CurrentCamera then
		Camera = Workspace.CurrentCamera
	end
end)

-- Optimization Configuration (Tuned for RTX 3050 + Realistic Graphics)
local LIGHT_RENDER_DISTANCE = 140 -- Distance in studs before dynamic lights turn off
local SHADOW_RENDER_DISTANCE = 90 -- Distance in studs before part shadows turn off
local UPDATE_INTERVAL = 0.4 -- Seconds between optimization checks (saves CPU usage)

-- 1. Optimize Global Rendering & Terrain (executor-safe)
pcall(function()
	local rendering = settings().Rendering
	if rendering and Enum.MeshPartDetailLevel then
		rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.DistanceBased
	end
end)

pcall(function()
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		terrain.Decoration = true
	end
end)

local trackedLights = {}
local trackedParts = {}
local lightSet = {}
local partSet = {}

local function registerInstance(obj)
	if obj:IsA("PointLight") or obj:IsA("SpotLight") or obj:IsA("SurfaceLight") then
		if not lightSet[obj] then
			lightSet[obj] = true
			table.insert(trackedLights, obj)
		end
	elseif obj:IsA("BasePart") and obj.CastShadow and not obj.Locked then
		if obj.Size.Magnitude < 35 and not partSet[obj] then
			partSet[obj] = true
			table.insert(trackedParts, obj)
		end
	end
end

local descendants = Workspace:GetDescendants()
for i = 1, #descendants do
	registerInstance(descendants[i])
	if i % 4000 == 0 then
		task.wait()
	end
end

local addedConn = Workspace.DescendantAdded:Connect(registerInstance)

local removingConn = Workspace.DescendantRemoving:Connect(function(obj)
	if lightSet[obj] then
		lightSet[obj] = nil
		local idx = table.find(trackedLights, obj)
		if idx then table.remove(trackedLights, idx) end
	elseif partSet[obj] then
		partSet[obj] = nil
		local idx = table.find(trackedParts, obj)
		if idx then table.remove(trackedParts, idx) end
	end
end)

-- 2. Distance-Based Light & Shadow Culling Loop
local timeElapsed = 0
local hbConn
hbConn = RunService.Heartbeat:Connect(function(dt)
	timeElapsed += dt
	if timeElapsed < UPDATE_INTERVAL then return end
	timeElapsed = 0

	local cam = Camera or Workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position

	for i = #trackedLights, 1, -1 do
		local light = trackedLights[i]
		local parent = light and light.Parent
		if parent and parent:IsA("BasePart") then
			local ok, dist = pcall(function()
				return (parent.Position - camPos).Magnitude
			end)
			if ok then
				pcall(function()
					light.Enabled = dist <= LIGHT_RENDER_DISTANCE
				end)
			end
		elseif not light or not light.Parent then
			lightSet[light] = nil
			table.remove(trackedLights, i)
		end
	end

	for i = #trackedParts, 1, -1 do
		local part = trackedParts[i]
		if part and part.Parent then
			local ok, dist = pcall(function()
				return (part.Position - camPos).Magnitude
			end)
			if ok then
				pcall(function()
					part.CastShadow = dist <= SHADOW_RENDER_DISTANCE
				end)
			end
		else
			partSet[part] = nil
			table.remove(trackedParts, i)
		end
	end
end)

if getgenv then
	getgenv().__FPS_LIGHT_OPT_CLEANUP = function()
		if addedConn then addedConn:Disconnect() end
		if removingConn then removingConn:Disconnect() end
		if hbConn then hbConn:Disconnect() end
		table.clear(trackedLights)
		table.clear(trackedParts)
		table.clear(lightSet)
		table.clear(partSet)
		getgenv().__FPS_LIGHT_OPT_LOADED = nil
	end
end
end

rg()
fpsenhancer()

--[[
=======================================================================================================================
FPS-X is a project made by VOIDERTHEDESTROYER made for  boosting performance and having realistic graphics on Roblox.
Use this own your own responsability and at your own risk.
This script was made strictly for educational porpuses only.
Exploits can get you banned.
Please give me credits if your gonna modify this.
This was tested on a AMD Ryzen 5 3600 and a NVIDIA RTX 3050 and specially made for this GPU and CPU,
this may not work well on everything!
Catalog:
=========================
REalistic Graphics:
1. Core ligthining Settings
2. Realistic atmosphere
3. Realistic skybox
4. Post-Processing effects
5. Realistic water settings
6. Prevent the game's day/night scripts from resetting your lighting.
=========================
FPS Enhancer:
1. Optimize Global Rendering & Terrain (executor-safe)
2. Distance-Based Light & Shadow Culling Loop
=======================================================================================================================
]] --
