[h1]Minidoracat Build Anything for B42 42.23.0-1.22.0[/h1]
[i]2026-12-29[/i]

[b]English summary[/b]
[list]
[*] New: in wiring mode, hold the left mouse button and drag a box over several lights to wire or unwire them all at once. Clicking one light at a time still works.
[*] The label by the box says whether it will wire or unwire, and how many lights, before you release. Right-click while dragging to cancel.
[*] Gamepad: RB sets the first corner of a box, A confirms, B drops it. LB unwires every light on the circuit, after asking first.
[*] Fixed: with two or more switches on a circuit, lights too far from one of them looked wireable, then failed. They're now marked too far from the start.
[*] Fixed: right-clicking empty ground didn't leave wiring mode. Notices also counted lights that take up several squares more than once.
[/list]

[h3]✨ 新增[/h3]
[list]
[*] [b]接線時手把也能「全部拔掉」了[/b]：線路上有燈時按 LB，會先問要不要拔掉這條線路的所有燈，確認才拔。以前這顆鈕只有滑鼠按得到。
[list]
[*] 確認框一開始停在「取消」，連按 A 不會直接拔掉
[*] 畫面下方與接線面板的說明都補上了 LB；滑鼠照舊按面板上的鈕
[/list]
[*] [b]接線時可以拖一塊，一次接上或拔掉很多燈[/b]：按住左鍵拖出一個框，框旁會寫要接上還是拔掉、有幾盞，放開就做。點一下接一盞照舊。
[list]
[*] 框裡只要有可以接的燈，就只接、不動已經接好的；全部都接好了才會變成拔掉。開關不會動
[*] 線路剩的名額不夠時，從按下的那盞開始由近到遠接，放不下的會變灰並寫有幾盞
[*] 別條線路的、太遠的、沒有權限的燈會跳過，做完用一則通知寫清楚
[*] 只框你所在的那一層；拖到一半按右鍵就取消這一次，接線模式不會關
[*] 手把：按 RB 定起點，移到另一角按 A 確認，按 B 取消
[/list]
[/list]

[h3]🔧 修正[/h3]
[list]
[*] [b]接線模式裡，有的燈標成可以接，點了卻說太遠[/b]：線路上有兩個以上的開關時，離其中一個太遠的燈，現在一開始就標成太遠
[*] [b]自動接線的通知把大型燈具算成好幾盞[/b]：佔兩格以上的燈，現在算一盞
[*] [b]接線時右鍵點空地沒有離開接線模式[/b]：說明寫按右鍵可以離開，現在點哪裡都可以
[/list]
