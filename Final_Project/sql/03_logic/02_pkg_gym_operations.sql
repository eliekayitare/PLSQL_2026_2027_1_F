CREATE OR REPLACE PACKAGE pkg_gym_security AS
    e_inactive_user  EXCEPTION;
    e_unauthorized   EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_inactive_user, -20001);
    PRAGMA EXCEPTION_INIT(e_unauthorized,  -20002);

    PROCEDURE verify_access(
        p_user_id       IN NUMBER,
        p_required_role IN VARCHAR2
    );
END pkg_gym_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_gym_security AS
    PROCEDURE verify_access(
        p_user_id       IN NUMBER,
        p_required_role IN VARCHAR2
    ) IS
        v_role      system_users.role_name%TYPE;
        v_is_active system_users.is_active%TYPE;
        v_username  system_users.username%TYPE;
    BEGIN
        SELECT role_name, is_active, username
        INTO v_role, v_is_active, v_username
        FROM system_users
        WHERE user_id = p_user_id;

        IF v_is_active <> 'Y' THEN
            RAISE_APPLICATION_ERROR(-20001, 'Access Denied: User account (' || v_username || ') is INACTIVE.');
        END IF;

        IF v_role <> p_required_role AND v_role <> 'MANAGER' THEN
            RAISE_APPLICATION_ERROR(-20002, 'Access Denied: Role ' || v_role || ' is not permitted to perform ' || p_required_role || ' actions.');
        END IF;

        DBMS_SESSION.SET_IDENTIFIER(v_username);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Access Denied: User ID ' || p_user_id || ' does not exist.');
    END verify_access;
END pkg_gym_security;
/

CREATE OR REPLACE PACKAGE pkg_gym_operations AS
    -- =====================================================================
    -- CONFIGURABLE BUSINESS RULE CONSTANTS (For Live Rule Adjustments)
    -- =====================================================================
    c_min_reliability_score  CONSTANT NUMBER := 40;  -- Rule R6: Minimum reliability % required to book
    c_max_advance_days_cap   CONSTANT NUMBER := 14;  -- Rule R3: System-wide ceiling on advance booking days
    c_min_credit_reserve     CONSTANT NUMBER := 0;   -- Rule R5: Minimum credits remaining after booking

    PROCEDURE book_class(
        p_user_id     IN NUMBER,
        p_member_id   IN NUMBER,
        p_schedule_id IN NUMBER,
        p_days_before IN NUMBER
    );

    PROCEDURE cancel_booking(
        p_user_id    IN NUMBER,
        p_booking_id IN NUMBER
    );

    PROCEDURE mark_attendance(
        p_user_id    IN NUMBER,
        p_booking_id IN NUMBER,
        p_attended   IN NUMBER
    );

    PROCEDURE topup_member_credits(
        p_user_id     IN NUMBER,
        p_member_id   IN NUMBER,
        p_add_credits IN NUMBER
    );
END pkg_gym_operations;
/

CREATE OR REPLACE PACKAGE BODY pkg_gym_operations AS

    PROCEDURE book_class(
        p_user_id     IN NUMBER,
        p_member_id   IN NUMBER,
        p_schedule_id IN NUMBER,
        p_days_before IN NUMBER
    ) IS
        v_credits       members.credit_balance%TYPE;
        v_reliability   members.reliability_score%TYPE;
        v_adv_days      membership_plans.advance_booking_days%TYPE;
        v_effective_adv NUMBER;
        v_cost          class_types.credit_cost%TYPE;
        v_max_cap       class_schedules.max_capacity%TYPE;
        v_booked        class_schedules.booked_count%TYPE;
        v_dup_count     NUMBER;
        v_new_bkg_id    NUMBER;
    BEGIN
        -- Rule R1: Role & Active User Security Gatekeeper
        pkg_gym_security.verify_access(p_user_id, 'MEMBER');

        SELECT m.credit_balance, m.reliability_score, p.advance_booking_days
        INTO v_credits, v_reliability, v_adv_days
        FROM members m
        JOIN membership_plans p ON m.plan_id = p.plan_id
        WHERE m.member_id = p_member_id;

        SELECT cs.max_capacity, cs.booked_count, ct.credit_cost
        INTO v_max_cap, v_booked, v_cost
        FROM class_schedules cs
        JOIN class_types ct ON cs.class_type_id = ct.class_type_id
        WHERE cs.schedule_id = p_schedule_id;

        -- Rule R6: Minimum Reliability Score Check (Uses c_min_reliability_score constant)
        IF v_reliability < c_min_reliability_score THEN
            RAISE_APPLICATION_ERROR(-20007, 'Booking Blocked: Member reliability score (' || v_reliability || '%) is below the ' || c_min_reliability_score || '% minimum threshold.');
        END IF;

        -- Rule R3: Plan & System Advance Booking Window Check (Uses c_max_advance_days_cap constant)
        v_effective_adv := LEAST(v_adv_days, c_max_advance_days_cap);
        IF p_days_before > v_effective_adv THEN
            RAISE_APPLICATION_ERROR(-20003, 'Booking Blocked: Advance booking limit is ' || v_effective_adv || ' days (requested ' || p_days_before || ' days).');
        END IF;

        -- Rule R4: Class Capacity Check
        IF v_booked >= v_max_cap THEN
            RAISE_APPLICATION_ERROR(-20004, 'Booking Blocked: Class schedule #' || p_schedule_id || ' has reached full capacity (' || v_max_cap || '/' || v_max_cap || ').');
        END IF;

        -- Rule R5: Credit Balance & Reserve Check (Uses c_min_credit_reserve constant)
        IF (v_credits - v_cost) < c_min_credit_reserve THEN
            RAISE_APPLICATION_ERROR(-20005, 'Booking Blocked: Insufficient credits (' || v_credits || ' available, ' || v_cost || ' required, min reserve ' || c_min_credit_reserve || ').');
        END IF;

        -- Rule R2: Duplicate Active Booking Check
        SELECT COUNT(*) INTO v_dup_count
        FROM class_bookings
        WHERE member_id = p_member_id
          AND schedule_id = p_schedule_id
          AND booking_status = 'CONFIRMED';

        IF v_dup_count > 0 THEN
            RAISE_APPLICATION_ERROR(-20006, 'Booking Blocked: Member already has an active CONFIRMED booking for schedule #' || p_schedule_id || '.');
        END IF;

        -- Deduct credits and create confirmed booking (triggers update capacity & audit log)
        UPDATE members
        SET credit_balance = credit_balance - v_cost
        WHERE member_id = p_member_id;

        INSERT INTO class_bookings (member_id, schedule_id, days_before, booking_status, attended_flag)
        VALUES (p_member_id, p_schedule_id, p_days_before, 'CONFIRMED', 0)
        RETURNING booking_id INTO v_new_bkg_id;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Booking #' || v_new_bkg_id || ' confirmed for Member #' || p_member_id || ' (Deducted ' || v_cost || ' credits).');
    END book_class;

    PROCEDURE cancel_booking(
        p_user_id    IN NUMBER,
        p_booking_id IN NUMBER
    ) IS
        v_member_id   class_bookings.member_id%TYPE;
        v_schedule_id class_bookings.schedule_id%TYPE;
        v_status      class_bookings.booking_status%TYPE;
        v_cost        class_types.credit_cost%TYPE;
    BEGIN
        pkg_gym_security.verify_access(p_user_id, 'MEMBER');

        SELECT cb.member_id, cb.schedule_id, cb.booking_status, ct.credit_cost
        INTO v_member_id, v_schedule_id, v_status, v_cost
        FROM class_bookings cb
        JOIN class_schedules cs ON cb.schedule_id = cs.schedule_id
        JOIN class_types ct ON cs.class_type_id = ct.class_type_id
        WHERE cb.booking_id = p_booking_id;

        IF v_status <> 'CONFIRMED' THEN
            RAISE_APPLICATION_ERROR(-20010, 'Cancel Blocked: Only CONFIRMED bookings can be cancelled (current status: ' || v_status || ').');
        END IF;

        UPDATE class_bookings
        SET booking_status = 'CANCELLED'
        WHERE booking_id = p_booking_id;

        UPDATE members
        SET credit_balance = credit_balance + v_cost
        WHERE member_id = v_member_id;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Booking #' || p_booking_id || ' cancelled and ' || v_cost || ' credits refunded.');
    END cancel_booking;

    PROCEDURE mark_attendance(
        p_user_id    IN NUMBER,
        p_booking_id IN NUMBER,
        p_attended   IN NUMBER
    ) IS
        v_new_status VARCHAR2(20);
    BEGIN
        pkg_gym_security.verify_access(p_user_id, 'TRAINER');

        IF p_attended NOT IN (0, 1) THEN
            RAISE_APPLICATION_ERROR(-20011, 'Invalid Flag: p_attended must be 1 (Attended) or 0 (Late No-Show).');
        END IF;

        v_new_status := CASE WHEN p_attended = 1 THEN 'ATTENDED' ELSE 'LATE_NO_SHOW' END;

        UPDATE class_bookings
        SET booking_status = v_new_status,
            attended_flag  = p_attended
        WHERE booking_id = p_booking_id;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20012, 'Not Found: Booking #' || p_booking_id || ' does not exist.');
        END IF;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Booking #' || p_booking_id || ' marked as ' || v_new_status || '.');
    END mark_attendance;

    PROCEDURE topup_member_credits(
        p_user_id     IN NUMBER,
        p_member_id   IN NUMBER,
        p_add_credits IN NUMBER
    ) IS
    BEGIN
        pkg_gym_security.verify_access(p_user_id, 'MANAGER');

        IF p_add_credits <= 0 THEN
            RAISE_APPLICATION_ERROR(-20013, 'Invalid Top-up: Credits to add must be greater than zero.');
        END IF;

        UPDATE members
        SET credit_balance = credit_balance + p_add_credits
        WHERE member_id = p_member_id;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Added ' || p_add_credits || ' credits to Member #' || p_member_id || '.');
    END topup_member_credits;

END pkg_gym_operations;
/
