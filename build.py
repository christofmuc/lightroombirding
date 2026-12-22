"""Package Lightroom Birding as a source plugin using only Python's standard library."""
import argparse
from datetime import date
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / 'lightroomBirding.lrdevplugin'
PLUGIN_NAME = 'LightroomBirding.lrplugin'

# Runtime modules and required attribution. Development tools, logs and local
# region mappings are intentionally excluded from the release package.
RUNTIME_FILES = (
    'Info.lua', 'PluginInit.lua', 'PluginInfoProvider.lua', 'PluginManager.lua',
    'KeywordSelectionDialog.lua', 'MetadataDefinitionFile.lua', 'MetadataTagset.lua',
    'lookup.lua', 'export.lua', 'RegionCodes.lua', 'alpenglowUtil.lua',
    'Debug.lua', 'Require.lua', 'Util.lua', 'strict.lua', 'Debugging Toolkit.html',
)


def build(version):
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9._-]*', version):
        raise ValueError('Version must contain only letters, digits, dots, underscores or hyphens')
    files = {name: (SOURCE / name).read_bytes() for name in RUNTIME_FILES}
    manifest = files['Info.lua'].decode('utf-8')
    manifest, replacements = re.subn(r'(?m)(VERSION\s*=\s*\{\s*display\s*=\s*)"[^"]*"',
                                      lambda match: match.group(1) + '"' + version + '"', manifest)
    if replacements != 1:
        raise ValueError('Expected exactly one version declaration in Info.lua')
    files['Info.lua'] = manifest.encode('utf-8')
    for name in ('LICENSE', 'THIRD_PARTY_NOTICES.md'):
        files[name] = (ROOT / name).read_bytes()
    for resource in sorted((ROOT / 'resources').glob('TranslatedStrings_*.txt')):
        if resource.stat().st_size:
            files[resource.name] = resource.read_bytes()

    output = ROOT / 'dist' / f'LightroomBirding-{version}.lrplugin.zip'
    output.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(output, 'w', compression=zipfile.ZIP_DEFLATED) as archive:
        for name, contents in sorted(files.items()):
            info = zipfile.ZipInfo(f'{PLUGIN_NAME}/{name}')
            archive.writestr(info, contents, compress_type=zipfile.ZIP_DEFLATED)
    return output


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--version', default=date.today().strftime('%Y%m%d'))
    args = parser.parse_args()
    print(build(args.version))
