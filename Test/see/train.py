# Trains the scene network on the photos of photos.py, on an ordinary Linux machine.
#   train.py teach photos out             a large public network looks at every photo once: finds wrong photos, gives soft answers
#   train.py learn photos out name min    trains the small one and writes Scenes-name.mlmodel. The test part is never read here
import glob, json, os, random, re, sys, time
import numpy as np, torch, torch.nn.functional as F
from PIL import Image, ImageFilter
sys.path.insert(0, os.path.dirname(__file__))
from net import KINDS, SIDE, FromFile, Scenes, convert, squeeze
SAY = {"treat": ["food on a plate", "a drink or dessert", "a bowl of noodles"], "sign": ["a neon sign", "a shop sign", "a billboard"], "shopWindow": ["a shop front", "a store window", "the front of a restaurant"],
  "vending": ["a vending machine", "a row of vending machines"], "lantern": ["a paper lantern", "a street lamp", "a lamp", "a chandelier"], "corridor": ["a hallway", "a corridor in a building", "a pedestrian tunnel"],
  "trainWindow": ["the inside of a train", "a train", "a tram"], "shelves": ["bookshelves", "shelves full of goods in a store"], "station": ["a railway station hall", "a railway platform", "an airport terminal"],
  "crosswalk": ["a pedestrian crossing with white stripes", "people on a zebra crossing"], "view": ["a landscape", "a waterfall", "a forest", "a mountain", "a beach"], "street": ["a city street", "a narrow alley", "a shopping street"],
  "mirror": ["a selfie in a mirror", "a mirror"], "detail": ["a bicycle", "a cat", "a dog", "flowers", "a statue", "a motorcycle", "a toy", "a car", "an umbrella", "a clock"],
  "none": ["a blank wall", "a floor", "the sky", "a portrait of a person", "a ceiling", "a desk", "a bedroom", "a texture", "hands"]}

def load(folder):
    rows = []
    for f in sorted(glob.glob(folder + "/photos-*.json")): rows += json.load(open(f))
    first = {}
    for r in rows:
        if os.path.exists(f"{folder}/{r['id']}.jpg"):
            o = first.get(r["id"]); order = ["test", "check", "learn"]
            if o is None or order.index(r["part"]) < order.index(o["part"]): first[r["id"]] = r
    return sorted(first.values(), key=lambda r: r["id"])
def picture(folder, r): return Image.open(f"{folder}/{r['id']}.jpg").convert("RGB")
def frame(p, wide):
    W, H = p.size; want = 4 / 3 if wide else 3 / 4; w = min(W, H * want); h = w / want
    return p.crop((round((W - w) / 2), round((H - h) / 2), round((W + w) / 2), round((H + h) / 2)))
def stem(t): return re.sub(r"[\d\W_]+", " ", t.lower()).strip()[:28]

def teach(folder, out):
    import open_clip
    from sklearn.linear_model import LogisticRegression
    rows = load(folder); print(len(rows), "photos")
    m, _, prep = open_clip.create_model_and_transforms("ViT-B-32", pretrained="laion2b_s34b_b79k"); m.eval(); tok = open_clip.get_tokenizer("ViT-B-32")
    with torch.no_grad():
        T = torch.stack([F.normalize(m.encode_text(tok([f"a photo of {x}" for x in SAY[k]])), dim=1).mean(0) for k in KINDS]); T = F.normalize(T, dim=1).numpy(); Z = []
        for i in range(0, len(rows), 32): Z.append(F.normalize(m.encode_image(torch.stack([prep(frame(p, p.size[0] > p.size[1])) for p in (picture(folder, r) for r in rows[i:i + 32])])), dim=1).numpy())
    Z = np.concatenate(Z); y = np.array([KINDS.index(r["kind"]) for r in rows]); part = np.array([r["part"] for r in rows]); L = part == "learn"
    said = Z @ T.T * 100; said = np.exp(said - said.max(1, keepdims=True)); said /= said.sum(1, keepdims=True)
    held = {(r["kind"], r["who"]) for r in rows if r["part"] != "learn"} | {(r["kind"], stem(r["title"])) for r in rows if r["part"] != "learn"}
    twin = np.array([l and ((r["kind"], r["who"]) in held or (r["kind"], stem(r["title"])) in held) for l, r in zip(L, rows)]) | (L & ((Z @ Z[~L].T).max(1) > 0.96))
    use = L & ~twin; groups = sorted({(r["kind"], r["query"]) for r in rows}); fold = np.array([groups.index((r["kind"], r["query"])) % 5 for r in rows]); P = np.zeros((len(rows), len(KINDS)))
    fit = lambda a: LogisticRegression(C=20, max_iter=600).fit(Z[a], y[a])
    for f in range(5): P[use & (fold == f)] = fit(use & (fold != f)).predict_proba(Z[use & (fold == f)])
    both = (P + said) / 2; own = both[np.arange(len(rows)), y]; bad = use & (own < 0.06) & (both.max(1) > 0.6); good = use & ~bad
    P[~use] = fit(good).predict_proba(Z[~use]); both = (P + said) / 2       # For check and test this is only a second opinion on the photo's own label
    odd = ~L & (both[np.arange(len(rows)), y] < 0.06) & (both.max(1) > 0.6)
    print("learn", L.sum(), "twins of held-out photos left out", twin.sum(), "wrong photos dropped", bad.sum(), "kept", good.sum(), "| check", (part == "check").sum(), "test", (part == "test").sum())
    for k, kind in enumerate(KINDS): print(f"  {kind:12s} kept {(good & (y == k)).sum():4d}  dropped {(bad & (y == k)).sum():3d}  check {((part == 'check') & (y == k)).sum()}  test {((part == 'test') & (y == k)).sum()}  label doubted in check+test {(odd & (y == k)).sum()}")
    for i in np.where(bad)[0]: print("  drop", rows[i]["kind"], "looks like", KINDS[both[i].argmax()], "|", rows[i]["query"], "|", rows[i]["title"][:80])
    print("the large network on check:", round(float((both[part == "check"].argmax(1) == y[part == "check"]).mean()), 3))
    np.savez(out + "/teacher.npz", ids=np.array([r["id"] for r in rows]), soft=both.astype(np.float32), good=good, odd=odd)

class Views(torch.utils.data.Dataset):
    """Each photo as a phone in a hand may see it."""
    def __init__(s, folder, rows, y, soft): s.f, s.r, s.y, s.s = folder, rows, y, soft
    def __len__(s): return len(s.r)
    def __getitem__(s, i):
        R = random.Random(random.getrandbits(40) ^ torch.initial_seed() ^ i); p = picture(s.f, s.r[i]); W, H = p.size; wide = (W > H) == (R.random() < 0.7)
        p = frame(p, wide); W, H = p.size; z = R.choice([1, 1, R.uniform(0.6, 1)]); a = R.choice([0, R.gauss(0, 4), R.gauss(0, 4)])
        if a: p = p.rotate(a, Image.BICUBIC); z = min(z, 1 - min(0.3, abs(a) / 57 * 1.4))
        w, h = W * z, H * z; x0, y0 = (W - w) * (R.random() if z < 1 and not a else 0.5), (H - h) * (R.random() if z < 1 and not a else 0.5)
        p = p.resize((SIDE, SIDE), R.choice([Image.BILINEAR, Image.BILINEAR, Image.BICUBIC, Image.NEAREST]), box=(x0, y0, x0 + w, y0 + h))
        if R.random() < 0.3: p = p.filter(ImageFilter.GaussianBlur(R.uniform(0.3, 1.8)))
        x = np.asarray(p, np.float32); x = x[:, ::-1] if R.random() < 0.5 else x
        if R.random() < 0.6:
            x = 255 * (x / 255) ** R.uniform(0.8, 1.6) * R.choice([R.uniform(0.25, 0.8), R.uniform(0.7, 1.3)]); t = R.gauss(0, 0.1); x = x * np.array([1 + t, 1 + R.gauss(0, 0.03), 1 - t], np.float32)
        if R.random() < 0.4: x = x + np.random.default_rng(R.getrandbits(30)).normal(0, R.uniform(2, 14), x.shape)
        return torch.from_numpy(np.clip(x, 0, 255).astype(np.float32).copy()).permute(2, 0, 1), s.y[i], s.s[i]

def learn(folder, out, name, minutes):
    torch.manual_seed(1); random.seed(1); began = time.time(); rows = load(folder); t = np.load(out + "/teacher.npz"); assert [r["id"] for r in rows] == t["ids"].tolist()
    y = np.array([KINDS.index(r["kind"]) for r in rows]); good = np.where(t["good"])[0]; check = np.array([i for i, r in enumerate(rows) if r["part"] == "check"])
    net = Scenes(name); cut = 7 if name == "mobilenet_v2" else 7
    for p in net.body[:cut].parameters(): p.requires_grad = False
    count = np.bincount(y[good], minlength=len(KINDS)); w = (len(good) / len(KINDS) / count[y[good]]) ** 0.7
    data = Views(folder, [rows[i] for i in good], y[good], t["soft"][good]); pick = torch.utils.data.WeightedRandomSampler(torch.tensor(w), len(good))
    feed = torch.utils.data.DataLoader(data, 32, sampler=pick, num_workers=3, drop_last=True, persistent_workers=True)
    base = [p for p in net.body.parameters() if p.requires_grad]; opt = torch.optim.AdamW([{"params": net.head.parameters(), "lr": 1e-3}, {"params": base, "lr": 0}], weight_decay=0.02)
    slow = [p.clone() for p in net.state_dict().values()]; step = 0; done = False
    while not done:
        for x, a, soft in feed:
            now = (time.time() - began) / 60 / minutes
            if now >= 1: done = True; break
            warm = now < 0.08; k = 1 if warm else 0.5 + 0.5 * np.cos(np.pi * (now - 0.08) / 0.92); opt.param_groups[0]["lr"] = 2e-3 * k; opt.param_groups[1]["lr"] = 0 if warm else 3e-4 * k
            for q in net.modules():
                if isinstance(q, torch.nn.BatchNorm2d): q.eval()
            with torch.no_grad(): z = net.body[:cut]((x - net.mean) * net.scale)
            with torch.set_grad_enabled(True):
                if warm:
                    with torch.no_grad(): z = net.body[cut:](z)
                else: z = net.body[cut:](z)
                z = net.head(net.drop(z.mean((2, 3))))
            loss = 0.6 * F.cross_entropy(z, a, label_smoothing=0.05) + 0.4 * -(soft * F.log_softmax(z, 1)).sum(1).mean()
            opt.zero_grad(); loss.backward(); torch.nn.utils.clip_grad_norm_([p for p in net.parameters() if p.requires_grad], 2); opt.step(); step += 1
            with torch.no_grad():
                for s, p in zip(slow, net.state_dict().values()): s.lerp_(p, min(0.01, 1)) if s.is_floating_point() and step > 100 else s.copy_(p)
            if step % 50 == 0: print(step, f"{(time.time() - began) / 60:.1f} min  pass {step * 32 / len(good):.1f}  loss {loss.item():.3f}", flush=True)
    net.load_state_dict(dict(zip(net.state_dict().keys(), slow))); net.eval()
    from views import look
    with torch.no_grad(): Z = torch.cat([net.logits(torch.from_numpy(np.stack([v for v in look(picture(folder, rows[i]), rows[i]["id"])])).permute(0, 3, 1, 2)) for i in check]).view(len(check), -1, len(KINDS))
    a = torch.tensor(y[check]); flat, aa = Z.flatten(0, 1), a.repeat_interleave(Z.shape[1]); net.heat = float(min(np.arange(0.4, 2.5, 0.05), key=lambda h: F.cross_entropy(flat / h, aa).item()))
    p = F.softmax(Z / net.heat, 2).numpy(); y0 = y[check]; pf, yf = p.reshape(-1, len(KINDS)), aa.numpy(); best, top = pf.argmax(1), pf.max(1); none = KINDS.index("none")
    print(name, "steps", step, "heat", round(net.heat, 2), "check: right", round(float((p[:, 0].argmax(1) == y0).mean()), 3), "with phone-like views", round(float((best == yf).mean()), 3), "loss", round(float(-np.log(pf[np.arange(len(yf)), yf]).mean()), 3))
    # Sure: the lowest line at which nine in ten are right
    def line(m, want, low):
        for h in np.arange(low, 0.97, 0.01):
            s = m & (top >= h)
            if s.sum() < 8 or (best[s] == yf[s]).mean() >= want: return round(float(h), 2)
        return 0.97
    low = line(best != none, 0.92, 0.35); sure = [line(best == k, 0.88, low) for k in range(len(KINDS))]; S = np.array(sure); s = (best != none) & (top >= S[best])
    print("sure from", dict(zip(KINDS, sure)), "\nsure on", round(float(s.mean()), 3), "of those right", round(float((best[s] == yf[s]).mean()), 3))
    b0 = p[:, 0].argmax(1); t0 = p[:, 0].max(1)
    for k, kind in enumerate(KINDS):
        q = y0 == k; c = np.bincount(b0[q], minlength=len(KINDS)); c[k] = 0; g = q & (t0 >= S[b0]) & (b0 != none)
        print(f"  {kind:12s} right {(b0[q] == k).sum():3d}/{q.sum():3d}  sure {g.sum():3d}  sure but wrong {(g & (b0 != k)).sum():2d} |", ", ".join(f"{KINDS[j]} {c[j]}" for j in np.argsort(-c) if c[j]))
    file = f"{out}/Scenes-{name}.mlmodel"; convert(net, file, {"sure": json.dumps(sure)}); f = FromFile(file); print(f.about()); worst = 0
    for i in check[::20]:
        x = torch.from_numpy(squeeze(frame(picture(folder, rows[i]), rows[i]["id"] % 2 == 0))).permute(2, 0, 1)[None]
        with torch.no_grad(): worst = max(worst, float((net(x) - f(x)).abs().max()))
    print("the file against training, largest difference", worst, "| size", os.path.getsize(file) // 1024, "KB")

if __name__ == "__main__": teach(*sys.argv[2:4]) if sys.argv[1] == "teach" else learn(*sys.argv[2:5], float(sys.argv[5]))
