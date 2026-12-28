
local CONFIG = {
    -- PandaAuth: Service -> General Settings -> Identifier
    serviceId = "izmailclient",

    -- URL of keygui.lua (the in-game key window).
    guiUrl = "https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/keygui.lua",

    -- URL of your obfuscated payload (payload.lua).
    payloadUrl = "https://raw.githubusercontent.com/YOUR_USER/YOUR_REPO/main/payload.lua",

    -- Adds ?v=<timestamp> to the URLs so raw-GitHub / CDN caches do not
    -- keep serving old builds after you upload new files.
    bustCache = true,

    -- Extra console output from the PandaAuth library.
    debug = false,
}
local function trim(value)
    return (tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function loadChunk(source, chunkName)
    local fn, err = loadstring(source, chunkName)
    if not fn then
        return nil, err
    end
    return fn, err
end

local function withCacheBust(url)
    if not CONFIG.bustCache then
        return url
    end
    local separator = url:find("?", 1, true) and "&" or "?"
    return url .. separator .. "v=" .. tostring(os.time())
end

local function fetch(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if not ok or type(body) ~= "string" or body == "" then
        return nil
    end
    return body
end

local function loadPandaAuth()
    local source = fetch("https://secure.pandauth.com/pv4/lib")
    if not source then
        return nil
    end

    local chunk = loadChunk(source, "=pandauth")
    if not chunk then
        return nil
    end

    local okRun, lib = pcall(chunk)
    if not okRun or type(lib) ~= "table" or type(lib.configure) ~= "function" then
        return nil
    end
    return lib
end

local PUSL = loadPandaAuth()
if not PUSL then
    return warn("[Loader] Authentication service is unreachable. Try again in a moment.")
end

local okConfigure, configureErr = pcall(PUSL.configure, {
    serviceId = CONFIG.serviceId,
    debug = CONFIG.debug,
    kickOnDetect = false,
})
if not okConfigure then
    return warn("[Loader] PandaAuth configuration failed: " .. tostring(configureErr))
end

local REASON_MESSAGES = {
    NO_KEY = "Enter your key.",
    INVALID_KEY = "That key is invalid or expired.",
    RATE_LIMITED = "Too many attempts. Wait a minute, then try again.",
    NETWORK = "Could not reach the auth server. Check your connection.",
    NO_SERVICE = "The key service is not configured correctly.",
    NO_HTTP = "Your executor does not support HTTP requests.",
    IDENTITY = "Could not read your device or account ID.",
    PROTOCOL = "Auth error. Update your executor and try again.",
    RETRIES_EXHAUSTED = "Auth servers are busy. Try again in a moment.",
}

local function authenticate(attemptKey)
    local lastReason = "RETRIES_EXHAUSTED"
    for attempt = 1, 4 do
        local okCall, ok, reason = pcall(PUSL.validateEx, attemptKey)
        if not okCall then
            lastReason = "PROTOCOL"
        elseif ok then
            return true, "OK"
        else
            lastReason = tostring(reason or "UNKNOWN")
            if lastReason == "INVALID_KEY" or lastReason == "NO_KEY" then
                return false, lastReason
            end
        end
        if attempt < 4 then
            task.wait(attempt * 3)
        end
    end
    return false, lastReason
end

local guiUrl = trim(CONFIG.guiUrl)
if guiUrl == "" or guiUrl:find("YOUR_USER", 1, true) then
    return warn("[Loader] guiUrl is not set. Put the keygui.lua link in CONFIG.guiUrl.")
end

local guiSource = fetch(withCacheBust(guiUrl))
if not guiSource then
    return warn("[Loader] Could not download the key GUI. Try again in a moment.")
end

local guiChunk, guiCompileErr = loadChunk(guiSource, "=keygui")
if not guiChunk then
    return warn("[Loader] Key GUI failed to compile: " .. tostring(guiCompileErr))
end

local authenticatedKey = nil
local errorText = nil

while authenticatedKey == nil do
    local outcome = { done = false, ok = false, reason = nil, key = nil }

    local context = {
        error = errorText,
        auth = {
            getKeyUrl = function()
                local ok, url = pcall(function()
                    return PUSL.getKeyUrl()
                end)
                if ok then
                    return url
                end
                return nil
            end,
        },
        validate = function(key)
            local cleaned = trim(key)
            local ok, reason = authenticate(cleaned)
            outcome.done = true
            outcome.ok = ok
            outcome.reason = reason
            outcome.key = cleaned
            return ok
        end,
    }

    local okCall, result = pcall(guiChunk, context)

    if not okCall then
        return warn("[Loader] Key GUI error: " .. tostring(result))
    end

    if outcome.ok then
        authenticatedKey = outcome.key
        break
    end

    if outcome.done then
        errorText = REASON_MESSAGES[outcome.reason] or ("Key rejected (" .. tostring(outcome.reason) .. ").")
    elseif result == nil then
        -- User closed the window without submitting.
        return warn("[Loader] Key entry cancelled.")
    else
        errorText = "Key was not accepted. Please try again."
    end
end

-- Close the key window before the main script loads.
do
    local playerGui = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
    local oldGui = playerGui and playerGui:FindFirstChild("Key")
    if oldGui then
        oldGui:Destroy()
    end
end

if CONFIG.debug then
    warn("[Loader] Authenticated.")
end

local payloadUrl = trim(CONFIG.payloadUrl)
if payloadUrl == "" or payloadUrl:find("YOUR_USER", 1, true) then
    return warn("[Loader] payloadUrl is not set. Put your payload link in CONFIG.payloadUrl.")
end

local source = fetch(withCacheBust(payloadUrl))
if not source then
    return warn("[Loader] Could not download the script. Try again in a moment.")
end

local chunk, compileErr = loadChunk(source, "=payload")
if not chunk then
    return warn("[Loader] Script failed to compile: " .. tostring(compileErr))
end

local okRun, runErr = pcall(chunk)
if not okRun then
    warn("[Loader] Script error: " .. tostring(runErr))
end
