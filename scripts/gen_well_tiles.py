# -*- coding: utf-8 -*-
"""寫出有限水的水井與手壓水泵圖塊檔 media/mdcbuilder_well.tiles（mod.info 的 tiledef=mdcbuilder_well 5887）。

用法：python scripts/gen_well_tiles.py（scripts/verify_local.py 比對檔案內容＝build() 的輸出；遊戲路徑用環境變數 PZ_PATH 覆寫）

沙盒 FiniteWellWater 打開時，Place.build 不放原版 camping_01_16／64–67（引擎照 waterAmount 給無限水，IsoObject.java:2639-2676），
改放這 5 張同屬性、拿掉 waterAmount／waterMaxAmount 的新圖，再掛有限水箱（Rules.WELL_FINITE 是對照表，順序不能改：
存檔記的是 sprite ID＝檔號＋tileset 編號＋格號，IsoWorld.java:642-643）。
新圖沒有自己的貼圖：客戶端借原版那張（Rules.checkWellTiles）；深度圖照原版那張，寫在 common/media/tileDepthTextureAssignments.txt
（TileDepthTextureAssignmentManager 讀每個 MOD 的這份，IsoWorld 建好圖後補給沒有深度圖的 sprite），本檔一起寫。
格式照 gen_basement_tiles.py（IsoWorld.LoadTileDefinitions，不是 .patch，所以照 tileset 編號建新圖，IsoWorld.java:705-745）。
"""
import os

from gen_basement_tiles import REPO, VANILLA, _i, _line, read_tilesets

MOD = os.path.join(REPO, "MOD", "MinidoracatBuilderFor42", "Contents", "mods", "MinidoracatBuilderFor42")
OUT = os.path.join(MOD, "42", "media", "mdcbuilder_well.tiles")
DEPTH = os.path.join(MOD, "common", "media", "tileDepthTextureAssignments.txt")
NAME, SOURCE = "mdcbuilder_well", "camping_01"
FROM = [16, 64, 65, 66, 67]  # 新圖 0..4 依序對這幾格（Rules.WELL_FINITE）
DROP = {"waterAmount", "waterMaxAmount"}


def build():
    src = read_tilesets(VANILLA, {SOURCE})[SOURCE][4]
    tiles = [[(k, v) for k, v in src[i] if k not in DROP] for i in FROM]
    out = b"tdef" + _i(1) + _i(1) + _line(NAME) + _line(NAME + ".png") + _i(8) + _i(1) + _i(1) + _i(len(tiles))
    for props in tiles:
        out += _i(len(props)) + b"".join(_line(k) + _line(v) for k, v in props)
    return out


def depth():
    rows = "".join(f"    {NAME}_{i} = {SOURCE}_{n},\n" for i, n in enumerate(FROM))
    return f"tileDepthTextureAssignments\n{{\n    VERSION = 1,\n{rows}}}\n".encode()


if __name__ == "__main__":
    for path, data in ((OUT, build()), (DEPTH, depth())):
        with open(path, "wb") as fh:
            fh.write(data)
        print(path)
