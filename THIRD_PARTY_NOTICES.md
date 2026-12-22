# Third-party notices

The root MIT license applies to original Lightroom Birding code by Christof Ruch. The following materials have their own terms or require provenance confirmation.

## Lightroom Debugging Toolkit

Source: https://johnrellis.com/lightroom/debugging-toolkit.htm (version 1.8).

The bundled `Debug.lua`, `DebugScript.lua`, `Require.lua` and `Debugging Toolkit.html` carry permissive notices from John R. Ellis. The module layout is retained for Lightroom's loader.

Copyright 2010-2025, John R. Ellis. You may use this toolkit for any purpose, as long as you include this notice in any versions derived in whole or part from these files.

The additional `Util.lua`, `InitPlugin.lua` and `eval.lua` were introduced in the toolkit update commit 2158ef9. Confirm that these files are covered by the toolkit notice, as they do not contain individual license grants.

## Lua strict.lua

Derived from the Lua distribution, with modifications by John R. Ellis. Lua 5.1 is licensed under MIT. See https://www.lua.org/extras/ and https://www.lua.org/license.html.

Copyright (c) 1994-2012 Lua.org, PUC-Rio.

The MIT permission and warranty terms in LICENSE apply to the original Lua code with the above copyright notice. Preserve the toolkit notice for Ellis's modifications.

## LuaUnit 1.3

The development dependency in `third_party/luaunit` retains its X11 license in `third_party/luaunit/LICENSE.txt` and attribution to Ryu, Gwang and Philippe Fremy in its source headers.

## Historical JavaPC dependency

The legacy JavaPC JAR has been removed from tracking. The current Python build requires no JavaPC, Ant or Lua compiler.

## Geographic lookup table

`StateCountryCodes.csv` derives from the historical eBird file `State_Country_Codes_10_Nov_2011.csv`, introduced in commit 85922bd on 18 January 2014. Commit ef9c5ff added US and Canadian entries and renamed the file. Commit d945216 adjusted the Svalbard name. The historical file's redistribution terms have not been verified. The current [eBird spreadsheet import documentation](https://support.ebird.org/en/support/solutions/articles/48000907878) links to an updated region-code table. The historical compilation has been removed from tracking. The plugin downloads the official XLSX from eBird or imports a user-selected copy and stores a derived CSV in the user's application-data directory. These geographic data retain their original terms.

## Build script

The retired Ant build script acknowledged Rob Cole's [IntelliJ and LUA instructions](https://app.assembla.com/spaces/lrdevplugin/wiki/%28Mac-Win%29_IntelliJ_and_LUA). The page (version 41, updated 2010-11-08, displayed account nwehrle) expressly invites readers to copy and adapt the complete build example for plugin distribution: "The full quote shown below is here for you to copy/paste." This is explicit permission for the intended reuse. The page specifies no standardized license or broader sublicensing terms. This attribution records the historical build script. The replacement Python packager is original MIT-licensed code.

## Plugin utilities

`alpenglowUtil.lua` was reimplemented for this project under MIT, with compatibility tests in `tests/alpenglowUtil_test.lua`.
