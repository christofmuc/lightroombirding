-- Copyright (c) 2014-2025 Christof Ruch
-- SPDX-License-Identifier: MIT

util = {}

function util.trim(value)
    local first = value:find('%S')
    if first == nil then return '' end
    local last = #value
    while value:sub(last, last):match('%s') do
        last = last - 1
    end
    return value:sub(first, last)
end

function util.split(value, delimiter, limit)
    if value == nil then return nil end
    local fields = {}
    local cursor = 1
    local search = 1
    while search <= #value + 1 do
        local first, last = value:find(delimiter, search)
        if first == nil then break end
        fields[#fields + 1] = value:sub(cursor, first - 1)
        if limit and limit >= 1 and #fields == limit then
            return fields
        end
        cursor = last + 1
        search = math.max(cursor, first + 1)
    end
    fields[#fields + 1] = value:sub(cursor)
    return fields
end

local function dispatch(self, cases)
    local key = self.casevar or 'missing'
    local handler = cases[key] or cases.default
    if not handler then return nil end
    assert(type(handler) == 'function', 'case ' .. tostring(self.casevar) .. ' not a function')
    return handler(self.casevar, self)
end

function util.switch(value)
    return {casevar = value, caseof = dispatch}
end

function util.isempty(value)
    return value == '' or value == nil
end

function util.csvField(value)
    value = tostring(value)
    if value:find('[,"\r\n]') then
        return '"' .. value:gsub('"', '""') .. '"'
    end
    return value
end

function util.writeIfNotNil(writer, value, fallback)
    if util.isempty(value) then value = fallback end
    if util.isempty(value) then value = '' end
    writer:write(util.csvField(value) .. ',')
end

function util.findMeta(entries, id)
    for _, entry in pairs(entries) do
        if id == entry.id then return entry.value end
    end
end

-- Parse one CSV record, preserving empty fields and escaped quotation marks.
function util.fromCSV(record)
    local fields = {}
    local position = 1
    repeat
        local field = {}
        if record:sub(position, position) == '"' then
            position = position + 1
            while true do
                assert(position <= #record, 'unmatched "')
                local character = record:sub(position, position)
                position = position + 1
                if character == '"' then
                    if record:sub(position, position) ~= '"' then break end
                    position = position + 1
                end
                field[#field + 1] = character
            end
        else
            while position <= #record and record:sub(position, position) ~= ',' do
                field[#field + 1] = record:sub(position, position)
                position = position + 1
            end
        end
        fields[#fields + 1] = table.concat(field)
        local separator = record:find(',', position, true)
        if separator == nil then return fields end
        position = separator + 1
    until false
end

function util.concat(values, separator)
    local result = {}
    local index = 1
    while values[index] ~= nil do
        result[index] = tostring(values[index])
        index = index + 1
    end
    return table.concat(result, separator)
end

function util.scientificNameFromSynonyms(synonyms)
    for _, synonym in ipairs(synonyms) do
        local name = util.trim(synonym)
        -- Scientific names have a capitalized genus and a lowercase epithet.
        -- Accept optional subspecies names as well.
        if name:match('^%u%l+%s+%l+$') or name:match('^%u%l+%s+%l+%s+%l+$') then
            return (name:gsub('%s+', ' '))
        end
    end
    return ''
end
