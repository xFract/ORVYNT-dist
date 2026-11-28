local LIBRARY_URL = "https://raw.githubusercontent.com/xFract/ORVYNT-dist/main/ORVYNT-UI-Library.lua"

local JNKIE = {
	Service = 114639,
	Identifier = "1006285",
	Provider = "TestKey",
	DownloadUrl = "https://api.jnkie.com/api/v1/luascripts/public/628460ae44e13477a622e8b990bb0cee5d9fec01c5f37f775d7b8c2815f7af47/download",
}

local SCRIPT_NAME = "ORVYNT"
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

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local previous = getgenv()[STATE_KEY]
if type(previous) == "table" and previous.Library then
	pcall(function()
		previous.Library:Destroy()
	end)
end
getgenv()[STATE_KEY] = nil

local Library = loadLibrary()
Library:SetDefaultTheme("Lime")

local function report(message)
	warn("[" .. SCRIPT_NAME .. "] " .. message)
	local window = Library.Windows[#Library.Windows]
	if window then
		pcall(function()
			Library:Notify({
				Title = SCRIPT_NAME,
				Content = message,
				Type = "Error",
				Duration = 6,
			})
		end)
	end
end

local Gate = Library:KeySystem({
	Title = SCRIPT_NAME,
	Subtitle = "Enter your key to load the script.",
	Placeholder = "Paste your key",
	SubmitText = "Load",
	CancelText = "Close",
	GetKeyText = "Get Key",
	Icon = "key-round",
	Service = JNKIE.Service,
	Identifier = JNKIE.Identifier,
	Provider = JNKIE.Provider,
	AutoResume = "validate",
})

local key = Gate:Prompt()
if not key then
	return
end

getgenv().SCRIPT_KEY = key

local okFetch, body = pcall(function()
	return game:HttpGet(JNKIE.DownloadUrl)
end)
if not okFetch or type(body) ~= "string" or body == "" then
	report("Could not download the script. Try again.")
	return
end

local chunk, compileError = loadstring(body)
if type(chunk) ~= "function" then
	report("Could not compile the script: " .. tostring(compileError))
	return
end

local okRun, runError = pcall(chunk)
if not okRun then
	report("The script failed to start: " .. tostring(runError))
	return
end

getgenv()[STATE_KEY] = { Library = Library, Gate = Gate }
