[h1]Minidoracat Build Anything for B42 42.23.0-1.22.2[/h1]
[i]2027-01-01[/i]

[b]English summary[/b]
[list]
[*] Fixed: when you dragged a row and your character couldn't walk to one tile, everything after it stopped. That tile is now skipped, the rest are built, and a notice says how many and why.
[*] Building from a blueprint and dragging a row of build recipes skip unreachable tiles too. Skipped tiles use no materials.
[*] Walking away, pressing Esc, missing materials or a missing tool still stop the whole row.
[*] Not changed yet: digging, filling and placing water still stop at a tile you can't walk to.
[*] Fixed: dragging a row of counters or similar furniture stopped after the first one.
[*] Dismantle an area: if you're on a terrace and pieces of a nearby roof have no room to stand, the notice now tells you to go to the level right below.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]拖一排建造時，有一格走不過去，後面全部停下來[/b]：現在跳過那一格、接著蓋其他格，蓋完的通知會寫蓋好幾格、跳過幾格和原因。伺服器更新並重新啟動後，玩家下次連線生效；單人更新後生效
[list]
[*] 照圖蓋、拖一排建造配方碰到走不過去的格子，也是跳過、接著蓋
[*] 跳過的不扣材料；過得去以後照原範圍再拖一次，就會補上
[*] 確定被牆隔在同一邊的會一起跳過，角色不會每一格都走一趟
[*] 站在二樓從遠的一端往回拖地板時，遠的走不過去會先跳過，近的蓋好後自動回頭補上
[*] 自己走開或按 ESC 照舊整排停下；材料不夠、缺工具也照舊
[*] 挖掘、回填、放水還沒改，碰到走不過去的一格照舊停下
[/list]
[*] [b]流理台這類會擋路的家具拖一排，蓋好第一個就停[/b]：現在會一個接一個蓋完
[*] [b]站在露台上用「拆除一區」拆旁邊的屋頂，很多片說沒地方站[/b]：通知現在會教你走到屋頂正下面那一層再拆
[/list]
