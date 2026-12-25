# Trying Birdpipe in Lightroom Classic on Windows and macOS

This branch adds a read-only command. The existing keyword lookup and eBird export commands remain separate. Identification never writes species, keywords, counts or flags. Images stay local. Only the optional place lookup uses external services.

## Set up

1. Install the native Birdpipe executable for your platform with matching ONNX Runtime, model bundle and mask detector. The plugin archive excludes these large files. The engine must support --batch. On macOS select the CPU build. Windows also supports CUDA.
2. In Lightroom Classic, use File > Plug-in Manager. Remove the standard copy from the manager before adding the preview. Keep its files and catalog metadata. Both builds use the same toolkit ID so they can read the same Birding fields. Reverse this switch to return to the standard build.
3. Add the extracted LightroomBirding.lrplugin folder or the source lightroomBirding.lrdevplugin folder. The command appears under File > Plug-in Extras > Identify selected birds with Birdpipe.
4. Start with a few labeled NEFs. Choose your trusted local birdpipe.exe (Windows) or birdpipe (macOS), a private output directory on a drive with free space, and the backend. A local engine.txt alongside Info.lua can supply the initial executable path as one UTF-8 line without a BOM. Later runs use the last executable, directory, backend and batch size. Each dialog starts in NEF mode. Comparison always enables development data capture. In either single mode, choose Development trial to opt in.
5. Check **Development trial** to compare predictions with existing scientific labels. After finishing, Explorer or Finder reveals index.html. Open it for totals and batch reports. The index updates after each completed batch. Each link opens Birdpipe's interactive region and burst review.

The same Lua plugin starts the local executable on both platforms. No Java, Python or PowerShell installation is required. Lightroom handles selection and developed JPEG export. Birdpipe reads job.json, runs identification, evaluates earlier labels and writes the reports. Old PowerShell launcher preferences are ignored. Reload the plugin in Plug-in Manager after upgrading.

By default place the runtime library next to Birdpipe (onnxruntime.dll or libonnxruntime.dylib). The assets folder beside it contains models, birds and the detector graphs. For a custom layout, put birdpipe.json beside the executable. Paths resolve from that directory. This example uses a separate model folder and a Windows CUDA directory.

~~~json
{
  "models": "assets/models",
  "bundle": "assets/birds",
  "detector_dir": "assets",
  "runtime": "lib/onnxruntime.dll",
  "library_dirs": ["lib/cuda"]
}
~~~

On macOS use the matching native dylib for runtime and omit the CUDA directories. The Windows preview has been exercised with real photos. macOS still needs a live Lightroom and model test.

## Place hint

Enter one place for the whole selection, even if the photos have no GPS. This is a ranking hint and leaves GPS and the catalog untouched. It applies even to photos with coordinates. Leave the field blank for the original behavior. The field and online consent reset with each dialog.

- Birdpipe resolves ISO country codes and names, then first-level regions using the global GBIF GADM index. Use a country suffix for an ambiguous region. Short ISO codes refer to countries. Enter the full region name if a code collides.
- Other names go to [Photon](https://github.com/komoot/photon) when online lookup is enabled. This uses [OpenStreetMap contributors](https://www.openstreetmap.org/copyright) data. A local match uses a bounding box at least roughly 50 km wide. Verify the resolved area in the report. An ambiguous query can leave the run visual only.
- Rust caches monthly [GBIF observation counts](https://techdocs.gbif.org/en/openapi/v1/occurrence) for the area across all years. The resolver receives only the name and cache settings. Photos, capture dates, photo GPS and catalog IDs stay local. The Places folder is under %LOCALAPPDATA%/Birdpipe on Windows or ~/Library/Caches/Birdpipe on macOS. The report retains place-source.txt and place.json. Old country and GADM counts can be reused. Previously hardcoded rectangles and point caches require a new online lookup.
- Each photo uses its capture month. Missing month, ambiguous name, unavailable network or cache miss leaves the visual ranking available. Development CSV fields include place, location_status, visual_leader and changed_by_place. The interactive report keeps visual and weighted alternatives for each crop.
- Observation counts reflect observer effort and coverage. They provide a bounded ranking adjustment and cannot establish sighting probability or exclude nonbirds. The optional non-bird check uses visual evidence independently of the place hint.

To replay the same weighting, add --occurrences .\000001\place.json to the replay command below if that file exists.

## Image source

- **NEF embedded JPEG** is the default. Birdpipe opens each original read-only, chooses the largest supported camera JPEG and skips Lightroom export. Lightroom crops, masks and development settings have no effect. Virtual copies of a NEF share its camera image. Offline originals, other formats and unsupported previews produce per-photo errors. No automatic fallback starts a Lightroom export.
- **Lightroom developed JPEG** uses Lightroom's full-size sRGB JPEG export at quality 94 and includes current edits. This is also the mode to use for other image formats.
- **Compare both** saves labels and analyzes each batch twice, camera images first. Open the root index for links to both sets of reports. The root comparison.csv joins the two sides by Lightroom ID and records predictions, scores, whole-frame ranks, region counts and errors. Only complete pairs with scientific references contribute to the four match totals. Unlabeled and incomplete pairs are tracked separately. Each branch has its own inference run, timings and burst groups.

Cancel takes effect between engine calls. If Lightroom produces no new exports for two minutes, the plugin stops waiting and saves a warning. A Lightroom export already in progress may continue in its own task. Check Lightroom for open dialogs and offline originals before retrying. In Compare mode the embedded report remains available.

## What to keep

Every successful input leaves a JPEG copy in the report. Keep each run folder together. It may contain sensitive EXIF, precise GPS, camera serials, catalog identifiers, file paths and species information. Use local storage outside any synced folders. Delete unwanted runs when finished.

- Each numbered directory starts at a selection position. job.json records the request, UUIDs (catalog-local IDs as fallback), original or staging paths and render errors. For NEF batches see previews/extraction.json for dimensions, errors, orientation and extraction times in milliseconds. Development trials also include file and virtual copy names, Birding names and count, and leaf keywords under the configured bird hierarchy with their scientific synonyms.
- In development trials the review shows earlier labels as unverified. It uses Birding fields and species keywords first. If both are empty, Birdpipe looks beside the original for an XMP sidecar, skipping named copies. In flat XMP keywords it looks for Birds or the configured keyword root and scientific names with two or three parts. This is a naming heuristic. Check historical names, ambiguous keywords and changes in taxonomy manually. Sidecars can be older than the catalog. A common name alone is displayed without automatic species comparison.
- Use the Label differences filter to review initial frame disagreements and unresolved species. The panel separately reports whether any region suggestion agreed with a historical species. A matching species can still refer to a different bird in the same frame. The adapter writes these labels to references.json in each labeled batch and embeds them in the review page. Treat both files as private. Raw results.json remains independent of the labels.
- Only rendered inputs, IDs, camera streams and GPS overrides go into the inference manifest. Birdpipe reads camera times and subseconds from the NEF header or Lightroom JPEG EXIF. Catalog GPS overrides embedded GPS. The separate species references never enter the ranking calculation.
- report/results.json retains per-region alternatives, evidence, timings and revisions. report/photos contains the rendered images. After success manifest.json points to those copies. Replay with the original model and runtime options plus the arguments below. Preserve job.json for matching references by ID. The original staging paths in job.json and results.json may no longer exist.
- Development trials write evaluation.csv with one row per selected photo, plus batches.csv with render, engine and startup measurements and model identifiers. Engine wall time includes startup. The root index summarizes completed batches.
- On failure look at runner.log and engine.log in the affected batch. Canceled or failed batches may keep partial exports in renders. Cancel during inference takes effect after the current engine call. Earlier reports remain available. A batch with no renders has no model report.

~~~text
--detector mask --recovery-threshold 0.15 --manifest 000001/manifest.json --report replay
~~~

## Reviewing uncertain identifications

Choose a numbered region to see the model inputs. Select **Padded crop** or **Soft mask** to compare their rankings. Open PNG shows the selected 224 by 224 input at its original resolution. The views folder is part of the report.

If the crop and mask disagree on species but strongly support the same genus, the report can show a broader identification such as Gull (*Larus* sp.). The species remain alternatives. Development CSV rows with status species-unresolved are counted separately from species matches and misses. Such rows have no species score. The comparison excludes unresolved pairs from species accuracy totals.

## Non-bird review

When the local engine has a nonbirds bundle, it checks the frame and each padded crop separately. A likely non-bird has an empty bird suggestion, plus a review flag and a candidate from the broader taxonomy. Check the image manually. A non-bird in one crop does not veto other crops. Rejected frames cannot supply burst votes. Reports keep the underlying bird rankings in results.json for debugging.

The development CSV records rejected, non_bird_candidate and non_bird_margin. A candidate is the closest alternative even on a bird image. Only a true rejected flag withholds a suggestion. Positive bird references that get rejected count as misses. Unlabeled non-birds stay outside the accuracy denominator. A blank non_bird_vectors value in batches.csv means the extra bundle was unavailable.

## Reading the evaluation

The suggested species and whole-image top five are scored separately. A hit means any exact scientific name matches, ignoring case and trimming spaces. Comma-separated Birding scientific names take priority. When absent, the plugin uses scientific-looking synonyms from the configured species keyword hierarchy, following the existing lookup rules. Common names alone are retained for review. Unlabeled photos and render errors are excluded from both denominators. A region hit means at least one region's suggestion matched a label.

Inspect mismatches for outdated taxonomy, incomplete labels, incorrect keyword synonyms and multi-species frames before treating them as model errors. A match does not establish that all birds were detected. Scores are ranking evidence. Adjacent frames are correlated and burst comparisons stay within a batch. Keep bursts together and compare model versions on the same saved renders. For hundreds of photos, start with 50 per batch and adjust to keep bursts together. Larger batches increase the wait when canceling.

Use a Birdpipe build with `--worker-dir` support. The runner automatically reuses the loaded models across batches and runs with matching settings. The local worker uses the Workers directory alongside Places for coordination. It exits after five minutes without a request, measured from completion. This releases GPU memory even if Lightroom stays open. Changing backends or model files starts a separate worker. Allow idle workers to exit before replacing the engine executable.

Check worker_pid and worker_reused in batches.csv for warm runs. Each request reloads place data and photo metadata. Detection can overlap the previous photo's classification and rendering, so use engine_seconds for throughput. Adding individual stage timings double-counts concurrent work.

## Comparing photo verdicts

The photo verdict appears above the independent whole-frame and region evidence. Select any identified subject to inspect its crop. The photo list shows species alongside warnings, including unresolved additional regions. The Multiple species filter finds distinct species in one photo. Recovered center candidates retain their weak detection warning. Earlier labels are used only for evaluation. In evaluation.csv compare verdict_agrees with the original frame status. verdict_taxa includes additional suggestions for mixed scenes. verdict_species_count counts distinct species. verdict_any_agrees checks whether any identified species matches an earlier label, while verdict_agrees compares only the primary. Earlier labels can be incomplete. The paired CSV keeps separate verdicts for the embedded and developed inputs.


## Reviewing unusual suggestions

Unusual suggestions require at least one record across all months, a visual leader scoring at least 0.80 and the same species after local weighting and review. Whole-frame alerts apply only when no region supplies the verdict. Region alerts additionally require a detection score of at least 0.80 and exclude tentative detections, fragments and uncorroborated possible splits. Use All surprises, Strong crop surprises, Geographic or Seasonal in the photo filter. Select an alert to see its frame or region and the corresponding visual or weighted ranking. A strong crop means the crop and mask agree with strong detector and visual scores. Both views come from one image. They can share an error.

A sufficiently sampled named area uses all 12 months. A geographic alert means the name occurs at most twice per million local records across the year. A seasonal alert means its reporting share in the capture month is at most one tenth of its share during other months, with at least 20 records in those months. Missing names stay eligible. Check the original photograph, taxonomy, place and date. Raw GBIF counts reflect uneven reporting effort.

Development runs with alerts write surprises.csv beside evaluation.csv. Rows distinguish frame and region suggestions and show whether the candidate led visually, after weighting or both. The files and reports remain local and may contain private metadata.

Use Species unresolved to review photos where the engine withheld a species or stopped at genus. These are separate from Label differences. In evaluation.csv, verdict_unresolved is true and verdict_agrees is blank for these photos. Verdict agreement uses only comparable species decisions. Check the unresolved count alongside agreement when comparing runs.

The review opens on the primary region when available. Choose Whole frame to see the separate scene prediction. In evaluation.csv, rejected and review follow the photo verdict. frame_rejected and frame_review retain the original scene diagnostics. The frame status and top-five rank remain available for comparison.

Use **Needs review** for manual triage. One accepted species with a crop score of at least 0.90 after any weighting and a matching visual leader of at least 0.50 clears the photo. The evaluation CSV records needs_review and clear_region. The diagnostics column, earlier label comparisons, surprises and extra regions remain available independently. Clearing a photo never writes an identification to the catalog.
