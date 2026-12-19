-- SkillTags: logging helpers. Every line starts with [SkillTags].
local Log = {}

local PREFIX = "[SkillTags] "
local warnedOnce = {}

function Log.info(msg)
    print(PREFIX .. tostring(msg))
end

function Log.error(msg)
    print(PREFIX .. "ERROR: " .. tostring(msg))
end

-- Logs a message only the first time a given key is seen, so per-frame code cannot flood console.txt.
function Log.once(key, msg)
    if warnedOnce[key] then return end
    warnedOnce[key] = true
    print(PREFIX .. "WARN: " .. tostring(msg))
end

return Log
