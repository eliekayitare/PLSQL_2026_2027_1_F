ROLLBACK;

SELECT user_id, username, account_status
FROM app_users
ORDER BY user_id;

SELECT plan_id, plan_title, plan_status
FROM tactical_plans
WHERE plan_id = 3;