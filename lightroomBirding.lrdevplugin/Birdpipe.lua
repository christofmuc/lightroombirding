require 'alpenglowUtil'
local M = {}

-- Job data consists of strings, booleans, finite numbers, objects and lists.
local function encode(v)
    if type(v) == 'string' then
        return '"' .. v:gsub('[%z\1-\31\\"]', function(c)
            return string.format('\\u%04x', c:byte())
        end) .. '"'
    end
    if type(v) == 'number' then return (tostring(v):gsub(',', '.')) end
    if type(v) == 'boolean' then return tostring(v) end
    local items = {}
    if v[1] then
        for i, item in ipairs(v) do items[i] = encode(item) end
        return '[' .. table.concat(items, ',') .. ']'
    end
    for k, item in pairs(v) do
        items[#items+1] = encode(k) .. ':' .. encode(item)
    end
    return '{' .. table.concat(items, ',') .. '}'
end

function M.write(path, data)
    local contents = encode(data)
    local file = assert(io.open(path, 'wb'))
    local ok, err = file:write(contents)
    assert(file:close())
    assert(ok, err)
end

local function reference(photo, parent)
    local names, latin = {}, {}
    for _, word in pairs(photo:getRawMetadata('keywords') or {}) do
        if not next(word:getChildren()) then
            local ancestor = word:getParent()
            while ancestor do
                if ancestor:getName() == parent then
                    names[#names+1] = word:getName()
                    latin[#latin+1] = util.scientificNameFromSynonyms(word:getSynonyms())
                    break
                end
                ancestor = ancestor:getParent()
            end
        end
    end
    return {
        scientific = photo:getPropertyForPlugin(_PLUGIN, 'scientificName'),
        common = photo:getPropertyForPlugin(_PLUGIN, 'commonName'),
        count = photo:getPropertyForPlugin(_PLUGIN, 'speciesCount'),
        keywords = table.concat(names, ', '),
        synonyms = table.concat(latin, ', '),
        source = photo:getFormattedMetadata('fileName'),
        copy = photo:getFormattedMetadata('copyName'),
    }
end

function M.id(photo)
    local id = photo:getRawMetadata('uuid')
    if not id or id == '' then id = 'local-' .. tostring(assert(photo.localIdentifier)) end
    return id
end

function M.entry(photo, trial, parent)
    local gps = photo:getRawMetadata('gps')
    local metadata = {}
    if gps and gps.latitude and gps.longitude then
        metadata.latitude, metadata.longitude = gps.latitude, gps.longitude
    end
    -- Leave camera-local time and subseconds intact in the rendered EXIF.
    local serial = photo:getFormattedMetadata('cameraSerialNumber')
    return {
        id = M.id(photo), metadata = metadata,
        stream = serial ~= '' and serial or nil,
        reference = trial and reference(photo, parent) or nil,
    }
end

-- Only trusted executable and directory paths cross the shell boundary.
-- User input (including the place name) stays in job.json.
function M.command(engine, batch)
    local function quote(path)
        assert(not path:find('%c'), 'Control character in path.')
        if MAC_ENV then
            return "'" .. path:gsub("'", "'\\''") .. "'"
        end
        assert(not path:find('[%%!"]'), 'Choose paths without %, ! or double quotes.')
        return '"' .. path .. '"'
    end
    local cmd = quote(engine) .. ' --batch ' .. quote(batch)
    if MAC_ENV then return cmd end
    -- cmd.exe strips the first and last quotes around a quoted executable.
    return '"' .. cmd .. '"'
end

return M
