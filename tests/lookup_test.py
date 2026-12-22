"""Exercise the lookup command with mocked Lightroom catalog objects."""
from pathlib import Path
import unittest
from lupa.lua51 import LuaRuntime

PLUGIN = Path(__file__).resolve().parents[1] / 'lightroomBirding.lrdevplugin'


class LookupTest(unittest.TestCase):
    def test_scientific_synonyms_and_repeat_lookup(self):
        lua = LuaRuntime()
        lua.execute((PLUGIN / 'alpenglowUtil.lua').read_text())
        lua.execute('''
            package.loaded.alpenglowUtil = true
            package.loaded.strict = true
            package.loaded.Debug = {init = function() return {showErrors = function(f) return f end} end}
            local root = {getName = function() return 'Birds' end}
            function keyword(name, synonyms)
                return {getName = function() return name end,
                    getSynonyms = function() return synonyms end,
                    getChildren = function() return {} end,
                    getParent = function() return root end}
            end
            local words = {keyword('Gentoo Penguin', {'Near-threatened', 'Pygoscelis papua'}),
                keyword('Unknown bird', {'Least Concern'}),
                keyword('Adelie Penguin', {' Pygoscelis adeliae ', 'Adelie Penguin'})}
            values = {commonName = 'Gentoo Penguin, Unknown bird, Adelie Penguin', scientificName = 'Near-threatened'}
            writes = 0
            local photo = {
                getRawMetadata = function(self, key)
                    if key == 'keywords' then return words end
                    return {{id = 'commonName', value = values.commonName},
                        {id = 'scientificName', value = values.scientificName}}
                end,
                getFormattedMetadata = function() return 'penguins.nef' end,
                setPropertyForPlugin = function(self, plugin, key, value)
                    values[key] = value
                    writes = writes + 1
                end}
            local catalog = {getTargetPhotos = function() return {photo} end,
                withReadAccessDo = function(self, f) f() end,
                withWriteAccessDo = function(self, name, f) f() end}
            local modules = {
                LrApplication = {activeCatalog = function() return catalog end},
                LrTasks = {startAsyncTask = function(f) f() end},
                LrDialogs = {resetDoNotShowFlag = function() end, message = function() end,
                    promptForActionWithDoNotShow = function() error('Unexpected prompt') end},
                LrPrefs = {prefsForPlugin = function() return {speciesParentKeyword = 'Birds'} end}}
            function import(name) return modules[name] end
        ''')
        source = (PLUGIN / 'lookup.lua').read_text()
        lua.execute(source)
        self.assertEqual(lua.globals()['values'].scientificName,
                         'Pygoscelis papua, , Pygoscelis adeliae')
        self.assertEqual(lua.globals().writes, 2)
        lua.execute(source)
        self.assertEqual(lua.globals().writes, 2)
