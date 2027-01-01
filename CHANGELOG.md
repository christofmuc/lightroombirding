# Version history

## v1.0.2

- Quote CSV fields containing commas, quotes or line breaks, including checklist comments.
- Skip missing and blank common names during eBird export. Only mark a photo as exported if it contributed a row.
- Keep scientific names aligned when a multi-species photo has gaps in the common names.

## v1.0.1

- Point the plugin links to the restored Alpenglow site on GitHub Pages.

## v1.0

### Modernization

- Updated the Lightroom debugging toolkit to version 1.8 and revised asynchronous catalog access for keyword lookup and export.
- Reimplemented the original utility functions and added Lua compatibility tests.
- Added direct import of the current eBird country and state/province XLSX workbook, including download from Plug-in Manager and local offline caching.
- Added importer tests covering workbook conversion, region codes, malformed data and legacy CSV mappings.
- Updated geographic-code lookup for eBird export and corrected filename concatenation in species comments.
- Verified species-name lookup with a real Reddish Egret photograph in Lightroom Classic.
- Fixed scientific-name lookup when keywords contain conservation-status synonyms, refreshed changed scientific names on repeat lookup, and preserved species alignment when a scientific name is missing.

### Documentation and distribution

- Added an illustrated user guide, a user-focused README and separate development instructions.
- Adopted the MIT license for the original plugin code and documented third-party licenses and attribution.
- Removed IDE settings, the historical eBird CSV and JavaPC binary from tracking, and retired the Ant build.
- Added a Python source-packaging script and GitHub Actions for tests, build artifacts and tag-triggered releases.

## 20140202

* Fixed name of `Svalbard` to be `Svalbard and Jan Mayen`, as it is returned by the Google Reverse Geocoding
* Added option in eBird export to select whether the file name of the photo should go into the species' comment
* Allowed one photo to contain more than one bird species by using comma separated lists
* Much more robust UI (plus actual feedback) when searching the keywords for species names

## 20140120

* Initial Release
