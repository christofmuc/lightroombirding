"""Run the eBird exporter against a mock Lightroom catalog."""
import csv
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from lupa.lua51 import LuaRuntime

PLUGIN = Path(__file__).resolve().parents[1] / 'lightroomBirding.lrdevplugin'


class ExportTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / 'records.csv'
        lua = LuaRuntime()
        lua.execute((PLUGIN / 'alpenglowUtil.lua').read_text(encoding='utf-8'))
        lua.execute("""
            package.loaded.alpenglowUtil = true
            package.loaded.strict = true
            package.loaded.Require = {reload = function() end}
            package.loaded.Debug = {init = function() return {showErrors = function(f) return f end} end}
            package.loaded.RegionCodes = {read = function() return {}, {}, {}, {} end}
            values = {}
            local photo = {
                getRawMetadata = function(self, key)
                    if key == 'customMetadata' then
                        local entries = {}
                        for k, v in pairs(values) do
                            table.insert(entries, {id = k, value = v})
                        end
                        return entries
                    end
                end,
                getFormattedMetadata = function(self, key)
                    if key == 'location' then return 'Lake, north' end
                end,
                setPropertyForPlugin = function(self, plugin, k, v) values[k] = v end}
            local catalog = {
                getTargetPhotos = function() return {photo} end,
                withReadAccessDo = function(self, f) f() end,
                withWriteAccessDo = function(self, name, f) f() end}
            local modules = {
                LrApplication = {activeCatalog = function() return catalog end},
                LrTasks = {startAsyncTask = function(f) f() end},
                LrDialogs = {message = function() end},
                LrDate = {timeToUserFormat = function() return '01/01/2027' end},
                LrFileUtils = {exists = function() return true end},
                LrPrefs = {prefsForPlugin = function() return {stateAndCountryCodeTable = 'mock'} end}}
            function import(name) return modules[name] end
        """)
        self.values = lua.globals()['values']
        source = (PLUGIN / 'export.lua').read_text(encoding='utf-8').rstrip()
        # Invoke the actual export command without opening its dialog.
        self.export = lua.execute(source.removesuffix('exportToEbirdLibraryItem.openDialog()')
                                  + 'return exportToEbirdLibraryItem.export')

    def rows(self):
        self.export(str(self.path), False, True, False)
        with self.path.open(newline='') as stream:
            return list(csv.reader(stream))

    def test_blank_names_remain_eligible_for_retry(self):
        for name in (None, '', ' \t ', ',  ,'):
            with self.subTest(name=name):
                self.values.wasExported = None
                self.values.commonName = name
                self.assertEqual(self.rows(), [])
                self.assertIsNone(self.values.wasExported)
                self.values.commonName = 'Robin'
                self.assertEqual(self.rows()[0][0], 'Robin')
                self.assertEqual(self.values.wasExported, 'Y')
                self.assertEqual(self.rows(), [])

    def test_blank_slots_preserve_species_alignment_and_csv_columns(self):
        self.values.commonName = 'Robin, , Great Tit,'
        self.values.scientificName = 'Erithacus rubecula,,Parus major,'
        self.values.speciesComments = 'adult, feeding'
        self.values.comments = 'light, cold'
        rows = self.rows()
        self.assertEqual([row[:3] for row in rows], [
            ['Robin', 'Erithacus', 'rubecula'], ['Great Tit', 'Parus', 'major']])
        for row in rows:
            self.assertEqual(len(row), 19)
            self.assertEqual(row[4:6], ['adult, feeding', 'Lake, north'])
            self.assertEqual(row[-1], 'light, cold')
        self.assertEqual(self.values.wasExported, 'Y')
