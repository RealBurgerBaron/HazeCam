# Trains the scene classifier on numbers from the see-out branch and writes Resources/Sense.bin.
# python3 train.py study-folder out-folder [test]      The test part is only read with the last word.
import gzip, json, os, re, struct, sys, warnings
import numpy as np
from sklearn.linear_model import LogisticRegression
warnings.filterwarnings("ignore")
KINDS = ["treat", "sign", "shopWindow", "vending", "lantern", "corridor", "trainWindow", "shelves", "station", "crosswalk", "view", "street", "mirror", "detail", "none"]

def load(folder):
    d = json.load(gzip.open(folder + "/seen.json.gz")); n = d["size"]; rows = d["rows"]
    P = np.frombuffer(open(folder + "/prints.f16", "rb").read(), "<f2").reshape(-1, n).astype(np.float32)
    assert len(P) == len(rows), (len(P), len(rows)); return rows, P

def evidence(r, names):
    """Must do the same as Sense.evidence in Swift."""
    at = names["at"]; v = np.zeros(len(at), np.float32)
    for k, x in r["labels"].items():
        if "l:" + k in at: v[at["l:" + k]] = x
    for t in r["things"]:
        k = "t:" + t["name"]
        if k in at: v[at[k]] = max(v[at[k]], t["sure"] * min(1, max(t["box"][2], t["box"][3]) / 0.35))
    v[at["x:area"]] = min(1, sum(b[2] * b[3] for b in r["texts"]) * 5)
    v[at["x:count"]] = min(1, len(r["texts"]) / 10)
    v[at["x:widest"]] = max([b[2] for b in r["texts"]] + [0])
    v[at["x:wide"]] = 1 if r["wide"] else 0
    return v

def unit(P): return P / np.maximum(np.linalg.norm(P, axis=1, keepdims=True), 1e-6)
def soft(z): z = z - z.max(1, keepdims=True); e = np.exp(z); return e / e.sum(1, keepdims=True)

class Net:
    """One hidden layer, dropout, weight decay, several seeds not needed: small data, strong smoothing."""
    def __init__(s, hidden=64, decay=2e-3, drop=(0.3, 0.3), epochs=40, seed=0, lr=2e-3): s.h, s.decay, s.drop, s.epochs, s.seed, s.lr = hidden, decay, drop, epochs, seed, lr
    def fit(s, X, y, w):
        R = np.random.default_rng(s.seed); n, d = X.shape; k = len(KINDS); f = np.float32
        dims = [d, s.h, k] if s.h else [d, k]
        s.W = [(R.normal(size=(b, a)) * np.sqrt((2 if i < len(dims) - 2 else 0.1) / a)).astype(f) for i, (a, b) in enumerate(zip(dims, dims[1:]))]; s.b = [np.zeros(b, f) for b in dims[1:]]
        prm = s.W + s.b; m = [np.zeros_like(p) for p in prm]; v = [np.zeros_like(p) for p in prm]; t = 0
        Y = np.full((n, k), 0.05 / k, f); Y[np.arange(n), y] += 0.95
        steps = s.epochs * (n // 128)
        for e in range(s.epochs):
            o = R.permutation(n)
            for i in range(0, n - 127, 128):
                j = o[i:i + 128]; x = X[j]; x = x * (R.random(x.shape, f) > s.drop[0]) / (1 - s.drop[0])
                acts = [x]
                for q in range(len(s.W)):
                    z = acts[-1] @ s.W[q].T + s.b[q]
                    if q < len(s.W) - 1: z = np.maximum(z, 0) * (R.random(z.shape, f) > s.drop[1]) / (1 - s.drop[1])
                    acts.append(z)
                g = (soft(acts[-1]) - Y[j]) * w[j, None] / 128; gw, gb = [], []
                for q in reversed(range(len(s.W))):
                    gw.insert(0, g.T @ acts[q]); gb.insert(0, g.sum(0))
                    if q: g = (g @ s.W[q]) * (acts[q] > 0) / (1 - s.drop[1])
                t += 1; lr = s.lr * min(1, t / 50) * (0.5 + 0.5 * np.cos(np.pi * t / steps))
                for q, (p, g) in enumerate(zip(prm, gw + gb)):
                    m[q] = 0.9 * m[q] + 0.1 * g; v[q] = 0.999 * v[q] + 0.001 * g * g
                    p -= (lr * m[q] / (1 - 0.9 ** t) / (np.sqrt(v[q] / (1 - 0.999 ** t)) + 1e-8)).astype(f)
                    if q < len(s.W): p -= (lr * s.decay * 50 * p).astype(f)
        return s
    def logits(s, X):
        for q in range(len(s.W)):
            X = X @ s.W[q].T + s.b[q]
            if q < len(s.W) - 1: X = np.maximum(X, 0)
        return X

def stem(t): return re.sub(r"[\d\W_]+", " ", t.lower()).strip()[:28]

def main():
    folder, out = sys.argv[1], sys.argv[2]; final = "test" in sys.argv[3:]
    rows, P = load(folder); y = np.array([KINDS.index(r["kind"]) for r in rows]); part = np.array([r["part"] for r in rows]); way = np.array([r["way"] for r in rows]); ids = np.array([r["id"] for r in rows])
    n = P.shape[1]; print("views", len(rows), "numbers", n)
    # Nothing by the same person or with the same name may be in two parts
    held = {(r["kind"], r["who"]) for r in rows if r["part"] != "learn"}; names_held = {(r["kind"], stem(r["title"])) for r in rows if r["part"] != "learn"}
    twin = np.array([r["part"] == "learn" and ((r["kind"], r["who"]) in held or (r["kind"], stem(r["title"])) in names_held) for r in rows])
    U = unit(P)
    first = way == 0; H = U[first & (part != "learn")]
    near = (U @ H.T).max(1) if len(H) else np.zeros(len(U))
    twin |= (part == "learn") & (near > 0.97)
    learn = (part == "learn") & ~twin; check = part == "check"
    print("learning photos", len(set(ids[learn])), "left out as twins", len(set(ids[twin & first])), "check", len(set(ids[check])), "test", len(set(ids[part == "test"])))
    seen = {}
    for r, l in zip(rows, learn):
        if l:
            for k in {"l:" + k for k in r["labels"]} | {"t:" + t["name"] for t in r["things"]}: seen[k] = seen.get(k, 0) + 1
    names = sorted(k for k, c in seen.items() if c >= 25) + ["x:area", "x:count", "x:widest", "x:wide"]; at = {k: i for i, k in enumerate(names)}
    E = np.stack([evidence(r, {"at": at}) for r in rows]); X = np.concatenate([U, E], 1)
    mid = X[learn].mean(0); sd = X[learn].std(0); sd[:n] = np.maximum(sd[:n], np.median(sd[:n]) * 0.3); sd[n:] = np.maximum(sd[n:], 0.03)
    inv = (1 / sd).astype(np.float32); X = np.clip((X - mid) * inv, -6, 6).astype(np.float32)
    # Wrong photos: other learning categories agree strongly that it is something else
    groups = {}
    for i in np.where(learn)[0]: groups.setdefault((rows[i]["kind"], rows[i]["query"]), []).append(i)
    fold = np.full(len(rows), -1)
    for j, k in enumerate(sorted(groups)): fold[groups[k]] = j % 5
    w = np.ones(len(rows), np.float32); cross = np.zeros((len(rows), len(KINDS)))
    for f in range(5):
        a, b = learn & (fold != f), learn & (fold == f)
        cross[b] = soft(Net(0, epochs=15, decay=4e-3).fit(X[a], y[a], w[a]).logits(X[b]))
    bad = set()
    for i in np.where(learn & first)[0]:
        c = cross[ids == ids[i]].mean(0)
        if c[y[i]] < 0.03 and c.max() > 0.75: bad.add(ids[i]); 
    print("cross-checked right", round(float((cross[learn & first].argmax(1) == y[learn & first]).mean()), 3), "; dropped as wrong photos", len(bad))
    if "-v" in sys.argv:
        for i in np.where(learn & first)[0]:
            if ids[i] in bad: print("  drop", KINDS[y[i]], "->", KINDS[cross[i].argmax()], "|", rows[i]["query"], "|", rows[i]["title"][:70])
    good = learn & ~np.isin(ids, list(bad))
    for k in range(len(KINDS)): w[good & (y == k)] = good.sum() / len(KINDS) / max(1, (good & (y == k)).sum())
    def score(p, m, name): print(f"  {name:28s} right {(p[m].argmax(1) == y[m]).mean():.3f}  loss {-np.log(p[m][np.arange(m.sum()), y[m]] + 1e-9).mean():.3f}")
    c0, cm = check & first, check & ~first
    if "try" in sys.argv:
        for h, d, dr, ep in [(0, 4e-3, (.3, 0), 20), (0, 1e-2, (.3, 0), 20), (64, 2e-3, (.3, .3), 25), (64, 5e-3, (.5, .4), 25), (128, 5e-3, (.5, .5), 30), (128, 1e-2, (.5, .5), 30)]:
            p = np.zeros((len(rows), len(KINDS))); e = check
            p[e] = soft(Net(h, d, dr, ep).fit(X[good], y[good], w[good]).logits(X[e])); score(p, c0, f"net {h} {d} {dr} {ep}"); score(p, cm, "   dark, tilted, blurred")
        p[e] = soft(Net(64, 5e-3, (.3, .4), 25).fit(X[good][:, n:], y[good], w[good]).logits(X[e][:, n:])); score(p, c0, "without the print"); return
    full = Net(64, 5e-3, (.5, .4), 25); plain = Net(48, 5e-3, (.3, .4), 25)
    full.fit(X[good], y[good], w[good]); plain.fit(X[good][:, n:], y[good], w[good])
    # Calibration: one temperature for each, from the check photos
    def cool(z, m):
        best = min(np.arange(0.4, 3, 0.05), key=lambda t: -np.log(soft(z[m] / t)[np.arange(m.sum()), y[m]] + 1e-9).mean()); return best
    zf, zp = full.logits(X), plain.logits(X[:, n:]); tf, tp = cool(zf, check), cool(zp, check)
    full.W[-1] /= tf; full.b[-1] /= tf; plain.W[-1] /= tp; plain.b[-1] /= tp
    parts = min([0.5, 0.6, 0.7, 0.8, 0.9, 1.0], key=lambda a: -np.log((a * soft(zf / tf) + (1 - a) * soft(zp / tp))[check][np.arange(check.sum()), y[check]] + 1e-9).mean())
    # Pack: whole numbers from -127 to 127 with one scale per row
    blob = mid.astype("<f4").tobytes() + inv.astype("<f4").tobytes(); heads = []
    for net, start, share in ((full, 0, float(parts)), (plain, n, float(1 - parts))):
        for q in range(len(net.W)):
            s = np.abs(net.W[q]).max(1) / 127; k = np.round(net.W[q] / s[:, None]).astype(np.int8); net.W[q] = (k * s[:, None]).astype(np.float32)
            blob += s.astype("<f4").tobytes() + net.b[q].astype("<f4").tobytes() + k.tobytes()
        heads.append({"layers": [[a.shape[1], a.shape[0]] for a in net.W], "from": start, "part": share})
    p = parts * soft(full.logits(X)) + (1 - parts) * soft(plain.logits(X[:, n:]))
    print("temperatures", tf, tp, "share of the print", parts); score(p, c0, "check"); score(p, cm, "check, dark, tilted, blurred"); score(soft(plain.logits(X[:, n:])), c0, "check without the print")
    # Sure: the lowest line at which nine in ten are right, also for each kind chosen
    top, best = p.max(1), p.argmax(1); real = best != KINDS.index("none"); sure = []
    def line(m, want, low):
        for t in np.arange(low, 0.97, 0.01):
            s = m & (top >= t)
            if s.sum() < 5 or (best[s] == y[s]).mean() >= want: return float(round(t, 2))
        return 0.97
    base = line(check & real, 0.92, 0.35)
    for k in range(len(KINDS)): sure.append(max(base, line(check & (best == k), 0.88, base)))
    S = np.array(sure)
    def report(m, name):
        s = m & real & (top >= S[best]); print(f"{name}: right {(best[m] == y[m]).mean():.1%} of {m.sum()}; sure on {s.sum() / m.sum():.1%}, of those right {(best[s] == y[s]).mean():.1%}")
        for k, kind in enumerate(KINDS):
            q = m & (y == k); wrong = {}
            for b in best[q]:
                if b != k: wrong[KINDS[b]] = wrong.get(KINDS[b], 0) + 1
            print(f"  {kind:12s} right {(best[q] == k).sum():3d}/{q.sum():3d}  sure from {S[k]:.2f}  sure {(q & s).sum():3d}  sure but wrong {(q & s & (best != k)).sum():2d} |", ", ".join(f"{a} {b}" for a, b in sorted(wrong.items(), key=lambda a: -a[1])))
    report(c0, "CHECK")
    if final: report((part == "test") & first, "TEST"); report((part == "test") & ~first, "TEST dark, tilted, blurred")
    long = np.linalg.norm(P[learn], axis=1); usual = [float(long.min() * 0.7), float(long.max() * 1.4)]
    head = json.dumps({"kinds": KINDS, "names": names, "size": n, "sure": sure, "usual": usual, "heads": heads}, separators=(",", ":")).encode()
    open(out + "/Sense.bin", "wb").write(b"SEN1" + struct.pack("<I", len(head)) + head + blob)
    np.save("/tmp/python-scores.npy", p[:400]); print("size", os.path.getsize(out + "/Sense.bin") // 1024, "KB; lengths of prints", long.min(), long.max())

if __name__ == "__main__": main()
