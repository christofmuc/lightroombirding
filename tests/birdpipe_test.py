"""Run the Lightroom menu in Lua 5.1 with mocked Windows and macOS hosts."""
import json
from pathlib import Path
import shlex
import unittest

from lupa.lua51 import LuaRuntime

PLUGIN = Path(__file__).resolve().parents[1] / 'lightroomBirding.lrdevplugin'


class MenuTest(unittest.TestCase):
    def run_menu(self, trial=False, cancel=False, empty=False, mode="lightroom", place="", mac=False):
        lua = LuaRuntime()
        lua.globals().MAC_ENV = mac
        lua.globals().trial, lua.globals().cancel, lua.globals().empty = trial, cancel, empty
        lua.globals().place = place
        lua.globals().mode = mode
        lua.globals().plugin = PLUGIN.as_posix()
        lua.execute(r"""
            package.path = plugin .. '/?.lua;' .. package.path
            _PLUGIN = {path=plugin}
            local noop = function() end
            local parent = {getName=function() return 'Birds' end}
            local word = {
                getParent=function() return parent end, getChildren=function() return {} end,
                getName=function() return 'Zwergtaucher' end,
                getSynonyms=function() return {'Least Concern','Tachybaptus ruficollis'} end,
            }
            local function photo(id)
                return {
                    getRawMetadata=function(_, key)
                        if key=='keywords' then assert(trial); return {word} end
                        if key=='uuid' then return id end
                        if key=='path' then return 'D:/'..id..'.NEF' end
                        if key=='gps' then return {latitude=51.2,longitude=11} end
                    end,
                    getFormattedMetadata=function(_, key)
                        if key=='fileName' then return 'Möwe "1".NEF' end
                    end,
                    getPropertyForPlugin=function(_, _, key)
                        assert(trial)
                        if key=='speciesCount' then return '3' end
                    end,
                }
            end
            local prefs = {speciesParentKeyword='Birds', birdpipeEngine=MAC_ENV and "/Users/O'Brien/Bird Pipe/birdpipe" or 'D:/Bird Pipe/birdpipe.exe', birdpipeBatch=2}
            local props = {}
            local view = setmetatable({}, {__index=function() return noop end})
            local scope = {setCancelable=noop, setCaption=noop, attachToFunctionContext=noop,
                isCanceled=function() return cancel and rendered end, done=noop, setPortionComplete=noop}
            local modules = {
                LrApplication={activeCatalog=function() return {
                    getTargetPhoto=function() return not empty end,
                    getTargetPhotos=function() assert(not empty); return {photo('a'),photo('b'),photo('c')} end,
                } end},
                LrFunctionContext={callWithContext=function(_, f) f({}) end},
                LrDialogs={message=function(_, msg, kind) assert(kind~='critical',msg) end,
                    presentModalDialog=function() assert(props.place=='' and props.online==false); props.place=place; assert(props.trial==false and props.mode=='embedded'); props.trial=trial; props.mode=mode; if mode=='compare' then trial=true end; return 'ok' end},
                LrFileUtils={createAllDirectories=function() return true,true end,
                    readFile=function() return '1' end, exists=function() return 'file' end, chooseUniqueFileName=function(p) return p end},
                LrPathUtils={child=function(a,b) return a..'/'..b end, parent=noop,
                    getStandardFilePath=function() return MAC_ENV and '/Users/Some $user/work space' or 'D:/work space' end},
                LrDate={currentTime=function() return 1 end, timeToUserFormat=function() return 'today' end},
                LrPrefs={prefsForPlugin=function() return prefs end},
                LrView={osFactory=function() return view end,bind=noop},
                LrBinding={makePropertyTable=function() return props end},
                LrShell={revealInShell=noop}, LrProgressScope=function() return scope end,
                LrTasks={pcall=pcall,startAsyncTask=function(f) f() end,
                    execute=function(cmd) assert(cmd:find('work space')); lastCommand=cmd; calls=calls+1; return 0 end},
                LrExportSession=function(options)
                    assert(mode~='embedded')
                    local photos=options.photosToExport
                    assert(not options.exportSettings.LR_reimportExportedPhoto)
                    local started = false
                    return {doExportOnCurrentTask=function() assert(not started); started=true end,
                        renditions=function()
                        assert(started, 'Export must start before collecting renditions')
                        local i=#photos+1
                        return function()
                            i=i-1
                            if i>0 then
                                return i,{photo=photos[i], waitForRender=function()
                                    rendered=true
                                    local id=photos[i]:getRawMetadata('uuid')
                                    if id=='b' then return false,'offline' end
                                    return true,'D:\\'..id..'.jpg'
                                end}
                            end
                        end
                    end}
                end,
            }
            function import(name) return assert(modules[name],name) end
            calls=0
            jobs={}
            io.open=function(path)
                return {write=function(_,data) if path:match('job%.json$') then table.insert(jobs,data) end; return true end,close=function() return true end}
            end
        """)
        lua.execute((PLUGIN/'Identify.lua').read_text(encoding='utf8'))
        self.command = lua.globals().lastCommand
        return lua.globals().calls, [json.loads(v) for v in lua.globals().jobs.values()]

    def test_embedded_without_export(self):
        calls, jobs = self.run_menu(mode='embedded')
        self.assertEqual(calls, 2)
        self.assertEqual(jobs[0]['photos'][0]['original'], 'D:/a.NEF')
        self.assertNotIn('file', jobs[0]['photos'][0])

    def test_paired_trial(self):
        calls, jobs = self.run_menu(mode='compare')
        self.assertEqual(calls, 4)
        self.assertEqual([j['mode'] for j in jobs], ['embedded','lightroom']*2)
        self.assertTrue(all(j['trial'] and j['compare'] for j in jobs))
        self.assertEqual(jobs[0]['photos'][0]['id'], jobs[1]['photos'][0]['id'])
        self.assertIn('reference', jobs[0]['photos'][0])
        self.assertNotIn('file', jobs[0]['photos'][0])
        self.assertIn('file', jobs[1]['photos'][0])

    def test_place_hint_keeps_gps_and_requires_opt_in(self):
        _, jobs = self.run_menu(mode='compare', place='  Neusiedler See  ')
        for job in jobs:
            self.assertEqual(job['place'], 'Neusiedler See')
            self.assertFalse(job['online'])
            self.assertEqual(job['photos'][0]['metadata']['latitude'], 51.2)
        _, jobs = self.run_menu()
        self.assertNotIn('place', jobs[0])

    def test_selected_batches(self):
        calls, jobs = self.run_menu(trial=True)
        self.assertEqual(calls, 2)
        a, b = jobs[0]['photos']
        self.assertEqual(a['file'], 'D:\\a.jpg')
        self.assertEqual(a['reference']['source'], 'Möwe "1".NEF')
        self.assertEqual(a['reference']['synonyms'], 'Tachybaptus ruficollis')
        self.assertEqual(b['error'], 'offline')
        self.assertEqual(jobs[1]['photos'][0]['id'], 'c')

    def test_no_reference_by_default(self):
        _, jobs = self.run_menu()
        self.assertNotIn('reference', jobs[0]['photos'][0])

    def test_empty_and_canceled(self):
        self.assertEqual(self.run_menu(empty=True), (0, []))
        calls, jobs = self.run_menu(cancel=True)
        self.assertEqual(calls, 0)
        self.assertTrue(jobs[0]['canceled'])


    def test_native_commands(self):
        _, jobs = self.run_menu(mac=True, mode='compare',place='$(invalid)')
        self.assertTrue(all(j['backend']=='cpu' and 'launcher' not in j for j in jobs))
        self.assertEqual(shlex.split(self.command), ["/Users/O'Brien/Bird Pipe/birdpipe", "--batch",
                         "/Users/Some $user/work space/Birdpipe/today/lightroom/000003"])
        _, jobs = self.run_menu(mode='embedded')
        self.assertEqual(self.command, '""D:/Bird Pipe/birdpipe.exe" --batch "D:/work space/Birdpipe/today/000003""')
