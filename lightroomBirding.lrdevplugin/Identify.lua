local Tasks = import 'LrTasks'
local Dialogs = import 'LrDialogs'
local Files = import 'LrFileUtils'
local Paths = import 'LrPathUtils'
local Date = import 'LrDate'
local View = import 'LrView'
local Export = import 'LrExportSession'
local prefs = import 'LrPrefs'.prefsForPlugin()
local bridge = require 'Birdpipe'
local child = Paths.child

local function options(context, count)
    local f = View.osFactory()
    local p = import 'LrBinding'.makePropertyTable(context)
    local localConfig = child(_PLUGIN.path, 'engine.txt')
    p.engine = prefs.birdpipeEngine or ''
    if p.engine == '' and Files.exists(localConfig) then
        p.engine = util.trim(Files.readFile(localConfig))
    end
    local docs = Paths.getStandardFilePath('documents')
    local legacy = prefs.bidpipeFolder
    if legacy == child(docs, 'BIDPIPE') then legacy = nil end
    p.folder = prefs.birdpipeFolder or legacy or child(docs, 'Birdpipe')
    p.backend = MAC_ENV and 'cpu' or prefs.birdpipeBackend or prefs.bidpipeBackend or 'cuda16'
    p.batch = prefs.birdpipeBatch or prefs.bidpipeBatch or 50
    p.mode = 'embedded'
    p.trial = false
    p.place, p.online = '', false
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
        actionVerb = 'Run Birdpipe',
        contents = f:column {
            bind_to_object = p, spacing = f:control_spacing(),
            f:row {
                f:static_text { title = 'Image source', width = 90 },
                f:popup_menu { value = View.bind 'mode', items = {
                    {title='NEF embedded JPEG (camera image, no Lightroom edits)', value='embedded'},
                    {title='Lightroom developed JPEG (includes edits)', value='lightroom'},
                    {title='Compare both (always saves development trial data)', value='compare'},
                }},
            },
            f:row {
                f:static_text { title = 'Place hint', width = 90 },
                f:edit_field { value = View.bind 'place', width_in_chars = 40 },
                f:static_text { title = 'Optional, for all selected photos' },
            },
            f:static_text { title = 'Use a country, region or local name. Add a country code if ambiguous.' },
            f:checkbox { title = 'Look up uncached places online (GBIF regions and counts, Photon for other names)',
                value = View.bind 'online' },
            pathRow('Birdpipe app', 'engine', false),
            pathRow('Save runs in', 'folder', true),
            f:row {
                f:static_text { title = 'Runtime', width = 90 },
                f:popup_menu { value = View.bind 'backend', items = MAC_ENV and {{title='CPU', value='cpu'}} or {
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
            f:static_text { title = 'Runs retain JPEGs, GPS if available and local reports. No catalog changes.' },
            f:static_text { title = 'Choose a trusted executable and a private folder with enough space. Cancel takes effect between engine runs.' },
        },
    }
    if answer ~= 'ok' then return end
    p.place = util.trim(p.place or '')
    if p.mode == 'compare' then p.trial = true end
    local function absolute(path)
        if MAC_ENV then return path:sub(1,1) == '/' end
        return path:match('^%a:[/\\]') or path:match('^\\\\')
    end
    assert(absolute(p.engine) and Files.exists(p.engine) == 'file'
        and (MAC_ENV or p.engine:lower():match('%.exe$')), 'Select the local Birdpipe executable.')
    assert(absolute(p.folder), 'Choose an absolute output folder.')
    prefs.birdpipeFolder, prefs.birdpipeEngine = p.folder, p.engine
    prefs.birdpipeBackend, prefs.birdpipeBatch = p.backend, p.batch
    return p
end

local function render(selected, byId, input, scope)
    assert(Files.createAllDirectories(input))
    local session = Export {
        photosToExport = selected,
        exportSettings = {
            LR_export_destinationType = 'specificFolder',
            LR_export_destinationPathPrefix = input,
            LR_export_useSubfolder = false, LR_collisionHandling = 'rename',
            LR_renamingTokensOn = false, LR_reimportExportedPhoto = false,
            LR_format = 'JPEG', LR_jpeg_quality = 0.94, LR_export_colorSpace = 'sRGB',
            LR_size_doConstrain = false, LR_useWatermark = false,
        },
    }
    -- Keep cancellation responsive even when Lightroom blocks inside its exporter.
    local done, success, reason
    Tasks.startAsyncTask(function()
        success, reason = Tasks.pcall(function() session:doExportOnCurrentTask() end)
        done = true
    end)
    local lastChange, count = Date.currentTime(), 0
    while not done do
        if scope:isCanceled() then return end
        Tasks.sleep(1)
        local n = 0
        for _ in Files.files(input) do n = n + 1 end
        if n ~= count then lastChange, count = Date.currentTime(), n end
        scope:setCaption('Lightroom export | ' .. count .. ' of ' .. #selected .. ' files')
        if Date.currentTime() - lastChange > 120 then
            return 'No Lightroom export progress for two minutes. Check for dialogs or offline files.'
        end
    end
    if not success then return tostring(reason) end
    local seen = {}
    for _, rendition in session:renditions {progressScope=scope, stopIfCanceled=true} do
        local entry = assert(byId[bridge.id(rendition.photo)])
        local ok, path = rendition:waitForRender()
        if ok then
            assert(not seen[path:lower()], 'Duplicate Lightroom export path.')
            seen[path:lower()] = true
            entry.file = path
        else
            entry.error = tostring(path)
        end
        if scope:isCanceled() then return end
    end
end

local function runBatch(run, p, mode, first, entries, selected, byId, scope)
    local compare = p.mode == 'compare'
    local folder = compare and child(run, mode) or run
    local batch = child(folder, string.format('%06d', first))
    local input = child(batch, 'renders')
    local command = bridge.command(p.engine, batch)
    assert(Files.createAllDirectories(batch))
    local started = Date.currentTime()
    local job = {
        backend = p.backend, trial = p.trial, photos = entries,
        place = p.place ~= '' and p.place or nil, online = p.online,
        mode = mode, compare = compare, keywordRoot = p.trial and prefs.speciesParentKeyword or nil,
        started = Date.timeToUserFormat(started, '%Y-%m-%dT%H:%M:%S'),
    }
    local problem
    if mode == 'lightroom' and #selected > 0 then
        scope:setCaption('Lightroom export starting at photo ' .. first)
        job.export = {format='JPEG', quality=0.94, colorSpace='sRGB', fullSize=true}
        bridge.write(child(batch, 'export-request.json'), job)
        local ok, err = Tasks.pcall(function() return render(selected, byId, input, scope) end)
        problem = err and tostring(err) or (not ok and 'Lightroom export failed' or nil)
    end
    for _, entry in ipairs(entries) do
        if mode == 'lightroom' and not entry.file then
            entry.error = entry.error or problem or 'No rendition'
        end
    end
    job.renderSeconds = Date.currentTime()-started
    job.canceled = scope:isCanceled()
    bridge.write(child(batch, 'job.json'), job)
    if job.canceled then return 0 end
    scope:setCaption(mode .. (job.place and ' | ' .. job.place or '') .. ' | Identifying photos ' .. first .. ' to ' .. (first+#entries-1))
    assert(Tasks.execute(command) == 0, 'Birdpipe failed. See ' .. child(batch, 'runner.log'))
    local notice = child(batch, 'place-warning.txt')
    if Files.exists(notice) then
        p.placeWarning = Files.readFile(notice)
        p.online = false
    end
    -- Only remove exports created in the new Lightroom staging directory.
    if mode == 'lightroom' then
        for _, entry in ipairs(entries) do
            if entry.file and Paths.parent(entry.file) == input and Files.exists(entry.file) == 'file' then
                Files.delete(entry.file)
            end
        end
    end
    local count = assert(tonumber(Files.readFile(child(batch, 'processed.txt'))))
    return count, problem
end

local function process(context, run, photos, p)
    local scope = import 'LrProgressScope' { title = 'Birdpipe bird identification' }
    scope:attachToFunctionContext(context)
    scope:setCancelable(true)
    local modes = p.mode == 'compare' and {'embedded', 'lightroom'} or {p.mode}
    local processed, expected, warning = 0, 0, nil
    for first = 1, #photos, p.batch do
        if scope:isCanceled() or warning then break end
        local selected, entries, byId = {}, {}, {}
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
                if p.mode ~= 'lightroom' or p.trial then entry.original = photo:getRawMetadata('path') end
            end
        end
        for i, mode in ipairs(modes) do
            if scope:isCanceled() then break end
            local count, err = runBatch(run, p, mode, first, entries, selected, byId, scope)
            processed, expected = processed + count, expected + #entries
            warning = err
            scope:setPortionComplete((first-1)*#modes + i*#entries, #photos*#modes)
        end
    end
    local canceled = scope:isCanceled()
    scope:done()
    local title = canceled and 'Birdpipe canceled' or (processed == 0 and 'No images identified' or
        (warning and 'Birdpipe stopped' or 'Birdpipe finished'))
    Dialogs.message(title, processed .. ' of ' .. expected .. ' image inputs processed.\n' ..
        (p.placeWarning and p.placeWarning .. '\n' or '') ..
        (warning or 'See the run folder for reports and input errors.') .. '\n' .. run,
        (warning or p.placeWarning or processed == 0) and 'warning' or 'info')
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
    if not ok then Dialogs.message('Birdpipe', tostring(err), 'critical') end
    if run then
        local index = child(run, 'index.html')
        import 'LrShell'.revealInShell(Files.exists(index) and index or run)
    end
end)
