#!/usr/bin/env python3
"""Render the actual tracker widget layout with example state, outside the WoW client."""
import os
import json
import math
import sys
import re
import subprocess
from pathlib import Path
from urllib.request import urlretrieve
from PIL import Image, ImageDraw, ImageFont, ImageChops

ROOT = Path(__file__).resolve().parents[1]
SCALE = 2
FONT = '/usr/share/fonts/noto-cjk/NotoSansCJK-Regular.ttc'
NATIVE_TEXTURES = {
    'FrameGeneral/UI-Background-Rock', 'FrameGeneral/UI-Background-Marble',
    'FrameGeneral/UIFrameSimpleMetal', 'FrameGeneral/UIFrameSimpleMetalVertical',
    'Buttons/UI-Panel-Button-Highlight',
}
TEXTURE_SOURCE = 'https://raw.githubusercontent.com/Gethe/wow-ui-textures/d23deaf8f44a7d280dc974a5c9d5321c013db59b/'


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] in ('dungeon', 'dungeon-hud', 'assist', 'plan', 'journey', 'flight', 'gear', 'class', 'nearby', 'purchase', 'region', 'region-detail') else 'tracker'
    blocked = mode == 'dungeon' and 'entry-blocked' in sys.argv[2:]
    journey = mode == 'dungeon' and 'journey' in sys.argv[2:]
    loot = mode == 'dungeon' and 'loot' in sys.argv[2:]
    large = 'large' in sys.argv[1:]
    seven = mode == 'dungeon-hud' and 'seven' in sys.argv[2:]
    variant = 'entry-blocked' if blocked else 'journey' if journey else 'loot' if loot else 'seven' if seven else 'large' if large else ''
    records = json.loads(subprocess.check_output(['lua5.1', 'tools/preview_tracker.lua', mode] + ([variant] if variant else []), cwd=ROOT))
    canvas = Image.new('RGBA', (round(records[0]['rect']['w'] * SCALE), round(records[0]['rect']['h'] * SCALE)))
    draw = ImageDraw.Draw(canvas)
    for y in range(canvas.height):
        ratio = y / canvas.height
        draw.line((0, y, canvas.width, y), fill=(int(24 + ratio * 9), int(36 + ratio * 6), int(43 + ratio * 5)))

    def color(value, default=(235, 242, 247, 255)):
        if not value:
            return default
        return tuple(round(v * 255) for v in (value + [1])[:4])

    def texture(path, width, height, tint=None, uv=None, tile_x=False, tile_y=False, margins=None):
        path = str(path).replace('\\', '/')
        native = path.removeprefix('Interface/')
        if path.isdecimal():
            file_id = path
            path = ROOT / '.dependencies/ui-textures/loading' / (file_id + '.blp')
            if not path.exists():
                path.parent.mkdir(parents=True, exist_ok=True)
                urlretrieve('https://wago.tools/api/casc/' + file_id + '?version=1.60.1.70862', path)
        elif native in NATIVE_TEXTURES:
            path = ROOT / '.dependencies/ui-textures' / (native + '.PNG')
            if not path.exists():
                path.parent.mkdir(parents=True, exist_ok=True)
                urlretrieve(TEXTURE_SOURCE + native + '.PNG', path)
        else:
            path = ROOT / path.removeprefix('Interface/AddOns/AiLeveling/')
        asset = Image.open(path).convert('RGBA')
        if uv:
            asset = asset.crop((round(min(uv[:2]) * asset.width), round(min(uv[2:]) * asset.height),
                                round(max(uv[:2]) * asset.width), round(max(uv[2:]) * asset.height)))
            if uv[0] > uv[1]:
                asset = asset.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            if uv[2] > uv[3]:
                asset = asset.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        size = (max(1, round(width)), max(1, round(height)))
        if margins:
            def stops(src, dst, first, last):
                scale = min(SCALE, dst / max(1, first+last))
                return (0, first, src-last, src), (0, round(first*scale), dst-round(last*scale), dst)
            l, t, r, b = margins
            sx, dx = stops(asset.width, size[0], l, r)
            sy, dy = stops(asset.height, size[1], t, b)
            sliced = Image.new('RGBA', size)
            for j in range(3):
                for i in range(3):
                    box = (dx[i], dy[j], dx[i+1], dy[j+1])
                    if box[2] > box[0] and box[3] > box[1]:
                        part = asset.crop((sx[i], sy[j], sx[i+1], sy[j+1]))
                        sliced.paste(part.resize((box[2]-box[0], box[3]-box[1]), Image.Resampling.LANCZOS), box)
            asset = sliced
        else:
            asset = asset.resize((asset.width*SCALE if tile_x else size[0], asset.height*SCALE if tile_y else size[1]), Image.Resampling.LANCZOS)
        if tile_x or tile_y:
            tiled = Image.new('RGBA', size)
            for yy in range(0, size[1], asset.height):
                for xx in range(0, size[0], asset.width):
                    tiled.paste(asset, (xx, yy))
            asset = tiled
        if tint:
            asset = ImageChops.multiply(asset, Image.new('RGBA', asset.size, color(tint)))
        return asset

    for row in records:
        overlay = Image.new('RGBA', canvas.size)
        d = ImageDraw.Draw(overlay)
        r = row['rect']
        x, y, w, h = (r[k] * SCALE for k in ['x', 'y', 'w', 'h'])
        if row['kind'] != 'Line' and (w <= 0 or h <= 0):
            continue
        if row.get('background'):
            d.rectangle((x, y, x + w, y + h), fill=color(row['background']))
        if row.get('border'):
            d.rectangle((x, y, x + w, y + h), outline=color(row['border']), width=1)
        if row['kind'] == 'Texture':
            path = str(row.get('texture') or '').replace('\\', '/')
            gradient = row.get('gradient')
            if (path.isdecimal() and gradient) or path.startswith('Interface/AddOns/AiLeveling/Media/') or path.removeprefix('Interface/') in NATIVE_TEXTURES:
                asset = texture(path, w, h, row.get('color'), row.get('uv'), row.get('tileX'), row.get('tileY'), row.get('sliceMargins'))
                if gradient and gradient[0] == 'VERTICAL':
                    _, bottom, top = gradient
                    ramp = Image.new('RGBA', (1, 256))
                    ramp.putdata([color([a+(b-a)*i/255 for a,b in zip(top,bottom)]) for i in range(256)])
                    asset = ImageChops.multiply(asset, ramp.resize(asset.size, Image.Resampling.BILINEAR))
                if row.get('rotation'):
                    asset = asset.rotate(math.degrees(row['rotation']), resample=Image.Resampling.BICUBIC)
                overlay.alpha_composite(asset, (round(x), round(y)))
            elif gradient and gradient[0] == 'HORIZONTAL':
                _, left, right = gradient
                for dx in range(math.ceil(w)):
                    t = dx / max(1, math.ceil(w)-1)
                    rgba = [a + (b-a)*t for a,b in zip(left,right)]
                    d.line((x+dx, y, x+dx, y+h), fill=color(rgba))
            elif gradient and gradient[0] == 'VERTICAL':
                _, bottom, top = gradient
                for dy in range(math.ceil(h)):
                    t = dy / max(1, math.ceil(h) - 1)
                    rgba = [a + (b - a) * t for a, b in zip(top, bottom)]
                    d.line((round(x), y + dy, round(x) + max(1, round(w)) - 1, y + dy), fill=color(rgba))
            else:
                d.rectangle((x, y, x + w, y + h), fill=color(row.get('color')))
        if row['kind'] == 'Line':
            d.line(tuple(v * SCALE for pt in [row['start'], row['finish']] for v in pt),
                   fill=color(row.get('color')), width=round(row['thickness'] * SCALE))
        if row.get('text'):
            face = ROOT / 'Media/stat-digits.ttf' if row.get('digits') else FONT
            font = ImageFont.truetype(face, max(1, round(row['size'] * SCALE)))
            outlined = "OUTLINE" in (row.get("fontFlags") or "")
            lines, line_width = [[]], 0
            ink = color(row.get('color'))
            for token in re.split(r'(\|c[0-9a-fA-F]{8}|\|r|\|T[^|]+\|t)', re.sub(r'\|H[^|]+\|h(.*?)\|h', r'\1', row['text'])):
                if token.startswith('|c'):
                    ink = tuple(int(token[i:i+2], 16) for i in (4, 6, 8, 2))
                    continue
                if token == '|r':
                    ink = color(row.get('color'))
                    continue
                glyphs = re.findall(r'[+-]<?[0-9]+%|[0-9]+/[0-9]+|.', token, re.S) if row.get('nonSpaceWrap') is False else token
                if token.startswith('|T'):
                    path, height, width, *_ = token[2:-2].split(':')
                    glyphs = [texture(path, float(width)*SCALE, float(height)*SCALE)]
                for char in glyphs:
                    advance = char.width if isinstance(char, Image.Image) else 0 if char == '\n' else d.textlength(char, font=font)
                    if char == '\n' or (lines[-1] and line_width + advance > w):
                        lines.append([])
                        line_width = 0
                    if char != '\n':
                        lines[-1].append((char, ink, advance))
                        line_width += advance
            for i, line in enumerate(lines[:row.get('maxLines') or len(lines)]):
                xx = x
                line_width = sum(glyph[2] for glyph in line)
                if row.get('justify') == 'RIGHT':
                    xx += w - line_width
                elif row.get('justify') == 'CENTER':
                    xx += (w - line_width) / 2
                yy = y + i * (row['size'] + 4 + row.get('spacing', 0)) * SCALE
                for char, ink, advance in line:
                    if isinstance(char, Image.Image):
                        overlay.alpha_composite(char, (round(xx), round(yy+(row['size']*SCALE-char.height)/2)))
                    else:
                        d.text((xx, yy + row['size'] * SCALE), char, font=font, fill=ink, anchor='ls',
                               stroke_width=SCALE if outlined else 1, stroke_fill=ink if row.get("heading") else (0, 0, 0, 255 if outlined else 150))
                    xx += advance
        if row.get('mask'):
            mask = Image.new('L', canvas.size)
            rect = row['mask']['rect']
            left, top, width, height = [round(rect[k]*SCALE) for k in ('x', 'y', 'w', 'h')]
            ImageDraw.Draw(mask).rounded_rectangle((left, top, left+width-1, top+height-1),
                                                   radius=round(row['mask']['radius']*SCALE), fill=255)
            overlay.putalpha(ImageChops.multiply(overlay.getchannel('A'), mask))
        if 'opacity' in row:
            overlay.putalpha(overlay.getchannel('A').point(lambda alpha: round(alpha*row['opacity'])))
        if row.get('clip'):
            c = row['clip']
            bounds = tuple(round(v * SCALE) for v in [c['x'], c['y'], c['x'] + c['w'], c['y'] + c['h']])
            clipped = Image.new('RGBA', canvas.size)
            clipped.paste(overlay.crop(bounds), bounds[:2])
            overlay = clipped
        canvas = Image.alpha_composite(canvas, overlay)
    d = ImageDraw.Draw(canvas)
    font = ImageFont.truetype(FONT, 12 * SCALE)
    d.text((28 * SCALE, 12 * SCALE), '布局预览 · 示例数据', font=font, fill=(145, 165, 176), anchor='lt')
    output = ROOT / f'dist/{"daylight-" if os.getenv("AILEVELING_PREVIEW_DAYLIGHT")=="1" else ""}{mode}{"-" + variant if variant else ""}-preview.png'
    canvas.convert('RGB').save(output)
    print(output)


if __name__ == '__main__':
    main()
