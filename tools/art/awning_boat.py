#!/usr/bin/env python3
"""船家少年的技能图标（一篙到底）：乌篷船。甲版是船身、篷、两道竹骨和篙；
乙版的船小一点，底下带着两道水。

画法在 skill_icons.py 里——六个技能图标、两个版本共用那一份，这个脚本只是入口：把游戏里用的那一版
写在 assets/sprites/ui/actions/portal.png（角色资源指的就是它），另一版写在 actions/<a 或 b>/portal.png，两张都过一遍自检。

用法: python3 -I awning_boat.py [输出目录]      不给输出目录就写在工程里
"""
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
_spec = importlib.util.spec_from_file_location("skill_icons", os.path.join(HERE, "skill_icons.py"))
skill_icons = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(skill_icons)

KEY = "boat"                     # 在 skill_icons.py 里是哪一个图标

if __name__ == "__main__":
    out_dir = sys.argv[1] if len(sys.argv) > 1 else ROOT
    sys.exit(0 if skill_icons.write(KEY, out_dir) else 1)
