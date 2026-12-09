-- 13_run_forecast_and_ask.sql   RUN AS: lf_app
SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC pkg_security.login('admin');
EXEC pkg_admin.run_forecast;
EXEC pkg_notify.show_my_notifications;
EXEC pkg_admin.answer_question(1);
EXEC pkg_admin.answer_question(2);
EXEC pkg_admin.answer_question(3);
EXEC pkg_admin.answer_question(4);
EXEC pkg_admin.answer_question(5);
