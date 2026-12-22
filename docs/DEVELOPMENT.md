# Development and release

## Run from source

Open Lightroom Classic's Plug-in Manager, choose Add and select the `lightroomBirding.lrdevplugin` directory. The source plugin requires no build.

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
