# Fetches freely licensed test photos from Wikimedia Commons. They stay on the runner.
import json, re, os, sys, time, urllib.parse, urllib.request, urllib.error
UA = "CameraGuideTest/1.0 (small private recognition test; python-urllib)"
API = "https://commons.wikimedia.org/w/api.php?"
KINDS = {  # Categories first; a search only when they hold too few
  "treat": (["Ramen", "Latte art", "Sushi", "Slices of cake", "Hamburgers", "Parfaits", "Japanese desserts"], "ramen bowl"),
  "sign": (["Neon signs in Japan", "Neon signs", "Shop signs in Japan", "Signs in Tokyo"], "neon sign night"),
  "shopWindow": (["Shops in Tokyo", "Shop fronts", "Storefronts", "Convenience stores in Japan", "Display windows"], "storefront shop"),
  "vending": (["Vending machines in Japan", "Beverage vending machines in Japan", "Vending machines in Tokyo", "Drink vending machines"], "vending machine Japan"),
  "lantern": (["Paper lanterns", "Street lights", "Street lights in Japan", "Chōchin", "Street lights at night"], "street lamp night"),
  "corridor": (["Corridors", "Hallways", "Hotel corridors", "Pedestrian tunnels"], "hallway interior"),
  "trainWindow": (["Trains in Japan", "Interiors of trains in Japan", "Passenger rail vehicle interiors", "Trams in Hiroshima", "Trains at stations"], "train interior seats"),
  "shelves": (["Bookshelves", "Bookcases", "Library shelves", "Bookshops in Tokyo"], "bookshelf books"),
  "station": (["Railway station concourses", "Interiors of train stations", "Interiors of railway stations", "Interior of Tokyo Station", "Airport terminal interiors"], "train station concourse"),
  "crosswalk": (["Pedestrian crossings in Japan", "Zebra crossings", "Pedestrian crossings", "Shibuya Crossing"], "zebra crossing"),
  "view": (["Waterfalls", "Forests", "Bamboo forests", "Mountains", "Waterfalls in Japan"], "waterfall"),
  "detail": (["Parked bicycles", "Bicycles in Japan", "Sitting cats", "Cats", "Dogs", "Bronze statues"], "parked bicycle"),
  "mirror": (["Mirror selfies", "Self-portraits with mirrors", "Self-portrait photographs with mirrors", "Selfies in mirrors"], "mirror selfie"),
  "street": (["Streets in Tokyo", "Street scenes", "Streets in Osaka", "Alleys in Japan", "Streets in Kyoto"], "Tokyo street"),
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
def ask(**how):
    d = get(API + urllib.parse.urlencode(dict(action="query", format="json", prop="imageinfo", iiprop="url|size|mime", iiurlwidth=640, **how)))
    if "error" in (d or {}): print(d["error"].get("code"), flush=True)
    time.sleep(1.5)
    return list(((d or {}).get("query") or {}).get("pages", {}).values())
for kind, (places, words) in KINDS.items():
    pools, queries = [], []
    for c in places:
        found = sorted(ask(generator="categorymembers", gcmtitle="Category:" + c, gcmtype="file", gcmlimit=50), key=lambda p: p["pageid"] * 7919 % 10007)
        print(kind, c, len(found), flush=True)
        if found: pools.append(found); queries.append(c)
    if sum(map(len, pools)) < 25:
        for n in range(3):
            found = ask(generator="search", gsrnamespace=6, gsrlimit=30, gsrsearch=words + " filetype:bitmap")
            if found: pools.append(found); queries.append(words); break
            time.sleep(10)
        print(kind, "search", words, len(found), flush=True)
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
