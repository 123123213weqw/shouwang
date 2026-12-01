# 角色关怎么画

每个角色一套自己的官卡（第 3 到 18 关那 16 张谜题）。文件都在这儿：

| 文件 | 干什么 |
|---|---|
| `<角色>_<序号>.py` | 一张图。`python3 ikk_1.py` 打印出 `tools/gen_campaign.py` 里那一条；`show` 打印带行列号的图；`final` 带上 `builds/character_levels/` 里找到的解法 |
| `grid.py` | 按坐标拼字符画。同一格写两次会报错（防止把一盏灯悄悄盖成空格） |
| `mk.py` | `entry(...)`：把图、步数、风向、给谁画的拼成一条 |
| `check.py` | 本地按规矩走一条路线（正解、不放技能、放错位置……），不用上服务器 |
| `setlevel.py` | 把一条换进 `tools/gen_campaign.py`（或按顺序插进去） |
| `cycle.sh` | 一轮：写进生成器 → 同步 → 找解法 → 四档并行量 → 某档走不通自动换那一档的解。四档都过退出码才是 0 |
| `checkjson.py` | cycle.sh 用的两个小检查（图的语法、解法文件是否完整） |
| `<角色>_PLAN.md` | 这一套 16 关的骨架：每关考什么、锁在哪 |

一轮：

```bash
python3 tools/playtest/character_levels/ikk_3.py show                      # 看图画对了没
bash tools/playtest/character_levels/cycle.sh ikk_3                        # 四档把关
```

服务器默认 WZU_4080（有自己的显示和显卡）。第一次用先 `tools/playtest/agent.sh a7 setup` 和 `import`。

把关（`tools/puzzle_solver.gd`，`a7 puzzles … char=<角色>`）在角色自己的关上多两条：
**技能必需**（一次都不放就无解）和**放法至少几种**（第一章教学关 1 种，后面 2 种以上——
技能是玩家主动放的，只有一种放法就是"走到这儿必须按 A"）。
