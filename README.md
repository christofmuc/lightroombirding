# Lightroom Birding

> **Windows identification preview** · [Run Birdpipe on selected photos and evaluate catalog trials](docs/Birdpipe.md). The release download below contains the standard plugin.

Keep a record of the birds you photograph, directly in Adobe Lightroom Classic. Lightroom Birding adds species names, observation counts and birding notes to your photo catalog, and helps you prepare sightings for eBird.

![A Reddish Egret photographed in Florida, with Lightroom Birding showing its common name, scientific name and count](docs/images/bird-and-metadata.png)

*Reddish Egret (Egretta rufescens) in Florida. The plug-in filled both species names from the photograph's Lightroom keyword.*

**[Download the plug-in](https://github.com/christofmuc/lightroombirding/releases)** · **[Read the illustrated user guide](docs/USER_GUIDE.md)**

## What can I do with it?

- Record common and scientific bird names, counts and comments alongside your photographs.
- Automatically fill species names from your existing Lightroom bird keywords.
- Search and browse the bird metadata in your catalog.
- Prepare a CSV of selected sightings for review and import into eBird.

Lightroom Birding works with the species you identify and the keyword hierarchy you maintain in your Lightroom Classic catalog. You can also enter species names directly.

## Install Lightroom Birding

1. Download the ZIP from [GitHub Releases](https://github.com/christofmuc/lightroombirding/releases).
2. Extract the `LightroomBirding.lrplugin` folder to a permanent location.
3. In Lightroom Classic, choose **File > Plug-in Manager**, click **Add** and select that folder.
4. Check that the plug-in is enabled and click **Done**.

## Start with one bird photograph

Select a photograph in the Library module. Open the **Metadata** panel and choose **Birding and eBird** from the metadata view menu. Enter the bird's common name, scientific name, count and any useful comments.

![The Lightroom Birding metadata display with Reddish Egret and Egretta rufescens filled in](docs/images/metadata-panel.png)

### Fill names automatically from keywords

Already organizing your photos with bird keywords? Set up a parent keyword containing your species keywords. The keyword name is the common name, and a synonym in scientific-name format supplies the scientific name.

For example, a small keyword hierarchy could look like this:

```text
Birds
└── Herons and egrets
    └── Reddish Egret
        synonym: Egretta rufescens
```

Configure the parent keyword in **File > Plug-in Manager > Lightroom Birding**. Apply the species keyword to photos, select them, then choose **File > Plug-in Extras > Determine Species from Keywords**.

![Lightroom Birding commands in the Plug-in Extras menu](docs/images/plugin-commands.png)

The plug-in fills the common and scientific name fields for the selected photos. It reports how many photos were updated.

## Export observations to eBird

In the plug-in settings, click **Update from eBird** to download the geographic code table. Select your observations, then choose **File > Plug-in Extras > Export birding info to eBird**. Choose a CSV filename and review the export options.

![Lightroom Birding eBird export options](docs/images/export-dialog.png)

Review your exported records before uploading them to eBird using its spreadsheet import tool. The [illustrated user guide](docs/USER_GUIDE.md#5-prepare-an-ebird-export) explains observation details, export options and the compatibility checks required by the current eBird format.

## Documentation

- [Illustrated user guide](docs/USER_GUIDE.md) — installation, keyword setup, metadata reference, eBird export and troubleshooting.
- [Development and release](docs/DEVELOPMENT.md) — building, testing and publishing the plug-in.
- [Version history](CHANGELOG.md)

## License

Lightroom Birding is open source under the [MIT License](LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) for bundled components and attribution.
