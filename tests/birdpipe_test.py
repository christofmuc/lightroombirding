"""Run the Lightroom menu in Lua 5.1 and exercise the Windows adapter offline."""
import csv
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from lupa.lua51 import LuaRuntime

PLUGIN = Path(__file__).resolve().parents[1] / 'lightroomBirding.lrdevplugin'


class MenuTest(unittest.TestCase):
    def run_menu(self, trial=False, cancel=False, empty=False, mode="lightroom", place=""):
        lua = LuaRuntime()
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
            local prefs = {speciesParentKeyword='Birds', birdpipeLauncher='D:/run.ps1', birdpipeBatch=2}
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
                    getStandardFilePath=function() return 'D:/work space' end},
                LrDate={currentTime=function() return 1 end, timeToUserFormat=function() return 'today' end},
                LrPrefs={prefsForPlugin=function() return prefs end},
                LrView={osFactory=function() return view end,bind=noop},
                LrBinding={makePropertyTable=function() return props end},
                LrShell={revealInShell=noop}, LrProgressScope=function() return scope end,
                LrTasks={pcall=pcall,startAsyncTask=function(f) f() end,
                    execute=function(cmd) assert(cmd:find('work space')); calls=calls+1; return 0 end},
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


@unittest.skipUnless(shutil.which('powershell.exe'), 'Windows adapter')
class AdapterTest(unittest.TestCase):
    def test_place_delegates_to_engine(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            launcher = root / 'fake.ps1'
            (root/'counts.json').touch()
            launcher.write_text("""if ($args[0] -ne '--resolve-place' -or $args[1] -ne 'Sample Bay, AU') { exit 3 }
if ($args[2] -ne '--place-cache' -or $args[3] -ne $PSScriptRoot) { exit 4 }
if ($args.Count -eq 5 -and $args[4] -ne '--online') { exit 5 }
$args.Count | Set-Content "$PSScriptRoot/count.txt"
Write-Output "$PSScriptRoot/counts.json"
exit 0""",encoding='ascii')
            for online in (False,True):
                result = subprocess.check_output(['powershell.exe','-NoProfile','-NonInteractive',
                    '-ExecutionPolicy','RemoteSigned','-File',PLUGIN/'Place.ps1','-Cache',temp,
                    '-Launcher',launcher,'-Place','Sample Bay, AU'] + (['-Online'] if online else []), text=True)
                self.assertEqual(Path(result.strip()), root/'counts.json')
                self.assertEqual(int((root/'count.txt').read_text()), 4 + int(online))

    def test_comparison_joins_by_id(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            fields = ['photo_id','labels','status','render_error','suggestion']
            for side, values in [('embedded', [('a','A','match','','A'),('b','B','miss','','A'),
                                                ('c','','preview-error','missing','')]),
                                 ('lightroom', [('b','B','match','','B'), ('a','A','miss','','B'),
                                               ('c','','unlabeled','','A')])]:
                batch = root/side/'000001'
                batch.mkdir(parents=True)
                with (batch/'rows.csv').open('w', newline='') as f:
                    writer = csv.writer(f)
                    writer.writerow(fields)
                    writer.writerows(values)
                subprocess.run(['powershell.exe','-NoProfile','-NonInteractive','-ExecutionPolicy',
                                'RemoteSigned','-File',PLUGIN/'Compare.ps1','-Run',root,
                                '-Name','000001','-Mode',side], check=True)
            with (root/'comparison.csv').open(encoding='utf-8-sig') as file:
                rows = list(csv.DictReader(file))
            self.assertEqual([r['outcome'] for r in rows], ['embedded','lightroom','incomplete'])
            self.assertIn('2 complete pairs', (root/'index.html').read_text())

    def test_replay_and_evaluation(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp) / 'trial with spaces'
            root.mkdir()
            original = str(root/'archive.NEF')
            (root/'archive.xmp').write_text("""<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
                xmlns:dc="http://purl.org/dc/elements/1.1/"><rdf:Description><dc:subject><rdf:Bag>
                <rdf:li>Birds</rdf:li><rdf:li>House Sparrow</rdf:li><rdf:li>Passer domesticus</rdf:li>
                </rdf:Bag></dc:subject></rdf:Description></rdf:RDF>""", encoding='utf8')
            launcher = root / 'fake.ps1'
            launcher.write_text(r"""
                $m = Get-Content -Raw -LiteralPath $args[7] | ConvertFrom-Json
                $out = $args[9]
                if ($args[10] -ne '--worker-dir' -or !$args[11]) { exit 4 }
                if ($m.photos[0].reference) { exit 3 }
                New-Item -ItemType Directory -Path "$out\photos" | Out-Null
                '<script type="application/json" id="references">{}</script>' | Set-Content "$out\index.html"
                $results = @(foreach ($p in $m.photos) {
                    $s = @{scientific='Anas platyrhynchos';score=0.25}
                    if ($p.id -eq 'g') { $s = @{rank='genus';scientific='Larus sp.';common='Gull'} }
                    New-Item -ItemType File -Path "$out\photos\$($p.id).jpg" | Out-Null
                    @{photo_id=$p.id;report_image="photos/$($p.id).jpg";suggestion=$s;
                      suggestions=@(@{scientific='Other'},$s);regions=@()
                      surprises=@(if ($p.id -eq 'b') { @{kind='seasonal';scientific='Anas platyrhynchos';strong_crop=$true} })
                      verdict=@{primary=$s;taxa=@($s; if ($p.id -eq 'b') { @{scientific='Passer domesticus'} });method='single_region';primary_region=1}}
                })
                @{version=1;results=$results;worker_pid=123;worker_reused=$true} | ConvertTo-Json -Depth 6 | Set-Content "$out\results.json"
                exit 0
            """, encoding='ascii')
            for n, photos in enumerate([
                [dict(id='a', file='a.jpg', original=original, reference=dict(synonyms='Anas platyrhynchos')),
                 dict(id='b', file='b.jpg', original=original, reference=dict(source='archive.NEF')),
                 dict(id='v', file='v.jpg', original=original, reference=dict(copy='Virtual')), dict(id='c', error='missing')],
                [dict(id='d', file='d.jpg', reference=dict(scientific='Other, Another')),
                 dict(id='g', file='g.jpg', reference=dict(scientific='Larus cachinnans'))],
                [dict(id='e', error='offline')],
            ]):
                batch = root / f'{n:06}'
                batch.mkdir()
                job = dict(trial=True, backend='cpu', launcher=str(launcher), photos=photos)
                (batch/'job.json').write_text(json.dumps(job), encoding='utf8')
                subprocess.run(['powershell.exe', '-NoProfile', '-NonInteractive', '-ExecutionPolicy',
                                'RemoteSigned', '-File', PLUGIN/'RunBirdpipe.ps1', '-Batch', batch], check=True)
                if n != 2:
                    manifest = json.loads((batch/'manifest.json').read_text())
                    self.assertTrue((batch/manifest['photos'][0]['file']).is_file())
            with (root/'batches.csv').open(encoding='utf-8-sig') as batches:
                first = next(csv.DictReader(batches))
                self.assertEqual((first['worker_pid'], first['worker_reused']), ('123', 'True'))
            self.assertIn('Birdpipe did not run', (root/'index.html').read_text())
            with (root/'evaluation.csv').open(encoding='utf-8-sig') as file:
                rows = list(csv.DictReader(file))
            self.assertEqual([r['status'] for r in rows],
                             ['match','miss','unlabeled','render-error','miss','species-unresolved','render-error'])
            self.assertEqual(rows[5]['identification_rank'], 'genus')
            self.assertEqual(rows[5]['score'], '')
            self.assertEqual(rows[5]['verdict_unresolved'], 'True')
            self.assertEqual(rows[5]['verdict_agrees'], '')
            self.assertEqual(rows[0]['verdict_agrees'], 'True')
            self.assertEqual(rows[1]['verdict_agrees'], 'False')
            self.assertEqual(rows[1]['verdict_any_agrees'], 'True')
            self.assertEqual(rows[1]['verdict_species_count'], '2')
            with (root/'surprises.csv').open(encoding='utf-8-sig') as file:
                alerts = list(csv.DictReader(file))
            self.assertEqual([(a['photo_id'], a['kind']) for a in alerts], [('b', 'seasonal')])
            self.assertEqual(rows[1]['strong_surprise'], 'True')
            self.assertEqual(rows[1]['label_source'], 'XMP')
            self.assertEqual(rows[1]['labels'], 'Passer domesticus')
            refs = json.loads((root/'000000/references.json').read_bytes())
            self.assertEqual(set(refs), {'a','b'})
            self.assertEqual(refs['a']['source'], 'keyword')
            self.assertIn('Passer domesticus', (root/'000000/report/index.html').read_text())
            self.assertNotIn('Passer domesticus', (root/'000000/manifest.json').read_text())
            self.assertEqual(rows[0]['whole_top5_rank'], '2')
            self.assertEqual(rows[0]['score'], '0.25')
