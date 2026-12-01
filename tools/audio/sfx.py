"""生成游戏里的 48 个音效，写到 assets/audio/sfx/。每次算出来一模一样。

这一套对着两处反馈做："没原来的带感了"和"音效种类少了"。
  带感  原来那一套的劲在"沉"：点击、悬停、起跳、落地的主体是合成的低频嗡声（点击是 59 赫兹的一声，起跳从 47 滑到 158 赫兹，
        落地从 164 掉到 64 赫兹）。暖木那套把它换成了马林巴，低频比原来低 5 到 50 分贝。这一套把低频的嗡照原来的样子做回去，
        每一类的沉、身体（150–500 赫）、亮（500 赫以上）三摊的响度都对着原来那一套量出来的数（下面的 LEVELS）。
  种类  每一类换上自己的材料，不再是一种乐器：木头敲、气声、真鼓、风声、玻璃、水、金币、锣。十类两两之间的频谱差别
        量过三把尺子（头 0.2 秒的形状、连尾巴的形状、倒谱系数），都比暖木那套大，还不及原来那一套——原来那套是干的合成音，
        形状彼此差得远。
我听不见：轻重、频段、音高都是量出来的。

    python3 tools/audio/music.py --fetch-samples                  # 采样和音乐共用一份清单（第一次先取）
    python3 tools/audio/sfx.py                                    # 生成 48 个，覆盖 assets/audio/sfx/ 里的
    python3 tools/audio/sfx.py --check                            # 重新生成一遍，核对 assets/audio/sfx/ 里的是不是就这样

十类（文件名的前缀）：
  Button_Click ×4                        低频嗡（59 赫兹）+ 木头轻敲 | 脆的一下
  Button_Hover A/B ×3                    A：轻"噗" + 一点气声 | 气声的小点。B：低频嗡（比 A 长、比 A 响）+ 软木一敲 | 一点点脆
  Jump_Launch ×9                         低频上滑（47→158 赫兹）| 真的气流 + 布料一抖。三种样子 × 三种高低
  Jump_Land ×9                           真鼓掉音高 + 低频往下沉（164→64 赫兹）+ 木头 | "嚓"。九记鼓 × 三种高低
  Fish_Spawn Layer A ×3                  一团低频的"晕" | 玻璃 + 闪光
  Fish_Land ×5                           低频"噗通" | 水珠 + 水花
  Fish_Loot ×10                          连击的梯子：一点低频 | 金币、手钟的两声上行、一层比一级多的闪光。连击到几放第几级
                                         （scripts/fish.gd 的 LOOT_LADDER、main.gd 的 loot_step）：高的那个音沿五声音阶 D6 E6 F#6 A6 B6
                                         D7 E7 F#7 A7 B7，总响度从 -15 匀着走到 -10.5 分贝，第十级（连击满堂）加一记锣
  Upgrade_Loot ST                        低频 + 大鼓 | 上扬 → 一记亮的 → 一串钟 + 闪光
  Portal_Loot ST                         大鼓 + 锣 + 低频 | 气流上扬 → 传送 + 一串钟 + 一片水
有音高的都落在曲子的调（D 大调五声）上。

材料（都记在 recorded_samples.json 里，带校验值）：VCSL 的手钟、风铃、通鼓、框鼓、大鼓、锣（CC0）；Kenney 的界面音和木头敲（CC0）；
Freesound 上的风声、水、金币、闪光、上扬、太鼓（都是 CC0）；其余是合成的。每个声音怎么配的见下面十类的函数。
换一套的做法：换下面十类函数里的材料和 LEVELS 里的三个数；材料和加工链在 kit.py。
"""

import argparse
from pathlib import Path

import numpy as np
import soundfile as sf

import instruments as inst    # 仓库里给开场声音写的模型：水珠
import kit                    # 材料库和加工链
import recorded_samples as rec
import synth
from kit import (bands, chime, crack, fatten, finish, frames, hz, place, riser, run_of, sweep, take, tuned, whoomp, whoosh, chopped, shimmer, tsh)

SR = kit.SR
SR = kit.SR
ROOT = Path(__file__).resolve().parents[2]
SEED = 7300
# 每类多长（连混响的尾巴）。常响的几类要干脆：游戏里一个播放器一次只放一个，尾巴长了连着响会被下一次硬切断
LENGTH = {"click": 0.17, "hovera": 0.13, "hoverb": 0.18, "launch": 0.24, "land": 0.24, "spawn": 0.8, "fishland": 0.55, "loot": 0.7,
          "upgrade": 1.9, "portal": 2.6}
FADE = {"upgrade": 0.25, "portal": 0.3}
# 三摊各自最响的时候有多响：每一摊取"20 毫秒均方的峰值"。沉的写分贝，身体和亮的写比沉的低多少。
# 括号里是原来那一套的数（中位数）。沉的和身体的照原来的来；亮的给常响的几类加了 3 分贝（原来这几类 500 赫以上几乎没有）
LEVELS = {"click": (-10.0, -5.0, -17.4),      # 原来  -10.4  -5.0  -20.4
          "hovera": (-30.0, 5.1, -3.0),       # 原来  -31.0  +5.1   -3.8
          "hoverb": (-13.5, -12.0, -21.4),    # 原来  -13.8  -16.9  -24.4
          "launch": (-15.5, -5.4, -13.6),     # 原来  -15.7   -5.4  -16.6
          "land": (-15.5, -5.5, -13.5),       # 原来  -15.9   -5.5  -16.5
          "spawn": (-22.5, 5.0, 6.0),         # 原来  -23.0   +7.0   +5.0
          "fishland": (-25.5, -4.0, 5.0),     # 原来  -26.3   -4.7   +3.0
          "loot": (-23.5, -3.4, 2.5),         # 原来  -23.9   -3.4   +1.2
          "upgrade": (-30.0, 5.0, 20.7),      # 原来  -32.9   +3.3  +20.7
          "portal": (-21.0, -7.0, -1.0)}      # 原来  -22.4   -7.6   -3.1
# 采样峰值的上限（分贝）：免得和音乐叠起来削波（音乐自己的峰值是 -1.5）。试听文件里量过：这一套和两首曲子叠起来最高 -0.4 以内
CEILING = {"click": -1.5, "hovera": -8.0, "hoverb": -5.0, "launch": -4.0, "land": -4.0, "spawn": -3.4, "fishland": -4.6, "loot": -3.4,
           "upgrade": -2.8, "portal": -3.2}
SEND = {"click": 0.07, "hovera": 0.07, "hoverb": 0.07, "launch": 0.08, "land": 0.07, "spawn": 0.22, "fishland": 0.16, "loot": 0.22,
        "upgrade": 0.28, "portal": 0.32}
RT60 = {"click": 0.32, "hovera": 0.24, "hoverb": 0.32, "launch": 0.32, "land": 0.36, "spawn": 0.8, "fishland": 0.64, "loot": 0.8, "upgrade": 1.0, "portal": 1.2}

WOOD_LIGHT = ("impact_wood_light_000.ogg", "impact_wood_light_002.ogg", "impact_wood_light_004.ogg")
WOOD_MID = ("impact_wood_medium_000.ogg", "impact_wood_medium_002.ogg", "impact_wood_medium_004.ogg")
WOOD_HEAVY = ("impact_wood_heavy_000.ogg", "impact_wood_heavy_001.ogg", "impact_wood_heavy_004.ogg")
TICKS = ("tick_001.wav", "tick_002.wav", "tick_004.wav")
DRUMS = ("TomL_HitS_v2_rr1_Mid.wav", "tenor_mf_rr1.wav", "HDrumL_Hit_v2_rr2_Sum.wav", "TomH_HitS_v3_rr1_Mid.wav", "taiko",
         "TomL_HitS_v3_rr1_Mid.wav", "HDrumL_Hit_v3_rr2_Sum.wav", "floor", "BDrumNew_hit_v3_rr1_Sum.wav")
WINDCHIMES = ("windchimes_fastAsc1.wav", "windchimes_random.wav", "windchimes_asc1.wav", "windchimes_desc1.wav")
LAND_NOTES = (74, 76, 78, 81, 83)              # D5 E5 F#5 A5 B5
PORTAL_RUN = (74, 76, 78, 81, 83, 86, 88, 90)


# ================================================================ 零件

def air(name, seconds, start=0.0, semitones=0.0, lo=250.0, hi=7000.0):
    """一段录音只留"气"的部分"""
    return synth.normalize(synth.bandpass(take(name, semitones, seconds, start), lo, hi, 2))


def wet(name, seconds, start=0.0, semitones=0.0, lo=600.0, hi=11000.0):
    """水声：去掉低频的闷和最尖的部分"""
    return synth.normalize(synth.bandpass(take(name, semitones, seconds, start), lo, hi, 2))


def tail(name, seconds, semitones=0.0, lo=250.0, hi=8000.0):
    """一段录音的最后 seconds 秒（上扬到头的那种用）"""
    x, rate = kit.raw(name)
    return synth.normalize(synth.bandpass(take(name, semitones, seconds, len(x) / rate - seconds), lo, hi, 2))


def drum(name, seconds, tau, semitones=0.0):
    """一记真鼓，按包络收短"""
    return chopped(take(name, semitones, seconds + 0.1), seconds, tau, 0.0, min(0.05, seconds * 0.3))


def knock(name, seconds=0.07, semitones=0.0, tau=0.016, cutoff=1200.0):
    """木头的一敲，收短。它本来就是一千赫以下的声音，再陡着切掉上面的：不然敲的那一下会把"亮的"名额占掉"""
    return chopped(synth.lowpass(take(name, semitones, seconds + 0.05), cutoff, 3), seconds, tau, 0.0, min(0.03, seconds * 0.4))


def tick(name, seconds=0.03, semitones=0.0, tau=0.006):
    """脆的一下，收短"""
    return chopped(take(name, semitones, seconds + 0.05), seconds, tau, 0.0, min(0.02, seconds * 0.5))


def puff(g, seconds=0.06):
    """一小口"噗"：150–500 赫的窄带噪声（切得陡，上面不留）"""
    n = frames(seconds)
    return synth.normalize(synth.bandpass(synth.noise(n, g), 170.0, 470.0, 4)) * synth.env_decay(n, 0.016, 0.004)


def bell(name, note, seconds, tau, start=0.0, shift=0.0):
    """一段有音高的录音，调到 note 这个音高，按包络收短"""
    return chopped(tuned(name, note, seconds + 0.1, start, shift), seconds, tau, 0.001, min(0.1, seconds * 0.3))


# ================================================================ 定轻重

def hard_bands(x):
    """把一段声音硬分成三摊：150 赫以下 / 150–500 / 500 以上（和量的时候同一套分法）"""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    spec = np.fft.rfft(x)
    back = lambda m: np.fft.irfft(spec * m, n=len(x))
    return back(f < 150), back((f >= 150) & (f < 500)), back(f >= 500)


def peak20(x):
    """20 毫秒均方的峰值（分贝）"""
    n = min(frames(0.02), len(x))
    return kit.db(float(np.sqrt(np.convolve(x ** 2, np.ones(n) / n, mode="valid").max())))


def levels(x):
    """三摊各自的 20 毫秒均方的峰值（分贝）"""
    return np.array([peak20(v) for v in hard_bands(x)])


def nnls(a, b):
    """非负最小二乘（变量只有三个，把所有组合都试一遍：解出来都不是负的才算数，残差最小的胜出）。
    每一行先按目标归一，这样残差是相对的（差几分贝），不是绝对的"""
    scale = 1.0 / np.maximum(b, 1e-24)
    a, b = a * scale[:, None], b * scale
    best = (np.inf, np.zeros(a.shape[1]))
    for mask in range(1, 1 << a.shape[1]):
        free = [k for k in range(a.shape[1]) if mask >> k & 1]
        x = np.zeros(a.shape[1])
        x[free] = np.linalg.lstsq(a[:, free], b, rcond=None)[0]
        if (x[free] >= 0).all():
            loss = float(((a @ x - b) ** 2).sum())
            if loss < best[0]:
                best = (loss, x)
    return best[1]


def fit_buses(buses, want, rounds=3):
    """给几摊找出增益（分贝），让合起来以后三摊的峰值对到 want（分贝）。
    每摊在各频段里自己有多响是量出来的（摊 × 频段）；合起来各频段的能量是各摊相加——这是个线性的方程，增益都得是正的，
    用非负最小二乘解。各摊的峰值不是严格相加，所以对完量一下、把差值补回去再解"""
    own = np.array([[peak20(v) for v in hard_bands(b)] for b in buses])          # 摊 × 频段，分贝
    own[own < own.max(axis=0) - 40.0] = -240.0                                   # 比最有发言权的那摊低 40 分贝以上：当它没有
    goal, power = 10 ** (np.asarray(want, dtype=float) / 10), None
    for _ in range(rounds):
        power = np.maximum(nnls(10 ** (own.T / 10), goal), 1e-12)
        got = 10 ** (levels(sum(b * np.sqrt(p) for b, p in zip(buses, power))) / 10)
        goal = goal * np.maximum(10 ** (own.T / 10) @ power, 1e-24) / np.maximum(got, 1e-24)
    return 10 * np.log10(power)


def render(layers, kind, drive=1.0, delta=0.0, target=None):
    """把几层叠起来，三摊的轻重分别解出来，走加工链：解轻重 → 压肥 → 饱和 → 补回沉的响度 → 限幅。
    layers: [(从第几秒起, 这一层, 轻重, 分法)]，分法："all" 按频段拆到三摊；"sub"/"body"/"light" 整层算哪一摊就放哪一摊。
    target：这一条的三摊对到哪儿（不给就用 LEVELS 里这一类的）；delta：这一条的沉的比目标高多少分贝"""
    sub, body, light = [], [], []
    for at, x, gain, mode in layers:
        if mode == "all":
            for bus, part in zip((sub, body, light), bands(x)):
                bus.append((at, part, gain))
        else:
            {"sub": sub, "body": body, "light": light}[mode].append((at, x, gain))
    buses = [place(part) for part in (sub, body, light)]
    n = max(len(v) for v in buses)
    w, m, d = [np.concatenate([v, np.zeros(n - len(v))]) for v in buses]
    m, d = fatten(m), fatten(d)
    base = LEVELS[kind] if target is None else target
    want = base[0] + np.array([delta, base[1], base[2]])                          # 身体和亮的写成绝对响度
    w, m, d = (v * 10 ** (g / 20) for v, g in zip((w, m, d), fit_buses((w, m, d), want)))
    heavy, lite = w + m, d
    if drive != 1.0:                              # 饱和在整叠上做（更密）；亮的取"整叠饱和后减去沉和身体饱和后"的那部分，留着后面单独压
        c = drive * 0.8 / (np.abs(heavy + lite).max() + 1e-12)
        sat = lambda v: np.tanh(c * v) / (drive * 0.8)
        heavy, lite = sat(heavy), sat(heavy + lite) - sat(heavy)
    x = (heavy + lite) * 10 ** ((want[0] - levels(heavy + lite)[0]) / 20)      # 饱和会让沉的差一点：整叠补回去
    x = kit.limit(x, CEILING[kind])                                            # 最后限幅：尖峰别过采样峰值的上限
    return finish(x, LENGTH[kind], SEND[kind], RT60[kind], fade=FADE.get(kind, 0.04), ceiling=CEILING[kind])


# ================================================================ 十类

def click(i):
    """点击：低频嗡（59 赫兹，和原来一样）+ 木头轻敲 | 脆的一下。四个变体是四个高低"""
    g = np.random.default_rng(SEED + i)
    shift = (-1, 0, 1, 2)[i]
    layers = [(0.0, whoomp(hz(34 + shift), hz(34 + shift), 0.14, swell=0.012, tau=0.026, drive=1.6), 1.0, "all"),
              (0.0, knock(WOOD_LIGHT[i % 3], 0.06, shift + (0, 2, -1, 1)[i], 0.014), 1.0, "body"),
              (0.0, tick(TICKS[i % 3], 0.03, shift, 0.004), 0.5, "light"), (0.0, crack(g, 3000.0, 9000.0, 0.002), 0.3, "light")]
    return render(layers, "click", drive=1.3, delta=(-0.4, 0.0, 0.4, 0.0)[i])


def hovera(i):
    """悬停 A：轻"噗" + 一点气声 | 气声的小点"""
    g = np.random.default_rng(SEED + 100 + i)
    shift = (0, 2, -1)[i]
    layers = [(0.0, whoomp(hz(34 + shift), hz(34 + shift), 0.11, swell=0.012, tau=0.03, drive=1.3), 1.0, "all"),
              (0.0, puff(g), 1.0, "body"),
              (0.0, tick(TICKS[(i + 1) % 3], 0.035, shift + 12, 0.006), 0.7, "light"), (0.0, crack(g, 5000.0, 12000.0, 0.003), 0.3, "light")]
    return render(layers, "hovera", delta=(0.0, 0.4, -0.4)[i])


def hoverb(i):
    """悬停 B：低频嗡（59 赫兹，比 A 长、比 A 响）+ 软木一敲 | 一点点脆"""
    shift = (0, -1, 2)[i]
    layers = [(0.0, whoomp(hz(34 + shift), hz(34 + shift), 0.17, swell=0.02, tau=0.05, drive=1.5), 1.0, "all"),
              (0.0, knock(WOOD_MID[i % 3], 0.09, shift, 0.025), 1.0, "body"),
              (0.0, tick(TICKS[i % 3], 0.025, shift + 5, 0.004), 0.3, "light")]
    return render(layers, "hoverb", delta=(0.0, -0.4, 0.4)[i])


def launch(i):
    """起跳：低频从 47 滑到 158 赫兹（和原来一样）| 真的气流 + 布料一抖。九个变体：三种样子 × 三种高低"""
    g = np.random.default_rng(SEED + 300 + i)
    k, shift = i % 3, (-2, 0, 2)[i // 3]
    up = 2 ** (shift / 12)
    # 三种气流轮流用：短风（峰在 0.17 秒，往后错开让它落在 0.04 秒）、亮的一下（峰在 0.03 秒）、甩一下（峰在 0.09 秒）
    puff = (("whoosh_a", 0.36, 0.13), ("whoosh_b", 0.30, 0.0), ("whoosh_c", 0.30, 0.05), ("whoosh_a", 0.36, 0.10),
            ("whoosh_low", 0.30, 0.10), ("whoosh_b", 0.30, 0.0), ("whoosh_c", 0.30, 0.03), ("whoosh_a", 0.36, 0.15), ("whoosh_low", 0.34, 0.07))[i]
    layers = [(0.0, whoomp(47 * up, 158 * up, 0.16, glide=0.035, swell=(0.010, 0.006, 0.014)[k], tau=0.04, drive=1.7), 1.0, "all"),
              (0.0, knock(WOOD_LIGHT[i % 3], 0.05, shift + k, 0.012), (0.0, 1.0, 0.0)[k], "body"),
              (0.0, air(puff[0], puff[1], puff[2], shift), 1.0, "light"),
              (0.0, whoosh(g, (0.12, 0.09, 0.16)[k], 400 * up, (2400, 1800, 3000)[k] * up, 0.8, (0.012, 0.008, 0.02)[k]), (0.6, 0.3, 0.8)[k], "light"),
              (0.0, air("cloth", 0.14, 1.24, shift, 800.0, 9000.0), 0.22, "light"),
              (0.0, sweep((69, 74, 81)[k] + shift, 0.08, 0.025), (0.22, 0.0, 0.0)[k], "light")]
    return render(layers, "launch", drive=1.3, delta=(-0.3, 0.0, 0.3, -0.2, 0.2, -0.1, 0.3, -0.3, 0.0)[i])


def land(i):
    """落地：真鼓掉音高 + 木头一敲 + 低频往下沉（164 掉到 64 赫兹，和原来一样）| "嚓"。九个变体：九记鼓 × 三种高低"""
    g = np.random.default_rng(SEED + 400 + i)
    k, shift = i % 3, (-2, 0, 2)[i // 3]
    up = 2 ** (shift / 12)
    layers = [(0.0, drum(DRUMS[i], 0.2, 0.05, shift), 1.0, "all"),
              (0.0, whoomp(164 * up, 58 * up, 0.2, glide=0.028, swell=(0.012, 0.02, 0.008)[k], tau=0.05, drive=1.8), (0.9, 1.1, 0.7)[k], "all"),
              (0.0, knock((WOOD_HEAVY, WOOD_MID, WOOD_LIGHT)[k][(i // 3 + k) % 3], 0.07, shift, 0.014), (1.0, 0.7, 0.5)[k], "all"),
              (0.0, tsh(g, 0.06, 600.0, 5000.0, 0.012), 0.4, "light"),
              (0.0, air("cloth", 0.12, 1.24, shift, 800.0, 9000.0), 0.2, "light")]
    return render(layers, "land", drive=1.5, delta=(0.3, -0.2, 0.1, -0.3, 0.2, 0.0, 0.3, -0.3, 0.0)[i])


def spawn(i):
    """刷灯：一团低频的"晕" | 玻璃 + 闪光。三个变体是三个音高（A6 B6 F#6）"""
    g = np.random.default_rng(SEED + 500 + i)
    note = (93, 95, 90)[i]
    layers = [(0.0, whoomp(110.0, 70.0, 0.26, glide=0.08, swell=0.02, tau=0.07, drive=1.4), 1.0, "all"),
              (0.0, bell(("glass_002.wav", "glass_003.wav", "glass_006.wav")[i], note, 0.3, 0.12), 1.0, "light"),
              (0.0, shimmer(WINDCHIMES[i], 0.5, (0.0, 0.5, 1.2)[i], 0.2), 0.8, "light"),
              (0.02, air("sparkle", 0.5, 0.0, 0.0, 2000.0, 14000.0), 0.5, "light"),
              (0.0, crack(g, 4000.0, 12000.0, 0.003), 0.1, "light")]
    return render(layers, "spawn", drive=1.2, delta=(0.0, 0.4, -0.4)[i])


def fishland(i):
    """落在格子上：低频"噗通" | 水珠 + 水花。五个变体是五个音高"""
    g = np.random.default_rng(SEED + 600 + i)
    shift = (0, 2, -1, 1, -2)[i]
    up = 2 ** (shift / 12)
    splash = (("splash_puddle", 0.35, 0.0), ("splash_stick", 0.4, 0.0), ("splash_tiny", 0.4, 0.0), ("splash", 0.45, 0.08), ("splash_stick", 0.4, 0.02))[i]
    layers = [(0.0, whoomp(150 * up, 70 * up, 0.28, glide=0.05, swell=0.008, tau=0.07, drive=1.5), 1.0, "all"),
              (0.0, bell("drop", (86, 88, 83, 81, 86)[i], 0.2, 0.07), 1.0, "all"),
              (0.0, inst.plink(hz(LAND_NOTES[i]) * 0.52, hz(LAND_NOTES[i]), 0.3, g), (0.0, 0.0, 0.6, 0.0, 0.6)[i], "light"),
              (0.0, wet(splash[0], splash[1], splash[2], shift), 0.8, "light"), (0.0, crack(g, 3000.0, 12000.0, 0.003), 0.15, "light")]
    return render(layers, "fishland", drive=1.3, delta=(0.3, -0.2, 0.1, -0.3, 0.0)[i])


# 连击的梯子：收灯的音效有十级，连击到几就放第几级。每高一级，高的那个音沿五声音阶上一步（和曲子同一个调），
# 再给它添一点东西（材料，轻重）；越往上越亮、越厚。第十级是连击满堂
LADDER = ((86, ()),                                                        # D6  手钟
          (88, ()),                                                        # E6  手钟
          (90, (("glass_006.wav", 0.5),)),                                 # F#6 手钟加玻璃
          (93, (("bottle", 0.5),)),                                        # A6  手钟加一声瓶子的清响
          (95, (("glass_003.wav", 0.5),)),                                 # B6  手钟加玻璃
          (98, (("confirmation_003.wav", 0.7), ("glass_005.wav", 0.4))),   # D7
          (100, (("chime_single", 0.6),)),                                 # E7
          (102, (("chime_single", 0.6),)),                                 # F#7
          (105, (("bell", 0.6),)),                                         # A7
          (107, (("bell", 0.7), ("star", 0.6))))                          # B7  满堂：小铃加一片闪光，底下再加一记锣


def loot(i):
    """收灯，连击的梯子的第 i + 1 级：一点低频 | 金币、手钟的两声上行（高的那个音见 LADDER）、一层比一级多的闪光。第十级加一记锣"""
    step = i + 1
    g = np.random.default_rng(SEED + 700 + i)
    top = LADDER[i][0]
    rise = (step - 1) / 9.0                                                # 第一级是 0，第十级是 1
    layers = [(0.0, whoomp(120.0, 80.0, 0.3, glide=0.1, swell=0.01, tau=0.1, drive=1.4), 1.0, "all"),
              (0.0, bell("coin_a", 81, 0.3, 0.1), 1.0, "light"), (0.0, chime(81, 0.4, 0.15), 0.8, "light"),
              (0.06, chime(top, 0.6, 0.3), 0.9, "light"),
              (0.0, air("sparkle", 0.5, 0.0, 0.0, 2000.0, 14000.0), 0.2 + 0.7 * rise, "light"),
              (0.06, shimmer(WINDCHIMES[1], 0.4, 0.2, 0.14), 0.3 + 0.5 * rise, "light"),
              (0.0, crack(g, 3000.0, 11000.0, 0.003), 0.1, "light")]
    for name, gain in LADDER[i][1]:
        if name == "star":
            layers.append((0.1, air("star", 0.8, 0.0, 0.0, 1500.0, 14000.0), gain, "light"))
        else:
            layers.append((0.06, bell(name, top, 0.45, 0.18), gain, "light"))
    if step == len(LADDER):
        layers.append((0.0, chopped(take("gong_p.wav", 0.0, 0.8), 0.7, 0.3, 0.0, 0.15), 0.5, "all"))
    # 越往上越强，但有头：沉的从 -23.5 厚到 -20.5 分贝；亮的见 LADDER_BRIGHT。量下来十级的总响度从 -15 匀着走到 -10.5 分贝左右
    # （人耳修正后的峰值），第十级比第一级强四五分贝。第六级起音高过了两千赫，人耳对那段更敏感，所以那几级亮的要少给一点
    return render(layers, "loot", drive=1.2, delta=(-0.2, 0.2, -0.1, 0.3, 0.0, -0.2, 0.2, -0.1, 0.1, 0.0)[i],
                  target=(-23.5 + 3.0 * rise, -3.4, LADDER_BRIGHT[i]))


LADDER_BRIGHT = (2.5, 2.9, 3.3, 3.7, 4.1, 1.9, 3.8, 3.4, 4.7, 5.3)     # 每一级亮的比沉的高多少分贝


def upgrade(i=0):
    """吃到道具：上扬 → 低频 + 大鼓 | 一记亮的 → 一串钟 + 闪光"""
    g = np.random.default_rng(SEED + 800)
    layers = [(0.28, whoomp(140.0, 55.0, 0.5, glide=0.06, swell=0.015, tau=0.14, drive=2.0), 1.0, "all"),
              (0.28, drum("bassdrum_hit_f.wav", 0.6, 0.18), 0.8, "all"),
              (0.0, crack(g, 3000.0, 12000.0, 0.006, 0.12), 2.5, "light"), (0.0, air("sparkle", 0.5, 0.0, 0.0, 2000.0, 14000.0), 1.0, "light"),
              (0.0, bell("ding", 86, 0.3, 0.1), 0.6, "light"), (0.0, tail("riser", 0.3, 0.0, 400.0, 9000.0), 0.9, "light")]
    layers += [(at, x, gain, "light") for at, x, gain in run_of(chime, (74, 78, 81, 86, 90), 0.06, 0.4, 0.2, start=0.3, top_tau=0.6, gain=0.6, top_gain=0.8)]
    layers += [(0.3, air("star", 1.4, 0.0, 0.0, 1500.0, 14000.0), 1.0, "light"), (0.32, shimmer(WINDCHIMES[2], 1.3, 0.2, 0.45), 1.0, "light")]
    return render(layers, "upgrade", drive=1.4)


def portal(i=0):
    """进水车：大鼓 + 锣 + 低频 | 气流上扬 → 传送 + 一串钟 + 一片水"""
    g = np.random.default_rng(SEED + 900)
    layers = [(0.0, whoomp(90.0, 50.0, 0.42, glide=0.15, swell=0.12, tau=0.2, drive=1.6), 0.6, "all"),          # 先是一股低频的涌
              (0.35, chopped(take("gong_p.wav", 0.0, 2.1), 2.0, 0.9, 0.0, 0.3), 1.0, "all"),
              (0.35, bell("gong_low", 38, 1.6, 0.6), 0.9, "all"),                          # 低锣调到 D2
              (0.35, drum("bassdrum_hit_f.wav", 0.9, 0.25), 0.9, "all"), (0.35, drum("taiko", 0.3, 0.08), 0.6, "all"),
              (0.35, whoomp(120.0, 45.0, 0.7, glide=0.08, swell=0.02, tau=0.25, drive=2.2), 0.8, "all"),
              (0.0, riser(g, 0.4, 300.0, 5500.0), 0.8, "light"), (0.0, tail("riser", 0.4), 0.5, "light"), (0.0, air("whoosh_a", 0.36, 0.08), 0.25, "light")]
    layers += [(at, x, gain, "light") for at, x, gain in run_of(chime, PORTAL_RUN, 0.045, 0.45, 0.2, start=0.37, top_tau=0.7)]
    layers += [(0.35, air("warp", 0.6, 0.0, 0.0, 150.0, 9000.0), 0.4, "light"), (0.5, wet("splash", 0.6, 0.08), 0.6, "light"),
               (0.6, shimmer(WINDCHIMES[3], 1.0, 0.2, 0.35), 0.8, "light"), (0.35, air("sparkle", 0.5, 0.0, 0.0, 2000.0, 14000.0), 0.35, "light")]
    return render(layers, "portal", drive=1.3)


BUILDERS = {"click": ("Button_Click_%03d.wav", 4), "hovera": ("Button_Hover A_%03d.wav", 3), "hoverb": ("Button_Hover B_%03d.wav", 3),
            "launch": ("Jump_Launch_%03d.wav", 9), "land": ("Jump_Land_%03d.wav", 9), "spawn": ("Fish_Spawn Layer A_%03d.wav", 3),
            "fishland": ("Fish_Land_%03d.wav", 5), "loot": ("Fish_Loot_%03d.wav", 10), "upgrade": ("Upgrade_Loot ST.wav", 1),
            "portal": ("Portal_Loot ST.wav", 1)}
FOLDER = ROOT / "assets" / "audio" / "sfx"


def variants():
    """(文件名, 类别, 做出来的声音, 该有多长)"""
    out = []
    for kind, (pattern, count) in BUILDERS.items():
        fn = globals()[kind]
        out += [((pattern % (i + 1)) if "%03d" in pattern else pattern, kind, lambda fn=fn, i=i: fn(i), LENGTH[kind]) for i in range(count)]
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--output", type=Path, default=FOLDER, help="写到哪儿（默认就是游戏用的那个目录）")
    parser.add_argument("--samples", type=Path, default=rec.SAMPLES_DIR, help="采样在哪儿（默认 tools/audio/recordings/）")
    parser.add_argument("--fetch-samples", action="store_true", help="按清单取采样（下到 --samples 那儿），核对校验值")
    parser.add_argument("--check", action="store_true", help="只核对：重新生成，和 --output 里的 48 个比，差过最后两位就不算一样")
    args = parser.parse_args()
    rec.SAMPLES_DIR = args.samples
    if args.fetch_samples:
        rec.fetch(args.samples)
        print("采样取好了：%d 条，在 %s" % (len(rec.SOURCES), args.samples))
        return
    bad = 0
    for name, kind, make, seconds in variants():
        x = make()
        if len(x) != frames(seconds):
            raise AssertionError("%s 应该是 %.2f 秒，做出来是 %.3f 秒" % (name, seconds, len(x) / SR))
        if args.check:
            have, _ = sf.read(str(args.output / name), dtype="int16", always_2d=True)
            want = np.round(np.clip(x, -1, 1) * 32767).astype(np.int16).reshape(-1, 1)
            gap = int(np.abs(have.astype(np.int32) - want.astype(np.int32)).max()) if have.shape == want.shape else -1
            if not 0 <= gap <= 2:
                bad += 1
                print("%s：和 %s 里的不一样（最多差 %d）" % (name, args.output, gap))
            continue
        args.output.mkdir(parents=True, exist_ok=True)
        sf.write(str(args.output / name), np.clip(x, -1, 1), SR, subtype="PCM_16")
    if args.check:
        print("RESULT 音效：%s（重新生成的和 %s 里的 %d 个逐个比过）" % ("通过" if not bad else "没过，有 %d 个不一样" % bad, args.output, len(variants())))
        raise SystemExit(1 if bad else 0)
    print("写了 %d 个音效到 %s" % (len(variants()), args.output))


if __name__ == "__main__":
    main()
