local LrPathUtils = import 'LrPathUtils'

local properties = import 'LrPrefs'.prefsForPlugin()

function initIfEmpty(propName, default)
    if properties[propName] == nil then
        properties[propName] = default
    end
end

initIfEmpty("exportFileName", "new_ebird_sightings.csv")
initIfEmpty("exportAlreadyExported", "No")
initIfEmpty("markAsExported", "Yes")
initIfEmpty("stateAndCountryCodeTable", "")
initIfEmpty("lastDirectory", _PLUGIN.path)
initIfEmpty("speciesParentKeyword", "Birds")
