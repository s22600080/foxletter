#!/usr/bin/env python3
"""Generate all 16 interconnected Metroidvania rooms in data/rooms/*.json
and verify bidirectional exit symmetry & grid uniqueness.

Coordinate system:
- Tile size: 48 px
- Room size: 40 x 24 tiles = 1920 x 1152 px
- Solid rects: [tx, ty, tw, th] in tile units
- One-way platforms: [tx, ty, tw] (18px thick)
- Spikes: [tx, ty, tw] (sits on top of ty, height 22px)
- Ghost walls: [tx, ty, tw, th] (solid when candle is ON, passable when candle is OFF)
- Entities: {t, tx, ty, ...} where (tx, ty) is feet/bottom-center in tile units
"""
import json
import os

OUT = '/home/ubuntu/foxletter/data/rooms'
os.makedirs(OUT, exist_ok=True)
W, H = 40, 24


def shell(left_open=None, right_open=None, up_open=None, down_open=None, floor_y=21, floor_gaps=None):
    """Build outer walls + floor with clean openings for exits.
    left_open/right_open: (y0, y1) tile range left open (e.g. (16, 21))
    up_open/down_open: (x0, x1) tile range left open
    floor_gaps: list of (x0, x1) gaps in floor
    """
    solids = []
    # Ceiling (y=0..2)
    if up_open:
        x0, x1 = up_open
        if x0 > 0:
            solids.append([0, 0, x0, 2])
        if x1 < W:
            solids.append([x1, 0, W - x1, 2])
    else:
        solids.append([0, 0, W, 2])

    # Left wall (x=0..2)
    if left_open:
        y0, y1 = left_open
        if y0 > 2:
            solids.append([0, 2, 2, y0 - 2])
        if y1 < H:
            solids.append([0, y1, 2, H - y1])
    else:
        solids.append([0, 2, 2, H - 2])

    # Right wall (x=38..40)
    if right_open:
        y0, y1 = right_open
        if y0 > 2:
            solids.append([W - 2, 2, 2, y0 - 2])
        if y1 < H:
            solids.append([W - 2, y1, 2, H - y1])
    else:
        solids.append([W - 2, 2, 2, H - 2])

    # Floor (y=floor_y..24) with optional down_open & floor_gaps
    gaps = list(floor_gaps or [])
    if down_open:
        gaps.append(down_open)
    gaps.sort()
    cur = 2
    for gx0, gx1 in gaps:
        if gx0 > cur:
            solids.append([cur, floor_y, gx0 - cur, H - floor_y])
        cur = max(cur, gx1)
    if cur < W - 2:
        solids.append([cur, floor_y, (W - 2) - cur, H - floor_y])
    return solids


rooms = {}

# =========================================================
# ZONE 1: 달빛 숲 (woods) — a1, a2, a3, a4
# =========================================================

# a1 (0, 1): 달빛 숲 입구 — 시작 체크포인트, 안내 유령, 상단 숨은 글자 l1('달', 이중점프/벽타기 필요)
s = shell(right_open=(16, 21))
s += [
    [13, 18, 5, 3],    # stepped mossy rock
    [25, 16, 4, 5],    # tall boulder
    [3, 9, 8, 1],      # hidden upper bough holding letter 1 (9 tiles above floor -> needs double jump!)
]
rooms['a1'] = {
    'id': 'a1', 'zone': 'woods', 'grid': [0, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[19, 15, 5], [12, 12, 4]],
    'spikes': [],
    'ghost': [],
    'exits': {'right': {'to': 'a2', 'spawn': [3.5, 21.0]}},
    'entities': [
        {'t': 'checkpoint', 'tx': 5.5, 'ty': 21.0},
        {'t': 'ghost_npc', 'tx': 10.5, 'ty': 21.0, 'dialog': 'story.ghost_a1'},
        {'t': 'letter', 'id': 'l1', 'tx': 6.0, 'ty': 9.0},
        {'t': 'imp', 'tx': 31.0, 'ty': 16.5},
    ],
    'has_checkpoint': True, 'letter_id': 'l1', 'boss_id': '',
}

# a2 (1, 1): 속삭이는 오솔길 — 기본 전투·점프 연습
s = shell(left_open=(16, 21), right_open=(16, 21), floor_gaps=[(16, 20)])
s += [
    [16, 22, 4, 2],    # sunken pit floor under spikes
    [24, 18, 4, 3],
]
rooms['a2'] = {
    'id': 'a2', 'zone': 'woods', 'grid': [1, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[9, 17, 5], [15, 15, 5], [29, 15, 5]],
    'spikes': [[16, 22, 4]],
    'ghost': [],
    'exits': {
        'left': {'to': 'a1', 'spawn': [36.5, 21.0]},
        'right': {'to': 'a3', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'doll', 'tx': 12.0, 'ty': 21.0},
        {'t': 'imp', 'tx': 21.0, 'ty': 14.0},
        {'t': 'crow', 'tx': 31.0, 'ty': 10.0},
    ],
    'has_checkpoint': False, 'letter_id': '', 'boss_id': '',
}

# a3 (2, 1): 종이 매달린 나무 — 등반해 능력 1 '바람의 깃(dash)' 획득
s = shell(left_open=(16, 21), right_open=(16, 21))
s += [
    [15, 11, 10, 1],   # high tree shrine platform
    [6, 17, 4, 4],
    [30, 17, 4, 4],
]
rooms['a3'] = {
    'id': 'a3', 'zone': 'woods', 'grid': [2, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[11, 15, 5], [24, 15, 5], [8, 13, 5], [27, 13, 5]],
    'spikes': [[16, 21, 8]],
    'ghost': [],
    'exits': {
        'left': {'to': 'a2', 'spawn': [36.5, 21.0]},
        'right': {'to': 'a4', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'ability', 'id': 'dash', 'tx': 20.0, 'ty': 11.0},
        {'t': 'imp', 'tx': 13.0, 'ty': 14.0},
        {'t': 'crow', 'tx': 26.0, 'ty': 9.0},
        {'t': 'doll', 'tx': 35.0, 'ty': 21.0},
        {'t': 'echo', 'id': 'double', 'tx': 5.0, 'ty': 21.0},
        {'t': 'checkpoint', 'tx': 2.9, 'ty': 21.0},
    ],
    'has_checkpoint': True, 'letter_id': '', 'boss_id': '',
}

# a4 (3, 1): 무너진 다리 — 넓은 가시 협곡(대시 게이트!) + 건너편 체크포인트
s = shell(left_open=(16, 21), right_open=(16, 21), floor_gaps=[(10, 29)])
s += [
    [10, 22, 19, 2],   # chasm floor with spikes
    [18, 19, 3, 3],    # narrow broken bridge pillar (jump+dash across two 8-tile spans)
]
rooms['a4'] = {
    'id': 'a4', 'zone': 'woods', 'grid': [3, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[11, 18, 2], [26, 18, 2]],
    'spikes': [[10, 22, 8], [21, 22, 8]],
    'ghost': [],
    'exits': {
        'left': {'to': 'a3', 'spawn': [36.5, 21.0]},
        'right': {'to': 'h1', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'checkpoint', 'tx': 33.5, 'ty': 21.0},
        {'t': 'crow', 'tx': 20.0, 'ty': 11.0},
    ],
    'has_checkpoint': True, 'letter_id': '', 'boss_id': '',
}

# =========================================================
# ZONE 2: 뒤바뀐 집 (house) — h1, h2, h3, h4, h5
# =========================================================

# h1 (4, 1): 뒤바뀐 집 현관 — 인형과 뒤집힌 가구 발판
s = shell(left_open=(16, 21), right_open=(16, 21))
s += [
    [12, 18, 5, 3],
    [23, 16, 6, 5],
]
rooms['h1'] = {
    'id': 'h1', 'zone': 'house', 'grid': [4, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[6, 15, 5], [17, 14, 5], [30, 15, 5]],
    'spikes': [[17, 21, 6]],
    'ghost': [],
    'exits': {
        'left': {'to': 'a4', 'spawn': [36.5, 21.0]},
        'right': {'to': 'h2', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'doll', 'tx': 9.0, 'ty': 21.0},
        {'t': 'doll', 'tx': 26.0, 'ty': 16.0},
        {'t': 'imp', 'tx': 19.5, 'ty': 11.5},
    ],
    'has_checkpoint': False, 'letter_id': '', 'boss_id': '',
}

# h2 (5, 1): 삐뚤어진 응접실 — 집 허브, 체크포인트, 유령 힌트, 천장 다락 입구(이중점프 게이트)
s = shell(left_open=(16, 21), right_open=(16, 21), up_open=(17, 23))
s += [
    [14, 14, 4, 1],    # mid chandelier shelf (y=14)
    [22, 14, 4, 1],
    [13, 8, 4, 1],     # upper attic approach (6 tiles above y=14 -> needs double jump!)
    [23, 8, 4, 1],
]
rooms['h2'] = {
    'id': 'h2', 'zone': 'house', 'grid': [5, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[8, 18, 5], [27, 18, 5], [18, 5, 4]],
    'spikes': [],
    'ghost': [],
    'exits': {
        'left': {'to': 'h1', 'spawn': [36.5, 21.0]},
        'right': {'to': 'h4', 'spawn': [3.5, 21.0]},
        'up': {'to': 'h3', 'spawn': [16.0, 17.8]},
    },
    'entities': [
        {'t': 'checkpoint', 'tx': 19.5, 'ty': 21.0},
        {'t': 'ghost_npc', 'tx': 24.0, 'ty': 21.0, 'dialog': 'story.ghost_h2'},
        {'t': 'doll', 'tx': 32.0, 'ty': 21.0},
    ],
    'has_checkpoint': True, 'letter_id': '', 'boss_id': '',
}

# h3 (5, 0): 먼지 낀 다락방 — 능력 3 '가시 덩굴(climb)' & 글자 2 '님'(벽타기)
s = shell(down_open=(17, 23))
s += [
    [4, 14, 8, 1],     # left attic beam holding climb ability
    [28, 14, 8, 1],    # right attic beam
    [32, 6, 6, 1],     # high ceiling ledge holding letter 2 (climb right wall!)
    [27, 6, 1, 9],     # vertical wall shaft for wall-jump practice
]
rooms['h3'] = {
    'id': 'h3', 'zone': 'house', 'grid': [5, 0],
    'size': [W, H],
    'solid': s,
    'platform': [[14, 18, 4], [22, 18, 4], [14, 11, 10]],
    'spikes': [[6, 21, 9], [25, 21, 9]],
    'ghost': [],
    'exits': {
        'down': {'to': 'h2', 'spawn': [20.0, 5.0]},
    },
    'entities': [
        {'t': 'ability', 'id': 'climb', 'tx': 7.5, 'ty': 14.0},
        {'t': 'letter', 'id': 'l2', 'tx': 35.0, 'ty': 6.0},
        {'t': 'crow', 'tx': 18.0, 'ty': 8.0},
        {'t': 'imp', 'tx': 32.0, 'ty': 13.0},
    ],
    'has_checkpoint': False, 'letter_id': 'l2', 'boss_id': '',
}

# h4 (6, 1): 찻잔의 연회장 — 보스 1 '금 간 찻잔 숙녀' -> 능력 2 '홀씨 깃(double)'
s = shell(left_open=(16, 21), right_open=(16, 21))
rooms['h4'] = {
    'id': 'h4', 'zone': 'house', 'grid': [6, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[8, 16, 6], [26, 16, 6], [17, 13, 6]],
    'spikes': [],
    'ghost': [],
    'exits': {
        'left': {'to': 'h2', 'spawn': [36.5, 21.0]},
        'right': {'to': 'h5', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'boss', 'id': 'teacup_lady', 'tx': 29.0, 'ty': 21.0, 'reward': 'double'},
    ],
    'has_checkpoint': False, 'letter_id': '', 'boss_id': 'teacup_lady',
}

# h5 (7, 1): 거울 복도 — 벽타기(climb) 벽을 넘어 지하 샤프트(down -> c1)로 하강! (소프트록 방지)
s = shell(left_open=(16, 21), down_open=(31, 37))
s += [
    [22, 9, 2, 12],    # tall mirror divider wall (12 tiles tall! Climb/wall-jump required to cross to cellar shaft)
    [13, 14, 2, 7],    # opposite wall for wall-jump chimney
    [24, 15, 7, 6],    # elevated balcony before cellar drop
]
rooms['h5'] = {
    'id': 'h5', 'zone': 'house', 'grid': [7, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[6, 17, 5], [24, 11, 5], [31, 16, 6]],
    'spikes': [],
    'ghost': [],
    'exits': {
        'left': {'to': 'h4', 'spawn': [36.5, 21.0]},
        'down': {'to': 'c1', 'spawn': [34.0, 5.0]},
    },
    'entities': [
        {'t': 'doll', 'tx': 9.0, 'ty': 21.0},
        {'t': 'ghost', 'tx': 27.0, 'ty': 13.0},
    ],
    'has_checkpoint': False, 'letter_id': '', 'boss_id': '',
}

# =========================================================
# ZONE 3: 촛불 지하실 (cellar) — c1, c2, c3
# =========================================================

# c1 (7, 2): 촛불 창고 — h5와 수직 연결, 체크포인트, 유령 힌트
s = shell(right_open=(16, 21), up_open=(31, 37))
s += [
    [28, 6, 2, 12],    # chimney wall so player can wall-jump back up to h5 cleanly
]
rooms['c1'] = {
    'id': 'c1', 'zone': 'cellar', 'grid': [7, 2],
    'size': [W, H],
    'solid': s,
    'platform': [[31, 17, 6], [31, 11, 6], [10, 17, 6], [18, 14, 6]],
    'spikes': [[4, 21, 5]],
    'ghost': [],
    'exits': {
        'up': {'to': 'h5', 'spawn': [34.0, 15.5]},
        'right': {'to': 'c2', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'checkpoint', 'tx': 13.0, 'ty': 21.0},
        {'t': 'ghost_npc', 'tx': 18.0, 'ty': 21.0, 'dialog': 'story.ghost_c1'},
        {'t': 'imp', 'tx': 22.0, 'ty': 12.0},
        {'t': 'doll', 'tx': 25.0, 'ty': 21.0},
    ],
    'has_checkpoint': True, 'letter_id': '', 'boss_id': '',
}

# c2 (8, 2): 시계추의 지하실 — 보스 2 '시계추 기사' -> 능력 4 '까만 초(candle)'
s = shell(left_open=(16, 21), right_open=(16, 21))
rooms['c2'] = {
    'id': 'c2', 'zone': 'cellar', 'grid': [8, 2],
    'size': [W, H],
    'solid': s,
    'platform': [[9, 16, 6], [25, 16, 6], [17, 12, 6]],
    'spikes': [],
    'ghost': [],
    'exits': {
        'left': {'to': 'c1', 'spawn': [36.5, 21.0]},
        'right': {'to': 'c3', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'boss', 'id': 'pendulum_knight', 'tx': 29.0, 'ty': 21.0, 'reward': 'candle'},
    ],
    'has_checkpoint': False, 'letter_id': '', 'boss_id': 'pendulum_knight',
}

# c3 (9, 2): 유령이 스미는 벽 — 까만 초로 촛불 끄고 유령 벽 통과! 글자 3 '도' + 위쪽 t1 연결
s = shell(left_open=(16, 21), up_open=(31, 37))
s += [
    [16, 2, 2, 14],    # upper stone bulkhead above main ghost gate
    [22, 11, 8, 1],    # hidden chamber floor for letter 3
    [22, 2, 8, 1],
    [29, 2, 1, 10],    # seals right side of hidden chamber; left side is a ghost wall!
    [28, 13, 2, 6],    # wall-jump pillar toward tower exit
]
rooms['c3'] = {
    'id': 'c3', 'zone': 'cellar', 'grid': [9, 2],
    'size': [W, H],
    'solid': s,
    'platform': [[8, 17, 6], [10, 12, 5], [31, 16, 6], [31, 10, 6]],
    'spikes': [[20, 21, 5]],
    'ghost': [
        [16, 16, 2, 5],   # main ghost gate across hallway (candle OFF to pass!)
        [22, 3, 1, 8],    # secret ghost wall guarding letter 3
    ],
    'exits': {
        'left': {'to': 'c2', 'spawn': [36.5, 21.0]},
        'up': {'to': 't1', 'spawn': [34.0, 17.8]},
    },
    'entities': [
        {'t': 'letter', 'id': 'l3', 'tx': 26.0, 'ty': 11.0},
        {'t': 'ghost', 'tx': 12.0, 'ty': 16.0},
        {'t': 'ghost', 'tx': 26.0, 'ty': 19.0},
    ],
    'has_checkpoint': False, 'letter_id': 'l3', 'boss_id': '',
}

# =========================================================
# ZONE 4: 시계탑 (tower) — t1, t2, t3, f1
# =========================================================

# t1 (9, 1): 시계탑 아래층 — 수직 등반 + 체크포인트
s = shell(down_open=(31, 37), up_open=(17, 23))
s += [
    [10, 15, 8, 1],
    [22, 11, 8, 1],
    [6, 7, 9, 1],
    [25, 6, 2, 6],
]
rooms['t1'] = {
    'id': 't1', 'zone': 'tower', 'grid': [9, 1],
    'size': [W, H],
    'solid': s,
    'platform': [[31, 18, 6], [20, 18, 6], [14, 10, 6], [17, 5, 6]],
    'spikes': [[12, 21, 10]],
    'ghost': [[18, 15, 4, 1]],
    'exits': {
        'down': {'to': 'c3', 'spawn': [34.0, 9.5]},
        'up': {'to': 't2', 'spawn': [16.0, 21.0]},
    },
    'entities': [
        {'t': 'checkpoint', 'tx': 6.0, 'ty': 21.0},
        {'t': 'crow', 'tx': 16.0, 'ty': 13.0},
        {'t': 'imp', 'tx': 26.0, 'ty': 9.0},
    ],
    'has_checkpoint': True, 'letter_id': '', 'boss_id': '',
}

# t2 (9, 0): 톱니바퀴 방 — 공중 대시/이중점프 챌린지 + 글자 4 '자'
s = shell(down_open=(17, 23), right_open=(16, 21), floor_gaps=[(7, 15), (24, 32)])
s += [
    [7, 22, 8, 2],
    [24, 22, 8, 2],
    [4, 9, 7, 1],      # upper left gear deck holding letter 4
]
rooms['t2'] = {
    'id': 't2', 'zone': 'tower', 'grid': [9, 0],
    'size': [W, H],
    'solid': s,
    'platform': [[10, 17, 5], [25, 17, 5], [16, 13, 6], [12, 10, 4]],
    'spikes': [[7, 22, 8], [24, 22, 8]],
    'ghost': [[10, 4, 1, 5]],
    'exits': {
        'down': {'to': 't1', 'spawn': [20.0, 4.5]},
        'right': {'to': 't3', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'letter', 'id': 'l4', 'tx': 6.5, 'ty': 9.0},
        {'t': 'crow', 'tx': 19.0, 'ty': 8.0},
        {'t': 'ghost', 'tx': 28.0, 'ty': 15.0},
        {'t': 'imp', 'tx': 34.0, 'ty': 17.0},
    ],
    'has_checkpoint': False, 'letter_id': 'l4', 'boss_id': '',
}

# t3 (10, 0): 종이 울리는 방 — 최종 보스 직전 체크포인트, 유령 NPC, 글자 5 '요'(유령 벽 뒤)
s = shell(left_open=(16, 21), right_open=(16, 21))
s += [
    [13, 10, 14, 1],   # bell tower belfry ledge
    [13, 2, 1, 8],
    [26, 2, 1, 8],
]
rooms['t3'] = {
    'id': 't3', 'zone': 'tower', 'grid': [10, 0],
    'size': [W, H],
    'solid': s,
    'platform': [[7, 17, 5], [28, 17, 5], [7, 12, 5], [28, 12, 5]],
    'spikes': [],
    'ghost': [[14, 10, 12, 1]],  # Actually let's place ghost wall on the left/right entry to the belfry:
    'exits': {
        'left': {'to': 't2', 'spawn': [36.5, 21.0]},
        'right': {'to': 'f1', 'spawn': [3.5, 21.0]},
    },
    'entities': [
        {'t': 'checkpoint', 'tx': 18.0, 'ty': 21.0},
        {'t': 'ghost_npc', 'tx': 24.0, 'ty': 21.0, 'dialog': 'story.ghost_t3'},
        {'t': 'letter', 'id': 'l5', 'tx': 20.0, 'ty': 10.0},
    ],
    'has_checkpoint': True, 'letter_id': 'l5', 'boss_id': '',
}
# Fix t3 belfry walls so the side doors into the belfry are ghost walls!
rooms['t3']['solid'] = shell(left_open=(16, 21), right_open=(16, 21)) + [
    [14, 10, 12, 1],
    [14, 2, 1, 3],
    [25, 2, 1, 3],
]
rooms['t3']['ghost'] = [
    [14, 5, 1, 5],
    [25, 5, 1, 5],
]

# f1 (11, 0): 달빛 꼭대기 · 숨바꼭질의 방 — 최종 보스 '숨바꼭질 마녀' -> 언니 구출 엔딩!
s = shell(left_open=(16, 21))
rooms['f1'] = {
    'id': 'f1', 'zone': 'tower', 'grid': [11, 0],
    'size': [W, H],
    'solid': s,
    'platform': [[7, 16, 6], [27, 16, 6], [16, 13, 8]],
    'spikes': [],
    'ghost': [],
    'exits': {
        'left': {'to': 't3', 'spawn': [36.5, 21.0]},
    },
    'entities': [
        {'t': 'boss', 'id': 'witch', 'tx': 29.0, 'ty': 21.0, 'reward': ''},
        {'t': 'sister', 'tx': 33.5, 'ty': 21.0},
    ],
    'has_checkpoint': False, 'letter_id': '', 'boss_id': 'witch',
}

# --- Validate graph symmetry, uniqueness & write ---
opp = {'left': 'right', 'right': 'left', 'up': 'down', 'down': 'up'}
grids = {}
for rid, r in rooms.items():
    g = tuple(r['grid'])
    assert g not in grids, f'Duplicate grid {g} for {rid} and {grids[g]}'
    grids[g] = rid
    for d, ex in r['exits'].items():
        target = rooms[ex['to']]
        assert opp[d] in target['exits'] and target['exits'][opp[d]]['to'] == rid, \
            f'Asymmetric exit {rid}.{d} -> {ex["to"]}'

# BFS from a1 to confirm all 16 rooms are connected
seen = set()
q = ['a1']
while q:
    cur = q.pop(0)
    if cur in seen:
        continue
    seen.add(cur)
    for ex in rooms[cur]['exits'].values():
        q.append(ex['to'])
assert len(seen) == len(rooms) == 16, f'Disconnected rooms: {set(rooms) - seen}'

# Write JSON files
index = []
for rid, r in rooms.items():
    with open(f'{OUT}/{rid}.json', 'w', encoding='utf-8') as f:
        json.dump(r, f, ensure_ascii=False, indent=2)
    index.append({
        'id': rid,
        'zone': r['zone'],
        'grid': r['grid'],
        'exits': {k: v['to'] for k, v in r['exits'].items()},
        'has_checkpoint': r['has_checkpoint'],
        'letter_id': r['letter_id'],
        'boss_id': r['boss_id'],
    })

with open(f'{OUT}/index.json', 'w', encoding='utf-8') as f:
    json.dump({'version': 1, 'tile_size': 48, 'rooms': index}, f, ensure_ascii=False, indent=2)

print(f'Generated & verified {len(rooms)} interconnected rooms in {OUT}')
