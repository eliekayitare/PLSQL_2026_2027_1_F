-- 78_update_business_rules.sql
UPDATE business_rule
   SET status='IMPLEMENTED'
 WHERE rule_id BETWEEN 'BR19' AND 'BR34'
   AND rule_id<> 'BR20';

UPDATE business_rule
   SET statement='A new nickname from a guest is written into the real table at once with source_tag GUEST_UNVERIFIED and shown as from guest, not verified. Answers that use it carry notice N008.',
       status='IMPLEMENTED'
 WHERE rule_id='BR25';

UPDATE business_rule
   SET statement='Every other guest contribution (corrections, missing values, new activities, new zones) is stored as PENDING and is not written into the real table until an administrator approves it, so verdicts use verified data only.',
       status='IMPLEMENTED'
 WHERE rule_id='BR26';

UPDATE business_rule
   SET statement='Guests cannot update or delete verified rows, and nothing in tables without a source tag. Administrators can, within the admin scope.',
       status='IMPLEMENTED'
 WHERE rule_id='BR30';

COMMIT;

SELECT rule_id,status
  FROM business_rule
 ORDER BY rule_id;
