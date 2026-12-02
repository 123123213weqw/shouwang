"""界面试验稿（scripts/uis/lab/）用的四个小声音。都用 synth.py 里的噪声、包络、滤波算出来：48 千赫、16 位、单声道
（和别的小音效一个规格）。响度是人耳计权后的峰值（同 sfx.py 那一套量法），对着现成的按钮声（Button_Click）定：
  Ui_Paper_Loop.wav  卷轴走动时的纸声：一秒多一圈、首尾接得上（游戏里循环放，声音大小跟着卷轴走得多快）
  Ui_Brush.wav       朱笔绕着一项画圈：一笔带过去的"唰"
  Ui_Stamp.wav       印章砸在纸上：一声闷响，加一下纸响
  Ui_Unroll.wav      卷帘换页：一截绢抖开
用法（本机，要 numpy）: uv run --with numpy python tools/audio/ui_lab_sfx.py
写完报一遍每一条的响度、峰值、长短；样本峰值过 -1 分贝的（会削波）报出来，退出码就不是 0"""
import sys
import wave
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import synth  # noqa: E402

SR = synth.SR
TAU = 2.0 * np.pi
SFX = HERE.parents[1] / "assets" / "audio" / "sfx"
OUT = SFX / "ui_lab"


# ================================================================ 读写、量

def read_mono(path):
    with wave.open(str(path), "rb") as w:
        assert w.getsampwidth() == 2 and w.getframerate() == SR and w.getnchannels() == 1, path
        return np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float64) / 32768.0


def write_mono(path, x):
    q = np.clip(x, -1.0, 1.0)
    one = np.random.default_rng(99).random(len(q))
    two = np.random.default_rng(100).random(len(q))
    dither = (one - two) / 32768.0                      # 写之前加一点抖动：安静的地方不发颗粒
    pcm = np.round((q + dither) * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def loudness(x):
    """人耳计权后 2 毫秒平滑的包络峰值（分贝）。同 sfx.py 里校准用的那一个"""
    z = np.exp(-2j * np.pi * np.fft.rfftfreq(len(x), 1 / SR) / SR)
    shelf = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z * z) / (1 - 1.69065929318241 * z + 0.732480774215854 * z * z)
    high = (1 - 2 * z + z * z) / (1 - 1.99004745483398 * z + 0.99007225036621 * z * z)
    y = np.fft.irfft(np.fft.rfft(x) * (shelf * high), n=len(x))
    n = int(0.002 * SR)
    return 20.0 * np.log10(np.sqrt(np.convolve(y ** 2, np.ones(n) / n, mode="same")).max() + 1e-12)


def peak_db(x):
    return 20.0 * np.log10(np.abs(x).max() + 1e-12)


def fit(x, want):
    """把响度对到 want（分贝）。响度是线性的，乘一回就行"""
    return x * 10.0 ** ((want - loudness(x)) / 20.0)


# ================================================================ 做声音

def bp(lo, hi, order=2):
    return lambda f: 1.0 / np.sqrt(1.0 + (lo / f) ** (2 * order)) / np.sqrt(1.0 + (f / hi) ** (2 * order))


def circular(n, gain_of_freq, g):
    """一段首尾接得上的带通噪声：在频率域里直接乘滤波器的响应（整段当一圈看，所以接得上）"""
    f = np.fft.rfftfreq(n, 1.0 / SR)
    f[0] = f[1]
    return np.fft.irfft(np.fft.rfft(g.standard_normal(n)) * gain_of_freq(f), n)


def paper_loop(g):
    n = synth.samples(1.3)
    t = np.arange(n) / n                                  # 0 到 1 正好一圈
    hiss = circular(n, bp(1200.0, 8500.0), g)             # 纸面蹭过去的"沙沙"
    grain = circular(n, bp(300.0, 1800.0), g)             # 纸里粗一点的颗粒
    # 时强时弱。起伏都是整圈数得完的，所以循环接得上
    swell = 0.62 + 0.20 * np.sin(TAU * 2.0 * t + 0.4) * np.sin(TAU * 5.0 * t) + 0.18 * np.sin(TAU * 9.0 * t + 1.1)
    scrape = 0.72 + 0.28 * np.sin(TAU * 23.0 * t + 0.3) * np.sin(TAU * 37.0 * t + 2.0)     # 一道一道擦过去的细纹
    return hiss * swell * scrape + grain * 0.5 * (0.6 + 0.4 * np.sin(TAU * 3.0 * t + 2.2))


def brush(g):
    dur = 0.26
    n = synth.samples(dur)
    # 一笔带过去：噪声的中心从 6500 滑到 2200（笔锋离开纸面）
    x = synth.swept_noise(dur, lambda t: 6500.0 * (2200.0 / 6500.0) ** (t / dur), 1.1, g)
    return synth.fade(x * synth.env_ar(n, 0.014, 0.23, 2.2), 0.002, 0.02)


def stamp(g):
    dur = 0.5
    n = synth.samples(dur)
    t = synth.time_axis(dur)
    f = 165.0 * (72.0 / 165.0) ** np.minimum(t / 0.07, 1.0)        # 闷响的音高从 165 掉到 72
    thump = np.sin(TAU * np.cumsum(f) / SR) * synth.env_decay(n, 0.10, 0.0015)
    table = np.sin(TAU * 225.0 * t) * synth.env_decay(n, 0.035, 0.001)            # 桌面跟着响一下
    slap = synth.lowpass(synth.highpass(synth.noise(n, g), 400.0), 3600.0) * synth.env_decay(n, 0.018, 0.0008)
    return synth.fade(thump + 0.45 * table + 0.9 * slap, 0.001, 0.03)


def unroll(g):
    dur = 0.75
    n = synth.samples(dur)
    t = synth.time_axis(dur)
    body = synth.bandpass(synth.noise(n, g), 600.0, 5200.0)
    cloth = synth.lowpass(synth.noise(n, g), 900.0) * 1.6
    flutter = 0.5 + 0.5 * np.sin(TAU * (26.0 * t - 9.0 * t * t)) ** 2            # 绢抖起来，越到后头越松
    whump = synth.lowpass(synth.noise(n, g), 200.0) * synth.env_decay(n, 0.09, 0.004) * 2.5
    return synth.fade((body + cloth) * flutter * synth.env_ar(n, 0.035, 0.55, 1.5) + whump, 0.002, 0.04)


def loop_gap(x):
    """循环那一圈接缝上跳了多少（接得上的话和纸声自己的起伏差不多大）"""
    edge = abs(x[0] - x[-1])
    typical = np.abs(np.diff(x)).max()
    return edge, typical


MAKERS = {"Ui_Paper_Loop": (paper_loop, -9.0), "Ui_Brush": (brush, -4.0), "Ui_Stamp": (stamp, 1.0), "Ui_Unroll": (unroll, -1.5)}
# 第二个数是比按钮声（Button_Click 的响度取平均）高（正）低（负）几分贝


def main():
    click = np.mean([loudness(read_mono(p)) for p in sorted(SFX.glob("Button_Click_00*.wav"))])
    print("按钮声的响度：%.1f 分贝" % click)
    OUT.mkdir(parents=True, exist_ok=True)
    bad = 0
    for name, (make, rel) in MAKERS.items():
        g = np.random.default_rng(hash((name, 7411)) % (2 ** 32))
        x = fit(synth.normalize(make(g)), click + rel)
        path = OUT / (name + ".wav")
        write_mono(path, x)
        y = read_mono(path)
        loud, peak = loudness(y), peak_db(y)
        note = ""
        if name == "Ui_Paper_Loop":
            note = "　接缝上跳 %.3f（纸声里相邻两下最大跳 %.3f）" % loop_gap(y)
        print("%-15s 响度 %6.1f（想要 %5.1f）　峰值 %6.1f　长 %.2f 秒　%s 字节%s" % (
            name + ".wav", loud, click + rel, peak, len(y) / SR, path.stat().st_size, note))
        if peak > -1.0 or abs(loud - (click + rel)) > 0.3:
            bad += 1
    if bad:
        print("有 %d 条没对上" % bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
