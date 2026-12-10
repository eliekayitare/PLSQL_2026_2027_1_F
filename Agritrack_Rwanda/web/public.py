"""
AgriTrack Rwanda - web/public.py
Everything the PUBLIC home page shows: graphs, insights and predictions.

All of it is read as AGRITRACK_PUBLIC from the V_PUB_* views (file 27):
totals only, checked data only, read only. No login is needed.
"""
from db import public_query


def fmt(number):
    """12345.6 -> '12,346'"""
    return f"{number:,.0f}" if number is not None else "-"


# ---------------------------------------------------------------------
# Graphs
# ---------------------------------------------------------------------
def dashboard():
    """The data behind the graphs, one list per graph."""
    d = {}
    d["summary"] = public_query("SELECT * FROM v_pub_summary")[0]

    d["crops"] = public_query("""
        SELECT crop_name,
               ROUND(SUM(total_kg) / 1000, 1)                            AS tonnes,
               SUM(farmers)                                              AS farmers,
               ROUND(SUM(total_kg) / NULLIF(SUM(area_ha), 0) / 1000, 2)  AS yield_t_ha
        FROM   v_pub_harvest
        GROUP  BY crop_name
        ORDER  BY tonnes DESC
        FETCH  FIRST 10 ROWS ONLY""")

    d["districts"] = public_query("""
        SELECT district_name, province_name,
               ROUND(SUM(total_kg) / 1000, 1) AS tonnes,
               SUM(farmers)                   AS farmers
        FROM   v_pub_harvest
        GROUP  BY district_name, province_name
        ORDER  BY tonnes DESC""")

    # fodder crops (Napia grass ...) are grown to feed animals and are weighed fresh:
    # 260,000 tonnes of grass would hide what happens to food crops, so they are shown apart
    d["fodder"] = public_query("""
        SELECT ROUND(SUM(total_kg) / 1000) AS tonnes,
               ROUND(SUM(fodder_kg) / NULLIF(SUM(total_kg), 0) * 100, 1) AS fed_pct
        FROM   v_pub_harvest_use
        WHERE  UPPER(crop_name) LIKE '%FODDER%'""")[0]

    d["uses"] = public_query("""
        SELECT use_name, ROUND(kg / NULLIF(SUM(kg) OVER (), 0) * 100, 1) AS pct, ROUND(kg / 1000) AS tonnes
        FROM  (SELECT SUM(sold_kg) AS sold, SUM(eaten_kg) AS eaten, SUM(stored_kg) AS stored,
                      SUM(seed_kg) AS seed, SUM(fodder_kg) AS fodder, SUM(lost_kg) AS lost,
                      SUM(other_kg) AS other
               FROM   v_pub_harvest_use
               WHERE  UPPER(crop_name) NOT LIKE '%FODDER%')          -- food crops only
        UNPIVOT (kg FOR use_name IN (sold AS 'Sold', eaten AS 'Eaten at home', stored AS 'Stored',
                                     seed AS 'Kept as seed', fodder AS 'Animal fodder', lost AS 'Lost',
                                     other AS 'Gifts, wages and other'))
        ORDER  BY kg DESC""")

    d["losses"] = public_query("""
        SELECT crop_name,
               ROUND(SUM(lost_kg) / NULLIF(SUM(total_kg), 0) * 100, 1) AS loss_pct,
               SUM(farmers)                                            AS farmers
        FROM   v_pub_harvest_use
        WHERE  UPPER(crop_name) NOT LIKE '%FODDER%'
        GROUP  BY crop_name
        HAVING SUM(farmers) >= 100                 -- only crops grown by many farmers
        ORDER  BY loss_pct DESC
        FETCH  FIRST 10 ROWS ONLY""")

    d["sexes"] = public_query("""
        SELECT f.farmer_sex AS sex, f.farmers, f.avg_harvest_kg, u.sold_pct
        FROM  (SELECT farmer_sex, SUM(farmers) AS farmers,
                      ROUND(SUM(total_harvest_kg) / NULLIF(SUM(farmers), 0)) AS avg_harvest_kg
               FROM   v_pub_farmers WHERE farmer_sex IN ('Women', 'Men') GROUP BY farmer_sex) f
        JOIN  (SELECT farmer_sex, ROUND(SUM(sold_kg) / NULLIF(SUM(total_kg), 0) * 100, 1) AS sold_pct
               FROM   v_pub_harvest_use GROUP BY farmer_sex) u ON u.farmer_sex = f.farmer_sex
        ORDER  BY f.farmer_sex DESC""")

    d["animals"] = public_query("""
        SELECT species, SUM(animals) AS animals, SUM(households) AS households
        FROM   v_pub_livestock
        GROUP  BY species
        HAVING SUM(animals) > 0
        ORDER  BY animals DESC""")

    d["milk"] = public_query("""
        SELECT month_label, SUM(litres) AS litres, SUM(litres_sold) AS litres_sold
        FROM   v_pub_milk
        GROUP  BY milk_month, month_label
        ORDER  BY milk_month""")
    return d


def insights(d):
    """The main lesson of each graph, in plain words."""
    crops, districts, uses = d["crops"], d["districts"], d["uses"]
    losses, sexes, milk = d["losses"], d["sexes"], d["milk"]
    out = {}
    all_t = d["summary"]["HARVEST_TONNES"] or 1
    if len(crops) >= 2:
        out["crops"] = (f"{crops[0]['CROP_NAME']} and {crops[1]['CROP_NAME']} make up "
                        f"{(crops[0]['TONNES'] + crops[1]['TONNES']) / all_t * 100:.0f}% of all the checked harvest.")
    if districts:
        top5 = [x["PROVINCE_NAME"] for x in districts[:5]]
        out["districts"] = (f"{districts[0]['DISTRICT_NAME']} ({districts[0]['PROVINCE_NAME']}) harvested the most: "
                            f"{fmt(districts[0]['TONNES'])} tonnes. The top 5 districts are mostly in the "
                            f"{max(set(top5), key=top5.count)} province.")
    if uses:
        lost = next((u["PCT"] for u in uses if u["USE_NAME"] == "Lost"), 0)
        out["uses"] = (f"Of the food crops, the largest share is '{uses[0]['USE_NAME'].lower()}' ({uses[0]['PCT']}%), "
                       f"then '{uses[1]['USE_NAME'].lower()}' ({uses[1]['PCT']}%). About {lost}% is lost.")
        fod = d.get("fodder") or {}
        if fod.get("TONNES"):
            out["uses"] += (f" Fodder crops (such as Napia grass) are left out: {fmt(fod['TONNES'])} tonnes, "
                            f"{fod['FED_PCT']}% of it fed to animals.")
    out["losses"] = (f"{losses[0]['CROP_NAME']} loses the most: {losses[0]['LOSS_PCT']}% of its harvest."
                     if losses else "No losses recorded.")
    out["sexes"] = " ".join(f"{s['SEX']}: {fmt(s['FARMERS'])} farmers, average harvest {fmt(s['AVG_HARVEST_KG'])} kg, "
                            f"{s['SOLD_PCT']}% sold." for s in sexes)
    out["milk"] = (f"Milk was highest in {max(milk, key=lambda m: m['LITRES'])['MONTH_LABEL']} and lowest in "
                   f"{min(milk, key=lambda m: m['LITRES'])['MONTH_LABEL']}.") if milk else "No milk recorded."
    return out


# ---------------------------------------------------------------------
# Prediction
# ---------------------------------------------------------------------
def models():
    return public_query("SELECT * FROM v_pub_model ORDER BY chosen DESC, mae_test")


def prediction_points():
    return public_query("SELECT * FROM v_pub_prediction_sample")


def model_insight(rows):
    if not rows:
        return None
    best = next((m for m in rows if m["CHOSEN"] == "Y"), rows[0])
    other = next((m for m in rows if m is not best), None)
    gap = best["R2_TRAIN"] - best["R2_TEST"]
    return (f"{best['MODEL_NAME']} was chosen: on harvests it never saw, its typical mistake is "
            f"{fmt(best['MAE_TEST'])} kg"
            + (f", against {fmt(other['MAE_TEST'])} kg for {other['MODEL_NAME'].lower()}" if other else "")
            + f". R² falls from {best['R2_TRAIN']} (train) to {best['R2_TEST']} (test): "
            + ("a small gap, so it learned a pattern rather than memorising."
               if gap < 0.15 else "some overfitting, but it is still the best on new data."))


def milk_forecast(months=6):
    """A straight line through the real months (REGR_SLOPE / REGR_INTERCEPT), continued forward."""
    return public_query("""
        WITH months AS (
          SELECT milk_month, SUM(litres) AS litres, SUM(litres_sold) AS sold,
                 ROW_NUMBER() OVER (ORDER BY milk_month) AS x
          FROM   v_pub_milk GROUP BY milk_month
        ),
        line AS (
          SELECT REGR_SLOPE(litres, x) AS b, REGR_INTERCEPT(litres, x) AS a, REGR_R2(litres, x) AS r2,
                 REGR_SLOPE(sold, x) AS b_sold, REGR_INTERCEPT(sold, x) AS a_sold,
                 MAX(x) AS last_x, MAX(milk_month) AS last_month
          FROM   months
        ),
        ahead AS (SELECT LEVEL AS k FROM dual CONNECT BY LEVEL <= :months)
        SELECT m.milk_month AS month_date, TO_CHAR(m.milk_month, 'Mon YYYY') AS month_label, 'ACTUAL' AS kind,
               ROUND(m.litres) AS litres, ROUND(m.sold) AS litres_sold, ROUND(l.a + l.b * m.x) AS trend,
               ROUND(l.b) AS litres_per_month, ROUND(l.r2, 2) AS r2
        FROM   months m CROSS JOIN line l
        UNION ALL
        SELECT ADD_MONTHS(l.last_month, f.k), TO_CHAR(ADD_MONTHS(l.last_month, f.k), 'Mon YYYY'), 'FORECAST',
               ROUND(GREATEST(l.a + l.b * (l.last_x + f.k), 0)),
               ROUND(GREATEST(l.a_sold + l.b_sold * (l.last_x + f.k), 0)),
               ROUND(GREATEST(l.a + l.b * (l.last_x + f.k), 0)), ROUND(l.b), ROUND(l.r2, 2)
        FROM   line l CROSS JOIN ahead f
        ORDER  BY 1""", {"months": months})


def milk_insight(milk):
    actual = [m for m in milk if m["KIND"] == "ACTUAL"]
    future = [m for m in milk if m["KIND"] == "FORECAST"]
    if not (actual and future):
        return "Not enough milk data for a forecast."
    slope, r2 = milk[0]["LITRES_PER_MONTH"], milk[0]["R2"]
    trust = ("a good fit" if r2 >= 0.7 else "a rough guide only" if r2 >= 0.3
             else "a weak guide: milk changes a lot from month to month")
    return (f"Milk {'goes up' if slope > 0 else 'goes down'} by about {fmt(abs(slope))} litres per month. "
            f"Expected in {future[0]['MONTH_LABEL']}: {fmt(future[0]['LITRES'])} litres; "
            f"in {future[-1]['MONTH_LABEL']}: {fmt(future[-1]['LITRES'])} litres. "
            f"The straight line explains {r2 * 100:.0f}% of the ups and downs (R² = {r2}), so it is {trust}.")


def choices():
    """Districts and crops for the estimate form."""
    districts = public_query("""SELECT DISTINCT district_id, district_name FROM v_pub_crop_yield
                                WHERE district_id IS NOT NULL ORDER BY district_name""")
    crops = public_query("""SELECT crop_id, crop_name FROM v_pub_crop_yield
                            WHERE district_id IS NULL ORDER BY crop_name""")
    return districts, crops


def harvest_estimate(district_id, crop_id, area_sqm):
    """
    Expected kg for a crop on a plot: the middle yield (and the middle half)
    of checked harvests of that crop - in the district if it has at least
    10 of them, otherwise in all of Rwanda.
    """
    rows = public_query("""
        SELECT * FROM v_pub_crop_yield
        WHERE  crop_id = :crop AND (district_id = :district OR district_id IS NULL)
        ORDER  BY CASE WHEN district_id IS NOT NULL AND harvests >= 10 THEN 0
                       WHEN district_id IS NULL THEN 1 ELSE 2 END
        FETCH  FIRST 1 ROWS ONLY""", {"crop": crop_id, "district": district_id})
    if not rows:
        return None
    r = rows[0]
    to_kg = area_sqm / 10                  # t/ha x m2 / 10 = kg
    return {"CROP_NAME": r["CROP_NAME"], "BASED_ON": r["DISTRICT_NAME"], "HARVESTS": r["HARVESTS"],
            "MEDIAN_YIELD_T_HA": r["MEDIAN_YIELD_T_HA"],
            "LOW_KG": round(r["LOW_YIELD_T_HA"] * to_kg),
            "EXPECTED_KG": round(r["MEDIAN_YIELD_T_HA"] * to_kg),
            "HIGH_KG": round(r["HIGH_YIELD_T_HA"] * to_kg)}