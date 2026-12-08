-- =====================================================================
-- TechWorth | Step 2C-2: the data load (staging -> clean tables)
-- =====================================================================

-- A VIEW over the staging table: it only converts text to numbers and trims.
-- A bad number becomes NULL instead of crashing the load (the raw text stays
-- in pay_usd so we can still store it in the rejected rows).
CREATE OR REPLACE VIEW v_stg_survey_2025 AS
SELECT TO_NUMBER(response_id DEFAULT NULL ON CONVERSION ERROR)  AS id_n,
       response_id,
       country                                                  AS country_raw,
       RTRIM(TRIM(country), '.')                                AS country_clean,  -- 'Iran, ...of...' -> '...of'
       dev_type                                                 AS role_raw,
       TRIM(dev_type)                                           AS role_clean,
       TRIM(ed_level)                                           AS edu_clean,
       work_exp,
       years_code,
       SUBSTR(employment, 1, 200)                               AS employment,
       pay_usd,
       TO_NUMBER(pay_usd    DEFAULT NULL ON CONVERSION ERROR)  AS pay_n,
       TO_NUMBER(work_exp   DEFAULT NULL ON CONVERSION ERROR)  AS exp_n,
       TO_NUMBER(years_code DEFAULT NULL ON CONVERSION ERROR)  AS code_n,
       languages, dbs, platforms, webframes, ai_models
  FROM stg_survey_2025;

CREATE OR REPLACE PACKAGE pkg_load AS
    PROCEDURE run_load (p_user_id IN NUMBER, p_survey_year IN NUMBER DEFAULT 2025);
END pkg_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS

    -- Lookup lists kept in memory: name -> id (fast, no query per row)
    TYPE t_id_map IS TABLE OF NUMBER INDEX BY VARCHAR2(300);
    g_country t_id_map;
    g_role    t_id_map;
    g_edu     t_id_map;
    g_skill   t_id_map;      -- key = category || '|' || skill name
    g_seen    t_id_map;      -- skills already linked to the current respondent

    TYPE t_num IS TABLE OF NUMBER;
    TYPE t_str IS TABLE OF VARCHAR2(500);

    -- The cursor reads the staging view
    CURSOR c_stg IS SELECT * FROM v_stg_survey_2025;
    TYPE t_stg IS TABLE OF c_stg%ROWTYPE;

    -- Skill links collected for one batch
    g_link_resp  t_num := t_num();
    g_link_skill t_num := t_num();

    ------------------------------------------------------------------
    -- Write an error to ERROR_LOG. AUTONOMOUS_TRANSACTION means it is
    -- saved even though the main load is rolled back.
    ------------------------------------------------------------------
    PROCEDURE log_error (p_user_id IN NUMBER, p_proc IN VARCHAR2,
                         p_code IN NUMBER,    p_msg  IN VARCHAR2) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
    BEGIN
        INSERT INTO error_log (user_id, procedure_name, error_code, error_message)
        VALUES (p_user_id, p_proc, p_code, SUBSTR(p_msg, 1, 4000));
        COMMIT;
    END log_error;

    ------------------------------------------------------------------
    -- THE CLEANING RULES.
    ------------------------------------------------------------------
    FUNCTION get_reason (r IN c_stg%ROWTYPE) RETURN VARCHAR2 IS
    BEGIN
        IF    r.id_n IS NULL                              THEN RETURN 'BAD_RESPONSE_ID';
        ELSIF r.pay_usd IS NULL                           THEN RETURN 'NO_PAY';
        ELSIF r.pay_n IS NULL                             THEN RETURN 'PAY_NOT_A_NUMBER';
        ELSIF r.country_clean IS NULL                     THEN RETURN 'NO_COUNTRY';
        ELSIF r.role_clean IS NULL                        THEN RETURN 'NO_ROLE';
        ELSIF r.pay_n < pkg_rules.c_min_pay_usd           THEN RETURN 'PAY_TOO_LOW';
        ELSIF r.pay_n > pkg_rules.c_max_pay_usd           THEN RETURN 'PAY_TOO_HIGH';
        ELSIF r.exp_n > pkg_rules.c_max_experience        THEN RETURN 'EXPERIENCE_TOO_HIGH';
        END IF;
        RETURN NULL;
    END get_reason;

    ------------------------------------------------------------------
    -- Find the id of a skill; create the skill if it is new.
    ------------------------------------------------------------------
    FUNCTION get_skill_id (p_name IN VARCHAR2, p_category IN VARCHAR2) RETURN NUMBER IS
        v_key VARCHAR2(300) := p_category || '|' || p_name;
        v_id  NUMBER;
    BEGIN
        IF g_skill.EXISTS(v_key) THEN
            RETURN g_skill(v_key);
        END IF;
        INSERT INTO skill (skill_name, category)
        VALUES (p_name, p_category)
        RETURNING skill_id INTO v_id;
        g_skill(v_key) := v_id;
        RETURN v_id;
    END get_skill_id;

    ------------------------------------------------------------------
    -- Split 'Python;SQL;Java' and add one link per skill to the batch lists.
    ------------------------------------------------------------------
    PROCEDURE collect_skills (p_text IN VARCHAR2, p_category IN VARCHAR2, p_resp_id IN NUMBER) IS
        v_start PLS_INTEGER := 1;
        v_pos   PLS_INTEGER;
        v_item  VARCHAR2(300);
        v_id    NUMBER;
    BEGIN
        IF p_text IS NULL THEN
            RETURN;
        END IF;
        LOOP
            v_pos := INSTR(p_text, ';', v_start);
            IF v_pos = 0 THEN
                v_item := TRIM(SUBSTR(p_text, v_start));
            ELSE
                v_item := TRIM(SUBSTR(p_text, v_start, v_pos - v_start));
            END IF;

            IF v_item IS NOT NULL THEN
                v_id := get_skill_id(SUBSTR(v_item, 1, 150), p_category);
                IF NOT g_seen.EXISTS(TO_CHAR(v_id)) THEN        -- never link the same skill twice
                    g_seen(TO_CHAR(v_id)) := 1;
                    g_link_resp.EXTEND;   g_link_resp(g_link_resp.COUNT)   := p_resp_id;
                    g_link_skill.EXTEND;  g_link_skill(g_link_skill.COUNT) := v_id;
                END IF;
            END IF;

            EXIT WHEN v_pos = 0;
            v_start := v_pos + 1;
        END LOOP;
    END collect_skills;

    ------------------------------------------------------------------
    -- MAIN PROCEDURE
    ------------------------------------------------------------------
    PROCEDURE run_load (p_user_id IN NUMBER, p_survey_year IN NUMBER DEFAULT 2025) IS
        v_run      NUMBER;
        v_t0       NUMBER := DBMS_UTILITY.GET_TIME;
        v_already  NUMBER;
        v_read     NUMBER := 0;
        v_loaded   NUMBER := 0;
        v_rejected NUMBER := 0;
        v_reason   VARCHAR2(40);
        v_links    NUMBER := 0;
        l_rows     t_stg;

        -- good rows of one batch (parallel lists)
        l_g_idx     t_num; l_g_src  t_num; l_g_country t_num; l_g_role t_num;
        l_g_edu     t_num; l_g_exp  t_num; l_g_code    t_num; l_g_pay  t_num;
        l_g_emp     t_str; l_g_resp t_num;
        -- rejected rows of one batch (parallel lists)
        l_r_id      t_str; l_r_reason t_str; l_r_country t_str;
        l_r_role    t_str; l_r_exp    t_str; l_r_pay     t_str;
    BEGIN
        -- 1) Who is asking? Stop here if not allowed.
        pkg_access.check_access(p_user_id, 'RUN_LOAD');

        -- 2) Do not load the same survey year twice.
        SELECT COUNT(*) INTO v_already FROM respondent WHERE survey_year = p_survey_year;
        IF v_already > 0 THEN
            RAISE_APPLICATION_ERROR(-20020,
                'Survey year ' || p_survey_year || ' is already loaded (' || v_already ||
                ' rows). Run 08_reset_load.sql first.');
        END IF;

        -- 3) Open a load run (gets a number for the report)
        INSERT INTO load_runs (survey_year, started_by)
        VALUES (p_survey_year, p_user_id)
        RETURNING load_run_id INTO v_run;

        -- 4) Add new countries, roles and education levels (only values we do not have yet)
        INSERT INTO country (country_name)
            SELECT country_clean FROM v_stg_survey_2025
             WHERE pay_n IS NOT NULL AND country_clean IS NOT NULL
            MINUS SELECT country_name FROM country;
        INSERT INTO job_role (role_name)
            SELECT role_clean FROM v_stg_survey_2025
             WHERE pay_n IS NOT NULL AND role_clean IS NOT NULL
            MINUS SELECT role_name FROM job_role;
        INSERT INTO education_level (education_name)
            SELECT edu_clean FROM v_stg_survey_2025
             WHERE pay_n IS NOT NULL AND edu_clean IS NOT NULL
            MINUS SELECT education_name FROM education_level;

        UPDATE country SET region = 'East Africa'
         WHERE country_name IN ('Rwanda','Kenya','Uganda','United Republic of Tanzania',
                                'Ethiopia','Burundi');

        -- 5) Copy the lookup lists into memory
        g_country.DELETE; g_role.DELETE; g_edu.DELETE; g_skill.DELETE;
        FOR c IN (SELECT country_id, country_name FROM country) LOOP
            g_country(c.country_name) := c.country_id;
        END LOOP;
        FOR c IN (SELECT role_id, role_name FROM job_role) LOOP
            g_role(c.role_name) := c.role_id;
        END LOOP;
        FOR c IN (SELECT education_id, education_name FROM education_level) LOOP
            g_edu(c.education_name) := c.education_id;
        END LOOP;
        FOR c IN (SELECT skill_id, category, skill_name FROM skill) LOOP
            g_skill(c.category || '|' || c.skill_name) := c.skill_id;
        END LOOP;

        -- 6) Read the staging data in batches (BULK COLLECT ... LIMIT)
        OPEN c_stg;
        LOOP
            FETCH c_stg BULK COLLECT INTO l_rows LIMIT pkg_rules.c_batch_size;
            EXIT WHEN l_rows.COUNT = 0;
            v_read := v_read + l_rows.COUNT;

            l_g_idx := t_num(); l_g_src := t_num(); l_g_country := t_num(); l_g_role := t_num();
            l_g_edu := t_num(); l_g_exp := t_num(); l_g_code := t_num(); l_g_pay := t_num();
            l_g_emp := t_str(); l_g_resp := t_num();
            l_r_id := t_str(); l_r_reason := t_str(); l_r_country := t_str();
            l_r_role := t_str(); l_r_exp := t_str(); l_r_pay := t_str();

            -- 6a) Sort every row of the batch: good or rejected
            FOR i IN 1 .. l_rows.COUNT LOOP
                v_reason := get_reason(l_rows(i));
                IF v_reason IS NULL THEN
                    l_g_idx.EXTEND;     l_g_idx(l_g_idx.COUNT)         := i;
                    l_g_src.EXTEND;     l_g_src(l_g_src.COUNT)         := l_rows(i).id_n;
                    l_g_country.EXTEND; l_g_country(l_g_country.COUNT) := g_country(l_rows(i).country_clean);
                    l_g_role.EXTEND;    l_g_role(l_g_role.COUNT)       := g_role(l_rows(i).role_clean);
                    l_g_edu.EXTEND;
                    IF l_rows(i).edu_clean IS NOT NULL THEN
                        l_g_edu(l_g_edu.COUNT) := g_edu(l_rows(i).edu_clean);
                    END IF;
                    l_g_exp.EXTEND;     l_g_exp(l_g_exp.COUNT)         := l_rows(i).exp_n;
                    l_g_code.EXTEND;    l_g_code(l_g_code.COUNT)       := l_rows(i).code_n;
                    l_g_emp.EXTEND;     l_g_emp(l_g_emp.COUNT)         := l_rows(i).employment;
                    l_g_pay.EXTEND;     l_g_pay(l_g_pay.COUNT)         := l_rows(i).pay_n;
                ELSE
                    l_r_id.EXTEND;      l_r_id(l_r_id.COUNT)           := l_rows(i).response_id;
                    l_r_reason.EXTEND;  l_r_reason(l_r_reason.COUNT)   := v_reason;
                    l_r_country.EXTEND; l_r_country(l_r_country.COUNT) := l_rows(i).country_raw;
                    l_r_role.EXTEND;    l_r_role(l_r_role.COUNT)       := l_rows(i).role_raw;
                    l_r_exp.EXTEND;     l_r_exp(l_r_exp.COUNT)         := l_rows(i).work_exp;
                    l_r_pay.EXTEND;     l_r_pay(l_r_pay.COUNT)         := l_rows(i).pay_usd;
                END IF;
            END LOOP;

            -- 6b) Save the rejected rows (FORALL = one trip to the database for the whole list)
            IF l_r_id.COUNT > 0 THEN
                FORALL i IN 1 .. l_r_id.COUNT
                    INSERT INTO rejected_records
                        (load_run_id, source_response_id, reason_code,
                         raw_country, raw_role, raw_experience, raw_pay)
                    VALUES
                        (v_run, l_r_id(i), l_r_reason(i),
                         l_r_country(i), l_r_role(i), l_r_exp(i), l_r_pay(i));
                v_rejected := v_rejected + l_r_id.COUNT;
            END IF;

            -- 6c) Save the good rows and get their new ids back
            IF l_g_src.COUNT > 0 THEN
                FORALL i IN 1 .. l_g_src.COUNT
                    INSERT INTO respondent
                        (source_response_id, survey_year, country_id, role_id, education_id,
                         years_experience, years_coding, employment_status, yearly_pay_usd)
                    VALUES
                        (l_g_src(i), p_survey_year, l_g_country(i), l_g_role(i), l_g_edu(i),
                         l_g_exp(i), l_g_code(i), l_g_emp(i), l_g_pay(i))
                    RETURNING respondent_id BULK COLLECT INTO l_g_resp;
                v_loaded := v_loaded + l_g_src.COUNT;

                -- 6d) Split the skill lists of the good rows
                g_link_resp := t_num();  g_link_skill := t_num();
                FOR i IN 1 .. l_g_resp.COUNT LOOP
                    g_seen.DELETE;
                    collect_skills(l_rows(l_g_idx(i)).languages, 'LANGUAGE',     l_g_resp(i));
                    collect_skills(l_rows(l_g_idx(i)).dbs,       'DATABASE',     l_g_resp(i));
                    collect_skills(l_rows(l_g_idx(i)).platforms, 'PLATFORM',     l_g_resp(i));
                    collect_skills(l_rows(l_g_idx(i)).webframes, 'WEBFRAMEWORK', l_g_resp(i));
                    collect_skills(l_rows(l_g_idx(i)).ai_models, 'AI_MODEL',     l_g_resp(i));
                END LOOP;

                IF g_link_resp.COUNT > 0 THEN
                    FORALL i IN 1 .. g_link_resp.COUNT
                        INSERT INTO respondent_skill (respondent_id, skill_id)
                        VALUES (g_link_resp(i), g_link_skill(i));
                    v_links := v_links + g_link_resp.COUNT;
                END IF;
            END IF;
        END LOOP;
        CLOSE c_stg;

        -- 7) Close the run, write history, save
        UPDATE load_runs
           SET finished_at = SYSTIMESTAMP, rows_read = v_read,
               rows_loaded = v_loaded, rows_rejected = v_rejected
         WHERE load_run_id = v_run;

        INSERT INTO audit_log (changed_by, action, table_name, record_id, new_value)
        VALUES (pkg_access.current_username, 'RUN_LOAD', 'RESPONDENT', TO_CHAR(v_run),
                'year=' || p_survey_year || ' read=' || v_read ||
                ' loaded=' || v_loaded || ' rejected=' || v_rejected);

        COMMIT;

        -- 8) The load report
        DBMS_OUTPUT.PUT_LINE('=== TechWorth load run ' || v_run || ' (survey ' || p_survey_year ||
                             ') by ' || pkg_access.current_username || ' ===');
        DBMS_OUTPUT.PUT_LINE('Rows read      : ' || v_read);
        DBMS_OUTPUT.PUT_LINE('Rows loaded    : ' || v_loaded);
        DBMS_OUTPUT.PUT_LINE('Rows rejected  : ' || v_rejected);
        DBMS_OUTPUT.PUT_LINE('Skill links    : ' || v_links);
        DBMS_OUTPUT.PUT_LINE('Rejected by reason:');
        FOR r IN (SELECT reason_code, COUNT(*) AS n
                    FROM rejected_records
                   WHERE load_run_id = v_run
                   GROUP BY reason_code
                   ORDER BY n DESC) LOOP
            DBMS_OUTPUT.PUT_LINE('   ' || RPAD(r.reason_code, 22) || r.n);
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('Time taken     : ' ||
                             ROUND((DBMS_UTILITY.GET_TIME - v_t0) / 100, 1) || ' seconds');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
            log_error(p_user_id, 'PKG_LOAD.RUN_LOAD', SQLCODE, SQLERRM);
            RAISE;                       -- show the error to the caller
    END run_load;

END pkg_load;
/
