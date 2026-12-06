[h1]Minidoracat Build Anything for B42 42.22.2-1.11.1[/h1]
[i]2026-12-06[/i]

[b]English summary[/b]
[list]
[*] Very short stackable crates (such as the Daisy County military crates) no longer cause a server error from the 9th layer on: one tile now takes at most 8 layers, and the 9th is refused without using materials.
[*] Tiles already stacked past 8 layers are not repaired automatically: take crates off the top with the vanilla Pick Up until 8 or fewer remain.
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]很矮的可疊箱子（例如 Daisy County 的軍用箱）在同一格疊到第 9 層起，伺服器每蓋一個就報一次錯[/b]：箱子照樣蓋上、材料照扣，但那一格之後再放東西都會出錯。現在同一格最多疊 8 層，第 9 層和其他疊太多的箱子一樣說「已經疊到頂了」，不扣材料；建造視窗的詳情也照這個上限寫能疊幾層
[list]
[*] 已經疊超過 8 層的格子不會自動修好：自由建造不能再往那一格加東西（連牆、地板也一樣）；用原版搬家具從最上面把箱子拿走，剩 8 層以內就恢復正常。拿的時候在場玩家的遊戲可能各記一筆錯誤訊息
[*] 用原版搬家具把箱子放上第 9 層仍然會出錯：這是遊戲本身的限制，自由建造擋不到
[/list]
[/list]
