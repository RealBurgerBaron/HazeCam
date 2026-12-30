# Fetches freely licensed test photos from Wikimedia Commons. They stay on the runner.
import json, os, sys, time, urllib.parse, urllib.request, urllib.error
UA = "CameraGuideTest/1.0 (small private recognition test; python-urllib)"
API = "https://commons.wikimedia.org/w/api.php?"
KINDS = {
  "treat": ['incategory:"Ramen"', 'incategory:"Ramen in Japan"', 'ramen bowl', 'cake slice plate', 'sushi plate', 'latte coffee cup', 'hamburger plate', 'parfait dessert'],
  "sign": ['neon sign night', 'incategory:"Neon signs in Japan"', 'shop sign kanji', 'neon sign bar', 'road sign Japan'],
  "shopWindow": ['storefront shop street', 'incategory:"Shops in Tokyo"', 'shop front window display', 'convenience store Japan exterior', 'bakery storefront'],
  "vending": ['vending machine Japan', 'incategory:"Vending machines in Japan"', 'drink vending machines street Japan'],
  "lantern": ['street lamp', 'paper lantern Japan', 'chochin lantern', 'street light night lamp post', 'stone lantern garden'],
  "corridor": ['hallway interior corridor', 'hotel corridor', 'long corridor building', 'pedestrian tunnel underpass'],
  "trainWindow": ['train Japan railway EMU', 'train interior seats', 'JR East train platform', 'tram street', 'train window view'],
  "shelves": ['bookshelf books', 'library shelves', 'bookstore shelves', 'magazine rack shop'],
  "station": ['train station concourse', 'station hall interior', 'metro station platform empty', 'airport terminal interior'],
  "crosswalk": ['pedestrian crossing zebra', 'crosswalk street Japan', 'Shibuya crossing', 'zebra crossing road'],
  "view": ['waterfall', 'forest trees', 'mountain lake landscape', 'bamboo forest'],
  "detail": ['bicycle parked', 'parked car', 'cat sitting', 'dog portrait', 'bronze statue', 'flower close up', 'umbrella', 'motorcycle parked'],
  "mirror": ['mirror selfie', 'mirror self-portrait camera', 'photographer reflection mirror selfie'],
  "street": ['street scene city buildings', 'Tokyo street buildings', 'city skyline', 'alley Japan street'],
}
def get(url, raw=False):
    for n in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=40) as r:
                d = r.read(); return d if raw else json.loads(d)
        except urllib.error.HTTPError as e:
            if e.code != 429 and e.code < 500: return None
            time.sleep(int(e.headers.get("Retry-After") or 5 * (n + 1)))
        except Exception: time.sleep(3)
    return None
per, out = int(sys.argv[2]), sys.argv[1]
os.makedirs(out, exist_ok=True); rows, seen = [], set()
for kind, queries in KINDS.items():
    pools = []
    for q in queries:
        d = get(API + urllib.parse.urlencode(dict(action="query", format="json", generator="search", gsrnamespace=6, gsrlimit=20, gsrsearch=q + " filetype:bitmap filew:>900",
              prop="imageinfo", iiprop="url|size|mime|extmetadata", iiurlwidth=640, iiextmetadatafilter="LicenseShortName")))
        time.sleep(0.5)
        pages = sorted(((d or {}).get("query") or {}).get("pages", {}).values(), key=lambda p: p.get("index", 99))
        pools.append(pages); print(kind, q, len(pages), flush=True)
    n = 0
    while n < per and any(pools):
        for i, pool in enumerate(pools):
            while pool and n < per:
                p = pool.pop(0); info = (p.get("imageinfo") or [{}])[0]; id = p["pageid"]
                if id in seen or info.get("mime") != "image/jpeg" or not 0.5 < info["width"] / info["height"] < 2.1: continue
                seen.add(id); b = get(info["thumburl"], True); time.sleep(0.4)
                if not b: continue
                open(f"{out}/{id}.jpg", "wb").write(b)
                rows.append(dict(id=id, kind=kind, query=queries[i], title=p["title"][5:], page=info["descriptionurl"], license=info.get("extmetadata", {}).get("LicenseShortName", {}).get("value", "")))
                n += 1; break
    print(kind, n, flush=True)
json.dump(rows, open(f"{out}/photos.json", "w"), ensure_ascii=False, indent=0)
