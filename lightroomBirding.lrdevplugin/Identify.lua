local Tasks = import 'LrTasks'
local Dialogs = import 'LrDialogs'
local Files = import 'LrFileUtils'
local Paths = import 'LrPathUtils'
local Date = import 'LrDate'
local View = import 'LrView'
local Export = import 'LrExportSession'
local prefs = import 'LrPrefs'.prefsForPlugin()
local bridge = require 'Bidpipe'
local child = Paths.child

local function options(context, count)
    local f = View.osFactory()
    local p = import 'LrBinding'.makePropertyTable(context)
    local localConfig = child(_PLUGIN.path, 'launcher.txt')
    p.launcher = prefs.bidpipeLauncher or ''
    if p.launcher == '' and Files.exists(localConfig) then
        p.launcher = util.trim(Files.readFile(localConfig))
    end
    p.folder = prefs.bidpipeFolder or child(Paths.getStandardFilePath('documents'), 'BIDPIPE')
    p.backend = prefs.bidpipeBackend or 'cuda16'
    p.batch = prefs.bidpipeBatch or 50
    p.trial = false
    local function pathRow(label, key, folder)
        return f:row {
            f:static_text { title = label, width = 90 },
            f:edit_field { value = View.bind(key), width_in_chars = 50 },
            f:push_button { title = 'Browse...', action = function()
                local paths = Dialogs.runOpenPanel {
                    canChooseFiles = not folder, canChooseDirectories = folder,
                    canCreateDirectories = folder, allowsMultipleSelection = false,
                }
                if paths then p[key] = paths[1] end
            end },
        }
    end
    local answer = Dialogs.presentModalDialog {
        title = 'Identify birds in ' .. count .. ' selected photos',
        actionVerb = 'Run BIDPIPE',
        contents = f:column {
            bind_to_object = p, spacing = f:control_spacing(),
            pathRow('Launcher (.ps1)', 'launcher', false),
            pathRow('Save runs in', 'folder', true),
            f:row {
                f:static_text { title = 'Runtime', width = 90 },
                f:popup_menu { value = View.bind 'backend', items = {
                    {title='CUDA FP16', value='cuda16'}, {title='CUDA', value='cuda'},
                    {title='CPU', value='cpu'},
                }},
                f:static_text { title = 'Photos per report' },
                f:popup_menu { value = View.bind 'batch', items = {
                    {title='10', value=10}, {title='50', value=50}, {title='100', value=100},
                }},
            },
            f:checkbox { title = 'Development trial | Save catalog labels, keywords and evaluation data',
                value = View.bind 'trial' },
            f:static_text { title = 'Both modes retain full-size JPEGs, GPS if available and local reports. No catalog changes.' },
            f:static_text { title = 'Choose a trusted launcher and a private folder with enough space. Cancel takes effect between engine runs.' },
        },
    }
    if answer ~= 'ok' then return end
    assert(p.launcher:lower():match('%.ps1$') and Files.exists(p.launcher) == 'file',
        'Select a local BIDPIPE PowerShell launcher.')
    assert(p.folder:match('^%a:[/\\]'), 'Choose an absolute Windows output folder.')
    prefs.bidpipeFolder, prefs.bidpipeLauncher = p.folder, p.launcher
    prefs.bidpipeBackend, prefs.bidpipeBatch = p.backend, p.batch
    return p
end

local function process(context, run, photos, p)
    local scope = import 'LrProgressScope' { title = 'BIDPIPE bird identification' }
    scope:attachToFunctionContext(context)
    scope:setCancelable(true)
    local failed, firstError = 0, nil
    for first = 1, #photos, p.batch do
        if scope:isCanceled() then break end
        local batch = child(run, string.format('%06d', first))
        local input = child(batch, 'renders')
        local command = bridge.command(child(_PLUGIN.path, 'RunBidpipe.ps1'), batch)
        assert(Files.createAllDirectories(input))
        local selected, entries, byId = {}, {}, {}
        local started = Date.currentTime()
        for i = first, math.min(first+p.batch-1, #photos) do
            local photo = photos[i]
            local entry = bridge.entry(photo, p.trial, prefs.speciesParentKeyword)
            assert(not byId[entry.id], 'Duplicate photo ID ' .. entry.id)
            byId[entry.id] = entry
            entries[#entries+1] = entry
            if photo:getRawMetadata('fileFormat') == 'VIDEO' then
                entry.error = 'Video skipped'
            else
                selected[#selected+1] = photo
            end
        end
        scope:setCaption('Rendering photos starting at ' .. first .. ' of ' .. #photos)
        if #selected > 0 then
            local session = Export {
                photosToExport = selected,
                exportSettings = {
                    LR_export_destinationType = 'specificFolder',
                    LR_export_destinationPathPrefix = input,
                    LR_export_useSubfolder = false, LR_collisionHandling = 'rename',
                    LR_renamingTokensOn = false, LR_reimportExportedPhoto = false,
                    LR_format = 'JPEG', LR_jpeg_quality = 0.94, LR_export_colorSpace = 'sRGB',
                    LR_size_doConstrain = false, LR_useWatermark = false,
                    LR_metadata_keywordOptions = 'none', LR_metadata_exportKeywords = false,
                    LR_metadata_exportLocation = true,
                },
            }
            -- A menu command owns the export session. Lightroom has not started it for us.
            session:doExportOnCurrentTask()
            for _, rendition in session:renditions {progressScope=scope, stopIfCanceled=true} do
                local photo = rendition.photo
                local entry = assert(byId[bridge.id(photo)])
                local success, path = rendition:waitForRender()
                if success then entry.file = path else entry.error = tostring(path) end
                if scope:isCanceled() then break end
            end
        end
        local seen = {}
        for _, entry in ipairs(entries) do
            if entry.file then
                local path = entry.file:lower()
                assert(not seen[path], "Duplicate export path. Check virtual copies and file names.")
                seen[path] = true
            end
            if not entry.file then
                entry.error = entry.error or 'No rendition'
                firstError = firstError or entry.error
                failed = failed + 1
            end
        end
        bridge.write(child(batch, 'job.json'), {
            launcher = p.launcher, backend = p.backend, trial = p.trial, photos = entries,
            export = {format="JPEG", quality=0.94, colorSpace="sRGB", fullSize=true},
            keywordRoot = p.trial and prefs.speciesParentKeyword or nil,
            started = Date.timeToUserFormat(started, '%Y-%m-%dT%H:%M:%S'),
            renderSeconds = Date.currentTime()-started, canceled = scope:isCanceled(),
        })
        if scope:isCanceled() then break end
        scope:setCaption('Identifying photos ' .. first .. ' to ' .. (first+#entries-1) .. ' of ' .. #photos)
        assert(Tasks.execute(command) == 0, 'BIDPIPE failed. See ' .. child(batch, 'runner.log'))
        -- Only remove our own staging exports once the runner confirms report copies.
        for _, entry in ipairs(entries) do
            if entry.file and Paths.parent(entry.file) == input and Files.exists(entry.file) == 'file' then Files.delete(entry.file) end
        end
        scope:setPortionComplete(first+#entries-1, #photos)
    end
    local canceled = scope:isCanceled()
    scope:done()
    if not canceled and failed == #photos then
        Dialogs.message('Lightroom export failed',
            'No photos rendered. BIDPIPE did not run. First error: ' .. firstError ..
            '\nCheck that Lightroom can export the selected originals as JPEGs. Details in ' .. run, 'warning')
        return
    end
    Dialogs.message(canceled and 'BIDPIPE canceled' or 'BIDPIPE finished',
        failed .. ' skipped or failed renders. Completed reports are in ' .. run)
end

Tasks.startAsyncTask(function()
    local run
    local ok, err = Tasks.pcall(function()
        import 'LrFunctionContext'.callWithContext('Identify birds', function(context)
            local catalog = import 'LrApplication'.activeCatalog()
            if not catalog:getTargetPhoto() then
                Dialogs.message('Select photos to identify first.')
                return
            end
            local photos = catalog:getTargetPhotos()
            local p = options(context, #photos)
            if not p then return end
            assert(Files.createAllDirectories(p.folder))
            local name = Date.timeToUserFormat(Date.currentTime(), '%Y%m%d-%H%M%S')
            local path = Files.chooseUniqueFileName(child(p.folder, name))
            local ok, created = Files.createAllDirectories(path)
            assert(ok and created, "Could not create a fresh run directory.")
            run = path
            process(context, run, photos, p)
        end)
    end)
    if not ok then Dialogs.message('BIDPIPE', tostring(err), 'critical') end
    if run then
        local index = child(run, 'index.html')
        import 'LrShell'.revealInShell(Files.exists(index) and index or run)
    end
end)
