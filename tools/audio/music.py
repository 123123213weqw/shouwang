"""生成游戏里循环播放的两首曲子：标题曲和关卡曲。中西结合——筝在前面（旋律和分解和弦），底下是真贝斯
（低音提琴的拨弦）和一套轻鼓。写 assets/audio/ 里原来的那两个文件名，场景和导入设置都不用动。
每次算出来一模一样。我听不见：轻重都是量出来的，下面写到每一处是怎么定的。

    python3 -m pip install soundfile                              # 读采样要多这一样（算开场声音的那几个脚本只用 numpy）
    python3 tools/audio/music.py --fetch-samples                  # 第一次：按清单取采样到 tools/audio/recordings/，逐个核对校验值
    python3 tools/audio/music.py                                  # 生成两首，覆盖 assets/audio/ 里的
    python3 tools/audio/music.py --no-drums --output builds/music # 不要鼓的版本，写到别处听着比
    python3 tools/audio/music.py --raw --output builds/music      # 不收尾（不提响度、不压峰），看各个声部的时侯用
    python3 tools/audio/music.py --check                          # 重新生成一遍，核对 assets/audio/ 里的两首是不是就这样

Freesound 的 CDN 在有的网络下不让下（403）：换一台机器取，把 recordings/ 整个目录拷过来也一样。
采样的出处和许可是同目录的 recorded_samples.json（全部 CC0）：筝、踩镲、边击来自 VCSL，贝斯、底鼓、锣来自 Freesound。

曲子是怎么排的：
  调和长度  D 大调。标题曲 132 拍/分、28 小节（50.9 秒）；关卡曲 84 拍/分、32 小节（91.4 秒）。头尾相接地循环
  和声      标题曲主段 D–Bm–G–A、弱段 Em7–G–Bm7–A7；关卡曲主段 Bm–G–D–A、弱段 Em7–Bm7–G–A。四小节一句，
            按 order 排；每小节的和弦写成 (低音, 和弦音…)
  筝        旋律是 TITLE_PHRASES / GAME_PHRASES 里的短句（拍: 音高，都收在 D 宫五声音阶上）：乐句的起音和正拍上的音
            用强力度的采样、重一点，其余用中力度；每个音多重见 REFERENCE。伴奏把和弦音分解开，一小节三到四下。
            两个声部都稍微落在拍子后面、带一点参差；混响只给筝
  贝斯      每小节 1 拍根音、中间一个五度、最后半拍一个走向下一个根音的经过音（D 大调音阶里挨着它的音）；弱段少弹一个音
  鼓        底鼓 1、3 拍，边击 2、4 拍，踩镲每半拍一下（正拍重、反拍轻），每四小节的最后半拍开一下镲，每段开头一声锣。
            弱段不要底鼓，踩镲改成每拍一下
  轻重      筝是基准。贝斯的响度比筝低 BASS_LU，峰值不超过筝；鼓按峰值排，各比筝的峰值低多少见 DRUMS
  收尾      整首的响度对到 LOUDNESS（和换掉的那两首一样响，音效的轻重就不用重新配），峰值的上限是 CEILING_DB，
            冒出上限的尖峰用带预读的限制器压回去（只有筝的起音偶尔冒出来的那几下）
"""

import argparse
from pathlib import Path

import numpy as np

import recorded_samples as rec
import synth

RATE = synth.SR
ROOT = Path(__file__).resolve().parents[2]
TITLE, GAME = "GameOff_Mus_02 MainTitle 143bpm Loop.wav", "GameOff_Mus_01 Loop.wav"     # 沿用原来的文件名（143 是原曲的速度）
BASS_LU = 3.0                          # 贝斯的响度比筝低多少 LU
# 鼓的各件比筝的峰值低多少分贝：底鼓 5，边击 9，锣 14，开镲 17，闭镲 18
DRUMS = {"kick": 5.0, "xstick": 9.0, "gong": 14.0, "hat_open": 17.0, "hat": 18.0}
BAND = ("bass", "kick", "xstick", "hat", "hat_open", "gong")
LOUDNESS = {"title": -16.3, "game": -19.0}      # 成品的响度：换掉的那两首用 ebur128 量出来就是这两个数
CEILING_DB = -1.5                                # 成品采样点的峰值不超过它（真峰值留了半分贝余量）
ROOM = 0.2                                       # 筝的混响：混响的功率是干声的这么多
DMAJOR = {2, 4, 6, 7, 9, 11, 1}                  # D 大调的音级（相对 C 的半音数）：D E F# G A B C#
# 每个音高的筝音多重（起音后 0.3 秒的均方根）。旋律和伴奏各音之间的轻重差就是这张表定的：低音略重、越高越轻。
# 当初是对着一套旧采样的每个音量出来的，量完定下来就不再依赖那套采样
REFERENCE = {50: 0.2022, 51: 0.1985, 52: 0.1947, 53: 0.2169, 54: 0.2129, 55: 0.2090, 56: 0.2051,
             57: 0.2010, 58: 0.1970, 59: 0.1932, 60: 0.1895, 61: 0.1858, 62: 0.1821, 63: 0.1783,
             64: 0.1747, 65: 0.1711, 66: 0.1676, 67: 0.1640, 68: 0.1603, 69: 0.1566, 70: 0.1526,
             71: 0.1487, 72: 0.1448, 73: 0.1409, 74: 0.1372, 75: 0.1335, 76: 0.1300, 77: 0.1266,
             78: 0.1233, 79: 0.1199, 80: 0.1167, 81: 0.1135, 82: 0.1103, 83: 0.1074, 84: 0.1045,
             85: 0.1017, 86: 0.0990}
# 四小节一句的旋律（拍: MIDI 音高）
TITLE_PHRASES = [
    [(0.5, 74), (1.25, 78), (2.0, 81), (2.75, 83)],
    [(0.0, 81), (0.75, 78), (2.25, 73), (3.25, 76)],
    [(0.0, 79), (1.5, 78), (2.0, 76), (3.0, 74)],
    [(0.5, 76), (1.25, 78), (2.25, 81), (3.25, 76)],
    [(0.0, 78), (0.75, 78), (1.5, 76), (2.0, 74), (3.25, 69)],
    [(0.5, 73), (1.5, 76), (2.5, 78), (3.25, 81)],
    [(0.0, 83), (1.0, 78), (2.5, 76), (3.25, 74)],
    [(0.0, 76), (1.75, 69), (2.75, 73), (3.5, 74)],
    [(0.75, 71), (1.5, 74), (2.75, 78)],
    [(0.5, 74), (2.0, 71), (3.25, 69)],
    [(0.0, 66), (1.75, 69), (2.5, 71)],
    [(1.0, 76), (2.0, 73)],
]
GAME_PHRASES = [
    [(0.5, 62), (1.25, 66), (2.0, 69)],
    [(0.75, 71), (2.5, 67)],
    [(0.0, 62), (1.75, 64), (2.5, 66)],
    [(1.5, 69)],
    [(0.5, 66), (1.25, 71), (2.75, 74)],
    [(0.5, 71), (2.25, 66)],
    [(0.75, 67), (1.75, 69), (3.0, 66)],
    [(0.25, 64), (1.75, 61)],
    [(1.0, 62), (2.75, 67)],
    [(0.5, 66)],
    [(1.5, 64), (2.75, 66)],
    [],
]
SCORES = {
    # bpm、小节数、主段和弱段的和弦、旋律、段落怎么排（0 主段 1 过渡段 2 弱段）、每一段旋律的轻重、伴奏落在哪几拍、底鼓落在哪几拍
    "title": dict(bpm=132, bars=28,
                  home=[(50, 62, 66, 69), (47, 61, 66, 69), (43, 62, 67, 71), (45, 61, 64, 69)],
                  bridge=[(52, 62, 67, 71), (43, 59, 64, 67), (47, 62, 66, 69), (45, 55, 61, 64)],
                  phrases=TITLE_PHRASES, order=(0, 1, 0, 2, 2, 1, 0), phrase_gain=(0.92, 1.00, 0.86, 0.76, 0.70, 1.03, 0.88),
                  backing=(0.5, 1.5, 2.75, 3.5), kick=(0.0, 2.5)),
    "game": dict(bpm=84, bars=32,
                 home=[(47, 61, 66, 69), (43, 62, 66, 71), (50, 62, 64, 69), (45, 61, 64, 69)],
                 bridge=[(52, 59, 62, 67), (47, 57, 62, 66), (43, 59, 64, 67), (45, 57, 64, 69)],
                 phrases=GAME_PHRASES, order=(0, 1, 0, 2, 2, 1, 0, 2), phrase_gain=(0.82, 0.97, 0.77, 0.69, 0.80, 0.96, 0.82, 0.64),
                 backing=(0.75, 1.75, 3.0), kick=(0.0, 2.0)),
}


# ================================================================ 小工具

def frames(seconds):
    return round(seconds * RATE)


def rms(signal):
    return float(np.sqrt(np.mean(np.square(signal, dtype=np.float64))) + 1e-12)


def db(value):
    return 20 * np.log10(value + 1e-12)


def add(destination, mono, second, gain=1.0, pan=0.0, loop=False):
    """把一段单声道的声音放在 second 秒处。pan 是左右位置（-1 到 1）。loop：越过曲子末尾的那一截接到开头去
    （曲子是循环的，余音不能在接缝上断掉）"""
    start = frames(second) % len(destination)
    left = np.cos((pan + 1) * np.pi / 4)
    right = np.sin((pan + 1) * np.pi / 4)
    count = min(len(mono), len(destination) - start)
    stereo = mono[:, None] * (gain * np.array([left, right]))
    destination[start:start + count] += stereo[:count]
    if loop and count < len(mono):
        destination[:len(mono) - count] += stereo[count:]


def loudness(signal):
    """一段立体声的响度（LUFS）。算法是 ITU-R BS.1770：先过两级人耳修正（高频略提、低频切除），每 100 毫秒
    量一次前 400 毫秒的功率，很轻的块不算，剩下的取平均。滤波在频率域里做。和 ffmpeg 的 ebur128 对过"""
    x = signal.astype(np.float64)
    z = np.exp(-2j * np.pi * np.fft.rfftfreq(len(x), 1 / RATE) / RATE)          # z 的 -1 次方沿着单位圆走一圈
    shelf = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z * z) / (1 - 1.69065929318241 * z + 0.73248077421585 * z * z)
    highpass = (1 - 2 * z + z * z) / (1 - 1.99004745483398 * z + 0.99007225036621 * z * z)
    y = np.fft.irfft(np.fft.rfft(x, axis=0) * (shelf * highpass)[:, None], n=len(x), axis=0)
    block, hop = frames(0.4), frames(0.1)
    power = np.cumsum(np.sum(y ** 2, axis=1))
    means = ((power[block:] - power[:-block]) / block)[::hop]         # 第 i 块从第 i 个 100 毫秒起
    level = -0.691 + 10 * np.log10(means + 1e-20)                     # 每一块的响度
    power = 10 ** (level / 10)
    heard = power[level > -70.0]                                      # 绝对门限：很轻的块不算
    heard = heard[heard > 0.1 * heard.mean()]                         # 相对门限：比其余的平均低 10 LU 以上的也不算
    return 10 * np.log10(heard.mean())


def limit(signal, ceiling_db):
    """把超过上限的尖峰压回去：增益提前几毫秒就开始往下走（预读），峰过了以后几十毫秒才慢慢回来。
    返回压过的信号，和最多压下去多少分贝"""
    ceiling = 10 ** (ceiling_db / 20)
    size = frames(0.001)                                   # 增益每 1 毫秒一个值
    blocks = len(signal) // size
    body = signal[:blocks * size]
    peak = np.abs(body).max(axis=1).reshape(blocks, size).max(axis=1)
    want = np.minimum(1.0, ceiling / np.maximum(peak, 1e-9))
    low = want.copy()                                      # 预读 5 毫秒：每一毫秒取它前后 5 毫秒里最低的
    for shift in range(1, 6):
        low[shift:] = np.minimum(low[shift:], want[:-shift])
        low[:-shift] = np.minimum(low[:-shift], want[shift:])
    gain = np.empty(blocks)                                # 要降的话立刻降，要回来的话每毫秒只回一点（80 毫秒的时间常数）
    current, step = 1.0, 1 - np.exp(-0.001 / 0.08)
    for i in range(blocks):
        current = low[i] if low[i] < current else current + (low[i] - current) * step
        gain[i] = current
    smooth = np.interp(np.arange(blocks * size), np.arange(blocks) * size + size / 2, gain)
    rest = np.clip(signal[blocks * size:] * gain[-1], -ceiling, ceiling)     # 末尾不够 1 毫秒的那几个点
    return np.concatenate([body * smooth[:, None], rest]), -db(float(gain.min()))


# ================================================================ 乐器

def zither(note, duration, loud=False):
    """筝的一个音：强力度（loud）或中力度的采样，离这个音最近的那一条，变调过来。轻重按 REFERENCE"""
    sound = rec.sound("tranh_f" if loud else "tranh", duration, note=note, release=min(0.22, duration * 0.3))
    return sound * (REFERENCE[note] / rms(sound[:frames(0.3)]))


def bass(note, duration):
    """低音提琴的一个音：在普通拨弦和止音两套里挑离它最近的采样（最多偏 3 个半音）"""
    family, source = min(((family, source) for family in ("bass_normal", "bass_stop") for source in rec.FAMILIES[family]),
                         key=lambda pair: abs(pair[1]["note"] - note))
    return rec.sound(family, duration, note=note, release=min(0.12, duration * 0.3))


def approach(current, following):
    """走向下一个根音的经过音：D 大调音阶里挨在它下面的那个音；太低了，或者就是现在的根音，就用挨在它上面的"""
    below = following - 1
    while below % 12 not in DMAJOR:
        below -= 1
    if below < 36 or below == current:
        above = following + 1
        while above % 12 not in DMAJOR:
            above += 1
        return above
    return below


IR = None


def wet(track, level):
    """筝的混响：一条合成的响应（2.6 秒，越到后面越暗，前面几道左右交错的早反射），按曲子的长度首尾相接——
    末尾那一截混响绕回开头，循环的接缝上不断。220 赫兹以下不往混响里送"""
    global IR
    if IR is None:
        n, t = frames(2.6), np.arange(frames(2.6)) / RATE
        rng = np.random.default_rng(20261129)
        common, side = rng.standard_normal(n), rng.standard_normal(n)
        ir = np.zeros((n + frames(0.02), 2))
        alpha = np.exp(-2 * np.pi * (6000.0 * 0.2 ** (t / 2.6)) / RATE)     # 一阶低通，截止从 6 千赫降到 1.2 千赫
        decay = np.exp(-6.91 * t / 2.6)
        for column, sign in ((0, 1), (1, -1)):
            noise, out, y = 0.72 * common + sign * 0.69 * side, np.empty(n), 0.0
            for i in range(n):
                y += (1 - alpha[i]) * (noise[i] - y)
                out[i] = y
            ir[frames(0.02):, column] = out * decay
        for at, gain, column in ((0.011, 0.6, 0), (0.017, -0.45, 1), (0.023, 0.38, 0),
                                 (0.031, -0.30, 1), (0.043, 0.24, 0), (0.059, -0.18, 1)):
            ir[frames(at), column] += gain
        IR = ir / np.sqrt(np.sum(ir ** 2, axis=0))
    n = len(track)
    size = 1 << int(np.ceil(np.log2(n + len(IR))))
    freqs = np.fft.rfftfreq(size, 1 / RATE)
    highpass = (freqs / 220.0) ** 2 / (1 + (freqs / 220.0) ** 2)
    tail = np.fft.irfft(np.fft.rfft(track, n=size, axis=0) * highpass[:, None]
                        * np.fft.rfft(IR, n=size, axis=0), n=size, axis=0).astype(np.float32)
    tail[:len(IR)] += tail[n:n + len(IR)]                 # 循环末尾那一截，加到开头上
    tail = tail[:n]
    return tail * np.sqrt(level * np.mean(track ** 2) / (np.mean(tail ** 2) + 1e-12))


# ================================================================ 一首曲子

def render(which, drums=True):
    """把一首曲子的各个声部各排成一轨（还没定轻重）：返回 {"zither", "bass", "kick", …}，每个是 点数 × 2 的数组"""
    s = SCORES[which]
    title = which == "title"
    beat = 60 / s["bpm"]
    shape = (frames(beat * 4 * s["bars"]), 2)
    zither_track, echoes = np.zeros(shape, np.float32), np.zeros(shape, np.float32)
    band = {name: np.zeros(shape, np.float32) for name in BAND}
    hand = np.random.default_rng(5501 if title else 5502)     # 筝的人性化
    pocket = np.random.default_rng(9101 if title else 9102)   # 节奏组的
    bars = []
    for bar in range(s["bars"]):
        group, chord_index = divmod(bar, 4)
        quiet = s["order"][group] == 2
        chord = (s["bridge"] if quiet else s["home"])[chord_index]
        bars.append(dict(start=beat * 4 * bar, quiet=quiet, chord=chord, gain=s["phrase_gain"][group],
                         phrase=s["phrases"][s["order"][group] * 4 + chord_index],
                         root=chord[0] - 12 if chord[0] > 45 else chord[0]))   # 贝斯的根音：比和弦里写的低一个八度，G、A 不动
    for bar, item in enumerate(bars):
        quiet, start, chord = item["quiet"], item["start"], item["chord"]
        _, *voicing = chord
        # ---- 筝：伴奏（和弦音分解开）
        backing = (0.75, 2.5) if quiet else s["backing"]
        for step, position in enumerate(backing):
            note = voicing[(step + divmod(bar, 4)[0]) % len(voicing)]
            add(zither_track, zither(note, 1.3 if quiet else 0.64), start + position * beat + hand.normal(0.0, 0.004),
                (0.078 if title else 0.064) * 10 ** (hand.normal(0.0, 0.6) / 20), -0.24 if step % 2 == 0 else 0.25, loop=True)
        # ---- 筝：旋律。整句稍微落在拍子后面；乐句的起音重一点、收音轻一点，正拍上的音重一点
        for k, (position, note) in enumerate(item["phrase"]):
            last = k == len(item["phrase"]) - 1
            when = start + position * beat + hand.normal(0.012, 0.009)
            shape_db = (1.5 if k == 0 else 0.0) + (-1.5 if last else 0.0) + (0.8 if position == int(position) else 0.0) + hand.normal(0.0, 0.7)
            gain = 0.19 * item["gain"] * 10 ** (shape_db / 20)
            lead = zither(rec.pentatonic(note, 2), 1.8 if last else 1.3, k == 0 or position == int(position))
            add(zither_track, lead, when, gain, 0.06, loop=True)
            add(echoes, lead, when, gain * 0.045 / 0.19, -0.38, loop=True)
        # ---- 贝斯
        root = item["root"]
        following = bars[(bar + 1) % len(bars)]["root"]
        fifth = root + 7 if root + 7 <= 52 else root - 5
        if quiet:
            line = ((0.0, root, 2.6), (2.5, fifth, 1.0))
        elif title:
            line = ((0.0, root, 1.4), (1.5, fifth, 0.7), (2.0, root, 1.2), (3.5, approach(root, following), 0.6))
        else:
            line = ((0.0, root, 2.2), (2.5, fifth, 0.9), (3.5, approach(root, following), 0.6))
        for position, note, length in line:                 # (第几拍, 音, 响几拍)
            add(band["bass"], bass(note, length * beat), start + position * beat + pocket.normal(0.0, 0.005),
                0.8 if position == 0.0 else 0.6, 0.0, loop=True)
        # ---- 鼓
        if not drums:
            continue
        for position in () if quiet else s["kick"]:
            add(band["kick"], rec.sound("kick", 0.4, release=0.03), start + position * beat + pocket.normal(0.0, 0.003),
                10 ** (pocket.normal(0.0, 0.8) / 20), 0.0, loop=True)
        for position in (1.0, 3.0):
            add(band["xstick"], rec.sound("xstick", 0.3, take=bar, release=0.02), start + position * beat + pocket.normal(0.008, 0.006),
                (0.8 if quiet else 1.0) * 10 ** (pocket.normal(0.0, 1.0) / 20), 0.08, loop=True)
        for step, position in enumerate([float(p) for p in range(4)] if quiet else [p / 2 for p in range(8)]):
            when = start + position * beat + pocket.normal(0.0, 0.006)
            if not quiet and bar % 4 == 3 and position == 3.5:        # 每四小节的最后半拍：开一下镲
                add(band["hat_open"], rec.sound("hat_open", 1.2, release=0.15), when, 1.0, -0.22, loop=True)
                continue
            on_beat = position == int(position)
            add(band["hat"], rec.sound("hat", 0.3, take=step % 2, release=0.02), when,
                (0.8 if quiet else 1.0) * (1.0 if on_beat else 0.62) * 10 ** (pocket.normal(0.0, 1.2) / 20), -0.2, loop=True)
        if not quiet and bar % 4 == 0:                                # 每段开头一声锣
            add(band["gong"], rec.sound("gong", 2.6, cutoff=4200, release=0.5), start + 0.01, 1.0, 0.05, loop=True)

    zither_track += np.roll(echoes, frames(beat * 0.75), axis=0)                       # 两次延迟回声，也绕回开头
    zither_track += np.roll(echoes[:, ::-1], frames(beat * 1.5), axis=0) * 0.45
    band["zither"] = zither_track + wet(zither_track, ROOM)             # 混响只给筝：贝斯和鼓干一点才紧凑
    return band


def balance(stems):
    """按量出来的数定各声部的轻重（见文件开头的"轻重"）。空的轨提 0 分贝。返回每个声部提了多少分贝"""
    gains = {name: 0.0 for name in stems}
    zither_peak = float(np.abs(stems["zither"]).max())
    if np.abs(stems["bass"]).max() > 0:
        gains["bass"] = loudness(stems["zither"]) - BASS_LU - loudness(stems["bass"])
        gains["bass"] = min(gains["bass"], db(zither_peak * 10 ** (-1 / 20)) - db(float(np.abs(stems["bass"]).max())))
    for name, below in DRUMS.items():
        if np.abs(stems[name]).max() > 0:
            gains[name] = db(zither_peak * 10 ** (-below / 20)) - db(float(np.abs(stems[name]).max()))
    return gains


def master(track, target):
    """整首的响度对到 target LUFS，峰值不超过 CEILING_DB。返回成品、一共提了多少分贝、限制器最多压了多少分贝"""
    gain_db = target - loudness(track)
    for _ in range(8):
        # 每一圈都在原来的信号上重新提、重新压（不能在上一圈的成品上再提，那样会越滚越大）
        out, reduced = limit(track * 10 ** (gain_db / 20), CEILING_DB)
        left = target - loudness(out)                      # 压峰会少吃掉一点响度：补回去再量，直到对上
        if abs(left) < 0.01:
            break
        gain_db += left
    if abs(left) >= 0.05 or float(np.abs(out).max()) > 10 ** (CEILING_DB / 20) * (1 + 1e-6):
        raise RuntimeError("收尾没收好：响度差 %.2f LU，峰值 %.2f dBFS" % (left, db(float(np.abs(out).max()))))
    return out, gain_db, reduced


def build(which, drums=True, raw=False):
    """一首曲子从头到尾：排各个声部 → 定轻重 → 混到一起 → 收尾。返回成品、各个声部提了多少分贝、
    收尾时整首提了多少分贝、限制器最多压了多少分贝"""
    stems = render(which, drums)
    gains = balance(stems)
    for name, value in gains.items():
        if name != "zither":
            stems[name] *= 10 ** (value / 20)
    track = stems["zither"] + sum(stems[name] for name in BAND)
    if which == "game":                                    # 关卡曲：高频略收一点，和原来那首一样柔和
        softened = (2 * track + np.roll(track, 3, axis=0) + np.roll(track, -3, axis=0)) * 0.25
        track = 0.52 * track + 0.48 * softened
    track = track - track.mean(axis=0)
    raised, reduced = 0.0, 0.0
    if not raw:
        track, raised, reduced = master(track, LOUDNESS[which])
    return track, {name: value for name, value in gains.items() if name != "zither"}, raised, reduced


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--output", type=Path, default=ROOT / "assets" / "audio", help="写到哪儿（默认就是游戏用的那个目录）")
    parser.add_argument("--samples", type=Path, default=rec.SAMPLES_DIR, help="采样在哪儿（默认 tools/audio/recordings/）")
    parser.add_argument("--fetch-samples", action="store_true", help="按清单取采样（下到 --samples 那儿），核对校验值")
    parser.add_argument("--no-drums", action="store_true", help="不要鼓，只要筝和贝斯")
    parser.add_argument("--raw", action="store_true", help="不收尾：不提响度、不压峰")
    parser.add_argument("--check", action="store_true", help="只核对：重新生成，和 --output 里的两首比，差过最后两位就不算一样")
    args = parser.parse_args()
    rec.SAMPLES_DIR = args.samples
    if args.fetch_samples:
        rec.fetch(args.samples)
        print("采样取好了：%d 条，在 %s" % (len(rec.SOURCES), args.samples))
        return
    for which, name in (("title", TITLE), ("game", GAME)):
        track, gains, raised, reduced = build(which, not args.no_drums, args.raw)
        path = args.output / name
        if args.check:
            import soundfile as sf
            have, _ = sf.read(str(path), dtype="int16", always_2d=True)
            want = np.round(np.clip(track, -1, 1) * 32767).astype(np.int16)
            gap = int(np.abs(have.astype(np.int32) - want.astype(np.int32)).max()) if have.shape == want.shape else -1
            print("%-5s：%s（最多差 %d）" % (which, "和 %s 里的一样" % args.output if 0 <= gap <= 2 else "和 %s 里的不一样！" % args.output, gap))
            if not 0 <= gap <= 2:
                raise SystemExit(1)
            continue
        args.output.mkdir(parents=True, exist_ok=True)
        synth.write_wav(str(path), track.T)
        print("%-5s %.1f 秒  响度 %.1f LUFS  采样点峰值 %.1f dBFS%s" % (
            which, len(track) / RATE, loudness(track), db(float(np.abs(track).max())),
            "" if args.raw else "（要 %.1f；整首提了 %+.1f 分贝，限制器最多压了 %.1f 分贝）" % (LOUDNESS[which], raised, reduced)))
        if not args.check:
            print("      各声部提了多少分贝：" + "，".join("%s %+.1f" % (name, value) for name, value in gains.items()))


if __name__ == "__main__":
    main()
