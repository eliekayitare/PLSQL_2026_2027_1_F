"""Flight Operations Watch: read-only dashboard using the existing Oracle views."""
# Import system, database, data analysis and dashboard libraries.
import os
import re
from datetime import datetime, timezone, timedelta
from pathlib import Path

import oracledb
import pandas as pd
import plotly.express as px
import streamlit as st
from dotenv import load_dotenv

# Configuration and visual identity.
load_dotenv(Path(__file__).resolve().parents[1] / '.env')
st.set_page_config(page_title='Flight Operations Watch', page_icon='✈️', layout='wide')
OWNER = os.getenv('ORACLE_OWNER', 'FLIGHT_OWNER').upper()
KIGALI = timezone(timedelta(hours=2), name='CAT')
STATUS = {'ON_TIME': 'On time', 'DELAYED': 'Delayed',
          'IN_PROGRESS': 'In progress', 'NOT_YET_OPERATED': 'Not yet operated'}
COLORS = {'On time': '#0D9488', 'Delayed': '#EF6461',
          'In progress': '#E9AA36', 'Not yet operated': '#94A3B8'}
BLUE, TEAL = '#4989E8', '#0D9488'

# Apply the aviation theme and render the dashboard header.
st.markdown('''
<style>
.block-container {max-width: 1500px; padding-top: 2.7rem; padding-bottom: 2rem;}
.flight-header {background: linear-gradient(110deg,#102945,#155274); color: #fff;
  border-radius: 16px; padding: 25px 30px; margin-bottom: 14px;}
.flight-header h1 {color: #fff; font-size: clamp(1.65rem,3vw,2.65rem); padding:0; margin:0;}
.flight-header p {color:#C7E0F2; margin:7px 0 0; font-size:0.98rem;}
.flight-header .eyebrow {color:#82DCD0; font-size:0.75rem; letter-spacing:.15em; font-weight:700;}
[data-testid="stMetric"] {border-radius:12px; min-height:100px;}
[data-testid="stMetricValue"] {font-size:clamp(1.4rem,2.25vw,2.2rem);}
</style>
<div class="flight-header">
  <div class="eyebrow">AVIATION OPERATIONS · SYNTHETIC FLIGHT FEED</div>
  <h1>✈ Flight Operations Watch</h1>
  <p>Schedule monitoring &nbsp;·&nbsp; Operational performance &nbsp;·&nbsp; Data quality</p>
</div>
''', unsafe_allow_html=True)

# Validate the Oracle schema name and required connection settings.
if not re.fullmatch(r'[A-Z][A-Z0-9_]{0,127}', OWNER):
    st.error('Invalid ORACLE_OWNER in .env.'); st.stop()
missing = [k for k in ('DASH_DB_USER', 'DASH_DB_PASSWORD', 'ORACLE_DSN') if not os.getenv(k)]
if missing:
    st.error('Missing .env settings: ' + ', '.join(missing)); st.stop()


# Qualify reporting views with the configured Oracle schema.
def view(name):
    return f'{OWNER}.{name}'


def query(conn, sql, **params):
    """Read Oracle data; never write to tables from the dashboard."""
    with conn.cursor() as cur:
        cur.execute(sql, params)
        return pd.DataFrame(cur.fetchall(), columns=[d[0].lower() for d in cur.description])


# Reusable display helpers for KPI cards, percentages, charts and tables.
def metric(col, label, value, color='blue', help=None):
    col.metric(f':{color}[{label}]', value, border=True, help=help)


def percent(value):
    return '—' if pd.isna(value) else f'{float(value):.1f}%'


def chart(fig, key, height=320):
    fig.update_layout(height=height, margin=dict(l=12, r=12, t=18, b=15),
                      legend_title_text='', hoverlabel=dict(namelength=-1))
    st.plotly_chart(fig, width='stretch', key=key, config={'displaylogo': False})


def table(frame, key, **kwargs):
    st.dataframe(frame, width='stretch', hide_index=True, key=key, **kwargs)


def kigali(series):
    # FILE_LOG timestamps are UTC. Convert only for display, not storage.
    return pd.to_datetime(series, utc=True, errors='coerce').dt.tz_convert(KIGALI)


# Prefer today; otherwise select the latest past date or earliest future date.
def choose_date(options, today):
    if today in options:
        return today
    past = [d for d in options if d <= today]
    return max(past) if past else min(options)


def select_valid(label, options, key, default=None, **kwargs):
    # Preserve a user's selection through refreshes; reset if it disappears.
    if key in st.session_state and st.session_state[key] not in options:
        del st.session_state[key]
    index = options.index(default) if default in options else 0
    return st.selectbox(label, options, index=index, key=key, **kwargs)


# Tab 1: Daily flight KPIs, status distribution and schedule trends.
def overview(conn, day, row, dates):
    st.subheader('Daily operations')
    a, b, c, d = st.columns(4)
    metric(a, 'Scheduled flights', int(row.scheduled_flights))
    metric(b, 'Completed flights', int(row.completed_flights), 'green', 'Gate arrival recorded.')
    metric(c, 'On-time flights', int(row.on_time_flights), 'green')
    metric(d, 'Delayed flights', int(row.delayed_flights), 'red')
    a, b, c = st.columns(3)
    metric(a, 'In progress', int(row.in_progress), 'orange')
    metric(b, 'Not yet operated', int(row.not_yet_operated), 'gray')
    metric(c, 'On-time performance', percent(row.on_time_pct), 'green',
           'On-time arrivals divided by completed flights; not by all scheduled flights.')
    # Read the status totals calculated by the Oracle reporting view.
    status = query(conn, f'SELECT status, flight_count, percentage FROM {view("v_status_summary")} WHERE operation_date=:day', day=day)
    status['status'] = status.status.replace(STATUS)
    left, right = st.columns([1, 1])
    with left:
        with st.container(border=True):
            st.markdown('**Flight status distribution**')
            nonzero = status[status.flight_count > 0]
            fig = px.pie(nonzero, names='status', values='flight_count', hole=.62,
                         color='status', color_discrete_map=COLORS)
            fig.update_traces(textinfo='percent', hovertemplate='%{label}<br>%{value} flights (%{percent})<extra></extra>')
            fig.add_annotation(text=f'<b>{int(row.scheduled_flights)}</b><br>Flights', x=.5, y=.5,
                               xref='paper', yref='paper', showarrow=False, font_size=18)
            fig.update_layout(legend=dict(orientation='h', y=-.08, x=.5, xanchor='center'))
            chart(fig, 'status_chart', 320)
    with right:
        with st.container(border=True):
            st.markdown('**Flight status breakdown**')
            table(status.rename(columns={'status':'Status','flight_count':'Flights','percentage':'Share (%)'}),
                  'status_table', column_config={'Share (%)':st.column_config.NumberColumn(format='%.2f%%')})
            st.caption('Completed flights include both on-time and delayed arrivals.')
            st.markdown('**Completion progress**')
            st.progress(float(row.completed_flights / row.scheduled_flights) if row.scheduled_flights else 0.0)
            st.caption(f'{int(row.completed_flights)} of {int(row.scheduled_flights)} scheduled flights completed.')
    # Compare scheduled and completed flights across the available dates.
    with st.container(border=True):
        st.markdown('**Schedule across available operation dates**')
        trend = dates.sort_values('operation_date').copy()
        trend['operation_date'] = pd.to_datetime(trend.operation_date).dt.date
        trend = trend.rename(columns={'scheduled_flights':'Scheduled','completed_flights':'Completed'})
        fig = px.line(trend, x='operation_date', y=['Scheduled','Completed'], markers=True,
                      labels={'operation_date':'Operation date','value':'Flights','variable':'Measure'},
                      color_discrete_sequence=[BLUE, TEAL])
        fig.update_yaxes(rangemode='tozero', dtick=None)
        chart(fig, 'daily_trend', 285)
        st.caption('Includes historical and future dates in the flight feed.')


# Tab 2: Aircraft activity, busiest routes and service performance.
def aircraft_routes(conn, day):
    aircraft = query(conn, f'SELECT * FROM {view("v_flights_by_aircraft")} WHERE operation_date=:day ORDER BY aircraft_registration', day=day)
    routes = query(conn, f'SELECT * FROM {view("v_busiest_routes")} WHERE operation_date=:day ORDER BY scheduled_flights DESC, route FETCH FIRST 10 ROWS ONLY', day=day)
    service = query(conn, f'SELECT * FROM {view("v_service_performance")} WHERE operation_date=:day ORDER BY service_label', day=day)
    st.subheader('Aircraft and route performance')
    # Show selected aircraft totals and compare the entire fleet.
    if not aircraft.empty:
        with st.container(border=True):
            reg = select_valid('Aircraft registration', aircraft.aircraft_registration.tolist(), 'aircraft_selected')
            selected = aircraft.loc[aircraft.aircraft_registration == reg].iloc[0]
            a,b = st.columns(2)
            metric(a, f'{reg} · Scheduled flights', int(selected.scheduled_flights))
            metric(b, f'{reg} · Completed flights', int(selected.operated_flights), 'green')
            fleet = aircraft.rename(columns={'aircraft_registration':'Aircraft','scheduled_flights':'Scheduled','operated_flights':'Completed'})
            fig = px.bar(fleet, x='Aircraft', y=['Scheduled','Completed'], barmode='group',
                         color_discrete_sequence=[BLUE, TEAL], labels={'value':'Flights','variable':'Measure'})
            fig.update_yaxes(dtick=1)
            chart(fig, 'fleet_chart', 330)
    # Display route volume and on-time performance side by side.
    left,right = st.columns(2)
    with left:
        with st.container(border=True):
            st.markdown('**Top 10 busiest routes**')
            fig = px.bar(routes, x='scheduled_flights', y='route', orientation='h', text='scheduled_flights',
                         color_discrete_sequence=[BLUE], labels={'scheduled_flights':'Scheduled flights','route':'Route'})
            fig.update_yaxes(autorange='reversed'); fig.update_xaxes(dtick=1)
            fig.update_traces(textposition='auto')
            chart(fig, 'route_chart', 370)
    with right:
        with st.container(border=True):
            st.markdown('**On-time performance by service type**')
            fig = px.bar(service, x='on_time_pct', y='service_label', orientation='h',
                         range_x=[0,100], color_discrete_sequence=[TEAL],
                         labels={'on_time_pct':'On-time (%)','service_label':'Service type'})
            fig.update_traces(hovertemplate='%{y}<br>%{x:.2f}%<extra></extra>')
            chart(fig, 'service_chart', 370)
            st.caption('Completed flights only. Missing percentages mean no completed flights; service labels are provisional.')
    st.markdown('**Service performance details**')
    table(service.drop(columns=['operation_date']).rename(columns={'service_label':'Service type','scheduled_flights':'Scheduled','completed_flights':'Completed','on_time_flights':'On time','on_time_pct':'On-time (%)','avg_signed_delay_min':'Avg signed delay (min)'}), 'service_table',
          column_config={'On-time (%)':st.column_config.NumberColumn(format='%.2f%%')})


# Tab 3: Retrieve, search, filter and export flight records.
def flight_records(conn, day):
    details = query(conn, f'SELECT * FROM {view("v_flight_details")} WHERE operation_date=:day ORDER BY std_local, flight_number', day=day)
    st.subheader('Flight records')
    if details.empty:
        st.info('No flight details for this date.'); return
    details['status'] = details.status.replace(STATUS)
    a,b,c = st.columns([1.2,1,1])
    with a:
        term = st.text_input('Search flight number or airport', key='flight_search').strip()
    with b:
        reg = select_valid('Aircraft', ['All aircraft']+sorted(details.aircraft_registration.dropna().unique().tolist()), 'filter_aircraft')
    with c:
        status = select_valid('Flight status', ['All statuses']+list(STATUS.values()), 'filter_status')
    # Apply user-selected filters without modifying Oracle data.
    filtered = details.copy()
    if term:
        search = filtered[['flight_number','origin_airport','destination_airport']].astype(str).agg(' '.join, axis=1)
        filtered = filtered[search.str.contains(term, case=False, regex=False, na=False)]
    if reg != 'All aircraft':
        filtered = filtered[filtered.aircraft_registration == reg]
    if status != 'All statuses':
        filtered = filtered[filtered.status == status]
    st.caption(f'Showing {len(filtered):,} of {len(details):,} flights for the selected operation date.')
    # Flight schedule times are already local aviation times, not UTC log timestamps.
    display = filtered.rename(columns={'flight_number':'Flight no.','aircraft_registration':'Aircraft','origin_airport':'Origin','destination_airport':'Destination','std_local':'Scheduled departure','sta_local':'Scheduled arrival','in_time':'Actual gate arrival','status':'Status','delay_minutes':'Delay (min)','suffix':'Suffix','schedule_date':'Schedule date','operation_date':'Operation date','flight_id':'Flight ID','last_file_id':'Last file ID'})
    cols = ['Flight no.','Suffix','Aircraft','Origin','Destination','Scheduled departure','Scheduled arrival','Actual gate arrival','Status','Delay (min)','Schedule date','Operation date','Flight ID','Last file ID']
    display = display[cols]
    for col in ('Schedule date','Operation date'):
        display[col] = pd.to_datetime(display[col]).dt.strftime('%d %b %Y')
    for col in ('Scheduled departure','Scheduled arrival','Actual gate arrival'):
        display[col] = pd.to_datetime(display[col]).dt.strftime('%d %b %H:%M').fillna('—')
    table(display, 'flight_table', height=430)
    # Export only the filtered flight records as a CSV file.
    st.download_button('Download filtered flights (CSV)', filtered.to_csv(index=False).encode('utf-8'),
                       file_name=f'flights_{day:%Y%m%d}.csv', mime='text/csv', key='flight_download', on_click='ignore')


# Tab 4: Monitor file processing, errors and data quality.
def pipeline(conn):
    st.subheader('Pipeline monitoring')
    # Aggregate file outcomes and row counts using the pipeline health view.
    totals = query(conn, f'''SELECT COUNT(*) registered,
        COUNT(CASE WHEN status='LOADED' THEN 1 END) loaded,
        COUNT(CASE WHEN status='FAILED' THEN 1 END) failed,
        COUNT(CASE WHEN status='PENDING' THEN 1 END) pending,
        NVL(SUM(CASE WHEN status='LOADED' THEN rows_read END),0) read_rows,
        NVL(SUM(CASE WHEN status='LOADED' THEN rows_rejected END),0) rejected,
        NVL(SUM(CASE WHEN status='LOADED' THEN rows_stale END),0) stale_rows,
        ROUND(100*SUM(CASE WHEN status='LOADED' THEN rows_cleaned END)/
        NULLIF(SUM(CASE WHEN status='LOADED' THEN rows_read END),0),2) acceptance_pct
        FROM {view("v_pipeline_health")}''').iloc[0]
    a,b,c,d = st.columns(4)
    metric(a,'Registered files',int(totals.registered))
    metric(b,'Loaded files',int(totals.loaded),'green')
    metric(c,'Pending files',int(totals.pending),'orange')
    metric(d,'Failed files',int(totals.failed),'red')
    a,b,c,d = st.columns(4)
    metric(a,'Rows read (loaded files)',int(totals.read_rows))
    metric(b,'Rejected rows',int(totals.rejected),'red')
    metric(c,'Stale rows',int(totals.stale_rows),'gray')
    metric(d,'Rows cleaned / read',percent(totals.acceptance_pct),'green')
    st.caption('All registered files; row metrics are cumulative for loaded files, not unique flights. The cleaned/read rate excludes rejected and stale rows.')
    # Retrieve recent files and calculate email-to-database turnaround.
    health = query(conn, f'SELECT * FROM {view("v_pipeline_health")} ORDER BY received_at DESC, file_id DESC FETCH FIRST 15 ROWS ONLY')
    if health.empty:
        st.info('No registered files yet.'); return
    health['received_at'] = kigali(health.received_at)
    health['processed_at'] = kigali(health.processed_at)
    health['elapsed_sec'] = (health.processed_at-health.received_at).dt.total_seconds().round(1)
    st.caption(f'Latest email received: {health.received_at.iloc[0]:%d %b %Y, %H:%M:%S} CAT (UTC+2)')
    if totals.failed:
        st.warning('One or more registered files failed. Review the error column and Oracle file log.')
    st.markdown('**Latest 15 files · data quality**')
    # Compare cleaned, rejected and stale rows for recent loaded files.
    recent = health[health.status == 'LOADED'].sort_values('received_at').copy()
    if not recent.empty:
        recent['File'] = recent.file_id.map(lambda n:f'#{n}')
        recent = recent.rename(columns={'rows_cleaned':'Cleaned','rows_rejected':'Rejected','rows_stale':'Stale'})
        fig = px.bar(recent, x='File', y=['Cleaned','Rejected','Stale'], barmode='stack',
                     color_discrete_sequence=[TEAL,'#EF6461','#94A3B8'], labels={'value':'Records','variable':'Outcome'})
        chart(fig,'quality_chart',290)
    # Format local timestamps and display the processing history.
    for col in ('received_at','processed_at'):
        health[col] = health[col].dt.strftime('%d %b %Y %H:%M:%S').fillna('—')
    health = health.rename(columns={'file_id':'File ID','file_name':'CSV file','received_at':'Received (CAT)','processed_at':'Processed (CAT)','status':'Status','rows_read':'Read','rows_loaded':'Loaded','rows_cleaned':'Cleaned','rows_rejected':'Rejected','rows_stale':'Stale','error_message':'Error','elapsed_sec':'Turnaround (sec)'})
    table(health,'health_table', height=420, column_order=['File ID','Status','Received (CAT)','Processed (CAT)','Turnaround (sec)','Read','Loaded','Cleaned','Rejected','Stale','CSV file','Error'])
    st.caption('Turnaround measures email receipt to completion, including polling and scheduling waits; it is not PL/SQL execution time. A loaded file may contain rejected rows.')


# Refresh the dashboard automatically every 180 seconds while the session is active.
@st.fragment(run_every='180s')
def dashboard():
    try:
        # Connect with the read-only dashboard account and fetch Oracle summaries.
        with oracledb.connect(user=os.environ['DASH_DB_USER'], password=os.environ['DASH_DB_PASSWORD'], dsn=os.environ['ORACLE_DSN']) as conn:
            dates = query(conn, f'''SELECT d.*, ROUND(100*on_time_flights/NULLIF(completed_flights,0),2) on_time_pct
                              FROM {view("v_flights_by_date")} d ORDER BY operation_date DESC''')
            settings = query(conn, f'SELECT delay_threshold_min FROM {view("v_dashboard_settings")}')
            now = datetime.now(KIGALI)
            threshold = settings.iloc[0,0] if not settings.empty else None
            st.caption(f'🟢 Oracle connected · Last refresh: {now:%d %b %Y, %H:%M:%S} CAT (UTC+2) · Auto-refresh: 3 minutes')
            if threshold is not None:
                st.caption(f'Delayed = arrival more than {threshold} minutes late. Data are synthetic.')
            if dates.empty:
                st.info('No cleaned flight data yet. Pending files will appear after Oracle processes them.')
                pipeline(conn)
                return
            # Default to today in Kigali, or the nearest sensible available date.
            dates['operation_date'] = pd.to_datetime(dates.operation_date).dt.normalize()
            options = dates.operation_date.dt.date.tolist()
            a,b = st.columns([3,1])
            with a:
                selected = select_valid('Operation date',options,'operation_day',choose_date(options,now.date()),format_func=lambda d:d.strftime('%d %b %Y'))
            with b:
                st.caption('Refresh now')
                st.button('↻ Refresh dashboard',key='manual_refresh',width='stretch')
            day = datetime.combine(selected,datetime.min.time())
            row = dates.loc[dates.operation_date == pd.Timestamp(day)].iloc[0]
            # Share the selected operation date across the three flight analysis tabs.
            t1,t2,t3,t4 = st.tabs(['Operations overview','Aircraft & routes','Flight records','Pipeline monitoring'])
            with t1: overview(conn,day,row,dates)
            with t2: aircraft_routes(conn,day)
            with t3: flight_records(conn,day)
            with t4: pipeline(conn)
    except Exception as exc:
        # Avoid exposing credentials or connection strings on the interface.
        if isinstance(exc, oracledb.Error):
            error = exc.args[0] if exc.args else None
            code = getattr(error,'full_code',None) or getattr(error,'code',None)
            st.error(f'Oracle query or connection failed ({code or "database error"}). Check .env, database service and reader grants.')
        else:
            st.error(f'Dashboard could not load ({type(exc).__name__}). Check the VS Code terminal for diagnostics.')
        import logging
        logging.getLogger('flight_dashboard').exception('Dashboard refresh failed')


# Start the dashboard when Streamlit runs this file.
dashboard()
