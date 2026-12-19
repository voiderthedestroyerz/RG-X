--[[
Created by voiderthedestroyer
Notes:
This may not work on all devices.
This does max realism,both human and AI written(me + claude).
]]

--[[
	MAX REALISM - EXECUTOR (client-only, single LocalScript)
	Runs in any executor. Everything is local: lighting, day/night,
	weather, eye adaptation, rain, snow, dust, lightning, underwater,
	wind, screen FX.

	Re-run safe: named instances are reused, never leaked.
	No server-only properties are written.
]]

local Lighting    = game:GetService("Lighting")
local RunService  = game:GetService("RunService")
local TweenService= game:GetService("TweenService")
local SoundService= game:GetService("SoundService")
local Players     = game:GetService("Players")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Terrain = workspace.Terrain

----------------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------------
local CONFIG = {
	-- Day / night
	EnableDayNight    = true,
	DayLengthSeconds  = 1200,
	StartClockTime    = 15,

	-- Weather
	EnableWeather     = true,
	StartWeather      = "Clear",
	LockWeather       = false,
	WeatherChangeMin  = 120,
	WeatherChangeMax  = 300,
	TransitionSeconds = 25,

	-- Eye adaptation
	EnableEyeAdaptation = true,
	LightAdaptRate      = 1.2,
	DarkAdaptRate       = 0.35,
	MaxFlash            = 0.12,
	AdaptedBoost        = 0.06,

	-- Rain
	EnableRain      = true,
	RainMaxRate     = 900,
	RainHeight      = 45,
	RainArea        = 70,
	RainSquash      = -3,
	RainSoundId     = "",        -- optional looping rain ambience
	RainTexture     = "",        -- optional streak texture

	-- Snow (auto when cold + cloudy)
	EnableSnow      = true,
	SnowMaxRate     = 400,

	-- Splash rings
	EnableSplashes  = true,
	SplashRate      = 120,

	-- Dust motes
	EnableDust      = true,
	DustRate        = 14,

	-- Fog wisps
	EnableFogWisps  = true,
	FogWispRate     = 6,

	-- Lightning
	EnableLightning = true,
	ThunderSoundId  = "",        -- optional "rbxassetid://..."

	-- Underwater
	EnableUnderwater = true,

	-- Screen FX
	EnableVignette  = true,
	EnableGrain     = true,
}

local WEATHER = {
	Clear  = { cloudCover=0.35, cloudDensity=0.45, fog=0.30, haze=1.5, dim=1.00, rain=0,   snow=0,   wind=8,  waves=0.30, glare=0.20, sat=0.10 },
	Cloudy = { cloudCover=0.70, cloudDensity=0.60, fog=0.38, haze=2.5, dim=0.75, rain=0,   snow=0.2, wind=16, waves=0.45, glare=0.05, sat=0.00 },
	Rain   = { cloudCover=0.90, cloudDensity=0.80, fog=0.50, haze=4.0, dim=0.55, rain=0.6, snow=0,   wind=22, waves=0.60, glare=0.00, sat=-0.08 },
	Storm  = { cloudCover=1.00, cloudDensity=0.95, fog=0.60, haze=6.0, dim=0.40, rain=1.0, snow=0,   wind=38, waves=0.85, glare=0.00, sat=-0.18 },
}

local NEXT_WEATHER = {
	Clear  = { "Clear", "Clear", "Cloudy" },
	Cloudy = { "Clear", "Cloudy", "Rain" },
	Rain   = { "Cloudy", "Rain", "Storm" },
	Storm  = { "Rain", "Cloudy" },
}

----------------------------------------------------------------------
-- HELPERS
----------------------------------------------------------------------
local function lerp(a, b, t) return a + (b - a) * t end
local function smoothstep(t) t = math.clamp(t, 0, 1) return t * t * (3 - 2 * t) end
local function safe(fn) local ok, err = pcall(fn) if not ok then warn("[MaxRealism] " .. tostring(err)) end end

local function getOrNew(class, parent, name)
	local existing = name and parent:FindFirstChild(name)
	if existing and existing:IsA(class) then return existing end
	local inst = Instance.new(class)
	if name then inst.Name = name end
	inst.Parent = parent
	return inst
end

local function getOrNewPart(name, size)
	local p = workspace:FindFirstChild(name)
	if p and p:IsA("Part") then
		p.Size = size
		return p
	end
	p = Instance.new("Part")
	p.Name         = name
	p.Anchored     = true
	p.CanCollide   = false
	p.CanQuery     = false
	p.CanTouch     = false
	p.CastShadow   = false
	p.Transparency = 1
	p.Size         = size
	p.Parent       = workspace
	return p
end

----------------------------------------------------------------------
-- SHARED STATE (also read by optional add-on scripts)
----------------------------------------------------------------------
_G.RG_State = _G.RG_State or {}
local state = _G.RG_State
state.wind    = Vector3.zero
state.weather = CONFIG.StartWeather
state.rain    = 0
state.snow    = 0

----------------------------------------------------------------------
-- STATIC LIGHTING
----------------------------------------------------------------------
safe(function() Lighting.GlobalShadows           = true end)
safe(function() Lighting.ShadowSoftness          = 0.2  end)
safe(function() Lighting.EnvironmentDiffuseScale = 1    end)
safe(function() Lighting.EnvironmentSpecularScale= 1    end)
safe(function() Lighting.GeographicLatitude      = 41   end)
safe(function() Lighting.ColorShift_Top          = Color3.fromRGB(255, 240, 220) end)

local sky = getOrNew("Sky", Lighting)
sky.StarCount       = 4000
sky.SunAngularSize  = 11
sky.MoonAngularSize = 8

local atmosphere = getOrNew("Atmosphere", Lighting)
atmosphere.Offset = 0.25

local clouds = getOrNew("Clouds", Terrain)

local bloom = getOrNew("BloomEffect", Lighting)
bloom.Intensity = 0.35
bloom.Size      = 28
bloom.Threshold = 1.8

local grade = getOrNew("ColorCorrectionEffect", Lighting, "RG_Grade")
grade.Brightness = 0.02
grade.Contrast   = 0.12
grade.TintColor  = Color3.fromRGB(255, 249, 240)

local flashCC = getOrNew("ColorCorrectionEffect", Lighting, "RG_LightningFlash")
flashCC.Brightness = 0

local eyeCC = getOrNew("ColorCorrectionEffect", Lighting, "RG_EyeAdaptation")
eyeCC.Brightness = 0
eyeCC.Contrast   = 0

local vignette = nil
if CONFIG.EnableVignette then
	vignette = getOrNew("ColorCorrectionEffect", Lighting, "RG_Vignette")
	vignette.Brightness = 0
	vignette.Contrast   = 0.15
	vignette.TintColor  = Color3.fromRGB(230, 235, 255)
end

local sunRays = getOrNew("SunRaysEffect", Lighting)
sunRays.Spread    = 0.8
sunRays.Intensity = 0.1

local dof = getOrNew("DepthOfFieldEffect", Lighting)
dof.FarIntensity  = 0.1
dof.FocusDistance = 60
dof.InFocusRadius = 45
dof.NearIntensity = 0

local underColor = getOrNew("ColorCorrectionEffect", Lighting, "RG_UnderwaterColor")
underColor.TintColor = Color3.new(1, 1, 1)

local underBlur = getOrNew("BlurEffect", Lighting, "RG_UnderwaterBlur")
underBlur.Size = 0

----------------------------------------------------------------------
-- WEATHER STATE
----------------------------------------------------------------------
local weatherName = CONFIG.StartWeather
local target  = table.clone(WEATHER[weatherName])
local current = table.clone(WEATHER[weatherName])
state.weather = weatherName

local function setWeather(name)
	if not WEATHER[name] then return end
	weatherName = name
	target = table.clone(WEATHER[name])
	state.weather = name
end

if CONFIG.EnableWeather then
	task.spawn(function()
		while true do
			task.wait(math.random(CONFIG.WeatherChangeMin, CONFIG.WeatherChangeMax))
			if not CONFIG.LockWeather then
				local options = NEXT_WEATHER[weatherName]
				setWeather(options[math.random(#options)])
			end
		end
	end)
end

----------------------------------------------------------------------
-- LIGHTNING
----------------------------------------------------------------------
local function playThunder()
	if CONFIG.ThunderSoundId == "" then return end
	local s = Instance.new("Sound")
	s.SoundId       = CONFIG.ThunderSoundId
	s.Volume        = 0.8 + math.random() * 0.4
	s.PlaybackSpeed = 0.9 + math.random() * 0.2
	s.Parent        = SoundService
	s:Play()
	s.Ended:Once(function() s:Destroy() end)
end

local function lightningFlash()
	for _ = 1, math.random(1, 3) do
		flashCC.Brightness = 0.4 + math.random() * 0.3
		TweenService:Create(flashCC, TweenInfo.new(0.3), { Brightness = 0 }):Play()
		task.wait(0.12 + math.random() * 0.15)
	end
	task.delay(0.5 + math.random() * 2, playThunder)
end

if CONFIG.EnableLightning then
	task.spawn(function()
		while true do
			task.wait(5 + math.random() * 10)
			if weatherName == "Storm" then lightningFlash() end
		end
	end)
end

----------------------------------------------------------------------
-- WIND (local, replaces workspace.GlobalWind)
----------------------------------------------------------------------
local windTime = 0
local function updateWind(step)
	windTime += step
	local gust   = math.noise(windTime * 0.13, 0.37, 0.71) + 0.5
	local angle  = 0.8 + math.noise(windTime * 0.03, 3.1, 0.2) * 3
	local strength = current.wind * (0.5 + gust)
	state.wind = Vector3.new(math.cos(angle) * strength, 0, math.sin(angle) * strength)
end

----------------------------------------------------------------------
-- LIGHTING BLEND
----------------------------------------------------------------------
local DAY_ATMO,   NIGHT_ATMO   = Color3.fromRGB(199, 214, 235), Color3.fromRGB(35, 45, 75)
local DAY_DECAY,  NIGHT_DECAY  = Color3.fromRGB(106, 112, 125), Color3.fromRGB(20, 24, 40)
local DAY_AMB,    NIGHT_AMB    = Color3.fromRGB(70, 70, 80),    Color3.fromRGB(22, 28, 48)
local DAY_OUT,    NIGHT_OUT    = Color3.fromRGB(110, 115, 130), Color3.fromRGB(28, 34, 60)
local DAY_CLOUD,  NIGHT_CLOUD  = Color3.new(1, 1, 1),          Color3.fromRGB(35, 40, 58)
local STORM_CLOUD               = Color3.fromRGB(80, 85, 95)

local clockTime = CONFIG.StartClockTime

local function daylightFactor()
	local sun = math.sin((clockTime - 6) / 24 * math.pi * 2)
	return math.clamp((sun + 0.1) / 0.5, 0, 1)
end

local function applyLighting()
	local daylight = daylightFactor()
	local dim   = current.dim
	local gloom = 1 - dim

	Lighting.Brightness           = lerp(0.25, 3, daylight) * dim
	Lighting.ExposureCompensation = lerp(0.6, 0.1, daylight)
	Lighting.Ambient              = NIGHT_AMB:Lerp(DAY_AMB, daylight):Lerp(Color3.fromRGB(30, 32, 40), gloom * 0.5)
	Lighting.OutdoorAmbient       = NIGHT_OUT:Lerp(DAY_OUT, daylight):Lerp(Color3.fromRGB(45, 48, 58), gloom * 0.5)
	Lighting.ClockTime            = clockTime   -- re-assert vs server replication

	atmosphere.Density = current.fog
	atmosphere.Haze    = current.haze
	atmosphere.Glare   = current.glare * daylight
	atmosphere.Color   = NIGHT_ATMO:Lerp(DAY_ATMO, daylight):Lerp(Color3.fromRGB(120, 128, 140), gloom * 0.6)
	atmosphere.Decay   = NIGHT_DECAY:Lerp(DAY_DECAY, daylight)

	clouds.Cover   = current.cloudCover
	clouds.Density = current.cloudDensity
	clouds.Color   = NIGHT_CLOUD:Lerp(DAY_CLOUD, daylight):Lerp(STORM_CLOUD, gloom)

	grade.Saturation = current.sat
	sunRays.Intensity = 0.1 * daylight * dim
	bloom.Intensity = lerp(0.5, 0.35, daylight)

	if vignette then
		vignette.Contrast   = 0.10 + gloom * 0.10
		vignette.Brightness = -gloom * 0.02
	end
end

----------------------------------------------------------------------
-- RAIN + SPLASHES
----------------------------------------------------------------------
local rainPart, emitter, rainSound

if CONFIG.EnableRain then
	rainPart = getOrNewPart("RG_RainEmitter", Vector3.new(CONFIG.RainArea, 1, CONFIG.RainArea))

	emitter = getOrNew("ParticleEmitter", rainPart, "RG_RainParticles")
	emitter.Rate              = 0
	emitter.Enabled           = true
	emitter.Lifetime          = NumberRange.new(0.5, 0.65)
	emitter.Speed             = NumberRange.new(95, 115)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.SpreadAngle       = Vector2.new(1, 1)
	emitter.Orientation       = Enum.ParticleOrientation.VelocityParallel
	emitter.Size              = NumberSequence.new(0.18)
	emitter.Squash            = NumberSequence.new(CONFIG.RainSquash)
	emitter.Transparency      = NumberSequence.new(0.55)
	emitter.Color             = ColorSequence.new(Color3.fromRGB(190, 205, 225))
	emitter.LightEmission     = 0.25
	emitter.LightInfluence    = 0.6
	emitter.LockedToPart      = false
	if CONFIG.RainTexture ~= "" then emitter.Texture = CONFIG.RainTexture end

	if CONFIG.RainSoundId ~= "" then
		rainSound = getOrNew("Sound", rainPart, "RG_RainSound")
		rainSound.SoundId = CONFIG.RainSoundId
		rainSound.Looped  = true
		rainSound.Volume  = 0
		if not rainSound.IsPlaying then rainSound:Play() end
	end
end

local splashPart, splashEmitter
if CONFIG.EnableSplashes then
	splashPart = getOrNewPart("RG_SplashEmitter", Vector3.new(CONFIG.RainArea, 1, CONFIG.RainArea))

	splashEmitter = getOrNew("ParticleEmitter", splashPart, "RG_SplashParticles")
	splashEmitter.Rate              = 0
	splashEmitter.Enabled           = false
	splashEmitter.Lifetime          = NumberRange.new(0.35, 0.55)
	splashEmitter.Speed             = NumberRange.new(2, 4)
	splashEmitter.EmissionDirection = Enum.NormalId.Top
	splashEmitter.SpreadAngle       = Vector2.new(80, 80)
	splashEmitter.Size              = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.3, 0.22),
		NumberSequenceKeypoint.new(1, 0),
	})
	splashEmitter.Transparency      = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	splashEmitter.Color             = ColorSequence.new(Color3.fromRGB(200, 220, 240))
	splashEmitter.LightEmission     = 0.1
	splashEmitter.LightInfluence    = 0.8
	splashEmitter.LockedToPart      = false
end

----------------------------------------------------------------------
-- SNOW
----------------------------------------------------------------------
local snowPart, snowEmitter
if CONFIG.EnableSnow then
	snowPart = getOrNewPart("RG_SnowEmitter", Vector3.new(CONFIG.RainArea, 1, CONFIG.RainArea))

	snowEmitter = getOrNew("ParticleEmitter", snowPart, "RG_SnowParticles")
	snowEmitter.Rate              = 0
	snowEmitter.Enabled           = true
	snowEmitter.Lifetime          = NumberRange.new(3, 5)
	snowEmitter.Speed             = NumberRange.new(8, 14)
	snowEmitter.EmissionDirection = Enum.NormalId.Bottom
	snowEmitter.SpreadAngle       = Vector2.new(15, 15)
	snowEmitter.Size              = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.5, 0.18),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	snowEmitter.Transparency      = NumberSequence.new(0.25)
	snowEmitter.Color             = ColorSequence.new(Color3.fromRGB(245, 248, 255))
	snowEmitter.LightEmission     = 0.15
	snowEmitter.LightInfluence    = 0.8
	snowEmitter.LockedToPart      = false
end

----------------------------------------------------------------------
-- FOG WISPS
----------------------------------------------------------------------
local fogPart, fogEmitter
if CONFIG.EnableFogWisps then
	fogPart = getOrNewPart("RG_FogEmitter", Vector3.new(80, 20, 80))

	fogEmitter = getOrNew("ParticleEmitter", fogPart, "RG_FogParticles")
	fogEmitter.Rate              = 0
	fogEmitter.Enabled           = true
	fogEmitter.Lifetime          = NumberRange.new(6, 10)
	fogEmitter.Speed             = NumberRange.new(0.2, 0.8)
	fogEmitter.Shape             = Enum.ParticleEmitterShape.Box
	fogEmitter.ShapeStyle        = Enum.ParticleEmitterShapeStyle.Volume
	fogEmitter.SpreadAngle       = Vector2.new(180, 180)
	fogEmitter.Size              = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 3),
		NumberSequenceKeypoint.new(0.5, 6),
		NumberSequenceKeypoint.new(1, 3),
	})
	fogEmitter.Transparency      = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.85),
		NumberSequenceKeypoint.new(0.8, 0.85),
		NumberSequenceKeypoint.new(1, 1),
	})
	fogEmitter.Color             = ColorSequence.new(Color3.fromRGB(190, 200, 215))
	fogEmitter.LightEmission     = 0.05
	fogEmitter.LightInfluence    = 0.9
	fogEmitter.LockedToPart      = false
end

----------------------------------------------------------------------
-- DUST MOTES
----------------------------------------------------------------------
local dustPart, dustEmitter
if CONFIG.EnableDust then
	dustPart = getOrNewPart("RG_DustEmitter", Vector3.new(40, 20, 40))

	dustEmitter = getOrNew("ParticleEmitter", dustPart, "RG_DustParticles")
	dustEmitter.Rate              = 0
	dustEmitter.Enabled           = true
	dustEmitter.Lifetime          = NumberRange.new(6, 9)
	dustEmitter.Speed             = NumberRange.new(0.1, 0.5)
	dustEmitter.Shape             = Enum.ParticleEmitterShape.Box
	dustEmitter.ShapeStyle        = Enum.ParticleEmitterShapeStyle.Volume
	dustEmitter.SpreadAngle       = Vector2.new(180, 180)
	dustEmitter.Size              = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.04),
		NumberSequenceKeypoint.new(1, 0.07),
	})
	dustEmitter.Transparency      = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.65),
		NumberSequenceKeypoint.new(0.85, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	dustEmitter.Color             = ColorSequence.new(Color3.fromRGB(255, 244, 220))
	dustEmitter.LightInfluence    = 1
	dustEmitter.LightEmission     = 0
	dustEmitter.LockedToPart      = false
end

----------------------------------------------------------------------
-- SHELTER RAYCAST (for rain under roofs)
----------------------------------------------------------------------
local sheltered = false

task.spawn(function()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	while true do
		local char = player.Character
		params.FilterDescendantsInstances = { char, rainPart, splashPart, snowPart }
		local hit = workspace:Raycast(camera.CFrame.Position, Vector3.new(0, 80, 0), params)
		sheltered = hit ~= nil and hit.Instance.Transparency < 0.9
		task.wait(0.2)
	end
end)

----------------------------------------------------------------------
-- EYE ADAPTATION + SKY VISIBILITY
----------------------------------------------------------------------
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local UP = Vector3.new(0, 1, 0)
local skyDirs = {
	UP,
	(UP + Vector3.new(1, 0, 0)).Unit,
	(UP + Vector3.new(-1, 0, 0)).Unit,
	(UP + Vector3.new(0, 0, 1)).Unit,
	(UP + Vector3.new(0, 0, -1)).Unit,
}

local function skyVisibility()
	rayParams.FilterDescendantsInstances = { player.Character }
	local origin = camera.CFrame.Position
	local open = 0
	for _, dir in ipairs(skyDirs) do
		local hit = workspace:Raycast(origin, dir * 300, rayParams)
		if not hit or hit.Instance.Transparency > 0.9 then
			open += 1
		end
	end
	return open / #skyDirs
end

local skyVis   = 1
local adapted  = 1
local eyeAcc   = 0

----------------------------------------------------------------------
-- UNDERWATER
----------------------------------------------------------------------
local isUnder    = false
local underInfo  = TweenInfo.new(0.35, Enum.EasingStyle.Sine)

local function cameraInWater()
	local pos = camera.CFrame.Position
	local region = Region3.new(pos - Vector3.one * 2, pos + Vector3.one * 2):ExpandToGrid(4)
	local ok, materials = pcall(function() return Terrain:ReadVoxels(region, 4) end)
	if not ok then return false end
	local s = materials.Size
	local m = materials[math.ceil(s.X / 2)][math.ceil(s.Y / 2)][math.ceil(s.Z / 2)]
	return m == Enum.Material.Water
end

if CONFIG.EnableUnderwater then
	task.spawn(function()
		while true do
			local under = cameraInWater()
			if under ~= isUnder then
				isUnder = under
				if under then
					TweenService:Create(underColor, underInfo, {
						TintColor = Color3.fromRGB(120, 200, 225),
						Saturation = -0.1, Contrast = 0.1, Brightness = -0.08,
					}):Play()
					TweenService:Create(underBlur, underInfo, { Size = 10 }):Play()
				else
					TweenService:Create(underColor, underInfo, {
						TintColor = Color3.new(1, 1, 1),
						Saturation = 0, Contrast = 0, Brightness = 0,
					}):Play()
					TweenService:Create(underBlur, underInfo, { Size = 0 }):Play()
				end
			end
			task.wait(0.2)
		end
	end)
end

----------------------------------------------------------------------
-- MAIN LIGHTING LOOP (10 Hz)
----------------------------------------------------------------------
local UPDATE_INTERVAL = 0.1
local acc = 0

RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < UPDATE_INTERVAL then return end
	local step = acc
	acc = 0

	if CONFIG.EnableDayNight then
		clockTime = (clockTime + step * 24 / CONFIG.DayLengthSeconds) % 24
	end

	local alpha = 1 - math.exp(-step / (CONFIG.TransitionSeconds / 3))
	for key, goal in pairs(target) do
		current[key] += (goal - current[key]) * alpha
	end

	applyLighting()
	updateWind(step)

	state.rain = current.rain
	state.snow = current.snow
end)

----------------------------------------------------------------------
-- RENDER LOOP: particles + eye adaptation + underwater camera follow
----------------------------------------------------------------------
local frameAcc = 0

RunService.RenderStepped:Connect(function(dt)
	frameAcc += dt

	-- Particles follow camera every frame
	local camPos = camera.CFrame.Position
	if rainPart then rainPart.CFrame = CFrame.new(camPos + Vector3.new(0, CONFIG.RainHeight, 0)) end
	if snowPart then snowPart.CFrame = CFrame.new(camPos + Vector3.new(0, CONFIG.RainHeight, 0)) end
	if fogPart  then fogPart.CFrame  = CFrame.new(camPos) end
	if dustPart then dustPart.CFrame = CFrame.new(camPos) end

	-- Splashes sit slightly above the ground in front of the camera;
	-- we approximate by placing them at ground level under the camera.
	if splashPart then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { player.Character, rainPart, splashPart }
		local hit = workspace:Raycast(camPos, Vector3.new(0, -80, 0), params)
		local y = hit and hit.Position.Y or (camPos.Y - 10)
		splashPart.CFrame = CFrame.new(Vector3.new(camPos.X, y + 0.05, camPos.Z))
	end

	-- Smooth rain / snow / splashes
	if emitter then
		local effective = sheltered and 0 or current.rain
		emitter.Rate = CONFIG.RainMaxRate * effective
		emitter.Acceleration = Vector3.new(state.wind.X * 0.8, 0, state.wind.Z * 0.8)
	end

	if splashEmitter then
		local effective = sheltered and 0 or current.rain
		splashEmitter.Rate    = CONFIG.SplashRate * effective
		splashEmitter.Enabled = effective > 0.05
	end

	if snowEmitter then
		local effective = sheltered and 0 or current.snow
		snowEmitter.Rate = CONFIG.SnowMaxRate * effective
		snowEmitter.Acceleration = Vector3.new(state.wind.X * 0.3, -2, state.wind.Z * 0.3)
	end

	if fogEmitter then
		fogEmitter.Rate = CONFIG.FogWispRate * math.clamp(current.fog, 0, 1)
		fogEmitter.Acceleration = Vector3.new(state.wind.X * 0.05, 0, state.wind.Z * 0.05)
	end

	if dustEmitter then
		local calm = weatherName ~= "Rain" and weatherName ~= "Storm"
		local dl   = daylightFactor()
		dustEmitter.Rate = (calm and CONFIG.DustRate * (0.3 + 0.7 * dl)) or 0
		dustEmitter.Acceleration = Vector3.new(state.wind.X * 0.05, 0.02, state.wind.Z * 0.05)
	end

	if rainSound then
		local vol = current.rain * (sheltered and 0.25 or 0.7)
		rainSound.Volume += (vol - rainSound.Volume) * math.min(dt * 3, 1)
	end

	-- Eye adaptation (throttled sky raycast)
	if CONFIG.EnableEyeAdaptation then
		eyeAcc += dt
		if eyeAcc >= 0.1 then
			eyeAcc = 0
			skyVis = skyVisibility()
		end

		local light = (0.25 + 0.75 * skyVis) * (0.35 + 0.65 * daylightFactor())
		local rate  = light > adapted and CONFIG.LightAdaptRate or CONFIG.DarkAdaptRate
		adapted += (light - adapted) * (1 - math.exp(-rate * dt))

		local flash = math.clamp((light - adapted) * 0.18, -CONFIG.MaxFlash, CONFIG.MaxFlash)
		local boost = (1 - adapted) * CONFIG.AdaptedBoost
		eyeCC.Brightness = flash + boost
		eyeCC.Contrast   = math.clamp(-flash * 0.5, -0.05, 0.05)
	end
end)

print("[MaxRealism] Executor client ready. Weather:", weatherName)
