lightroombirding
================

Lightroom Birding Plugin - including eBird export functionality

##Version History

###20140202

* Fixed name of `Svalbard` to be `Svalbard and Jan Mayen`, as it is returned by the Google Reverse Geocoding 
* Added option in eBird export to select whether the file name of the photo should go into the species' comment 
* Allowed one photo to contain more than one bird species by using comma separated lists 
* Much more robust UI (plus actual feedback) when searching the keywords for species names

###20140120

* Initial Release

## Installation

In Lightroom Classic, open File > Plug-in Manager, choose Add and select the
`lightroomBirding.lrdevplugin` directory. The source plugin requires no build.

## License

Original Lightroom Birding code is licensed under the [MIT License](LICENSE).
See [third-party notices](THIRD_PARTY_NOTICES.md) for bundled components and
outstanding provenance checks.

## eBird region codes

Before using eBird export, open the plug-in settings and click **Update from
eBird** to download and import the official region-code spreadsheet. The plug-in
stores the converted country and state/province codes locally for offline use.
You can also use **Browse** to import an XLSX downloaded from the [eBird import
help page](https://support.ebird.org/en/support/solutions/articles/48000907878)
or select an existing compatible CSV. The import uses the system `tar` utility
(available on current Windows and macOS versions). Excel is unnecessary.

## Tests

Run `lua tests/alpenglowUtil_test.lua` from the repository root for the utility
compatibility tests. For the region importer tests, install the development-only
Python package `lupa` (`python -m pip install lupa`) and run
`python -m unittest discover -s tests -p '*_test.py'`.
The importer tests use synthetic spreadsheet data and a mock of Lightroom's XML
interface. Set the environment variable `EBIRD_WORKBOOK` to the path of a locally
downloaded official XLSX to include the real-workbook test.

## Building a distribution

Run `python build.py` with Python 3.12 or newer. The script creates an installable
`dist/LightroomBirding-YYYYMMDD.lrplugin.zip` containing Lua source and license
notices. Use `--version 2026.1` to choose a version. Extract the archive and add
the enclosed `LightroomBirding.lrplugin` folder in Lightroom's Plug-in Manager.
The build uses only Python's standard library and leaves the source manifest
untouched. GitHub Actions runs the tests and uploads the ZIP as a workflow artifact.

## Publishing a release

Push a version tag beginning with `v`, for example:

```sh
git tag -a v1.0.0 -m "Lightroom Birding v1.0.0"
git push origin v1.0.0
```

GitHub Actions runs the tests, builds the tagged source with the tag as the
plugin version, and publishes a GitHub Release with generated notes and the
`LightroomBirding-v1.0.0.lrplugin.zip` asset. The release job runs only after a
successful test and build job. Ordinary branch builds continue to produce
workflow artifacts.
