# Fetches freely licensed photos from Wikimedia Commons for the scene classifier. They stay on the runner.
# Every category belongs to one part only: test (looked at once), check (tuning) or learn.
import hashlib, json, os, random, re, sys, time, urllib.error, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
UA = "CameraGuideTest/1.1 (small private recognition test; python-urllib)"
API = "https://commons.wikimedia.org/w/api.php?"
WANT = {"test": 30, "check": 28, "learn": 125}
def L(s): return [x.strip() for x in s.split("|") if x.strip()]
# kind: test, check, learn; the last entry of each, after "?", is a title search used when the categories hold too few
KINDS = {
 "treat": ("Tempura|Tonkatsu|Crêpes|Gyōza|Cappuccino|Onigiri|Katsudon|Shaved ice in Japan ?tempura", "Soba|Pancakes|Okonomiyaki|Iced coffee|Matcha desserts ?pancakes",
   "Ramen|Sushi|Latte art|Hamburgers|Slices of cake|Japanese desserts|Parfaits|Donburi|Udon|Japanese curry|Ice cream cones|Bento|Takoyaki|Coffee cups|Pizzas|Breakfasts|Doughnuts|Drinks of Japan ?ramen"),
 "sign": ("Neon signs in Tokyo|Neon signs in Osaka|Signs in Kyoto|Neon signs in Las Vegas|Shop signs in Germany|Glico Man sign in Dotonbori|Neon signs in Hong Kong ?neon Osaka", "Signs in Osaka|Neon signs in the United States|Billboards in Tokyo|Neon signs in Germany ?neon sign bar",
   "Neon signs in Japan|Neon signs|Shop signs in Japan|Signs in Tokyo|Signs in Japan|Billboards in Japan|Restaurant signs|Illuminated signs|Neon signs in France|Neon signs in Canada|Illuminated advertising|Shop signs|Pub signs in London|Street signs in Japan ?neon sign"),
 "shopWindow": ("Shops in Paris|Shops in London|Shop windows in Paris|Ramen shops in Japan|Izakaya|Shops in Yokohama|Restaurants in Osaka ?boutique", "Shops in Kyoto|Lawson in Japan|Bakeries in Japan|Shop windows in Germany ?storefront",
   "Shops in Tokyo|Shop fronts|Storefronts|Convenience stores in Japan|Display windows|Shop windows|Shops in Osaka|7-Eleven in Japan|FamilyMart in Japan|Coffee shops in Japan|Cafés in Tokyo|Restaurants in Tokyo|Shops in Japan|Boutiques|Shops in Berlin ?shop front"),
 "vending": ("Vending machines in Osaka|Vending machines in Osaka Prefecture|Vending machines in Kyoto Prefecture|Cigarette vending machines|Vending machines in the United States|Vending machines in Hokkaido|Vending machines in Taiwan ?Getränkeautomat", "Vending machines in Tokyo|Ice cream vending machines|Vending machines in France|Vending machines in China ?distributeur automatique",
   "Vending machines in Japan|Beverage vending machines in Japan|Beverage vending machines|Drink vending machines|Vending machines|Vending machines in Germany|Coca-Cola vending machines|Food vending machines|Snack vending machines|Newspaper vending machines|Vending machines in the United Kingdom|Vending machines in South Korea|Coffee vending machines|Suntory vending machines ?vending machine"),
 "lantern": ("Paper lanterns in Japan|Street lights in Tokyo|Street lights in Paris|Chandeliers|Red lanterns|Lanterns in Vietnam|Street lights in Kyoto ?chochin", "Street lights in Germany|Akachōchin|Lanterns in China|Hanging lamps|Table lamps ?street lamp",
   "Paper lanterns|Chōchin|Street lights|Street lights in Japan|Street lights at night|Lanterns in Japan|Lanterns|Lamps|Candles|Sky lanterns|Pendant lamps|Street lights in the United Kingdom|Gas street lights|Light bulbs|Lanterns at night|Christmas lights ?lantern night"),
 "corridor": ("Corridors in France|Corridors in the United Kingdom|Pedestrian tunnels in Germany|Corridors in Poland|Corridors in Italy|Hotel corridors in Japan|School corridors ?corridoio", "Corridors in the United States|Office corridors|Pedestrian tunnels in Japan|Hospital corridors ?hospital corridor",
   "Corridors|Hallways|Hotel corridors|Pedestrian tunnels|Pedestrian underpasses|Corridors in Germany|Corridors in Japan|Corridors in Hong Kong|Corridors in Spain|Corridors in the Czech Republic|Pedestrian tunnels in Hong Kong|Corridors in Austria|Underground passages|Pedestrian subways ?hallway"),
 "trainWindow": ("Interiors of JR East trains|JR East E235 series|N700 series Shinkansen|Interiors of trams|Enoshima Electric Railway trains|Interiors of Tokyo Metro trains|Interiors of Shinkansen trains ?E235 interior", "Interiors of metro trains|Trams in Tokyo|Hankyu trains|Interiors of high-speed trains ?tram interior",
   "Trains in Japan|Passenger rail vehicle interiors|Interiors of trains in Japan|Interiors of trains|Interior of trains|Trams in Hiroshima|Trains at stations|Yamanote Line|Shinkansen trains|Interiors of passenger trains|Interiors of railcars|Interiors of electric multiple units|MTR train interiors|Tokyo Metro trains|Odakyu trains|Views from trains|Trams in Japan ?train interior"),
 "shelves": ("Interiors of libraries|Bookshelves in the United States|Interiors of bookshops|Interiors of supermarkets|Grocery store shelves|Record shop interiors|Bookshops in Japan ?library shelves", "Bookshops in Tokyo|Shoe shops|Interiors of libraries in Germany|Interiors of convenience stores ?bookcase",
   "Bookshelves|Bookcases|Library shelves|Library interiors|Shelves|Supermarket shelves|Library stacks|Shelving|Store shelves|Record shops|Bookstore interiors|Supermarket interiors|Private libraries|Interiors of bookstores|Libraries by interior|Interiors of shops in Japan ?bookshelf"),
 "station": ("Interior of Osaka Station|Interior of Shinjuku Station|Interior of Grand Central Terminal|Platforms of Tokyo Station|Interior of Ueno Station|Ikebukuro Station|Interiors of railway stations in Germany|Interior of Nagoya Station ?station concourse", "Interior of Kyoto Station|Shibuya Station|Ueno Station|Interior of Narita International Airport ?station hall",
   "Railway station concourses|Interiors of train stations|Interiors of railway stations|Interior of Tokyo Station|Airport terminal interiors|Airport interiors|Shinjuku Station|Railway platforms in Japan|Railway station platforms in Japan|Ticket gates in Japan|Ticket gates|Interiors of metro stations|Interiors of railway stations in Japan|Railway station halls|Interior of Haneda Airport|Interior of Yokohama Station|Tokyo Metro stations|Interior of Hauptbahnhof Berlin ?station interior"),
 "crosswalk": ("Pedestrian crossings in Tokyo|Pedestrian crossings in Osaka|Zebra crossings in the United Kingdom|Pedestrian crossings in France|Pedestrian crossings in China|Zebra crossings in Hong Kong|Pedestrian crossings in Poland ?Zebrastreifen", "Scramble crossings|Zebra crossings in France|Pedestrian crossings in Italy|Pedestrian crossings in Kyoto ?passage piéton",
   "Pedestrian crossings in Japan|Zebra crossings|Pedestrian crossings|Shibuya Crossing|Pedestrian crossings in Germany|Zebra crossings in Germany|Pedestrian crossings in the United States|Pedestrian crossings in Hong Kong|Pedestrian crossings in Taiwan|Pedestrian crossings in Spain|Pedestrian crossings in Russia|Pedestrian crossings in the United Kingdom|Crosswalks|Pedestrian crossings in South Korea ?zebra crossing"),
 "view": ("Forests of Japan|Bamboo forests in Japan|Mountains of Nagano prefecture|Lakes|Canyons|Beaches of Okinawa prefecture|Views of Mount Fuji from Lake Kawaguchi ?bamboo grove", "Landscapes of Japan|Valleys|Cliffs|Rivers of Kyoto prefecture ?mountain lake",
   "Waterfalls|Forests|Bamboo forests|Mountains|Waterfalls in Japan|Beaches of Japan|Lakes of Japan|Mount Fuji|Views of Mount Fuji|Forest paths|Rivers of Japan|Sunsets|Beaches|Coasts of Japan|Autumn in Japan|Rice fields in Japan|Hiking trails in Japan ?waterfall"),
 "street": ("Streets in Yokohama|Streets in Nagoya|Streets in Sapporo|Omoide Yokochō|Pontochō|Streets in Hong Kong|Alleys in Tokyo|Streets in Taipei ?yokocho", "Streets in Fukuoka|Shinjuku Golden Gai|Streets in Seoul|Streets in Kobe ?back street",
   "Streets in Tokyo|Street scenes|Streets in Osaka|Alleys in Japan|Streets in Kyoto|Alleys|Streets in Shinjuku|Streets in Shibuya|Streets at night|Shōtengai|Akihabara|Streets in Japan|Takeshita Street|Residential streets in Japan|Streets in Paris|Dōtonbori|Kabukichō ?Tokyo street"),
 "mirror": ("Self-portraits in mirrors|Photographers in mirrors|People reflected in mirrors|Mirror selfies|People and mirrors ?mirror selfie", "Selfies in mirrors|Women with mirrors|Selfies with mirrors ?bathroom selfie",
   "Self-portraits with mirrors|Self-portrait photographs with mirrors|Reflections in mirrors|Bathroom mirrors|Mirrors|Self-portrait photographs|Reflections of people|Wall mirrors|Selfies|Convex mirrors|Dressing rooms ?selfie mirror"),
 "detail": ("Bicycles in Tokyo|Statues in Tokyo|Jizō statues|Motor scooters|Umbrellas|Shiba Inu|Tulips|Lying cats ?tanuki statue", "Cats in Japan|Statues in Japan|Roses|Kei cars|Komainu ?cat sitting",
   "Parked bicycles|Bicycles in Japan|Bicycles|Sitting cats|Cats|Dogs|Bronze statues|Flowers|Cherry blossoms in Japan|Motorcycles in Japan|Honda motorcycles|Toys|Potted plants|Maneki-neko|Clocks|Garden gnomes|Stuffed animals|Classic cars|Statues of Buddha in Japan|Hydrangea|Birds of Japan ?parked bicycle"),
 "none": ("White walls|Cumulus clouds|Office desks|Bedrooms|Concrete textures|Portrait photographs of men|Asphalt|Tiled floors ?wall texture", "Plaster walls|Floor tiles|Computer keyboards|Men wearing glasses ?concrete wall",
   "Brick walls|Concrete walls|Walls|Wooden floors|Clouds|Ceilings|Blue sky|Tables|Human hands|Carpets|Living rooms|Offices|Curtains|Textures|Wood textures|Portrait photographs of women|Portrait photographs|Sky|Parking lots in Japan|Grey sky|Doors in Japan|Kitchens|Meeting rooms ?floor texture"),
}
MORE = {  # Words in the title, for learning only
 "treat": 'ramen|sushi|"cup of coffee"|dessert|bento|curry|"ice cream"|takoyaki|parfait|matcha|burger|cake|ラーメン|料理|noodles|beer glass', "sign": '"neon sign"|"neon signs"|"illuminated sign"|看板|ネオン|billboard|"shop sign"|"neon lights"|"bar sign"|"advertising sign"',
 "shopWindow": 'storefront|"shop front"|"shop window"|"convenience store"|コンビニ|boutique|居酒屋|"coffee shop"|bakery|"display window"|"restaurant exterior"|商店', "vending": '"vending machine"|"vending machines"|自動販売機|自販機|Getränkeautomat|"snack machine"|"drink machine"|"distributeur automatique"',
 "lantern": '"paper lantern"|"paper lanterns"|"street lamp"|"street light"|提灯|lantern|lamppost|chandelier|街灯|"red lantern"|"table lamp"', "corridor": 'corridor|hallway|"hotel corridor"|underpass|"pedestrian tunnel"|廊下|couloir|地下道|Korridor|"long corridor"',
 "trainWindow": '"train interior"|"interior of train"|車内|shinkansen|tram|電車|"inside train"|"subway train"|"train seats"|"metro train"|"tram interior"', "shelves": 'bookshelf|bookshelves|bookcase|"supermarket shelves"|本棚|"library interior"|"bookstore interior"|"library shelves"|"store shelves"|"supermarket interior"',
 "station": '"station concourse"|"station hall"|"station platform"|"airport terminal"|改札|"駅 ホーム"|"station interior"|コンコース|"metro station"|"subway station"|"departure hall"', "crosswalk": '"zebra crossing"|crosswalk|"pedestrian crossing"|横断歩道|"scramble crossing"|"shibuya crossing"|Zebrastreifen|"passage piéton"',
 "view": 'waterfall|"bamboo forest"|"mountain lake"|滝|"mount fuji"|beach|forest|coast|"rice field"|valley|river landscape', "street": '"street scene"|alley|"back street"|路地|"shopping street"|商店街|"street at night"|"narrow street"|横丁|"tokyo street"|"kyoto street"|"empty street"',
 "mirror": '"mirror selfie"|"selfie mirror"|"self portrait mirror"|"bathroom mirror"|"in the mirror"|"mirror reflection"|"selfie in the mirror"|"dressing mirror"|"mirror self-portrait"', "detail": 'bicycle|cat|statue|motorcycle|flower|dog|scooter|umbrella|"potted plant"|地蔵|toy|"vintage car"|自転車|猫|"alarm clock"',
 "none": '"concrete wall"|ceiling|"wooden floor"|"blue sky"|texture|"office desk"|bedroom|portrait|carpet|"living room"|clouds|hands|keyboard|"brick wall"|"meeting room"|curtain|"grey wall"|pavement'}
SKIP = re.compile(r"logo|magazine|poster|drawing|painting|engraving|postcard|\bmap\b|\bplan\b|book cover|\(1[89]\d\d\)|\b1[6-8]\d\d\b|\b19[0-7]\d\b|view from|diagram|stamp|screenshot|\bBHL|\bPage\b|rijksmuseum|\bMET\b|woodcut|print,|aerial|\bicon\b|sketch", re.I)
def get(url, raw=False):
    for n in range(5):
        if time.time() > END + 30: return None
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=40) as r:
                d = r.read(); return d if raw else json.loads(d)
        except urllib.error.HTTPError as e:
            print("http", e.code, e.headers.get("Retry-After"), url[:60], flush=True)
            if e.code != 429 and e.code < 500: return None
            time.sleep(min(60, int(e.headers.get("Retry-After") or 5 * (n + 1))))
        except Exception as e: print("failed", repr(e)[:150], flush=True); time.sleep(3)
    return None
def ask(**how):
    d = get(API + urllib.parse.urlencode(dict(action="query", format="json", prop="imageinfo", iiprop="url|size|mime|user", iiurlwidth=500, **how)))
    if "error" in (d or {}): print(d["error"].get("code"), flush=True)
    time.sleep(0.6)
    return list(((d or {}).get("query") or {}).get("pages", {}).values())
def search(q): return ask(generator="search", gsrnamespace=6, gsrlimit=50, gsrsort="random", gsrsearch=q + " filetype:bitmap")
END = time.time() + 60 * float(sys.argv[3]); out = sys.argv[1]; kinds = sys.argv[2].split(",")
os.makedirs(out, exist_ok=True); rows, seen = [], set()
def fine(p):
    i = (p.get("imageinfo") or [{}])[0]
    return p["pageid"] not in seen and not SKIP.search(p["title"]) and i.get("mime") == "image/jpeg" and i.get("thumburl") and 0.5 < i["width"] / i["height"] < 2.1
def fetch(job):
    if time.time() > END: return None
    b = get(job[1], True); time.sleep(0.15)
    if b: open(f"{out}/{job[0]['id']}.jpg", "wb").write(b); return job[0]
more = len(sys.argv) > 4
if more: WANT = {"test": 30, "learn": 330}
for kind in kinds:
    rnd = random.Random(kind)
    for part, line in (([("test", KINDS[kind][0])] if kind == "trainWindow" else []) + [("learn", "")]) if more else zip(("test", "check", "learn"), KINDS[kind]):
        if more and part == "learn":
            pools = []
            for w in MORE[kind].split("|"):
                for n in range(2):
                    found = [p for p in search("intitle:" + w) if fine(p)]
                    if found: pools.append((f"? {w} {n}", found))
            print(kind, "more", {c: len(p) for c, p in pools}, flush=True)
            places, words = "", ""
        else: places, words = line.rsplit("?", 1); pools = []
        for c in L(places):
            if time.time() > END - 60 or sum(len(p) for _, p in pools) > WANT[part] * 3 and len(pools) >= 7: break
            found = ask(generator="categorymembers", gcmtitle="Category:" + c, gcmtype="file", gcmlimit=100)
            if len(found) < 12: found += search(f'deepcat:"{c}"')       # The photos sit in its subcategories
            found = [p for p in {p["pageid"]: p for p in found}.values() if fine(p)]
            rnd.shuffle(found); print(kind, part, c, len(found), flush=True)
            if found: pools.append((c, found))
        if words and sum(len(p) for _, p in pools) < WANT[part] * 1.5:
            found = [p for p in search(f"intitle:{json.dumps(words, ensure_ascii=False)}") if fine(p)]
            print(kind, part, "titles with", words, len(found), flush=True)
            if found: pools.append(("? " + words, found))
        jobs, by = [], {}
        while len(jobs) < WANT[part] and any(p for _, p in pools):
            for c, pool in pools:
                while pool and len(jobs) < WANT[part]:
                    p = pool.pop(); i = p["imageinfo"][0]; who = hashlib.sha256(i.get("user", "?").encode()).hexdigest()[:8]
                    if p["pageid"] in seen or by.get(who, 0) >= max(4, WANT[part] // 8): continue     # Not one person's series
                    seen.add(p["pageid"]); by[who] = by.get(who, 0) + 1
                    jobs.append((dict(id=p["pageid"], kind=kind, part=part, query=c, title=p["title"][5:], who=who), i["thumburl"])); break
                else: continue
            if not any(p for _, p in pools): break
        with ThreadPoolExecutor(3) as pool: got = [r for r in pool.map(fetch, jobs) if r]
        rows += got; print("==", kind, part, len(got), flush=True)
json.dump(rows, open(f"{out}/photos-{'more-' if more else ''}{kinds[0]}.json", "w"), ensure_ascii=False, indent=0)
