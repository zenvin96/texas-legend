#!/usr/bin/env python3
"""程序化合成全部音频资产（9.1 音效清单 + 大厅/牌桌 BGM）。

美术/音频三步走（PRD 9.3）的第二步：自制合成音，无外部素材、无授权负担
（登记见 assets/licenses.md）。纯标准库合成 WAV，再用 ffmpeg 转 OGG
（AudioManager 只探测 .ogg）。改音色后重跑：

    python3 tools/gen_audio_assets.py
    $GODOT --headless --path . --import   # 让 Godot 重新导入

设计基调与视觉语言一致（docs/dev-notes.md D-9）：低存在感、软质、
金属/木质点缀，不做赌场老虎机式的喧闹音。
"""

import math
import os
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import wave

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_DIR = os.path.join(ROOT, "assets", "audio", "sfx")
BGM_DIR = os.path.join(ROOT, "assets", "audio", "bgm")

rng = random.Random(20260818)  # 固定种子：重跑产出一致


# —— 缓冲与写盘 ——————————————————————————————————————————————


def make_buf(seconds: float):
    n = int(SR * seconds)
    return [0.0] * n, [0.0] * n  # L, R


def pan_gains(pan: float):
    # 等功率声像；pan ∈ [-1, 1]
    a = (pan + 1.0) * 0.25 * math.pi
    return math.cos(a), math.sin(a)


def normalize(bufs, peak_target: float):
    left, right = bufs
    peak = max(1e-9, max(max(abs(v) for v in left), max(abs(v) for v in right)))
    g = peak_target / peak
    for i in range(len(left)):
        left[i] *= g
        right[i] *= g


def write_wav(path, bufs):
    left, right = bufs
    frames = bytearray()
    for l, r in zip(left, right):
        frames += struct.pack(
            "<hh",
            int(max(-1.0, min(1.0, l)) * 32767),
            int(max(-1.0, min(1.0, r)) * 32767),
        )
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(bytes(frames))


# —— 合成基元 ——————————————————————————————————————————————
# 全部往既有缓冲上叠加；wrap=True 时越界样本绕回开头（BGM 无缝循环用）。


def add_tone(
    bufs,
    start: float,
    dur: float,
    freq: float,
    amp: float,
    attack: float = 0.002,
    decay_tau: float = 0.15,
    partials=((1.0, 1.0),),
    pitch_drop: float = 0.0,
    pan: float = 0.0,
    wrap: bool = False,
    sustain: float = 0.0,
    release: float = 0.0,
):
    """叠加一段包络正弦（可带泛音/滑音）。

    sustain/release > 0 时用「起音-保持-释放」包络（pad 用），
    否则用「起音 + 指数衰减」包络（打击/铃音用）。
    """
    left, right = bufs
    n_total = len(left)
    n = int(dur * SR)
    gl, gr = pan_gains(pan)
    phases = [0.0] * len(partials)
    for i in range(n):
        t = i / SR
        if sustain > 0.0 or release > 0.0:
            if t < attack:
                env = t / attack
            elif t < attack + sustain:
                env = 1.0
            else:
                env = max(0.0, 1.0 - (t - attack - sustain) / max(1e-6, release))
            env *= env  # 平方让 pad 起收更柔
        else:
            env = min(1.0, t / max(1e-6, attack)) * math.exp(-t / decay_tau)
        f_now = freq * (1.0 - pitch_drop * (t / dur))
        sample = 0.0
        for k, (mult, rel) in enumerate(partials):
            phases[k] += 2.0 * math.pi * f_now * mult / SR
            sample += rel * math.sin(phases[k])
        sample *= env * amp
        idx = int(start * SR) + i
        if wrap:
            idx %= n_total
        elif idx >= n_total:
            break
        left[idx] += sample * gl
        right[idx] += sample * gr


def add_noise(
    bufs,
    start: float,
    dur: float,
    amp: float,
    attack: float = 0.002,
    decay_tau: float = 0.06,
    lp_start: float = 0.25,
    lp_end: float = 0.25,
    highpass: bool = False,
    pan: float = 0.0,
    hump: bool = False,
):
    """叠加成形噪声（发牌滑音/筹码沙沙/气声）。lp_* 是一阶低通系数（0~1）。"""
    left, right = bufs
    n_total = len(left)
    n = int(dur * SR)
    gl, gr = pan_gains(pan)
    y = 0.0
    prev_y = 0.0
    for i in range(n):
        t = i / SR
        frac = i / max(1, n - 1)
        if hump:  # 中间鼓包包络（swish）
            env = math.sin(math.pi * frac) ** 2
        else:
            env = min(1.0, t / max(1e-6, attack)) * math.exp(-t / decay_tau)
        a = lp_start + (lp_end - lp_start) * frac
        x = rng.uniform(-1.0, 1.0)
        y += a * (x - y)
        s = (y - prev_y) * 3.0 if highpass else y
        prev_y = y
        s *= env * amp
        idx = int(start * SR) + i
        if idx >= n_total:
            break
        left[idx] += s * gl
        right[idx] += s * gr


BELL = ((1.0, 1.0), (2.76, 0.35), (5.40, 0.12))  # 简易钟片泛音列
CLINK = ((1.0, 1.0), (1.48, 0.55), (2.09, 0.28))  # 筹码碰撞金属感
THUMP = ((1.0, 1.0), (2.0, 0.30))


def note(name: str) -> float:
    names = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    semitone = names[name[0]] + (1 if "#" in name else 0)
    octave = int(name[-1])
    return 440.0 * 2 ** ((semitone + (octave + 1) * 12 - 69) / 12)


# —— 音效 ——————————————————————————————————————————————————


def sfx_button():
    b = make_buf(0.12)
    add_noise(b, 0, 0.02, 0.5, decay_tau=0.008, lp_start=0.5)
    add_tone(b, 0, 0.1, 1900, 0.5, decay_tau=0.022)
    return b, 0.55


def sfx_tick():
    b = make_buf(0.09)
    add_tone(b, 0, 0.08, 1320, 0.5, decay_tau=0.016, partials=THUMP)
    add_noise(b, 0, 0.015, 0.3, decay_tau=0.006, lp_start=0.6)
    return b, 0.42


def sfx_deal():
    b = make_buf(0.20)
    add_noise(b, 0, 0.15, 0.8, lp_start=0.10, lp_end=0.55, hump=True, highpass=True)
    add_noise(b, 0.13, 0.05, 0.5, decay_tau=0.012, lp_start=0.5)  # 落桌轻响
    return b, 0.5


def sfx_flip():
    b = make_buf(0.14)
    add_noise(b, 0, 0.04, 0.7, decay_tau=0.012, lp_start=0.45, highpass=True)
    add_tone(b, 0.012, 0.1, 2600, 0.35, decay_tau=0.03)
    return b, 0.5


def sfx_fold():
    b = make_buf(0.20)
    add_noise(b, 0, 0.17, 0.6, lp_start=0.30, lp_end=0.08, hump=True)
    return b, 0.35


def sfx_check():
    b = make_buf(0.30)
    for t0 in (0.0, 0.11):
        add_tone(b, t0, 0.12, 165, 0.9, decay_tau=0.045, partials=THUMP)
        add_noise(b, t0, 0.02, 0.4, decay_tau=0.008, lp_start=0.25)
    return b, 0.6


def _clink(b, t0, freq, amp, pan=0.0):
    add_tone(b, t0, 0.09, freq, amp, decay_tau=0.028, partials=CLINK, pan=pan)
    add_noise(b, t0, 0.008, amp * 0.5, decay_tau=0.004, lp_start=0.7, pan=pan)


def sfx_chips_in():
    b = make_buf(0.30)
    for i, t0 in enumerate((0.0, 0.05, 0.105)):
        _clink(b, t0, rng.uniform(3700, 4400), 0.8 - i * 0.15, pan=rng.uniform(-0.2, 0.2))
    return b, 0.5


def sfx_chips_collect():
    b = make_buf(0.85)
    add_tone(b, 0, 0.6, 290, 0.25, attack=0.05, decay_tau=0.22, partials=THUMP)
    for i in range(9):
        t0 = i * 0.052 + rng.uniform(0, 0.012)
        env = math.sin(math.pi * (i + 1) / 10.0)
        _clink(b, t0, rng.uniform(3300, 5100), 0.35 + 0.45 * env, pan=rng.uniform(-0.45, 0.45))
    return b, 0.55


def sfx_all_in():
    b = make_buf(1.0)
    add_tone(b, 0, 0.55, 150, 1.0, attack=0.004, decay_tau=0.16, partials=THUMP, pitch_drop=0.55)
    add_noise(b, 0, 0.5, 0.28, attack=0.01, decay_tau=0.18, lp_start=0.12)
    for i in range(5):  # 高频微光尾
        add_tone(b, 0.18 + i * 0.1, 0.5, rng.uniform(2800, 4200), 0.06,
                 attack=0.03, decay_tau=0.12, pan=rng.uniform(-0.5, 0.5))
    return b, 0.65


def sfx_reveal():
    b = make_buf(0.65)
    add_tone(b, 0, 0.45, 880, 0.6, decay_tau=0.13, partials=BELL, pan=-0.15)
    add_tone(b, 0.1, 0.5, 1318.5, 0.55, decay_tau=0.16, partials=BELL, pan=0.15)
    return b, 0.5


def sfx_win_small():
    b = make_buf(1.0)
    for i, nm in enumerate(("C5", "E5", "G5")):
        add_tone(b, i * 0.09, 0.7, note(nm), 0.55 - i * 0.06,
                 decay_tau=0.22, partials=BELL, pan=-0.2 + i * 0.2)
    return b, 0.5


def sfx_win_big():
    b = make_buf(1.9)
    seq = ("C5", "E5", "G5", "C6", "E6")
    for i, nm in enumerate(seq):
        add_tone(b, i * 0.085, 0.8, note(nm), 0.5,
                 decay_tau=0.25, partials=BELL, pan=-0.3 + i * 0.15)
    for nm in ("C4", "G4", "C5", "E5"):  # 收尾和弦垫
        add_tone(b, 0.5, 1.3, note(nm), 0.22, attack=0.06, decay_tau=0.45, partials=THUMP)
    for i in range(7):  # 洒落微光
        add_tone(b, 0.55 + i * 0.09, 0.5, rng.uniform(2300, 3900), 0.08,
                 attack=0.01, decay_tau=0.1, pan=rng.uniform(-0.6, 0.6))
    return b, 0.62


def sfx_level_up():
    b = make_buf(1.3)
    for i, nm in enumerate(("G5", "B5", "D6", "G6")):
        add_tone(b, i * 0.11, 0.7, note(nm), 0.5 - i * 0.04,
                 decay_tau=0.24, partials=BELL, pan=-0.25 + i * 0.17)
    add_tone(b, 0.44, 0.8, note("G4"), 0.2, attack=0.05, decay_tau=0.4, partials=THUMP)
    return b, 0.55


def sfx_daily():
    b = make_buf(0.95)
    add_tone(b, 0, 0.6, note("G5"), 0.55, decay_tau=0.2, partials=BELL, pan=-0.15)
    add_tone(b, 0.13, 0.7, note("C6"), 0.5, decay_tau=0.24, partials=BELL, pan=0.15)
    add_tone(b, 0.13, 0.7, note("C5"), 0.2, attack=0.04, decay_tau=0.35, partials=THUMP)
    return b, 0.5


SFX = {
    "button": sfx_button,
    "tick": sfx_tick,
    "deal": sfx_deal,
    "flip": sfx_flip,
    "fold": sfx_fold,
    "check": sfx_check,
    "chips_in": sfx_chips_in,
    "chips_collect": sfx_chips_collect,
    "all_in": sfx_all_in,
    "reveal": sfx_reveal,
    "win_small": sfx_win_small,
    "win_big": sfx_win_big,
    "level_up": sfx_level_up,
    "daily": sfx_daily,
}


# —— BGM（低存在感循环，9.1）—————————————————————————————————
# 事件按 wrap=True 叠加：跨过缓冲末尾的释放段绕回开头，循环点无缝。


def _pad_chord(bufs, start, dur, notes, amp):
    for i, nm in enumerate(notes):
        f = note(nm)
        pan = -0.4 + 0.8 * (i / max(1, len(notes) - 1))
        for detune in (0.9988, 1.0012):  # 双振荡微失谐取暖
            add_tone(bufs, start, dur + 2.5, f * detune, amp,
                     attack=1.6, sustain=dur - 1.6, release=2.5,
                     partials=((1.0, 1.0), (2.0, 0.12)), pan=pan, wrap=True)


def bgm_lobby():
    """大厅：暖色四和弦循环 + 稀疏钟点。7.2s × 4 = 28.8s。"""
    bar = 7.2
    b = make_buf(bar * 4)
    chords = [
        ("C3", "G3", "E4", "B4"),   # Cmaj7
        ("A2", "E3", "C4", "G4"),   # Am7
        ("F2", "C3", "A3", "E4"),   # Fmaj7
        ("G2", "D3", "B3", "E4"),   # G6
    ]
    for i, ch in enumerate(chords):
        _pad_chord(b, i * bar, bar, ch, 0.16)
    sparkle = [(2.1, "E6"), (9.6, "G5"), (16.9, "C6"), (24.2, "D6")]
    for t0, nm in sparkle:
        add_tone(b, t0, 2.2, note(nm), 0.07, attack=0.01, decay_tau=0.8,
                 partials=BELL, pan=rng.uniform(-0.5, 0.5), wrap=True)
    return b, 0.30


def bgm_table():
    """牌桌：更暗更稀疏的 Dm9 持续声场。8s × 4 = 32s。"""
    bar = 8.0
    b = make_buf(bar * 4)
    for i in range(4):  # 全程低音 D 双八度呼吸
        _pad_chord(b, i * bar, bar, ("D2", "D3"), 0.15)
    colors = [
        ("A3", "F4"),   # 小三和弦色彩
        ("C4", "E4"),   # 7/9 音
        ("A3", "E4"),
        ("F4", "G4"),   # 挂留张力后回落
    ]
    for i, ch in enumerate(colors):
        _pad_chord(b, i * bar + 1.5, bar - 1.5, ch, 0.085)
    sparkle = [(5.0, "A5"), (14.5, "E5"), (23.0, "F5"), (29.5, "D5")]
    for t0, nm in sparkle:
        add_tone(b, t0, 2.5, note(nm), 0.045, attack=0.02, decay_tau=1.0,
                 partials=BELL, pan=rng.uniform(-0.4, 0.4), wrap=True)
    return b, 0.26


BGM = {"lobby": bgm_lobby, "table": bgm_table}


# —— 主流程 —————————————————————————————————————————————————


def encode_ogg(wav_path: str, ogg_path: str) -> None:
    # homebrew ffmpeg 未必带 libvorbis；内建实验版 vorbis 对合成音质量足够，
    # 用高码率补偿（MP3 不行：编码器延迟会让 BGM 循环点出现空隙）
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path,
         "-c:a", "vorbis", "-strict", "experimental", "-b:a", "160k", ogg_path],
        check=True,
    )


def main() -> int:
    if shutil.which("ffmpeg") is None:
        print("需要 ffmpeg（brew install ffmpeg）", file=sys.stderr)
        return 1
    os.makedirs(SFX_DIR, exist_ok=True)
    os.makedirs(BGM_DIR, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for name, gen in SFX.items():
            bufs, peak = gen()
            normalize(bufs, peak)
            wav = os.path.join(tmp, name + ".wav")
            write_wav(wav, bufs)
            encode_ogg(wav, os.path.join(SFX_DIR, name + ".ogg"))
            print("sfx  %-14s %5.2fs" % (name, len(bufs[0]) / SR))
        for name, gen in BGM.items():
            bufs, peak = gen()
            normalize(bufs, peak)
            wav = os.path.join(tmp, name + ".wav")
            write_wav(wav, bufs)
            encode_ogg(wav, os.path.join(BGM_DIR, name + ".ogg"))
            print("bgm  %-14s %5.2fs" % (name, len(bufs[0]) / SR))
    print("完成：assets/audio/{sfx,bgm}/*.ogg；记得跑 --import")
    return 0


if __name__ == "__main__":
    sys.exit(main())
