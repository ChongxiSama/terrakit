#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d "${TMPDIR:-/tmp}/TerraKitTests.XXXXXXXX")
players=()
worlds=()
for file in "$@"; do
    case "$file" in
        *.plr) players+=("$file") ;;
        *.wld) worlds+=("$file") ;;
        *) printf '需要 .plr 或 .wld 文件，收到 %s\n' "$file" >&2; exit 1 ;;
    esac
done
swiftc TerraKit/SaveFiles.swift Tests/SaveStoreTests.swift -o "$out/store"
"$out/store"
cp TerraKit/Catalog/*.{json,png} "$out/"
swiftc TerraKit/Item.swift TerraKit/Catalog/{GameCatalog,ItemRules}.swift TerraKit/Player/{PlayerCodec,PlayerSave,PlayerItems,PlayerPreset}.swift Tests/Player/PlayerSaveTests.swift -o "$out/player"
"$out/player" ${players[@]+"${players[@]}"}
swiftc -whole-module-optimization -O TerraKit/Item.swift TerraKit/Catalog/GameCatalog.swift TerraKit/World/{WorldSave,WorldRaster,WorldAtlas,WorldDetails,Terrain,WorldTerrain}.swift Tests/World/WorldSaveTests.swift -o "$out/world"
"$out/world" ${worlds[@]+"${worlds[@]}"}
swiftc TerraKit/Catalog/GameCatalog.swift Tests/Catalog/CatalogTests.swift -o "$out/catalog"
"$out/catalog"
swiftc -whole-module-optimization -D LIBRARY_TESTS TerraKit/{Item,EditHistory,SaveFiles,SaveChanges,LibrarySearch}.swift TerraKit/Catalog/{GameCatalog,ItemRules}.swift \
    TerraKit/Player/{PlayerCodec,PlayerSave,PlayerItems,PlayerPreset}.swift TerraKit/World/{WorldSave,WorldRaster,WorldAtlas,WorldDetails,Terrain,WorldTerrain}.swift \
    Tests/{Player/PlayerSaveTests,World/WorldSaveTests,LibraryTests}.swift -o "$out/library"
"$out/library"
swiftc -whole-module-optimization -O TerraKit/Item.swift TerraKit/Catalog/GameCatalog.swift TerraKit/World/{WorldSave,WorldRaster,WorldAtlas,WorldDetails,Terrain,WorldTerrain}.swift Tests/World/TerrainTests.swift -o "$out/terrain"
"$out/terrain" ${worlds[@]+"${worlds[@]}"}
swiftc -whole-module-optimization -O TerraKit/World/{Terrain,AtlasSurvey,AtlasExploration}.swift Tests/World/AtlasTests.swift -o "$out/atlas"
"$out/atlas"
