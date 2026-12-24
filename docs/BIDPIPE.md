# Trying BIDPIPE in Lightroom Classic on Windows

This branch adds a read-only command. The existing keyword lookup and eBird export commands remain separate. Identification never writes species, keywords, counts or flags. No image upload or external service is involved.

## Set up

1. Build the Rust BIDPIPE release and set up its local model bundle, mask detector and ONNX Runtime. Verify that your PowerShell launcher can run a photo with the selected backend. The plugin package excludes these large dependencies.
2. In Lightroom Classic, use File > Plug-in Manager. Remove the standard copy from the manager before adding the preview. Keep its files and catalog metadata. Both builds use the same toolkit ID so they can read the same Birding fields. Reverse this switch to return to the standard build.
3. Add the extracted LightroomBirding.lrplugin folder or the source lightroomBirding.lrdevplugin folder. The command appears under File > Plug-in Extras > Identify selected birds with BIDPIPE.
4. Start with about ten labeled photos. Choose your trusted local .ps1 launcher, a private output directory on a drive with free space, and the backend. A local launcher.txt alongside Info.lua can supply the initial launcher path as one UTF-8 line without a BOM. Later runs use the last launcher, directory, backend and batch size. Development trial must be checked each time.
5. Check **Development trial** to compare predictions with existing scientific labels. After finishing, Explorer selects index.html. Open it for totals and batch reports. The index updates after each completed batch. Each link opens BIDPIPE's interactive region and burst review.

The adapter uses Windows PowerShell with a process-local RemoteSigned policy. It passes the selected launcher's arguments as individual strings. A minimal launcher for a CPU installation looks like this, with paths adapted to your system.

~~~powershell
$env:ORT_DYLIB_PATH = 'D:\bird\runtime\onnxruntime.dll'
& 'D:\bird\bidpipe.exe' --models 'D:\bird\models' --bundle 'D:\bird\birds' --detector-dir 'D:\bird\assets' @args
exit $LASTEXITCODE
~~~

For CUDA, also put the required DLL directories on the launcher's PATH. A launcher may supply --occurrences with a local cache for seasonal weighting. The plugin itself makes no occurrence queries. Avoid percent signs and exclamation marks in the plugin and run directory paths.

## What to keep

Every run writes full-size sRGB JPEGs of the current Lightroom edits at quality 94. Keep each run folder together. It may contain sensitive EXIF, precise GPS, camera serials, catalog identifiers, file paths and species information. Use local storage outside any synced folders. Delete unwanted runs when finished.

- Each numbered directory starts at a selection position. job.json records the request, UUIDs (catalog-local IDs as fallback), staging paths and render errors. Development trials also include file and virtual copy names, Birding names and count, and leaf keywords under the configured bird hierarchy with their scientific synonyms.
- Only rendered inputs, IDs, camera streams and GPS overrides go into the inference manifest. BIDPIPE reads camera times and subseconds from JPEG EXIF. The separate catalog references never enter the ranking calculation.
- report/results.json retains per-region alternatives, evidence, timings and revisions. report/photos contains the rendered images. After success manifest.json points to those copies. Replay with the same launcher and a new report directory, for example below. Preserve job.json for matching references by ID. The original staging paths in job.json and results.json may no longer exist.
- Development trials write evaluation.csv with one row per selected photo, plus batches.csv with render, engine and startup measurements and model identifiers. Engine wall time includes startup. The root index summarizes completed batches.
- On failure look at runner.log and engine.log in the affected batch. Canceled or failed batches may keep partial exports in renders. Cancel during inference takes effect after the current engine call. Earlier reports remain available. A batch with no renders has no model report.

~~~powershell
.\run-local.ps1 --backend cuda16 --detector mask --recovery-threshold 0.15 --manifest .\000001\manifest.json --report .\replay
~~~

## Reading the evaluation

The suggested species and whole-image top five are scored separately. A hit means any exact scientific name matches, ignoring case and trimming spaces. Comma-separated Birding scientific names take priority. When absent, the plugin uses scientific-looking synonyms from the configured species keyword hierarchy, following the existing lookup rules. Common names alone are retained for review. Unlabeled photos and render errors are excluded from both denominators. A region hit means at least one region's suggestion matched a label.

Inspect mismatches for outdated taxonomy, incomplete labels, incorrect keyword synonyms and multi-species frames before treating them as model errors. A match does not establish that all birds were detected. Scores are ranking evidence. Adjacent frames are correlated and burst comparisons stay within a batch. Keep bursts together and compare model versions on the same saved renders. Larger batches reduce repeated startup time and increase the wait when canceling.
