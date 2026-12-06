SET DEFINE OFF;

CREATE OR REPLACE PACKAGE pkg_gym_analytics AS
    FUNCTION predict_no_show_risk(
        p_member_id   IN NUMBER,
        p_schedule_id IN NUMBER,
        p_days_before IN NUMBER
    ) RETURN VARCHAR2;

    PROCEDURE ask_system_question(
        p_question IN VARCHAR2
    );

    PROCEDURE run_option_c_demo;
END pkg_gym_analytics;
/

CREATE OR REPLACE PACKAGE BODY pkg_gym_analytics AS

    FUNCTION predict_no_show_risk(
        p_member_id   IN NUMBER,
        p_schedule_id IN NUMBER,
        p_days_before IN NUMBER
    ) RETURN VARCHAR2 IS
        v_reliability   NUMBER;
        v_slot_noshow   NUMBER;
        v_risk_score    NUMBER;
        v_tier          VARCHAR2(15);
    BEGIN
        SELECT reliability_score INTO v_reliability
        FROM members
        WHERE member_id = p_member_id;

        SELECT NVL(
            ROUND(100 * SUM(CASE WHEN attended_flag = 0 THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0), 1),
            25.0
        )
        INTO v_slot_noshow
        FROM class_bookings
        WHERE schedule_id = p_schedule_id;

        -- Weighted heuristic: 50% inverse reliability + 30% slot historical no-show + 20% lead time
        v_risk_score := ROUND(
            (0.50 * (100 - v_reliability)) +
            (0.30 * v_slot_noshow) +
            (0.20 * LEAST(100, p_days_before * 7)),
            1
        );

        IF v_risk_score >= 60 THEN
            v_tier := 'HIGH';
        ELSIF v_risk_score >= 35 THEN
            v_tier := 'MEDIUM';
        ELSE
            v_tier := 'LOW';
        END IF;

        RETURN v_tier || ' (' || v_risk_score || '% no-show probability)';
    END predict_no_show_risk;

    -- Read-Only Grounded AI Question-Answering Helper (Step 12)
    PROCEDURE ask_system_question(
        p_question IN VARCHAR2
    ) IS
        v_q_upper      VARCHAR2(500) := UPPER(TRIM(p_question));
        v_top_branch   VARCHAR2(100);
        v_top_cat      VARCHAR2(100);
        v_top_bookings NUMBER;
        v_att_rate     NUMBER;
        v_at_risk_cnt  NUMBER;
        v_champ_cnt    NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('QUESTION : ' || p_question);

        IF v_q_upper LIKE '%POPULAR%' OR v_q_upper LIKE '%TOP%' OR v_q_upper LIKE '%ATTENDANCE%' OR v_q_upper LIKE '%BRANCH%' THEN
            SELECT branch_name, category_name, total_bookings, attendance_rate_pct
            INTO v_top_branch, v_top_cat, v_top_bookings, v_att_rate
            FROM vw_branch_class_performance
            ORDER BY total_bookings DESC
            FETCH FIRST 1 ROW ONLY;

            DBMS_OUTPUT.PUT_LINE('ANSWER   : Highest-demand class is ' || v_top_cat || ' at ' || v_top_branch ||
                                 ' with ' || v_top_bookings || ' bookings and ' || v_att_rate || '% attendance rate.');
            DBMS_OUTPUT.PUT_LINE('SOURCE   : View VW_BRANCH_CLASS_PERFORMANCE (Read-Only View)');

        ELSIF v_q_upper LIKE '%AT RISK%' OR v_q_upper LIKE '%RETENTION%' OR v_q_upper LIKE '%SEGMENT%' OR v_q_upper LIKE '%RELIABILITY%' THEN
            SELECT
                SUM(CASE WHEN retention_segment = 'AT_RISK' THEN 1 ELSE 0 END),
                SUM(CASE WHEN retention_segment = 'CHAMPION' THEN 1 ELSE 0 END)
            INTO v_at_risk_cnt, v_champ_cnt
            FROM vw_member_retention_segments;

            DBMS_OUTPUT.PUT_LINE('ANSWER   : Current member cohort breakdown shows ' || v_champ_cnt ||
                                 ' CHAMPION members and ' || v_at_risk_cnt || ' AT_RISK members (<50% reliability).');
            DBMS_OUTPUT.PUT_LINE('SOURCE   : View VW_MEMBER_RETENTION_SEGMENTS (Read-Only View)');

        ELSE
            -- Strictly refuse to hallucinate when requested attributes are not in the schema/views
            DBMS_OUTPUT.PUT_LINE('ANSWER   : The system does not have that data. Available read-only views only cover branch class performance, member retention segments, no-show features, and daily occupancy.');
            DBMS_OUTPUT.PUT_LINE('SOURCE   : None (Out-of-scope query safely rejected without fabrication)');
        END IF;
    END ask_system_question;

    PROCEDURE run_option_c_demo IS
        v_total_bookings NUMBER;
        v_reject_count   NUMBER;
        v_before_cap     NUMBER;
        v_after_cap      NUMBER;
        v_demo_bkg_id    NUMBER;
        v_risk_label     VARCHAR2(100);
    BEGIN
        -- Reset any leftover CONFIRMED demo booking for Member #2 on Schedule #3 so demo is 100% repeatable
        DELETE FROM class_bookings
        WHERE member_id = 2 AND schedule_id = 3 AND booking_status = 'CONFIRMED';
        UPDATE members SET credit_balance = GREATEST(credit_balance, 20), reliability_score = GREATEST(reliability_score, 85)
        WHERE member_id = 2;
        COMMIT;

        DBMS_OUTPUT.PUT_LINE('=================================================================');
        DBMS_OUTPUT.PUT_LINE('FITCLUB KIGALI - OPTION C FULL SYSTEM SIMULATION DEMO');
        DBMS_OUTPUT.PUT_LINE('=================================================================');

        -- 1. Verify Data Volume & Quarantine Audit
        SELECT COUNT(*) INTO v_total_bookings FROM class_bookings;
        SELECT COUNT(*) INTO v_reject_count FROM load_rejects;
        DBMS_OUTPUT.PUT_LINE('[1] DATA AND ETL AUDIT : ' || v_total_bookings || ' production rows | ' || v_reject_count || ' dirty rows in LOAD_REJECTS');

        -- 2. Demonstrate Role Security Gatekeeper (Inactive User -> ORA-20001 & Wrong Role -> ORA-20002)
        BEGIN
            pkg_gym_operations.book_class(p_user_id => 7, p_member_id => 2, p_schedule_id => 3, p_days_before => 2);
        EXCEPTION WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[2A] INACTIVE USER     : ' || SQLERRM);
        END;

        BEGIN
            pkg_gym_operations.mark_attendance(p_user_id => 8, p_booking_id => 1, p_attended => 1);
        EXCEPTION WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[2B] WRONG ROLE        : ' || SQLERRM);
        END;

        -- 3. Demonstrate Business Rule Enforcement (Advance Window Exceeded -> ORA-20003)
        BEGIN
            pkg_gym_operations.book_class(p_user_id => 9, p_member_id => 2, p_schedule_id => 3, p_days_before => 20);
        EXCEPTION WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('[3] BUSINESS RULE      : ' || SQLERRM);
        END;

        -- 4. Execute Valid Booking & Verify Trigger Sync + Audit Trail
        SELECT booked_count INTO v_before_cap FROM class_schedules WHERE schedule_id = 3;
        pkg_gym_operations.book_class(p_user_id => 9, p_member_id => 2, p_schedule_id => 3, p_days_before => 2);
        SELECT booked_count INTO v_after_cap FROM class_schedules WHERE schedule_id = 3;

        SELECT MAX(booking_id) INTO v_demo_bkg_id
        FROM class_bookings
        WHERE member_id = 2 AND schedule_id = 3;

        DBMS_OUTPUT.PUT_LINE('[4] TRIGGER CAPACITY   : Schedule #3 booked_count moved ' || v_before_cap || ' -> ' || v_after_cap || ' (Booking #' || v_demo_bkg_id || ')');

        -- 5. Trainer Marks Late No-Show -> Reputation Trigger & Alert Check
        pkg_gym_operations.mark_attendance(p_user_id => 2, p_booking_id => v_demo_bkg_id, p_attended => 0);

        -- 6. AI / Predictive No-Show Scoring
        v_risk_label := predict_no_show_risk(p_member_id => 2, p_schedule_id => 3, p_days_before => 10);
        DBMS_OUTPUT.PUT_LINE('[5] AI RISK FORECAST   : Member #2 next 10-day advance booking -> ' || v_risk_label);

        -- 7. Step 12 Grounded Read-Only AI Q&A (1 Answerable + 1 Missing Data)
        DBMS_OUTPUT.PUT_LINE('-----------------------------------------------------------------');
        ask_system_question('Which branch and class category has the highest attendance and bookings?');
        DBMS_OUTPUT.PUT_LINE('-----------------------------------------------------------------');
        ask_system_question('What are the home addresses and medical blood types of our members?');
        DBMS_OUTPUT.PUT_LINE('=================================================================');
    END run_option_c_demo;

END pkg_gym_analytics;
/
