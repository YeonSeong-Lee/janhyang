import sys, math
import uharfbuzz as hb
from fontTools.ttLib import TTFont
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.basePen import decomposeQuadraticSegment

font_path, text, size, spacing, dx, dy = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), float(sys.argv[5]), float(sys.argv[6])
blob = hb.Blob.from_file_path(font_path)
face = hb.Face(blob); hfont = hb.Font(face)
buf = hb.Buffer(); buf.add_str(text); buf.guess_segment_properties()
hb.shape(hfont, buf, {"kern": True, "liga": True})
tt = TTFont(font_path)
upem = tt['head'].unitsPerEm; k = size / upem
gs = tt.getGlyphSet(); order = tt.getGlyphOrder()
hhea = tt['hhea']; os2 = tt['OS/2']
asc, desc = hhea.ascent, -hhea.descent
width = sum(p.x_advance for p in buf.glyph_positions) * k + spacing * len(text)
height = (asc + desc) * k
sys.stderr.write(f"upem {upem} hhea {hhea.ascent} {hhea.descent} {hhea.lineGap} typo {os2.sTypoAscender} {os2.sTypoDescender} win {os2.usWinAscent} {os2.usWinDescent} width {width:.2f} height {height:.2f}\n")
x0 = -width / 2 + dx
base = -height / 2 + asc * k + dy

def fmt(v): return f"{v:.2f}".rstrip('0').rstrip('.') if abs(v) > 1e-9 else "0"

paths = []
pen_x = 0.0
for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
    name = order[info.codepoint]
    rp = DecomposingRecordingPen(gs); gs[name].draw(rp)
    ox = x0 + (pen_x + pos.x_offset) * k; oy = base - pos.y_offset * k
    T = lambda p: (ox + p[0] * k, oy - p[1] * k)
    contours = []; cur = None
    for op, args in rp.value:
        if op == 'moveTo': cur = {'start': T(args[0]), 'segs': []}; last = args[0]
        elif op == 'lineTo': cur['segs'].append(('L', T(args[0]))); last = args[0]
        elif op == 'qCurveTo':
            pts = list(args)
            if pts[-1] is None: raise SystemExit('implied contour unsupported')
            for c, e in decomposeQuadraticSegment(pts):
                c1 = (last[0] + 2/3*(c[0]-last[0]), last[1] + 2/3*(c[1]-last[1]))
                c2 = (e[0] + 2/3*(c[0]-e[0]), e[1] + 2/3*(c[1]-e[1]))
                cur['segs'].append(('C', T(c1), T(c2), T(e))); last = e
        elif op == 'curveTo':
            c1, c2, e = args; cur['segs'].append(('C', T(c1), T(c2), T(e))); last = e
        elif op in ('closePath', 'endPath'): contours.append(cur); cur = None
    for c in contours:
        segs = c['segs']
        # drop a closing line back onto the start
        if segs and segs[-1][0] == 'L' and math.dist(segs[-1][1], c['start']) < 1e-6: segs = segs[:-1]
        pts = [c['start']] + [s[-1] for s in segs[:-1]]
        n = len(pts)
        if n < 2: continue
        # segment i runs from pts[i] to pts[(i+1)%n]; the last segment ends at start
        if len(segs) == n - 1: segs = segs + [('L', c['start'])]
        assert len(segs) == n
        verts = []
        area = 0
        for i in range(n):
            p = pts[i]; q = pts[(i+1) % n]; area += p[0]*q[1] - q[0]*p[1]
            outs = segs[i]; ins = segs[i-1]
            out_h = outs[1] if outs[0] == 'C' else None
            in_h = ins[2] if ins[0] == 'C' else None
            if out_h is None and in_h is None:
                verts.append(f'<StraightVertex x="{fmt(p[0])}" y="{fmt(p[1])}"/>')
            else:
                def polar(h):
                    if h is None: return 0.0, 0.0
                    return math.atan2(h[1]-p[1], h[0]-p[0]), math.dist(h, p)
                ir, idist = polar(in_h); orot, odist = polar(out_h)
                verts.append(f'<CubicDetachedVertex x="{fmt(p[0])}" y="{fmt(p[1])}" inRotation="{ir:.4f}" inDistance="{fmt(idist)}" outRotation="{orot:.4f}" outDistance="{fmt(odist)}"/>')
        cw = area > 0  # y grows downward
        paths.append((name, cw, verts))
    pen_x += pos.x_advance + spacing / k

out = []
for i, (name, cw, verts) in enumerate(paths):
    out.append(f'            <PointsPath isClosed="true" isClockwise="{"true" if cw else "false"}" name="{name} {i}">')
    out += ['                ' + v for v in verts]
    out.append('            </PointsPath>')
print("\n".join(out))
