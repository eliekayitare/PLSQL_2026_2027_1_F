-- =====================================================================
-- SokoTrust | 45_seed_demo_users.sql   (run as SOKOTRUST)
-- Demo accounts for the six roles, created through SECURITY_PKG so the
-- passwords are salted + hashed. ALL DEMO PASSWORDS: Demo#2026
-- Also creates two demo sellers to show the licence workflow live:
--   kigali_crafts  -> licence verified by the RDB officer (can sell)
--   nyamirambo_mart-> licence submitted, still waiting (cannot sell)
-- =====================================================================
SET ECHO ON
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DECLARE
  v_admin NUMBER; v_rdb NUMBER; v_co NUMBER; v_rica NUMBER;
  v_c1 NUMBER; v_c2 NUMBER; v_s1 NUMBER; v_s2 NUMBER;
  v_seller1 NUMBER; v_seller2 NUMBER; v_lic1 NUMBER; v_lic2 NUMBER; v_p NUMBER;
  c_pwd CONSTANT VARCHAR2(20) := 'Demo#2026';
BEGIN
  security_pkg.bootstrap_admin('admin', c_pwd, 'System Administrator', 'admin@sokotrust.rw');
  SELECT user_id INTO v_admin FROM users WHERE username = 'admin';

  v_rdb  := security_pkg.admin_create_user(v_admin, 'rdb_officer', c_pwd, 'RDB Licence Officer',
                                           'rdb.officer@sokotrust.rw', '+250788000001', 'RDB_OFFICER');
  v_co   := security_pkg.admin_create_user(v_admin, 'compliance', c_pwd, 'Compliance Officer',
                                           'compliance@sokotrust.rw', '+250788000002', 'COMPLIANCE_OFFICER');
  v_rica := security_pkg.admin_create_user(v_admin, 'rica_inspector', c_pwd, 'RICA Inspector',
                                           'rica@sokotrust.rw', '+250788000003', 'RICA_INSPECTOR');
  v_c1   := security_pkg.register_user('consumer1', c_pwd, 'Aline Uwase', 'aline@example.rw',
                                       '+250788100001', 'CONSUMER', 1);
  v_c2   := security_pkg.register_user('consumer2', c_pwd, 'Eric Mugisha', 'eric@example.rw',
                                       '+250788100002', 'CONSUMER', 7);
  v_s1   := security_pkg.register_user('kigali_crafts', c_pwd, 'Kigali Crafts Ltd', 'crafts@example.rw',
                                       '+250788200001', 'SELLER');
  v_s2   := security_pkg.register_user('nyamirambo_mart', c_pwd, 'Nyamirambo Mart', 'mart@example.rw',
                                       '+250788200002', 'SELLER');

  -- Seller profiles. Demo RDB numbers start with 1 (simulated, not real companies)
  v_seller1 := seller_pkg.register_seller(v_s1, 'Kigali Crafts Ltd (demo)', '100000001', 1);
  v_seller2 := seller_pkg.register_seller(v_s2, 'Nyamirambo Mart (demo)',   '100000002', 3);
  v_lic1 := seller_pkg.submit_licence(v_s1, 'DEMO-LIC-0001', TRUNC(SYSDATE) - 30, ADD_MONTHS(TRUNC(SYSDATE), 24));
  v_lic2 := seller_pkg.submit_licence(v_s2, 'DEMO-LIC-0002', TRUNC(SYSDATE) - 10, ADD_MONTHS(TRUNC(SYSDATE), 12));

  -- RDB officer verifies seller 1 only
  seller_pkg.verify_licence(v_rdb, v_lic1, 'Registration number and expiry checked (demo)');

  -- Seller 1 lists products
  v_p := order_pkg.add_product(v_s1, 'Agaseke basket (large)', 'handicrafts', 25000, 40);
  v_p := order_pkg.add_product(v_s1, 'Imigongo wall art',      'art',         60000, 15);
  v_p := order_pkg.add_product(v_s1, 'Kitenge tote bag',       'fashion',     12000, 60);

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Demo users created. Password for all: ' || c_pwd);
  DBMS_OUTPUT.PUT_LINE('Seller ' || v_seller1 || ' can sell: ' || seller_pkg.can_sell(v_seller1));
  DBMS_OUTPUT.PUT_LINE('Seller ' || v_seller2 || ' can sell: ' || seller_pkg.can_sell(v_seller2));
END;
/

SELECT username, roles, account_status FROM v_user_accounts ORDER BY user_id;
PROMPT 45_seed_demo_users.sql completed
