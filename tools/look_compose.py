# 把頭從舊立繪拆出來，接到五款共用身體上，再寫回 portrait.png。
# 身體不跟位置走。膚色是四組固定色。源頭放在 tools/look/heads。
from __future__ import annotations

import json
import random
import shutil
from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
CHAR_DIR = ROOT / "assets" / "characters"
LOOK_DIR = ROOT / "tools" / "look"
HEAD_DIR = LOOK_DIR / "heads"
BODY_DIR = LOOK_DIR / "bodies"
BACKUP_DIR = Path.home() / "AppData" / "Local" / "Temp" / "le-portrait-backup"

BODY_ORDER = ("compact", "regular", "lanky", "broad", "tower")
# 相對 k_jun 身體的寬、高。頭的像素大小不跟著縮放。
SCALES = {
    "compact": (0.86, 0.74),
    "regular": (1.00, 1.00),
    "lanky": (0.82, 1.16),
    "broad": (1.26, 0.96),
    "tower": (1.32, 1.18),
}
SKIN_ORDER = ("fair", "tan", "brown", "deep")
# 臉的中間色。陰影和亮面保留每張圖自己的明暗差。
SKIN_MID = {
    "fair": (236, 186, 140),
    "tan": (214, 150, 96),
    "brown": (164, 102, 64),
    "deep": (108, 68, 44),
}
FACE_WIDTH = 210
OVERLAP = 14
MARGIN = 36
SOURCE_BODY = "k_jun"
PINNED = {"qb_shou": ("regular", "fair")}


def is_skin(r: int, g: int, b: int, a: int) -> bool:
    if a < 20 or r < 120 or g < 45:
        return False
    # 酒紅球衣是深紅，膚色的綠通道不會那麼低。
    if g * 2 < r or r - g < 12 or b > r - 15:
        return False
    if r > 245 and g > 220 and b > 200:
        return False
    return True


def is_jersey(r: int, g: int, b: int, a: int) -> bool:
    if a < 20 or b < 110 or r > 120:
        return False
    if b - g < 28 or b - r < 45:
        return False
    return True


def is_cloth(r: int, g: int, b: int, a: int) -> bool:
    # 酒紅球衣。亮紅髮的紅比較高，不會落在這段。
    if a < 20 or r < 70 or r > 170 or g > 75 or b > 90:
        return False
    if g * 2 >= r or b > r:
        return False
    return True


def is_outline(r: int, g: int, b: int, a: int) -> bool:
    return a > 16 and r < 48 and g < 48 and b < 48


def is_white(r: int, g: int, b: int, a: int) -> bool:
    return a > 20 and r > 220 and g > 220 and b > 220


def opaque_bbox(im: Image.Image) -> tuple[int, int, int, int]:
    w, h = im.size
    px = im.load()
    minx, miny, maxx, maxy = w, h, 0, 0
    found = False
    for y in range(h):
        for x in range(w):
            if px[x, y][3] > 16:
                found = True
                if x < minx:
                    minx = x
                if y < miny:
                    miny = y
                if x > maxx:
                    maxx = x
                if y > maxy:
                    maxy = y
    if not found:
        raise RuntimeError("empty image")
    return minx, miny, maxx, maxy


def is_face_skin(r: int, g: int, b: int, a: int) -> bool:
    # 要接到偏橘的膚色，同時避開金髮（綠通道太接近紅）。
    if a < 20 or r < 160 or g < 90 or b < 36:
        return False
    if not (r > g > b):
        return False
    if r - b < 40 or g > r * 0.8:
        return False
    return True


def face_metrics(im: Image.Image) -> tuple[int, int, int, int, int]:
    """下巴、頸口、臉的中心與左右。頸口以下留給身體。"""
    w, h = im.size
    px = im.load()
    minx, miny, maxx, maxy = opaque_bbox(im)
    bw = maxx - minx + 1
    bh = maxy - miny + 1
    cx0 = minx + int(bw * 0.30)
    cx1 = minx + int(bw * 0.70)
    rows: list[tuple[int, list[int]]] = []
    for y in range(miny, miny + int(bh * 0.42)):
        center = [x for x in range(cx0, cx1) if is_face_skin(*px[x, y])]
        rows.append((y, center))
    # 一段連續的臉。頭頂一小撮金髮不算。
    runs: list[list[tuple[int, list[int]]]] = []
    current: list[tuple[int, list[int]]] = []
    gap = 0
    for item in rows:
        if len(item[1]) >= 12:
            current.append(item)
            gap = 0
        elif current:
            gap += 1
            if gap > 4:
                runs.append(current)
                current = []
                gap = 0
    if current:
        runs.append(current)
    runs = [
        run
        for run in runs
        if max(len(row) for _y, row in run) >= 18
        and (run[-1][0] - run[0][0] > bh * 0.045 or run[0][0] - miny > bh * 0.06)
    ]
    if not runs:
        chin = miny + int(bh * 0.22)
        return chin, chin, (minx + maxx) // 2, minx, maxx, miny
    face = max(runs, key=lambda run: max(len(row) for _y, row in run))
    chin = face[-1][0]
    forehead = face[0][0]
    lower = face[len(face) // 2 :]
    xs = [x for _y, row in lower for x in row]
    left, right = min(xs), max(xs)
    face_cx = (left + right) // 2
    cut = chin
    neck_half = max(8, (right - left) // 3)
    for y in range(chin + 1, min(h, chin + int(bh * 0.045) + 1)):
        jersey = sum(1 for x in range(left, right + 1) if is_jersey(*px[x, y]))
        skin = sum(
            1
            for x in range(face_cx - neck_half, face_cx + neck_half + 1)
            if 0 <= x < w and is_skin(*px[x, y])
        )
        if jersey > 12 and jersey > skin:
            break
        if skin >= 4:
            cut = y
        else:
            break
    return chin, cut, face_cx, left, right, forehead


def extract_head(im: Image.Image) -> tuple[Image.Image, int, int, tuple[int, int, int]]:
    w, h = im.size
    px = im.load()
    _minx, miny, _maxx, maxy = opaque_bbox(im)
    chin, cut, face_cx, left, right, forehead = face_metrics(im)
    bh = maxy - miny + 1
    face_half = max(8, (right - left) // 2)
    ear = max(6, int(face_half * 0.35))
    neck_half = max(8, int(face_half * 0.85))
    hair_drop = max(8, int((chin - forehead) * 0.18))
    # 額頭用臉部那一段的起點。耳邊一顆假膚色會把頭髮切掉。
    seed_y = min(chin, forehead + max(0, (chin - forehead) // 5))
    seed = (face_cx, seed_y)
    if not (0 <= seed[0] < w and is_face_skin(*px[seed[0], seed[1]])):
        found = False
        for y in range(forehead, min(h, chin + 1)):
            for x in range(left, right + 1):
                if 0 <= x < w and is_face_skin(*px[x, y]):
                    seed = (x, y)
                    found = True
                    break
            if found:
                break
        if not found:
            raise RuntimeError("no face seed")
    mask = bytearray(w * h)
    q: deque[tuple[int, int]] = deque([seed])
    mask[seed[1] * w + seed[0]] = 1
    # 額頭以上才把整塊連通的像素當頭髮。護肩在臉旁邊，不要從眼睛那一列漫進去。
    face_top = forehead
    eye_y = seed[1]
    while q:
        x, y = q.popleft()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if nx < 0 or ny < 0 or nx >= w or ny >= h or ny > eye_y:
                continue
            i = ny * w + nx
            if mask[i]:
                continue
            r, g, b, a = px[nx, ny]
            if a < 16:
                continue
            if ny < face_top:
                if is_skin(r, g, b, a) and not (left - ear <= nx <= right + ear):
                    continue
                mask[i] = 1
                q.append((nx, ny))
                continue
            if is_skin(r, g, b, a) and left - ear <= nx <= right + ear:
                mask[i] = 1
                q.append((nx, ny))
    hair_counts: dict[tuple[int, int, int], int] = {}
    for y in range(max(0, face_top)):
        row = y * w
        for x in range(w):
            if not mask[row + x]:
                continue
            r, g, b, a = px[x, y]
            if a < 16 or is_skin(r, g, b, a) or is_outline(r, g, b, a):
                continue
            key = (r // 24, g // 24, b // 24)
            hair_counts[key] = hair_counts.get(key, 0) + 1
    # 額頭以上只出現幾顆的顏色多半是球衣抗鋸齒，不要拿來把整件球衣漫進來。
    hair = {key for key, count in hair_counts.items() if count >= 16}
    hair_x0, hair_x1 = w, 0
    for y in range(face_top):
        row = y * w
        for x in range(w):
            if not mask[row + x]:
                continue
            r, g, b, a = px[x, y]
            if a < 16 or is_skin(r, g, b, a):
                continue
            if x < hair_x0:
                hair_x0 = x
            if x > hair_x1:
                hair_x1 = x
    if hair_x1 < hair_x0:
        hair_x0, hair_x1 = left, right
    q = deque()
    for y in range(h):
        row = y * w
        for x in range(w):
            if mask[row + x]:
                q.append((x, y))
    while q:
        x, y = q.popleft()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if nx < 0 or ny < 0 or nx >= w or ny >= h or ny > chin:
                continue
            i = ny * w + nx
            if mask[i]:
                continue
            r, g, b, a = px[nx, ny]
            if a < 16:
                continue
            # 下巴以上、頭髮寬度裡的像素都是頭。深色頭髮和眼珠會被誤判成球衣。
            in_head = ny <= chin and (
                hair_x0 - 6 <= nx <= hair_x1 + 6 or left - ear <= nx <= right + ear
            )
            if in_head:
                mask[i] = 1
                q.append((nx, ny))
                continue
            if is_outline(r, g, b, a) or is_jersey(r, g, b, a) or is_cloth(r, g, b, a):
                continue
            if is_skin(r, g, b, a):
                if ny <= cut and abs(nx - face_cx) <= neck_half:
                    mask[i] = 1
                    q.append((nx, ny))
                continue
            if (r // 24, g // 24, b // 24) in hair:
                mask[i] = 1
                q.append((nx, ny))
    hair_left, hair_right = w, 0
    for y in range(chin + 1):
        row = y * w
        for x in range(w):
            if not mask[row + x]:
                continue
            r, g, b, a = px[x, y]
            if a < 16 or is_skin(r, g, b, a) or is_outline(r, g, b, a):
                continue
            if (r // 24, g // 24, b // 24) not in hair:
                continue
            if x < hair_left:
                hair_left = x
            if x > hair_right:
                hair_right = x
    if hair_right < hair_left:
        hair_left, hair_right = left, right
    # 臉寬以外的深色頭髮。只接已經進頭的像素，不順著外框爬到護肩。
    for _ in range(32):
        extra: list[tuple[int, int]] = []
        x_from = max(0, hair_left - 2)
        x_to = min(w, hair_right + 3)
        for y in range(chin + 1):
            row = y * w
            for x in range(x_from, x_to):
                if mask[row + x]:
                    continue
                r, g, b, a = px[x, y]
                if a < 16:
                    continue
                if any(
                    mask[yy * w + xx]
                    for xx, yy in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))
                    if 0 <= xx < w and 0 <= yy < h
                ):
                    extra.append((x, y))
        if not extra:
            break
        for x, y in extra:
            mask[y * w + x] = 1
    # 只有跟頭髮同色、而且還在頭髮寬度裡的部分可以垂到衣領上。
    hang: list[tuple[int, int]] = []
    for y in range(chin + 1, min(h, chin + hair_drop + 1)):
        for x in range(max(0, hair_left - 8), min(w, hair_right + 9)):
            r, g, b, a = px[x, y]
            if a < 16 or is_skin(r, g, b, a) or is_jersey(r, g, b, a) or is_cloth(r, g, b, a):
                continue
            if is_outline(r, g, b, a):
                continue
            if (r // 24, g // 24, b // 24) not in hair:
                continue
            # 要接得上已經算進頭的像素。
            if any(mask[yy * w + xx] for xx, yy in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)) if 0 <= xx < w and 0 <= yy < h):
                mask[y * w + x] = 1
                hang.append((x, y))
    for x, y in hang:
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if nx < 0 or ny < 0 or nx >= w or ny >= h or ny > chin + hair_drop:
                continue
            if mask[ny * w + nx]:
                continue
            if is_outline(*px[nx, ny]):
                mask[ny * w + nx] = 1
    # 下巴上的深色鬍子。只限臉的寬度，不把護肩或號碼帶進來。
    beard_bottom = min(h - 1, chin + max(6, int(bh * 0.035)))
    for _ in range(8):
        added = False
        for y in range(chin + 1, beard_bottom + 1):
            for x in range(left, right + 1):
                i = y * w + x
                if mask[i]:
                    continue
                r, g, b, a = px[x, y]
                if a < 16 or is_jersey(r, g, b, a) or is_skin(r, g, b, a):
                    continue
                if max(r, g, b) >= 90:
                    continue
                if not any(
                    mask[yy * w + xx]
                    for xx, yy in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))
                    if 0 <= xx < w and 0 <= yy < h
                ):
                    continue
                mask[i] = 1
                added = True
        if not added:
            break
    # 頸子的皮膚接到衣領。
    for y in range(chin, min(h, cut + 1)):
        for x in range(face_cx - neck_half, face_cx + neck_half + 1):
            if 0 <= x < w and is_skin(*px[x, y]):
                mask[y * w + x] = 1
    grow: list[tuple[int, int]] = []
    for y in range(min(h, chin + hair_drop + 1)):
        row = y * w
        for x in range(w):
            if not mask[row + x]:
                continue
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if nx < 0 or ny < 0 or nx >= w or ny >= h or mask[ny * w + nx]:
                    continue
                # 臉和頭髮外面的黑邊多半是護肩留下的一圈，不要補上去。
                if is_outline(*px[nx, ny]) and (
                    ny <= chin
                    or hair_left - 2 <= nx <= hair_right + 2
                    or left - ear <= nx <= right + ear
                ):
                    grow.append((nx, ny))
    for x, y in grow:
        mask[y * w + x] = 1
    # 下巴以下若有一塊不相連的皮膚，接點會被拉到那裡，頭就浮在衣領上。
    # 頭髮裡的小空隙不算，否則尖髮會把整張臉切掉。
    last = -1
    limit = -1
    for y in range(h):
        row = y * w
        count = sum(mask[row + x] for x in range(w))
        if count < 6:
            continue
        if last >= 0 and y - last > 4 and y > chin:
            break
        last = y
        limit = y
    if limit >= 0:
        for y in range(limit + 1, h):
            row = y * w
            for x in range(w):
                mask[row + x] = 0
    xs: list[int] = []
    ys: list[int] = []
    skin_pts: list[tuple[int, int, int]] = []
    neck_bottom = 0
    neck_xs: list[int] = []
    for y in range(h):
        row = y * w
        for x in range(w):
            if not mask[row + x]:
                continue
            r, g, b, a = px[x, y]
            if is_jersey(r, g, b, a) and y > chin:
                mask[row + x] = 0
                continue
            xs.append(x)
            ys.append(y)
            if is_skin(r, g, b, a):
                skin_pts.append((r, g, b))
                if abs(x - face_cx) <= neck_half and y >= neck_bottom:
                    if y > neck_bottom:
                        neck_bottom = y
                        neck_xs = [x]
                    else:
                        neck_xs.append(x)
    if not xs:
        raise RuntimeError("empty head")
    x0, y0, x1, y1 = min(xs), min(ys), max(xs), max(ys)
    head = Image.new("RGBA", (x1 - x0 + 1, y1 - y0 + 1), (0, 0, 0, 0))
    dst = head.load()
    for y in range(y0, y1 + 1):
        row = y * w
        for x in range(x0, x1 + 1):
            if mask[row + x]:
                dst[x - x0, y - y0] = px[x, y]
    if neck_xs:
        join_x = (min(neck_xs) + max(neck_xs)) // 2 - x0
        join_y = neck_bottom - y0
    else:
        join_x = face_cx - x0
        join_y = min(head.height - 1, max(0, cut - y0))
    if skin_pts:
        skin_pts.sort(key=lambda c: c[0] + c[1] + c[2])
        median = skin_pts[len(skin_pts) // 2]
    else:
        median = SKIN_MID["fair"]
    return head, join_x, join_y, median


def face_width(head: Image.Image) -> int:
    px = head.load()
    minx, maxx = head.width, 0
    found = False
    for y in range(head.height):
        for x in range(head.width):
            r, g, b, a = px[x, y]
            if is_skin(r, g, b, a):
                found = True
                if x < minx:
                    minx = x
                if x > maxx:
                    maxx = x
    if not found:
        return max(1, head.width // 2)
    return max(1, maxx - minx + 1)


def scale_head(head: Image.Image, join_x: int, join_y: int, median: tuple[int, int, int]):
    width = face_width(head)
    scale = FACE_WIDTH / float(width)
    nw = max(1, int(round(head.width * scale)))
    nh = max(1, int(round(head.height * scale)))
    scaled = head.resize((nw, nh), Image.Resampling.NEAREST)
    return (
        scaled,
        int(round(join_x * scale)),
        int(round(join_y * scale)),
        median,
    )


def recolor(im: Image.Image, median: tuple[int, int, int], skin: str) -> Image.Image:
    target = SKIN_MID[skin]
    out = im.copy()
    px = out.load()
    mr, mg, mb = median
    tr, tg, tb = target
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a < 20 or not is_skin(r, g, b, a):
                continue
            if abs(r - mr) + abs(g - mg) + abs(b - mb) > 150:
                continue
            px[x, y] = (
                max(0, min(255, tr + r - mr)),
                max(0, min(255, tg + g - mg)),
                max(0, min(255, tb + b - mb)),
                a,
            )
    return out


def strip_number(body: Image.Image) -> Image.Image:
    """用號碼上方一列乾淨的球衣，連同中間的亮面，蓋掉胸前號碼。"""
    w, h = body.size
    px = body.load()
    x0, x1 = int(w * 0.30), int(w * 0.70)
    y0, y1 = int(h * 0.07), int(h * 0.25)
    xs: list[int] = []
    ys: list[int] = []
    for y in range(y0, y1):
        for x in range(x0, x1):
            if is_white(*px[x, y]):
                xs.append(x)
                ys.append(y)
    if len(xs) < 30:
        return body
    pad = 8
    bx0 = max(0, min(xs) - pad)
    by0 = max(0, min(ys) - pad)
    bx1 = min(w - 1, max(xs) + pad)
    by1 = min(h - 1, max(ys) + pad)
    source_y = max(0, by0 - 6)
    out = body.copy()
    dst = out.load()
    for y in range(by0, by1 + 1):
        for x in range(bx0, bx1 + 1):
            dst[x, y] = px[x, source_y]
    return out


def body_from_portrait(im: Image.Image) -> Image.Image:
    _chin, cut, _cx, _left, _right = face_metrics(im)
    w, h = im.size
    src = im.load()
    body = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dst = body.load()
    minx, _miny, maxx, maxy = opaque_bbox(im)
    for y in range(cut, maxy + 1):
        for x in range(minx, maxx + 1):
            r, g, b, a = src[x, y]
            if a > 16:
                dst[x, y] = (r, g, b, a)
    bbox = opaque_bbox(body)
    cropped = body.crop((bbox[0], bbox[1], bbox[2] + 1, bbox[3] + 1))
    return strip_number(cropped)


def scale_body(body: Image.Image, sx: float, sy: float) -> Image.Image:
    nw = max(1, int(round(body.width * sx)))
    nh = max(1, int(round(body.height * sy)))
    return body.resize((nw, nh), Image.Resampling.NEAREST)


def collar_anchor(body: Image.Image) -> tuple[int, int]:
    px = body.load()
    pts: list[tuple[int, int]] = []
    for y in range(min(18, body.height)):
        for x in range(body.width):
            if px[x, y][3] > 16:
                pts.append((x, y))
    if not pts:
        return body.width // 2, 0
    top = min(p[1] for p in pts)
    band = [p for p in pts if p[1] <= top + 6]
    xs = [p[0] for p in band]
    return (min(xs) + max(xs)) // 2, top


def feet_point(body: Image.Image) -> tuple[int, int]:
    px = body.load()
    bottom = 0
    xs: list[int] = []
    for y in range(body.height - 1, -1, -1):
        row = [x for x in range(body.width) if px[x, y][3] > 16]
        if row:
            bottom = y
            xs = row
            break
    # 取腳底那幾列的中心，避免一隻鞋比較長。
    band: list[int] = []
    for y in range(bottom, max(-1, bottom - 8), -1):
        band.extend(x for x in range(body.width) if px[x, y][3] > 16)
    if not band:
        return body.width // 2, body.height - 1
    return (min(band) + max(band)) // 2, bottom


def character_ids() -> list[str]:
    return sorted(p.parent.name for p in CHAR_DIR.glob("*/portrait.png"))


def assignment_for(ids: list[str]) -> dict[str, dict[str, str]]:
    path = LOOK_DIR / "assignment.json"
    if path.exists():
        data = json.loads(path.read_text(encoding="utf-8"))
        return data
    rng = random.Random(11)
    pool = [i for i in ids if i not in PINNED]
    rng.shuffle(pool)
    out: dict[str, dict[str, str]] = {}
    for index, uid in enumerate(pool):
        out[uid] = {
            "body": BODY_ORDER[index % len(BODY_ORDER)],
            "skin": SKIN_ORDER[(index // len(BODY_ORDER)) % len(SKIN_ORDER)],
        }
    for uid, (body, skin) in PINNED.items():
        if uid in ids:
            out[uid] = {"body": body, "skin": skin}
    return out


def backup_originals(ids: list[str]) -> None:
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    for uid in ids:
        src = CHAR_DIR / uid / "portrait.png"
        dst = BACKUP_DIR / uid / "portrait.png"
        if dst.exists():
            continue
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)


def original_portrait(uid: str) -> Image.Image:
    path = BACKUP_DIR / uid / "portrait.png"
    if not path.exists():
        path = CHAR_DIR / uid / "portrait.png"
    return Image.open(path).convert("RGBA")


def ensure_head(uid: str) -> dict:
    meta_path = HEAD_DIR / f"{uid}.json"
    png_path = HEAD_DIR / f"{uid}.png"
    if meta_path.exists() and png_path.exists():
        return json.loads(meta_path.read_text(encoding="utf-8"))
    head, join_x, join_y, median = extract_head(original_portrait(uid))
    HEAD_DIR.mkdir(parents=True, exist_ok=True)
    head.save(png_path)
    meta = {
        "join": [join_x, join_y],
        "skin_median": list(median),
        "face_width": face_width(head),
    }
    meta_path.write_text(json.dumps(meta), encoding="utf-8")
    return meta


def ensure_bodies() -> dict[str, Image.Image]:
    BODY_DIR.mkdir(parents=True, exist_ok=True)
    base_path = BODY_DIR / "regular.png"
    if not base_path.exists():
        base = body_from_portrait(original_portrait(SOURCE_BODY))
        base.save(base_path)
    base = Image.open(base_path).convert("RGBA")
    bodies = {}
    for name, (sx, sy) in SCALES.items():
        path = BODY_DIR / f"{name}.png"
        if name == "regular":
            image = base
        elif path.exists():
            image = Image.open(path).convert("RGBA")
        else:
            image = scale_body(base, sx, sy)
            image.save(path)
        bodies[name] = image
    if not (BODY_DIR / "compact.png").exists():
        for name, image in bodies.items():
            if name != "regular":
                image.save(BODY_DIR / f"{name}.png")
    return bodies


def load_head_record(uid: str) -> tuple[Image.Image, int, int, tuple[int, int, int]]:
    meta = ensure_head(uid)
    head = Image.open(HEAD_DIR / f"{uid}.png").convert("RGBA")
    join_x, join_y = meta["join"]
    median = tuple(meta["skin_median"])
    return scale_head(head, join_x, join_y, median)


def compose_one(
    uid: str,
    body_name: str,
    skin: str,
    bodies: dict[str, Image.Image],
    canvas: tuple[int, int],
    foot_y: int,
) -> Image.Image:
    head, join_x, join_y, median = load_head_record(uid)
    head = recolor(head, median, skin)
    body_src = bodies[body_name]
    body_median = json.loads((BODY_DIR / "base_skin.json").read_text(encoding="utf-8"))
    body = recolor(body_src, tuple(body_median), skin)
    canvas_w, canvas_h = canvas
    image = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
    anchor_x, anchor_y = collar_anchor(body)
    foot_x, foot = feet_point(body)
    body_x = canvas_w // 2 - foot_x
    body_y = foot_y - foot
    image.alpha_composite(body, (body_x, body_y))
    head_x = body_x + anchor_x - join_x
    head_y = body_y + anchor_y - join_y + OVERLAP
    image.alpha_composite(head, (head_x, head_y))
    return image


def measure_canvas(ids: list[str], assign: dict, bodies: dict[str, Image.Image]) -> tuple[tuple[int, int], int]:
    # 先把腳放在 y=0，往上長，量全員的外框，再平移成同一張畫布。
    min_x = 0
    max_x = 0
    min_y = 0
    max_y = 0
    for uid in ids:
        body_name = assign[uid]["body"]
        body = bodies[body_name]
        head, join_x, join_y, _median = load_head_record(uid)
        anchor_x, anchor_y = collar_anchor(body)
        foot_x, foot = feet_point(body)
        body_x = -foot_x
        body_y = -foot
        head_x = body_x + anchor_x - join_x
        head_y = body_y + anchor_y - join_y + OVERLAP
        min_x = min(min_x, body_x, head_x)
        min_y = min(min_y, body_y, head_y)
        max_x = max(max_x, body_x + body.width, head_x + head.width)
        max_y = max(max_y, body_y + body.height, head_y + head.height)
    width = max_x - min_x + MARGIN * 2
    height = max_y - min_y + MARGIN * 2
    foot_y = -min_y + MARGIN
    # 腳底在 max_y 附近。foot_y 是畫布上的腳底列。
    # body_y = foot_y - foot，腳底螢幕座標 = body_y + foot = foot_y。
    # 最上緣是 min_y + foot_y。我們要 min_y 對到 MARGIN。
    # foot_y_canvas + min_y = MARGIN => foot_y_canvas = MARGIN - min_y。
    return (width, height), MARGIN - min_y


def save_base_skin(bodies: dict[str, Image.Image]) -> None:
    path = BODY_DIR / "base_skin.json"
    if path.exists():
        return
    body = bodies["regular"]
    px = body.load()
    pts = []
    for y in range(body.height):
        for x in range(body.width):
            r, g, b, a = px[x, y]
            if is_skin(r, g, b, a):
                pts.append((r, g, b))
    pts.sort(key=lambda c: c[0] + c[1] + c[2])
    median = pts[len(pts) // 2] if pts else SKIN_MID["fair"]
    path.write_text(json.dumps(list(median)), encoding="utf-8")


def write_assignment(assign: dict) -> None:
    LOOK_DIR.mkdir(parents=True, exist_ok=True)
    text = json.dumps(assign, ensure_ascii=False, indent=2, sort_keys=True)
    (LOOK_DIR / "assignment.json").write_text(text + "\n", encoding="utf-8")


def preview(ids: list[str], assign: dict, bodies: dict[str, Image.Image]) -> None:
    out = Path.home() / "AppData" / "Local" / "Temp" / "le-preview"
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    canvas, foot_y = measure_canvas(ids, assign, bodies)
    print("canvas", canvas, "foot", foot_y)
    # 同一顆頭接五款身體。
    for name in BODY_ORDER:
        image = compose_one(SOURCE_BODY, name, "fair", bodies, canvas, foot_y)
        small = image.resize((220, int(220 * image.height / image.width)), Image.Resampling.NEAREST)
        small.save(out / f"body-{name}.png")
    samples = ["qb_shou", "wr_hai", "ol_1", "dl_1", "rb_ren", "c_p", "wr_shun", "k_jun"]
    for uid in samples:
        if uid not in assign:
            print("missing", uid)
            continue
        spec = assign[uid]
        image = compose_one(uid, spec["body"], spec["skin"], bodies, canvas, foot_y)
        small = image.resize((220, int(220 * image.height / image.width)), Image.Resampling.NEAREST)
        small.save(out / f"char-{uid}-{spec['body']}-{spec['skin']}.png")
        print(uid, spec["body"], spec["skin"])


def export_all(ids: list[str], assign: dict, bodies: dict[str, Image.Image]) -> None:
    canvas, foot_y = measure_canvas(ids, assign, bodies)
    meta = {
        "canvas": list(canvas),
        "foot_y": foot_y,
        "face_width": FACE_WIDTH,
        "overlap": OVERLAP,
        "skins": {name: list(rgb) for name, rgb in SKIN_MID.items()},
        "bodies": list(BODY_ORDER),
    }
    (LOOK_DIR / "metrics.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    print("write", len(ids), "canvas", canvas)
    for uid in ids:
        spec = assign[uid]
        image = compose_one(uid, spec["body"], spec["skin"], bodies, canvas, foot_y)
        dest = CHAR_DIR / uid / "portrait.png"
        image.save(dest)
        print(uid, spec["body"], spec["skin"])


def main() -> None:
    import sys

    print("頭身合成已停用。立繪已恢復成原本每人一張的圖，不要再覆寫 portrait.png。")
    sys.exit(1)

    ids = character_ids()
    backup_originals(ids)
    assign = assignment_for(ids)
    write_assignment(assign)
    bodies = ensure_bodies()
    save_base_skin(bodies)
    # 預覽時也要把頭先抽好，抽的是備份，不是合成後的立繪。
    for uid in ids:
        ensure_head(uid)
    if "--write" in sys.argv:
        export_all(ids, assign, bodies)
    else:
        preview(ids, assign, bodies)


if __name__ == "__main__":
    main()
