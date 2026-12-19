local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VoiceChatService = game:GetService("VoiceChatService") :: VoiceChatService
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players") :: Players

local RadioSystemContainer
local AudioOutputs
local Mixers
local Wires
local AudioPlayers
local Filters

local SimpleRadioServer = {}
SimpleRadioServer.__index = SimpleRadioServer

export type AudioServerPlayer = {
	Output: AudioDeviceOutput,
	Input: AudioDeviceInput,
	InputWire: Wire,
	OutputWire: Wire,
	ConnectedChannel: pipeline
}

export type SimpleRadioServer = {
	RegisteredPlayers: {[string]: AudioServerPlayer},
	Channels: {pipeline},
	start: (self: SimpleRadioServer) -> SimpleRadioServer,
	switchPlayerChannel: (self: SimpleRadioServer, player: Player, channel: number) -> SimpleRadioServer,
	registerPlayer: (self: SimpleRadioServer, player: Player) -> SimpleRadioServer,
	removingPlayer: (self: SimpleRadioServer, player: Player) -> SimpleRadioServer,
	startStatic: (self: SimpleRadioServer) -> SimpleRadioServer,
	playConnectSound: (self: SimpleRadioServer, player: Player) -> SimpleRadioServer
}

export type pipeline = {
	Input: AudioChannelMixer,
	Output: AudioChannelMixer
}

local function connect(src, target): Wire
	
	local wire = Instance.new("Wire", Wires)
	wire.Name = string.format("%*_%*", src, target)
	wire.SourceInstance = src
	wire.TargetInstance = target
	
	return wire
	
end

local function createFolder(name: string, parent: Instance): Folder
	
	local Folder = Instance.new("Folder", parent)
	Folder.Name = name
	
	return Folder
	
end

function SimpleRadioServer.playConnectSound(self: SimpleRadioServer, player: Player): SimpleRadioServer
	
	local AudioPlayer = Instance.new "AudioPlayer"
	AudioPlayer.Asset = "rbxassetid://74991546350354"
	AudioPlayer.Parent = AudioPlayers
	AudioPlayer.Volume = 0.5
	
	local wire = connect(AudioPlayer, self.RegisteredPlayers[player.UserId].Output)
	
	AudioPlayer:Play()
	
	task.wait(0.2)
	
	AudioPlayer:Stop()
	AudioPlayer:Destroy()
	wire:Destroy()
end

function SimpleRadioServer.startStatic(self: SimpleRadioServer): SimpleRadioServer
	for _, channel in self.Channels do
		local wire = Instance.new "Wire"
		local player = Instance.new "AudioPlayer"
		
		player.Asset = "rbxassetid://4860560167"
		player.Looping = true
		player.Volume = 0.05
		player.Parent = AudioPlayers
		
		connect(player,channel.Output)
		
		print("Playing audio stream...")
		player:Play()
		
	end
end

function SimpleRadioServer.switchPlayerChannel(self: SimpleRadioServer, player: Player, channelId: number): SimpleRadioServer
	if channelId > #self.Channels then warn("Channel out of bounds.") return end
	
	local ASP = self.RegisteredPlayers[player.UserId]
	
	local channel = self.Channels[channelId]
	
	if channelId < 1 then
		if ASP.InputWire then
			ASP.InputWire.TargetInstance = nil
		end
		if ASP.OutputWire then
			ASP.OutputWire.SourceInstance = nil
		end
		
		self.RegisteredPlayers[player.UserId] = ASP
		
		return self
		
	end
	if ASP.InputWire then
		ASP.InputWire.TargetInstance = channel.Input
		ASP.InputWire.TargetName = "Input"
	end
	if ASP.OutputWire then
		ASP.OutputWire.SourceInstance = channel.Output
	end
	
	self.RegisteredPlayers[player.UserId] = ASP
	
	self:playConnectSound(player)
	
	return self
	
end

function SimpleRadioServer.registerPlayer(self: SimpleRadioServer, player: Player): SimpleRadioServer
	if not VoiceChatService:IsVoiceEnabledForUserIdAsync(player.User) then
		warn(string.format("Unable to register user: %* User does not have VC Access."))
		return
	end
	
	local ASP = {} :: AudioServerPlayer
	
	ASP.Input = player:WaitForChild("AudioDeviceInput") :: AudioDeviceInput
	assert(ASP.Input, "Failed to find the AudioDeviceInput for player "..player.Name)
	print(ASP.Input)
	ASP.Input.AccessType = Enum.AccessModifierType.Deny
	--Comment this for testing with you own voice
	--ASP.Input:SetUserIdAccessList({player.UserId})
	
	local output = Instance.new "AudioDeviceOutput"
	
	output.Player = player
	output.Parent = AudioOutputs
	output.Name = string.format("AudioOutput_%*_%*", player.Name, player.UserId)
	
	ASP.Output = output
	
	ASP.InputWire = connect(ASP.Input, nil)
	ASP.OutputWire = connect(nil, output)
	
	self.RegisteredPlayers[player.UserId] = ASP
	print("Registered player:")
	print(ASP)
	return self
	
end

function SimpleRadioServer.removingPlayer(self: SimpleRadioServer, player: Player): SimpleRadioServer
	local ASP = self.RegisteredPlayers[player.UserId] :: AudioServerPlayer
	
	if ASP then
		if ASP.Input then
			ASP.Input:Destroy()
		end
		if ASP.Output then
			ASP.Output:Destroy()
		end
		if ASP.OutputWire then
			ASP.OutputWire:Destroy()
		end
		if ASP.InputWire then
			ASP.InputWire:Destroy()
		end
	end
	
	self.RegisteredPlayers[player.UserId] = nil
	
	return self
end

function SimpleRadioServer.new(Channels: number): SimpleRadioServer
	local self = setmetatable({}, SimpleRadioServer) :: SimpleRadioServer
	local channelTabel = {}
	
	RadioSystemContainer = createFolder("RadioSystem", workspace)
	Wires = createFolder("Wires", RadioSystemContainer)
	Mixers = createFolder("Mixers", RadioSystemContainer)
	AudioOutputs = createFolder("AudioOutputs", RadioSystemContainer)
	AudioPlayers = createFolder("AudioPlayers", RadioSystemContainer)
	Filters = createFolder("Filters", RadioSystemContainer)
	
	for i = Channels, 1, -1 do
		local InputPipe = Instance.new "AudioChannelMixer"
		
		InputPipe.Layout = Enum.AudioChannelLayout.Mono
		InputPipe.Parent = Mixers
		
		local distortionFilter = Instance.new "AudioDistortion"
		
		distortionFilter.Level = 0.95
		distortionFilter.Parent = Filters
		
		connect(InputPipe, distortionFilter)
		
		local fader = Instance.new "AudioFader"
		
		fader.Volume = 0.2
		fader.Parent = Filters
		
		connect(distortionFilter, fader)
		
		local OutputPipe = Instance.new "AudioChannelMixer"
		
		OutputPipe.Layout = Enum.AudioChannelLayout.Mono
		OutputPipe.Parent = Mixers
		
		connect(fader, OutputPipe)
		
		table.insert(channelTabel, {
			Input = InputPipe,
			Output = OutputPipe
		} :: pipeline)
	end
	
	self.RegisteredPlayers = {}
	self.Channels = channelTabel
	
	return self
end

function SimpleRadioServer.start(self: SimpleRadioServer): SimpleRadioServer
	
	Players.PlayerAdded:Connect(function(player: Player) 
	
		self:registerPlayer(
			player
		)	
		
	end)
	
	Players.PlayerRemoving:Connect(function(player: Player, reason: Enum.PlayerExitReason) 
		
		self:removingPlayer(
			player
		)
		
	end)
	
	self:startStatic()
	
	return self
end

return SimpleRadioServer
