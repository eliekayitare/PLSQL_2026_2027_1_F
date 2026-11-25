-- Decision: alerts are for wild animals only. Plants (e.g. planted Eucalyptus, Pinus,
-- Coffea arabica) are kept in the table but switched off.
UPDATE protected_species SET is_active = 'N'
 WHERE species_id IN (SELECT species_id FROM species WHERE NVL(kingdom, 'x') <> 'Animalia');
COMMIT;

SELECT is_active, COUNT(*) species FROM protected_species GROUP BY is_active;

SELECT COUNT(*) expected_alerts
  FROM sightings s JOIN protected_species p ON p.species_id = s.species_id AND p.is_active = 'Y';