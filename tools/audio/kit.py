"""音效的材料库和加工链（给 sfx.py 用）。
材料库：sfx.py 的配方里按名字要一段录音，这里按清单（recorded_samples.json）从 recordings/ 里取，校验值对得上才用。
取的时候转成单声道、从起音开始、变调（重采样）、48 千赫。有音高的材料第一次用到时量一次音高，调到要的音高就是变调多少个半音。
加工链：按频段把一层分成三摊（沉、身体、亮）、压肥（削掉过尖的峰）、限幅（尖峰不过采样峰值的上限）、混响、收尾。
我听不见，这里的轻重都是量出来的，量法写在各个函数旁边。"""

import hashlib
import io

import numpy as np
import soundfile as sf

import instruments as inst    # 仓库里给开场声音写的模型：水珠、上扬的气声
import recorded_samples as rec
import synth                  # 同上：噪声、包络、滤波、混响

SR = synth.SR
frames = synth.samples
# 配方里用的名字 → 清单里的文件。库（VCSL）、Kenney 的两套沿用原来的文件名；Freesound 上的按它是什么起的名（后面是编号）
NAMES = {"whoosh_a": "whoosh-short-789840.mp3", "whoosh_b": "woosh-582896.mp3", "whoosh_c": "swish-877976.mp3",
         "whoosh_low": "whoosh-mid-449996.mp3", "cloth": "cloth-19291.mp3", "taiko": "taiko-486140.mp3", "floor": "floor-810347.mp3",
         "drop": "drop-273870.mp3", "splash_puddle": "puddle-841834.mp3", "splash_stick": "stick-554595.mp3",
         "splash_tiny": "tiny-splash-321490.mp3", "splash": "splash-398032.mp3", "coin_a": "coin-a-347174.mp3",
         "coin_b": "coin-b-608433.mp3", "coin_c": "coin-c-538146.mp3", "coin_d": "coin-d-876168.mp3",
         "sparkle": "sparkle-511485.mp3", "star": "star-462096.mp3", "riser": "riser-685256.mp3",
         "gong_low": "gong-low-879271.mp3", "ding": "ding-515643.mp3", "warp": "warp-735062.mp3",
         "bottle": "bottle-521332.mp3", "bell": "bell-553214.mp3", "chime_single": "chime-449947.mp3"}
NOTES = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]


def hz(note):
    return 440.0 * 2 ** ((note - 69) / 12.0)


def midi(frequency):
    return 69 + 12 * np.log2(frequency / 440.0)


def name_of(note):
    return NOTES[int(round(note)) % 12] + str(int(round(note)) // 12 - 1)


def db(value):
    return 20 * np.log10(np.abs(value) + 1e-12)


# ================================================================ 材料库

_cache = {}


def raw(name):
    """读进来：单声道、去掉开头和结尾的空白、峰值归一。返回 (信号, 采样率)。校验值和清单对不上就不肯用"""
    file = NAMES.get(name, name)
    if file not in _cache:
        data = (rec.SAMPLES_DIR / file).read_bytes()
        source = next((row for row in rec.SOURCES if row["file"] == file), None)
        if source is None:
            raise ValueError("清单里没有这条录音：%s" % file)
        if hashlib.sha256(data).hexdigest() != source["sha256"]:
            raise ValueError("录音和清单上的校验值对不上：%s" % file)
        x, rate = sf.read(io.BytesIO(data), dtype="float64", always_2d=True)
        x = x.mean(axis=1)
        x = x - x.mean()
        loud = np.flatnonzero(np.abs(x) > np.abs(x).max() * 0.02)
        _cache[file] = (x[int(loud[0]):int(loud[-1]) + 1] / (np.abs(x).max() + 1e-12), rate)
    return _cache[file]


def resample(x, ratio):
    """变长度 ratio 倍（在频率域里做，不会叠出假的高频，也不会把高频磨掉）"""
    if abs(ratio - 1.0) < 1e-9:
        return x.copy()
    n = len(x) + 1024                                   # 末尾补一段空白，免得绕回到开头
    m = max(16, int(round(n * ratio)))
    return np.fft.irfft(np.fft.rfft(x, n), m)[:int(round(len(x) * ratio))] * (m / n)


def take(name, semitones=0.0, seconds=None, start=0.0):
    """一段录音：从起音后 start 秒起取 seconds 秒（不给就取到头），变调多少个半音"""
    x, rate = raw(name)
    out = resample(x, SR / (rate * 2 ** (semitones / 12.0)))
    out = out[frames(start):]
    return out if seconds is None else out[:frames(seconds)]


_pitches = {}


def pitch(name):
    """量出来的音高（MIDI，带小数）。基频取"能把最强的那些谱线解释成整数倍的最低一根"；解释不通就取最强的那根"""
    file = NAMES.get(name, name)
    if file not in _pitches:
        x, rate = raw(name)
        x = resample(x, SR / rate)[:frames(1.2)]
        onset = int(np.argmax(np.abs(x) > 0.02))
        env = np.sqrt(np.convolve(x[onset:] ** 2, np.ones(960) / 960, mode="same"))
        loud = np.where(env > env.max() * 0.3)[0]
        seg = x[onset:onset + min(len(x) - onset, int(loud[-1]) + frames(0.06))]
        n = 1 << 18
        power = np.abs(np.fft.rfft((seg - seg.mean()) * np.hanning(len(seg)), n)) ** 2
        freqs = np.fft.rfftfreq(n, 1 / SR)
        peaks = np.where((power[1:-1] > power[:-2]) & (power[1:-1] >= power[2:]))[0] + 1
        peaks = peaks[(freqs[peaks] > 55) & (power[peaks] > power.max() * 0.004)]
        top = peaks[np.argsort(power[peaks])[::-1][:12]]
        best, score = None, 0.0
        for k in sorted(top, key=lambda k: freqs[k]):
            ratio = freqs[top] / freqs[k]
            hit = np.mean(np.abs(ratio - np.round(ratio)) < 0.035)
            if hit > score + 1e-9:
                best, score = k, hit
        strong = top[np.argmax(power[top])]
        _pitches[file] = midi(freqs[best] if best is not None and score >= 0.6 else freqs[strong])
    return _pitches[file]


def tuned(name, note, seconds=None, start=0.0, shift=0.0):
    """一段录音调到 note 这个音高（再整体移 shift 个半音）"""
    return take(name, note - pitch(name) + shift, seconds, start)


# ================================================================ 合成的零件

def crack(g, lo=2000.0, hi=8000.0, tau=0.004, seconds=0.03):
    """起音那一下"咔"：一小段带通噪声，0.3 毫秒起来"""
    n = frames(seconds)
    return synth.bandpass(synth.noise(n, g), lo, hi, 1) * synth.env_decay(n, tau, 0.0003)


def tsh(g, seconds=0.05, lo=700.0, hi=5000.0, tau=0.012):
    """一小片噪声（落地后面那一下"嚓"）"""
    n = frames(seconds)
    return synth.bandpass(synth.noise(n, g), lo, hi, 1) * synth.env_decay(n, tau, 0.0005)


def whoomp(f0, f1, seconds, glide=0.03, swell=0.012, tau=0.04, drive=1.6):
    """低频的"嗡"：音高从 f0 滑到 f1 的正弦，swell 秒鼓起来，按 tau 衰减。
    加一点饱和带出二、三次谐波——小喇叭放不出几十赫兹，靠谐波才听得见这声沉的"""
    n = frames(seconds)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / glide)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * (1.0 - np.exp(-t / max(swell, 1e-4))) * np.exp(-t / tau)
    return synth.normalize(np.tanh(drive * s) / np.tanh(drive))


def whoosh(g, dur, f0, f1, width=0.8, attack=0.012, shape=2.0):
    """气流：带通噪声，中心频率从 f0 滑到 f1；attack 秒内到最响"""
    s = synth.normalize(synth.swept_noise(dur, lambda t: f0 * (f1 / f0) ** (t / dur), width, g))
    return s * synth.env_ar(len(s), frames(attack), len(s) - frames(attack), shape)


def riser(g, dur, f0, f1):
    """上扬的一段气声"""
    s = synth.normalize(inst.riser(dur, f0, f1, g))
    return s * synth.env_ar(len(s), frames(dur * 0.2), frames(dur * 0.2), 1.5)


def sweep(note, seconds=0.11, tau=0.045, octaves=1.0):
    """往上滑 octaves 个八度的一声"""
    n = frames(seconds)
    t = np.arange(n) / SR
    f = hz(note) * 2 ** (octaves * np.minimum(t / (seconds * 0.7), 1.0))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau) * (1.0 - np.exp(-t / 0.002))


def chopped(x, seconds, tau, attack=0.0015, tail=0.03):
    """把一段声音按包络收短：attack 秒起来，按 tau 衰减，最后 tail 秒淡出"""
    out, m = np.zeros(frames(seconds)), min(frames(seconds), len(x))
    t = np.arange(m) / SR
    env = np.minimum(1.0, t / max(attack, 1e-5)) * np.exp(-t / tau)
    k = min(frames(tail), m)
    env[m - k:] *= np.linspace(1.0, 0.0, k)
    out[:m] = x[:m] * env
    return out


CHIME = {"sus_D4_r01_main.wav": 74.00, "sus_F#4_r01_main.wav": 78.05, "sus_A4_r01_main.wav": 81.02, "sus_C5_r01_main.wav": 84.01,
         "sus_D5_r01_main.wav": 85.96, "sus_E5_r01_main.wav": 88.01, "sus_F#5_r01_main.wav": 89.99, "sus_A#5_r01_main.wav": 94.03,
         "sus_C6_r01_main.wav": 95.98}        # 手钟每一条录音的实际音高，是逐个量出来的（VCSL 的文件名标的比实际低一个八度）


def chime(note, seconds, tau):
    """手钟的一个音：离它最近的那条录音，变调到这个音"""
    file, base = min(CHIME.items(), key=lambda row: abs(row[1] - note))
    return chopped(take(file, note - base, seconds + 0.1), seconds, tau, 0.0015, min(0.08, seconds * 0.3))


def shimmer(file, seconds, start, tau, semitones=0.0):
    """风铃的一小段"""
    return chopped(take(file, semitones, seconds + 0.1, start), seconds, tau, 0.004, min(0.12, seconds * 0.3))


def run_of(fn, notes, step, seconds, tau, start=0.0, top_tau=None, gain=0.7, top_gain=1.0):
    """一串音：notes 里每个音隔 step 秒起。最后一个音可以响得久一点、重一点"""
    last = len(notes) - 1
    return [(start + step * k, fn(note, seconds, tau if k < last or top_tau is None else top_tau), gain if k < last else top_gain)
            for k, note in enumerate(notes)]


# ================================================================ 加工链

def place(parts):
    """把几层叠起来：[(从第几秒起, 这一层, 轻重)]，轨的长度按最长的那一层算"""
    if not parts:
        return np.zeros(1)
    out = np.zeros(max(frames(at) + len(layer) for at, layer, _ in parts))
    for at, layer, gain in parts:
        out[frames(at):frames(at) + len(layer)] += layer * gain
    return out


def _step(freqs, center, width=0.045):
    """频率域里的陡台阶：center 以下接近 0，以上接近 1；离开 center 半个八度就到 99% 以上"""
    return 1.0 / (1.0 + (np.maximum(center, 1.0) / np.maximum(freqs, 1.0)) ** (1.0 / width))


def bands(x, lo=140.0, hi=500.0):
    """把一层声音按频段分成三摊：lo 赫以下是"沉"，lo 到 hi 是"身体"，hi 以上是"亮"。
    三个加起来就是原来那一层（一点不多一点不少），所以分开调完轻重再合回去不会有染色"""
    n = len(x)
    if n < 16:
        return x.copy(), np.zeros(n), np.zeros(n)
    f = np.fft.rfftfreq(n, 1 / SR)
    up = _step(f, lo)
    across = _step(f, hi)
    spec = np.fft.rfft(x)
    back = lambda g: np.fft.irfft(spec * g, n=n)
    return back(1.0 - up), back(up * (1.0 - across)), back(up * across)


def fatten(x, crest=9.0):
    """把一摊压肥：尖峰软削到"比它自己的 20 毫秒均方的峰值高 crest 分贝"以内，小信号不动。
    木头那一敲、脆的那一下峰值比均方高十几二十分贝，不压的话总峰值会顶着采样峰值的上限，把沉的挤小"""
    n = min(frames(0.02), len(x))
    top = np.sqrt(np.convolve(x ** 2, np.ones(n) / n, mode="valid").max())
    theta = top * 10 ** (crest / 20)
    return theta * np.tanh(x / theta) if np.abs(x).max() > theta else x


def limit(x, ceiling_db, lookahead=0.004, release=0.08):
    """限幅：只把超过 ceiling（分贝）的尖峰压下去，别的地方原样不动。往前看 lookahead 秒，压下去以后按 release 秒放回来"""
    ceiling = 10 ** (ceiling_db / 20)
    n, k = len(x), frames(lookahead)
    need = np.minimum(1.0, ceiling / np.maximum(np.abs(x), 1e-12))
    held = np.lib.stride_tricks.sliding_window_view(np.concatenate([need, np.ones(k)]), k).min(axis=1)     # 每个点：它后面 k 个点里最要压的
    gain = np.empty(n)
    current, step = 1.0, 1.0 - np.exp(-1.0 / (release * SR))
    for i in range(n):                       # 放回来：每一步最多回升这么多
        current = min(held[i], current + (1.0 - current) * step)
        gain[i] = current
    smooth = max(1, frames(0.0005))
    return x * np.convolve(gain, np.ones(smooth) / smooth, mode="same")


_IRS = {}


def reverb(x, send, rt60, brightness=3600.0, predelay=0.012):
    """加一点混响（响应是 synth.make_ir 合成的）。干声响度不变，混响按 send 加"""
    key = (rt60, brightness, predelay)
    if key not in _IRS:
        _IRS[key] = synth.make_ir(rt60, predelay, np.random.default_rng(7), brightness)
    n, m = len(x), len(x) + frames(rt60 * 1.3)
    wet = 0.5 * (synth._conv(x, _IRS[key][0]) + synth._conv(x, _IRS[key][1]))
    wet = np.concatenate([wet, np.zeros(max(0, m - len(wet)))])[:m]
    out = np.zeros(m)
    out[:n] = x
    level = np.sqrt(np.mean(x ** 2)) / (np.sqrt(np.mean(wet ** 2)) + 1e-12)
    return out + send * level * wet


def finish(x, seconds, send, rt60, brightness=3600.0, highpass=24.0, fade=0.04, ceiling=-1.0):
    """收尾：去掉最底下的隆隆声 → 开头极短地淡入 → 加混响 → 按该有的长度收尾（最后 fade 秒淡出）→ 采样峰值不过 ceiling（分贝）"""
    x = synth.highpass(x, highpass, 2)
    x = x.copy()
    k = frames(0.0004)
    x[:k] *= np.linspace(0.0, 1.0, k)
    x = reverb(x, send, min(rt60, seconds * 0.6), brightness)
    n = frames(seconds)
    x = x[:n].copy() if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])
    f = min(frames(fade), n)
    x[n - f:] *= np.cos(np.linspace(0.0, np.pi / 2, f)) ** 2
    top = db(np.abs(x).max())
    return x if top <= ceiling else x * 10 ** ((ceiling - top) / 20)
