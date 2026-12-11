"""Example photos for products.

The database has no product photos, so every product shows a photo of its category. The files are in
app/static/products (CC0, public domain or our own; CREDITS.csv lists the source of each one).
"""
from base64 import b64encode
from functools import lru_cache
from pathlib import Path

FOLDER = Path(__file__).parent / "static" / "products"

# Word in the product name -> photo set, for the hand-made demo products
BY_NAME = [("basket", "basket"), ("test mat", "mat"), ("kitenge", "fabric")]

# Part of the category name -> photo set. The first match wins, so precise words come first.
BY_CATEGORY = [
    ("carpet", "mat"), ("bed_bath", "bed"), ("coffee", "coffee"), ("flower", "flower"), ("christmas", "christmas"), ("party", "party"),
    ("diaper", "baby"), ("baby", "baby"), ("children", "kids"), ("female", "womenswear"), ("male_clothing", "menswear"),
    ("beach", "beach"), ("shoe", "shoes"), ("fashion_bag", "bag"), ("fashion_sport", "sportswear"), ("luggage", "luggage"),
    ("fashio", "womenswear"), ("office", "office"), ("bedroom", "bedroom"), ("mattress", "bedroom"), ("kitchen_dining", "dining"),
    ("living_room", "living"), ("decor", "decor"), ("furniture", "living"), ("tools_light", "light"), ("tools_safety", "safety"),
    ("tools_garden", "garden"), ("garden", "garden"), ("home_construction", "paint"), ("tools", "tools"), ("construction", "tools"),
    ("small_appliance", "smallapp"), ("appliance", "appliance"), ("air_cond", "fan"), ("comfort", "candle"), ("confort", "candle"),
    ("houseware", "houseware"), ("cuisine", "cooking"), ("cozinha", "cooking"), ("food", "food"), ("drink", "drink"),
    ("health", "beauty"), ("perfum", "perfume"), ("watch", "watch"), ("toy", "toy"), ("pet", "pet"), ("cool", "cool"),
    ("fixed_tele", "landline"), ("teleph", "phone"), ("tablet", "tablet"), ("game", "game"), ("pc_gamer", "game"),
    ("computer", "computer"), ("electronic", "electronics"), ("audio", "audio"), ("cine", "camera"), ("cds", "record"),
    ("dvd", "film"), ("musical_instr", "instrument"), ("music", "record"), ("book", "book"), ("stationery", "stationery"),
    ("craft", "craft"), ("agro", "agro"), ("industry", "business"), ("secur", "security"), ("auto", "auto"), ("sport", "sport"),
    ("art", "art"),
]


def _sets():
    """Photo set -> its file names."""
    found = {}
    for f in sorted(FOLDER.glob("*.jpg")):
        found.setdefault(f.stem.rsplit("_", 1)[0], []).append(f.name)
    return found


SETS = _sets()


@lru_cache(maxsize=None)
def _embed(file):
    """The photo as text that goes inside the page, so it shows even if static file serving is off."""
    return "data:image/jpeg;base64," + b64encode((FOLDER / file).read_bytes()).decode()


def picture(number, name, category):
    """The example photo for an <img> tag, or None if the files are missing. number takes turns through the set."""
    name, category = str(name).lower(), str(category).lower()
    chosen = next((s for word, s in BY_NAME if word in name), None) or next((s for word, s in BY_CATEGORY if word in category), "box")
    files = SETS.get(chosen)
    return _embed(files[int(number) % len(files)]) if files else None
