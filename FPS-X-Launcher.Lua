-- Gui to Lua
-- Version: 3.2

-- Instances:

local RobloxCoreInterLoader = Instance.new("ScreenGui")
local Frame = Instance.new("Frame")
local UIAspectRatioConstraint = Instance.new("UIAspectRatioConstraint")
local UISizeConstraint = Instance.new("UISizeConstraint")
local TextLabel = Instance.new("TextLabel")
local CloseButton = Instance.new("TextButton")
local TextLabel_2 = Instance.new("TextLabel")
local TextButton = Instance.new("TextButton")
local TextButton_2 = Instance.new("TextButton")

--Properties:

RobloxCoreInterLoader.Name = "RobloxCoreInterLoader"
RobloxCoreInterLoader.Parent = game.Players.LocalPlayer:WaitForChild("PlayerGui")
RobloxCoreInterLoader.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
RobloxCoreInterLoader.IgnoreGuiInset = true

Frame.Parent = RobloxCoreInterLoader
Frame.AnchorPoint = Vector2.new(0.5, 0.5)
Frame.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
Frame.BorderColor3 = Color3.fromRGB(0, 0, 0)
Frame.BorderSizePixel = 0
Frame.Position = UDim2.new(0.5, 0, 0.5, 0)
Frame.Size = UDim2.new(0.45, 0, 0.45, 0)

UIAspectRatioConstraint.Parent = Frame
UIAspectRatioConstraint.AspectRatio = 1.397

UISizeConstraint.Parent = Frame
UISizeConstraint.MaxSize = Vector2.new(243, 174)
UISizeConstraint.MinSize = Vector2.new(160, 115)

TextLabel.Parent = Frame
TextLabel.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
TextLabel.BorderColor3 = Color3.fromRGB(0, 0, 0)
TextLabel.BorderSizePixel = 0
TextLabel.Size = UDim2.new(0.85, 0, 0.207, 0)
TextLabel.Font = Enum.Font.Michroma
TextLabel.Text = "FPS-X"
TextLabel.TextColor3 = Color3.fromRGB(0, 0, 0)
TextLabel.TextScaled = true
TextLabel.TextSize = 14.000
TextLabel.TextWrapped = true

CloseButton.Name = "CloseButton"
CloseButton.Parent = Frame
CloseButton.BackgroundColor3 = Color3.fromRGB(220, 50, 50)
CloseButton.BorderColor3 = Color3.fromRGB(0, 0, 0)
CloseButton.BorderSizePixel = 0
CloseButton.Position = UDim2.new(0.85, 0, 0, 0)
CloseButton.Size = UDim2.new(0.15, 0, 0.207, 0)
CloseButton.Font = Enum.Font.Michroma
CloseButton.Text = "X"
CloseButton.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseButton.TextScaled = true
CloseButton.TextSize = 14.000
CloseButton.TextWrapped = true

TextLabel_2.Parent = Frame
TextLabel_2.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
TextLabel_2.BorderColor3 = Color3.fromRGB(0, 0, 0)
TextLabel_2.BorderSizePixel = 0
TextLabel_2.Position = UDim2.new(0, 0, 0.793, 0)
TextLabel_2.Size = UDim2.new(1, 0, 0.207, 0)
TextLabel_2.Font = Enum.Font.Michroma
TextLabel_2.Text = "by @voiderthedestroyer , dont skid"
TextLabel_2.TextColor3 = Color3.fromRGB(0, 0, 0)
TextLabel_2.TextScaled = true
TextLabel_2.TextSize = 14.000
TextLabel_2.TextWrapped = true

TextButton.Parent = Frame
TextButton.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
TextButton.BorderColor3 = Color3.fromRGB(0, 0, 0)
TextButton.BorderSizePixel = 0
TextButton.Position = UDim2.new(0.041, 0, 0.259, 0)
TextButton.Size = UDim2.new(0.444, 0, 0.431, 0)
TextButton.Font = Enum.Font.Michroma
TextButton.Text = "V1"
TextButton.TextColor3 = Color3.fromRGB(0, 0, 0)
TextButton.TextScaled = true
TextButton.TextSize = 14.000
TextButton.TextWrapped = true

TextButton_2.Parent = Frame
TextButton_2.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
TextButton_2.BorderColor3 = Color3.fromRGB(0, 0, 0)
TextButton_2.BorderSizePixel = 0
TextButton_2.Position = UDim2.new(0.523, 0, 0.259, 0)
TextButton_2.Size = UDim2.new(0.444, 0, 0.431, 0)
TextButton_2.Font = Enum.Font.Michroma
TextButton_2.Text = "V2"
TextButton_2.TextColor3 = Color3.fromRGB(0, 0, 0)
TextButton_2.TextScaled = true
TextButton_2.TextSize = 14.000
TextButton_2.TextWrapped = true

-- Scripts:

local function LLXNB_fake_script() -- TextButton.LocalScript 
	local script = Instance.new('LocalScript', TextButton)

	script.Parent.MouseButton1Click:Connect(function()
		loadstring(game:HttpGet("https://raw.githubusercontent.com/voiderthedestroyerz/FPS-X/refs/heads/main/V1.lua"))()
	end)
end
coroutine.wrap(LLXNB_fake_script)()

local function GNENKVH_fake_script() -- TextButton_2.LocalScript 
	local script = Instance.new('LocalScript', TextButton_2)

	script.Parent.MouseButton1Click:Connect(function()
		loadstring(game:HttpGet("https://raw.githubusercontent.com/voiderthedestroyerz/FPS-X/refs/heads/main/V2.lua"))()
	end)
end
coroutine.wrap(GNENKVH_fake_script)()

local function Close_fake_script() -- CloseButton.LocalScript
	local script = Instance.new('LocalScript', CloseButton)

	script.Parent.MouseButton1Click:Connect(function()
		RobloxCoreInterLoader:Destroy()
	end)
end
coroutine.wrap(Close_fake_script)()

local function Drag_fake_script() -- Frame.LocalScript
	local script = Instance.new('LocalScript', Frame)
	local UserInputService = game:GetService("UserInputService")
	local gui = script.Parent

	local dragging
	local dragInput
	local dragStart
	local startPos

	local function update(input)
		local delta = input.Position - dragStart
		gui.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end

	gui.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = gui.Position

			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end)

	gui.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input == dragInput and dragging then
			update(input)
		end
	end)
end
coroutine.wrap(Drag_fake_script)()
