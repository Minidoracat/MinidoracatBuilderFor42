# -*- coding: utf-8 -*-
"""Builder 專屬的靜態檢查：scripts/verify_mod.py 第 19 項會呼叫；單獨跑 `python scripts/verify_local.py`。
管理面板規則頁的標籤寬（下面）、種類頁地下室那列的短句與水井那列的無限水／有限水放得下（check_dig_note、check_well_note）、
地下室土牆補丁、有限水的水井圖塊與 ShowRoof 相容表對照原版圖塊（check_tiles）。固定參數傳齊、Steam 指南長度是
verify_mod.py 的第 1c、9b 項。

管理面板規則頁的選項名稱放得下（client/MinidoracatBuilder/Admin.lua 的 Panel:buildRules，字型 UIFont.Small）：
  數字列（SliderRow）標籤寬 floor(cw*0.45)；下拉列 cw - floor(cw*0.45) - GAP；勾選列照 E2E admin-mp 的估計 cw - 28。
  cw＝規則頁捲動區內寬＝視窗寬 - 2*PAD - 捲軸槽 12（MinidoracatUIFor42 Widgets/ScrollPanel.lua 的 GUTTER）；
  視窗寬取 floor(560*s)，s＝Small 字高/16（Panel.new；頁籤比這寬時視窗跟著變寬，這裡不算，上限偏保守）。
  字寬用 ../pz-family-docs/scripts/i18n_width.py，原版字型與 CatLang（servertest_mdadparts、正式服）各量一次，16 個語言資料夾都量。
  對照 E2E admin-mp 2026-11-01：cw 與標籤寬逐一相同（CatLang：EN／DE／ES／FR／PT cw 672、CH／PL／RU 532），
  只有原版字型的 RU、PL 少算 1 px（210／211、173／174），所以留 1 px。
  實例：ES、PT 的「最遠建造距離」舊譯 336、348 px，上限 302，0.2.0 起被截，到 2026-11-01 跑 E2E 才看到。
"""
import importlib.util
import itertools
import json
import os
import re
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADMIN = os.path.join(REPO, "MOD", "MinidoracatBuilderFor42", "Contents", "mods", "MinidoracatBuilderFor42", "42",
                     "media", "lua", "client", "MinidoracatBuilder", "Admin.lua")
WIDTH = os.path.join(os.path.dirname(REPO), "pz-family-docs", "scripts", "i18n_width.py")
LANGS = ["EN", "CH", "CN", "JP", "KO", "RU", "ES", "AR", "ES_CL", "ES_MX", "PTBR", "PT", "TR", "FR", "PL", "DE"]
GUTTER = 12     # 捲軸槽：BAR_W 8＋間距 4
CHECKBOX = 28   # 勾選框＋間距（admin-mp 的估計）
TITLE = "管理面板規則頁的選項名稱放得下"


def line_height(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            if line.startswith("common "):
                return int(re.search(r"lineHeight=(\d+)", line).group(1))
    raise SystemExit(f"{path} 沒有 common lineHeight")


TILES_TITLE = "地下室土牆的圖塊補丁檔＝scripts/gen_basement_tiles.py 的輸出"
WELL_TITLE = "有限水的水井圖塊檔與深度指派＝scripts/gen_well_tiles.py 的輸出"
ROOF_TITLE = "ShowRoof 相容表與原版屋頂定義相符"


def check_roofs(gen):
    steep = [f"roofs_{i:02}" for i in range(1, 6)]
    shallow = [f"roofs_30_{i:02}" for i in range(1, 11)]
    sets = gen.read_tilesets(gen.VANILLA, set(steep + shallow))
    rows = []
    for name in steep + shallow:
        tiles = [(i, dict(raw)) for i, raw in enumerate(sets[name][-1])]
        parts = [(i, p) for i, p in tiles if {"WestRoofT", "RoofGroup", "isEave"} & p.keys()]
        if name in shallow:
            if [i for i, p in parts] != [i for i in range(120) if i % 8 < 6] or any(
                not {"WestRoofT", "BlockRain", "ForceAmbient"} <= p.keys()
                or {"RoofGroup", "isEave", "solidfloor"} & p.keys() for _, p in parts
            ):
                print(f"  FAIL  {ROOF_TITLE}：{name} 的 30 度排法或屬性變了")
                return 1
            continue
        for group, pieces in itertools.groupby(parts, key=lambda pair: pair[1].get("RoofGroup")):
            mask = ""
            for i, p in pieces:
                if not mask:
                    start = i
                if "isEave" in p:
                    kind = "e"
                elif "WestRoofT" in p:
                    kind = "T" if "BlockRain" in p else "t"
                else:
                    kind = "f" if "solidfloor" in p else "g"
                mask += "." * (i - start - len(mask)) + kind
            value = json.dumps(group) if group else "nil"
            rows.append(f'    {{ "{name}", {start}, {value}, "{mask}" }},')
    path = os.path.join(os.path.dirname(gen.OUT), "lua", "shared", "MinidoracatBuilder", "ShowRoofCompat.lua")
    expected = "local rows = {\n" + "\n".join(rows) + "\n}"
    with open(path, encoding="utf-8") as fh:
        if expected not in fh.read():
            print(f"  FAIL  {ROOF_TITLE}：請核對 45 度圖塊差異及 ShowRoof 版本\n{expected}")
            return 1
    print(f"  PASS  {ROOF_TITLE}")
    return 0


def check_tiles():
    spec = importlib.util.spec_from_file_location("gen_basement_tiles", os.path.join(REPO, "scripts", "gen_basement_tiles.py"))
    gen = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gen)
    if not os.path.isfile(gen.VANILLA):
        print(f"  SKIP  {TILES_TITLE}、{ROOF_TITLE} — 找不到原版圖塊定義 {gen.VANILLA}（設定 PZ_PATH）")
        return 0
    with open(gen.OUT, "rb") as fh:
        same = fh.read() == gen.build()
    if not same:
        print(f"  FAIL  {TILES_TITLE}\n        原版磚牆屬性變了，或補丁檔被手改：重跑 python scripts/gen_basement_tiles.py 再看差異")
        return 1
    print(f"  PASS  {TILES_TITLE}")
    return check_wells() | check_roofs(gen)


def check_wells():
    spec = importlib.util.spec_from_file_location("gen_well_tiles", os.path.join(REPO, "scripts", "gen_well_tiles.py"))
    gen = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gen)
    for path, data in ((gen.OUT, gen.build()), (gen.DEPTH, gen.depth())):
        with open(path, "rb") as fh:
            if fh.read() != data:
                print(f"  FAIL  {WELL_TITLE}\n        {os.path.relpath(path, REPO)} 和產生器不同：原版水井屬性變了或檔案被手改，"
                      "重跑 python scripts/gen_well_tiles.py 再看差異")
                return 1
    print(f"  PASS  {WELL_TITLE}")
    return 0


def check_rules():
    if not os.path.isfile(WIDTH):
        print(f"  SKIP  {TITLE} — 找不到 {WIDTH}")
        return 0
    spec = importlib.util.spec_from_file_location("i18n_width", WIDTH)
    iw = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(iw)
    if not os.path.isdir(iw.FONTS):
        print(f"  SKIP  {TITLE} — 找不到遊戲字型 {iw.FONTS}（設定 PZ_PATH）")
        return 0
    with open(ADMIN, encoding="utf-8") as fh:
        src = fh.read()
    pad_gap = re.search(r"local PAD, GAP = (\d+), (\d+)", src)
    base = re.search(r"math\.max\(math\.floor\((\d+) \* s\)", src)
    frac = set(re.findall(r"math\.floor\(cw \* ([\d.]+)\)", src))
    rules = re.findall(r'\{ key = "(\w+)", kind = "(\w+)"', src.split("Admin.RULES = {", 1)[-1].split("\n}", 1)[0])
    if not (pad_gap and base and len(frac) == 1 and rules) or any(k not in ("bool", "enum", "number") for _, k in rules):
        print(f"  FAIL  {TITLE}\n        Admin.lua 的版面寫法改了（PAD／GAP、視窗寬、cw 比例或 Admin.RULES 認不出來）："
              "照新版面更新 scripts/verify_local.py")
        return 1
    pad, gap, frac = int(pad_gap[1]), int(pad_gap[2]), float(frac.pop())
    texts = {}
    for tdir in iw.translate_dirs(REPO):
        for lang in LANGS:
            path = os.path.join(tdir, lang, "Sandbox.json")
            if os.path.isfile(path):
                with open(path, encoding="utf-8") as fh:
                    texts.setdefault(lang, {}).update(json.load(fh))
    bad, n = [], 0
    for fonts, tag in (([], "原版字型"), ([iw.CATLANG_FONTS], "CatLang")):
        if fonts and not os.path.isdir(iw.CATLANG_FONTS):
            print(f"  note  {TITLE}：找不到 {iw.CATLANG_FONTS}，只量原版字型")
            continue
        iw.MOD_FONTS[:] = fonts
        iw._font_paths.clear()
        for lang, table in texts.items():
            cw = int(base[1]) * line_height(iw.font_file(lang, "Small")) // 16 - 2 * pad - GUTTER
            label_w = int(cw * frac)
            room = {"number": label_w, "enum": cw - label_w - gap, "bool": cw - CHECKBOX}
            for key, kind in rules:
                text = table.get("Sandbox_MinidoracatBuilder_" + key)
                if text is None:
                    continue   # 缺鍵歸 verify_mod 第 3 項
                w = iw.width(text, lang, "Small")
                n += 1
                if w + 1 > room[kind]:
                    bad.append(f"{lang}（{tag}）{key}：{w} px，放得下 {room[kind] - 1} px（cw {cw}，{kind}）「{text}」")
    if bad:
        print(f"  FAIL  {TITLE}")
        for b in bad:
            print(f"        {b}")
        print("        改短譯文；量字寬：python ../pz-family-docs/scripts/i18n_width.py [--catlang] keys <鍵>")
        return 1
    print(f"  PASS  {TITLE}（{n} 筆，原版字型與 CatLang）")
    return 0


DIG_NOTE = "管理面板種類頁：地下室那列的短句放得下"


def check_dig_note():
    """Admin.kindLabel：圖塊沒載入時地下室那列是「地下室（3） · 短句 · 全文」，NavList 截字成「前段...」。
    短句（檔號、console.txt）要整句留在截字後的前段：名稱＋分隔＋短句＋「...」≤ 列的名稱寬。
    名稱寬＝NavList 寬 - 左內距 8 - 圖示 16 - 間距 6 - 右內距 8 - 開關 32 - 間距 6（MinidoracatUIFor42 Widgets/NavList.lua
    的 refit），NavList 寬＝innerW - 捲軸槽 12，innerW＝視窗寬 - 2*PAD；視窗寬同 check_rules 取 floor(560*s)（下限）。"""
    if not os.path.isfile(WIDTH):
        print(f"  SKIP  {DIG_NOTE} — 找不到 {WIDTH}")
        return 0
    spec = importlib.util.spec_from_file_location("i18n_width", WIDTH)
    iw = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(iw)
    if not os.path.isdir(iw.FONTS):
        print(f"  SKIP  {DIG_NOTE} — 找不到遊戲字型 {iw.FONTS}（設定 PZ_PATH）")
        return 0
    with open(ADMIN, encoding="utf-8") as fh:
        src = fh.read()
    pad = re.search(r"local PAD, GAP = (\d+), (\d+)", src)
    base = re.search(r"math\.max\(math\.floor\((\d+) \* s\)", src)
    if not (pad and base and 'getText("IGUI_MBLD_Admin_DigPatch") .. sep .. getText("IGUI_MBLD_Why_DIG_PATCH")' in src):
        print(f"  FAIL  {DIG_NOTE}\n        Admin.lua 的版面或 Admin.kindLabel 的寫法改了：照新寫法更新 scripts/verify_local.py")
        return 1
    texts = {}
    for tdir in iw.translate_dirs(REPO):
        for lang in LANGS:
            path = os.path.join(tdir, lang, "IG_UI.json")
            if os.path.isfile(path):
                with open(path, encoding="utf-8") as fh:
                    texts.setdefault(lang, {}).update(json.load(fh))
    bad, n, tags = [], 0, []
    for fonts, tag in (([], "原版字型"), ([iw.CATLANG_FONTS], "CatLang")):
        if fonts and not os.path.isdir(iw.CATLANG_FONTS):
            print(f"  note  {DIG_NOTE}：找不到 {iw.CATLANG_FONTS}，只量原版字型")
            continue
        iw.MOD_FONTS[:] = fonts
        tags.append(tag)
        iw._font_paths.clear()
        for lang, t in texts.items():
            keys = ("IGUI_MBLD_Count", "IGUI_MBLD_Kind_dig", "IGUI_MBLD_Sep", "IGUI_MBLD_Admin_DigPatch")
            if any(k not in t for k in keys):
                continue   # 缺鍵歸 verify_mod 第 3 項
            room = int(base[1]) * line_height(iw.font_file(lang, "Small")) // 16 - 2 * int(pad[1]) - GUTTER - 76
            head = t["IGUI_MBLD_Count"].replace("%1", t["IGUI_MBLD_Kind_dig"]).replace("%2", "3") \
                + t["IGUI_MBLD_Sep"] + t["IGUI_MBLD_Admin_DigPatch"]
            w = iw.width(head, lang, "Small") + iw.width("...", lang, "Small")
            n += 1
            if w + 1 > room:
                bad.append(f"{lang}（{tag}）：{w} px，放得下 {room - 1} px「{head}」")
    if bad:
        print(f"  FAIL  {DIG_NOTE}")
        for b in bad:
            print(f"        {b}")
        print("        改短 IGUI_MBLD_Admin_DigPatch（關鍵放前面：檔號 5886、console.txt）")
        return 1
    print(f"  PASS  {DIG_NOTE}（{n} 筆，{'與'.join(tags)}）")
    return 0


WELL_NOTE = "管理面板種類頁：水井那列的「無限水／有限水」中日韓整列放得下"
WELL_FULL = ("CH", "CN", "JP", "KO")   # 要整列放得下的語言；其他語言在這個版面連種類名都可能被截，只列出來


def check_well_note():
    """Admin.kindLabel 的水井列「水井與手壓水泵（5） · 有限水」（使用者 2026-12-22 裁定標在這列）。照實際版面量：
    NavList 寬＝min(捲動區內寬, NAV_EMS*字高)（Admin.lua buildLists 的 navW；內寬＝視窗寬 floor(560*s) - 2*PAD - 捲軸槽 12），
    列尾是三段選擇（IGUI_MBLD_Admin_Mode_*，每段字寬＋2*8；名稱寬＝NavList 寬 - 8 - 16 - 6 - 8 - (段寬合計＋6)，
    合計太寬時改精簡模式；MinidoracatUIFor42 Widgets/NavList.lua 的 refit）。WELL_FULL 以外的語言被截時，滑鼠移上去看全名
    （NavList 截字提示），這裡只印出來。有限水圖沒載入的「短句 · 全文」那列不量：全文靠截字提示與 console.txt。"""
    if not os.path.isfile(WIDTH):
        print(f"  SKIP  {WELL_NOTE} — 找不到 {WIDTH}")
        return 0
    spec = importlib.util.spec_from_file_location("i18n_width", WIDTH)
    iw = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(iw)
    if not os.path.isdir(iw.FONTS):
        print(f"  SKIP  {WELL_NOTE} — 找不到遊戲字型 {iw.FONTS}（設定 PZ_PATH）")
        return 0
    with open(ADMIN, encoding="utf-8") as fh:
        src = fh.read()
    pad = re.search(r"local PAD, GAP = (\d+), (\d+)", src)
    base = re.search(r"math\.max\(math\.floor\((\d+) \* s\)", src)
    ems = re.search(r"local NAV_EMS = (\d+)", src)
    if not (pad and base and ems and "math.min(box:contentWidth(), NAV_EMS * fh)" in src
            and "choice = { options = self.modeOpts" in src
            and 'sep .. getText(finite and "IGUI_MBLD_Water_Finite" or "IGUI_MBLD_Water_Endless")' in src):
        print(f"  FAIL  {WELL_NOTE}\n        Admin.lua 的版面或 Admin.kindLabel 的寫法改了：照新寫法更新 scripts/verify_local.py")
        return 1
    texts = {}
    for tdir in iw.translate_dirs(REPO):
        for lang in LANGS:
            path = os.path.join(tdir, lang, "IG_UI.json")
            if os.path.isfile(path):
                with open(path, encoding="utf-8") as fh:
                    texts.setdefault(lang, {}).update(json.load(fh))
    bad, cut, n, tags = [], [], 0, []
    for fonts, tag in (([], "原版字型"), ([iw.CATLANG_FONTS], "CatLang")):
        if fonts and not os.path.isdir(iw.CATLANG_FONTS):
            print(f"  note  {WELL_NOTE}：找不到 {iw.CATLANG_FONTS}，只量原版字型")
            continue
        iw.MOD_FONTS[:] = fonts
        tags.append(tag)
        iw._font_paths.clear()
        for lang, t in texts.items():
            modes = ["IGUI_MBLD_Admin_Mode_" + m for m in ("all", "admin", "off")]
            keys = ["IGUI_MBLD_Count", "IGUI_MBLD_Kind_well", "IGUI_MBLD_Sep", "IGUI_MBLD_Water_Finite",
                    "IGUI_MBLD_Water_Endless"] + modes
            if any(k not in t for k in keys):
                continue   # 缺鍵歸 verify_mod 第 3 項
            fh_ = line_height(iw.font_file(lang, "Small"))
            nav = min(int(base[1]) * fh_ // 16 - 2 * int(pad[1]) - GUTTER, int(ems[1]) * fh_)
            segs = [iw.width(t[k], lang, "Small") for k in modes]
            room = nav - 8 - 16 - 6 - 8 - 6
            ctl = sum(segs) + 16 * len(segs)
            if room - ctl < 4 * fh_:   # 精簡模式（"<" 選項 ">"）
                ctl = max(0, min(max(segs) + 2 * fh_, max(room - 4 * fh_, room // 2)))
            label = room - ctl
            head = t["IGUI_MBLD_Count"].replace("%1", t["IGUI_MBLD_Kind_well"]).replace("%2", "5") + t["IGUI_MBLD_Sep"]
            for key in ("IGUI_MBLD_Water_Finite", "IGUI_MBLD_Water_Endless"):
                w = iw.width(head + t[key], lang, "Small")
                n += 1
                if w + 1 > label:
                    (bad if lang in WELL_FULL else cut).append(f"{lang}（{tag}）{w}/{label - 1} px「{head + t[key]}」")
    if cut:
        print(f"  note  {WELL_NOTE}：{len(cut)} 列被截（滑鼠移上去看全名）：" + "；".join(cut))
    if bad:
        print(f"  FAIL  {WELL_NOTE}")
        for b in bad:
            print(f"        {b}")
        print("        改短 IGUI_MBLD_Water_Finite／Water_Endless 或 IGUI_MBLD_Kind_well")
        return 1
    print(f"  PASS  {WELL_NOTE}（{n} 筆，{'與'.join(tags)}）")
    return 0


if __name__ == "__main__":
    sys.exit(check_rules() | check_dig_note() | check_well_note() | check_tiles())
