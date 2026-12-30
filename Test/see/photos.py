# Fetches freely licensed test photos from Wikimedia Commons. They stay on the runner.
import json, re, os, sys, time, urllib.parse, urllib.request, urllib.error
UA = "CameraGuideTest/1.0 (small private recognition test; python-urllib)"
API = "https://commons.wikimedia.org/w/api.php?"
KINDS = {
  "treat": ['ramen bowl', 'sushi plate', 'cake slice plate', 'latte art coffee cup', 'hamburger fries'],
  "sign": ['neon sign night', 'incategory:"Neon signs in Japan"', 'neon sign bar cafe'],
  "shopWindow": ['storefront shop street', 'shop front window display', 'convenience store Japan exterior'],
  "vending": ['vending machines Japan street', 'incategory:"Vending machines in Japan"', 'Japanese drink vending machine'],
  "lantern": ['street lamp night', 'paper lanterns Japan', 'lamp post lantern'],
  "corridor": ['hallway interior', 'hotel corridor', 'pedestrian tunnel underpass'],
  "trainWindow": ['JR East train platform', 'train interior seats', 'tram street'],
  "shelves": ['bookshelf books', 'library shelves', 'bookstore shelves'],
  "station": ['train station concourse', 'metro station platform empty', 'airport terminal interior'],
  "crosswalk": ['pedestrian crossing zebra', 'Shibuya crossing', 'crosswalk Japan'],
  "view": ['waterfall', 'forest path trees', 'mountain lake landscape'],
  "detail": ['parked bicycle', 'cat sitting', 'dog portrait', 'parked car', 'bronze statue'],
  "mirror": ['mirror selfie', 'self-portrait in mirror camera'],
  "street": ['street scene city buildings', 'Tokyo street buildings', 'city skyline'],
}
# Titles that say the photo is not of the thing searched for
SKIP = re.compile(r"logo|magazine|poster|drawing|painting|engraving|postcard|map|plan |book cover|\(1[89]\d\d\)|18\d\d|19[0-6]\d|view from|diagram|stamp|screenshot", re.I)
def get(url, raw=False):
    for n in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=40) as r:
                d = r.read(); return d if raw else json.loads(d)
        except urllib.error.HTTPError as e:
            print("http", e.code, e.headers.get("Retry-After"), url[:60], flush=True)
            if e.code != 429 and e.code < 500: return None
            time.sleep(min(60, int(e.headers.get("Retry-After") or 5 * (n + 1))))
        except Exception as e: print("failed", repr(e)[:150], flush=True); time.sleep(3)
    return None
per, out = int(sys.argv[2]), sys.argv[1]
os.makedirs(out, exist_ok=True); rows, seen = [], set()
for kind, queries in KINDS.items():
    pools = []
    for q in queries:
        d = get(API + urllib.parse.urlencode(dict(action="query", format="json", generator="search", gsrnamespace=6, gsrlimit=20, gsrsearch=q + " filetype:bitmap filew:>900",
              prop="imageinfo", iiprop="url|size|mime", iiurlwidth=640)))
        if "error" in (d or {}): print(d["error"], flush=True)
        time.sleep(2.5)
        pages = sorted(((d or {}).get("query") or {}).get("pages", {}).values(), key=lambda p: p.get("index", 99))
        pools.append(pages); print(kind, q, len(pages), flush=True)
    n = 0
    while n < per and any(pools):
        for i, pool in enumerate(pools):
            while pool and n < per:
                p = pool.pop(0); info = (p.get("imageinfo") or [{}])[0]; id = p["pageid"]
                if id in seen or SKIP.search(p["title"]) or info.get("mime") != "image/jpeg" or not 0.5 < info["width"] / info["height"] < 2.1: continue
                seen.add(id); b = get(info["thumburl"], True); time.sleep(0.4)
                if not b: continue
                open(f"{out}/{id}.jpg", "wb").write(b)
                rows.append(dict(id=id, kind=kind, query=queries[i], title=p["title"][5:], page=info["descriptionurl"]))
                n += 1; break
    print(kind, n, flush=True)
json.dump(rows, open(f"{out}/photos.json", "w"), ensure_ascii=False, indent=0)
