"""Run with Python and lupa: python -m unittest discover -s tests -p '*_test.py'.
Optional: set EBIRD_WORKBOOK to a downloaded official XLSX for a live-data check.
"""
import os
from pathlib import Path
import unittest
import zipfile
import xml.etree.ElementTree as ET

from lupa.lua51 import LuaRuntime, LuaError

ROOT = Path(__file__).resolve().parents[1]
PLUGIN = ROOT / 'lightroomBirding.lrdevplugin'
NS = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
REL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'


def workbook():
    """Synthetic workbook using reordered sheet files and both string encodings."""
    def sheet(rows):
        data = []
        for number, row in enumerate(rows, 1):
            cells = []
            for i, value in enumerate(row):
                address = chr(65 + i) + str(number)
                if isinstance(value, int):
                    cells.append(f'<c r="{address}" t="s"><v>{value}</v></c>')
                else:
                    from xml.sax.saxutils import escape
                    cells.append(f'<c r="{address}" t="inlineStr"><is><t>{escape(value)}</t></is></c>')
            data.append('<row>' + ''.join(cells) + '</row>')
        return f'<worksheet xmlns="{NS}"><sheetData>{"".join(data)}</sheetData></worksheet>'

    return {
        'xl/workbook.xml': f'<workbook xmlns="{NS}" xmlns:r="{REL}"><sheets><sheet name="subnational1 regions" r:id="rId9"/><sheet name="countries" r:id="rId8"/></sheets></workbook>',
        'xl/_rels/workbook.xml.rels': f'<Relationships><Relationship Id="rId9" Type="{REL}/worksheet" Target="worksheets/states.xml"/><Relationship Id="rId8" Type="{REL}/worksheet" Target="/xl/worksheets/countries.xml"/><Relationship Id="rId7" Type="{REL}/sharedStrings" Target="sharedStrings.xml"/></Relationships>',
        'xl/sharedStrings.xml': f'<sst xmlns="{NS}"><si><t>Germany</t></si><si><r><t>Baden-</t></r><r><t>Württemberg</t></r></si></sst>',
        'xl/worksheets/countries.xml': sheet([['country_code', 'country_name'], ['DE', 0], ['US', 'United States']]),
        'xl/worksheets/states.xml': sheet([['country_code', 'country_name', 'subnational1_code', 'subnational1_name'], ['DE', 0, 'DE-BW', 1], ['DE', 0, 'DE-BY', 'Bayern'], ['US', 'United States', 'US-CA', 'California'], ['DE', 0, 'DE-', 'Germany'], ['US', 'United States', 'US-NY', 'Name, with "quotes"']]),
    }


class RegionCodesTest(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime(unpack_returned_tuples=True)
        self.files = workbook()
        self.cached = ''
        sdk = {'LrXml': self.lua.table_from({'parseXml': lambda xml: self.node(ET.fromstring(xml))}),
               'LrFileUtils': self.lua.table_from({'readFile': lambda path: self.cached})}
        self.lua.globals().import_sdk = lambda name: sdk.get(name, self.lua.table())
        self.lua.globals().plugin_dir = str(PLUGIN).replace('\\', '/')
        self.lua.execute('import = import_sdk; package.path = plugin_dir .. "/?.lua;" .. package.path; package.loaded.Util = {}; regions = require "RegionCodes"')
        self.regions = self.lua.globals().regions

    def text_node(self, text):
        return self.lua.table_from({'type': lambda *_: 'text', 'text': lambda *_: text})

    def node(self, element):
        nodes = []
        if element.text:
            nodes.append(self.text_node(element.text))
        for child in element:
            nodes.append(self.node(child))
            if child.tail:
                nodes.append(self.text_node(child.tail))
        attrs = {key.split('}')[-1]: self.lua.table_from({'value': value}) for key, value in element.attrib.items()}
        return self.lua.table_from({'type': lambda *_: 'element', 'name': lambda *_: element.tag.split('}')[-1],
                                    'childCount': lambda *_: len(nodes), 'childAtIndex': lambda _, i: nodes[i-1],
                                    'attributes': lambda *_: self.lua.table_from(attrs)})

    def convert(self):
        return self.regions.convert(lambda member: self.files[member])

    def test_conversion_and_lookup(self):
        self.cached, countries, states = self.convert()
        self.assertEqual((countries, states), (2, 4))
        state_map, country_map, allowed, names = self.regions.read('ignored')
        self.assertEqual(state_map['Germany']['Baden-Württemberg'], 'BW')
        self.assertEqual(state_map['Germany']['Bayern'], 'BY')
        self.assertIsNone(state_map['Germany']['Germany'])
        self.assertEqual(state_map['United States']['California'], 'CA')
        self.assertEqual(state_map['United States']['Name, with "quotes"'], 'NY')
        self.assertEqual(country_map['Germany'], 'DE')
        self.assertTrue(allowed['US'])
        self.assertEqual(names['DE'], 'Germany')

    def test_legacy_csv_and_alias(self):
        self.cached = '\ufeff"DE",,"Germany","Country"\r\n"DE-BY","Bayern","Germany","State","Bavaria"\r\n'
        states, _, _, _ = self.regions.read('ignored')
        self.assertEqual(states['Germany']['Bavaria'], 'BY')

    def test_invalid_headers(self):
        self.files['xl/worksheets/states.xml'] = self.files['xl/worksheets/states.xml'].replace('subnational1_code', 'wrong')
        with self.assertRaisesRegex(LuaError, 'Unexpected state worksheet headers'):
            self.convert()

    def test_unknown_country(self):
        self.files['xl/worksheets/states.xml'] = self.files['xl/worksheets/states.xml'].replace('DE-BY', 'ZZ-BY').replace('<t>DE</t>', '<t>ZZ</t>')
        with self.assertRaisesRegex(LuaError, 'Unknown country'):
            self.convert()

    def test_invalid_state_code(self):
        self.files['xl/worksheets/states.xml'] = self.files['xl/worksheets/states.xml'].replace('DE-BY', 'US-BY')
        with self.assertRaisesRegex(LuaError, 'Invalid state code'):
            self.convert()

    def test_no_country_codes(self):
        self.cached = 'nothing useful\n'
        with self.assertRaisesRegex(LuaError, 'No country codes'):
            self.regions.read('ignored')

    @unittest.skipUnless(os.environ.get('EBIRD_WORKBOOK'), 'optional official workbook')
    def test_official_workbook(self):
        with zipfile.ZipFile(os.environ['EBIRD_WORKBOOK']) as archive:
            self.cached, countries, states = self.regions.convert(lambda member: archive.read(member).decode('utf-8'))
        self.assertGreater(countries, 200)
        self.assertGreater(states, 3000)
        state_map, country_map, _, names = self.regions.read('ignored')
        self.assertEqual(country_map['Germany'], 'DE')
        self.assertEqual(state_map[names['DE']]['Bayern'], 'BY')
        self.assertEqual(state_map['United States']['California'], 'CA')
        self.assertEqual(state_map['United Kingdom']['England'], 'ENG')
        print(f'Official workbook: {countries} countries, {states} states')


if __name__ == '__main__':
    unittest.main()
