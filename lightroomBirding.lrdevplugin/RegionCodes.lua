-- Copyright (c) 2026 Christof Ruch
-- SPDX-License-Identifier: MIT
local RegionCodes = {}
local LrXml = import 'LrXml'
local LrFileUtils = import 'LrFileUtils'
local LrPathUtils = import 'LrPathUtils'
local LrHttp = import 'LrHttp'
local LrFunctionContext = import 'LrFunctionContext'
local LrUUID = import 'LrUUID'
local Util = require 'Util'
require 'alpenglowUtil'

RegionCodes.url = 'https://support.ebird.org/helpdesk/attachments/48293281603'

local function children(node, name)
    local result = {}
    for i = 1, node:childCount() or 0 do
        local child = node:childAtIndex(i)
        if child:type() == 'element' and child:name() == name then
            result[#result + 1] = child
        end
    end
    return result
end

local function textContent(node)
    if node:type() == 'text' then return node:text() end
    local parts = {}
    for i = 1, node:childCount() or 0 do
        parts[#parts + 1] = textContent(node:childAtIndex(i))
    end
    return table.concat(parts)
end

local function attribute(node, name)
    local attr = node:attributes()[name]
    return attr and attr.value
end

local function sheetRows(xml, strings)
    local root = LrXml.parseXml(xml)
    local data = assert(children(root, 'sheetData')[1], 'Missing worksheet data')
    local rows = {}
    for _, row in ipairs(children(data, 'row')) do
        local values = {}
        for _, cell in ipairs(children(row, 'c')) do
            local column = assert(attribute(cell, 'r')):match('^%a+')
            local value = children(cell, 'v')[1]
            local inline = children(cell, 'is')[1]
            if attribute(cell, 't') == 's' and value then
                values[column] = assert(strings[tonumber(textContent(value)) + 1])
            elseif inline then
                values[column] = textContent(inline)
            elseif value then
                values[column] = textContent(value)
            end
        end
        rows[#rows + 1] = values
    end
    return rows
end

local function csvRow(...)
    local fields = {...}
    for i, value in ipairs(fields) do
        fields[i] = '"' .. value:gsub('"', '""') .. '"'
    end
    return table.concat(fields, ',')
end

-- Resolve workbook relationships so renamed or reordered worksheet files work.
local function workbookMembers(readMember)
    local relationships = LrXml.parseXml(readMember('xl/_rels/workbook.xml.rels'))
    local targets, sharedStrings = {}, nil
    for _, relationship in ipairs(children(relationships, 'Relationship')) do
        local target = attribute(relationship, 'Target')
        local kind = attribute(relationship, 'Type')
        if target and attribute(relationship, 'TargetMode') ~= 'External' then
            local path = target:sub(1, 1) == '/' and target:sub(2) or 'xl/' .. target
            if kind and kind:match('/worksheet$') then
                targets[attribute(relationship, 'Id')] = path
            elseif kind and kind:match('/sharedStrings$') then
                sharedStrings = path
            end
        end
    end
    local workbook = LrXml.parseXml(readMember('xl/workbook.xml'))
    local sheets = assert(children(workbook, 'sheets')[1], 'Missing workbook sheets')
    local members = {}
    for _, sheet in ipairs(children(sheets, 'sheet')) do
        local id = attribute(sheet, 'r:id') or attribute(sheet, 'id')
        members[attribute(sheet, 'name')] = targets[id]
    end
    return members, sharedStrings
end

function RegionCodes.convert(readMember)
    local members, sharedStrings = workbookMembers(readMember)
    local strings = {}
    if sharedStrings then
        local root = LrXml.parseXml(readMember(sharedStrings))
        for _, item in ipairs(children(root, 'si')) do
            strings[#strings + 1] = textContent(item)
        end
    end
    local countryMember = assert(members['countries'], 'Missing countries worksheet')
    local countries = sheetRows(readMember(countryMember), strings)
    local stateMember = assert(members['subnational1 regions'], 'Missing state worksheet')
    local states = sheetRows(readMember(stateMember), strings)
    local countryHeader, stateHeader = countries[1] or {}, states[1] or {}
    assert(countryHeader.A == 'country_code' and countryHeader.B == 'country_name', 'Unexpected country worksheet headers')
    assert(stateHeader.A == 'country_code' and stateHeader.B == 'country_name' and stateHeader.C == 'subnational1_code' and stateHeader.D == 'subnational1_name', 'Unexpected state worksheet headers')
    local lines, names = {}, {}
    for i = 2, #countries do
        local row = countries[i]
        if row.A and row.B then
            assert(row.A:match('^%u%u$'), 'Invalid country code')
            assert(row.B ~= '' and not names[row.A], 'Empty or duplicate country entry')
            names[row.A] = row.B
            lines[#lines + 1] = csvRow(row.A, '', row.B, 'Country')
        end
    end
    local countryCount = #lines
    for i = 2, #states do
        local row = states[i]
        if row.A and row.C and row.D then
            local country = assert(names[row.A], 'Unknown country in state worksheet')
            local prefix, code = row.C:match('^(%u%u)%-(%w*)$')
            assert(prefix == row.A and #code <= 3 and row.D ~= '', 'Invalid state code or name')
            if code ~= '' then
                lines[#lines + 1] = csvRow(code, row.D, country, 'State')
            end
        end
    end
    assert(countryCount > 0 and #lines > countryCount, 'Missing region data')
    return table.concat(lines, '\n') .. '\n', countryCount, #lines - countryCount
end

local function writeFile(path, contents)
    local file = assert(io.open(path, 'wb'))
    local success, message = file:write(contents)
    local closed, closeMessage = file:close()
    assert(success, message)
    assert(closed, closeMessage)
end

function RegionCodes.importWorkbook(contents)
    return LrFunctionContext.callWithContext('Import eBird regions', function(context)
        assert(contents:sub(1, 4) == 'PK\003\004', 'The downloaded file is not an XLSX workbook')
        local archive = LrPathUtils.child(LrPathUtils.getStandardFilePath('temp'), LrUUID.generateUUID() .. '.xlsx')
        context:addCleanupHandler(function() LrFileUtils.delete(archive) end)
        writeFile(archive, contents)
        local csv, countries, states = RegionCodes.convert(function(member)
            assert(member:match('^xl/[%w_./-]+%.xml$') and not member:find('..', 1, true), 'Invalid workbook member path')
            local executable = WIN_ENV and 'tar.exe' or '/usr/bin/tar'
            local status, output = Util.safeExecute(executable .. ' -xOf ' .. Util.q(archive) .. ' ' .. Util.q(member), 'separate')
            assert(status == 0, 'Unable to read workbook with the system tar utility')
            return output
        end)
        local directory = LrPathUtils.child(LrPathUtils.getStandardFilePath('appData'), 'LightroomBirding')
        assert(LrFileUtils.createAllDirectories(directory))
        local path = LrPathUtils.child(directory, 'RegionCodes-' .. LrUUID.generateUUID() .. '.csv')
        writeFile(path, csv)
        return path, countries, states
    end)
end

function RegionCodes.download()
    local body, headers = LrHttp.get(RegionCodes.url, nil, 60)
    assert(body and headers and not headers.error and headers.status == 200, 'Unable to download eBird region codes')
    return RegionCodes.importWorkbook(body)
end

function RegionCodes.read(path)
    local stateMap, countryMap, allowedCodes, countryNames = {}, {}, {}, {}
    local contents = LrFileUtils.readFile(path):gsub('^\239\187\191', '')
    for line in contents:gmatch('[^\r\n]+') do
        local fields = util.fromCSV(line)
        if fields[4] == 'Country' then
            countryMap[fields[3]] = fields[1]
            allowedCodes[fields[1]] = true
            countryNames[fields[1]] = fields[3]
        elseif fields[4] == 'State' then
            local country = fields[3]
            local code = fields[1]:match('^%u%u%-(.+)$') or fields[1]
            stateMap[country] = stateMap[country] or {}
            stateMap[country][fields[2]] = code
            if fields[5] and fields[5] ~= '' then
                stateMap[country][fields[5]] = code
            end
        end
    end
    assert(next(countryMap), 'No country codes found in the selected CSV')
    return stateMap, countryMap, allowedCodes, countryNames
end

return RegionCodes
