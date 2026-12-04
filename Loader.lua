local LIBRARY_URL = "https://raw.githubusercontent.com/xFract/ORVYNT-dist/main/ORVYNT-UI-Library.lua"

-- JNKIE account shared by every script. Put Identifier or Providers on an entry
-- in SUPPORTED_PLACES to override it for that script.
local JNKIE = {
	Identifier = "1006285",
}

-- Free key providers, in the order the gate shows them. The names are the ones
-- JNKIE's preset generator writes; the SDK sends them as-is.
local FREE_PROVIDERS = {
	{ Name = "linkvertise 12 hour key", Label = "Linkvertise · 12 hours" },
	{ Name = "linkvertise 24 hour key", Label = "Linkvertise · 24 hours" },
	{ Name = "lootlab 12 hour key", Label = "LootLab · 12 hours" },
	{ Name = "lootlab 24 hour key", Label = "LootLab · 24 hours" },
	{ Name = "work 12 hour key", Label = "Work.ink · 12 hours" },
	{ Name = "work 24 hour key", Label = "Work.ink · 24 hours" },
}

-- PlaceId -> script. game.PlaceId picks the entry, so a new place only needs
-- another block here. Replace the 0 key with the place's real PlaceId.
local SUPPORTED_PLACES = {
	[0] = {
		Name = "ORVYNT",
		Service = 114639,
		DownloadUrl = "https://api.jnkie.com/api/v1/luascripts/public/628460ae44e13477a622e8b990bb0cee5d9fec01c5f37f775d7b8c2815f7af47/download",
	},
}

local LOADER_NAME = "ORVYNT"
local STATE_KEY = "__ORVYNTLoader"

local function fetchLibrarySource()
	local url = LIBRARY_URL .. "?cb=" .. tostring(os.time())
	local ok, source = pcall(function()
		return game:HttpGet(url)
	end)
	if not ok then
		return nil, "HttpGet failed: " .. tostring(source)
	end
	if type(source) ~= "string" then
		return nil, "HttpGet returned " .. type(source) .. ", not a string"
	end
	if #source == 0 then
		return nil, "HttpGet returned an empty body"
	end
	if not source:find("ORVYNT", 1, true) then
		return nil, "response is " .. #source .. " bytes and does not look like the bundle"
	end
	return source
end

local function loadLibrary()
	local source, reason = fetchLibrarySource()
	if not source then
		error("Could not download the ORVYNT UI Library.\n  " .. LIBRARY_URL .. "\n  " .. tostring(reason), 0)
	end
	local chunk, compileError = loadstring(source, "=ORVYNT-UI-Library")
	if type(chunk) ~= "function" then
		error("Failed to compile the library (" .. #source .. " bytes): " .. tostring(compileError), 0)
	end
	local ok, library = pcall(chunk)
	if not ok then
		error("Failed to run the library: " .. tostring(library), 0)
	end
	if type(library) ~= "table" or type(library.CreateWindow) ~= "function" then
		error("The library did not return the expected table", 0)
	end
	return library
end

local function selectScript()
	local placeId = game.PlaceId
	local script = SUPPORTED_PLACES[placeId]
	if not script then
		return nil, "This place is not supported. (PlaceId " .. tostring(placeId) .. ")", "Unsupported Place"
	end
	if type(script.Name) ~= "string" or script.Name == "" then
		return nil, "The entry for PlaceId " .. tostring(placeId) .. " needs a Name.", "Loader Error"
	end
	if script.Service == nil then
		return nil, script.Name .. " has no Service configured.", "Loader Error"
	end
	if type(script.DownloadUrl) ~= "string" or script.DownloadUrl == "" then
		return nil, script.Name .. " has no DownloadUrl configured.", "Loader Error"
	end
	return script
end

local function notify(title, message)
	warn("[" .. LOADER_NAME .. "] " .. message)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = title,
			Text = message,
			Duration = 6,
		})
	end)
end

local function destroyState(target)
	if type(target) ~= "table" then
		return
	end
	if target.Gate then
		pcall(function()
			target.Gate:Destroy()
		end)
	end
	if target.Library then
		pcall(function()
			target.Library:Destroy()
		end)
	end
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local env = getgenv()
local state = {}
local previous = env[STATE_KEY]
env[STATE_KEY] = state
destroyState(previous)

local function isCurrent()
	return env[STATE_KEY] == state
end

local function releaseState()
	if isCurrent() then
		env[STATE_KEY] = nil
	end
end

local Script, reason, reasonTitle = selectScript()
if not Script then
	releaseState()
	notify(reasonTitle, reason)
	return
end

local okLib, Library = pcall(loadLibrary)
if not okLib then
	local current = isCurrent()
	releaseState()
	if current then
		error(Library, 0)
	end
	return
end
if not isCurrent() then
	pcall(function()
		Library:Destroy()
	end)
	return
end
state.Library = Library
Library:SetDefaultTheme("Lime")

local function report(message)
	warn("[" .. Script.Name .. "] " .. message)
	local window = Library.Windows[#Library.Windows]
	if window then
		pcall(function()
			Library:Notify({
				Title = Script.Name,
				Content = message,
				Type = "Error",
				Duration = 6,
			})
		end)
	end
end

local Gate = Library:KeySystem({
	Title = Script.Name,
	Subtitle = "Enter your key to load the script.",
	Placeholder = "Paste your key",
	SubmitText = "Load",
	CancelText = "Close",
	GetKeyText = "Get Key",
	Icon = "key-round",
	Folder = Script.Folder or Script.Name,
	Service = Script.Service,
	Identifier = Script.Identifier or JNKIE.Identifier,
	Provider = Script.Provider,
	Providers = Script.Providers or FREE_PROVIDERS,
	AutoResume = "validate",
})
state.Gate = Gate

local key = Gate:Prompt()
if not isCurrent() then
	destroyState(state)
	return
end
if not key then
	releaseState()
	destroyState(state)
	return
end

env.SCRIPT_KEY = key

local okFetch, body = pcall(function()
	return game:HttpGet(Script.DownloadUrl)
end)
if not isCurrent() then
	destroyState(state)
	return
end
if not okFetch or type(body) ~= "string" or body == "" then
	report("Could not download the script. Try again.")
	releaseState()
	return
end

local chunk, compileError = loadstring(body)
if type(chunk) ~= "function" then
	report("Could not compile the script: " .. tostring(compileError))
	releaseState()
	return
end

local okRun, runError = pcall(chunk)
if not isCurrent() then
	destroyState(state)
	return
end
if not okRun then
	report("The script failed to start: " .. tostring(runError))
	if #Library.Windows == 0 then
		releaseState()
	end
	return
end
