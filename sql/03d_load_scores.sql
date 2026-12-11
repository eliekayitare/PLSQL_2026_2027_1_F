-- 03c_load_scores.sql
-- Stage C: load student scores with BULK COLLECT + FORALL (SAVE EXCEPTIONS)

-- 0. Reset the targets of this stage

delete from SCORES;
delete from REJECTED_ROWS where source_table = 'STG_STUDENT_ASSESSMENT';
delete from LOAD_REPORT where table_name = 'SCORES';

create or replace procedure pr_load_scores as 
    e_bulk_errors exception;
    pragma exception_init(e_bulk_errors, -24381); -- ORA-24381: errors inside FORALL

    type t_num is table of number index by pls_integer;
    type t_str is table of varchar2(500) index by pls_integer;
    type t_enr is table of number index by varchar2(40);

    -- lookups kept in memory, so each row is checked without another query

    v_asm_cp t_num;
    v_len t_num;
    v_enr t_enr;

    cursor c is select * from STG_STUDENT_ASSESSMENT order by stg_row_id;
    type t_stg is table of c%rowtype;
    v_rows t_stg;

    -- valid rows of the current batch, as dense arrays for FORALL
    v_a t_num; v_s t_num; v_d t_num; v_b t_num; v_sc t_num; v_stg t_num; v_raw t_str; v_err_idx t_num; v_err_code t_num;

    v_n pls_integer; v_failed pls_integer;
    v_read pls_integer := 0; v_loaded pls_integer := 0; v_rej pls_integer := 0;
    v_aid number; v_sid number; v_day number; v_score number; v_bank number;
    v_key varchar2(40); v_reason varchar2(150); v_rawtxt varchar2(500);

begin
    for a in (select assessment_id, course_pres_id from ASSESSMENTS) loop 
        v_asm_cp(a.assessment_id) := a.course_pres_id;
    end loop;

    for p in (select course_pres_id, length_days from COURSE_PRESENTATIONS) loop
        v_len(p.course_pres_id) := p.length_days;
    end loop;

    for e in (select student_id, course_pres_id, unreg_day from ENROLLMENTS) loop
        v_enr(e.student_id || '-' || e.course_pres_id) := e.unreg_day;
    end loop;

    open c;
    loop
        fetch c bulk collect into v_rows limit 10000;
        exit when v_rows.count = 0;
        v_n := 0;

        for i in 1 .. v_rows.count loop
            v_read := v_read + 1;
            v_aid   := fn_to_number(v_rows(i).id_assessment);
            v_sid   := fn_to_number(v_rows(i).id_student);
            v_day   := fn_to_number(v_rows(i).date_submitted);
            v_score := fn_to_number(v_rows(i).score);          -- 173 missing become NULL
            v_bank  := fn_to_number(v_rows(i).is_banked);
            v_rawtxt := v_rows(i).id_assessment||','||v_rows(i).id_student||','||
                  v_rows(i).date_submitted||','||v_rows(i).is_banked||','||v_rows(i).score;
            v_reason := null;

            if v_aid is null or v_sid is null then
                v_reason := 'Invalid assessment or student id';
            elsif not v_asm_cp.exists(v_aid) then
                v_reason := 'Assessment not found';
            elsif v_score is null then
                v_reason := 'Missing score';
            elsif v_score < 0 or v_score > 100 then
                v_reason := 'Score outside 0-100';
            elsif v_day is null then 
                v_reason := 'Missing submission day';
            elsif v_bank is null or v_bank not in (0, 1) then
                v_reason := 'Invalid is_banked value';
            else 
                v_key := v_sid || '-' || v_asm_cp(v_aid);
                if not v_enr.exists(v_key) then
                    v_reason := 'Student not enrolled in presentation of this assessment';
                elsif v_enr(v_key) is not null and v_day > v_enr(v_key) then
                    v_reason := 'Submitted after the student unregistration';
                elsif v_day > v_len(v_asm_cp(v_aid)) then
                    v_reason := 'Submitted after the course ended';
                end if;
            end if;

            if v_reason is not null then
                PR_REJECT('STG_STUDENT_ASSESSMENT', v_rows(i).stg_row_id, v_reason, v_rawtxt);
                v_rej := v_rej + 1;
            else 
                v_n := v_n + 1;
                v_a(v_n) := v_aid; v_s(v_n) := v_sid; v_d(v_n) := v_day;
                v_b(v_n) := v_bank; v_sc(v_n) := v_score;
                v_stg(v_n) := v_rows(i).stg_row_id; v_raw(v_n) := v_rawtxt;
            end if;
    end loop;


    if v_n > 0 then
        v_failed := 0;
        begin
            forall i in 1.. v_n save exceptions
                insert into scores(assessment_id, student_id, submitted_day, is_banked, score)
                values(v_a(i), v_s(i), v_d(i), v_b(i), v_sc(i));
        exception
            when e_bulk_errors then 
                v_failed := sql%bulk_exceptions.count;
                for j in 1..v_failed loop
                    v_err_idx(j) := sql%bulk_exceptions(j).error_index;
                    v_err_code(j) := sql%bulk_exceptions(j).error_code;
                end loop;
        end;

        for j in 1..v_failed loop
            PR_REJECT('STG_STUDENT_ASSESSMENT', v_stg(v_err_idx(j)), case when v_err_code(j) = 1
                then 'Duplicate score for this assessment and student'
                else substr('Insert failed: '|| sqlerrm(-v_err_code(j)), 1, 150) 
            end, v_raw(v_err_idx(j)));
            v_rej := v_rej + 1;
        end loop;
        v_loaded := v_loaded + v_n - v_failed;
    end if;
    end loop;
    close c;

    PR_LOG_LOAD('SCORES', v_read, v_loaded, v_rej, 0);



end pr_load_scores;
/


-- run
begin
    pr_load_scores;
end;
/

-- the load is saved here: a script run is not saved until commit
commit;

select name, line, text from user_errors order by name, sequence;      -- expect no rows

-- Verify
select table_name, rows_read, rows_loaded, rows_rejected
from load_report where table_name = 'SCORES';                          -- read 173912
select reason, count(*) from rejected_rows
where source_table = 'STG_STUDENT_ASSESSMENT' group by reason order by 2 desc;
select count(*) as banked from scores where is_banked = 1;
select min(score), max(score), round(avg(score), 1) from scores;
-- Proof that the rules hold (both expect 0)
select count(*) as not_enrolled
from scores s join assessments a on a.assessment_id = s.assessment_id
left join enrollments e on e.student_id = s.student_id and e.course_pres_id = a.course_pres_id
where e.student_id is null;
select count(*) as after_unregistering
from scores s join assessments a on a.assessment_id = s.assessment_id
join enrollments e on e.student_id = s.student_id and e.course_pres_id = a.course_pres_id
where e.unreg_day is not null and s.submitted_day > e.unreg_day;