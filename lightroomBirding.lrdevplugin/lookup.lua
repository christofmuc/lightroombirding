-- http://www.johnrellis.com/lightroom/debugging-toolkit.htm
local Debug = require'Debug'.init()
require'strict'

--noinspection UnassignedVariableAccess
local LrApplication = import'LrApplication'
--noinspection UnassignedVariableAccess
local LrTasks = import'LrTasks'
--noinspection UnassignedVariableAccess
local LrDialogs = import'LrDialogs'

--noinspection UnassignedVariableAccess
local pluginPrefs = import'LrPrefs'.prefsForPlugin()

require'alpenglowUtil'

local function scientificNameFromSynonyms(synonyms)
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

function isInBirdNameHierarchy(keyword)
    if keyword:getName() == pluginPrefs.speciesParentKeyword then
        return true
    elseif not keyword:getParent() then
        return false
    else
        return isInBirdNameHierarchy(keyword:getParent())
    end
end

local doNotShowKey = "OverwriteCommonNameWarning"

local lookupSpeciesLibraryItem = {}
function lookupSpeciesLibraryItem.lookup()
    LrTasks.startAsyncTask(Debug.showErrors(function(context)
        local catalog = LrApplication.activeCatalog()
        local speciesFound = 0
        local writtenPhotos = 0
        local abort = false
        local selectedCount = 0
        local pendingUpdates = {}

        -- Reset prompt dialog, as this is not supposed to be a global selection
        LrDialogs.resetDoNotShowFlag(doNotShowKey)

        catalog:withReadAccessDo(function(context)
            local selected = catalog:getTargetPhotos()
            selectedCount = #selected
            for _, photo in ipairs(selected) do
                local keywords = photo:getRawMetadata('keywords')
                local metadata = photo:getRawMetadata('customMetadata')

                -- Find out if this photo has a keyword that is part of our species hierarchy
                local species = {}
                for _, word in pairs(keywords) do
                    if next(word:getChildren()) == nil then
                        -- have found leaf node keyword, is it a bird?
                        if isInBirdNameHierarchy(word) then
                            species[#species + 1] = word
                            speciesFound = speciesFound + 1
                        end
                    end
                end

                -- If it is, then find out the common and the scientific names of the birds
                local commonNames = {}
                local scientificNames = {}
                for _, s in ipairs(species) do
                    commonNames[#commonNames + 1] = s:getName()
                    scientificNames[#scientificNames + 1] = scientificNameFromSynonyms(s:getSynonyms())
                end
                local allCommonNames = util.concat(commonNames, ', ')
                local allScientificNames = util.concat(scientificNames, ', ')
                if not util.isempty(allCommonNames) then
                    pendingUpdates[#pendingUpdates + 1] = {
                        photo = photo,
                        newCommon = allCommonNames,
                        newScientific = allScientificNames,
                        previousCommon = util.findMeta(metadata, "commonName"),
                        previousScientific = util.findMeta(metadata, "scientificName") or '',
                        fileName = photo:getFormattedMetadata("fileName"),
                    }
                end
            end
        end)

        local updatesToApply = {}
        for _, update in ipairs(pendingUpdates) do
            if update.previousCommon ~= update.newCommon then
                local override = "ok"
                if not util.isempty(update.previousCommon) then
                    override = LrDialogs.promptForActionWithDoNotShow{
                        message = "Overwrite '" .. update.previousCommon .. "' with '" .. update.newCommon .. "'?",
                        info = "The common name metadata field of file " .. update.fileName .. " has already been assigned a value. Please choose whether you want " ..
                                " to overwrite the values",
                        actionPrefKey = doNotShowKey,
                        verbBtns = { { label = "Yes", verb = "ok" }, { label = "No", verb = "no" } }
                    }
                    if override == false then
                        abort = true
                        break
                    end
                end
                if override == "ok" then
                    updatesToApply[#updatesToApply + 1] = update
                end
            elseif update.previousScientific ~= update.newScientific then
                updatesToApply[#updatesToApply + 1] = update
            end
        end

        if abort then
            return
        end

        if #updatesToApply > 0 then
            catalog:withWriteAccessDo("LightroomBirding copying species information", Debug.showErrors(function(context)
                for _, update in ipairs(updatesToApply) do
                    update.photo:setPropertyForPlugin(_PLUGIN, "commonName", update.newCommon)
                    update.photo:setPropertyForPlugin(_PLUGIN, "scientificName", update.newScientific)
                    writtenPhotos = writtenPhotos + 1
                end
            end))
        end

        LrDialogs.message("Found " .. speciesFound .. " species in " .. selectedCount .. " photo(s), updated " .. writtenPhotos .. " photo(s)")
    end))
end

lookupSpeciesLibraryItem.lookup()
