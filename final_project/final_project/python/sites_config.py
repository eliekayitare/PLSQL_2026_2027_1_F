# sites_config.py
# The 20 sites we collect weather for. Coordinates are APPROXIMATE district-level
# points, not surveyed farm locations. Open-Meteo snaps each point to its weather grid.
# Cooperative names are SAMPLE names made up for this demo (they are not real cooperatives).

# (site_code, site_name, district, crop, cooperative_name, latitude, longitude)
SITES = [
    ("HUY-C1", "Huye coffee site",       "Huye",       "COFFEE", "Huye Coffee Growers (sample)",        -2.60, 29.74),
    ("NYR-C1", "Nyaruguru coffee site",  "Nyaruguru",  "COFFEE", "Nyaruguru Coffee Growers (sample)",   -2.70, 29.52),
    ("GIS-C1", "Gisagara coffee site",   "Gisagara",   "COFFEE", "Gisagara Coffee Growers (sample)",    -2.61, 29.85),
    ("KAM-C1", "Kamonyi coffee site",    "Kamonyi",    "COFFEE", "Kamonyi Coffee Growers (sample)",     -2.00, 29.90),
    ("MUH-C1", "Muhanga coffee site",    "Muhanga",    "COFFEE", "Muhanga Coffee Growers (sample)",     -2.08, 29.75),
    ("KAR-C1", "Karongi coffee site",    "Karongi",    "COFFEE", "Karongi Coffee Growers (sample)",     -2.06, 29.35),
    ("RUT-C1", "Rutsiro coffee site",    "Rutsiro",    "COFFEE", "Rutsiro Coffee Growers (sample)",     -1.95, 29.33),
    ("NYA-C1", "Nyamasheke coffee site", "Nyamasheke", "COFFEE", "Nyamasheke Coffee Growers (sample)",  -2.35, 29.14),
    ("RUS-C1", "Rusizi coffee site",     "Rusizi",     "COFFEE", "Rusizi Coffee Growers (sample)",      -2.48, 28.95),
    ("NGO-C1", "Ngororero coffee site",  "Ngororero",  "COFFEE", "Ngororero Coffee Growers (sample)",   -1.87, 29.62),
    ("NMG-T1", "Nyamagabe tea site",     "Nyamagabe",  "TEA",    "Nyamagabe Tea Growers (sample)",      -2.47, 29.57),
    ("NYB-T1", "Nyabihu tea site",       "Nyabihu",    "TEA",    "Nyabihu Tea Growers (sample)",        -1.67, 29.50),
    ("RUB-T1", "Rubavu tea site",        "Rubavu",     "TEA",    "Rubavu Tea Growers (sample)",         -1.68, 29.35),
    ("GIC-T1", "Gicumbi tea site",       "Gicumbi",    "TEA",    "Gicumbi Tea Growers (sample)",        -1.58, 30.07),
    ("RUL-T1", "Rulindo tea site",       "Rulindo",    "TEA",    "Rulindo Tea Growers (sample)",        -1.75, 30.05),
    ("GAK-T1", "Gakenke tea site",       "Gakenke",    "TEA",    "Gakenke Tea Growers (sample)",        -1.69, 29.78),
    ("MUS-T1", "Musanze tea site",       "Musanze",    "TEA",    "Musanze Tea Growers (sample)",        -1.50, 29.63),
    ("BUR-T1", "Burera tea site",        "Burera",     "TEA",    "Burera Tea Growers (sample)",         -1.47, 29.84),
    ("NYA-T1", "Nyamasheke tea site",    "Nyamasheke", "TEA",    "Nyamasheke Tea Growers (sample)",     -2.43, 29.07),
    ("RUS-T1", "Rusizi tea site",        "Rusizi",     "TEA",    "Rusizi Tea Growers (sample)",         -2.55, 29.00),
]
