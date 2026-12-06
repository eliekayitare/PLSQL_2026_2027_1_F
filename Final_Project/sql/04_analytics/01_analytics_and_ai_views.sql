-- 1. Branch & Class Category Performance View (Window Functions + KPIs)
CREATE OR REPLACE VIEW vw_branch_class_performance AS
SELECT
    cb.branch_name,
    ct.category_name,
    COUNT(bkg.booking_id) AS total_bookings,
    SUM(CASE WHEN bkg.attended_flag = 1 THEN 1 ELSE 0 END) AS attended_count,
    SUM(CASE WHEN bkg.booking_status = 'LATE_NO_SHOW' THEN 1 ELSE 0 END) AS no_show_count,
    ROUND(
        100 * SUM(CASE WHEN bkg.attended_flag = 1 THEN 1 ELSE 0 END)
        / NULLIF(COUNT(bkg.booking_id), 0),
        2
    ) AS attendance_rate_pct,
    SUM(ct.credit_cost) AS total_credits_consumed,
    RANK() OVER (
        PARTITION BY cb.branch_name
        ORDER BY COUNT(bkg.booking_id) DESC
    ) AS branch_popularity_rank
FROM class_bookings bkg
JOIN class_schedules cs ON bkg.schedule_id = cs.schedule_id
JOIN club_branches cb   ON cs.branch_id = cb.branch_id
JOIN class_types ct     ON cs.class_type_id = ct.class_type_id
GROUP BY cb.branch_name, ct.category_name;

-- 2. Member Retention & Reliability Segmentation View
CREATE OR REPLACE VIEW vw_member_retention_segments AS
SELECT
    m.member_id,
    su.username,
    mp.plan_name,
    m.months_as_member,
    m.credit_balance,
    m.reliability_score,
    m.attendance_streak,
    COUNT(bkg.booking_id) AS lifetime_bookings,
    CASE
        WHEN m.reliability_score < 50 THEN 'AT_RISK'
        WHEN m.reliability_score >= 85 AND m.attendance_streak >= 3 THEN 'CHAMPION'
        ELSE 'STEADY'
    END AS retention_segment
FROM members m
JOIN system_users su     ON m.user_id = su.user_id
JOIN membership_plans mp ON m.plan_id = mp.plan_id
LEFT JOIN class_bookings bkg ON m.member_id = bkg.member_id
GROUP BY
    m.member_id, su.username, mp.plan_name,
    m.months_as_member, m.credit_balance, m.reliability_score, m.attendance_streak;

-- 3. AI-Ready Feature Engineering View (Non-PII ML Training/Scoring Dataset)
CREATE OR REPLACE VIEW vw_ai_no_show_features AS
SELECT
    bkg.booking_id,
    m.member_id,
    m.months_as_member,
    NVL(m.weight_kg, 75.0) AS weight_kg_imputed,
    m.reliability_score,
    m.attendance_streak,
    mp.plan_name,
    cb.branch_name,
    ct.category_name,
    ct.credit_cost,
    cs.day_of_week,
    cs.time_slot,
    bkg.days_before,
    bkg.attended_flag AS target_attended
FROM class_bookings bkg
JOIN members m           ON bkg.member_id = m.member_id
JOIN membership_plans mp ON m.plan_id = mp.plan_id
JOIN class_schedules cs  ON bkg.schedule_id = cs.schedule_id
JOIN club_branches cb    ON cs.branch_id = cb.branch_id
JOIN class_types ct      ON cs.class_type_id = ct.class_type_id;

-- 4. AI-Ready Executive Summary View (LLM/Copilot Briefing Feed)
CREATE OR REPLACE VIEW vw_ai_daily_executive_brief AS
SELECT
    cb.branch_name,
    COUNT(DISTINCT cs.schedule_id) AS active_schedules,
    SUM(cs.booked_count) AS live_seats_booked,
    SUM(cs.max_capacity) AS total_seat_capacity,
    ROUND(100 * SUM(cs.booked_count) / NULLIF(SUM(cs.max_capacity), 0), 2) AS live_occupancy_pct,
    (SELECT COUNT(*) FROM attendance_alerts) AS open_reliability_alerts,
    (SELECT COUNT(*) FROM load_rejects) AS quarantined_etl_rows
FROM club_branches cb
JOIN class_schedules cs ON cb.branch_id = cs.branch_id
GROUP BY cb.branch_name;

