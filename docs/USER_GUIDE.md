# Lightroom Birding user guide

Lightroom Birding is a plug-in for Adobe Lightroom Classic that helps you turn identified bird photographs into a searchable record of sightings. You can also prepare an eBird spreadsheet from selected photographs.

## What the plug-in does

- Adds bird names, counts, comments and observation details to the Library metadata panel.
- Copies common and scientific names from a bird keyword hierarchy that you maintain in your Lightroom catalog.
- Exports selected photographs' observation details as an eBird Record Format CSV for review and upload.

You identify the birds yourself and supply the keywords or species names. Lightroom stores the plug-in-specific fields in its catalog, so keep your catalog backups. The region-code download is a geographic lookup table for eBird export.

## 1. Install the plug-in

1. Download the plugin ZIP from the project's [GitHub Releases](https://github.com/christofmuc/lightroombirding/releases).
2. Extract it to a permanent folder on your computer. Keep the entire `LightroomBirding.lrplugin` folder together.
3. Open Lightroom **Classic** and choose **File > Plug-in Manager**.
4. Click **Add**, select the extracted `LightroomBirding.lrplugin` folder and confirm. Check that Lightroom Birding is enabled.
5. Click **Done** to return to the Library.

If you are working from a source checkout, select the `lightroomBirding.lrdevplugin` folder instead. When upgrading, keep the same plug-in identifier and use the existing catalog so the metadata remains associated with the plug-in.

## 2. Try it with one photograph

1. Open the **Library** module and select one identified bird photograph.
2. Expand the **Metadata** panel on the right. From its metadata-view menu, select **Birding and eBird**.
3. Type the bird's common name and scientific name in the corresponding fields, for example `Reddish Egret` and `Egretta rufescens`.
4. Enter the number of birds observed in **Species Count**, if known, and any useful **Species Comments**.
5. Select another photograph and then return to the first one to see the saved values.

![A selected bird photograph beside the Birding and eBird metadata panel](images/bird-and-metadata.png)

![The Birding and eBird metadata fields](images/metadata-panel.png)

You can use the custom fields with manually entered names. The keyword workflow in the next section saves repeated typing when you already organize photographs by species.

## 3. Set up automatic species-name filling

### Create or reuse a bird keyword hierarchy

In the Library module, open the **Keyword List** panel. Create a top-level keyword called `Birds`, then create a child keyword for each species. You may include intermediate groups such as families. Each species should be a leaf keyword (a keyword with no children).

For example:

```text
Birds
├── European Robin
│   synonym: Erithacus rubecula
└── Tits
    └── Great Tit
        synonym: Parus major
```

To enter a scientific name, right-click the species keyword, choose **Edit Keyword** or **Edit Keyword Tag** (depending on your Lightroom version), and enter the scientific name in **Synonyms**. The plug-in uses the keyword's own name as the common name and selects the first synonym matching a scientific binomial or trinomial (capitalized genus, lowercase species and optional subspecies). Keep a single scientific name per keyword to avoid ambiguity.

If you already maintain a bird keyword list, reuse it. Lightroom supports importing keyword lists from text files via **Metadata > Import Keywords**. See Adobe's [keyword documentation](https://helpx.adobe.com/lightroom-classic/desktop/organize-photos-in-lightroom-classic/keywords.html) for creating, nesting and importing keywords.

### Tell Lightroom Birding where to look

1. Open **File > Plug-in Manager** and select **Lightroom Birding**.
2. Under **Plugin Settings**, find the top-level bird species setting.
3. Type your parent keyword's exact name (the default is `Birds`) or use **Select** to choose a top-level keyword.
4. Close the Plug-in Manager.

![Lightroom Birding settings with the parent keyword and region-code controls](images/plugin-settings.png)

The screenshot uses an existing hierarchy named **North American Birds by family**. Choose a distinctive parent keyword name so the plug-in can recognize your bird hierarchy reliably.

### Copy the species names into photo metadata

1. In Library Grid view, select your bird photograph or a group of photographs.
2. Apply the relevant species keyword to each photo using Lightroom's **Keywording** or **Keyword List** panel. Lightroom can autocomplete existing keywords as you type.
3. Choose **File > Plug-in Extras > Determine Species from Keywords**. This command is registered in the File menu by the plug-in.
4. If a photograph already has a different common name, Lightroom Birding asks whether to overwrite it. Review the proposed changes.
5. Open **Birding and eBird** in the Metadata panel to inspect the result.

![The Lightroom Birding commands in File, Plug-in Extras](images/plugin-commands.png)

The command processes the selected photos and reports how many species entries it found and how many photos it updated. In this example, applying the Reddish Egret keyword to one Florida photograph fills both names automatically.

![Successful lookup of one species in one photograph](images/lookup-result.jpg)
Run it again after changing the assigned species keywords or their scientific synonyms. Both metadata fields are refreshed when their derived values change.

For photos containing multiple species, the plug-in stores comma-separated names. Supply a scientific synonym for every species and keep the order of the common and scientific lists aligned. The export currently applies the same count and comments to each species in a multi-species photo.

## 4. Record observation details

The **Birding and eBird** metadata view contains the following fields. You can use them independently of eBird.

| Field | What to enter |
| --- | --- |
| Common Name | The common name of the species, or comma-separated names. |
| Scientific Name | The binomial scientific name, in the same order as the common names. |
| Species Comments | Notes about the identified birds, such as plumage or behavior. |
| Species Count | Number of individuals observed. A missing count exports as `X` (present, count unknown). |
| Start time | Start of the observation or checklist, such as `07:30`. |
| Protocol | Observation method. Review the older protocol labels against the current eBird choices before uploading. |
| All observations reported? | Yes only when you are reporting all species you detected and identified during the observation. |
| Number of observers | Number of people contributing to the observation. |
| Duration | Observation duration in minutes. |
| Distance covered | Distance in miles, for a traveling observation. |
| Area covered | Area in acres, where applicable. |
| Checklist comments | Notes about the entire observation or checklist. |
| Already on eBird | A local flag for tracking which photos you have exported or reported. |

The exporter also uses ordinary photo metadata, including the capture/date-time metadata, GPS coordinates, location, city, state/province, country and ISO country code. Check these values and correct them as needed in Lightroom's standard metadata panels.

## 5. Prepare an eBird export

### Download the region codes once

1. Open **File > Plug-in Manager** and select Lightroom Birding.
2. Click **Update from eBird** under the state and country code settings.
3. Wait for the confirmation and the path to the imported mapping to appear. The mapping is stored locally for future offline exports.

Alternatively, download the official XLSX from the [eBird spreadsheet upload help page](https://support.ebird.org/en/support/solutions/articles/48000907878) and choose it with **Browse**. The importer also accepts an existing compatible region-code CSV. Current Windows and macOS releases include the system archive utility used for XLSX import.

### Export selected observations

1. In Library Grid view, select photographs that represent the observations you want to report. Use a single representative photograph per observation to avoid counting the same individuals repeatedly.
2. Make sure the species names and observation details are populated. For batch reporting, review the dates and locations of all selected photos.
3. Choose **File > Plug-in Extras > Export birding info to eBird**.
4. Use **Browse** to choose the destination CSV filename. Choose a new filename if you want to preserve a previous export.
5. Review the export options.

![Export birding info to eBird dialog, with the local filename obscured](images/export-dialog.png)

| Export option | Effect |
| --- | --- |
| Anyway export items marked as already being on eBird | Includes photos whose local Already on eBird flag is Yes. Leave unchecked to skip them. |
| Mark items exported as being on eBird in the catalog | Sets the local flag after writing the CSV. Uncheck this during a trial export or if you prefer to mark the photos yourself after a successful upload. |
| Write filename into species' comment | Adds the original photo filename to the exported species comments. |

6. Click **Export** and note the reported observation count.
7. Open the CSV in a spreadsheet application and review its contents before uploading.

The generated CSV is in the eBird Record Format, with one row per photo/species combination and no header row. The plug-in saves a local file. You perform the upload and checklist review on eBird yourself.

### Upload to eBird

Follow the current [eBird spreadsheet upload instructions](https://support.ebird.org/en/support/solutions/articles/48000907878). Select **Record Format** in the import tool, upload the reviewed CSV, resolve species or location issues, and confirm the resulting checklists.

This exporter was originally developed for an older version of the eBird format. In particular, check the following before submitting:

- Ensure the observation date, start time, location and protocol describe the actual birding event. eBird groups records based on shared checklist attributes.
- Use the current accepted eBird protocol (for example Incidental for an appropriate incidental observation). The plugin's default `Casual` label is historical.
- Review count totals and any repeated observations arising from multiple photographs. A photo selection is not inherently a complete checklist.
- The exporter quotes fields as needed so commas, quotation marks and line breaks stay in their cells for review. Before uploading, remove quotation marks and line breaks from cell values as required by eBird.
- If a localized name has failed to match an eBird region, supply the correct code in the spreadsheet or update the mapping.

The Already on eBird flag records a local export choice. Check your actual eBird checklists to confirm that the upload succeeded.

## 6. Troubleshooting

| Problem | What to check |
| --- | --- |
| No Birding and eBird metadata view | Confirm the plug-in is enabled in Plug-in Manager, then return to Library and open the Metadata panel's view menu. |
| No names filled by Determine Species from Keywords | Check the selected photos have assigned leaf species keywords under the configured parent keyword. |
| Scientific name is blank | Check that the species keyword has a synonym in scientific-name format. |
| Scientific synonym changed but the field stays the same | Run Determine Species from Keywords again. |
| Region-code update fails | Check connectivity and retry. Download the workbook manually and select it with Browse if necessary. |
| Export contains no rows | Check species names, photo selection and the Already on eBird flag. |
| eBird rejects the file | Review the current Record Format requirements, especially protocol, dates, locations and CSV columns. |

For additional help with the Lightroom interface, see Adobe's [metadata panel guide](https://helpx.adobe.com/lightroom-classic/desktop/organize-photos-in-lightroom-classic/metadata-basics-actions.html).
