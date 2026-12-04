SET SERVEROUTPUT ON;
DECLARE
  v_fid        NUMBER;
  v_other_fid  NUMBER;
BEGIN
  -- 1. Valid: officer_kgl (2) schedules a KGL -> NBO flight
  flight_ops_pkg.schedule_flight(
    p_user_id => 2, p_flight_date => DATE '2026-12-10', p_flight_number => 'ZZ991',
    p_aircraft_reg => 'ZZ-KGL03', p_aircraft_type => 'Boeing 737-800',
    p_origin_airport => 'KGL', p_dest_airport => 'NBO',
    p_sched_dep_time => '08:00', p_sched_arr_time => '10:15',
    p_ops_remarks => 'Step 4 verification flight', p_new_flight_id => v_fid
  );

  -- 2. Valid: officer_kgl (2) records a 45-min weather delay -> DELAYED
  flight_ops_pkg.record_flight_delay(
    p_user_id => 2, p_flight_id => v_fid,
    p_actual_dep_time => '08:45', p_dep_delay_min => 45,
    p_actual_arr_time => '11:00', p_arr_delay_min => 45,
    p_cause_code => 'WEATHER'
  );

  -- 3. Blocked (Rule 5): officer_nbo (3) tries to cancel a flight not touching NBO
  SELECT MIN(flight_id) INTO v_other_fid
  FROM FLIGHTS
  WHERE origin_airport <> 'NBO' AND dest_airport <> 'NBO';

  BEGIN
    flight_ops_pkg.cancel_flight(p_user_id => 3, p_flight_id => v_other_fid, p_cancel_reason_code => 'WX');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Expected Block 1 -> ' || SQLERRM);
  END;

  -- 4. Blocked (Role Check): traveler_01 (5) tries to update a flight
  BEGIN
    flight_ops_pkg.record_flight_delay(5, v_fid, '09:00', 60, '11:15', 60);
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Expected Block 2 -> ' || SQLERRM);
  END;
END;
/