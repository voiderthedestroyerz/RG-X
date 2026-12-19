--[[
Alternative Realistic Graphics-X
V1
]]--
-- Realistic Graphics Script
-- Place in ServerScriptService

local Lighting = game:GetService("Lighting")

-- Clear old effects so the script is safe to re-run
for _, child in ipairs(Lighting:GetChildren()) do
	if child:IsA("PostEffect") or child:IsA("Atmosphere") or child:IsA("Sky") then
		child:Destroy()
	end
end

-- Core lighting
Lighting.ClockTime = 15.5                 -- golden-ish afternoon light
Lighting.Brightness = 3
Lighting.GlobalShadows = true
Lighting.ShadowSoftness = 0.15
Lighting.EnvironmentDiffuseScale = 1
Lighting.EnvironmentSpecularScale = 1
Lighting.Ambient = Color3.fromRGB(70, 70, 80)
Lighting.OutdoorAmbient = Color3.fromRGB(110, 115, 130)
Lighting.ColorShift_Top = Color3.fromRGB(255, 240, 220)
Lighting.ExposureCompensation = 0.2

-- Atmosphere (depth, haze, distance fog)
local atmosphere = Instance.new("Atmosphere")
atmosphere.Density = 0.3
atmosphere.Offset = 0.25
atmosphere.Color = Color3.fromRGB(199, 214, 235)
atmosphere.Decay = Color3.fromRGB(106, 112, 125)
atmosphere.Glare = 0.2
atmosphere.Haze = 1.5
atmosphere.Parent = Lighting

-- Bloom (soft glow on bright areas)
local bloom = Instance.new("BloomEffect")
bloom.Intensity = 0.35
bloom.Size = 28
bloom.Threshold = 1.8
bloom.Parent = Lighting

-- Color grading (cinematic look)
local cc = Instance.new("ColorCorrectionEffect")
cc.Brightness = 0.02
cc.Contrast = 0.12
cc.Saturation = 0.1
cc.TintColor = Color3.fromRGB(255, 249, 240)
cc.Parent = Lighting

-- Sun rays (god rays)
local sunRays = Instance.new("SunRaysEffect")
sunRays.Intensity = 0.08
sunRays.Spread = 0.8
sunRays.Parent = Lighting

-- Depth of field (subtle, distant blur)
local dof = Instance.new("DepthOfFieldEffect")
dof.FarIntensity = 0.12
dof.FocusDistance = 60
dof.InFocusRadius = 40
dof.NearIntensity = 0
dof.Parent = Lighting

-- Optional: realistic materials on baseplates/terrain look better with these
local Terrain = workspace.Terrain
Terrain.WaterReflectance = 0.8
Terrain.WaterTransparency = 0.9
Terrain.WaterWaveSize = 0.2
Terrain.WaterWaveSpeed = 12

print("Realistic graphics applied!")
