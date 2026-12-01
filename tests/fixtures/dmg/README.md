`hfs-plus.dmg` is a harmless HFS+ UDZO image generated on macOS 10.9 with:

    printf 'contained pkg bytes\n' > dmg-fixture-source/fixture.pkg
    hdiutil create -fs HFS+ -srcfolder dmg-fixture-source -format UDZO hfs-plus.dmg

Its filesystem root contains `fixture.pkg` (plain text, never executed). The image tests
7-Zip's HFS volume-name wrapper; `extract_dmg.sh` must return the filesystem root.
The APFS integration proof uses upstream's checksum-verified macFUSE 5.5.0 DMG instead,
since macOS 10.9 cannot produce or mount APFS.

`escaping-symlink.dmg` uses the same HFS+ UDZO command on `dmg-unsafe-links/`,
containing a `regular` text file and `escape -> ../../outside-image`.
Pinned 7-Zip must refuse that escaping link; the helper must not publish any tree.
