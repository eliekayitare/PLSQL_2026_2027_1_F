-- 03c_load_students_enrolments.sql
-- Stage B: name pool, students, enrolments (+ trigger trg_enrol_age)
-- Safe to rerun while scores is still empty.


-- 0. Reset the targets of this stage


delete from ENROLLMENTS;
delete from STUDENTS;
delete from NAME_POOL;
delete from REJECTED_ROWS where REJECTED_ROWS.SOURCE_TABLE = 'STG_STUDENT_INFO';
delete from LOAD_REPORT where LOAD_REPORT.TABLE_NAME in ('STUDENTS', 'ENROLLMENTS');

-- 1. Name pool: 50 male, 50 female, 25 middle, 25 last (synthetic)

declare
    procedure add_names(p_type varchar2, p_list sys.odcivarchar2list) is 
    begin 
        for i in 1..p_list.count loop
            insert into NAME_POOL(name_type, pos_no, name_value)
            values (p_type, i, p_list(i));
        end loop;
    end;
begin
    add_names('MALE', sys.odcivarchar2list('Jean','Eric','Patrick','Emmanuel','Claude','Olivier','Eugene','Innocent','Fabrice','Didier',
    'Jacques','Samuel','Dieudonne','Theogene','Prosper','Alexis','Aime','Celestin','Gaspard','Vincent',
    'Pacifique','Jovial','Bosco','Faustin','Felix','Gilbert','Herve','Ivan','Joseph','Kevin',
    'Laurent','Moise','Nelson','Oscar','Pascal','Romeo','Sylvain','Thierry','Valens','Wilson',
    'Yves','Zacharie','Augustin','Callixte','Damien','Edison','Frank','Guillaume','Hakim','Isaac'));
    add_names('FEMALE', sys.odcivarchar2list(
    'Alice','Grace','Diane','Claudine','Aline','Beatrice','Chantal','Divine','Esther','Fiona',
    'Gisele','Honorine','Immaculee','Jeanne','Josiane','Laetitia','Marie','Nadine','Olive','Providence',
    'Rose','Solange','Therese','Umutoni','Aimee','Brigitte','Clarisse','Delphine','Elisa','Francine',
    'Gloria','Henriette','Irene','Judith','Karine','Liliane','Monique','Nicole','Odette','Pauline',
    'Rachel','Sandrine','Vestine','Yvonne','Zawadi','Angelique','Bernadette','Cecile','Denise','Florence'));
  add_names('MIDDLE', sys.odcivarchar2list(
    'Bonheur','Ishimwe','Irakoze','Ineza','Izere','Keza','Manzi','Mucyo','Nshuti','Rukundo',
    'Tuyisenge','Gasana','Kamanzi','Kalisa','Mutesi','Mugabo','Nkusi','Rwema','Shema','Tuyishime',
    'Uwera','Ange','Dieu','Joie','Hope'));
  add_names('LAST', sys.odcivarchar2list(
    'Uwimana','Habimana','Niyonsenga','Mukamana','Nsengimana','Ndayisaba','Hakizimana','Nkurunziza','Uwase','Munyaneza',
    'Ntakirutimana','Nzeyimana','Bizimana','Ndikumana','Sibomana','Rutayisire','Nsabimana','Twagirayezu','Habyarimana','Mukeshimana',
    'Dusabimana','Kayitesi','Mutabazi','Niyomugabo','Uwizeye'));
end;
/

-- 2. Trigger: fill age_estimate automatically from age_band 

create or replace trigger trg_enroll_age
before insert or update of age_band on ENROLLMENTS
for each row
begin 
    :new.age_estimate := fn_age_estimate(:new.age_band);
end;
/


create or replace procedure pr_load_students as 
    type t_names is table of name_pool.NAME_VALUE%TYPE index by pls_integer;
    v_male t_names; v_female t_names; v_mid t_names; v_last t_names;
    v_read pls_integer := 0; v_loaded pls_integer := 0;
    v_rej pls_integer := 0; v_flag pls_integer := 0;
    v_id number; v_k number; v_imd varchar2(20); v_name varchar2(150);
    v_reason varchar2(150); v_raw varchar2(500);


    -- first row per student; gseq numbers students inside each gender

    cursor c is
        select 
            x.stg_row_id, 
            x.id_student, 
            x.gender, 
            x.region, 
            x.highest_education, 
            x.imd_band, 
            x.disability, 
            row_number() over (partition by x.gender order by x.stg_row_id) as gseq from (
            select s.*,
                row_number() over (partition by s.id_student order by s.stg_row_id) as rn from STG_STUDENT_INFO s) x
        where x.rn = 1 
        order by x.stg_row_id;
begin
      -- load the pool into memory once (associative arrays)
    for x in (select name_type, pos_no, name_value from name_pool) loop
        case x.name_type
            when 'MALE' then v_male(x.pos_no) := x.name_value;
            when 'FEMALE' then v_female(x.pos_no) := x.name_value;
            when 'MIDDLE' then v_mid(x.pos_no) := x.name_value;
            else v_last(x.pos_no) := x.name_value;
        end case;
    end loop;

    if v_male.count <> 50 or v_female.count <> 50 or v_mid.count <> 25 or v_last.count <> 25 then 
        raise_application_error(-20001, 'name_pool is incomplete 50/50/25/25 names');
    end if;

    for r in c loop
        v_read := v_read + 1;
        v_id := fn_to_number(r.id_student);
        v_raw  := r.id_student||','||r.gender||','||r.region||','||r.highest_education||','||r.imd_band||','||r.disability;
        v_reason := null;

        if v_id is null or v_id <= 0 then
            v_reason := 'Invalid student id';
        elsif r.gender is null or r.gender not in ('M', 'F') then 
            v_reason := 'Gender must be M or F';
        elsif r.disability is null or r.disability not in ('Y', 'N') then
            v_reason := 'Disability must be Y or N';
        end if;

        if v_reason is not null then
            PR_REJECT('STG_STUDENT_INFO', r.stg_row_id, v_reason, v_raw);
            v_rej := v_rej + 1;
        else 
            v_imd := fn_std_imd_band(r.imd_band);
            if v_imd is null then v_flag := v_flag + 1; end if;

            v_k := mod((r.gseq - 1) * 7919, 31250);

            v_name := case r.gender when 'M' then v_male(mod(v_k, 50) + 1) else v_female(mod(v_k, 50) + 1) end || ' ' || v_mid(mod(trunc(v_k / 50), 25) + 1) || ' ' || v_last(trunc(v_k / 1250) + 1);
            begin
                insert into STUDENTS(student_id, gender, region, highest_education, imd_band, disability, full_name)
                values(v_id, r.gender, fn_clean_text(r.region), fn_clean_text(r.highest_education), v_imd, r.disability, v_name);

                v_loaded := v_loaded + 1;
            exception when others then
                PR_REJECT('STG_STUDENT_INFO', r.stg_row_id, substr('Insert failed: '|| sqlerrm, 1, 150), v_raw);
                v_rej := v_rej + 1;
            end;
        end if;
    end loop;

    PR_LOG_LOAD('STUDENTS', v_read, v_loaded, v_rej, v_flag);

end pr_load_students;
/

-- 4. Load enrolments (one row per student per presentation)

create or replace procedure pr_load_enrollments as 
    v_read pls_integer := 0; v_loaded pls_integer := 0;
    v_rej pls_integer := 0; v_flag pls_integer := 0;
    v_sid number; v_prev number; v_cred number; v_reg number; v_unreg number;
    v_mis varchar2(1); v_reason varchar2(150); v_raw varchar2(500);

begin
    for r in (
        select i.stg_row_id, i.code_module, i.code_presentation, i.id_student, i.age_band, i.num_of_prev_attempts, i.studied_credits, i.final_result, cp.course_pres_id, g.date_registration, g.date_unregistration
    from STG_STUDENT_INFO i 
    left join COURSE_PRESENTATIONS cp
        on cp.course_code = i.code_module and cp.presentation_code = i.CODE_PRESENTATION
    left join STG_STUDENT_REGISTRATION g
        on g.code_module = i.code_module and g.CODE_PRESENTATION = i.CODE_PRESENTATION and g.ID_STUDENT = i.ID_STUDENT
    order by i.STG_ROW_ID
    ) loop
        v_read := v_read + 1;
        v_sid := fn_to_number(r.id_student);
        v_prev  := fn_to_number(r.num_of_prev_attempts);
        v_cred  := fn_to_number(r.studied_credits);
        v_reg   := fn_to_number(r.date_registration);      -- 45 missing become NULL
        v_unreg := fn_to_number(r.date_unregistration);    -- '?' (never withdrew) becomes NULL
        v_raw   := r.code_module||','||r.code_presentation||','||r.id_student||','||r.age_band||','||
               r.final_result||','||r.date_registration||','||r.date_unregistration;
        v_reason := null;

        if v_sid is null then
            v_reason := 'Invalid student id';
        elsif r.course_pres_id is null then
            v_reason := 'Course presentation not found';
        elsif r.final_result is null or r.final_result not in ('Pass', 'Fail', 'Withdrawn', 'Distinction') then
            v_reason := 'Invalid final result';
        elsif r.age_band is null or r.age_band not in ('0-35', '35-55', '55<=') then 
            v_reason := 'Invalid age band';
        elsif v_prev is null or v_prev < 0 then
            v_reason := 'Invalid number of previous attempts';
        elsif v_cred is null or v_cred <= 0 then
            v_reason := 'Invalid studied credits';
        elsif v_reg is not null and v_unreg is not null and v_unreg < v_reg then
            v_reason := 'Unregistered before registering';
        end if;

        if v_reason is not null then
            PR_REJECT('STG_STUDENT_INFO', r.stg_row_id, 'Enrollment: ' || v_reason, v_raw);
            v_rej := v_rej + 1;
        else 
          -- Withdrawn without an unregistration date, or the reverse: keep the row but flag it
            if (r.final_result = 'Withdrawn' and v_unreg is null) or (r.final_result <> 'Withdrawn' and v_unreg is not null) then 
                v_mis := 'Y'; v_flag := v_flag + 1;
            else
                v_mis := 'N';
            end if;

            begin
                insert into ENROLLMENTS(student_id, COURSE_PRES_ID, age_band, num_prev_attempts, studied_credits, final_result, reg_day, unreg_day, result_mismatch)
                values(v_sid, r.course_pres_id, r.age_band, v_prev, v_cred, r.final_result, v_reg, v_unreg, v_mis);

                v_loaded := v_loaded + 1;

            exception 
                when dup_val_on_index then 
                    PR_REJECT('STG_STUDENT_INFO', r.stg_row_id, 'Enrollment: duplicate student and presentation', v_raw);
                    v_rej := v_rej + 1;
                    if v_mis = 'Y' then v_flag := v_flag - 1; end if;
                when others then 
                    PR_REJECT('STG_STUDENT_INFO', r.stg_row_id, substr('Enrollment insert failed: '||sqlerrm, 1, 150), v_raw);
                    v_rej := v_rej + 1;
                    if v_mis = 'Y' then v_flag := v_flag - 1; end if;
            end; 
        end if;
    end loop;
    pr_log_load('ENROLLMENTS', v_read, v_loaded, v_rej, v_flag);
end pr_load_enrollments;
/
-- 5. Run, then check for compile errors

begin
    pr_load_students;
    pr_load_enrollments;
end;
/
commit;

select name, line, text from user_errors order by name, sequence;

-- 6. Verify

select name_type, count(*) from name_pool group by name_type;                 -- FEMALE 50, LAST 25, MALE 50, MIDDLE 25
select table_name, rows_read, rows_loaded, rows_rejected, rows_flagged
from load_report order by report_id;                                          -- STUDENTS 28785 read, ENROLMENTS 32593 read
select count(*) as students,  count(distinct full_name) as distinct_names from students;
select count(*) as enrollments from enrollments;                                -- expect 32,593
select result_mismatch, count(*) from enrollments group by result_mismatch;    -- expect Y = 102
select age_band, age_estimate, count(*) from enrollments group by age_band, age_estimate;
select reason, count(*) from rejected_rows group by reason;                   -- expect no rows
select student_id, gender, full_name from students fetch first 8 rows only;
        


