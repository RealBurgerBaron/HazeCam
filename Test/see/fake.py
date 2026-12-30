# Made-up study data, only to try the tools before the real numbers exist
import gzip, json, os, sys
import numpy as np
import train as T
out = sys.argv[1]; os.makedirs(out, exist_ok=True); R = np.random.default_rng(0); C = np.abs(R.normal(size=(15, 2048))); rows, P, i = [], [], 0
for k, kind in enumerate(T.KINDS):
    for part, n in (("check", 6), ("learn", 60)):
        for j in range(n):
            i += 1
            r = dict(id=i, kind=kind, part=part, query=f"{part}{j % 8}", title=f"{chr(97 + j % 26)}{chr(97 + j // 26)}{part} {kind}", who=f"{part}{j}", way=0, wide=bool(j % 2), labels={"food": .3, "sign": float(R.random())},
                     things=[dict(name="cup", sure=.5, box=[0.4, 0.4, .2, .1])], texts=[[0.1, 0.1, .2, .1]])
            if part == "check": r.update(luma=[int(x) for x in R.integers(0, 255, 3072)], salient=[[0.3, 0.3, 0.4, 0.4]], inBox={k: {"sign": 0.5} for k in T.KINDS})
            rows.append(r); P.append(np.abs(C[k] + R.normal(size=2048) * 2))
json.dump(dict(size=2048, rows=rows), gzip.open(out + "/seen.json.gz", "wt")); np.array(P, "<f2").tofile(out + "/prints.f16")
