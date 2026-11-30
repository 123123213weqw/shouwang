"""实录采样的取用：按清单下载、读进来、按音高挑最接近的那一条、变调到要的音高。给音乐用（tools/audio/music.py）。
取法和变调的做法沿用 btlqql 在 PR #5 里的同名文件，去掉了那儿给音效和开场用的部分。

清单是同目录的 recorded_samples.json：每条采样从哪儿下（url）、下来以后核对校验值（sha256）、是哪一类（family）、
录的是哪个音（note，量出来的小数；没有音高的不写）、取录音里的哪一段（start、end）、谁录的、什么许可。
采样本身不进仓库，放在 recordings/ 里（tools/audio/music.py --fetch-samples 会按清单取）。"""

from collections import defaultdict
from functools import lru_cache
import hashlib
import json
from pathlib import Path
import urllib.request

import numpy as np

RATE = 48000
MANIFEST = Path(__file__).with_suffix(".json")
SOURCES = json.loads(MANIFEST.read_text(encoding="utf-8"))["samples"]
SAMPLES_DIR = Path(__file__).parent / "recordings"     # 采样放在哪儿；想放别的地方改这里
FAMILIES = defaultdict(list)
for source in SOURCES:
    FAMILIES[source["family"]].append(source)


def fetch(directory):
    """把清单上的采样都下到 directory 里；已经有了、校验值对得上的就不重下"""
    directory.mkdir(parents=True, exist_ok=True)
    for source in SOURCES:
        target = directory / source["file"]
        if target.is_file() and hashlib.sha256(target.read_bytes()).hexdigest() == source["sha256"]:
            continue
        with urllib.request.urlopen(source["url"], timeout=90) as remote:
            raw = remote.read()
        if hashlib.sha256(raw).hexdigest() != source["sha256"]:
            raise ValueError(f"Source changed: {source['url']}")
        target.write_bytes(raw)


def count(duration):
    return round(duration * RATE)


def pentatonic(note, tonic):
    """挨着 note 最近的五声音阶里的音（宫音是 tonic）"""
    scale = (0, 2, 4, 7, 9)
    return min(range(round(note) - 2, round(note) + 3),
               key=lambda option: (0 if (option - tonic) % 12 in scale else 1, abs(option - note)))


def fade(signal, attack=0.004, release=0.035):
    front = min(count(attack), len(signal) // 2)
    back = min(count(release), len(signal) // 2)
    if front:
        signal[:front] *= np.sin(np.linspace(0, np.pi / 2, front)) ** 2
    if back:
        signal[-back:] *= np.cos(np.linspace(0, np.pi / 2, back)) ** 2
    return signal


@lru_cache(maxsize=None)
def read(source_file, sha256):
    import soundfile as sf

    path = SAMPLES_DIR / source_file
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest() != sha256:
        raise ValueError(f"Unexpected recording checksum: {path}")
    signal, rate = sf.read(path, dtype="float32", always_2d=True)
    signal = np.mean(signal, axis=1)
    signal -= np.mean(signal)
    return signal, rate


@lru_cache(maxsize=None)
def take_audio(source_file, sha256, trim, start, end):
    signal, rate = read(source_file, sha256)
    signal = signal[round(rate * start):round(rate * end) if end is not None else None]
    peak = max(float(np.max(np.abs(signal))), 1e-8)
    if trim:
        onset = np.argmax(np.abs(signal) > peak * 0.035)
        signal = signal[max(0, onset - round(rate * 0.006)):]
    return signal / peak, rate


def lowpass(signal, cutoff):
    freqs = np.fft.rfftfreq(len(signal), 1 / RATE)
    response = 1 / np.sqrt(1 + (freqs / cutoff) ** 4)
    return np.fft.irfft(np.fft.rfft(signal) * response, n=len(signal))


def sound(family, duration, *, note=None, take=0, speed=1, gain=0.86,
          attack=0.004, release=0.042, cutoff=None, reverse=False, trim=True, offset=0.0):
    """某一类采样的一个音，duration 秒。给了 note 就挑这一类里录的音离它最近的那条，再靠改变播放速度变到这个音高
    （清单里的 note 是量出来的小数，所以变过去是准的）；没给 note 就按 take 取第几条"""
    sources = FAMILIES[family]
    if note is not None:
        source = min(sources, key=lambda item: abs(item["note"] - note))
        speed *= 2 ** ((note - source["note"]) / 12)
    else:
        source = sources[int(take) % len(sources)]
    recorded, rate = take_audio(source["file"], source["sha256"], trim,
                                source.get("start", 0.0), source.get("end"))
    speed = rate * speed / RATE
    positions = offset * rate + np.arange(count(duration)) * speed
    if reverse:
        positions = positions[::-1]
    result = np.interp(positions, np.arange(len(recorded)), recorded, right=0)
    if cutoff is not None:
        result = lowpass(result, cutoff)
    return fade(result, attack, release) * gain
