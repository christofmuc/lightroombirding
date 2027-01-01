-- Run from the repository root with lua tests/alpenglowUtil_test.lua.
dofile('lightroomBirding.lrdevplugin/alpenglowUtil.lua')
local function equal(actual, expected)
    if type(expected) == 'table' then
        assert(type(actual) == 'table')
        assert(#actual == #expected, 'array length mismatch')
        for i, value in ipairs(expected) do equal(actual[i], value) end
    else
        assert(actual == expected, tostring(actual) .. ' ~= ' .. tostring(expected))
    end
end

equal(util.trim(' \t sparrow  song\r\n'), 'sparrow  song')
equal(util.trim(' \t'), '')
equal(util.trim(''), '')
equal(util.split(nil, ','), nil)
equal(util.split('', ','), {''})
equal(util.split('robin', ','), {'robin'})
equal(util.split(',a,,b,', ','), {'','a','','b',''})
equal(util.split('a,b,c', ',', 1), {'a'})
equal(util.split('a,b,c', ',', 2), {'a','b'})
equal(util.split('a,b,c', ',', 0), {'a','b','c'})
equal(util.split('a,b,c', ',', -1), {'a','b','c'})
equal(util.split('a,b,c', ',', 3), {'a','b','c'})
equal(util.split('a  b\tc', '%s+'), {'a','b','c'})
equal(util.split('a.b.c', '%.'), {'a','b','c'})

equal(util.switch('bird'):caseof{bird=function(key, switch) return key .. switch.casevar end}, 'birdbird')
equal(util.switch('bird'):caseof{default=function() return 7 end}, 7)
equal(util.switch(nil):caseof{missing=function() return 8 end}, 8)
equal(util.switch(false):caseof{missing=function() return 9 end}, 9)
equal(util.switch('bird'):caseof{}, nil)
assert(not pcall(function() util.switch('bird'):caseof{bird=3} end))

equal(util.isempty(nil), true)
equal(util.isempty(''), true)
equal(util.isempty(' '), false)
equal(util.isempty(false), false)
equal(util.isempty(0), false)
local parts = {}
local writer = {write=function(self, part) parts[#parts+1] = part end}
util.writeIfNotNil(writer, 'bird', 'X')
util.writeIfNotNil(writer, nil, 'X')
util.writeIfNotNil(writer, '', '')
util.writeIfNotNil(writer, 0, 'X')
equal(table.concat(parts), 'bird,X,,0,')
parts = {}
util.writeIfNotNil(writer, 'adult, feeding')
util.writeIfNotNil(writer, 'North "A"')
util.writeIfNotNil(writer, nil, 'Lake, west')
local record = table.concat(parts) .. util.csvField('rain\r\nsnow')
equal(record, '"adult, feeding","North ""A""","Lake, west","rain\r\nsnow"')
equal(util.fromCSV(record), {'adult, feeding', 'North "A"', 'Lake, west', 'rain\r\nsnow'})
local metadata = {{id='commonName', value='Robin'}, {id='count', value=0}}
equal(util.findMeta(metadata, 'commonName'), 'Robin')
equal(util.findMeta(metadata, 'count'), 0)
equal(util.findMeta(metadata, 'missing'), nil)

equal(util.fromCSV(''), {''})
equal(util.fromCSV('a,,b,'), {'a','','b',''})
equal(util.fromCSV('"AB",,"Example","Country"'), {'AB','','Example','Country'})
equal(util.fromCSV('"a,b","a""b",""'), {'a,b','a"b',''})
equal(util.fromCSV('"a" ,b'), {'a','b'})
assert(not pcall(util.fromCSV, '"unfinished'))
equal(util.concat({'Robin', 2, false}, ', '), 'Robin, 2, false')
equal(util.concat({}, ','), '')
equal(util.concat({'a','b'}), 'ab')

-- The old mapping may still be present locally for existing installations.
local mapping = io.open('lightroomBirding.lrdevplugin/StateCountryCodes.csv', 'r')
if mapping then
    local count = 0
    for line in mapping:lines() do
        local fields = util.fromCSV(line)
        assert(#fields == 4 or #fields == 5, 'unexpected mapping row width')
        assert(fields[4] == 'Country' or fields[4] == 'State', 'unexpected mapping type')
        count = count + 1
    end
    mapping:close()
    assert(count > 3000)
    print('Checked ' .. count .. ' historical mapping rows.')
end
print('Utility compatibility tests passed.')
