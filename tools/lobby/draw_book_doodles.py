#!/usr/bin/env python3
"""Draws the lobby guidebook doodles (game/lobby/art/book_1..8.svg). Owner: lobby (funky-physics).

Sketchbook style: cream paper, brown ink, flat colours. No text inside the pictures (captions are
Godot labels). Re-run after editing: `python3 tools/lobby/draw_book_doodles.py`, then import in Godot.
To use real art instead, drop PNG/SVG files with the same names into game/lobby/art/.
"""
import math
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "the-last-fire-mage", "game", "lobby", "art")
INK = "#3b2a1e"
PAPER = "#f7ecd2"
RED, BLUE, YELLOW, PURPLE = "#d9534f", "#4a7fc1", "#e9c46a", "#8a5a9e"
SKIN = "#f2c9a0"
ROBE, ROBE_DARK = "#5b2a86", "#3d1a5c"
FIRE, FIRE_IN = "#ff7a1a", "#ffd23f"
SEA, SEA_DARK = "#7ec8e3", "#4f9fbf"
WOOD, ROOF, WALL = "#a0703c", "#b5553c", "#efe0c0"
LINE = f'stroke="{INK}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"'


def svg(body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="640" height="480" viewBox="0 0 640 480">'
            f'<rect x="6" y="6" width="628" height="468" rx="18" fill="{PAPER}" {LINE}/>{body}</svg>')


def g(content, x=0, y=0, s=1.0, rot=0, flip=False):
    sx = -s if flip else s
    return f'<g transform="translate({x} {y}) rotate({rot}) scale({sx} {s})">{content}</g>'


def villager(x, y, s=1.0, color=RED, mood="happy", rot=0, flip=False, arms="down"):
    """Feet at (x, y). Moods: happy, scared, dizzy, proud, limp."""
    arm = {"down": "M-20 -62 L-34 -38 M20 -62 L34 -38",
           "up": "M-20 -62 L-36 -92 M20 -62 L36 -92",
           "throw": "M-20 -62 L-30 -40 M20 -62 L44 -96",
           "slap": "M-20 -62 L-32 -40 M20 -62 L58 -66",
           "wave": "M-20 -62 L-34 -38 M20 -62 L40 -90",
           "limp": "M-20 -62 L-40 -54 M20 -62 L42 -50"}[arms]
    eyes = {"happy": '<circle cx="-7" cy="-92" r="3" fill="{0}"/><circle cx="7" cy="-92" r="3" fill="{0}"/>',
            "proud": '<path d="M-11 -92 q4 -4 8 0 M3 -92 q4 -4 8 0" fill="none" {1}/>',
            "scared": '<circle cx="-7" cy="-93" r="5" fill="white" {1}/><circle cx="7" cy="-93" r="5" fill="white" {1}/>'
                      '<circle cx="-7" cy="-93" r="2" fill="{0}"/><circle cx="7" cy="-93" r="2" fill="{0}"/>',
            "dizzy": '<path d="M-11 -96 l8 8 m0 -8 l-8 8 M3 -96 l8 8 m0 -8 l-8 8" {1}/>',
            "limp": '<path d="M-11 -96 l8 8 m0 -8 l-8 8 M3 -96 l8 8 m0 -8 l-8 8" {1}/>'}[mood]
    mouth = {"happy": '<path d="M-7 -82 q7 7 14 0" fill="none" {1}/>',
             "proud": '<path d="M-8 -83 q8 9 16 0" fill="none" {1}/>',
             "scared": '<ellipse cx="0" cy="-80" rx="5" ry="7" fill="{0}"/>',
             "dizzy": '<path d="M-7 -80 q3 -4 7 0 q3 4 7 0" fill="none" {1}/>',
             "limp": '<path d="M-6 -80 h12" {1}/><path d="M4 -80 q2 8 -2 10" fill="#7ec8e3" {1}/>'}[mood]
    face = (eyes + mouth).format(INK, LINE)
    body = (f'<path d="M-12 -18 L-16 0 M12 -18 L16 0" {LINE}/>'
            f'<path d="{arm}" fill="none" {LINE}/>'
            f'<ellipse cx="0" cy="-42" rx="22" ry="27" fill="{color}" {LINE}/>'
            f'<path d="M-14 -34 h28" stroke="{INK}" stroke-width="3" opacity="0.5"/>'
            f'<circle cx="0" cy="-90" r="19" fill="{SKIN}" {LINE}/>{face}')
    return g(body, x, y, s, rot, flip)


def mage(x, y, s=1.0, knife_fire=True, flip=False, sweat=False):
    flame = flame_path(52, -128, 0.6) if knife_fire else ""
    drop = '<path d="M30 -150 q6 10 0 14 q-6 -4 0 -14" fill="#9fd8ef" {0}/>'.format(LINE) if sweat else ""
    body = (f'<path d="M-38 0 Q-30 -70 -14 -110 L14 -110 Q30 -70 38 0 Z" fill="{ROBE}" {LINE}/>'
            f'<path d="M-24 -112 Q0 -205 26 -112 Z" fill="{ROBE_DARK}" {LINE}/>'
            f'<ellipse cx="0" cy="-122" rx="14" ry="11" fill="#1a0a20"/>'
            f'<circle cx="-5" cy="-123" r="3" fill="{FIRE_IN}"/><circle cx="6" cy="-123" r="3" fill="{FIRE_IN}"/>'
            f'<path d="M14 -80 L44 -104" {LINE}/>'
            f'<path d="M44 -104 L60 -126" stroke="#cfd6dc" stroke-width="6" stroke-linecap="round"/>'
            f'<path d="M-10 -40 h20" stroke="{FIRE_IN}" stroke-width="5"/>{flame}{drop}')
    return g(body, x, y, s, 0, flip)


def flame_path(x, y, s=1.0):
    return g(f'<path d="M0 0 C-26 -10 -20 -40 -4 -62 C-6 -40 10 -40 6 -58 C22 -40 26 -10 0 0 Z" fill="{FIRE}" {LINE}/>'
             f'<path d="M0 -6 C-12 -12 -8 -28 0 -36 C6 -26 12 -14 0 -6 Z" fill="{FIRE_IN}"/>', x, y, s)


def chicken(x, y, s=1.0, flip=False, running=False):
    legs = "M-6 -10 L-14 0 M6 -10 L12 0" if running else "M-6 -10 L-6 0 M6 -10 L6 0"
    body = (f'<path d="{legs}" stroke="#e07b1a" stroke-width="4" stroke-linecap="round"/>'
            f'<ellipse cx="0" cy="-26" rx="22" ry="17" fill="white" {LINE}/>'
            f'<circle cx="16" cy="-44" r="11" fill="white" {LINE}/>'
            f'<path d="M12 -55 q3 -9 7 -2 q4 -7 6 2" fill="{RED}" {LINE}/>'
            f'<path d="M26 -45 l10 3 l-10 3 Z" fill="#f2a33a" {LINE}/>'
            f'<circle cx="18" cy="-46" r="2.5" fill="{INK}"/>'
            f'<path d="M-22 -30 q-10 -8 -4 -16" fill="none" {LINE}/>')
    return g(body, x, y, s, 0, flip)


def house(x, y, w=150, h=110, roof=ROOF):
    return (f'<rect x="{x}" y="{y - h}" width="{w}" height="{h}" fill="{WALL}" {LINE}/>'
            f'<path d="M{x - 14} {y - h} L{x + w / 2} {y - h - 70} L{x + w + 14} {y - h} Z" fill="{roof}" {LINE}/>'
            f'<rect x="{x + w * 0.18}" y="{y - h * 0.7}" width="{w * 0.22}" height="{h * 0.3}" fill="{SEA}" {LINE}/>'
            f'<rect x="{x + w * 0.6}" y="{y - h * 0.55}" width="{w * 0.22}" height="{h * 0.55}" fill="{WOOD}" {LINE}/>')


def sea(y=400):
    waves = " ".join(f"q20 -12 40 0" for _ in range(16))
    return (f'<path d="M10 {y} {waves} L630 470 L10 470 Z" fill="{SEA}" {LINE}/>'
            f'<path d="M40 {y + 30} q15 -8 30 0 M200 {y + 42} q15 -8 30 0 M420 {y + 28} q15 -8 30 0" fill="none" stroke="{SEA_DARK}" stroke-width="4" stroke-linecap="round"/>')


def motion(x, y, n=3, length=40, dx=-1):
    return "".join(f'<path d="M{x} {y + i * 14} h{dx * length}" {LINE} opacity="0.6"/>' for i in range(n))


def star(x, y, r=40, color=FIRE_IN):
    pts = []
    for i in range(16):
        rr = r if i % 2 == 0 else r * 0.45
        a = i * math.pi / 8
        pts.append(f"{x + rr * math.cos(a):.1f},{y + rr * math.sin(a):.1f}")
    return f'<polygon points="{" ".join(pts)}" fill="{color}" {LINE}/>'


def bubble(x, y, mark="!"):
    inner = (f'<path d="M0 -14 v12" stroke="{INK}" stroke-width="6" stroke-linecap="round"/><circle cx="0" cy="8" r="3.5" fill="{INK}"/>'
             if mark == "!" else f'<path d="M-6 -10 q6 -10 12 0 q0 6 -6 10 v4" fill="none" stroke="{INK}" stroke-width="5" stroke-linecap="round"/><circle cx="0" cy="12" r="3" fill="{INK}"/>')
    return g(f'<ellipse cx="0" cy="0" rx="26" ry="24" fill="white" {LINE}/><path d="M-8 20 L-18 36 L4 22" fill="white" {LINE}/>{inner}', x, y)


def sun(x, y):
    rays = "".join(f'<path d="M{x + 46 * math.cos(a):.0f} {y + 46 * math.sin(a):.0f} L{x + 62 * math.cos(a):.0f} {y + 62 * math.sin(a):.0f}" {LINE}/>'
                   for a in [i * math.pi / 4 for i in range(8)])
    return f'{rays}<circle cx="{x}" cy="{y}" r="34" fill="{FIRE_IN}" {LINE}/>'


def barrel(x, y, s=1.0):
    return g(f'<path d="M-30 0 Q-38 -40 -30 -80 L30 -80 Q38 -40 30 0 Z" fill="{WOOD}" {LINE}/>'
             f'<path d="M-34 -26 h68 M-34 -56 h68" {LINE}/>', x, y, s)


def pages():
    out = {}
    # 1 Welcome to the docks
    out[1] = (sun(540, 90) + house(60, 330, 140, 120) + house(250, 320, 120, 100, "#8a5a3c")
              + house(380, 330, 130, 120, "#a8453a")
              + mage(560, 330, 0.5, knife_fire=False)
              + f'<rect x="10" y="330" width="620" height="40" fill="{WOOD}" {LINE}/>'
              + "".join(f'<path d="M{x} 370 v40" {LINE}/>' for x in range(50, 620, 90))
              + sea(410)
              + villager(150, 330, 0.85, RED, "happy", arms="wave")
              + villager(240, 330, 0.85, BLUE, "happy")
              + villager(330, 330, 0.85, YELLOW, "happy", flip=True, arms="wave"))
    # 2 The fire mage
    wave = "".join(flame_path(x, 420 - abs(x - 320) * 0.25, 0.7) for x in range(150, 500, 50))
    out[2] = (mage(320, 330, 1.25) + wave
              + villager(90, 420, 0.8, RED, "scared", arms="up", rot=-8) + motion(60, 360, 3, 30, -1)
              + villager(560, 420, 0.8, BLUE, "scared", arms="up", rot=8, flip=True) + motion(590, 360, 3, 30, 1)
              + bubble(140, 260) + bubble(520, 260))
    # 3 Villagers: survive
    clock = (f'<circle cx="530" cy="110" r="52" fill="white" {LINE}/>'
             f'<path d="M530 110 V76 M530 110 L556 124" {LINE}/>'
             + "".join(f'<circle cx="{530 + 42 * math.cos(a):.0f}" cy="{110 + 42 * math.sin(a):.0f}" r="3" fill="{INK}"/>'
                       for a in [i * math.pi / 6 for i in range(12)]))
    peek = (f'<circle cx="150" cy="330" r="19" fill="{SKIN}" {LINE}/>'
            f'<circle cx="143" cy="328" r="5" fill="white" {LINE}/><circle cx="157" cy="328" r="5" fill="white" {LINE}/>'
            f'<circle cx="145" cy="329" r="2" fill="{INK}"/><circle cx="159" cy="329" r="2" fill="{INK}"/>')
    out[3] = (house(300, 430, 180, 150) + villager(390, 210, 0.8, BLUE, "happy", arms="up")
              + peek + barrel(150, 430, 1.2) + clock
              + f'<path d="M20 430 H620" {LINE}/>')
    # 4 Chickens are power
    out[4] = (f'<path d="M20 420 H620" {LINE}/>'
              + chicken(250, 420, 1.3, running=True) + motion(205, 375, 3, 40, -1)
              + mage(120, 420, 0.95)
              + f'<rect x="430" y="340" width="90" height="80" fill="{WOOD}" {LINE}/><path d="M430 340 L520 420 M520 340 L430 420" {LINE}/>'
              + villager(560, 420, 0.8, YELLOW, "scared", flip=True, arms="up")
              + chicken(560, 330, 0.8, flip=True)
              + flame_path(330, 200, 0.8) + f'<path d="M370 160 h30 M385 145 v30" stroke="{INK}" stroke-width="6" stroke-linecap="round"/>')
    # 5 The firestorm
    ring = "".join(flame_path(320 + 250 * math.cos(a), 270 + 170 * math.sin(a) + 25, 0.55)
                   for a in [i * math.pi / 9 for i in range(18)])
    meter = (f'<rect x="440" y="60" width="150" height="26" rx="8" fill="white" {LINE}/>'
             f'<rect x="444" y="64" width="40" height="18" rx="5" fill="{FIRE}"/>')
    out[5] = (house(200, 330, 110, 90) + house(340, 320, 100, 80, "#8a5a3c")
              + villager(270, 400, 0.6, BLUE, "happy") + villager(360, 400, 0.6, RED, "happy")
              + ring + mage(120, 180, 0.6, knife_fire=False, sweat=True) + meter)
    # 6 Friends are for throwing
    arc = f'<path d="M150 300 Q300 40 470 170" fill="none" stroke="{INK}" stroke-width="4" stroke-dasharray="12 12"/>'
    out[6] = (house(400, 420, 170, 160) + f'<path d="M20 420 H620" {LINE}/>' + arc
              + villager(140, 420, 1.0, RED, "proud", arms="throw")
              + villager(320, 150, 0.85, BLUE, "scared", rot=-35, arms="up") + motion(270, 160, 3, 34, -1)
              + star(475, 175, 22, "white"))
    # 7 Slap. Flop. Repeat.
    tramp = (f'<path d="M430 420 v-40 M590 420 v-40" {LINE}/><ellipse cx="510" cy="380" rx="90" ry="18" fill="#e67e22" {LINE}/>')
    fish = g(f'<ellipse cx="0" cy="0" rx="34" ry="12" fill="#7fa7b8" {LINE}/><path d="M-30 0 l-18 -12 v24 Z" fill="#7fa7b8" {LINE}/><circle cx="18" cy="-3" r="3" fill="{INK}"/>', 300, 410)
    out[7] = (f'<path d="M20 420 H620" {LINE}/>'
              + villager(90, 420, 0.9, RED, "proud", arms="slap") + star(170, 330, 34)
              + villager(215, 420, 0.9, BLUE, "dizzy", rot=22)
              + fish + villager(350, 400, 0.75, YELLOW, "limp", rot=-90, arms="limp")
              + tramp + villager(510, 190, 0.8, PURPLE, "happy", arms="up") + motion(490, 250, 3, 20, 0)
              + f'<path d="M495 240 v40 M510 245 v40 M525 240 v40" {LINE} opacity="0.5"/>')
    # 8 Down, but not out
    ring_prog = (f'<circle cx="420" cy="170" r="40" fill="none" stroke="#d8c8a8" stroke-width="10"/>'
                 f'<path d="M420 130 A40 40 0 1 1 380 170" fill="none" stroke="#5aa469" stroke-width="10" stroke-linecap="round"/>')
    heart = '<path d="M520 120 c-14 -24 -46 -8 -30 16 l30 26 l30 -26 c16 -24 -16 -40 -30 -16 Z" fill="#e05a6a" {0}/>'.format(LINE)
    out[8] = (f'<path d="M20 420 H620" {LINE}/>'
              + villager(300, 397, 0.95, BLUE, "dizzy", rot=-88, arms="limp")
              + villager(420, 420, 0.95, RED, "happy", flip=True, arms="down")
              + f'<path d="M398 360 L340 388" {LINE}/>' + ring_prog + heart
              + "".join(f'<circle cx="{220 + i * 18}" cy="{318 - (i % 2) * 10}" r="5" fill="{FIRE_IN}" {LINE}/>' for i in range(3)))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    for n, body in pages().items():
        with open(os.path.join(OUT, f"book_{n}.svg"), "w") as f:
            f.write(svg(body))
    print("wrote", len(pages()), "doodles to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
