"""生成游戏里的 43 个音效，写到 assets/audio/sfx/（文件名不变，场景和导入设置都不用动）。"暖木"这一套：
每个声音分三层——起音（软木的轻点）、主体（马林巴的一个音）、带混响的尾音；有音高的全部落在曲子的调（D 大调五声）上，
所以怎么随机都和音乐不打架；比"琉璃"那一类低一个八度，圆、近。每次算出来一模一样。
我听不见：轻重、频段、音高都是量出来的（见下面各个常数的说明）。

    python3 tools/audio/music.py --fetch-samples                  # 采样和音乐共用一份（第一次先取，见 music.py）
    python3 tools/audio/sfx.py                                    # 生成 43 个，覆盖 assets/audio/sfx/ 里的
    python3 tools/audio/sfx.py --check                            # 重新生成一遍，核对 assets/audio/sfx/ 里的是不是就这样

九类（文件名的前缀）：
  Button_Click ×4、Button_Hover A/B ×3   马林巴的一个音加一点轻点；悬停更轻、更短、更高
  Jump_Launch ×9                        一段上行的气流（三种高低 × 三种样子），加一个很轻的马林巴音
  Jump_Land ×9                          马林巴的一个音加轻点，底下垫一点闷响。主体要在听得见的频段里：掌机的小喇叭放不出低频
  Fish_Spawn Layer A ×3                 一对音（灯刷出来）
  Fish_Land ×5                          轻轻落定的一声
  Fish_Loot ×5                          两声上行，高的那个音五个变体轮流换（都在五声音阶里）
  Upgrade_Loot ST、Portal_Loot ST       一串上行加一串风铃；进水车先有一段上扬的气声
换一套的做法：主体换个乐器（recorded_samples.json 里按音高录的那几套），或者改下面九类的函数。
"""

import argparse
import hashlib
import io
from pathlib import Path

import numpy as np
import soundfile as sf

import instruments as inst    # 仓库里给开场声音写的模型：闷响、气声、一挥手、上扬的气声
import recorded_samples as rec
import synth                  # 同上：噪声、包络、滤波、混响

SR = synth.SR
ROOT = Path(__file__).resolve().parents[2]
FOLDER = ROOT / "assets" / "audio" / "sfx"
# 轻重：带人耳修正的峰值（满刻度 0 分贝；关卡曲大约是 -2.5）。按"多常响"排：每一步都响的起跳、落地最轻，越少见的越隆重。
# 旧的那一套按这个量是：刷灯 0、吃道具 +3、点击 -4、收灯 -5、跳跃 -11、悬停 -12 到 -18
LEVEL = {"Button_Click": -10.0, "Button_Hover": -19.0, "Jump_Launch": -16.0, "Jump_Land": -14.0, "Fish_Spawn Layer A": -16.0,
         "Fish_Land": -16.0, "Fish_Loot": -9.0, "Upgrade_Loot ST": -7.0, "Portal_Loot ST": -8.0}
# 每个文件多长（连混响的尾巴）。常响的那几类要干脆：游戏里一个播放器一次只放一个，连着响的时候太长的尾巴会被下一次硬切断
LENGTH = {"Button_Click": 0.45, "Button_Hover": 0.35, "Jump_Launch": 0.5, "Jump_Land": 0.55, "Fish_Spawn Layer A": 1.0, "Fish_Land": 0.9,
          "Fish_Loot": 1.7, "Upgrade_Loot ST": 2.2, "Portal_Loot ST": 2.6}
# 混响：夜里水面上那种开阔、偏暗的空间（响应是 synth.make_ir 合成的）。SEND 是混响和干声的均方根之比。
# 混响的时间随每一类的长短走：最长 RT60，尾音短的（点击、悬停）按它该有多长的一半多一点
ROOM = dict(rt60=0.5, brightness=2400.0, predelay=0.01, share=0.55)
SEND = {"click": 0.28, "hover": 0.28, "jump": 0.25, "land": 0.3, "fish": 0.35, "loot": 0.45, "big": 0.55}
TICK = (1100.0, 3000.0, 0.003)          # 起音那一小点：带通噪声的下限、上限、衰减（秒）
TAU = dict(click=0.09, hover=0.045, note=0.22)     # 主体的衰减（秒）
WHOOSH = (380.0, 1400.0)                # 起跳那段气流的中心频率从哪儿扫到哪儿
THUMP = (260.0, 140.0)                  # 落地垫底的闷响：频率从哪儿掉到哪儿
LAND_NOTES = (71, 74, 78)               # 落地的主体音：B4 D5 F#5
OCTAVE = -12                            # 界面音比"琉璃"那一类低一个八度
CLICK_NOTES = (86, 88, 90, 93)          # D6 E6 F#6 A6
HOVER_NOTES = (93, 95, 88, 90, 93, 95)  # A6 B6 E6 F#6 A6 B6
LOOT_TOPS = (86, 88, 90, 93, 95)        # D6 E6 F#6 A6 B6
PENTATONIC = (62, 66, 69, 71, 74, 76, 78, 81, 83)      # D 大调五声：D4 … B5
PORTAL_RUN = (62, 66, 69, 71, 74, 78, 81, 83)            # 进水车那一串：D4 F#4 A4 B4 D5 F#5 A5 B5
# 马林巴每一条录音的实际音高（MIDI，小数），是逐个量出来的：VCSL 的文件名标的比实际低一个八度，不能抄
MARIMBA = {"Marimba_hit_Outrigger_F3_soft_01.wav": 64.71, "Marimba_hit_Outrigger_C4_med_01.wav": 72.05,
           "Marimba_hit_Outrigger_G4_med_01.wav": 78.98, "Marimba_hit_Outrigger_B4_med_01.wav": 83.00}
WINDCHIMES = ("windchimes_asc1.wav", "windchimes_desc1.wav")      # 风铃：上行、下行
SEED = 1100                             # 每一类的随机数发生器从 SEED、SEED + 1000、SEED + 2000 … 起，互不牵连


def hz(note):
    return 440.0 * 2 ** ((note - 69) / 12.0)


_frames = lambda seconds: synth.samples(seconds)


# ================================================================ 零件

_cache = {}


def take(name, semitones=0.0, seconds=0.2, start=0.0):
    """一段录音：从起音后 start 秒起取 seconds 秒，变调多少个半音（改播放速度），重采样到 48 千赫，峰值归一。
    录音放在 recorded_samples.json 里（校验值对得上才用）"""
    if name not in _cache:
        raw = (rec.SAMPLES_DIR / name).read_bytes()
        source = next(row for row in rec.SOURCES if row["file"] == name)
        if hashlib.sha256(raw).hexdigest() != source["sha256"]:
            raise ValueError("录音和清单上的校验值对不上：%s" % name)
        x, rate = sf.read(io.BytesIO(raw), dtype="float32", always_2d=True)
        x = x.mean(axis=1).astype(np.float64)
        peak = np.abs(x).max()
        _cache[name] = (x[int(np.argmax(np.abs(x) > peak * 0.02)):] / peak, rate)
    x, rate = _cache[name]
    step = rate * 2 ** (semitones / 12) / SR
    if step > 1.0:                                    # 变高就是读得快：先把高频抹掉一点，免得折回来
        width = int(np.ceil(step))
        x = np.convolve(x, np.ones(width) / width, mode="same")
    return np.interp(start * rate + np.arange(_frames(seconds)) * step, np.arange(len(x)), x, right=0.0)


def marimba(note, seconds, start=0.0):
    """马林巴的一个音：离它最近的那条录音，变调到这个音（最多偏三四个半音）"""
    file, pitch = min(MARIMBA.items(), key=lambda row: abs(row[1] - note))
    return take(file, note - pitch, seconds, start)


def chopped(x, seconds, tau, attack=0.0015, tail=0.03):
    """把一段声音按包络收短：attack 秒起来，按 tau 衰减，最后 tail 秒淡出"""
    out, m = np.zeros(_frames(seconds)), min(_frames(seconds), len(x))
    t = np.arange(m) / SR
    env = np.minimum(1.0, t / max(attack, 1e-5)) * np.exp(-t / tau)
    k = min(_frames(tail), m)
    env[m - k:] *= np.linspace(1.0, 0.0, k)
    out[:m] = x[:m] * env
    return out


def body(note, seconds, tau):
    """主体：马林巴的一个音"""
    return chopped(marimba(note, seconds + 0.1), seconds, tau * 0.6, 0.001, min(0.05, seconds * 0.3))


def tick(lo, hi, tau, g):
    """起音那一小点：一小段带通噪声"""
    n = _frames(0.03)
    return synth.bandpass(synth.noise(n, g), lo, hi, 1) * synth.env_decay(n, tau, 0.0004)


def whoosh(dur, f0, f1, g, width, peak):
    """一段气流：中心频率从 f0 扫到 f1，先起后落"""
    s = synth.swept_noise(dur, lambda t: f0 * (f1 / f0) ** (t / dur), width, g)
    return synth.normalize(s * synth.env_ar(len(s), dur * peak, dur * (1 - peak), 1.5))


def shimmer(file, seconds, start, tau, g):
    """风铃的一小段"""
    return chopped(take(file, 0, seconds + 0.1, start), seconds, tau, 0.004, 0.08)


_IRS = {}


def reverb(x, send, rt60):
    """加一层混响（混响 rt60 秒）。send 是混响和干声的均方根之比"""
    if rt60 not in _IRS:
        _IRS[rt60] = synth.make_ir(rt60, ROOM["predelay"], np.random.default_rng(7), ROOM["brightness"])
    n, m = len(x), len(x) + _frames(rt60 * 1.3)
    wet = 0.5 * (synth._conv(x, _IRS[rt60][0]) + synth._conv(x, _IRS[rt60][1]))
    if len(wet) < m:                                  # 混响比轨短的话补上空白，长的话截掉
        wet = np.concatenate([wet, np.zeros(m - len(wet))])
    wet = wet[:m]
    out = np.zeros(m)
    out[:n] = x
    level = np.sqrt(np.mean(x[:n] ** 2)) / (np.sqrt(np.mean(wet ** 2)) + 1e-12)
    return out + send * level * wet


def k_weighted(x):
    """响度计用的那两级人耳修正（高频略提、低频切除）：低频不算数，接近人耳觉得的轻重"""
    z = np.exp(-2j * np.pi * np.fft.rfftfreq(len(x), 1 / SR) / SR)
    shelf = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z * z) / (1 - 1.69065929318241 * z + 0.73248077421585 * z * z)
    high = (1 - 2 * z + z * z) / (1 - 1.99004745483398 * z + 0.99007225036621 * z * z)
    return np.fft.irfft(np.fft.rfft(x) * (shelf * high), n=len(x))


def place(parts):
    """把几层叠起来：[(从第几秒起, 这一层, 轻重)]，轨的长度按最长的那一层算"""
    out = np.zeros(max(_frames(at) + len(layer) for at, layer, _ in parts))
    for at, layer, gain in parts:
        out[_frames(at):_frames(at) + len(layer)] += layer * gain
    return out


def finish(x, kind, send):
    """开头极短地淡入 → 加混响 → 按这一类该有多长收尾 → 对到要的轻重"""
    x = x.copy()
    x[:_frames(0.0008)] *= np.linspace(0.0, 1.0, _frames(0.0008))          # 噪声做的层第一个点不是零：不从零起会有一声极轻的咔
    x = reverb(x, send, min(ROOM["rt60"], LENGTH[kind] * ROOM["share"]))
    n, fade = _frames(LENGTH[kind]), _frames(0.08)
    x = x[:n].copy() if len(x) >= n else np.concatenate([x, np.zeros(n - len(x))])
    x[n - fade:] *= np.cos(np.linspace(0.0, np.pi / 2, fade)) ** 2
    return x * 10 ** (LEVEL[kind] / 20) / (float(np.abs(k_weighted(x)).max()) + 1e-12)


# ================================================================ 九类

def click(i):
    g = np.random.default_rng(SEED + i)
    note = CLICK_NOTES[i] + OCTAVE
    parts = [(0.0, body(note, 0.3, TAU["click"]), 1.0), (0.0, tick(*TICK, g), 0.45)]
    return finish(place(parts), "Button_Click", SEND["click"])


def hover(i):
    g = np.random.default_rng(SEED + 1000 + i)
    note = HOVER_NOTES[i] + OCTAVE
    parts = [(0.0, body(note, 0.16, TAU["hover"]), 1.0), (0.0, tick(TICK[0] * 1.2, TICK[1], TICK[2] * 0.8, g), 0.22)]
    return finish(place(parts), "Button_Hover", SEND["hover"])


def launch(i):
    """起跳。九个变体：三种高低 × 三种样子"""
    g = np.random.default_rng(SEED + 2000 + i)
    k, shift = i % 3, (-2, 0, 2)[i // 3]
    scale = 2 ** (shift / 12)
    parts = [(0.0, whoosh(0.22, WHOOSH[0] * scale, WHOOSH[1] * scale, g, (0.7, 0.9, 1.1)[k], (0.3, 0.4, 0.5)[k]), 1.0)]
    parts.append((0.03, body((66, 69, 74)[k], 0.25, 0.1), 0.35))
    return finish(place(parts), "Jump_Launch", SEND["jump"])


def land(i):
    """落地。九个变体：三种高低 × 三种样子。主体得在听得见的频段里：掌机的小喇叭放不出低频，低频一多，落地在它上面就没了"""
    g = np.random.default_rng(SEED + 3000 + i)
    k, shift = i % 3, (-2, 0, 2)[i // 3]
    scale = 2 ** (shift / 12)
    parts = [(0.0, inst.thump(THUMP[0] * scale, THUMP[1] * scale, 0.22, g), (0.3, 0.35, 0.25)[k]),      # 闷响只垫底
             (0.0, tick(TICK[0] * 0.6, TICK[1] * 0.7, 0.003, g), (0.6, 0.45, 0.75)[k]),
             (0.0, body(LAND_NOTES[k], 0.3, 0.09), 1.0)]
    return finish(place(parts), "Jump_Land", SEND["land"])


def spawn(i):
    """灯刷出来：一对音"""
    g = np.random.default_rng(SEED + 4000 + i)
    pairs = ((74, 81), (78, 83), (76, 81))
    parts = [(0.0, synth.normalize(inst.swish(0.22, 500.0, 1600.0, g)), 0.3)]
    parts += [(at, body(note, 0.5, 0.26), gain) for note, at, gain in zip(pairs[i], (0.0, 0.07), (0.8, 1.0))]
    return finish(place(parts), "Fish_Spawn Layer A", SEND["fish"])


def fish_land(i):
    """落在格子上：轻轻落定的一声"""
    g = np.random.default_rng(SEED + 5000 + i)
    note = PENTATONIC[(2, 3, 4, 6, 7)[i]]
    parts = [(0.0, body(note, 0.5, TAU["note"]), 1.0), (0.0, tick(TICK[0] * 0.7, TICK[1] * 0.8, 0.003, g), 0.4),
             (0.0, inst.thump(THUMP[0], THUMP[1], 0.25, g), 0.2)]
    return finish(place(parts), "Fish_Land", SEND["fish"])


def loot(i):
    """收灯：两声上行，高的那个音五个变体轮流换"""
    g = np.random.default_rng(SEED + 6000 + i)
    top = LOOT_TOPS[i] + OCTAVE
    parts = [(0.0, body((66, 69, 71, 74, 78)[i], 0.7, 0.4), 0.8), (0.08, body(top, 1.0, 0.55), 1.0), (0.0, tick(*TICK, g), 0.25)]
    return finish(place(parts), "Fish_Loot", SEND["loot"])


def upgrade():
    """吃到道具：五个音上行，加一串风铃"""
    g = np.random.default_rng(SEED + 7000)
    notes = (62, 66, 69, 74, 78)
    parts = [(0.075 * k, body(note, 0.5 if k < 4 else 1.1, 0.3 if k < 4 else 0.6), 0.75 if k < 4 else 1.0) for k, note in enumerate(notes)]
    parts.append((0.3, shimmer(WINDCHIMES[0], 0.8, 0.2, 0.3, g), 0.5))
    parts.append((0.0, tick(*TICK, g), 0.3))
    return finish(place(parts), "Upgrade_Loot ST", SEND["big"])


def portal():
    """进水车：少见的，最隆重。一段上扬的气声，八个音从低到高，一声闷响，再一串下行的风铃"""
    g = np.random.default_rng(SEED + 8000)
    rise = synth.normalize(inst.riser(0.32, 300.0, 5000.0, g) * synth.env_ar(_frames(0.32), 0.08, 0.1, 1.5))
    parts = [(0.0, rise, 0.6)] + [(0.2 + 0.045 * k, body(note, 0.6 if k < 7 else 1.3, 0.25 if k < 7 else 0.6), 0.6 if k < 7 else 1.0)
                                 for k, note in enumerate(PORTAL_RUN)]
    parts += [(0.2, inst.thump(THUMP[0], THUMP[1], 0.4, g), 0.45), (0.42, shimmer(WINDCHIMES[1], 1.0, 0.2, 0.35, g), 0.55)]
    return finish(place(parts), "Portal_Loot ST", SEND["big"])


def variants():
    """(文件名, 这一类, 做出来的声音)"""
    out = [("Button_Click_%03d.wav" % (i + 1), "Button_Click", lambda i=i: click(i)) for i in range(4)]
    out += [("Button_Hover %s_%03d.wav" % ("AB"[i // 3], i % 3 + 1), "Button_Hover", lambda i=i: hover(i)) for i in range(6)]
    out += [("Jump_Launch_%03d.wav" % (i + 1), "Jump_Launch", lambda i=i: launch(i)) for i in range(9)]
    out += [("Jump_Land_%03d.wav" % (i + 1), "Jump_Land", lambda i=i: land(i)) for i in range(9)]
    out += [("Fish_Spawn Layer A_%03d.wav" % (i + 1), "Fish_Spawn Layer A", lambda i=i: spawn(i)) for i in range(3)]
    out += [("Fish_Land_%03d.wav" % (i + 1), "Fish_Land", lambda i=i: fish_land(i)) for i in range(5)]
    out += [("Fish_Loot_%03d.wav" % (i + 1), "Fish_Loot", lambda i=i: loot(i)) for i in range(5)]
    out += [("Portal_Loot ST.wav", "Portal_Loot ST", portal), ("Upgrade_Loot ST.wav", "Upgrade_Loot ST", upgrade)]
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--output", type=Path, default=FOLDER, help="写到哪儿（默认就是游戏用的那个目录）")
    parser.add_argument("--samples", type=Path, default=rec.SAMPLES_DIR, help="采样在哪儿（默认 tools/audio/recordings/）")
    parser.add_argument("--check", action="store_true", help="只核对：重新生成，和 --output 里的 43 个比，差过最后两位就不算一样")
    args = parser.parse_args()
    rec.SAMPLES_DIR = args.samples
    bad = 0
    for name, _, make in variants():
        x = make()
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
