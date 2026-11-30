# Generates docs/ERD.png from a compact description of the schema
T = {
 'PROVINCE':[('province_id','PK'),('province_name','')],
 'DISTRICT':[('district_id','PK'),('district_name',''),('province_id','FK')],
 'EDUCATION_LEVEL':[('edu_level_id','PK'),('edu_level_name',''),('sort_order','')],
 'LABOUR_STATUS':[('status_id','PK'),('status_name',''),('in_labour_force','')],
 'SECTOR':[('sector_id','PK'),('isic_section','UK'),('sector_name','')],
 'SOURCE_COLUMN_MAP':[('survey_year','PK,FK'),('target_column','PK'),('source_column','')],
 'SURVEY':[('survey_year','PK'),('frequency',''),('weight_column',''),('source_file','')],
 'SYSTEM_PARAMETER':[('param_code','PK'),('num_value',''),('min_allowed / max_allowed',''),('updated_by','')],
 'APP_ROLE':[('role_code','PK'),('role_name','')],
 'APP_ACTION':[('action_code','PK'),('description','')],
 'ROLE_PERMISSION':[('role_code','PK,FK'),('action_code','PK,FK')],
 'APP_USER':[('user_id','PK'),('username','UK'),('password_hash',''),('role_code','FK'),('is_active','')],
 'LOAD_BATCH':[('batch_id','PK'),('survey_year','FK'),('status',''),('rows_loaded / rejected / excluded','')],
 'STG_LFS_RAW':[('stg_id','PK'),('survey_year',''),('*_raw text columns',''),('row_hash',''),('raw_record','')],
 'REJECTED_RECORD':[('reject_id','PK'),('batch_id','FK'),('survey_year','FK'),('reject_category',''),('reason_code / reason_text',''),('raw_record','')],
 'SURVEY_DOCUMENT':[('doc_id','PK'),('survey_year','FK'),('doc_type',''),('content (CLOB)','')],
 'CODEBOOK_ENTRY':[('survey_year','PK,FK'),('variable_name','PK'),('description','')],
 'CODE_LABEL':[('survey_year','PK,FK'),('variable_name','PK,FK'),('code_value','PK'),('code_text','')],
 'RESPONDENT':[('respondent_id','PK'),('survey_year','FK'),('source_row_id','UK'),('batch_id','FK'),('district_id','FK'),('area_type',''),('sex',''),('age',''),('edu_level_id','FK'),('status_id','FK'),('sector_id','FK'),('survey_weight',''),('monthly_cash_rwf',''),('is_youth / age_group','')],
 'REPORT':[('report_id','PK'),('title',''),('survey_year','FK'),('status',''),('created_by','FK'),('reviewed_by','FK')],
 'FORECAST':[('forecast_id','PK'),('indicator_code',''),('group_type / group_value',''),('target_year',''),('method',''),('predicted_value',''),('created_by','FK')],
 'ALERT':[('alert_id','PK'),('alert_type',''),('severity',''),('message',''),('status',''),('ack_by','FK')],
 'AUDIT_LOG':[('audit_id','PK'),('event_time',''),('app_username',''),('event_type',''),('table_name',''),('old_value / new_value','')],
}
R = [('DISTRICT','PROVINCE'),('RESPONDENT','DISTRICT'),('RESPONDENT','EDUCATION_LEVEL'),('RESPONDENT','LABOUR_STATUS'),('RESPONDENT','SECTOR'),('SOURCE_COLUMN_MAP','SURVEY'),
     ('RESPONDENT','SURVEY'),('RESPONDENT','LOAD_BATCH'),('LOAD_BATCH','SURVEY'),('REJECTED_RECORD','LOAD_BATCH'),
     ('REJECTED_RECORD','SURVEY'),('SURVEY_DOCUMENT','SURVEY'),('CODEBOOK_ENTRY','SURVEY'),('CODE_LABEL','CODEBOOK_ENTRY'),
     ('ROLE_PERMISSION','APP_ROLE'),('ROLE_PERMISSION','APP_ACTION'),('APP_USER','APP_ROLE'),('REPORT','APP_USER'),
     ('REPORT','SURVEY'),('FORECAST','APP_USER'),('ALERT','APP_USER')]
groups = {'Reference':['PROVINCE','DISTRICT','EDUCATION_LEVEL','LABOUR_STATUS','SECTOR','SURVEY','SYSTEM_PARAMETER'],
          'Users & access':['APP_ROLE','APP_ACTION','ROLE_PERMISSION','APP_USER'],
          'Loading & cleaning':['SOURCE_COLUMN_MAP','LOAD_BATCH','STG_LFS_RAW','REJECTED_RECORD'],
          'Unstructured':['SURVEY_DOCUMENT','CODEBOOK_ENTRY','CODE_LABEL'],
          'Clean data':['RESPONDENT'],'Outputs & history':['REPORT','FORECAST','ALERT','AUDIT_LOG']}
col = {'Reference':'#E8F1FB','Users & access':'#FDEFE3','Loading & cleaning':'#EEF6EA','Unstructured':'#F3EDFA','Clean data':'#FFF7D6','Outputs & history':'#F1F1F1'}
out=['digraph ERD {','graph [rankdir=LR, splines=spline, nodesep=0.5, ranksep=1.1, fontname="Helvetica", label="Rwanda Youth Employment & Labour Market Insights System - ERD (23 tables)", labelloc=t, fontsize=20];','node [shape=plaintext, fontname="Helvetica", fontsize=10];','edge [arrowhead=tee, arrowtail=crow, dir=both, color="#555555"];']
for i,(g,ts) in enumerate(groups.items()):
    out.append(f'subgraph cluster_{i} {{ label="{g}"; style="rounded,dashed"; color="#999999"; fontsize=12;')
    for t in ts:
        rows=''.join(f'<tr><td align="left" port="{c.split()[0]}">{"<b>" if "PK" in k else ""}{c}{"</b>" if "PK" in k else ""}</td><td align="left"><font color="#888888">{k or " "}</font></td></tr>' for c,k in T[t])
        out.append(f'{t} [label=<<table border="1" cellborder="0" cellspacing="0" cellpadding="3" bgcolor="{col[g]}"><tr><td colspan="2" bgcolor="#34495E"><font color="white"><b>{t}</b></font></td></tr>{rows}</table>>];')
    out.append('}')
for a,b in R: out.append(f'{a} -> {b};')
out.append('}')
open('docs/ERD.dot','w').write('\n'.join(out))
