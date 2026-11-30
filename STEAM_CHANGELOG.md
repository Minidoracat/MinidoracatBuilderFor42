[h1]Minidoracat Build Anything for B42 42.22.2-VERSION[/h1]
[i]2026-12-DD[/i]

[b]English summary[/b]
[list]
[*] New: admins can set who builds what (Everyone, Admins only or Off) per kind, source, tileset or single tile, and set a tile's skill and materials on the new Per item tab.
[*] New: when your inventory and the ground run short, building takes materials from unlocked containers right around you. The details show where each material comes from.
[*] Changed: Roof helper is now the main button for sloped roofs and walks you through drag, add to blueprint, then Build from blueprint. Floors read Level 1, Level 2 everywhere.
[*] Changed: hardcore skill and consumables follow the real material of metal, brick and stone objects. Container capacity multiplier 1 no longer touches capacity.
[*] Fixed: a blueprint cell holds only one floor per level. Items hidden in a floor stash are no longer lost when you build over it.
[*] Server and players must update together (placement rule version 29). Six new sandbox options for build permissions.
[/list]

[h3]✨ 新增[/h3]
[list]
[*] [b]伺服器可以決定誰能蓋什麼[/b]：照種類、來源 MOD、圖塊組或單張圖設成「所有人」「只給管理員」或「關」；新頁籤「逐項」可以指定單張圖的技能與材料
[*] [b]蓋東西時會用旁邊箱子裡的材料[/b]：背包和腳邊不夠時，從身邊一圈走得到、沒上鎖的箱子拿；詳情寫出各從哪裡拿
[*] [b]牆面裝飾的 8 張細柱可以蓋了[/b]：立在地上、不擋路
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]屋頂助手一步一步帶你蓋[/b]：斜屋頂的主按鈕變成「屋頂助手」；拖出範圍、加進藍圖、按「照圖蓋」，四周有牆時先問屋頂放幾樓
[*] [b]樓層一律寫「N 樓」[/b]：放樓梯時寫「從 1 樓爬到 2 樓」，標出從哪裡上
[*] [b]價錢與技能照實際材料[/b]：金屬、磚、石物件改要金工或石工；原木圍欄、金屬框的窗、工地的金屬管欄杆改了價錢
[*] [b]「容器容量倍率」設成 1 時不再改容量[/b]：其他 MOD 升級過的容器不會被蓋回原值
[*] [b]整件材料要沒用過的才算一件[/b]：用過一部分的泥土袋、碎石袋、沙包不算一袋
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]藍圖同一格排了好幾種地板[/b]：現在後排的換掉先排的
[*] [b]在藏了東西的地板藏匿處上鋪地板或挖洞，東西會消失[/b]：現在會先請你清空
[*] [b]材料核對有時算錯[/b]：預覽和實際扣料一致
[*] [b]通知蓋住建造視窗右上角[/b]：現在會讓開
[*] 強化了「殭屍打不壞」「殭屍敲不破門」「容器容量倍率」的驗證
[/list]

[b]伺服器管理員[/b]：伺服器與玩家要一起更新（放置規則版本 29）。新的沙盒選項「只給管理員的種類」「只給管理員的來源（MOD ID）」「只給管理員的圖塊組」「開放的圖塊組」「其他圖塊組」「逐項設定」，也能在管理面板改；三選一要配最新版的 Minidoracat UI 框架。這裡只列重點，完整清單見 GitHub 的 CHANGELOG。
