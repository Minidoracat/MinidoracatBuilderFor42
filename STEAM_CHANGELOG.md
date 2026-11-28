[h1]Minidoracat Build Anything for B42 42.22.2-1.6.0[/h1]
[i]2026-11-29[/i]

[b]English summary[/b]
[list]
[*] New: basements dug with this mod can be filled back in. Use Fill Basement Tile, click an entrance to fill its whole stairway, or right-click inside and pick Build Anything > Fill Whole Basement.
[*] New: right-click Build Anything > Does this count as indoors? to see whether the area is enclosed and covered. Fill Ceiling adds the missing tiles to your blueprint.
[*] New in Options > Mods: Always show roofs on your level (off by default), and Roofs above you: See-through (default), Real roofs, or off.
[*] Changed: right-click entries now sit under one Build Anything item. Turning a blueprint selection four times returns it to the start.
[*] Fixed: doors and curtains built from a tile pack that was later removed no longer break the save. Basement light states are now saved.
[*] Server and players must update together (placement rule version 28). New sandbox option: Who can fill basements.
[/list]

[h3]✨ 新增[/h3]
[list]
[*] [b]回填地下室[/b]：本工具挖開的格子可以填回土。用「回填這一格」逐格填或拖一片；點入口填掉整座樓梯；在地下室裡按右鍵「自由建造 > 回填整座」一次填完
[*] [b]右鍵「自由建造 > 這裡算室內嗎？」[/b]：寫出這一區有沒有圍好、上一層蓋住幾格、算不算室內、作物會不會淋雨；缺的格子按「補封頂」排進藍圖
[*] [b]不拿建造工具也能看到同一層的屋頂[/b]：「選項 > 模組」的新選項（預設關），可以綁鍵切換
[*] [b]樓上的屋頂也看得到[/b]：同一頁的「樓上的屋頂」可選不顯示、半透明（預設）或真的屋頂
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]右鍵選單收進一個「自由建造」項目[/b]：拆除、換成、挑圖塊、接線、線路、材料箱都在它底下；開燈／關燈照舊在最外層
[*] [b]中文名稱統一成「自由建造」[/b]：取代原本的「建造工坊」
[*] [b]屋頂詳情[/b]：預覽改畫這一套蓋在示範房上的樣子，形狀用一排鈕直接選
[*] [b]藍圖[/b]：配方蓋的多格設施畫出整件，規劃時就顯示能不能蓋；轉向繞整份選取，連轉 4 次回到原位
[*] [b]拆除[/b]：一區拆除一次框完上下兩層；地下室最後一座入口樓梯要確認才拆
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]用別的圖塊包蓋的門、窗簾，拿掉圖塊包後存檔出錯[/b]：門自動換成原版木門，窗簾變成 1 張床單
[*] [b]地下室的燈在走遠回來或重開後，開關狀態跑掉[/b]（1.5.0 起）：現在會記進存檔
[*] [b]拆掉地下室最後一座入口樓梯後留下一個洞[/b]（1.5.0 起）：洞口補成泥土地
[*] [b]走近或傳送到地下室時偶爾跳一次錯誤[/b]（1.5.0 起）：現在會自動重試
[*] [b]二樓以上一次拆整排地板會停在半路[/b]：現在會拆完
[*] [b]1280×720 配最大字級時建造視窗比畫面高[/b]：現在會縮到畫面內
[/list]

[b]伺服器管理員[/b]：伺服器與玩家要一起更新（放置規則版本 28），版本不同時伺服器會拒絕放置並提示更新。新的沙盒選項「誰能回填地下室」（預設和拆除一樣）。這裡只列重點，完整清單見 GitHub 的 CHANGELOG。
