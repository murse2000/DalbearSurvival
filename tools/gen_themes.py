"""이전 버전의 캠프와 보스전용 8마디 순환 테마를 비교용으로 생성한다."""
from array import array
from math import sin, tau, exp
from pathlib import Path
import subprocess

RATE = 32000
OUT = Path(__file__).resolve().parents[1] / "build/legacy-audio"


def render(name, bpm, chords, motif, battle):
    beat = RATE * 60 / bpm
    samples = array("f", [0]) * round(32 * beat)

    def tone(start, note, length, gain, bright=0.0):
        step = tau * 440 * 2 ** ((note - 69) / 12) / RATE
        size = round(length * beat)
        offset = round(start * beat)
        for i in range(size):
            phase = step * i
            env = min(1, i / 180, (size - i) / 500) * exp(-3 * i / size)
            wave = sin(phase) + bright * sin(phase * 2.003)
            samples[(offset + i) % len(samples)] += gain * env * wave

    for bar, chord in enumerate(chords):
        start = bar * 4
        for pitch in chord:
            tone(start, pitch, 4.5, .065)
        for i in range(8):
            at = start + i / 2
            tone(at, chord[(0, 2, 1, 3, 2, 1, 3, 1)[i]], .75, .09, .28)
            if i in (0, 4) or battle and i in (3, 6):
                tone(at, chord[0] - 12, .65 if battle else 2, .24, .22)
            if battle and i % 2 == 0:
                for j in range(4800):
                    t = j / RATE
                    samples[round(at * beat) + j] += .28 * exp(-32*t) * sin(tau*(51*t + 2*(1-exp(-60*t))))
        for i, pitch in enumerate(motif[bar]):
            if pitch:
                tone(start + i, pitch, 1.35, .16, .32)
                tone(start + i + .75, pitch, 1, .036, .15)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE),
                    "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "5",
                    str(OUT / f"music_{name}.ogg")], input=samples.tobytes(), check=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    render("camp", 80, [(50,57,61,66),(47,54,62,69),(43,50,59,66),(45,52,59,62)] * 2,
           [(76,78,0,81),(73,0,71,74),(78,0,76,71),(73,74,0,0),
            (69,76,78,0),(81,78,0,74),(71,0,74,78),(76,73,0,0)], False)
    render("boss", 128, [(45,52,60,64),(41,48,57,64),(50,57,60,65),(40,47,56,62)] * 2,
           [(69,0,76,72),(77,76,0,69),(74,81,77,0),(71,68,0,76),
            (81,79,76,72),(69,72,0,76),(77,0,74,69),(68,71,76,80)], True)
