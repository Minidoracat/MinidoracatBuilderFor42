[h1]Minidoracat Build Anything for B42 42.22.2-1.12.0[/h1]
[i]2026-12-09[/i]

[b]English summary[/b]
[list]
[*] New mod option "Sort the tile catalog on first use" (off by default): when on, tiles are sorted only the first time you open the build window instead of in the first seconds after loading.
[*] Away from houses you built (in the wild or in vanilla towns), the mod no longer spends about 2 ms every 5 seconds re-checking nearby buildings to hide overhanging eaves.
[*] Picking up a build cursor right after loading no longer leaves the second row of the Quick pick bar empty.
[*] Passengers in cars on an upper floor or in a basement are now drawn in their seats (seen with car mods that show passengers).
[/list]

[h3]✨ 新增[/h3]
[list]
[*] [b]新選項「用到時才整理圖塊目錄」（預設不勾）[/b]：在「選項 > 模組 > 自由建造」。不勾和以前一樣，進遊戲後就在背景整理可以蓋的圖塊
[list]
[*] 勾了以後進遊戲不整理，第一次打開建造視窗（或拿起建造游標、開屋頂助手、藍圖挑圖塊、管理面板）時才開始；視窗會先顯示整理進度，等幾秒就能用，這幾秒畫面可能比較不順
[*] 這一場沒用到自由建造就完全不整理，省下進遊戲頭幾秒的運算和幾 MB 記憶體；不會縮短讀檔畫面，整理本來就是進遊戲之後才做的
[*] 勾或取消後，下次進遊戲起生效
[/list]
[/list]

[h3]🔄 變更[/h3]
[list]
[*] [b]離自己蓋的房子遠的時候，少一筆每 5 秒一次的運算[/b]：在野外、原版城鎮走動時不再每 5 秒多算約 2 毫秒；在自己的房子裡和附近照舊
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]進遊戲頭幾秒就拿起建造游標時，快選列第二排「同一套」一直空著[/b]：要換一次項目才出現。現在圖塊整理完就自動列出
[*] [b]把車開上二樓或開進地下室時，坐在車上的人畫在車外的半空中（地下室是陷到地板下）[/b]：現在會把人畫回座位，自己的車和畫面上別人的車都一樣
[list]
[*] 人其實還在車上，只是畫錯一層。這是遊戲本身的問題，跟坡道是不是自由建造蓋的無關；原版車不畫車裡的人，所以只有會顯示乘客的車 MOD（例如 KI5 系列、Tesla）看得到
[*] 只改你畫面上看到的樣子，不影響開車、上下車與其他玩家
[*] 別的玩家在二樓或地下室剛上車的那一下（不到半秒）可能還會畫錯
[*] 只在確認過的遊戲版本（到 42.23）作用；更新的遊戲版本要等我們確認官方還沒修好才打開，避免修過頭
[/list]
[/list]
