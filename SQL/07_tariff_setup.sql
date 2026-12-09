INSERT INTO tariffs (
    tariff_name,
    price_per_kwh,
    effective_from,
    effective_to
)
VALUES (
    'Demonstration Tariff',
    100,
    DATE '2006-12-16',
    DATE '2010-11-26'
);

COMMIT;