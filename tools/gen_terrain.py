"""6~20전선용 이음새 없는 픽셀 지형 타일을 생성한다."""
from math import cos, sin, tau
from pathlib import Path
from random import Random

from PIL import Image

WORLD = Path(__file__).resolve().parents[1] / "assets/art/world"
TILES = {
    "dunes": ("904d36", "sand"), "frost": ("446482", "ice"),
    "mire": ("354c37", "pool"), "ruins": ("414752", "deck"),
    "citadel": ("453760", "stone"), "trench": ("163951", "sand"),
    "sunspot": ("75372f", "lava"), "maze": ("39325a", "deck"),
    "orbit": ("263955", "deck"), "dawn": ("644659", "sand"),
    "mirror": ("2d5566", "ice"), "chrono": ("594839", "stone"),
    "grave": ("392b54", "pool"), "heart": ("642f49", "lava"),
    "genesis": ("565071", "ice"),
}


def generate(name, color, kind):
    rng = Random(name)
    base = bytes.fromhex(color)
    tile = Image.new("RGB", (256, 256))
    sites = [(rng.randrange(256), rng.randrange(256)) for _ in range(22)]
    phase = rng.random() * tau
    for y in range(256):
        for x in range(256):
            u, v = x * tau / 256, y * tau / 256
            wave = sin(3*u + sin(2*v + phase)) + cos(4*v + sin(u))
            light = int(wave * 2) * 2
            if kind == "sand":
                ridge = (5*v + sin(2*u + phase) + 0.35*sin(4*u + v)) % tau
                light += 14 if ridge < 0.12 else int(5 - ridge * 2)
            elif kind == "pool":
                light += -11 if wave < -0.9 else 8 if wave < -0.78 else 0
            elif kind in ("deck", "stone"):
                h = 32 if kind == "stone" else 64
                a, b = (x + 32 * (y // h)) % 64, y % h
                edge = min(a, b, 63-a, h-1-b)
                if edge == 0:
                    light -= 15
                elif min(a, b) == 1:
                    light += 10
                elif kind == "deck" and (a in (5, 58) and b in (5, 58) or b == 5 and 24 <= a < 40):
                    light += 24
            else:
                # 토러스 거리로 타일 경계 양쪽에 같은 균열을 연결한다.
                distances = sorted(((x-i+128) % 256-128)**2 + ((y-j+128) % 256-128)**2
                                   for i, j in sites)
                gap = distances[1] - distances[0]
                light += 28 if gap < 85 else 9 if gap < 350 else -4
            light += rng.choice((-9, 10)) if rng.random() < 0.026 else 0
            tint = (1, 0.42, 0.18) if kind == "lava" else (1, 1, 1)
            tile.putpixel((x, y), tuple(int(c + light*t) for c, t in zip(base, tint)))
    tile.resize((512, 512), Image.Resampling.NEAREST).save(WORLD / f"ground_{name}.png")


if __name__ == "__main__":
    for key, (palette, pattern) in TILES.items():
        generate(key, palette, pattern)
