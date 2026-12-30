# Runs the Core ML file itself, read layer by layer, on one part of the photos: weigh.py photos teacher.npz model part out
import json, sys, os
import numpy as np, torch
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from net import KINDS, FromFile, squeeze
from train import load, picture
from views import frames
BOX = {"treat": ((.15, .30, .70, .46), (.24, .24, .52, .52)), "sign": ((.20, .14, .60, .46), (.29, .12, .42, .54)), "shopWindow": ((.10, .12, .80, .66), (.12, .08, .76, .68)), "trainWindow": ((.24, .18, .52, .58), (.28, .12, .44, .62)),
  "corridor": ((.28, .20, .44, .40), (.31, .16, .38, .48)), "mirror": ((.18, .09, .64, .69), (.30, .08, .40, .68)), "vending": ((.22, .12, .56, .66), (.29, .08, .42, .68)), "lantern": ((.26, .14, .48, .44), (.31, .12, .38, .52)), "detail": ((.20, .18, .60, .54), (.29, .14, .42, .60))}
def main(folder, teacher, model, part, out):
    f = FromFile(model); assert f.kinds == KINDS; sure = json.loads(f.notes["sure"]); S = np.array([sure[k] for k in KINDS]); t = np.load(teacher); odd = dict(zip(t["ids"].tolist(), t["odd"].tolist())); rows = [r for r in load(folder) if r["part"] == part]; kept, P, V = [], [], []
    ask = lambda pics: f(torch.from_numpy(np.stack(pics)).permute(0, 3, 1, 2)).numpy()
    said = lambda p: {k: round(float(x), 4) for k, x in zip(KINDS, p)}
    for r in rows:
        fs = frames(picture(folder, r), r["id"]); W, H = fs[0].size; wide = W > H; p = ask([squeeze(g) for g in fs]); names = list(BOX)
        cut = [BOX[k][int(wide)] for k in names]; b = ask([squeeze(fs[0], (x * W, y * H, (x + w) * W, (y + h) * H)) for x, y, w, h in cut]); P.append(p[0]); V.append(p)
        kept.append(dict(kind=r["kind"], title=r["title"], wide=wide, luma=np.asarray(fs[0].convert("L").resize((48, 64))).flatten().tolist(), views=[said(q) for q in p], boxes={k: said(q) for k, q in zip(names, b)}))
    P = np.stack(P); V = np.stack(V); y = np.array([KINDS.index(r["kind"]) for r in rows]); no = KINDS.index("none"); doubt = np.array([odd[r["id"]] for r in rows])
    def tell(P, y, name):
        b, top = P.argmax(1), P.max(1); s = (b != no) & (top >= S[b]); print(f"{name}: right {(b == y).mean():.1%} of {len(y)}; sure on {s.mean():.1%}, of those right {(b[s] == y[s]).mean():.1%}"); return b, s
    b, s = tell(P, y, part.upper()); tell(V.reshape(-1, len(KINDS)), np.repeat(y, V.shape[1]), "  with tilted, dark and soft views"); tell(P[~doubt], y[~doubt], f"  without {doubt.sum()} photos whose label a large network doubts")
    for k, kind in enumerate(KINDS):
        q = y == k; c = np.bincount(b[q], minlength=len(KINDS)); c[k] = 0; print(f"  {kind:12s} right {(b[q] == k).sum():3d}/{q.sum():3d}  sure {(q & s).sum():3d}  sure but wrong {(q & s & (b != k)).sum():2d} |", ", ".join(f"{KINDS[j]} {c[j]}" for j in np.argsort(-c) if c[j]))
    json.dump(dict(part=part, sure=sure, rows=kept), open(out, "w"))
main(*sys.argv[1:])
