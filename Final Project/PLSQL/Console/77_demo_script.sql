SET SERVEROUTPUT ON
SET DEFINE OFF
-- 77_demo_script.sql
-- Guest story
BEGIN pkg_session.end_session; pkg_console.start_guest('demo-session'); END;
/

-- Ask three questions
EXEC pkg_console.check_activity('Gisenyi','Average urban home','Rubavu');
EXEC pkg_console.check_power('Gikondo',1500,'Kicukiro');
EXEC pkg_console.check_activity('Atlantis','bakery',NULL);

-- Ask for suggestions and explain a result
EXEC pkg_console.suggest_places('Urban Bakery','Gasabo',5);
EXEC pkg_console.explain(99999999);

-- Guest contributions
EXEC pkg_console.contribute_alias('Remera','Gasabo','Test Nickname','NICKNAME','Demo nickname');
EXEC pkg_console.contribute_correction('activity','activity_id=A002','typical_kw','2','Demo correction');
EXEC pkg_console.my_contributions;

-- Admin story
EXEC pkg_console.admin_login('admin');
EXEC pkg_console.pending;
EXEC pkg_console.overview;
EXEC pkg_console.history('activity','activity_id=A002',20);
EXEC pkg_console.admin_edit('sector_zoning','sector_id=344','confidence','HIGH','Demo scoped edit');
EXEC pkg_console.admin_logout;
