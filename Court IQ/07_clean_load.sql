
SET SERVEROUTPUT ON;

CREATE TABLE clean_nba_stats (
    game_id NUMBER NOT NULL,
    game_date_text VARCHAR2(30),
    player_id NUMBER NOT NULL,
    player_name VARCHAR2(150) NOT NULL,
    team_code VARCHAR2(20) NOT NULL,
    minutes_played NUMBER(5,2),
    points NUMBER,
    rebounds NUMBER,
    assists NUMBER,
    turnovers NUMBER,
    fgm NUMBER,
    fga NUMBER,
    fg3m NUMBER,
    fg3a NUMBER,
    CONSTRAINT uq_clean_player_game UNIQUE (game_id, player_id)
);

CREATE OR REPLACE PROCEDURE clean_nba_data AS

    CURSOR c_nba IS
        SELECT *
        FROM stg_nba_box_scores;

    TYPE nba_table IS TABLE OF
        stg_nba_box_scores%ROWTYPE
        INDEX BY PLS_INTEGER;

    TYPE reject_table IS TABLE OF
        rejected_nba_records%ROWTYPE
        INDEX BY PLS_INTEGER;

    v_rows nba_table;
    v_good nba_table;
    v_bad reject_table;

    v_total NUMBER := 0;
    v_accepted NUMBER := 0;
    v_excluded NUMBER := 0;
    v_rejected NUMBER := 0;
    v_existing NUMBER;

    v_reason VARCHAR2(300);
    v_good_count PLS_INTEGER;
    v_bad_count PLS_INTEGER;

    FUNCTION valid_number(p_value VARCHAR2)
        RETURN BOOLEAN
    IS
    BEGIN
        RETURN REGEXP_LIKE(
            TRIM(p_value),
            '^[0-9]+(\.[0-9]+)?$'
        );
    END;

BEGIN

    SELECT COUNT(*)
    INTO v_existing
    FROM clean_nba_stats;

    IF v_existing > 0 THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'NBA data has already been cleaned.'
        );
    END IF;

    OPEN c_nba;

    LOOP

        FETCH c_nba BULK COLLECT INTO v_rows
        LIMIT 500;

        EXIT WHEN v_rows.COUNT = 0;

        v_good.DELETE;
        v_bad.DELETE;

        v_good_count := 0;
        v_bad_count := 0;

        FOR i IN 1 .. v_rows.COUNT LOOP

            v_total := v_total + 1;
            v_reason := NULL;

            IF v_rows(i).player_id IS NULL
               OR v_rows(i).player IS NULL THEN

                v_reason := 'Missing player ID or name';

            ELSIF LOWER(TRIM(v_rows(i).did_not_play))
                = 'true' THEN

                v_excluded := v_excluded + 1;

            ELSIF LOWER(TRIM(v_rows(i).did_not_play))
                <> 'false'
                OR v_rows(i).did_not_play IS NULL THEN

                v_reason := 'Invalid participation status';

            ELSIF NOT valid_number(v_rows(i).game_id)
               OR NOT valid_number(v_rows(i).player_id) THEN

                v_reason := 'Invalid game or player ID';

            ELSIF v_rows(i).team IS NULL
               OR NOT REGEXP_LIKE(
                   v_rows(i).game_date,
                   '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
               ) THEN

                v_reason := 'Missing team or invalid date format';

            ELSIF NOT valid_number(v_rows(i).minutes)
               OR NOT valid_number(v_rows(i).pts)
               OR NOT valid_number(v_rows(i).trb)
               OR NOT valid_number(v_rows(i).ast)
               OR NOT valid_number(v_rows(i).tov)
               OR NOT valid_number(v_rows(i).fgm)
               OR NOT valid_number(v_rows(i).fga)
               OR NOT valid_number(v_rows(i).fg3m)
               OR NOT valid_number(v_rows(i).fg3a) THEN

                v_reason := 'Missing or invalid statistics';

            ELSIF TO_NUMBER(v_rows(i).fgm) >
                  TO_NUMBER(v_rows(i).fga)
               OR TO_NUMBER(v_rows(i).fg3m) >
                  TO_NUMBER(v_rows(i).fg3a)
               OR TO_NUMBER(v_rows(i).fg3m) >
                  TO_NUMBER(v_rows(i).fgm)
               OR TO_NUMBER(v_rows(i).fg3a) >
                  TO_NUMBER(v_rows(i).fga) THEN

                v_reason := 'Invalid shooting statistics';

            ELSE

                v_good_count := v_good_count + 1;
                v_good(v_good_count) := v_rows(i);

            END IF;

            IF v_reason IS NOT NULL THEN

                v_bad_count := v_bad_count + 1;

                v_bad(v_bad_count).game_id :=
                    v_rows(i).game_id;

                v_bad(v_bad_count).player_id :=
                    v_rows(i).player_id;

                v_bad(v_bad_count).player_name :=
                    v_rows(i).player;

                v_bad(v_bad_count).team :=
                    v_rows(i).team;

                v_bad(v_bad_count).reject_reason :=
                    v_reason;

            END IF;

        END LOOP;

        IF v_good_count > 0 THEN

            FORALL j IN 1 .. v_good_count

                INSERT INTO clean_nba_stats (
                    game_id,
                    game_date_text,
                    player_id,
                    player_name,
                    team_code,
                    minutes_played,
                    points,
                    rebounds,
                    assists,
                    turnovers,
                    fgm,
                    fga,
                    fg3m,
                    fg3a
                )
                VALUES (
                    TO_NUMBER(v_good(j).game_id),
                    v_good(j).game_date,
                    TO_NUMBER(v_good(j).player_id),
                    v_good(j).player,
                    v_good(j).team,
                    TO_NUMBER(v_good(j).minutes),
                    TO_NUMBER(v_good(j).pts),
                    TO_NUMBER(v_good(j).trb),
                    TO_NUMBER(v_good(j).ast),
                    TO_NUMBER(v_good(j).tov),
                    TO_NUMBER(v_good(j).fgm),
                    TO_NUMBER(v_good(j).fga),
                    TO_NUMBER(v_good(j).fg3m),
                    TO_NUMBER(v_good(j).fg3a)
                );

            v_accepted := v_accepted + v_good_count;

        END IF;

        IF v_bad_count > 0 THEN

            FORALL j IN 1 .. v_bad_count

                INSERT INTO rejected_nba_records (
                    game_id,
                    player_id,
                    player_name,
                    team,
                    reject_reason
                )
                VALUES (
                    v_bad(j).game_id,
                    v_bad(j).player_id,
                    v_bad(j).player_name,
                    v_bad(j).team,
                    v_bad(j).reject_reason
                );

            v_rejected := v_rejected + v_bad_count;

        END IF;

    END LOOP;

    CLOSE c_nba;

    INSERT INTO data_load_log (
        total_records,
        accepted_records,
        excluded_records,
        rejected_records
    )
    VALUES (
        v_total,
        v_accepted,
        v_excluded,
        v_rejected
    );

    COMMIT;

    DBMS_OUTPUT.PUT_LINE('COURTIQ DATA CLEANING REPORT');
    DBMS_OUTPUT.PUT_LINE('--------------------------');
    DBMS_OUTPUT.PUT_LINE('Total: ' || v_total);
    DBMS_OUTPUT.PUT_LINE('Accepted: ' || v_accepted);
    DBMS_OUTPUT.PUT_LINE('Excluded: ' || v_excluded);
    DBMS_OUTPUT.PUT_LINE('Rejected: ' || v_rejected);

EXCEPTION
    WHEN OTHERS THEN

        IF c_nba%ISOPEN THEN
            CLOSE c_nba;
        END IF;

        ROLLBACK;
        RAISE;

END;
/

BEGIN
    clean_nba_data;
END;
/

SELECT *
FROM data_load_log
ORDER BY load_id DESC;

SELECT reject_reason, COUNT(*) AS total
FROM rejected_nba_records
GROUP BY reject_reason
ORDER BY total DESC;
