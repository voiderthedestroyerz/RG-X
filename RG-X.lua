-- RG-X UI Library
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local RGX = {}
RGX.__index = RGX

local GREEN = ColorSequence.new{
	ColorSequenceKeypoint.new(0, Color3.fromRGB(0, 85, 0)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(24, 255, 89)),
}

local function addGradient(parent)
	local g = Instance.new("UIGradient")
	g.Color = GREEN
	g.Parent = parent
	return g
end

local function make(class, parent, props)
	local obj = Instance.new(class)
	obj.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	obj.BorderColor3 = Color3.fromRGB(0, 0, 0)
	obj.BorderSizePixel = 0
	for k, v in pairs(props) do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end

local function makeText(class, parent, props)
	props.Font = Enum.Font.SourceSans
	props.TextColor3 = Color3.fromRGB(0, 0, 0)
	props.TextScaled = true
	props.TextSize = 14
	props.TextWrapped = true
	return make(class, parent, props)
end

-- RGX.new(title, footerText) -> window
function RGX.new(title, footer)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	-- remove an old copy so you don't stack windows when re-executing
	local old = playerGui:FindFirstChild("RGX_UI")
	if old then old:Destroy() end

	local self = setmetatable({}, RGX)
	self._connections = {}
	self._order = 0

	self.Gui = Instance.new("ScreenGui")
	self.Gui.Name = "RGX_UI"
	self.Gui.ResetOnSpawn = false
	self.Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	self.Gui.Parent = playerGui

	self.Frame = make("Frame", self.Gui, {
		Position = UDim2.new(0.385690778, 0, 0.381630003, 0),
		Size = UDim2.new(0, 277, 0, 183),
	})
	addGradient(self.Frame)

	-- title bar (also the drag handle)
	self.Title = makeText("TextLabel", self.Frame, {
		Size = UDim2.new(0, 277, 0, 31),
		Text = title or "RG-X",
		Active = true,
	})
	addGradient(self.Title)

	-- footer
	self.Footer = makeText("TextLabel", self.Frame, {
		Position = UDim2.new(0, 0, 0.830601096, 0),
		Size = UDim2.new(0, 277, 0, 31),
		Text = footer or "",
	})
	addGradient(self.Footer)

	-- scrolling list
	self.List = make("ScrollingFrame", self.Frame, {
		Active = true,
		Position = UDim2.new(0, 0, 0.169398904, 0),
		Size = UDim2.new(0, 277, 0, 121),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	})
	addGradient(self.List)

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = self.List

	-- close button
	self.Close = makeText("TextButton", self.Frame, {
		Position = UDim2.new(0.880866408, 0, 0, 0),
		Size = UDim2.new(0, 33, 0, 31),
		Text = "X",
		ZIndex = 2,
	})
	addGradient(self.Close)

	table.insert(self._connections, self.Close.MouseButton1Click:Connect(function()
		self:Destroy()
	end))

	-- dragging (mouse + touch)
	local dragging, dragStart, startPos
	table.insert(self._connections, self.Title.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = self.Frame.Position
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
				end
			end)
		end
	end))
	table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			self.Frame.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + d.X,
				startPos.Y.Scale, startPos.Y.Offset + d.Y
			)
		end
	end))

	return self
end

-- window:AddButton("Name", function() ... end)
function RGX:AddButton(name, callback)
	self._order += 1
	local btn = makeText("TextButton", self.List, {
		Size = UDim2.new(0, 276, 0, 50),
		Text = name,
		LayoutOrder = self._order,
	})
	addGradient(btn)
	btn.MouseButton1Click:Connect(function()
		local ok, err = pcall(callback)
		if not ok then warn("[RG-X] " .. tostring(err)) end
	end)
	return btn
end

-- window:AddScript("Name", "https://raw.githubusercontent.com/.../file.lua")
function RGX:AddScript(name, url)
	return self:AddButton(name, function()
		loadstring(game:HttpGet(url))()
	end)
end

-- window:AddScripts({ {Name = "V1", Url = "..."}, ... })
function RGX:AddScripts(list)
	for _, s in ipairs(list) do
		self:AddScript(s.Name, s.Url)
	end
end

-- window:LoadList(url): pulls a scripts list from a hosted file so you never edit the loader
-- The file must `return { {Name = "...", Url = "..."}, ... }`
function RGX:LoadList(url)
	local ok, list = pcall(function()
		return loadstring(game:HttpGet(url))()
	end)
	if ok and type(list) == "table" then
		self:AddScripts(list)
	else
		warn("[RG-X] Could not load script list: " .. tostring(list))
	end
end

function RGX:Destroy()
	for _, c in ipairs(self._connections) do c:Disconnect() end
	self.Gui:Destroy()
end

return RGX

